# App Store Connect metadata — WallCast (macOS)

Draft listing content, ready to paste into App Store Connect. Character limits are noted;
everything here fits them. Apple's metadata rules forbid references to other apps or their
pricing, so this copy describes WallCast only.

## Identity

| Field | Value |
|---|---|
| Name (30 max) | `WallCast` |
| Subtitle (30 max) | `Cast to TVs and projectors` |
| Bundle ID | `org.wallmapper.WallCast` (register, or change to a domain you own) |
| Primary category | Utilities |
| Secondary category | Photo & Video |
| Price | Free |
| License | MIT (open source) |

## Promotional text (170 max, can change without review)

> Cast videos, music, photos, and live streams from your Mac to smart TVs and projectors over DLNA. Free and open source — every feature included, nothing to unlock.

## Description (4000 max)

> WallCast sends your media to the big screen. It discovers DLNA/UPnP smart TVs, projectors, consoles, and receivers on your network and casts to them — your local files, your media-server libraries, or direct stream links — with full transport controls, queues, subtitles, and no account required.
>
> EVERYTHING INCLUDED, NOTHING TO UNLOCK
> WallCast is free, open-source software. No ads, no subscriptions, no in-app purchases, no tracking. Play, pause, seek, and volume are not premium features — they're just features.
>
> CAST FROM ANYWHERE
> • Local files: video, audio, and photos, served straight from your Mac with seeking that works
> • Media servers: browse NAS, Plex, MiniDLNA, and other DLNA libraries and fling items to any renderer
> • Links and live streams: paste a direct media URL or an HLS stream and it plays
> • IPTV playlists: import M3U files or URLs, browse channels by group, and save subscriptions
> • Your screen: cast any display or window to renderers on your network
>
> A REAL PLAYER, NOT JUST A FLINGER
> • Up Next queue with drag-to-reorder, shuffle, repeat, search, sort, and M3U export
> • Photo slideshows with intervals and loop
> • Resume where you left off, auto-reconnect when a renderer drops, and transfer a cast between devices mid-play
> • Subtitles: automatic sidecar detection, drag-and-drop subtitle files, optional OpenSubtitles search with your own account, and timing offset controls
> • Menu bar controls, system media keys, Shortcuts/Siri intents, URL scheme automation, and keyboard shortcuts throughout
>
> FINDS YOUR TV
> Discovery uses standard SSDP, with a manual add-by-IP fallback for networks that block multicast — plus a copyable, redacted Diagnostics report when something needs troubleshooting.
>
> HONEST BY DESIGN
> WallCast never pretends. DRM services (Netflix, Disney+, and similar) and proprietary casting protocols can't be cast by third-party apps, so WallCast tells you that clearly instead of failing silently. The full source code is public — audit it, fork it, or contribute.
>
> Requires a DLNA/UPnP-capable renderer (most smart TVs and projectors) or a Chromecast on the same local network.

## Keywords (100 max, comma-separated)

`dlna,upnp,cast,tv,projector,media,m3u,iptv,playlist,subtitles,slideshow,nas,plex,stream,queue` (94 chars)

## URLs

| Field | Value |
|---|---|
| Support URL | `https://github.com/abhidya/WallCast/blob/main/docs/SUPPORT.md` |
| Marketing URL (optional) | `https://github.com/abhidya/WallCast` |
| Privacy Policy URL | `https://github.com/abhidya/WallCast/blob/main/docs/PRIVACY.md` |

## App Privacy questionnaire

- Data collection: **Data Not Collected** (no analytics, no identifiers, no developer servers; OpenSubtitles is optional, user-keyed, and direct from the user's Mac).
- Privacy manifest is already in the app bundle (`PrivacyInfo.xcprivacy`).

## Age rating questionnaire

Answer **None/No** to all content descriptors (violence, mature themes, gambling, etc.),
**No** to unrestricted web access (WallCast is not a browser), **No** to user-generated
content social features (the jam queue is LAN-only, invisible to the developer, and not a
social network). Expected rating: **4+**.

## Export compliance

`ITSAppUsesNonExemptEncryption = NO` is set in the Info.plist — the app uses only
OS-provided TLS. No export documentation needed.

## Review notes (paste into "Notes" for App Review)

> WallCast is a DLNA/UPnP control point. Real casting requires a compatible renderer or
> Chromecast on the same LAN as the review Mac.
>
> REVIEW DEMO MODE
> 1. Launch WallCast.
> 2. Choose Help > Open Review Demo, or open `wallcast://demo` on the review Mac.
> 3. A separate, clearly labelled Review Demo window opens with pre-populated simulated
>    renderers, Now Playing state, Up Next items, subtitle results, and Diagnostics.
> 4. Sample media link:
>    https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8
>
> Demo devices are explicitly marked simulated and do not claim real hardware playback.
> The physical-hardware video below demonstrates the real pairing and casting workflow:
> <INSERT PHYSICAL MAC + RENDERER DEMO VIDEO URL>
>
> • No account is needed for any feature. The optional OpenSubtitles integration requires
>   the reviewer's own free OpenSubtitles API key; all other features work without it.
> • IPTV/M3U support plays only playlists the user supplies. WallCast bundles no channels
>   and refuses DRM provider URLs (Netflix, YouTube, Disney+, etc.) with an explanatory
>   error instead of attempting to play them.
> • This build excludes AirPlay entirely (compiled out via the MAS build configuration).
> • Screen casting requests the standard Screen Recording permission and streams only to
>   user-selected devices on the local network.
> • `com.apple.security.network.server` is required because WallCast starts an embedded
>   LAN HTTP listener when the user casts a local file, delivers a screen-cast stream, or
>   enables the optional Jam page. Compatible TVs request those streams directly from the
>   Mac. WallCast also listens for SSDP discovery responses from local renderers.
> • The app collects no data and uses no developer-operated cloud service. Its only server
>   is the temporary on-device LAN listener described above; source: https://github.com/abhidya/WallCast

## Screenshots

Accepted sizes: 1280×800, 1440×900, 2560×1600, or 2880×1800. Suggested set:

Captured from the current source-equivalent macOS build:

- `docs/screenshots/app-review/review-demo-2560x1600.png` — accepted 2560×1600 size, clearly labelled simulated review environment. Suitable for App Review evidence; do not present it as physical-hardware playback.

The public store screenshot set remains incomplete and should be captured after the physical-renderer rehearsal:

1. Device list with discovered renderers + "Cast a Link" quick actions (hero shot)
2. Now Playing: artwork header, transport controls, Up Next queue with thumbnails
3. Server browser with artwork, kind filter, and sort menu
4. IPTV playlist browser grouped by channel category
5. Subtitle search results with Best Match
6. Menu bar extra with volume slider and transport controls

## Remaining pre-submission checklist (things not in this repo)

1. Apple Developer Program enrollment; set `DEVELOPMENT_TEAM`; register the bundle ID.
2. Take the screenshots above.
3. Verify Chromecast and screen cast on real hardware (reviewers test what the listing claims).
4. Archive with the **WallCast-MAS** scheme → Validate → upload.
