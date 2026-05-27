import Foundation

@MainActor
public final class Poller: ObservableObject {
    @Published public private(set) var prs: [PullRequest] = []
    @Published public private(set) var lastError: String?
    @Published public private(set) var isRefreshing: Bool = false
    @Published public private(set) var lastPollAt: Date?
    @Published public private(set) var viewer: String?
    @Published public private(set) var ignoredIDs: Set<String> = []

    public var onEvents: (([ChangeEvent]) -> Void)?

    private let client: GHClientProtocol
    private let store: PRStore
    private var interval: TimeInterval
    private let slowInterval: TimeInterval
    private let fastInterval: TimeInterval
    private let activityWindow: TimeInterval  // stay fast for this long after a change
    private var task: Task<Void, Never>?
    private var sleeper: Task<Void, Never>?

    // Two independent reasons to be fast; either keeps fast on.
    private var panelOpen = false
    private var lastActivityAt: Date?

    public init(
        client: GHClientProtocol = GHClient(),
        store: PRStore = PRStore(),
        interval: TimeInterval = 60,
        fastInterval: TimeInterval = 10,
        activityWindow: TimeInterval = 180
    ) {
        self.client = client
        self.store = store
        self.interval = interval
        self.slowInterval = interval
        self.fastInterval = fastInterval
        self.activityWindow = activityWindow
    }

    public func setFastMode(_ on: Bool) {
        panelOpen = on
        applyInterval()
    }

    private func noteActivity() {
        lastActivityAt = Date()
        applyInterval()
    }

    private var isInActivityWindow: Bool {
        guard let t = lastActivityAt else { return false }
        return Date().timeIntervalSince(t) < activityWindow
    }

    private func applyInterval() {
        let wantsFast = panelOpen || isInActivityWindow
        let newInterval = wantsFast ? fastInterval : slowInterval
        guard newInterval != interval else { return }
        interval = newInterval
        sleeper?.cancel()
    }

    public func start() {
        guard task == nil else { return }
        Task { [weak self] in
            guard let self else { return }
            let ids = await self.store.ignoredIDs()
            self.ignoredIDs = ids
        }
        task = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.pollOnce()
                let waitNs = UInt64(self.interval * 1_000_000_000)
                let s: Task<Void, Never> = Task {
                    try? await Task.sleep(nanoseconds: waitNs)
                }
                self.sleeper = s
                await s.value
                self.sleeper = nil
            }
        }
    }

    public func ignore(_ id: String) {
        ignoredIDs.insert(id)
        Task { await store.ignore(id) }
    }

    public func unignore(_ id: String) {
        ignoredIDs.remove(id)
        Task { await store.unignore(id) }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    public func refreshNow() async { await pollOnce() }

    private func pollOnce() async {
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let viewer: String
            if let v = self.viewer {
                viewer = v
            } else {
                viewer = try await client.viewerLogin()
            }
            self.viewer = viewer
            let fetched = try await client.fetchInvolvedPRs(viewer: viewer)
            let seeded = await store.isSeeded()
            let previous = await store.state.snapshots
            let events = Diff.events(current: fetched, previous: previous, seeded: seeded)
            await store.update(prs: fetched, viewer: viewer, pollAt: Date())
            self.prs = fetched
            self.lastPollAt = Date()
            self.lastError = nil
            if !events.isEmpty {
                onEvents?(events)
                noteActivity()
            } else {
                applyInterval()  // window may have expired → back to slow
            }
        } catch {
            self.lastError = error.localizedDescription
        }
    }
}
