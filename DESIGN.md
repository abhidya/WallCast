# WallCast — High-Level Design & Implementation

Companion to [REQUIREMENTS.md](REQUIREMENTS.md). Describes how the v0.1 codebase works, why it's shaped that way, and how it evolves. Competitor screenshot and UX archetype research lives in [UX_COMPETITOR_MAP.md](UX_COMPETITOR_MAP.md).

## 1. System overview

WallCast is a **UPnP AV control point** plus a **media origin server**, in one app:

```
┌──────────────── iPhone / iPad / Mac ────────────────┐
│                                                     │
│  SwiftUI Views ──── CastController (@MainActor)     │
│                       │        │        │           │
│            SSDPDiscoverer  AVTransport  ContentDir  │
│             (UDP 1900)      Client       Client     │
│            OpenSubtitlesClient (optional HTTPS)      │
│            WallMapperManifest (local JSON)            │
│                  │            │  SOAP/HTTP │        │
│            LocalFileServer ───┼────────────┼──────┐ │
│             (TCP, ranges)     │            │      │ │
└───────────────────────────────┼────────────┼──────┼─┘
                                ▼            ▼      ▼
                          Renderer (TV/   Media   Renderer pulls
                          projector)      server  file bytes back
```

Three protocol roles:

1. **Discovery (SSDP):** multicast `M-SEARCH` to `239.255.255.250:1900`; devices reply unicast with a `LOCATION` URL; we fetch+parse that device-description XML to learn friendly name and service control URLs.
2. **Control (SOAP over HTTP):** `AVTransport` (SetAVTransportURI/Play/Pause/Stop/Seek/GetPositionInfo/GetTransportInfo) and `RenderingControl` (volume/mute) against renderers; `ContentDirectory` (Browse → DIDL-Lite) against servers.
3. **Media transfer (HTTP):** the renderer *pulls* media. For server items it pulls from the NAS directly. For local files, WallCast runs an embedded HTTP server with byte-range support (`206 Partial Content` — required for TV-side seeking) and DLNA hint headers (`transferMode.dlna.org`, `contentFeatures.dlna.org`).

## 2. Module design

