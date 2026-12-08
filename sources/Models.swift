import Foundation

enum Platform: String, CaseIterable, Hashable, Identifiable {
    case instagram, tiktok

    var id: String { rawValue }
    var label: String { self == .instagram ? "Instagram" : "TikTok" }
    var short: String { self == .instagram ? "IG" : "TT" }
    var homeURL: URL {
        URL(string: self == .instagram ? "https://www.instagram.com/" : "https://www.tiktok.com/")!
    }
    var loginURL: URL {
        URL(string: self == .instagram ? "https://www.instagram.com/accounts/login/" : "https://www.tiktok.com/login")!
    }
    var cookieDomain: String { self == .instagram ? "instagram.com" : "tiktok.com" }
}

struct Video: Identifiable, Equatable {
    let id: String            // "instagram:123"
    let platform: Platform
    let nativeID: String
    let videoURL: URL
    let thumbURL: URL?
    let author: String
    let caption: String
    var likeCount: Int
    var liked: Bool
    var saved: Bool
}

struct Conversation: Identifiable, Hashable {
    let id: String
    let platform: Platform
    let threadID: String
    let title: String
    var lastMessage: String
    var date: Date?
    var unread: Bool
}

struct Message: Identifiable, Hashable {
    let id: String
    let text: String
    let isMine: Bool
    let date: Date?
}

// MARK: - JSON helpers

func jsonString(_ x: Any?) -> String? {
    if let s = x as? String { return s }
    if let n = x as? NSNumber { return n.stringValue }
    return nil
}

func jsonInt(_ x: Any?) -> Int? {
    if let n = x as? NSNumber { return n.intValue }
    if let s = x as? String { return Int(s) }
    return nil
}

func jsonDict(_ x: Any?) -> [String: Any]? { x as? [String: Any] }
func jsonArray(_ x: Any?) -> [[String: Any]] { (x as? [[String: Any]]) ?? [] }
