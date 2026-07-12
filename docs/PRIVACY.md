# WallCast Privacy Policy

**Effective date:** June 11, 2026

WallCast does not collect, store, or transmit any personal data to the developer. There are no analytics, no advertising identifiers, no crash reporters, no tracking SDKs, and no developer-operated servers. This is enforced in the codebase by automated tests (`PrivacyAndProductClaimTests`) and declared in the app's privacy manifest (`PrivacyInfo.xcprivacy`: no tracking, no collected data types).

## What the app does on your network

- **Local network access.** WallCast discovers and controls DLNA/UPnP renderers and media servers (TVs, projectors, NAS boxes) on your own LAN, and discovers Chromecast devices via mDNS. All of this traffic stays between your Mac and your devices on your network.
- **Embedded media server.** When you cast a local file, WallCast serves that file from your Mac over your LAN so the renderer can fetch it. Files are exposed under unguessable random tokens, only while casting, and only to your local network.
- **Jam (collaborative queue).** If you turn on a jam, guests on your LAN can submit links through a code-gated local web form. This is off by default, LAN-only, and uses no cloud relay.
- **Screen casting.** With your macOS Screen Recording permission, WallCast encodes your screen or a window and streams it to the renderer you choose, over your LAN only. Frames never leave your network and are never seen by the developer.

## The one optional internet service

- **OpenSubtitles (optional, off unless you configure it).** If you enter your own OpenSubtitles API key and account, subtitle searches and downloads go directly from your Mac to OpenSubtitles. Your password is stored in the macOS Keychain on your device; your API key and username are stored locally. Those requests are governed by the [OpenSubtitles privacy policy](https://www.opensubtitles.com/en/privacy-policy). WallCast never proxies or observes this traffic through any developer server — there isn't one.
- **Media URLs you provide.** If you paste or drop a remote media link (for example an HLS stream or an M3U playlist URL), your Mac and/or your renderer fetches it directly from that host. WallCast adds no tracking to these requests.

## What stays on your device

Settings, device aliases and pins, the Up Next queue, playlists, playback positions, and recently-cast history are stored locally (UserDefaults and security-scoped bookmarks). The OpenSubtitles password is stored in the Keychain. Diagnostics are generated locally, redacted, and shared only if you copy and send them yourself.

## What the app never does

- No ads, no in-app purchases, no paywalls.
- No analytics, telemetry, fingerprinting, or tracking of any kind.
- No selling or sharing of data — the developer never receives any.

## Children

WallCast is a general-audience utility and does not knowingly collect any data from anyone, including children — it collects no data at all.

## Changes

Changes to this policy will be published in this file in the public repository, with the effective date updated above. The full source code is available for inspection at <https://github.com/abhidya/WallCast>.

## Contact

Questions or concerns: open an issue at <https://github.com/abhidya/WallCast/issues>.
