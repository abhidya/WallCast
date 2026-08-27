# WallCast Test Plan

Scope: coverage artifact for the current/next UX product pass on quick-cast, reusable renderer chooser, discovery failure/manual IP, diagnostics, local-only operation, optional subtitles, queue/loop, photo slideshow, no limits/caps, and no tracking claims.

This plan is based on the current SwiftUI/core implementation and existing XCTest suite as of this branch. It does not change app behavior.

## CLI Gates

- App Review/source regressions: `./scripts/run-app-review-regressions.sh`. This builds only the app + unit target, then runs `PrivacyAndProductClaimTests` directly so a stale macOS `testmanagerd` control session cannot block source-policy verification.
- Unit tests on a healthy Xcode host: `xcodebuild test -project WallCast.xcodeproj -scheme WallCast-UnitTests -destination 'platform=macOS'`.
- Full app + UI suite on a healthy Xcode host: `xcodebuild test -project WallCast.xcodeproj -scheme WallCast -destination 'platform=macOS'`.
- `WallCast-UnitTests` excludes the UI runner and starts the app host with the deterministic `--wallcast-ui-empty` no-network fixture. Keep the full scheme for window and interaction coverage.

## Product Stories and Requirement Mapping

| Story | Requirement source | Current coverage | Remaining target coverage |
|---|---|---|---|
| Quick-cast a local file without first drilling into a renderer detail screen. | `UX_COMPETITOR_MAP.md`: home quick action for local media; `REQUIREMENTS.md` R1/R4/R5 | Local-file serving and AVTransport SOAP are covered in `E2ETests.swift`; current UI exposes a home `Cast Photos, Video, or Music` action plus the existing Now Playing action; `RendererSelectionTests` and `CastSourceRoutingTests` cover single-renderer direct cast, multi-renderer chooser, empty selection, no-source behavior, and last-used ordering; `WallCastUITests` asserts the first screen exposes the local-media action plus fixture-driven single-renderer quick-cast and multi-renderer chooser paths without driving the native picker. | Add native file-picker manual QA and real-renderer smoke evidence. |
| Use one renderer chooser for local files and server items. | `UX_COMPETITOR_MAP.md`: reusable renderer chooser; `REQUIREMENTS.md` R3/R11 | `RendererChooserView` is shared by quick local-file casting and server-item casting; `RendererSelectionTests` cover last-used ordering and automatic vs chooser routing. `RecoverySuggestionTests` pin human-first section and chooser copy such as `Cast to a TV or Projector`, `Browse Shared Media`, and `added manually`. | Add XCUITest or view-level assertions for empty state, cancel behavior, and both caller labels. |
| Recover when discovery fails using manual IP. | `REQUIREMENTS.md` R3; `DESIGN.md` `DeviceProbe`; `UX_COMPETITOR_MAP.md`: failure recovery/manual IP | `DeviceProbeTests` cover candidate URL generation; `DeviceDescriptionLoaderTests` cover valid/invalid descriptions; `WallCastPersistenceTests` cover saved manual devices, preferred renderer ID loading/saving, refresh preserving manual devices, and manual-add success/failure through injected probes. `ManualAddE2ETests` runs `CastController.addManually` through the real `DeviceProbe` against a localhost UPnP description URL. `RecoverySuggestionTests` pin `Add TV Manually` and ban visible `UPnP` / `description URL` recovery copy. `WallCastUITests` asserts empty-state Add TV Manually visibility and the prompt's human copy. | Add UI tests for valid/invalid manual-add submission and restored manual-device rows. |
| Show useful recovery when discovery or control fails. | `UX_COMPETITOR_MAP.md`: compact diagnostics sheet and copyable report; `USER_STORIES.md` WC-US-007 | `RecoverySuggestionTests` cover plain-language copy and CTA mapping for discovery, manual-add, cast/control, server-browse, and subtitle failures. `DiagnosticsReport` records scan timestamps, SSDP targets, LOCATION URLs, description fetch results, device counts, and recent failures; `DiagnosticsView` exposes summary-first UI, Details toggle, and Copy Report; `DiagnosticsReportTests` cover core report behavior and redaction. `WallCastUITests` asserts empty-state Search Again/Add TV Manually/Diagnostics recovery CTAs, inline global recovery notice CTAs for discovery/control failures, plus Diagnostics summary/details/copy behavior. | Add UI tests for server-browser and subtitle inline recovery CTAs. |
| Reconnect after playback interruption. | `REQUIREMENTS.md` R8; `USER_STORIES.md` WC-US-004/WC-US-007 | `CastingSession` reports repeated playback-poll failures; `CastController` stores a resume position, surfaces a plain `Reconnect` CTA, and calls `resumeCurrentCast(at:)` to re-send the active resource. `WallCastPersistenceTests` cover interrupted playback recovery state and reconnect near the last known position. `RecoverySuggestionTests` cover the user-facing reconnect copy. | Add real-renderer Wi-Fi interruption/manual QA evidence because vendor behavior varies. |
| Cast without server/cloud dependency. | `REQUIREMENTS.md` R4/R5/R6; `DESIGN.md` local HTTP server and privacy | `LocalFileServerE2ETests` cover LAN HTTP server, range requests, DLNA headers, and token 404; `PrivacyAndProductClaimTests` guard no unexpected hard-coded non-LAN production endpoints. | Add manual offline LAN test. |
| Open and cast WallMapper project files. | `REQUIREMENTS.md` R15; `USER_STORIES.md` WC-US-016 | `WallMapperManifestTests` cover manifest decoding, relative path resolution, missing-mask preservation, chosen-folder repair, empty category labels, and empty-manifest rejection. `WallMapperProjectReviewStateTests` cover ready/missing copy and folder-repair CTA policy. Existing photo slideshow/local-file-server/renderer chooser tests cover downstream readable-mask casting primitives. | Add manual import/folder-repair/category-cast smoke test with a real `wallmapper/manifest.py` output. |
| Search and load subtitles. | `REQUIREMENTS.md` R10; `USER_STORIES.md` WC-US-013 | `OpenSubtitlesFilenameTests`, `OpenSubtitlesSearchPolicyTests`, `OpenSubtitlesRankingTests`, and `OpenSubtitlesClientTests` cover filename query cleanup including common release tags/groups, default-on auto-search, disabled auto-search, language normalization, missing API key, official headers, login, download request shape, JSON decoding, and ranked result ordering. Controller tests cover loading/saving/clearing the OpenSubtitles password through a Keychain-backed credential seam and target the first downloadable ranked result for `Use Best Match`. `RecoverySuggestionTests` pin subtitle CTAs such as `Use Best Match`, `Choose Subtitle File`, and `Search from video name`. `MediaResourceDescriptorTests` and `AVTransportE2ETests` cover sidecar metadata and renderer hint emission. `WallCastUITests` covers a deterministic filename-query/ranked-results/Use Best Match load path. | Add manual live OpenSubtitles account/API-key smoke test and real-renderer subtitle display checks. |
| Queue and loop playback. | `REQUIREMENTS.md` R13; `USER_STORIES.md` WC-US-014 | `PlaybackQueueTests` cover upcoming-item order, loop progression, single-item repeat, remove, clear, and readable local titles/icons. `WallCastPersistenceTests.testControllerAdvancesQueuedFileWhenRendererReportsStopped` covers sender-driven controller advance after renderer `STOPPED`. AVTransport e2e tests cover the SetMedia/Play primitives used for each transition. | Add manual real-renderer transition checks. |
| Photo slideshow without media server. | `REQUIREMENTS.md` R14; `USER_STORIES.md` WC-US-015 | `PlaybackQueueTests` cover image media-kind detection, slideshow autostart policy, interval clamping, queue order, and loop rules. `SlideshowDeckTests` cover count labels, previous/next, edge behavior, loop wrapping, mixed-media refusal, removal, and single-photo navigation. Controller fake-sleeper tests cover timed advance and stop-cancel behavior. AVTransport/local file server e2e tests cover the SetMedia/Play and LAN serving primitives used for each timed transition. | Add manual real-renderer slideshow checks. |
| No limits, caps, subscriptions, IAP, ads, or paid controls. | `REQUIREMENTS.md` R1/R2 and "Won't"; `AboutView` copy | Protocol tests prove controls exist; `PrivacyAndProductClaimTests` guard no StoreKit/ad SDK symbols and no cap/paywall copy in production code. `WallCastUITests.testAboutShowsTrustCopyWithoutPaidGates` opens About through a deterministic launch fixture and asserts free/open-source, no ads, no subscriptions/IAP, no tracking, free controls, manual-add, and MIT/open-source copy with no premium/upgrade/trial/unlock/paywall copy. | Add App Store listing screenshot/manual review before release. |
| No tracking / zero data collected claim remains true. | `REQUIREMENTS.md` R6; `DESIGN.md` security/privacy; `AboutView` | `PrivacyAndProductClaimTests` guard analytics/tracking/ad SDK imports, advertising identifiers, hard-coded remote hosts, and web-sniffing-adjacent SDK drift. `WallCastUITests.testAboutShowsTrustCopyWithoutPaidGates` asserts the visible About copy says no tracking and zero data collected. | Keep App Store privacy answers matched to code during release review. |

