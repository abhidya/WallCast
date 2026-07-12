# Allow vetted third-party dependencies

**Supersedes ADR-0001.**

WallCast originally shipped with zero third-party dependencies (ADR-0001): the UPnP/DLNA subset was implemented directly on Foundation/Network/SwiftUI for trivial audits, no supply-chain risk, and easy review.

That constraint is now lifted. WallCast may adopt SDKs and reliable, well-maintained libraries wherever they reduce risk or effort — most immediately to reach **closed/complex device protocols** (e.g. Chromecast) that are impractical to reimplement from scratch.

Note on Chromecast specifically: the **official Google Cast SDK has no macOS sender** (iOS/Android/Web only), so on macOS the dependency is a Swift CASTV2 library (OpenCastSwift / ChromeCastCore), not the official SDK. Those libraries' maintenance is uncertain — apply the "vetted, not casual" test below, and expect to verify against a real device.

## What still holds

- **No user tracking.** WallCast itself adds no ads, no paywall, no StoreKit, and no analytics/telemetry of the user. A dependency's own incidental telemetry (e.g. Cast SDK device pings) is tolerated only when it's part of the device protocol and not WallCast reporting on the user. The no-paywall / no-ad-copy guardrails stay enforced by `PrivacyAndProductClaimTests`.
- **Vetted, not casual.** Prefer actively-maintained libraries with clear licenses. A dead or unmaintained library is still a liability — the ADR-0001 reasoning about abandoned DLNA libraries remains a caution, not a ban.
- **Open protocols first.** Where an open protocol already works (DLNA today), keep the direct implementation; reach for a dependency when it unlocks something we can't do honestly otherwise.

## Consequences

- Dependency management (Swift Package Manager) may be introduced.
- Architecture reviews may now suggest pulling in a library to simplify or unblock work.
- The trust pitch shifts from "no SDKs, no servers, no tracking" to **"open protocols + vetted dependencies, no tracking, no paywall."** CLAUDE.md and FEATURES.md updated accordingly.

Status: accepted (supersedes 0001)
