import Testing
import Foundation
@testable import PeekCore

@Suite struct DiffTests {
    @Test func firstRunSeedsNoEvents() {
        let pr = makePR(id: 1, reviewRequested: true)
        let events = Diff.events(current: [pr], previous: [:], seeded: false)
        #expect(events.isEmpty)
    }

    @Test func newPRNeedsReviewEmits() {
        let pr = makePR(id: 1, reviewRequested: true)
        let events = Diff.events(current: [pr], previous: [:], seeded: true)
        #expect(events.count == 1)
        if case .newPRNeedsReview = events.first { } else { Issue.record("wrong event: \(events)") }
    }

    @Test func reReviewAfterApprovalEmitsOnNewHead() {
        let prev = PRSnapshot(from: makePR(id: 1, head: "abc", myReview: .approved))
        let curr = makePR(id: 1, head: "def", myReview: .approved)
        let events = Diff.events(current: [curr], previous: [curr.id: prev], seeded: true)
        #expect(events.contains { if case .reReviewRequested = $0 { true } else { false } })
    }

    @Test func approvalOnMyPR() {
        let prev = PRSnapshot(from: makePR(id: 1, mine: true, decision: .reviewRequired))
        let curr = makePR(id: 1, mine: true, decision: .approved)
        let events = Diff.events(current: [curr], previous: [curr.id: prev], seeded: true)
        #expect(events.contains { if case .myPRApproved = $0 { true } else { false } })
    }

    private func makePR(
        id: Int,
        mine: Bool = false,
        reviewRequested: Bool = false,
        decision: ReviewDecision? = nil,
        checks: ChecksState = .none,
        mergeable: Mergeable = .unknown,
        draft: Bool = false,
        head: String = "sha",
        myReview: ReviewState? = nil
    ) -> PullRequest {
        PullRequest(
            number: id, title: "PR \(id)", url: "https://example.test/\(id)",
            repository: "acme/widget", author: mine ? "me" : "alice",
            isDraft: draft,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 100),
            mergeable: mergeable, reviewDecision: decision, checksState: checks,
            headOID: head, reviewRequestedFromMe: reviewRequested,
            isMine: mine, myReviewState: myReview)
    }
}