## Existing Automated Coverage

### Unit Tests

- `UPnPTimeTests`: parses and formats UPnP time, including fractional seconds and invalid input.
- `SSDPParseTests`: extracts `LOCATION` from SSDP responses and returns nil when absent.
- `MimeAndClassTests`: maps file extensions and MIME types, including SRT/VTT, to DLNA/UPnP metadata and XML-escapes SOAP values.
- `MediaResourceDescriptorTests`: builds renderer-facing metadata for local files, server items, and subtitle sidecars, and rejects unplayable server items.
- `DeviceProbeTests`: builds manual-IP candidate description URLs and preserves exact description URLs.
- `DeviceKindTests`: classifies renderers, servers, and other devices by device type or service fallback.
- `RendererSelectionTests` and `CastSourceRoutingTests`: cover single-renderer quick cast, multiple-renderer chooser, empty selection, missing preferred renderer, no-source behavior, no-renderer chooser recovery, and last-used ordering.
- `RecoverySuggestionTests`: covers nontechnical recovery title/message/CTA mapping for discovery, manual-add, cast/control, shared-media browse, and subtitle failures; also pins primary copy policies that keep protocol jargon out of first-run labels and subtitle CTAs.
- `DiagnosticsReportTests`: covers scan counts/search targets, duplicate LOCATION de-duping, description load/failure state, and copied report redaction.
- `WallCastPersistenceTests`: covers manual-device/preferred-renderer persistence, corrupt data fallback, clearing, controller load, preferred renderer save, refresh preserving manual devices, manual-add success/failure through fake probes, local-file cast state, server-item cast state, reconnect/resume recovery state, queue advance after renderer `STOPPED`, slideshow timer advance/cancel through a fake sleeper, and unplayable server-item errors through fake playback sessions.
- `WallMapperManifestTests` and `WallMapperProjectReviewStateTests`: cover WallMapper manifest shape, relative mask resolution, unavailable masks, folder repair, empty categories, ready/missing copy, folder-repair CTA policy, and empty-manifest rejection.
- `OpenSubtitlesFilenameTests`, `OpenSubtitlesSearchPolicyTests`, `OpenSubtitlesRankingTests`, `OpenSubtitlesClientTests`, and controller subtitle tests: cover optional subtitle settings, default-on filename auto-search, disabled auto-search, filename-derived queries with release-name cleanup, first-downloadable best-match loading, result ranking, official search/login/download request shape, returned session base hosts, JSON decoding, quota metadata aliases, Keychain-backed password persistence, and missing-key behavior without live network calls.
- `PlaybackQueueTests`: cover queue titles/icons/media kind, enqueue/advance, loop, slideshow autostart, interval clamping, single-item repeat, remove, and clear without network or timers.
- `SlideshowDeckTests`: cover photo deck count labels, previous/next navigation, edge behavior, loop wrapping, mixed-media refusal, removal, and single-photo navigation rules without network or timers.
- `PrivacyAndProductClaimTests`: static guards for StoreKit, ad/analytics/tracking SDKs, unexpected hard-coded remote hosts, paywall copy, and cast caps.

