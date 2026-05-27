import Foundation

public actor PRStore {
    private let url: URL
    private(set) public var state: PersistedState

    public init(url: URL? = nil) {
        let resolved = url ?? Self.defaultURL()
        self.url = resolved
        if let data = try? Data(contentsOf: resolved),
            let s = try? JSONDecoder.iso.decode(PersistedState.self, from: data)
        {
            self.state = s
        } else {
            self.state = PersistedState()
        }
    }

    public func snapshot(for id: String) -> PRSnapshot? { state.snapshots[id] }

    public func update(prs: [PullRequest], viewer: String, pollAt: Date) {
        for pr in prs { state.snapshots[pr.id] = PRSnapshot(from: pr) }
        // prune snapshots no longer in the list (PR closed/merged)
        let live = Set(prs.map(\.id))
        state.snapshots = state.snapshots.filter { live.contains($0.key) }
        state.viewer = viewer
        state.lastPollAt = pollAt
        persist()
    }

    public func isSeeded() -> Bool { state.lastPollAt != nil }

    public func ignore(_ id: String) {
        state.ignoredIDs.insert(id)
        persist()
    }

    public func unignore(_ id: String) {
        state.ignoredIDs.remove(id)
        persist()
    }

    public func ignoredIDs() -> Set<String> { state.ignoredIDs }

    private func persist() {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            let data = try JSONEncoder.iso.encode(state)
            try data.write(to: url, options: .atomic)
        } catch {
            // best effort
        }
    }

    public static func defaultURL() -> URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Peek", isDirectory: true)
        return base.appendingPathComponent("state.json")
    }
}

extension JSONEncoder {
    static var iso: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}
extension JSONDecoder {
    static var iso: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
