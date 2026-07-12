# WallCast UX Direction — "The Cast Deck"

Status: Accepted design direction
Date: 2026-06-11
Inputs: `USER_STORIES.md`, `REQUIREMENTS.md`, `UX_COMPETITOR_MAP.md` (2026-06-07 screenshot
survey of 13 App Store apps), fresh June 2026 web research on Airflow, JustStream, Beamer,
and the App Store "cast to TV" category, and the current view code
(`DeviceListView` 1,103 lines / `NowPlayingView` 1,285 lines).

## 1. Who the customer is

Three personas, in priority order. Every screen decision below is graded against them.

**P1 — The burned casual caster.** Non-technical. Has a file (or a link), has a TV,
has deleted two apps that charged $9.99/week for the pause button and one that never
found the TV. Job: *make this file play on that TV in under 30 seconds.* Tolerates
zero setup, reads zero docs. Judges the app in the first 90 seconds.

**P2 — The ambient display operator (the WallMapper persona).** Runs projector walls and
looping decks: photo slideshows, video loops, IPTV channels, multi-hour sessions. Job:
*set up a loop and walk away.* Values: queue persistence, autocast after renderer drops,
loop/shuffle/repeat, Shortcuts/URL-scheme automation, multi-renderer awareness. Power
features must exist but must never tax P1's first 90 seconds.

**P3 — The NAS librarian.** Has Plex/MiniDLNA/Jellyfin; the TV's own browsing UI is bad.
Job: *find the episode on the server and fling it.* Values: fast server browsing with
artwork, search, sort, enqueue-folder.

## 2. What the market teaches (June 2026)

| App | What it gets right | What users punish it for |
|---|---|---|
| **Airflow** (~$20 one-time) | The "it just plays" bar: transparent (hardware) transcoding of any file incl. 4K HDR HEVC, scrubbing preview thumbnails, per-file last-position memory + auto-play-next, picture-subtitle OCR. One window: playlist + device picker + big scrubber. The category's polish benchmark. | macOS/tvOS version lag (last release Jan 2025); Mac-app-only audience |
| **JustStream** (free w/ 40-min cap, $19.95) | The compact-surface bar: menu-bar popover where media list, target picker, and controls coexist. "Manage everything from the menu bar." | Choppy audio, free-tier interruptions, trial-cancellation friction — *trust* failures |
| **Beamer** (now $39.96/yr) | Drag-drop-and-it-plays simplicity, "no tech expertise" | Subscriptionization of a one-time-purchase utility — exactly the rug-pull WallCast's README documents |
| **App Store DLNA category** (TV Cast, Nero, Castify, CastPlay…) | Reach | 1-star themes are constant across the category: "can't find my TV," controls behind paywalls, weekly subs |

Two structural lessons:

