import Foundation

public struct Sections: Sendable {
    public let needsMyReview: [PullRequest]
    public let myOpen: [PullRequest]
    public let readyToMerge: [PullRequest]
    public let recent: [PullRequest]
    public let ignored: [PullRequest]

    public init(
        prs: [PullRequest], ignoredIDs: Set<String> = [], query: String = "", now: Date = Date()
    ) {
        let rawQ = query.trimmingCharacters(in: .whitespaces).lowercased()
        let q = rawQ.hasPrefix("@") ? String(rawQ.dropFirst()) : rawQ
        let visible = prs.filter { !ignoredIDs.contains($0.id) }
            .filter { pr in
                guard !q.isEmpty else { return true }
                return pr.title.lowercased().contains(q)
                    || pr.repository.lowercased().contains(q)
                    || pr.author.lowercased().contains(q)
                    || "#\(pr.number)".contains(q)
                    || "\(pr.number)".contains(q)
            }
        let needs = visible.filter {
            $0.reviewRequestedFromMe && !$0.isDraft && !$0.isMine
                && $0.myReviewState != .approved
        }
        self.needsMyReview = needs.sorted { $0.updatedAt > $1.updatedAt }

        let mine = visible.filter { $0.isMine }
        self.myOpen = mine.sorted { $0.updatedAt > $1.updatedAt }

        self.readyToMerge = mine.filter {
            $0.reviewDecision == .approved && $0.checksState == .success
                && $0.mergeable == .mergeable && !$0.isDraft
        }.sorted { $0.updatedAt > $1.updatedAt }

        let oneHourAgo = now.addingTimeInterval(-3600)
        self.recent = visible.filter { $0.updatedAt > oneHourAgo }
            .sorted { $0.updatedAt > $1.updatedAt }

        self.ignored = prs.filter { ignoredIDs.contains($0.id) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    public var actionableCount: Int { needsMyReview.count + readyToMerge.count }
}

extension PullRequest {
    /// Short label for menu bar title.
    public var menuBarLabel: String {
        let repoShort = repository.split(separator: "/").last.map(String.init) ?? repository
        return "\(repoShort) #\(number)"
    }
}
