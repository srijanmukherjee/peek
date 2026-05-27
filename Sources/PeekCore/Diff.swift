import Foundation

public enum Diff {
    /// Compute events by comparing current PRs to previously stored snapshots.
    /// `seeded` = false on very first run → suppress events (just seed state).
    public static func events(
        current: [PullRequest],
        previous: [String: PRSnapshot],
        seeded: Bool
    ) -> [ChangeEvent] {
        guard seeded else { return [] }
        var events: [ChangeEvent] = []

        for pr in current {
            let prev = previous[pr.id]

            // new PR that needs my review
            if prev == nil, pr.reviewRequestedFromMe, !pr.isDraft {
                events.append(.newPRNeedsReview(pr))
            }

            // re-review: I approved before, head SHA moved
            if let prev,
                prev.myReviewState == .approved,
                prev.headOID != pr.headOID,
                !pr.isMine
            {
                events.append(.reReviewRequested(pr))
            }

            // my PR transitions
            if pr.isMine, let prev {
                if prev.reviewDecision != .approved, pr.reviewDecision == .approved {
                    events.append(.myPRApproved(pr))
                }
                if prev.reviewDecision != .changesRequested, pr.reviewDecision == .changesRequested
                {
                    events.append(.myPRChangesRequested(pr))
                }
                if !isReady(prev: prev), isReady(current: pr) {
                    events.append(.myPRReadyToMerge(pr))
                }
            }

            // CI transitions (any PR I care about)
            if let prev {
                if prev.checksState != .failure && prev.checksState != .error,
                    pr.checksState == .failure || pr.checksState == .error
                {
                    events.append(.ciFailed(pr))
                }
                if prev.checksState == .failure || prev.checksState == .error,
                    pr.checksState == .success
                {
                    events.append(.ciRecovered(pr))
                }
                if prev.mergeable != .conflicting, pr.mergeable == .conflicting {
                    events.append(.conflicts(pr))
                }
                if prev.isDraft, !pr.isDraft, pr.reviewRequestedFromMe {
                    events.append(.draftReady(pr))
                }
            }
        }
        return events
    }

    private static func isReady(current pr: PullRequest) -> Bool {
        pr.reviewDecision == .approved && pr.checksState == .success && pr.mergeable == .mergeable
            && !pr.isDraft
    }
    private static func isReady(prev s: PRSnapshot) -> Bool {
        s.reviewDecision == .approved && s.checksState == .success && s.mergeable == .mergeable
            && !s.isDraft
    }
}
