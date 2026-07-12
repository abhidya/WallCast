# Competitor feature matrix

WallCast is a macOS **sender** — it pushes URLs / local files / remote links to DLNA renderers,
Chromecast devices, and AirPlay receivers. This table compares it against the main macOS tools
that do something similar.

Last updated: 2026-06-10. Competitors researched: Beamer 4 (Softorino), Airflow (BitCave),
Infuse 7 (Firecore), Elmedia PRO (Electronic Team), JustStream PRO (Electronic Team),
VLC (VideoLAN), IINA.

## Feature matrix

| Feature | WallCast | Beamer 4 | Airflow | Infuse 7 (macOS) | Elmedia PRO | JustStream PRO | VLC |
|---|---|---|---|---|---|---|---|
| **Price** | Free / OSS | $35 one-time | $18.99 one-time | Free + $74.99 lifetime | $19.95 one-time | $19.95 one-time | Free / OSS |
| **Open source** | ✅ MIT | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ GPL |
| **DLNA / UPnP sender** | ✅ | ❌ | ❌ | ❌ | ✅ | ✅ | ✅ (v4, unstable) |
| **DLNA library browse** | ✅ (ContentDirectory) | ❌ | ❌ | ✅ | ✅ | ❌ | ✅ |
| **Chromecast (CASTV2)** | ✅ * | ✅ | ✅ | ❌ (macOS only) | ✅ | ✅ | ✅ |
| **AirPlay 1 (port 7000)** | ✅ * | ❌ | ✅ | ❌ (macOS) | ✅ | ✅ | ✅ |
| **AirPlay 2 (SRP pairing)** | ❌ (401 → error) | ✅ | ✅ | ❌ (macOS) | ✅ | ✅ | partial |
| **Cast local file** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Cast remote URL / HLS** | ✅ | ❌ | ❌ confirmed | cloud/NAS only | unconfirmed | unconfirmed | ✅ |
| **Sidecar subtitles (SRT/VTT/ASS)** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Chromecast subtitle tracks** | ✅ (WebVTT LOAD) | ❓ | ✅ | ❌ (macOS) | ✅ | ❌ | ✅ |
| **DLNA subtitle delivery** | ✅ (res@protocolInfo) | ❌ | ❌ | ❌ | ✅ | ✅ | ❌ |
| **OpenSubtitles search** | ✅ | ❌ | ✅ | ✅ | ✅ | ❌ | ❌ |
| **Subtitle offset / delay** | ✅ | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Subtitle font/color/scale** | ❌ | ❌ | ✅ | ❌ | ✅ | ✅ | ✅ |
| **Bitmap subtitle OCR (VobSub/PGS)** | ❌ | ✅ (Blu-ray) | ✅ (real-time OCR) | ✅ (text fallback) | ✅ (burn-in) | ✅ (burn-in) | partial |
| **Screen / window cast** | ✅ * | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| **Up Next queue** | ✅ | ❌ | ❌ | ✅ | ❌ | ❌ | ✅ (M3U) |
| **M3U / IPTV playlist** | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ |
| **Photo slideshow** | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| **Collaborative queue (jam)** | ✅ (LAN-only) | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| **Folder watching / auto-next-ep** | ❌ | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ |
| **Cross-device resume sync** | ❌ | ❌ | ❌ | ✅ (iCloud, Pro) | ❌ | ❌ | ❌ |
| **Companion phone remote** | ❌ | ❌ | ✅ (iOS/Android) | ❌ | ❌ | ❌ | ❌ |
| **Trakt.tv scrobble** | ❌ | ❌ | ❌ | ✅ (Pro) | ❌ | ❌ | via plugin |
| **Per-device transcode profiles** | ❌ | ❌ | ❌ | ❌ | ✅ | ✅ | ❌ |
| **URL scheme / Shortcuts / AppIntents** | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| **Menu bar extra** | ✅ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| **No ads / no paywall / no tracking** | ✅ | ✅ | ✅ | ❌ (Pro sub) | ❌ (paywall) | ❌ (paywall) | ✅ |

