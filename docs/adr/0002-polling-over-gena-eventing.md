# Playback state is polled, not evented (v0.1)

WallCast polls renderer transport state at 1 Hz instead of subscribing to UPnP GENA events. GENA requires running a callback HTTP server with per-service subscriptions and renewal, and many renderers implement it badly; 1 Hz polling is crude but universally compatible. This is a v0.1 decision — GENA eventing is the planned v0.2 upgrade — so reviews flagging the polling loop should treat it as known, not novel.

Status: accepted (revisit at v0.2)
