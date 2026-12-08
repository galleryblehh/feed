import SwiftUI
import AVFoundation
import WebKit

enum VideoAssets {
    /// CDN links (especially TikTok's) usually need the session cookies and a Referer.
    @MainActor
    static func make(_ v: Video) async -> AVURLAsset {
        let all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let cookies = all.filter { $0.domain.contains(v.platform.cookieDomain) }
        let options: [String: Any] = [
            "AVURLAssetHTTPCookiesKey": cookies,
            "AVURLAssetHTTPHeaderFieldsKey": [
                "Referer": v.platform.homeURL.absoluteString,
                "User-Agent": desktopUserAgent
            ]
        ]
        return AVURLAsset(url: v.videoURL, options: options)
    }
}

@MainActor
final class PlayerController: ObservableObject {
    let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var loadedID: String?

    func load(_ v: Video) async {
        guard loadedID != v.id else { return }
        loadedID = v.id
        let asset = await VideoAssets.make(v)
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)

        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.player.seek(to: .zero)
                self?.player.play()
            }
        }
    }

    func unload() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        loadedID = nil
    }

    func play() { player.play() }
    func pause() { player.pause() }
    func toggle() {
        if player.timeControlStatus == .paused { player.play() } else { player.pause() }
    }
}

final class PlayerUIView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.backgroundColor = .black
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {}
}
