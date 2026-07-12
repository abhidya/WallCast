# Deepen with value types; retain the injection seams

The CastController god-object was reduced by extracting **value types** — `UpNext` (queue + slideshow deck + progression), `SubtitleState` (subtitle display state), `DeviceList` (device collection) — plus pure policies (`SubtitleSearch`, `SubtitleSectionState`, `RecoveryActionRouter`, `WallMapperProjectLoader`), rather than `@MainActor` service objects. Value types keep each change low-risk and test-green and let SwiftUI observe a single `@Published` value through read-only/settable forwarders.

They intentionally do **not** absorb the controller's single-adapter injection seams (`SlideshowSleeping`, `OpenSubtitlesSettingsStore`, `OpenSubtitlesCredentialStore`, `WallCastDataStore`, `DeviceDiscovering`, `DeviceProbing`). Those side-effecting collaborators stay injected into `CastController` because the controller-level tests fake them. Collapsing the seams would mean promoting these value types into service objects that own the collaborators — a larger change deferred until it earns its keep. A future architecture review should not re-suggest removing these seams in isolation: that would only reduce testability.

Status: accepted
