import Foundation

/// NOTE: These are Instagram's web-app private endpoints as I know them.
/// They are NOT guaranteed to be current. Open instagram.com in Safari/Chrome
/// dev tools, watch the Network tab, and adjust paths/params if a call fails.
@MainActor
final class InstagramAdapter: PlatformAdapter {
    let platform: Platform = .instagram
    let engine: WebEngine
    private var cursor: String?
    private let base = "https://www.instagram.com"

    init(engine: WebEngine) { self.engine = engine }

    private func headers() async -> [String: String] {
        var h = [
            "X-IG-App-ID": "936619743392459",
            "X-Requested-With": "XMLHttpRequest",
            "X-ASBD-ID": "129477",
            "X-IG-WWW-Claim": "0",
            "Accept": "*/*"
        ]
        if let csrf = await engine.cookie("csrftoken") { h["X-CSRFToken"] = csrf }
        return h
    }

    // MARK: feed

    func nextVideos() async throws -> [Video] {
        var form = ["container_module": "clips_tab", "page_size": "8"]
        if let cursor { form["max_id"] = cursor }

        let r = try await engine.fetch("\(base)/api/v1/clips/discover/",
                                       method: "POST",
                                       headers: await headers(),
                                       form: form)
        try r.requireOK()
        let json = try r.json()
        cursor = jsonString(jsonDict(json["paging_info"])?["max_id"])
        return jsonArray(json["items"]).compactMap { parse(jsonDict($0["media"])) }
    }

    private func parse(_ m: [String: Any]?) -> Video? {
        guard let m,
              let pk = jsonString(m["pk"]) ?? jsonString(m["id"]),
              let urlString = jsonArray(m["video_versions"]).first?["url"] as? String,
              let url = URL(string: urlString)
        else { return nil }

        let thumb = jsonArray(jsonDict(m["image_versions2"])?["candidates"]).first?["url"] as? String
        return Video(
            id: "instagram:\(pk)",
            platform: .instagram,
            nativeID: pk,
            videoURL: url,
            thumbURL: thumb.flatMap(URL.init(string:)),
            author: (jsonDict(m["user"])?["username"] as? String) ?? "unknown",
            caption: (jsonDict(m["caption"])?["text"] as? String) ?? "",
            likeCount: jsonInt(m["like_count"]) ?? 0,
            liked: (m["has_liked"] as? Bool) ?? false,
            saved: false
        )
    }

    // MARK: actions

    func setLike(_ video: Video, _ on: Bool) async throws {
        let r = try await engine.fetch("\(base)/api/v1/web/likes/\(video.nativeID)/\(on ? "like" : "unlike")/",
                                       method: "POST", headers: await headers())
        try r.requireOK()
    }

    func setSave(_ video: Video, _ on: Bool) async throws {
        let r = try await engine.fetch("\(base)/api/v1/web/save/\(video.nativeID)/\(on ? "save" : "unsave")/",
                                       method: "POST", headers: await headers())
        try r.requireOK()
    }

    // MARK: direct messages

    func inbox() async throws -> [Conversation] {
        let r = try await engine.fetch(
            "\(base)/api/v1/direct_v2/inbox/?persistentBadging=true&folder=&limit=20&thread_message_limit=1",
            headers: await headers())
        try r.requireOK()
        let json = try r.json()
        let threads = jsonArray(jsonDict(json["inbox"])?["threads"])
        return threads.compactMap { t in
            guard let id = jsonString(t["thread_id"]) else { return nil }
            let users = jsonArray(t["users"]).compactMap { $0["username"] as? String }
            let title = (t["thread_title"] as? String) ?? users.joined(separator: ", ")
            let last = jsonArray(t["items"]).first
            let micro = Double(jsonString(t["last_activity_at"]) ?? "") ?? 0
            return Conversation(
                id: "instagram:\(id)",
                platform: .instagram,
                threadID: id,
                title: title.isEmpty ? "Conversation" : title,
                lastMessage: (last?["text"] as? String) ?? "[media]",
                date: micro > 0 ? Date(timeIntervalSince1970: micro / 1_000_000) : nil,
                unread: (jsonInt(t["read_state"]) ?? 0) > 0
            )
        }
    }

    func messages(in conversation: Conversation) async throws -> [Message] {
        let r = try await engine.fetch(
            "\(base)/api/v1/direct_v2/threads/\(conversation.threadID)/?limit=40",
            headers: await headers())
        try r.requireOK()
        let json = try r.json()
        let thread = jsonDict(json["thread"]) ?? [:]
        let me = jsonString(thread["viewer_id"])
        return jsonArray(thread["items"]).compactMap { item in
            guard let id = jsonString(item["item_id"]) else { return nil }
            let micro = Double(jsonString(item["timestamp"]) ?? "") ?? 0
            return Message(
                id: id,
                text: (item["text"] as? String) ?? "[\(jsonString(item["item_type"]) ?? "media")]",
                isMine: jsonString(item["user_id"]) == me,
                date: micro > 0 ? Date(timeIntervalSince1970: micro / 1_000_000) : nil
            )
        }.reversed()
    }

    func send(_ text: String, to conversation: Conversation) async throws {
        let ctx = String(Int(Date().timeIntervalSince1970 * 1000)) + String(Int.random(in: 100_000...999_999))
        let r = try await engine.fetch(
            "\(base)/api/v1/direct_v2/threads/broadcast/text/",
            method: "POST",
            headers: await headers(),
            form: [
                "action": "send_item",
                "thread_id": conversation.threadID,
                "text": text,
                "client_context": ctx,
                "offline_threading_id": ctx
            ])
        try r.requireOK()
    }
}