### Parser Tests

- `DIDLParserTests`: parses containers, playable items, missing resources, and icon hints from DIDL-Lite.
- `DeviceDescriptionLoaderTests`: parses a realistic renderer description, resolves relative control URLs, and rejects garbage HTML.
- `SOAPResponseTests`: parses SOAP response fields and turns UPnP faults into typed errors.

### Protocol/E2E Tests

- `AVTransportE2ETests`: sends SetAVTransportURI, Play, Pause, Seek, Stop over real localhost HTTP and validates SOAP headers/body escaping plus subtitle DIDL hints.
- `AVTransportE2ETests.testPlaybackStateAggregation`: aggregates position, transport, volume, and mute state.
- `ContentDirectoryE2ETests`: browses a server through escaped DIDL in a SOAP result.
- `ManualAddE2ETests`: runs `CastController.addManually` through the real `DeviceProbe` and localhost device-description HTTP path.
- `LocalFileServerE2ETests`: serves full GET, range requests, open-ended/suffix ranges, 416 responses, token 404, and DLNA headers.

## Automated Test Targets to Add

### Controller and State Tests

1. `preserves manually added devices when discovery refresh starts`
   - Covered by `WallCastPersistenceTests.testControllerRefreshKeepsManualDevicesAndRecordsSearchTargets`.