| Module | Responsibility | Key decisions |
|---|---|---|
| `Models.swift` | Value types and pure routing policies: `DLNADevice`, `UPnPService`, `MediaItem`, `PlaybackState`, `RendererSelection`, `CastSourceRouting`, errors, UPnP time codec | Structs, `Hashable` for SwiftUI navigation; device `kind` inferred from deviceType with service-based fallback (some TVs misreport); renderer-choice sorting and source-to-renderer routing stay pure and testable |
| `SSDPDiscoverer` | M-SEARCH send + unicast response collection | `NWListener` on ephemeral UDP port + send connection pinned to same port via `requiredLocalEndpoint` — M-SEARCH replies are unicast, so the iOS multicast entitlement is not required for the common path. Each search sent twice (UDP is lossy), 3 search targets (Renderer/Server/ssdp:all) |
| `DeviceDescriptionLoader` | Fetch + parse description XML | Resolves relative `controlURL`s against `URLBase` or the description URL; collects services from root *and* embedded sub-devices (depth tracking) |
| `HTTPClient` | Narrow HTTP seam | One interface used by SOAP and device-description fetches; `URLSessionHTTPClient` is the production adapter, while localhost e2e tests still exercise the real network stack |
| `DeviceProbe` | Manual add-by-IP probing | Normalizes input, generates common device-description URL candidates, rejects non-UPnP responses through `DeviceDescriptionLoader` |
| `SOAPClient` | Generic SOAP 1.1 invoke | Single entry point; response flattened to `[tag: text]`; HTTP ≥400 + fault body → typed `soapFault`. XML escaping is centralized here |
| `MediaResourceDescriptor` | Renderer-facing media metadata | Owns MIME, UPnP class, protocolInfo, DLNA content-feature strings, and optional sidecar subtitle metadata so renderer compatibility rules live in one module |
| `AVTransportClient` | Renderer control point | Stateless struct per call; builds DIDL-Lite metadata (some TVs refuse to play without it), including common subtitle hint namespaces when present; aggregates 4 SOAP calls into one `PlaybackState` snapshot |
| `ContentDirectoryClient` | Server browsing | `Browse(BrowseDirectChildren)`; the DIDL payload arrives XML-escaped inside `<Result>` — parsed in a second pass (`DIDLParser`) |
| `LocalFileServer` | Serve picked local files to the LAN | Raw `NWConnection` HTTP: GET/HEAD, Range parsing, 256 KB chunked streaming (no whole-file memory load), UUID path tokens, LAN IP via `getifaddrs` preferring `en*`; also serves local/downloaded subtitle sidecars while casting |
| `PlaybackQueue` | Upcoming media + loop progression rules | Pure module with small interface: enqueue/remove/clear/advance. It knows local/server item titles and media icons, while renderer commands stay in `CastingSession` |
| `PhotoSlideshow` | Photo batch deck + interval policy | Pure module with a tiny interface: enable/disable, clamp interval, keep current index/count, decide when a multi-photo selection should run as a slideshow, and move previous/next. Timer and renderer side effects stay in `CastController` |
| `OpenSubtitlesClient` | Optional subtitle search/download | User-supplied API key and credentials only; builds cache-friendly filename queries that remove common release tags/groups, keeps filename auto-search default-on but user-disableable, sends official headers, logs in for download tokens, follows returned session base hosts, decodes flexible JSON/quota fields, and ranks results by filename match, trusted source, hash/exact markers, downloads, ratings, and machine-translation penalties |
| `OpenSubtitlesCredentialStore` | Optional subtitle password persistence | Native Keychain adapter stores the user's OpenSubtitles password by username; a tiny store interface keeps controller tests deterministic and avoids putting the password in UserDefaults |
| `WallMapperManifest` | Local WallMapper manifest import | Decodes `wall -> category -> mask paths` JSON, resolves paths relative to the manifest or a chosen folder, preserves unavailable masks for repair UI, and exposes readable mask URLs as photo-deck cast input |
| `RecoverySuggestion` + copy policies | Friendly error recovery and human-first labels | Pure policy values map raw discovery, manual-add, cast/control, server-browse, and subtitle failures into short user-facing titles/messages/CTAs, and pin primary labels like `Browse Shared Media`, `Add TV Manually`, and `Use Best Match`; raw protocol detail stays in Diagnostics |
| `CastingSession` | Active cast lifecycle | Owns local-file server lifetime, security-scoped file access, subtitle sidecar application, renderer transport commands, stop cleanup, 1 Hz playback polling, repeated-poll-failure reporting, and current-resource resume |
| `DiagnosticsReport` | Copyable troubleshooting state | Records scan times, SSDP targets, LOCATION URLs, description fetch status, device counts, and recent discovery/control/server failures without storing local file paths |
| `WallCastPersistence` | Local recovery-state persistence | Saves only manually added devices and preferred renderer ID as local JSON in UserDefaults; corrupt data falls back to empty state |
| `UpNext` | Up Next queue + slideshow deck + progression | Value type owning both so deck/queue reconciliation is internal; the single answer to "what plays next?" |
| `SubtitleState` | Subtitle display state | Value type with named transitions; the search/login/download orchestration stays on `CastController` |
| `DeviceList` | Discovered/manual device collection | Value type owning scan-clear, LOCATION dedupe, and merge/sort rules |
| `SubtitleSearch` | Filename cleanup + ranking + auto-search policy | Pure, no networking; the most-tested subtitle logic, split from the network shell |
| `WallMapperProjectLoader` | Project import + folder-availability decision | Decode + error-copy + availability logic split out of `DeviceListView` |
| `CastController` | `@MainActor ObservableObject` state holder | Owns the value types above as `@Published` state plus cross-cutting side effects (scan timer, subtitle network orchestration, diagnostics, renderer selection) and the injectable collaborators used by controller-level tests |
| Views | `ContentView` (root navigation + shared recovery/manual-add prompt), `DeviceListView` (home quick actions + sections + empty state), `RendererChooserView` (shared target picker + recovery), `DiagnosticsView` (summary-first report + Details toggle + copy action), `NowPlayingView` (state-gated cast/playback/subtitle controls with filename query and ranked matches), `ServerBrowserView` (recursive navigation), `WallMapperManifestView` (project review + folder repair + category cast), `AboutView` | Views stay effect-light; casting, discovery, queue/slideshow, diagnostics, manifest import, and playback effects go through the controller. CTA visibility and project review copy are pinned by small pure policies. |

### Why these choices

- **No dependencies.** Every DLNA Swift library is semi-abandoned; the protocol subset we need is small. Zero deps = trivial audits, no supply-chain risk, easy App Store review.
- **Stateless protocol clients, deep queue/slideshow modules, stateful session/controller split.** SOAP calls are independent request/response; keeping clients as structs makes them testable. Queue/loop/slideshow rules live in pure modules. Long-lived playback/file-serving state lives in `CastingSession`; SwiftUI-facing state stays in `CastController`.
- **Polling over GENA eventing (v0.1).** GENA requires running a callback HTTP server and per-service subscriptions with renewal; many renderers implement it badly. Polling at 1 Hz is crude but universally compatible. Eventing is the v0.2 upgrade.
- **Pull-based local casting.** Letting the renderer pull over HTTP (vs. pushing) is what the protocol expects and what makes TV-side seek work — provided range requests are honored, which is exactly what competitors botched ("stuck converting", broken seek).

## 3. Concurrency model

- UI + `CastController` + `CastingSession`: main actor.
- Network.framework callbacks: dedicated dispatch queues (`wallcast.ssdp`, `wallcast.httpserver`), hopping to main via `DispatchQueue.main.async` / `MainActor.run` at the boundary.
- SOAP/HTTP fetches: `async/await` URLSession.
- Polling: a cancellable `Task` loop (1 s sleep), cancelled on stop.
- Swift 5 language mode. Known Swift-6-strict gaps: closure isolation on `onLocation`, listener handler retain cycles — documented in README limitations.

