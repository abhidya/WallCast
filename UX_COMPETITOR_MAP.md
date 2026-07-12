# WallCast Competitor UI/UX Map

Status: Active research note
Last refreshed: 2026-06-07 (see `docs/UX_DIRECTION.md`, 2026-06-11, for the accepted
UX direction synthesized from this map plus fresh Airflow/JustStream/Beamer research)
Scope: DLNA-adjacent Mac/iOS App Store apps visible from the US store search plus the known DLNA player/server apps already named in `REQUIREMENTS.md`.

## Evidence Reviewed

Local WallCast evidence:

- `WallCast/REQUIREMENTS.md`
- `WallCast/DESIGN.md`
- `WallCast/README.md`
- `WallCast/WallCast/Views/DeviceListView.swift`
- `WallCast/WallCast/Views/NowPlayingView.swift`
- `WallCast/WallCast/Views/ServerBrowserView.swift`
- `WallCast/WallCast/Views/ContentView.swift`

External sources:

- App Store search for `dlna`: https://apps.apple.com/us/mac/search?term=dlna
- FireStream: https://apps.apple.com/us/app/firestream/id1005325119?mt=12
- Nero Receiver: https://apps.apple.com/us/app/nero-receiver/id910987416
- Elmedia Video Player: https://apps.apple.com/us/app/elmedia-video-player/id1044549675?mt=12
- A!Media Sever-DLNA,UPNP Server: https://apps.apple.com/us/app/a-media-sever-dlna-upnp-server/id1526424585?mt=12
- TV Cast for DLNA Smart TV: https://apps.apple.com/us/app/tv-cast-for-dlna-smart-tv/id978357787
- TV Cast Pro for DLNA Smart TV: https://apps.apple.com/us/app/tv-cast-pro-for-dlna-smart-tv/id1125430421
- OmniPlayer: https://apps.apple.com/us/app/omniplayer-mkv-video-player/id1470926410?mt=12
- UPnP Analyzer: https://apps.apple.com/us/app/upnp-analyzer/id1251327928?mt=12
- 8player: https://apps.apple.com/us/app/8player/id375860275
- VLC media player: https://apps.apple.com/us/app/vlc-media-player/id650377962
- JustStream: https://apps.apple.com/us/app/juststream/id1474804779?mt=12
- DLNA Browser: https://apps.apple.com/us/app/dlna-browser/id969194730

Screenshot source: Apple lookup screenshot URLs were loaded for all apps above. Screenshots were inspected locally as temporary contact sheets. Do not commit competitor screenshots into this repository; keep the durable evidence as links, page notes, and design observations.

## Competitor Archetypes

| Archetype | Apps | What screenshots show | User expectation created | Pain points / gaps |
|---|---|---|---|---|
| DLNA server setup | FireStream, A!Media | Folder/source lists, server status, device/profile panes, media-type toggles | "Point the server at folders; devices find it" | Not a sender/control-point workflow; config-heavy; value depends on profiles/transcoding |
| Receiver target | Nero Receiver | TV/tablet receiver metaphor, compatibility splash, minimal receiver screen | "Make this Mac/TV a DLNA target" | Not a sender; failure screenshots do not show diagnostics; review evidence calls out detection failures |
| Full media player with casting | Elmedia, OmniPlayer, VLC, 8player | Library grids, playlists, Now Playing controls, subtitles/speed, cast/device icons | "Manage and play all media, then optionally cast" | Broad IA; paid unlocks in some apps; casting competes with local playback complexity |
| Menu-bar streaming utility | JustStream | Compact Mac popover: displays, media list, target picker, playback controls | "Pick media or screen, choose target, control from one compact panel" | Strong compact UX, but app is not DLNA-only and uses premium streaming utility framing |
| Web-video caster | TV Cast, TV Cast Pro | Marketing panels more than workflow; phone-to-TV web/video claims | "Open browser, detect video link, cast" | Web-sniffing fragility, ads/IAP/privacy concerns, hardware remote dependency for controls |
| Diagnostic browser | DLNA Browser, UPnP Analyzer | Dense device/service/network tables, packet logs, host metadata | "Inspect network and UPnP details" | Useful for troubleshooting, not friendly first-run UX; can overwhelm normal users |

## Feature Positioning Map