2. `sets selected renderer and now casting title when local file cast succeeds`
   - Covered by `WallCastPersistenceTests.testControllerLocalFileCastUpdatesVisibleStateAndPreferredRenderer`.

3. `sets selected renderer and now casting title when server item cast succeeds`
   - Covered by `WallCastPersistenceTests.testControllerServerItemCastUpdatesVisibleStateWithoutSubtitleSearch`.

4. `shows playable-resource error when server item has no resource URL`
   - Covered by `WallCastPersistenceTests.testControllerRejectsUnplayableServerItemBeforeSessionCall`.

5. `surfaces manual IP failure with actionable copy`
   - Covered by `WallCastPersistenceTests.testControllerManualAddFailureShowsPlainRecoveryCopy`.

Closed seam: `CastController` now accepts `DeviceDiscovering`, `DeviceProbing`, and `PlaybackSessioning` collaborators, so controller behavior can be tested without real network/file effects.

### Renderer Chooser Tests

1. `lists only renderer devices`
   - Given renderer, server, and other devices.
   - Chooser displays only renderers.

2. `marks manually added renderers`
   - Given `manuallyAdded == true`.
   - Row exposes an `added manually` badge/accessibility value.

3. `shows manual add and refresh actions when no renderers exist`
   - Empty chooser must be a recovery surface, not a dead end.

4. `returns selected renderer to local file flow`
   - Selecting a renderer after file pick calls local-file cast exactly once.

5. `returns selected renderer to server item flow`
   - Selecting a renderer after server item selection calls server-item cast exactly once.

6. `cancel does not start casting`
   - Dismiss/cancel leaves selected media pending state cleared and no cast call.

Current shape: `RendererChooserView` has a narrow callback API, and pure selection rules live in `RendererSelection`. Prefer XCUITest for remaining view assertions if avoiding new dependencies remains a constraint.

### Quick-Cast UI Tests

1. `home screen exposes local media cast as primary action`
   - Covered by `WallCastUITests.testFirstRunShowsMinimalRecoveryActions`.

2. `quick-cast prompts for renderer after choosing file`
   - Use UI-test launch configuration or a test-only file-picker abstraction.
   - Assert renderer chooser appears before transport commands are sent.
   - Covered for the deterministic file-selection fixture by
     `WallCastUITests.testQuickCastWithoutRendererShowsRecoveryChooser`.
   - Guarded structurally for home Finder drops by
     `PrivacyAndProductClaimTests.testHomeDropLocalFilesUseVisibleQuickCastRecovery`,
     which prevents local drops from regressing to the silent `castEntry` path.
   - Guarded structurally for Dock/Finder `Open With` by
     `PrivacyAndProductClaimTests.testDockOpenLocalFilesUseVisibleQuickCastRecovery`,
     which keeps app-open media files on the same visible quick-cast recovery route.

3. `last renderer is offered first for repeat casts`
   - Last-renderer memory is persisted locally; assert repeat quick-cast highlights that renderer after app relaunch.

4. `server item and local file share chooser labels and empty states`
   - Prevent drift between the two entry points.

Implementation gap: native `fileImporter`, real Finder drag/drop, and Dock/Finder
`Open With` remain hard to drive reliably in UI tests. The current suite uses
launch-argument fixtures and source-level regression guards; close the App Review
evidence loop with a signed `WallCast-MAS` manual smoke of Choose Files, Finder
drop, and Dock/Finder `Open With`.

