# WallCast

WallCast is a UPnP/DLNA **control point** and **media origin server** in one app: it discovers devices on the LAN, sends media to them, and serves local files for them to pull. This file fixes the ubiquitous language so code, docs, and architecture reviews use the same words.

## Language

### Devices & discovery

**Renderer**:
A UPnP AV device that plays media flung to it — TV, projector, console, receiver. It *pulls* the bytes; WallCast never pushes a stream.
_Avoid_: TV (too narrow), sink, target, cast device.

**Server**:
A UPnP/DLNA media server whose library WallCast browses for items — NAS, Plex, Twonky, MiniDLNA.
_Avoid_: source, share, host.

**Discovery**:
Finding renderers and servers on the LAN via SSDP `M-SEARCH`.
_Avoid_: scan (ok as a verb), search (reserved for subtitles).

**Manual add**:
Registering a renderer by IP address when SSDP discovery fails.
_Avoid_: manual device, add-by-hand.

**Diagnostics**:
The copyable, redacted record of what happened during discovery and casting, for troubleshooting.
_Avoid_: logs, telemetry, analytics.

### Casting & playback

**Cast** (verb):
Send a cast source to a renderer for it to play.
_Avoid_: stream, push, mirror. ("Fling" is acceptable only for the one-tap gesture in the UI.)

**Cast source**:
The thing being cast — either a **local file** or a **server item**. Routing rules turn a cast source + the available renderers into a target.
_Avoid_: media source, input, asset.

**Local file**:
A user-picked file served to the LAN by the embedded file server under a UUID token.

**Server item**:
A media item browsed from a Server and flung by URL.

**Up Next**:
The ordered list of cast sources that play after the current one.
_Avoid_: playlist. ("Queue" is fine in code; "Up Next" is the user-facing term.)

**Slideshow deck**:
A set of photos played on a sender-timed interval. A multi-photo selection becomes a deck.
_Avoid_: gallery, carousel, album.

**Loop**:
Repeat Up Next / the slideshow deck when it reaches the end.
_Avoid_: repeat.

### Subtitles

**Subtitle search**:
Turning a media filename into a clean query, asking OpenSubtitles, and ranking the results. Default-on but user-disableable.
_Avoid_: subtitle lookup, caption search.

**Best match**:
The top-ranked downloadable subtitle for the current media.
_Avoid_: top result, recommended subtitle.

**Sidecar**:
A subtitle file served alongside the media so the renderer can display it.
_Avoid_: external subtitle, attachment.

### Recovery & projects

**Recovery suggestion**:
The friendly title + message + call-to-action shown when an operation fails; raw protocol detail stays in Diagnostics.
_Avoid_: error message, alert, toast.

**WallMapper project**:
An imported WallMapper manifest resolved against local mask files, exposing readable mask categories as a castable slideshow deck.
_Avoid_: manifest (that's the file format), wall config.

## Modules

Deep modules carry a lot of behaviour behind a small interface. These names are part of the ubiquitous language — use them in code and reviews. The state/decision modules are **value types** owned by Cast controller as `@Published` values; the side-effecting collaborators (timer, network, sockets, stores) stay on the controller (see ADR-0004).

**Up Next engine** (`UpNext`):
Value type owning Up Next + the slideshow deck + the progression rules (advance on stop, slideshow tick, loop, deck/queue reconciliation, revert-on-failure). The single answer to "what plays next?".

**Subtitle search** (`SubtitleSearch`):
The pure brain — filename cleanup, query building, result ranking, auto-search policy. No networking.

**Subtitle state** (`SubtitleState`):
Value type holding the subtitle subsystem's display fields with named transitions (prepareSearch, clearForNewMedia, clearAccountFeedback). The search/login/download orchestration and the credential/settings stores stay on Cast controller.

**OpenSubtitles client** (`OpenSubtitlesClient`):
The thin network shell — build request, send, decode JSON, log in, download. Hands raw results to Subtitle search for ranking.

**Device list** (`DeviceList`):
Value type owning the discovered/manual device collection and its rules (scan-clear keeping manual adds, LOCATION dedupe, merge/sort). Scan timing, probing, Diagnostics, and renderer selection stay on Cast controller.

**Casting session** (`CastingSession`):
Owns one active cast's lifecycle — local file server, security-scoped access, transport commands (through the injectable `AVTransportControlling` seam), 1 Hz polling, resume.

**WallMapper project loader** (`WallMapperProjectLoader`):
Reads + decodes a WallMapper project file, maps import failures to copy, and judges whether a chosen folder recovered missing masks.

**Playlist import** (`M3UPlaylist`):
Pure parser turning Extended-M3U / IPTV playlist text into ordered channel entries (name + remote URL), so Cast controller can enqueue a whole list. Returns nothing for a single HLS media playlist — that stays a one-off live stream, not an Up Next list.

**Jam control** (`JamControl`):
The pure verdict for an incoming jam request — turns a request path + the host's session code into one `Outcome` (`forbidden` / `unauthorized` / `rejected` / `enqueue(URL)`), which the embedded server maps straight to an HTTP status. All jam gating lives here; the socket owns none. Cast controller forwards accepted links into the **Up Next engine**.

**View policies** (`SubtitleSectionState`, `RecoveryActionRouter`):
Pure values that resolve the subtitle section's display state and dispatch recovery CTAs, so those decisions live outside SwiftUI view bodies.

**Cast controller** (`CastController`):
The `@MainActor` SwiftUI state holder. Owns the value types above plus the cross-cutting side effects and seams that span discovery and casting — scan timer, manual probing, subtitle network orchestration, Diagnostics, renderer selection, persistence.