| App | Role | Local file cast to renderer | Browse DLNA servers | Manual IP / diagnostics | Now Playing controls | Queue / playlist | Subtitles | Monetization / trust signal |
|---|---|---:|---:|---:|---:|---:|---:|---|
| WallCast v0.1 | Sender + control point | yes incl. local photo slideshow | yes | manual IP yes, copyable diagnostics yes | yes | Up Next + loop | search + local/downloaded load; renderer QA needed | free, open source, no tracking |
| FireStream | Server | no, serves folders | server mode | profile/status oriented | server-side only | no sender queue | server/transcode oriented | free with IAP / one-time purchase messaging |
| Nero Receiver | Receiver | no | receives from others | weak in screenshots | receiver-side only | no | depends on sender | free with IAP; privacy includes tracking usage data |
| Elmedia | Player + caster | yes | unclear from screenshots | device picker | yes | playlist | yes | free with IAP |
| A!Media | Server | no, serves folders | server mode | server URL/status | server-side only | no sender queue | no clear sender UX | paid, data not collected, last visible update 2021 |
| TV Cast | Web caster | yes via paid personal media | not primary | weak | tells users to use hardware remote | bookmarks in app | unclear | free with IAP, tracking listed |
| TV Cast Pro | Web caster | yes | not primary | weak | hardware remote pattern remains | bookmarks | unclear | paid, data collected for analytics/app functionality |
| OmniPlayer | Player + caster | yes | local/media player focus | device picker implied | yes | yes | yes | free with paid unlock notes in screenshots |
| UPnP Analyzer | Diagnostic | no | detects devices/services | strong | no | no | no | free, no current privacy detail on page |
| 8player | All-in-one mobile player | yes | yes | weak | yes | yes | yes | free with IAP, mixed ratings |
| VLC | Open player/browser | no DLNA sender focus | yes | weak | yes local playback | playlists | yes | free, open source |
| JustStream | Streaming utility | yes | not primary | target list | yes | playlist-ish media list | yes | free with IAP/subscription pattern |
| DLNA Browser | Diagnostic browser | no | discovers/browses devices | strong info, weak manual workaround | no | no | no | paid, data not collected |

## UI Map: Competitor Screens

### Server Setup Apps

Observed UI:

- Left source rail or media-type rail.
- Main folder tree or shared-folder list.
- Status area: running/stopped, client count, local URL, CPU/memory.
- Device/profile pane for compatibility.

UX shape:

```mermaid
flowchart LR
  A["Open app"] --> B["Add media folder"]
  B --> C["Server running status"]
  C --> D["Renderer discovers server"]
  D --> E["User controls playback elsewhere"]
  C --> F["Profile/transcoding settings"]
```

WallCast lesson:

- Do not copy server-first IA for v0.1. It hides the user's actual job: "make this file play on that TV."
- Borrow only the visible status idea: active local-file serving should show an obvious "serving to renderer" state, URL hidden by default, and stop cleanup.

### Full Media Player Apps

Observed UI:

- Library tabs or grids for audio/video/photos.
- Playlist/sidebar beside player.
- Cast target icon near playback controls.
- Player controls are familiar and dense: scrubber, play/pause, skip, volume, fullscreen, subtitles.

UX shape:

```mermaid
flowchart LR
  A["Open library/player"] --> B["Choose media"]
  B --> C["Play locally"]
  C --> D["Open cast target menu"]
  D --> E["Choose device"]
  E --> F["Continue controlling from Now Playing"]
```

WallCast lesson:

- WallCast should keep the player-control familiarity but avoid becoming a general local media player.
- The cast target should be visible near media choice and Now Playing, not buried behind a selected device.
- Queue is now handled as sender-first `Up Next` + Loop, not a library playlist. Photo slideshow uses sender timing for still images. Playback speed remains v0.2+ because many renderers do not expose portable speed control.

### Menu-Bar Streaming Utility

Observed UI:

- Single compact surface.
- Screen targets, media-file list, destination chooser, and controls live together.
- Strong "what is streaming where" affordance.

UX shape:

```mermaid
flowchart LR
  A["Open compact panel"] --> B["Pick screen or media"]
  B --> C["Pick receiver"]
  C --> D["Start streaming"]
  D --> E["Stop / scrub / volume in same panel"]
```

WallCast lesson:

- This is the strongest Mac-native interaction pattern for quick casting.
- WallCast's Mac layout should consider a split or compact dashboard: source on the left, renderers on the right, current session at the bottom/top.
- For iOS, the same idea becomes a two-step sheet: choose source, choose target, then Now Playing.

### Web-Video Caster Apps

Observed UI:

