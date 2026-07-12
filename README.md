<div align="center">

<img src="docs/screenshots/why-different.png" alt="WallCast — free, open-source casting for TVs and projectors" width="300" />

# WallCast

### Cast to your TV or projector. Free, open-source, no strings.

**Send local video, photos, music, your screen, or a live link to any DLNA/UPnP TV, projector, or Chromecast — with every transport control unlocked, forever.**

[![License: MIT](https://img.shields.io/badge/License-MIT-F4C542.svg?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS-3B82F6?style=flat-square)](#quick-start)
[![Swift](https://img.shields.io/badge/Swift-5%20%2F%206-orange?style=flat-square&logo=swift)](#building)
[![Tests](https://img.shields.io/badge/tests-313%20passing-brightgreen?style=flat-square)](#testing)
[![No tracking](https://img.shields.io/badge/tracking-zero-brightgreen?style=flat-square)](#the-difference)
[![Price](https://img.shields.io/badge/price-%240%20forever-brightgreen?style=flat-square)](#the-difference)

[![Download for macOS](https://img.shields.io/badge/%E2%AC%87%EF%B8%8F_Download_for_macOS-WallCast.dmg-55D987?style=for-the-badge)](https://github.com/abhidya/WallCast/releases/latest/download/WallCast.dmg)

<br/>

<img src="docs/screenshots/launcher.png" alt="WallCast launcher — cast media, share screen, queue a folder, open a WallMapper project, cast a link, or browse IPTV" width="760" />

</div>

---

## The difference

The App Store DLNA category is a graveyard of apps that charge a **weekly subscription** for a free LAN protocol, hide pause and seek behind a paywall, play ads before your video, or rug-pull lifetime buyers into subscriptions. There is no free, open-source DLNA **sender** on the App Store (VLC only *browses*). WallCast is the fix — built after reading the 1-star reviews of every paid competitor.

| 1-star pain point in paid apps | WallCast |
| --- | --- |
| Pause / seek / volume behind a paywall | ✅ Every transport control free, forever |
| Weekly subs · lifetime rug-pulls | ✅ No monetization. MIT licensed |
| "Can't find my TV" | ✅ SSDP **and** Chromecast mDNS discovery, plus manual add-by-IP fallback |
| Casting ads instead of your video | ✅ No browser sniffing — casts *your* files & servers |
| Tracking you for ad networks | ✅ Zero data collected. No SDKs, no analytics |
| Abandonware | ✅ Open source — anyone can fork and maintain it |

> Not a wrapper around someone else's SDK. WallCast is a from-scratch UPnP/DLNA control point **and** a range-capable media origin server, in one native SwiftUI app — no dependencies, no SPM packages, pure Foundation / Network / SwiftUI.

## What you can cast

- 🎬 **Local video, audio & photos** — an embedded HTTP server with byte-range support means **seeking actually works** on the TV
- 🖥️ **Your screen or a single window** — turn any wall into a second display
- 📁 **A whole folder** — enqueue every playable file at once
- 🔗 **A direct link or live stream** — `.mp4`, HLS `.m3u8` (e.g. Kick), IPTV `.m3u` playlists browsable by group
- 🖼️ **A sender-timed slideshow** — pick photos, set the interval, loop
- 🗂️ **A WallMapper project** — review walls and cast readable categories as a photo deck, no account or cloud upload
- 📡 **Shared media** on your network — NAS, Plex, Twonky, MiniDLNA, FireStream — fling any item to any renderer

## Every control, unlocked

Play · pause · stop · ±15s skip · seek slider · volume · mute · `Up Next` queue with one-tap Loop · tap any queue item to jump · **Autocast** (a renderer that drops and reappears resumes automatically) · reconnect-and-resume after interruptions · optional **OpenSubtitles** search (cleans release names, ranks results, Use Best Match, or load your own SRT — password saved in Keychain, never sent anywhere else).

See [FEATURES.md](FEATURES.md) for the complete feature matrix, including why AirPlay, Chromecast, and provider-app (Netflix/YouTube) casting are constrained by their vendors.

## Quick start

```bash
git clone https://github.com/abhidya/WallCast.git
cd WallCast
open WallCast.xcodeproj
```

1. Open in **Xcode 16 or later**.
2. Under **Signing & Capabilities**, pick your team (bundle ID `org.wallmapper.WallCast` — change to your own).
3. Choose **My Mac** and hit Run. *(macOS only today — the UI uses Mac-native AppKit affordances; an iOS port is planned.)*

No dependencies to fetch. It just builds.

### Distribution flavors

- **Direct download** — default `WallCast` scheme / `Release` configuration. Includes AirPlay 1.
- **Mac App Store** — shared `WallCast-MAS` scheme, which archives with the `Release-MAS`
  configuration. That configuration defines the `MAS_BUILD` compilation condition, compiling
  out all AirPlay code (Apple's proprietary protocol — see
  [ADR-0006](docs/adr/0006-airplay-chromecast-constraints.md)). Always archive with this
  scheme when submitting to the App Store.

## Testing

```bash
xcodebuild test -scheme WallCast -destination 'platform=macOS'
```

**313 tests passing**, zero warnings — pure-logic units (queue/loop, SSDP, MIME, subtitle ranking, device rules), parser fixtures over real device-description / DIDL / SOAP XML, an in-process UPnP device impersonator for end-to-end cast/browse flows, range-serving server E2E tests, token-gated screen-stream auth, and UI smoke tests that assert the trust copy carries no paid gates. What automated tests **can't** cover — live SSDP multicast, real-renderer subtitle display, OpenSubtitles account limits — is called out honestly in [Known limitations](#known-limitations).

## Privacy

Zero data collected. No accounts (except optional OpenSubtitles, your choice, password in Keychain). No cloud. No analytics or ad SDKs — enforced by tests that fail the build if StoreKit, tracking SDKs, or hard-coded remote hosts sneak in. Your files are served over your LAN via unguessable one-time tokens and only while a cast is active. See [`PrivacyInfo.xcprivacy`](WallCast/PrivacyInfo.xcprivacy).

## Known limitations

- **macOS only today.** The Xcode target is `SUPPORTED_PLATFORMS = macosx`; an iOS port needs UI-layer work (8 files use AppKit directly — panels, pasteboard, menu bar extra, ScreenCaptureKit) plus the multicast entitlement.
- Playback position is **polled** (1 Hz), not pushed — GENA event subscriptions aren't implemented yet.
- SSDP is IPv4-only (M-SEARCH; NOTIFY broadcasts aren't listened to).
- Anyone on your LAN holding an active cast URL can fetch that file while it's playing (URLs use unguessable one-time tokens).
- Renderer subtitle display remains vendor-specific; OpenSubtitles has its own account/API limits.
- Compiles in Swift 5 mode; Swift 6 strict concurrency needs a handful of annotations.

## App Store packaging checklist

- [ ] Enroll in the Apple Developer Program, set `DEVELOPMENT_TEAM`, and register (or change) `PRODUCT_BUNDLE_IDENTIFIER`
- [x] App icons in `Assets.xcassets/AppIcon` (all mac sizes + 1024 marketing) — generated procedurally by `scripts/generate_appicon.py`; rerun it after tweaking if you want different art
- [x] Local network: `NSLocalNetworkUsageDescription` (build settings) and `NSBonjourServices` (`_googlecast._tcp`, `_airplay._tcp` in `SupportingFiles.plist`)
- [x] Export compliance: `ITSAppUsesNonExemptEncryption = NO` (OS-provided TLS only)
- [x] macOS sandbox entitlements (network client/server, user-selected files, bookmarks) in `WallCast/WallCast.entitlements`; privacy manifest in `PrivacyInfo.xcprivacy`
- [x] `Release-MAS` configuration + shared `WallCast-MAS` scheme define `MAS_BUILD` (AirPlay excluded per ADR-0006)
- [x] Verify Chromecast media casting on real hardware (link cast auto-routed to a Living Room TV Chromecast with live transport controls)
- [ ] Verify screen cast against real hardware before submitting (reviewers test; broken features → Guideline 2.1 rejection)
- [x] Privacy policy ([docs/PRIVACY.md](docs/PRIVACY.md)) and support page ([docs/SUPPORT.md](docs/SUPPORT.md)) — use their GitHub URLs in App Store Connect
- [ ] Screenshots (≥1280×800; shot list in [docs/APP_STORE_METADATA.md](docs/APP_STORE_METADATA.md)) — listing copy, keywords, age-rating and review notes are drafted there too
- [ ] Archive with **WallCast-MAS** → Validate → Distribute → App Store Connect; price Free; privacy questionnaire: "Data Not Collected"
- [ ] Publish the source (GitHub) and link it in the App Store description — it's your differentiator
- [ ] **Multicast entitlement (iOS, future):** M-SEARCH replies are unicast and usually work without it, but for reliable discovery on all networks request `com.apple.developer.networking.multicast` from Apple: https://developer.apple.com/contact/request/networking-multicast — then add it to an iOS entitlements file

## Architecture

A `@MainActor` `CastController` sits over small, individually-tested value-type modules — `UpNext` (queue + slideshow), `DeviceList`, `SubtitleState`, and pure policies — with side-effecting collaborators (the range server, subtitle network, Keychain) injected behind seams for testability.

```
WallCast/
├── Core/            SSDP discovery · SOAP/AVTransport control · range-capable
│                    LocalFileServer · queue & slideshow policies · subtitle
│                    search/ranking · WallMapper project loader · CastController
├── Views/           SwiftUI: launcher, device list, now playing, browser, about
└── (Tests)          units · XML parsers · in-process UPnP device · E2E cast flow
```

## License

[MIT](LICENSE) — free to use, fork, and ship. Part of the [WallMapper](../README.md) project.

<div align="center">
<br/>
<strong>No ads. No subscriptions. No tracking. Just casting.</strong>
</div>
