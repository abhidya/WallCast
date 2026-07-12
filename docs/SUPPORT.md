# WallCast Support

WallCast is free, open-source software. Support is community-based and happens in the open.

- **Report a bug / ask a question:** <https://github.com/abhidya/WallCast/issues>
- **Source code:** <https://github.com/abhidya/WallCast> (app lives in `WallCast/`)
- **Privacy policy:** [PRIVACY.md](PRIVACY.md)

When reporting a casting problem, please include the **Diagnostics** report (Diagnostics → Copy in the app). It is redacted and contains the discovery/casting record that makes most issues reproducible.

## Frequently asked questions

### WallCast can't find my TV or projector

1. Make sure your Mac and the TV are on the **same network** (guest Wi-Fi, VLANs, and "AP/client isolation" on routers block discovery).
2. Approve the **Local Network** permission prompt (System Settings → Privacy & Security → Local Network → WallCast).
3. Some networks block SSDP multicast entirely. Use **manual add by IP**: find the TV's IP address in its network settings and add it from the device list.
4. Check that the TV's DLNA/"media renderer" feature is enabled — vendors name it differently (DLNA, AllShare, SmartShare, "TV media sharing").

### Seeking/pausing doesn't work on my TV

Transport support varies by renderer firmware. WallCast sends standard UPnP AVTransport commands; if the TV reports a capability it doesn't honor, the Diagnostics report will show the SOAP fault — please file it.

### Why won't Netflix / Disney+ / YouTube links cast?

Those services are DRM-protected or use proprietary casting protocols that forbid third-party senders. WallCast refuses them with a clear message instead of pretending. Direct media links (`.mp4`, `.mkv`, HLS `.m3u8`) and your own files work. See `FEATURES.md` for the full reasoning.

### Does WallCast support AirPlay?

The Mac App Store build does not include AirPlay. The direct-download build includes AirPlay 1 (Apple TV 3rd-gen and earlier, many third-party receivers). AirPlay 2 devices that require pairing (HomePod, newer Apple TVs) are not supported and report "authentication required" rather than failing silently.

### Chromecast support

WallCast speaks the open CASTV2 protocol to the Default Media Receiver. If your Chromecast misbehaves, include Diagnostics in your issue — device firmware varies.

### Subtitles ask for an API key

Subtitle search uses **your own** OpenSubtitles account and API key (free to create at opensubtitles.com) — WallCast has no server and no shared key. Your password is stored in the macOS Keychain. Local sidecar files (`.srt`, `.vtt`, `.ass`, `.ssa`) next to your video load automatically with no account at all.

### IPTV / M3U playlists

WallCast plays playlists **you** provide (file or URL). It does not bundle, sell, or recommend any channel sources, and it cannot make a stream work that the source host has blocked or geo-fenced.

### Screen casting shows a permission prompt

Casting your screen requires macOS **Screen Recording** permission (System Settings → Privacy & Security → Screen Recording). The stream goes only to the renderer(s) you pick on your LAN.
