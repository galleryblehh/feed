# Unified Feed (private project)

One native iOS app that plays Instagram Reels and TikTok videos in a single
feed, shows Instagram DMs, and sends likes/saves back to the real apps.
Built for personal use with **secondary accounts**. This breaks both platforms'
terms of service and can get accounts flagged or banned.

## How it works

- Two hidden `WKWebView`s (one per platform) stay logged in using the normal
  persistent cookie store.
- `WebEngine.fetch()` runs JavaScript `fetch()` *inside* instagram.com / tiktok.com,
  so the sites' own scripts handle cookies, fingerprinting and request signing.
- `InstagramAdapter` / `TikTokAdapter` turn the JSON into one `Video` / `Conversation`
  model. The feed interleaves both platforms.
- Videos play in a native `AVPlayer` (SwiftUI paging scroll). Likes and saves are
  optimistic and roll back if the call fails.

## Build it (needs a Mac with Xcode 15+)

### Option 1: XcodeGen (fastest)
```
brew install xcodegen
cd UnifiedFeed
xcodegen
open UnifiedFeed.xcodeproj
```

### Option 2: manual
1. Xcode > New Project > iOS App > SwiftUI, name it `UnifiedFeed`, iOS 17 minimum.
2. Delete the generated `ContentView.swift` and app file.
3. Drag every file from `Sources/` into the project (tick "Copy items").

### Run on your iPhone
1. Select the `UnifiedFeed` target > Signing & Capabilities > pick your Apple ID team.
2. Change the bundle identifier to something unique (e.g. `com.yourname.unifiedfeed`).
3. Plug in your iPhone, enable Developer Mode (Settings > Privacy & Security),
   choose the phone as the run destination, press Run.
4. Free Apple ID builds expire after 7 days (AltStore/SideStore can auto-refresh).
   A paid developer account lasts a year.

To get an `.ipa`: Product > Archive > Distribute App > Development / Ad Hoc, or
use AltStore/Sideloadly with the archived build.

## First run

1. Open the **Accounts** tab, log in to Instagram and/or TikTok, tap **Done**.
2. Go to **Feed**. Red banners show the exact error if a call fails.
3. **Inbox** shows Instagram DMs (TikTok DMs are not implemented).

## Expect to tweak the endpoints

I could not test against the live sites, so every endpoint is a best-known
guess. TikTok is the most likely to need changes. To fix a failing call:

1. iPhone: Settings > Safari > Advanced > Web Inspector ON.
2. Mac Safari: Settings > Advanced > Show Develop menu.
3. With the app running and your iPhone plugged in, open Develop > [your iPhone] >
   the instagram.com or tiktok.com page (web views are inspectable).
4. In the Network tab, use the site normally (scroll, like, open DMs) and copy the
   real URL, headers and body into the matching adapter.

Edit only `InstagramAdapter.swift` / `TikTokAdapter.swift`.

## Not included yet

- Reposting (endpoints unknown; add `setRepost` to the adapter protocol once found).
- TikTok DMs, comments, following feeds.
- Background notifications (iOS won't allow constant polling without a server).
- Videos that need extra headers: edit `VideoAssets.make` in `Playback.swift`.

## Layout

```
Sources/
  UnifiedFeedApp.swift     app entry, audio session
  Models.swift             Platform, Video, Conversation, Message
  WebEngine.swift          hidden web view + fetch() bridge
  PlatformAdapter.swift    adapter protocol
  InstagramAdapter.swift   feed, like, save, DMs
  TikTokAdapter.swift      feed, like, save
  Playback.swift           AVPlayer wrapper, cookie/Referer handling
  AppStore.swift           app state, feed + inbox view models
  Views.swift              feed, inbox, chat, accounts/login
```
