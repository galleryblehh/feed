import WebKit
import UIKit

enum EngineError: LocalizedError {
    case http(Int, String)
    case badJSON(String)
    case unsupported(String)
    case notLoggedIn

    var errorDescription: String? {
        switch self {
        case .http(let code, let body): return "HTTP \(code): \(body.prefix(160))"
        case .badJSON(let s): return "Unexpected response: \(s.prefix(160))"
        case .unsupported(let s): return "Not supported yet: \(s)"
        case .notLoggedIn: return "Not logged in"
        }
    }
}

let desktopUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"

struct HTTPResult {
    let status: Int
    let text: String

    func json() throws -> [String: Any] {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw EngineError.badJSON(text) }
        return obj
    }

    func requireOK() throws {
        guard (200..<300).contains(status) else { throw EngineError.http(status, text) }
    }
}

/// A hidden, logged-in browser that runs `fetch()` from inside the real site.
/// The site's own JavaScript (request signing, fingerprinting) runs naturally,
/// and the persistent cookie store keeps you logged in.
@MainActor
final class WebEngine: NSObject, WKNavigationDelegate {
    let platform: Platform
    let webView: WKWebView
    private var loaded = false

    init(platform: Platform) {
        self.platform = platform
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()          // shared, persistent cookies
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.preferredContentMode = .desktop
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1280, height: 800), configuration: cfg)
        super.init()
        webView.customUserAgent = desktopUserAgent
        webView.navigationDelegate = self
        webView.isInspectable = true               // Safari > Develop > [your iPhone]
    }

    func start() {
        attachHidden()
        reload()
    }

    func reload() {
        loaded = false
        webView.load(URLRequest(url: platform.homeURL))
    }

    /// WebKit throttles web views that aren't in a window, so park it behind the UI.
    private func attachHidden() {
        guard webView.superview == nil else { return }
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        if let window {
            webView.alpha = 0.01
            webView.isUserInteractionEnabled = false
            window.insertSubview(webView, at: 0)
        } else {
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                self.attachHidden()
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
    }

    private func waitUntilLoaded() async {
        for _ in 0..<100 {           // up to ~20s
            if loaded { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    // MARK: cookies

    func cookies() async -> [HTTPCookie] {
        let all = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        return all.filter { $0.domain.contains(platform.cookieDomain) }
    }

    func cookie(_ name: String) async -> String? {
        await cookies().first(where: { $0.name == name })?.value
    }

    // MARK: fetch from inside the page

    func fetch(_ url: String,
               method: String = "GET",
               headers: [String: String] = [:],
               form: [String: String]? = nil) async throws -> HTTPResult {
        await waitUntilLoaded()

        var hdrs = headers
        var body: Any = NSNull()
        if let form {
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            body = comps.percentEncodedQuery ?? ""
            hdrs["Content-Type"] = "application/x-www-form-urlencoded"
        }

        let js = """
        const opts = { method: method, headers: headers, credentials: 'include' };
        if (body !== null) { opts.body = body; }
        const r = await fetch(url, opts);
        const t = await r.text();
        return { status: r.status, text: t };
        """

        let result = try await webView.callAsyncJavaScript(
            js,
            arguments: ["url": url, "method": method, "headers": hdrs, "body": body],
            in: nil,
            contentWorld: .page
        )
        guard let dict = result as? [String: Any],
              let status = (dict["status"] as? NSNumber)?.intValue,
              let text = dict["text"] as? String
        else { throw EngineError.badJSON("no result from page") }
        return HTTPResult(status: status, text: text)
    }
}
