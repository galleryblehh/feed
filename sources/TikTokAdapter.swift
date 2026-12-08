import Foundation

/// NOTE: TikTok is the fragile one. Requests need signing (X-Bogus, msToken...).
/// Because calls run inside the real tiktok.com page, the site's own JS *may*
/// sign them automatically, but this is unverified. If calls return empty or
/// 403, watch the Network tab on tiktok.com/foryou and copy the exact query
/// string TikTok uses. DMs are not implemented in this version.
@MainActor
final class TikTokAdapter: PlatformAdapter {
    let platform: Platform = .tiktok
    let engine: WebEngine
    private let base = "https://www.tiktok.com"

    init(engine: WebEngine) { self.engine = engine }

    private func commonQuery() async -> String {
        var q = "aid=1988&app_language=en&app_name=tiktok_web&browser_language=en-US"
        q += "&browser_name=Mozilla&browser_online=true&browser_platform=MacIntel"
        q += "&channel=tiktok_web&device_platform=web_pc&focus_state=true&from_page=fyp"
        q += "&is_fullscreen=false&is_page_visible=true&language=en&os=mac"
        q += "&screen_height=900&screen_width=1440&tz_name=Africa%2FJohannesburg"
        if let ms = await engine.cookie("msToken") { q += "&msToken=\(ms)" }
        return q
    }

    func nextVideos() async throws -> [Video] {
        let url = "\(base)/api/recommend/item_list/?\(await commonQuery())&count=8"
        let r = try await engine.fetch(url, headers: ["Accept": "application/json"])
        try r.requireOK()
        let json = try r.json()
        return jsonArray(json["itemList"]).compactMap(parse)
    }

    private func parse(_ item: [String: Any]) -> Video? {
        guard let id = jsonString(item["id"]),
              let video = jsonDict(item["video"]),
              let play = (video["playAddr"] as? String) ?? (video["downloadAddr"] as? String),
              !play.isEmpty,
              let url = URL(string: play)
        else { return nil }

        let author = jsonDict(item["author"])
        let stats = jsonDict(item["stats"])
        return Video(
            id: "tiktok:\(id)",
            platform: .tiktok,
            nativeID: id,
            videoURL: url,
            thumbURL: (video["cover"] as? String).flatMap(URL.init(string:)),
            author: (author?["uniqueId"] as? String) ?? "unknown",
            caption: (item["desc"] as? String) ?? "",
            likeCount: jsonInt(stats?["diggCount"]) ?? 0,
            liked: (item["digged"] as? Bool) ?? false,
            saved: (item["collected"] as? Bool) ?? false
        )
    }

    func setLike(_ video: Video, _ on: Bool) async throws {
        let url = "\(base)/api/commit/item/digg/?\(await commonQuery())&item_id=\(video.nativeID)&type=\(on ? 1 : 0)"
        let r = try await engine.fetch(url, method: "POST")
        try r.requireOK()
    }

    func setSave(_ video: Video, _ on: Bool) async throws {
        // Best guess at the "favourite/collect" endpoint; verify in dev tools.
        let url = "\(base)/api/item/collect/?\(await commonQuery())&item_id=\(video.nativeID)&action=\(on ? 1 : 0)"
        let r = try await engine.fetch(url, method: "POST")
        try r.requireOK()
    }

    func inbox() async throws -> [Conversation] {
        throw EngineError.unsupported("TikTok messages")
    }

    func messages(in conversation: Conversation) async throws -> [Message] {
        throw EngineError.unsupported("TikTok messages")
    }

    func send(_ text: String, to conversation: Conversation) async throws {
        throw EngineError.unsupported("TikTok messages")
    }
}