\* Needs real device verification (hardware gate — see FEATURES.md).

## Gaps to close (by competitive importance)

### High — common in paid competitors

1. **Subtitle font / color / scale customisation** — Airflow and Elmedia both expose rendering
   options (font face, size, color, background, Chromecast-specific settings). WallCast serves the
   subtitle but always uses the `textTrackStyle` defaults. Low complexity to add more fields.

2. **Bitmap subtitle support (VobSub / PGS)** — MKV files often carry DVD VobSub (IDX+SUB) or
   Blu-ray PGS tracks. Competitors handle via:
   - Real-time OCR (Airflow — unique, no transcoding)
   - Burn-in via FFmpeg transcode (JustStream, Elmedia — quality loss, CPU heavy)
   - Fallback to OpenSubtitles download (Infuse)
   WallCast currently ignores these tracks. The OCR approach (e.g. via Tesseract) would be the
   cleanest but is complex. Fallback-to-OpenSubtitles is a smaller lift.

3. **Folder watching / auto-next-episode** — Airflow monitors the current folder and enqueues new
   files when they appear (e.g. a new episode download landing during a watch session). Could be
   wired as `DirectoryMonitor` → `CastController.enqueueItems` when a `.dropFirst()` is added.

### Medium — differentiating for power users

4. **Companion phone remote** — Airflow ships a free iOS/Android companion app for subtitle
   switching, seek preview, and queue control from across the room. WallCast's menu bar extra
   serves part of this (Mac side) but no phone. Complex standalone project.

5. **Cross-device resume sync (iCloud)** — Infuse Pro syncs `positionMemory` via CloudKit/iCloud.
   WallCast position memory is Mac-local. Useful for Mac + TV viewers who also use iPhone/ATV.
   Requires iCloud container entitlement (App Store only; no blocker for MAS build).

6. **Trakt.tv scrobble** — Infuse Pro. Niche but vocal power-user audience (watched history across
   all players). Integration: fire a `POST /scrobble/start` and `/scrobble/stop` on cast start/end
   using user's Trakt API key (stored in Settings). No dependency required — plain URLSession.

### Lower — polish / documentation

7. **Subtitle format list published in docs** — Infuse's support page lists exact formats
   (SRT, ASS, SMI, PGS, VobSub, VTT, XSUB, MicroDVD, …). WallCast's docs don't. Low effort,
   helps users know what works without trying.

8. **Per-device transcode profiles** — JustStream/FireStream let users tune bitrate/codec per
   device. WallCast relies on the renderer pulling the original file (DLNA pass-through). Only
   relevant if format compatibility becomes a support issue.

9. **Chromecast built-in speed test** — Airflow's "test connection to Chromecast" helps diagnose
   buffering. One URLSession round-trip with timing — tiny lift.

## Confirmed not doing (see ADR / FEATURES.md)

- **AirPlay 2 (SRP pairing)** — high crypto burden, narrow use-case. Surfaces as clean error.
  ADR-0006.
- **YouTube / Netflix / DRM streaming** — ToS / DRM wall. Documented in FEATURES.md → Blocked.
- **Transcoding pipeline** — WallCast is a sender, not a transcoder; renderer pulls original.
  Adding FFmpeg would change the trust and dependency model significantly. See ADR-0001/0007.

## WallCast differentiators (not offered by any competitor above)

- Only free/OSS macOS-native sender with DLNA + Chromecast + AirPlay 1 in a single app.
- Only sender that casts raw **remote URLs** directly (paste link → plays on TV; no cloud relay).
- **Screen/window cast** to DLNA, Chromecast, AirPlay simultaneously from one source.
- **Collaborative queue (jam)** — LAN guests submit links via browser; no app install needed.
- **M3U / IPTV playlist** import + saved subscriptions.
- **Photo slideshow** mode — no competitor does this.
- **URL scheme + AppIntents** — scriptable from Terminal, Automator, Shortcuts.
- **WallMapper .mlt import** — structured-light wall-mapping workflow integration.