## 4. Security & privacy

- App Sandbox on macOS (network client+server, user-selected read-only files).
- iOS: `NSLocalNetworkUsageDescription` set; multicast entitlement optional for the M-SEARCH path, recommended for production discovery reliability.
- File server: serves only explicitly registered files under UUID tokens; LAN-only exposure window while casting; stopped (and security-scoped access released) on Stop.
- No analytics, no third-party SDKs, no network calls except user-initiated LAN traffic and optional user-configured OpenSubtitles subtitle search/download. WallMapper manifest import is local JSON/file access only. No OpenSubtitles API key or shared credential is bundled in source; the user's OpenSubtitles password is stored in Keychain, not UserDefaults.

## 5. Testing strategy

| Layer | Approach | Where |
|---|---|---|
| Pure logic + controller state | XCTest unit tests (time codec, SSDP parse, MIME, device kind, escaping, renderer selection rules, queue/loop/slideshow deck progression, recovery suggestions, human-first UI copy policy, diagnostics report rules, local persistence, controller discovery/manual-add/cast state, renderer `STOPPED` queue advance, reconnect/resume recovery, and fake-sleeper slideshow timers through fakes, Now Playing/WallMapper UI policy, OpenSubtitles filename/auto-search/ranking/best-downloadable/settings/login/download/password-store rules, WallMapper manifest parsing/path repair rules) | `UnitTests.swift`, `PlaybackQueueTests.swift`, `SlideshowDeckTests.swift` |
| XML parsing | Fixture-based tests using realistic Samsung/MiniDLNA-style documents, incl. escaped-DIDL and SOAP-fault cases | `ParserTests.swift` |
| Protocol e2e | `MockUPnPDevice` — an in-process HTTP server impersonating a renderer/server; real URLSession + SOAP + parser/probe code paths exercised end-to-end; request bodies/headers/subtitle DIDL hints and manual-add description probing asserted | `MockUPnPDevice.swift`, `E2ETests.swift` |
| File serving | Real `LocalFileServer` hit over localhost: 200/206/404/416, range math including suffix ranges, DLNA headers | `E2ETests.swift` |
| UI smoke | macOS XCUITest launches deterministic empty-discovery/about/manual-add/diagnostics/subtitle/recovery-notice/quick-cast states and asserts first-run quick actions, empty recovery CTAs, inline recovery notice CTAs, human manual-add prompt copy, About trust/no-paid-gates copy, Diagnostics summary/details/copy behavior, quick-cast single-renderer bypass, multi-renderer chooser, and OpenSubtitles filename-query/ranked-list/Best Match/Load/Use Best Match loading | `WallCastUITests.swift` |
| Trust claims | Static XCTest scans for StoreKit, ad/analytics/tracking SDKs, hard-coded remote hosts outside the explicit OpenSubtitles endpoints, paywall copy, and cast caps; UI smoke asserts About shows no ads, no subscriptions/IAP, no tracking, free controls, and open-source posture without paid-gate copy | `PrivacyAndProductClaimTests.swift`, `WallCastUITests.swift` |
| Not automatable | Real-TV compatibility (vendor quirks), multicast discovery on real networks | manual hardware checklist |

Run: `⌘U` or `xcodebuild test -project WallCast.xcodeproj -scheme WallCast -destination 'platform=macOS'`.

Verified in the 2026-06-08 architecture-refactor run: 157 non-UI macOS tests + 9 UI smoke tests passed with Xcode 26.4 on macOS 26.5 (`xcodebuild test -destination 'platform=macOS'`). The `wallmapper` Python library's pure cores pass 5 tests (`python3 -m unittest discover -s wallmapper/tests -t .`). iOS build was not verified in this environment because the iOS 26.4 platform is not installed.

## 6. Implementation roadmap

**v0.2 — robustness:** GENA event subscriptions (replaces polling); hardware-verified reconnect/queue/loop/slideshow matrices; renderer-specific subtitle compatibility profiles. (The `CastController` god-object has since been split into value-type modules — `UpNext`, `SubtitleState`, `DeviceList` — and pure policies; see `docs/adr/0003` and `0004`. Promoting those to service objects that also own the injection seams remains a possible later step.)

**v0.3 — breadth:** DLNA server mode (share folders, reuse `LocalFileServer` + new ContentDirectory responder); SMB browsing; per-vendor renderer profiles (LG/Samsung/Sonos quirks table); Swift 6 strict concurrency.

**v1.0 — WallMapper integration:** per-wall device→video auto-play mappings from a versioned manifest schema; "black screen broadcast" to all renderers; multi-renderer synchronized start for multi-wall installations. The current app already imports the existing `wallmapper/manifest.py` mask JSON for local review and category mask casting.

## 7. App Store packaging

Covered in [README.md](README.md#app-store-packaging-checklist): bundle ID/team, icons, local-network usage string (done), optional multicast entitlement request, sandbox entitlements (done), "Data Not Collected" privacy label, source link in listing.
