# AirPlay and Chromecast support — constraints and decisions

**AirPlay 1 (port 7000 HTTP protocol)** is implemented for direct-download distribution only.
The HTTP control protocol (`POST /play`, `POST /rate`, `GET /playback-info`) is an open,
documented protocol (OpenAirPlay spec). Devices that respond include Apple TV 3rd-gen and
earlier, third-party AirPlay receivers (receivers common in desktop wallpaper / ambient display
scenarios — the WallCast primary use case).

WallCast now ships in two flavors. The default `Release` configuration (direct download)
includes AirPlay. The `Release-MAS` configuration defines the `MAS_BUILD` Swift compilation
condition, which excludes all AirPlay code (`AirPlaySession`, `AirPlayDiscovery`, and the
related `CastController`/view paths are wrapped in `#if !MAS_BUILD`) so Mac App Store
submissions don't reimplement an Apple proprietary protocol. Archive with the shared
**WallCast-MAS** scheme for App Store builds.

**AirPlay 2** (SRP pairing + HomeKit encryption) is still out of scope. Devices that require
pairing (HomePod, newer Apple TVs) respond with HTTP 401; `AirPlaySession` surfaces this as
`AirPlayError.authenticationRequired`. Implementing SRP/HAP would require significant crypto
work without a meaningful payoff for the target use case. The 401 path is explicit so the UI can
tell the user clearly.

**Chromecast** is implemented without the Google Cast SDK by speaking CASTV2 to the Default
Media Receiver app id `CC1AD845` (publicly usable, no registration) over mDNS
`_googlecast._tcp` + TLS:8009 + protobuf `CastMessage` (connection/heartbeat/receiver/media
namespaces). See `ChromecastSession.swift`.

Recorded so a future review doesn't re-suggest:
- A "quick" AirPlay integration via `AVRoutePickerView` / `AVPlayer` (those only route *this
  app's own player*, not cast arbitrary URLs to other people's devices).
- The Google Cast SDK (violates the no-third-party-dependencies discipline for protocols that can
  be spoken directly; Chromecast now uses a thin CASTV2 library, ADR-0007).

Status: accepted (supersedes earlier "AirPlay is out of scope" wording)
