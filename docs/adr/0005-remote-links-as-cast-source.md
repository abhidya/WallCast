# Remote links are a first-class cast source

WallCast accepts direct `http(s)` media links and HLS/DASH live streams as a `.remoteURL` queue source that the renderer pulls itself — no local file server, no proxying. This is how "casting from remote sources" is delivered without bundling provider SDKs or relaying media through a server.

Branded provider apps (Netflix, Disney+, YouTube) are deliberately **not** integrated: they use DRM and proprietary, ToS-restricted cast protocols (YouTube's DIAL/lounge isn't DLNA), so a generic open-protocol caster cannot cast them by link. Only direct stream URLs work (e.g. a Kick/Twitch `.m3u8`). We also do not scrape provider pages to extract stream URLs. See FEATURES.md.

Status: accepted
