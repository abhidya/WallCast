# WallCast Requirements & Feature Spec

Derived from a survey of every significant DLNA app on the iOS/Mac App Store (June 2026), their store listings, ratings, and 1-star review themes. Sources: App Store pages for FireStream, A!Media Server, TV Cast (Nero), TV Cast for DLNA (2kit), DLPlay, DLNA Browser, 8player, JustStream, Elmedia, VLC; JustUseApp/Trustpilot/Google Play review mining; reddit/forum threads.

## 1. Existing-app feature matrix

| Feature | FireStream | A!Media | Nero TV Cast | 2kit TV Cast | 8player | JustStream | Elmedia | VLC | **WallCast v0.1** |
|---|---|---|---|---|---|---|---|---|---|
| Discover renderers (SSDP) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ | ✓ |
| Cast local files to renderer | ✗ (server) | ✗ | $ | $ | ✓ | ✓ (20-min cap) | ✓ (5-min cap) | ✗ | ✓ free |
| Browse DLNA media servers | n/a | n/a | ✓ | ✗ | ✓ | ✗ | ✗ | ✓ | ✓ |
| Fling server item → renderer | ✗ | ✗ | ✓ | ✗ | ✓ | ✗ | ✗ | ✗ | ✓ |
| Pause/seek/volume controls | n/a | n/a | ✓ | **$2.99 IAP** | ✓ | ✓ | ✓ | n/a | ✓ free |
| Manual add-by-IP fallback | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✓ |
| Be a DLNA server | ✓ | ✓ | ✗ | ✗ | ✗ | partial | partial | ✗ | ✗ (roadmap) |
| Transcoding | ✓ | ✗ | ✓ (buggy) | ✗ | ✗ | ✓ | ✓ | n/a | ✗ (roadmap) |
| Subtitles | ✓ | ✗ | $ | $ | ✓ | ✓ | ✓ | ✓ | OpenSubtitles search + local/downloaded SRT load; renderer support varies |
| Photo slideshow | ✓ | ✗ | ✓ | $ | ✓ | ✗ | ✗ | ✗ | local photo deck + timer + loop |
| WallMapper manifest import | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | local JSON import + mask-category cast |
| Queue / playlist | ✗ | ✗ | ✓ | ✗ | ✓ | ✓ | ✗ | ✓ | Up Next + loop |
| No ads | ✓ | ✓ | ✗ | ✗ | ✓ | ✓ | ✓ | ✓ | ✓ |
| No subscription | one-time $40 | $1.99 | **$2.99/wk** | IAP stack | $9.99/yr | $9.99/yr | $19.95 | free | **free** |
| No tracking | ✓ | ✓ | ✗ (ad data) | ✗ (location/ads) | ? | ? | ? | ✓ | ✓ |
| Open source | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✓ | ✓ |
| Actively maintained | ✓ | ✗ (2021) | ✓ | ✗ (2024) | ✓ | ✓ | ✓ | ✓ | — |

($ = paid add-on; n/a = not applicable to app type)

## 2. Review-derived requirements

Each requirement traces to a recurring 1-star complaint observed across the category.

| ID | Complaint evidence | Requirement | Status |
|---|---|---|---|
| R1 | "pause is a separate $2.99 purchase" (2kit); 5/20-min caps (Elmedia/JustStream) | All transport controls (play/pause/stop/seek/volume/mute) free, no time caps | ✓ v0.1 |
| R2 | "$2.99/week", "paid then asked to pay again" (Nero); lifetime→sub rug-pull (8player, 2.8★) | No IAP, no subscription, no paid tiers — MIT licensed | ✓ v0.1 |
| R3 | "can't find my TV", breaks after iOS/TV updates (all apps) | SSDP discovery **plus** manual add-by-IP fallback probing common description paths/ports | ✓ v0.1 |
| R4 | Stuck "converting…" (Nero); seek fails on TVs | Serve local files with HTTP byte-range support so renderer-side seek works without transcoding | ✓ v0.1 |
| R5 | "casts the ad instead of the video" (browser-sniffing apps) | No web-sniffing model; cast only user-selected files and server items | ✓ v0.1 (by design) |
| R6 | Tracking for ad networks (Nero, 2kit) | Zero data collection; App Store privacy label "Data Not Collected" | ✓ v0.1 |
| R7 | Abandoned apps (ArkMC, MCPlayer delisted; A!Media 2021) | Open source so the community can maintain it | ✓ v0.1 |
| R8 | Dropped connections, no resume | Position polling + reconnect/resume logic | partial (polling + reconnect/resume ✓, hardware QA ✗) |
| R9 | Format failures on picky renderers | DLNA protocolInfo/contentFeatures headers; honest unsupported-format errors; later: optional transcoding | partial |
| R10 | Subtitle complaints ($ add-ons, broken) | Default-on OpenSubtitles filename search with release-name cleanup, ranked results, Load Best, local SRT/VTT loading, Keychain-saved user password, and user-account SRT download; renderer display still needs hardware QA | partial |
| R11 | "no playback controls in app; pausing kills the cast" (2kit) | In-app Now Playing screen bound to renderer state | ✓ v0.1 |
| R12 | Clone/scam apps with fake ratings | Publish source link in App Store description; reproducible builds | release checklist |
| R13 | "playlist/loop missing" for wall-display and long-session use | Up Next queue for local files/server items plus one Loop toggle; renderer transition behavior still needs hardware QA | partial |
| R14 | "photo slideshow locked/paid" and family/wall-display photo rotation needs | Sender-timed local photo slideshow from multi-select with photo count, previous/next controls, interval control, Loop, and no media server/account/backend | partial |
| R15 | WallMapper display workflow needs local project setup without a hosted control server | Import local `wallmapper/manifest.py` JSON, show walls/categories, flag unavailable mask files, repair by choosing a folder, and cast readable mask categories through the existing photo-deck path | partial |

## 3. Praise-derived features (what users love in 4–5★ reviews)

- "Set up and working in 2 minutes" (FireStream) → zero-config: open app → devices appear → tap → cast
- Multi-source aggregation (8player: DLNA+SMB+cloud) → roadmap: SMB browsing
- Wide device compatibility lists → maintain per-vendor quirk profiles over time
- Responsive developer support → GitHub issues, public roadmap

## 4. Prioritized backlog (MoSCoW)

**Must (v0.1 — shipped in code):** SSDP discovery; manual IP add; saved manual devices and last renderer; copyable diagnostics; friendly recovery prompts with CTAs; playback reconnect/resume after polling interruption; cast local video/audio/photo; queue + loop; local photo slideshow deck; WallMapper manifest import/review/folder repair/mask-category cast; optional OpenSubtitles default-on filename search/ranked list/Load Best/download with user credentials and Keychain-saved password; local SRT/VTT load; browse servers; fling server items; full transport controls; volume/mute; position polling; no monetization/tracking.

**Should (v0.2):** hardware-verified reconnect/queue/loop/slideshow compatibility matrices; renderer-specific subtitle compatibility profiles; GENA eventing instead of polling.

**Could (v0.3+):** DLNA server mode (share local folders); SMB client; per-vendor renderer profiles; tvOS receiver app; optional on-device transcoding (VideoToolbox); WallMapper auto-play integration (per-wall device→video mappings, black-screen broadcast to all renderers).

**Won't (ever):** ads, subscriptions, paid feature gates, analytics/tracking, web-page video sniffing, DRM circumvention.
