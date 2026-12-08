import Foundation

/// One adapter per platform. When a site changes its private endpoints,
/// this is the only layer you need to touch.
@MainActor
protocol PlatformAdapter: AnyObject {
    var platform: Platform { get }
    var engine: WebEngine { get }

    func isLoggedIn() async -> Bool
    func nextVideos() async throws -> [Video]
    func setLike(_ video: Video, _ on: Bool) async throws
    func setSave(_ video: Video, _ on: Bool) async throws

    func inbox() async throws -> [Conversation]
    func messages(in conversation: Conversation) async throws -> [Message]
    func send(_ text: String, to conversation: Conversation) async throws
}

extension PlatformAdapter {
    func isLoggedIn() async -> Bool {
        await engine.cookie("sessionid") != nil
    }
}