### Discovery Failure and Diagnostics Tests

1. `records last scan time and discovered counts`
   - Covered by `DiagnosticsReportTests.testDiscoveryReportRecordsScanCountsAndSearchTargets`.

2. `records SSDP search targets`
   - Covered by `DiagnosticsReportTests.testDiscoveryReportRecordsScanCountsAndSearchTargets`.

3. `records description fetch failures per LOCATION`
   - Covered by `DiagnosticsReportTests.testDescriptionFetchesRecordSuccessAndFailure`.

4. `records last SOAP fault with action and device`
   - Covered at report-model level by `DiagnosticsReportTests.testCopyReportDoesNotIncludeLocalFilePathsWhenControlFails`; controller injection would allow narrower command-path tests.

5. `copy report excludes user file paths`
   - Covered by `DiagnosticsReportTests.testCopyReportDoesNotIncludeLocalFilePathsWhenControlFails`.

6. `diagnostics screen opens from empty discovery state`
   - Empty-state Diagnostics CTA visibility covered by `WallCastUITests.testFirstRunShowsMinimalRecoveryActions`.

Current gap: diagnostics has model tests, empty-state CTA visibility, XCUITest coverage for the summary/details/copy sheet path, and deterministic inline global recovery notice CTA tests. Server-browser and subtitle inline recovery variants still need UI automation.

### Photo Slideshow Tests

1. `image batch enables slideshow policy`
   - Covered by `PlaybackQueueTests.testPhotoSlideshowAutoStartsOnlyForImageBatches`.

2. `mixed media does not enable slideshow`
   - Covered by `PlaybackQueueTests.testPhotoSlideshowAutoStartsOnlyForImageBatches`.

3. `slide interval clamps to user-safe range`
   - Covered by `PlaybackQueueTests.testPhotoSlideshowIntervalIsClampedAndRounded`.

4. `server image uses image media kind from protocol info`
   - Covered by `PlaybackQueueTests.testServerEntriesPreferProtocolInfoForMediaKind`.

5. `previous/next/photo-count deck controls`
   - Covered by `SlideshowDeckTests`.

6. `photo timer advances next slide`
   - Covered by `WallCastPersistenceTests.testControllerPhotoSlideshowTimerAdvancesNextPhoto`.

7. `stop cancels pending photo timer`
   - Covered by `WallCastPersistenceTests.testControllerStopCancelsPendingPhotoSlideshowTimer`.

8. `local image cast does not trigger subtitle search`
   - Covered at policy level by `OpenSubtitlesSearchPolicyTests.testAutomaticSearchSkipsDisabledPreferenceAndNonVideoFiles`; add a focused controller assertion if this path regresses.

### Local-Only, No-Cloud, No-Tracking Regression Tests

1. `contains no StoreKit imports or product identifiers`
   - Scan `WallCast/WallCast/**/*.swift` and project file for `StoreKit`, `SKProduct`, `Product.products`, `inAppPurchase`, and product-id patterns.

2. `contains no ad or analytics SDK imports`
   - Scan for common imports and symbols: Firebase, Analytics, AppCenter, Sentry telemetry mode, GoogleMobileAds, AppTrackingTransparency, AdSupport, Adjust, AppsFlyer, FacebookCore.

3. `contains no hard-coded remote production hosts`
   - Allow multicast `239.255.255.250`, loopback, LAN/private IP examples, and user-provided URLs.
   - Fail on `https://` production endpoints in app code unless explicitly allowlisted for documentation/source links.

4. `contains no cast duration cap`
   - Scan for suspicious duration constants and copy such as "5 minutes", "20 minutes", "trial", "unlock", "subscription", "upgrade", "premium".

5. `no web-sniffing surfaces are present`
   - Scan for WebKit browser views and URL extraction features in production code.

These tests should live in a lightweight XCTest file, for example `PrivacyAndProductClaimTests.swift`, using file-system scans rooted at the source directory. Keep allowlists explicit and reviewed.

## Manual QA Checklist

### Quick-Cast

- Fresh install: launch app and confirm "Cast Photos, Video, or Music" is visible on the first screen without selecting a renderer first.
- With one renderer discovered: choose a short local MP4 and confirm playback starts on the renderer.
- With multiple renderers discovered: choose a file, select the intended renderer, and confirm only that renderer starts playback.
- Repeat cast after relaunch: verify the last renderer is remembered or clearly prioritized.
- Cancel file selection: verify no renderer chooser appears and no server starts.
- Cancel renderer chooser: verify no cast starts and the picked file is not left in a confusing pending state.

