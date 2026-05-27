import Foundation
import UserNotifications

public struct Notifier: Sendable {
    public init() {}

    /// Native notifications need a real .app bundle (CFBundleIdentifier).
    /// `swift run` produces a bare exec → APIs crash. Skip when unbundled.
    private var isBundled: Bool { Bundle.main.bundleIdentifier != nil }

    public func requestAuthorization() {
        guard isBundled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    public func notify(_ events: [ChangeEvent]) {
        guard isBundled else {
            for e in events { print("[notify] \(e)") }
            return
        }
        for e in events { post(e) }
    }

    private func post(_ e: ChangeEvent) {
        let meta = format(e)
        let content = UNMutableNotificationContent()
        content.title = meta.title
        content.body = meta.body
        content.sound = nil
        if let url = meta.url { content.userInfo = ["url": url] }
        let req = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    private struct EventMeta {
        let title: String
        let body: String
        let url: String?
    }

    private func format(_ e: ChangeEvent) -> EventMeta {
        switch e {
        case .newPRNeedsReview(let p):
            return .init(
                title: "Review requested", body: "\(p.repository) #\(p.number) — \(p.title)",
                url: p.url)
        case .reReviewRequested(let p):
            return .init(
                title: "New commits",
                body: "\(p.repository) #\(p.number) updated after your approval", url: p.url)
        case .myPRApproved(let p):
            return .init(
                title: "PR approved", body: "\(p.repository) #\(p.number) — \(p.title)", url: p.url)
        case .myPRChangesRequested(let p):
            return .init(
                title: "Changes requested", body: "\(p.repository) #\(p.number) — \(p.title)",
                url: p.url)
        case .myPRReadyToMerge(let p):
            return .init(
                title: "Ready to merge", body: "\(p.repository) #\(p.number) — \(p.title)",
                url: p.url)
        case .ciFailed(let p):
            return .init(title: "CI failed", body: "\(p.repository) #\(p.number)", url: p.url)
        case .ciRecovered(let p):
            return .init(title: "CI green", body: "\(p.repository) #\(p.number)", url: p.url)
        case .conflicts(let p):
            return .init(title: "Merge conflicts", body: "\(p.repository) #\(p.number)", url: p.url)
        case .draftReady(let p):
            return .init(
                title: "Draft ready", body: "\(p.repository) #\(p.number) — review requested",
                url: p.url)
        }
    }
}