1. **Reliability is the product.** Every commercial winner invests where failure happens:
   discovery ("can't find my TV") and codec compatibility ("plays with no sound / black
   screen"). Airflow's transcoder is a *UX* feature wearing infrastructure clothes.
2. **The winning layout keeps the casting triangle visible.** Source → target → controls
   on one surface (Airflow's single window, JustStream's popover). Push-navigation that
   hides the device list behind a screen, or the queue behind a push, loses people.

WallCast's current structural position: it already beats the category on honesty (free,
open source, no tracking), recovery (Diagnostics, manual-IP, the new permission-aware
empty state), queue depth, and automation (Shortcuts, URL scheme, jam — *no commercial
app has jam*). It loses on the two structural lessons above: no transcode fallback
(roadmap #1 in `FEATURES.md`), and an iPhone-style pushed navigation with ~8 stacked
quick actions where the triangle is never visible all at once.

## 3. The direction: one window, three regions — "the Cast Deck"

A Mac-native `NavigationSplitView` shell where the casting triangle is permanently
visible. No pushed screens for core flows; sheets only for pickers and one-shot tasks.

```
┌────────────┬──────────────────────────────────────────────┐
│ SIDEBAR    │  DECK (main content)                         │
│            │                                              │
│ DEVICES    │  ┌────────────────────────────────────────┐  │
│ ◉ Living   │  │  [art]  Big Buck Bunny.mkv             │  │
│   Room TV  │  │         → Living Room TV   PLAYING     │  │
│ ○ Office   │  └────────────────────────────────────────┘  │
│   Beamer   │                                              │
│ ○ Kitchen  │  UP NEXT                          ⇅ 🔀 ⋯     │
│   (CC)     │  ▸ trailer.mp4                     2:31      │
│            │  ▸ S02E04.mkv                     42:10      │
│ LIBRARY    │  ▸ photo-deck (12)                slideshow  │
│ ⏱ Recent   │                                              │
│ ▤ Playlists│  (empty deck = drop-zone hero:               │
│ ⛁ NAS-01   │   "Drop files or links here — or ⌘L")        │
│ ⛁ Plex     │                                              │
│            │                                              │
│ ✚ Add ⋯    │                                              │
├────────────┴──────────────────────────────────────────────┤
│ TRANSPORT BAR (persistent)                                │
│ ⏮  ▶  ⏭   ──────●────────────  -42:10   🔊───●──  💬 ⋯   │
└────────────────────────────────────────────────────────────┘
```

**Sidebar = destinations + sources.** Renderers at top (pin order, green active-cast
dot, alias names — all already built), servers and saved playlists below as library
items, Recent as a library item. Selecting a renderer makes it the cast target;
selecting a server/playlist fills the deck region with its browser. Diagnostics lives
at the sidebar bottom, quiet until `DiscoveryHealth` is unhappy — then it badges.

**Deck = what's playing + what's next.** The hero card (artwork, title, target,
state) plus the Up Next list with its existing tools collapsed behind the ⋯ menu
(sort, dedupe, export, save-as-playlist) and direct icons only for the two
high-frequency actions (shuffle, search). When nothing is queued, the entire deck
is a drop zone with one sentence and one shortcut — not eight stacked buttons.

**Transport bar = always there.** Play/pause/skip, scrubber with time-remaining,
volume, subtitle button (opens the subtitle popover/inspector), overflow for sleep
timer and jam. It controls whatever is casting regardless of what the sidebar shows —
this is the region that makes "controls are never behind anything" *visible* instead
of a marketing claim.

### Where today's eight quick actions go

| Today (stacked buttons) | In the Cast Deck |
|---|---|
| Cast Photos, Video, or Music | Drop zone + ✚ menu + ⌘O |
| Cast a Link | Drop zone (URLs already accepted) + ⌘L (exists) |
| Share Screen | Sidebar DEVICES header button (it's a *target* decision) |
| Add Folder to Queue | ✚ menu |
| Browse IPTV Channels | Library section (saved playlists already live there) |
| Saved Playlists | Library section |
| Browse Media Server | Library section (servers are sources) |
| Open WallMapper Project | ✚ menu; once open, appears in Library |

P1 sees: devices on the left, a drop zone, a transport bar. Three concepts.
P2 and P3's depth is one click away in Library, never gone.

### First run (the 90 seconds that decide the review)

1. Window opens → sidebar shows a live discovery state ("Searching… found 2").
2. `DiscoveryHealth` verdicts drive the empty sidebar: silent network → the Local
   Network permission card (shipped 2026-06-11); replies-but-unusable → Diagnostics.
3. Deck shows the drop-zone hero. Drop file → if exactly one renderer, cast
   immediately (existing quick-cast bypass); else the renderer rows pulse for a pick.
4. No tour, no account, no permission wall before value.

## 4. What we deliberately do NOT copy

- **JustStream's popover-as-primary.** WallCast's queue/slideshow depth doesn't fit a
  popover. We keep the menu-bar extra as the *remote control* (already shipped) and make
  the window the deck. Popover parity is the ceiling for the extra, not the app.
- **Airflow's library-less austerity.** P2 needs saved playlists and recents; we keep a
  Library, but as sidebar rows, not a media-manager tab bar (Elmedia's weight is the
  anti-pattern per `UX_COMPETITOR_MAP.md`).
- **Web-video sniffing, trust-chrome, upsell surfaces.** Unchanged principles.

## 5. Phased plan (each phase shippable, god-views shrink as a side effect)

**Phase 1 — declutter in place (no architecture change).** *Shipped 2026-06-11.*
Drop-zone hero replaces the quick-action stack (Choose Files / Cast a Link as its two
buttons); Share Screen, Add Folder, and IPTV browse collapse into a ✚ toolbar menu;
WallMapper/playlists/servers stay as library rows. Queue header collapses save/export/
sort/dedupe/clear behind one ⋯ menu (shuffle, repeat-one, search stay direct). Jam moves
from an inline section to a toolbar popover. Subtitles stay inline by design — the UI
test fixtures and the load-bearing search flow live there; they move in Phase 2.
Sleep timer was already compact in the transport row.

**Phase 2 — the shell.**
`NavigationSplitView` with the sidebar (devices + library) and persistent transport bar;
`NowPlayingView` dissolves into DeckView + TransportBar + inspectors; `ServerBrowserView`
and `PlaylistBrowserView` render in the deck region. The Settings window (shipped
2026-06-11) absorbs remaining configuration. This is the phase that retires the two
1,000-line views.

**Phase 3 — reliability parity (UX features wearing infra clothes).**
Transcode/remux fallback ("any file just plays" — the Airflow bar), then per-file
position memory surfaced as "Resume" affordances everywhere (data already persisted),
scrubbing previews (thumbnail machinery exists), screen-cast audio. Tracked in
`FEATURES.md` → Planned.

## 6. Success criteria

- **P1:** file dropped → playing on TV in ≤ 3 interactions from cold launch; discovery
  failure always shows a *specific* next step (permission, IP, diagnostics) — never a
  bare empty list.
- **P2:** loop/deck setup survives relaunch and renderer drops with zero re-setup
  (autocast + persistence already shipped — the deck makes their state *visible*).
- **P3:** server → episode → playing in ≤ 4 clicks with search usable at every level.
- **All:** transport controls visible 100% of the time a cast is active; no feature
  removed, only re-homed; UI test fixtures keep passing (identifiers preserved per phase).

## 7. Sources

- Repo: `UX_COMPETITOR_MAP.md` (13-app screenshot survey), `USER_STORIES.md` (16 stories,
  acceptance criteria), `REQUIREMENTS.md`, current SwiftUI views.
- Airflow features/positioning: airflow.app; MacUpdate; StackSocial listing (4K HDR HEVC,
  transcoding, scrub preview, last-position, subtitle OCR); HN thread 42870171.
- JustStream: App Store reviews (choppy audio, free-tier caps, cancellation friction),
  kevinmuldoon.com review, Setapp walkthrough ($19.95 / 40-min free cap).
- Beamer: TheSweetBits review ($39.96/yr subscription move).
- Category 1-star themes: App Store pages for TV Cast (id978357787), Nero Streaming
  Player (id1020666442), Castify, CastPlay, LocalCast.
