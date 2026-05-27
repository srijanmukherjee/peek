import Foundation

public struct PullRequest: Codable, Identifiable, Hashable, Sendable {
    public let number: Int
    public let title: String
    public let url: String
    public let repository: String  // "owner/repo"
    public let author: String
    public let isDraft: Bool
    public let createdAt: Date
    public let updatedAt: Date
    public let mergeable: Mergeable
    public let reviewDecision: ReviewDecision?
    public let checksState: ChecksState
    public let headOID: String  // latest commit SHA
    public let reviewRequestedFromMe: Bool
    public let isMine: Bool
    public let myReviewState: ReviewState?  // my own latest review on this PR

    public var id: String { "\(repository)#\(number)" }

    public init(
        number: Int, title: String, url: String, repository: String, author: String,
        isDraft: Bool, createdAt: Date, updatedAt: Date,
        mergeable: Mergeable, reviewDecision: ReviewDecision?, checksState: ChecksState,
        headOID: String, reviewRequestedFromMe: Bool, isMine: Bool,
        myReviewState: ReviewState?
    ) {
        self.number = number
        self.title = title
        self.url = url
        self.repository = repository
        self.author = author
        self.isDraft = isDraft
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.mergeable = mergeable
        self.reviewDecision = reviewDecision
        self.checksState = checksState
        self.headOID = headOID
        self.reviewRequestedFromMe = reviewRequestedFromMe
        self.isMine = isMine
        self.myReviewState = myReviewState
    }
}

public enum Mergeable: String, Codable, Sendable {
    case mergeable = "MERGEABLE"
    case conflicting = "CONFLICTING"
    case unknown = "UNKNOWN"
}

public enum ReviewDecision: String, Codable, Sendable {
    case approved = "APPROVED"
    case changesRequested = "CHANGES_REQUESTED"
    case reviewRequired = "REVIEW_REQUIRED"
}

public enum ChecksState: String, Codable, Sendable {
    case success = "SUCCESS"
    case pending = "PENDING"
    case failure = "FAILURE"
    case error = "ERROR"
    case none = "NONE"
}

public enum ReviewState: String, Codable, Sendable {
    case approved = "APPROVED"
    case changesRequested = "CHANGES_REQUESTED"
    case commented = "COMMENTED"
    case dismissed = "DISMISSED"
    case pending = "PENDING"
}

/// Persisted state per PR, used to diff between polls.
public struct PRSnapshot: Codable, Sendable {
    public let id: String
    public let updatedAt: Date
    public let reviewDecision: ReviewDecision?
    public let checksState: ChecksState
    public let mergeable: Mergeable
    public let isDraft: Bool
    public let headOID: String
    public let myReviewState: ReviewState?

    public init(from pr: PullRequest) {
        self.id = pr.id
        self.updatedAt = pr.updatedAt
        self.reviewDecision = pr.reviewDecision
        self.checksState = pr.checksState
        self.mergeable = pr.mergeable
        self.isDraft = pr.isDraft
        self.headOID = pr.headOID
        self.myReviewState = pr.myReviewState
    }
}

public struct PersistedState: Codable, Sendable {
    public var snapshots: [String: PRSnapshot]
    public var lastPollAt: Date?
    public var viewer: String?  // gh login
    public var ignoredIDs: Set<String>

    public init(
        snapshots: [String: PRSnapshot] = [:],
        lastPollAt: Date? = nil,
        viewer: String? = nil,
        ignoredIDs: Set<String> = []
    ) {
        self.snapshots = snapshots
        self.lastPollAt = lastPollAt
        self.viewer = viewer
        self.ignoredIDs = ignoredIDs
    }

    enum CodingKeys: String, CodingKey { case snapshots, lastPollAt, viewer, ignoredIDs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snapshots = try c.decodeIfPresent([String: PRSnapshot].self, forKey: .snapshots) ?? [:]
        lastPollAt = try c.decodeIfPresent(Date.self, forKey: .lastPollAt)
        viewer = try c.decodeIfPresent(String.self, forKey: .viewer)
        ignoredIDs = try c.decodeIfPresent(Set<String>.self, forKey: .ignoredIDs) ?? []
    }
}

public enum ChangeEvent: Equatable, Sendable {
    case newPRNeedsReview(PullRequest)
    case reReviewRequested(PullRequest)  // new commit after my approval
    case myPRApproved(PullRequest)
    case myPRChangesRequested(PullRequest)
    case myPRReadyToMerge(PullRequest)
    case ciFailed(PullRequest)
    case ciRecovered(PullRequest)
    case conflicts(PullRequest)
    case draftReady(PullRequest)
}