### Reusable Renderer Chooser

- Open chooser from quick local-file flow and from server-item flow; confirm same title style, renderer rows, `added manually` badges, empty state, refresh, and Add TV Manually actions.
- With no renderers: confirm the chooser gives recovery actions and does not imply the media is broken.
- With server and "other" UPnP devices present: confirm they are not selectable as renderers.
- With a manually added renderer: confirm it is selectable and visibly marked as manual.

### Discovery Failure and Manual IP

- Disable or isolate SSDP discovery on the test network; confirm empty state appears after scan completes.
- Enter a valid renderer IP; confirm the renderer appears and is marked manual.
- Refresh after manual add; confirm the manual renderer remains visible.
- Enter an invalid IP; confirm the error explains checking the IP or setup URL without exposing protocol jargon.
- Enter a full setup URL; confirm probing uses that exact URL.
- Add an already discovered device manually; confirm the list updates rather than duplicating the device.

### Diagnostics

- After an empty scan, open diagnostics and confirm it shows last scan time, search targets, counts, and same-Wi-Fi/manual-IP guidance.
- Copy diagnostics and inspect pasted text for scan summary, LOCATION URLs, description fetch status, service URLs, and recent SOAP faults.
- Confirm diagnostics do not include full local file paths, security-scoped tokens, or unrelated personal data.
- Trigger a SOAP fault using a mock/bad renderer and confirm the diagnostics identify the action and friendly device name.
- Trigger a failed server browse and confirm diagnostics show the server, object ID, and fault/error summary.

### Local-Only Operation

- Disconnect internet but keep Mac/iPhone and renderer on the same LAN; confirm discovery/manual IP, local-file cast, controls, and server browse still work.
- Block outbound WAN traffic at router/firewall while allowing LAN; confirm the app remains usable.
- Confirm no login, account, activation, subscription, or external service prompt appears for LAN casting. OpenSubtitles prompts are limited to the optional Subtitles panel.
- Confirm local file casting stops serving the file after Stop or app exit.

### OpenSubtitles

- Save a user API key, username, password, and language list in the Subtitles settings sheet; relaunch and confirm the password is reused from Keychain.
- Cast a local video with a realistic release filename and confirm search starts automatically.
- Confirm results are ranked, show language/download/rating detail, and include quality badges when present.
- Tap `Use Best Match` and confirm the first ranked downloadable result downloads, loads, and shows remaining quota when returned.
- Tap the load action on a ranked result and confirm the subtitle downloads, shows as loaded, and displays remaining quota when returned.
- Tap `Choose Subtitle File`, choose an SRT/VTT file, and confirm the subtitle name appears as loaded.
- Enter a bad password and confirm the error does not interrupt LAN playback controls.
- Tap a result link and confirm it opens the matching OpenSubtitles webpage.
- Remove the API key and confirm the Subtitles panel shows the missing-key recovery message.
- Confirm subtitle search failure does not interrupt LAN casting controls.
- On real renderers, verify whether the subtitle appears on screen; record model, firmware, and diagnostics for failures.

### Photo Slideshow

- Select five JPEG/PNG photos from the home quick action and confirm the first photo starts without a media-server setup flow.
- Confirm `Slideshow` appears only in photo mode, shows `Photo X of Y`, and video-only seek/skip/volume/subtitle controls are hidden.
- Use Previous/Next while timer is paused; confirm first/last disabled when Loop is off and wrapping when Loop is on.
- Change the interval, then verify the next transition uses the new timing.
- Pause and resume the slideshow.
- Toggle Loop and verify the photo batch repeats.
- Stop casting and confirm the temporary local file server stops serving selected photos.
- Repeat with internet disconnected but LAN active.
- Record renderer brand/model/firmware and whether JPEG, PNG, GIF, and HEIC display successfully.

### WallMapper Project

