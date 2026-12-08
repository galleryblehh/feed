import Foundation
import SwiftUI

@MainActor
final class AppStore: ObservableObject {
    let engines: [Platform: WebEngine]
    let adapters: [any PlatformAdapter]
    let feed: FeedViewModel
    let inbox: InboxViewModel
    @Published var loggedIn: [Platform: Bool] = [:]

    init() {
        let ig = WebEngine(platform: .instagram)
        let tt = WebEngine(platform: .tiktok)
        engines = [.instagram: ig, .tiktok: tt]
        let list: [any PlatformAdapter] = [InstagramAdapter(engine: ig), TikTokAdapter(engine: tt)]
        adapters = list
        feed = FeedViewModel(adapters: list)
        inbox = InboxViewModel(adapters: list)
    }

    func adapter(for p: Platform) -> any PlatformAdapter {
        adapters.first { $0.platform == p }!
    }

    func boot() async {
        for e in engines.values { e.start() }
        await refreshLoginState()
        await feed.refill()
    }

    func refreshLoginState() async {
        for a in adapters { loggedIn[a.platform] = await a.isLoggedIn() }
    }

    func finishedLogin(_ p: Platform) async {
        engines[p]?.reload()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await refreshLoginState()
        await feed.refill()
    }
}

// MARK: - Feed

@MainActor
final class FeedViewModel: ObservableObject {
    @Published var videos: [Video] = []
    @Published var error: String?
    @Published var isLoading = false

    private let adapters: [any PlatformAdapter]
    private var seen = Set<String>()

    init(adapters: [any PlatformAdapter]) { self.adapters = adapters }

    private func adapter(_ p: Platform) -> (any PlatformAdapter)? {
        adapters.first { $0.platform == p }
    }

    /// Pull one batch from each logged-in platform and interleave them.
    func refill() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        var batches: [[Video]] = []
        for a in adapters {
            guard await a.isLoggedIn() else { continue }
            do {
                batches.append(try await a.nextVideos())
            } catch {
                self.error = "\(a.platform.label): \(error.localizedDescription)"
            }
        }

        var merged: [Video] = []
        var i = 0
        while batches.contains(where: { i < $0.count }) {
            for b in batches where i < b.count { merged.append(b[i]) }
            i += 1
        }
        videos += merged.filter { seen.insert($0.id).inserted }
    }

    func prefetchIfNeeded(currentID: String?) {
        guard let currentID, let idx = videos.firstIndex(where: { $0.id == currentID }) else { return }
        if idx >= videos.count - 3 { Task { await refill() } }
    }

    func toggleLike(_ v: Video) async {
        guard let i = videos.firstIndex(where: { $0.id == v.id }), let a = adapter(v.platform) else { return }
        let on = !videos[i].liked
        videos[i].liked = on
        videos[i].likeCount += on ? 1 : -1
        do {
            try await a.setLike(videos[i], on)
        } catch {
            if let j = videos.firstIndex(where: { $0.id == v.id }) {
                videos[j].liked = !on
                videos[j].likeCount += on ? -1 : 1
            }
            self.error = "Like failed: \(error.localizedDescription)"
        }
    }

    func toggleSave(_ v: Video) async {
        guard let i = videos.firstIndex(where: { $0.id == v.id }), let a = adapter(v.platform) else { return }
        let on = !videos[i].saved
        videos[i].saved = on
        do {
            try await a.setSave(videos[i], on)
        } catch {
            if let j = videos.firstIndex(where: { $0.id == v.id }) { videos[j].saved = !on }
            self.error = "Save failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - Inbox

@MainActor
final class InboxViewModel: ObservableObject {
    @Published var conversations: [Conversation] = []
    @Published var error: String?
    @Published var isLoading = false

    private let adapters: [any PlatformAdapter]
    init(adapters: [any PlatformAdapter]) { self.adapters = adapters }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        var all: [Conversation] = []
        var errors: [String] = []
        for a in adapters {
            guard await a.isLoggedIn() else { continue }
            do { all += try await a.inbox() }
            catch { errors.append("\(a.platform.label): \(error.localizedDescription)") }
        }
        conversations = all.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        error = errors.isEmpty ? nil : errors.joined(separator: "\n")
    }
}
