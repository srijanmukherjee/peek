import Foundation

public protocol GHClientProtocol: Sendable {
    func viewerLogin() async throws -> String
    func fetchInvolvedPRs(viewer: String) async throws -> [PullRequest]
}

public struct GHClient: GHClientProtocol {
    public init() {}

    public func viewerLogin() async throws -> String {
        let out = try await runGH(["api", "user", "--jq", ".login"])
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func fetchInvolvedPRs(viewer: String) async throws -> [PullRequest] {
        let query = Self.graphQLQuery
        let out = try await runGH(["api", "graphql", "-f", "query=\(query)"])
        let data = Data(out.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let resp = try decoder.decode(GraphQLResponse.self, from: data)
        return resp.data.search.nodes.compactMap { $0.toPullRequest(viewer: viewer) }
    }

    private func runGH(_ args: [String]) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            proc.arguments = ["gh"] + args
            let stdout = Pipe()
            let stderr = Pipe()
            proc.standardOutput = stdout
            proc.standardError = stderr
            try proc.run()
            proc.waitUntilExit()
            let outData = stdout.fileHandleForReading.readDataToEndOfFile()
            let errData = stderr.fileHandleForReading.readDataToEndOfFile()
            guard proc.terminationStatus == 0 else {
                let msg = String(data: errData, encoding: .utf8) ?? "<no stderr>"
                throw GHError.commandFailed(status: Int(proc.terminationStatus), stderr: msg)
            }
            return String(data: outData, encoding: .utf8) ?? ""
        }.value
    }

    static let graphQLQuery = """
    {
      search(query: "involves:@me is:open is:pr", type: ISSUE, first: 50) {
        nodes {
          ... on PullRequest {
            number title url isDraft createdAt updatedAt mergeable reviewDecision
            repository { nameWithOwner }
            author { login }
            reviewRequests(first: 20) { nodes { requestedReviewer { ... on User { login } } } }
            commits(last: 1) { nodes { commit {
              oid
              statusCheckRollup { state }
            }}}
            reviews(last: 50) { nodes { state author { login } submittedAt } }
          }
        }
      }
    }
    """
}

public enum GHError: Error, LocalizedError {
    case commandFailed(status: Int, stderr: String)
    case decodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .commandFailed(let s, let e): "gh exited \(s): \(e)"
        case .decodingFailed(let m): "decode failed: \(m)"
        }
    }
}

// MARK: - GraphQL decoding

private struct GraphQLResponse: Decodable {
    let data: SearchData
    struct SearchData: Decodable { let search: SearchNodes }
    struct SearchNodes: Decodable { let nodes: [PRNode] }
}

private struct PRNode: Decodable {
    let number: Int?
    let title: String?
    let url: String?
    let isDraft: Bool?
    let createdAt: Date?
    let updatedAt: Date?
    let mergeable: String?
    let reviewDecision: String?
    let repository: Repo?
    let author: Author?
    let reviewRequests: ReviewRequests?
    let commits: Commits?
    let reviews: Reviews?

    struct Repo: Decodable { let nameWithOwner: String }
    struct Author: Decodable { let login: String? }
    struct ReviewRequests: Decodable {
        let nodes: [Node]
        struct Node: Decodable {
            let requestedReviewer: Reviewer?
            struct Reviewer: Decodable { let login: String? }
        }
    }
    struct Commits: Decodable {
        let nodes: [Node]
        struct Node: Decodable {
            let commit: Commit
            struct Commit: Decodable {
                let oid: String
                let statusCheckRollup: Rollup?
                struct Rollup: Decodable { let state: String }
            }
        }
    }
    struct Reviews: Decodable {
        let nodes: [Node]
        struct Node: Decodable {
            let state: String
            let author: Author?
            let submittedAt: Date?
            struct Author: Decodable { let login: String? }
        }
    }

    func toPullRequest(viewer: String) -> PullRequest? {
        guard let number, let title, let url, let createdAt, let updatedAt,
              let repository, let isDraft else { return nil }

        let author = author?.login ?? "unknown"
        let mergeable = Mergeable(rawValue: self.mergeable ?? "UNKNOWN") ?? .unknown
        let decision = self.reviewDecision.flatMap(ReviewDecision.init(rawValue:))
        let head = commits?.nodes.first?.commit
        let oid = head?.oid ?? ""
        let checks = ChecksState(rawValue: head?.statusCheckRollup?.state ?? "NONE") ?? .none

        let requested = reviewRequests?.nodes.compactMap { $0.requestedReviewer?.login } ?? []
        let reviewRequestedFromMe = requested.contains(viewer)

        let isMine = author == viewer

        // my latest review state
        let myReviews = (reviews?.nodes ?? [])
            .filter { $0.author?.login == viewer }
            .sorted { ($0.submittedAt ?? .distantPast) < ($1.submittedAt ?? .distantPast) }
        let myReviewState = myReviews.last.flatMap { ReviewState(rawValue: $0.state) }

        return PullRequest(
            number: number, title: title, url: url,
            repository: repository.nameWithOwner, author: author,
            isDraft: isDraft, createdAt: createdAt, updatedAt: updatedAt,
            mergeable: mergeable, reviewDecision: decision, checksState: checks,
            headOID: oid, reviewRequestedFromMe: reviewRequestedFromMe, isMine: isMine,
            myReviewState: myReviewState
        )
    }
}