- Screenshots are mostly marketing panels.
- Primary promise is video link detection from a website.
- Feature text says personal media/ad blocking/bookmarks are upgrades, and control may depend on the hardware remote.

UX shape:

```mermaid
flowchart LR
  A["Open browser"] --> B["Navigate to website"]
  B --> C["App detects video URL"]
  C --> D["Tap detected link"]
  D --> E["TV pulls web video"]
  E --> F["Use TV remote for playback controls"]
```

WallCast lesson:

- Avoid this model. It creates false expectations, ad/privacy problems, and brittle extraction.
- WallCast should say "files and media servers" plainly, not "any website/video."

### Diagnostic Browsers

Observed UI:

- Dense tables of hosts, services, IPs, ports, device types, vendor data, SSDP logs.
- Useful for debugging; intimidating as default UI.

UX shape:

```mermaid
flowchart LR
  A["Scan network"] --> B["List devices/services"]
  B --> C["Inspect host"]
  C --> D["Inspect service endpoints"]
  D --> E["Copy/share diagnostics"]
```

WallCast lesson:

- A hidden "Diagnostics" view would be valuable for failures: raw LOCATION URL, device type, service URLs, last SOAP fault, last SSDP response time.
- Do not make diagnostic detail the primary experience.

## WallCast Current UI Map

Current surfaces from code:

- `DeviceListView`: first screen, quick local-file cast, quick media-server browse, grouped renderers / servers / other UPnP devices, refresh, add-by-IP, About, empty state.
- `RendererChooserView`: shared renderer picker for local files and server items, with last-used ordering, refresh, and manual-IP recovery.
- `NowPlayingView`: selected renderer view, cast local file, scrubber, play/pause, skip, stop, volume/mute, subtitle search/load.
- `ServerBrowserView`: server folder list, item selection, shared renderer chooser.
- `ContentView`: global recovery alert with Search Again/Add by IP/Diagnostics CTAs.

Current flow:

```mermaid
flowchart TD
  A["Launch WallCast"] --> B["Discover devices"]
  A --> Q["Cast Photos, Video, or Music"]
  Q --> R{"Renderer count"}
  R -->|One| D["Now Playing"]
  R -->|Multiple or none| I["Renderer chooser"]
  I --> D
  B --> C{"Choose device type"}
  C -->|Renderer| D
  D --> E["Cast local file"]
  D --> F["Transport controls"]
  C -->|Server| G["Browse folders"]
  A --> S["Browse Media Server"]
  S --> G
  G --> H["Choose media item"]
  H --> I
  B --> J["Manual add by IP"]
  B --> K["Global error alert"]
```

## UX Pain-Point Map Against WallCast

| Pain point from market | Competitor evidence | WallCast coverage | UI/UX gap to close |
|---|---|---|---|
| Device not found | Nero review, DLNA Browser review, many discovery-oriented apps | Manual add-by-IP, saved manual devices, and diagnostics exist | Make diagnostics screenshots part of release QA |
| Cast controls gated or external | TV Cast says use hardware remote; IAP-heavy category | Full controls free | Make "full controls free" visible in About/App Store copy, not in main workflow chrome |
| Broad player apps feel heavy | Elmedia/Omni/VLC/8player screenshots show large libraries and many player features | WallCast is focused | Keep home focused on "source -> target -> control" rather than library management |
| Server apps solve wrong job | FireStream/A!Media are server-first | WallCast sender/control point | App Store screenshots must show sender flows, not just network diagrams |
| Web-video casting is brittle | TV Cast browser-link model | WallCast avoids web sniffing | UI copy should explicitly say local files and DLNA servers; avoid "cast any video" wording |
| Subtitle support is often paid or unreliable | Several player/caster apps gate or overpromise subtitles | WallCast supports local sidecars plus default-on OpenSubtitles filename search, ranked matches, and Load Best without paid gates | Verify vendor behavior on real renderers before using universal subtitle claims |
| Wall display setup often requires custom servers | WallMapper-style installs usually drift into bespoke scripts or hosted control panels | WallCast imports local WallMapper mask manifests and casts readable categories without a backend | Keep device-to-video automation behind a versioned local schema |
| Troubleshooting is either absent or too technical | Nero has weak diagnostics; UPnP Analyzer/DLNA Browser are too dense | Error alerts plus compact diagnostics sheet | Add UI automation and real-device report samples |
| Trust is low in category | Tracking/IAP/subscription patterns | MIT/no tracking/no ads | Publish source link and privacy posture prominently; App Store screenshot should show "no subscription, no tracking" once, not everywhere |