- Generate or use a real `wallmapper/manifest.py` JSON shaped like `{ wall: { category: [mask paths] } }`.
- Open it from Home and confirm the row changes from `Open WallMapper Project` to the filename plus ready/missing file counts.
- Open `WallMapper Project` and confirm walls appear as sections and categories as rows.
- Confirm an empty category remains visible as `No files`.
- Move files outside current app access or use relative paths from another folder; confirm `Some files need access` appears.
- Tap `Choose Folder`, select the folder containing masks, and confirm unavailable counts improve.
- Cast one readable mask category and confirm the existing renderer chooser/photo slideshow path starts.
- Repeat with internet disconnected but LAN active.

### No Limits, Caps, or Paid Controls

- Cast a video longer than 20 minutes and confirm playback is not stopped by WallCast.
- Use pause, seek, stop, volume, and mute during playback; confirm no paywall or unlock prompt appears.
- Confirm About/trust copy states no ads, no subscriptions/IAP, no tracking, and MIT/open-source posture.
- Review App Store/privacy copy against app behavior before release.

### Device Coverage

- Test at least one Samsung/LG-style TV renderer.
- Test at least one projector or streaming stick renderer.
- Test at least one DLNA media server, such as MiniDLNA, NAS, or another known server.
- Test a renderer that returns SOAP faults for unsupported formats; confirm user-facing error and diagnostics are useful.
- Test a server item with no playable resource URL; confirm disabled or explicit error behavior.

## Coverage Gaps and Risk

| Gap | Risk | Why it matters | Proposed closure |
|---|---|---|---|
| UI smoke coverage is narrow. | Medium | First-screen, About trust copy, manual-add prompt, Diagnostics, quick-cast routing fixtures, and the happy OpenSubtitles ranked-load path are covered, but native file picker, broader Now Playing, and recovery-error variants can still drift. | Extend XCUITest launch fixtures for subtitle recovery failures and run native file-picker manual QA. |
| Native file picker automation is missing. | Medium | Controller state and fixture routing are covered, but platform picker behavior still needs manual proof. | Keep launch-argument fixture state for deterministic routing and add release manual QA for native picker selection. |
| Recovery UI automation is partial. | Medium | Empty-state CTAs, manual-add prompt, Diagnostics sheet behavior, and global discovery/control notice CTAs are covered by fixtures, but server-browser and subtitle fallback CTAs can regress visually. | Add XCUITest assertions for inline Try Again and Settings/Choose Subtitle File fallback paths. |
| Privacy/product-claim guard is static. | Low | Static scans can miss behavioral privacy issues. | Keep static tests and add release review/manual network observation before App Store submission. |
| OpenSubtitles live behavior is not automated. | Medium | API keys, account limits, network errors, download links, and response drift can only be validated with a real account. | Add a manual live-account smoke test and keep client tests mocked. |
| No real-device subtitle/display compatibility automation. | Medium | DLNA renderer behavior varies by vendor, and external subtitle hints may be ignored. | Maintain manual hardware matrix and attach diagnostics reports to release candidates. |
| File picker is hard to automate. | Medium | Quick-cast flow depends on document picker behavior. | Add test-only file-selection injection or launch-argument shortcut. |
| Discovery completion timing depends on real async timers/network. | Medium | UI state around failed discovery and diagnostics can be flaky. | Use injectable discovery service and controllable clock in tests. |
| Broad accessibility assertions remain. | Low | Quick actions, empty-state buttons, chooser, subtitle controls, diagnostics, and About trust copy have deterministic UI coverage or stable labels/IDs, but full VoiceOver navigation is not yet manually checked. | Add VoiceOver smoke assertions for renderer chooser, subtitle controls, diagnostics, and About trust copy. |

## Acceptance Gate for Release Hardening

Before release hardening is accepted:

1. Existing unit/parser/e2e tests pass.
2. Controller tests cover manual devices, local-file cast state, server-item cast state, and error paths.
3. New chooser tests prove both local-file and server-item flows use the same renderer selection behavior.
4. New diagnostics tests prove discovery/control failures are recorded and copyable without leaking local file paths.
5. New privacy/product-claim tests guard no StoreKit, ads, analytics/tracking SDKs, unexpected hard-coded cloud endpoints, web-sniffing, or cast-duration caps.
6. Manual QA completes on at least two real renderers and one real DLNA server, including offline-LAN operation.
7. Any unsupported-format or vendor-specific failures are documented with diagnostics output and either fixed or moved to a named compatibility backlog item.