## Recommended WallCast UX Direction

### Information Architecture

Recommended top-level map:

```mermaid
flowchart TD
  A["Home"] --> B["Quick Cast Local Media"]
  A --> C["Browse Media Server"]
  A --> D["Devices"]
  A --> E["Diagnostics"]
  B --> F["Choose file"]
  F --> G["Choose renderer"]
  G --> H["Now Playing"]
  C --> I["Choose server"]
  I --> J["Browse folders"]
  J --> K["Choose item"]
  K --> G
  D --> L["Renderer details / server details"]
  E --> M["Discovery log / manual IP / copy report"]
```

Why:

- Competitors either begin with library management or device/server setup. WallCast should begin with the user's job.
- Current UI begins with quick source actions, then device sections for power users and troubleshooting.
- Preserve device-first as a secondary path for power users and troubleshooting.

### Screen-Level Recommendations

Home:

- Add a primary "Cast Photos, Video, or Music" action before requiring renderer selection.
- Keep device sections below quick actions.
- Show discovery state with last scan time and count of renderers/servers found.
- Keep manual add visible, but phrase as recovery: "Add TV/projector by IP."

Choose Renderer sheet:

- Show renderer name, manufacturer/model, and "manual" badge.
- Disable unsupported destinations only with explanation.
- If no renderers exist, show manual add and refresh in the sheet.

Now Playing:

- Keep the familiar player controls already implemented.
- Add connection/session metadata below the title: target renderer, source kind, elapsed polling age.
- Keep `Up Next` hidden when empty; show only upcoming titles and a remove action.
- Keep one Loop toggle; avoid shuffle/repeat-mode complexity.
- In photo mode, hide seek/skip/volume/subtitles and show only the compact Slideshow row.

Server Browser:

- Keep recursive folder navigation.
- Keep the "Cast to..." affordance and last-renderer memory.
- Current code adds friendly recovery notices for global errors, server browsing, and subtitle setup/download failures; add UI automation next.

Diagnostics:

- Available from the toolbar and empty discovery state.
- Include last SSDP search targets, discovered LOCATION URLs, description fetch status, service URLs, last SOAP action/fault, and copy report.
- Keep raw logs collapsed by default.
- Current code implements a summary-first Diagnostics sheet with copyable report; service URL depth can expand later as vendor-profile diagnostics mature.

### App Store Screenshot Strategy

WallCast should use screenshots that prove the missing flows competitors do not show:

1. Device discovery with renderers and servers separated, plus manual add-by-IP.
2. Quick local-file cast: choose file -> choose TV/projector -> playback starts.
3. Now Playing with free pause/seek/volume controls plus Up Next/Loop.
4. Photo slideshow from local selected photos, no media server or account.
5. Optional subtitles: default-on filename search, ranked matches, Load Best, and local/download load.
6. Server browsing and "fling to renderer."
7. Failure recovery / diagnostics: "If your TV is not found, search again, add by IP, or copy diagnostics."
8. Trust screenshot: no ads, no subscription, no tracking, open source.

Avoid:

- Generic living-room stock imagery as primary proof.
- Web-video/browser-sniffing language.
- Marketing claims that cannot be validated from UI.
- Dense protocol tables as first-screen imagery.

## Implementation Backlog From UX Map

Must keep:

- Device sections and manual IP fallback.
- Now Playing controls.
- Server browsing and shared cast-to-renderer chooser.
- Zero ads/subscriptions/tracking stance.

Completed in current code:

1. Add home quick actions for "Cast Photos, Video, or Music" and "Browse Media Server."
2. Add a renderer chooser sheet reusable by local files and server items.
3. Persist the last selected renderer for faster repeat casts across launches.
4. Add failed-discovery diagnostics and copyable report.
5. Persist manual devices across launches.
6. Add optional subtitle search, ranked results, Load Best, local SRT/VTT load, and OpenSubtitles SRT download.
7. Add sender-side `Up Next` and Loop without playlist/library bloat.
8. Add sender-timed local photo slideshow with interval, photo count, previous/next, and Loop.
9. Add local WallMapper manifest import, mask availability repair, and readable category cast.

High-value next UI work:

1. Add UI automation for diagnostics and quick-cast flows.
2. Add release-candidate diagnostics screenshots from real hardware.
3. Add hardware queue/loop/slideshow transition matrix.

Later:

- Subtitle renderer compatibility profiles.
- GENA event state badges.
- Vendor profile diagnostics.
- Optional compact Mac menu-bar companion mode.
