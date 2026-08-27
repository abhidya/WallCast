# WallCast App Review Remediation

## Submission identity

- App Store Connect app ID: `6790214560`
- Product: WallCast: Cast to TV
- Platform/version: macOS 1.0
- Rejected submission ID: `93ebf2d0-bc8f-4b66-b8ec-6b002e0844f1`
- Rejected build: build `1`
- Replacement target: marketing version `1.0`, build `2`
- Bundle ID: `org.wallmapper.WallCast`
- Required archive scheme/configuration: `WallCast-MAS` / `Release-MAS`

Build `2` is reserved for the first replacement submission. Do not upload another build `1`, and do not increment again until a new archive is intentionally prepared.

## Evidence status

The exact reviewer message was retrieved read-only from App Store Connect on August 25, 2026. No reply, metadata edit, build selection, or resubmission was performed.

- Review date: July 20, 2026
- Review device: MacBook Air (15-inch, M3, 2024)
- Reviewer OS: macOS 26.5.2
- Version/build reviewed: `1.0 (1)`
- Submission ID: `93ebf2d0-bc8f-4b66-b8ec-6b002e0844f1`
- App Store Connect status: Unresolved Issues; resubmission disabled
- Attachments visible in the message: none captured
- Messages in thread: one Apple message; no developer reply captured

## Reviewer message

Apple identified five concrete review requirements:

1. **Guideline 2.4.5(i) — Performance / entitlement information**
   - Apple found `com.apple.security.network.server` in the submitted app and could not identify matching functionality.
   - Apple requires a reply describing exactly how and where the app uses this entitlement.
   - No new binary is required if the entitlement is necessary and the explanation is sufficient. If it is unnecessary, remove it and upload an updated binary.
2. **Guideline 2.1(a) — Information Needed / review access**
   - Apple could not access all app functionality.
   - Provide a demo mode with pre-populated content and a sample link so all features can be verified.
   - Put the demo-mode and sample-link instructions in App Review Information.
3. **Guideline 2.1(a) — Performance / App Completeness**
   - Apple reported: `the Choose Files/Drop a File feature was unresponsive.`
   - Reproduction environment: MacBook Air (15-inch, M3, 2024), macOS 26.5.2, active internet connection.
4. **Guideline 4 — Design**
   - Closing the main application window leaves no menu item or equivalent action to reopen it.
   - Apple recommends a Window menu that lists/reopens the main window, another explicit reopen command, or—if intentionally single-window—saving and quitting when the window closes.
5. **Guideline 2.1 — Information Needed / hardware demonstration**
   - Provide a demo video showing the current app on a physical Apple device, the initial pairing with the designated hardware, and the complete workflow with both the Mac and hardware visible.
   - Put the video link in App Review Information, then reply to Apple.

These requirements came from the live App Store Connect message. They replace all earlier speculative rejection mapping.

## Confirmed repository-side release gaps

These are readiness gaps, not proven rejection reasons:

1. `README.md` still marks real screen-cast hardware verification incomplete. Because the store description advertises screen casting, the exact `WallCast-MAS` build must be exercised against a real compatible renderer.
2. Mac App Store screenshots remain incomplete; the shot list is in `docs/APP_STORE_METADATA.md`.
3. `DEVELOPMENT_TEAM` is intentionally empty in the project and must resolve through the authorized local signing/account configuration when archiving.
4. A signed `WallCast-MAS` archive must be validated before upload. A `CODE_SIGNING_ALLOWED=NO` build proves compilation only.
5. App Store Connect metadata, privacy answers, age rating, review notes, and selected build must be checked against the shipped binary.

## Performance interpretation (strict evidence required)

Do not map any RoomCanvas guideline language to WallCast.

Current, strict evidence boundary in-repo:

1. Apple used the Performance category for two distinct issues: entitlement justification under 2.4.5(i), and an unresponsive Choose Files/Drop a File workflow under 2.1(a).
2. The unresponsive file-selection workflow is a real reviewer-observed responsiveness/functionality defect and must be reproduced and fixed or conclusively explained from the exact MAS build path.
3. Apple did **not** report launch time, CPU, memory, throughput, frame rate, crash, or general application slowness.
4. Known product constraints such as 1 Hz position polling, IPv4-only SSDP, and vendor-specific subtitle behavior remain unrelated unless new run-specific evidence connects them.

What is allowed to be treated as **runtime performance evidence**:

- an Apple-captured runtime defect report (with message + version + device context), or
- local profiler/trace evidence collected from a reproducible failing path (and matched to a code path/fix).

Current status: **One reviewer-observed unresponsive interaction is confirmed; no broader runtime-performance regression is established.** Diagnose and fix the file-selection path specifically. Do not invent unrelated performance workarounds.

## Current local technical verification

Updated August 26, 2026:

- App-target release identity resolves to marketing version `1.0`, build `2`, bundle ID `org.wallmapper.WallCast`, with `MAS_BUILD` active for `Release-MAS`.
- `WallCast-MAS` / `Release-MAS` compiles successfully with `CODE_SIGNING_ALLOWED=NO`. This proves compilation only, not signing, archive validity, installation, or App Store readiness.
- A full test attempt exposed six subtitle-sidecar failures caused only by macOS `/var` versus `/private/var` URL aliases. `SiblingSubtitleFinder` now returns `standardizedFileURL` values after ranking; targeted Foundation reproduction, Swift typechecking, and all 9 focused `SiblingSubtitleFinderTests` pass with 0 failures, and code review approves the normalization.
- A clean post-remediation `WallCastTests` run now passes: 307 executed, 0 failed, and 2 skipped on macOS 26.5.2. Result bundle: `/tmp/wallcast-remediation-tests/Logs/Test/Test-WallCast-2026.08.25_15-50-43--0600.xcresult`.
- Home-level Finder drops and Dock/Finder `Open With` now route local files through the same renderer-selection/recovery flow as Choose Files. Previously, a no-renderer app-open/drop path could bypass that flow and silently queue the item, matching Apple's report that the interaction appeared unresponsive. File-import failures now surface through the existing recovery notice instead of being ignored.
- Deterministic regression coverage now guards the repaired file-selection boundary: the UI fixture verifies no-renderer quick-cast recovery, `PrivacyAndProductClaimTests.testHomeDropLocalFilesUseVisibleQuickCastRecovery` prevents local drops from returning to the silent `castEntry` path, `PrivacyAndProductClaimTests.testDockOpenLocalFilesUseVisibleQuickCastRecovery` prevents Dock/Finder app-open media from bypassing visible recovery, and `PrivacyAndProductClaimTests.testQuickCastImporterSurfacesPickerFailures` prevents picker errors from being ignored.
- The Window menu now includes **Show WallCast** (`Command-0`), and the menu-bar extra uses SwiftUI scene reopening rather than assuming an existing `NSWindow`. UI regression coverage closes the main window and reopens it through the Window menu.
- A clearly labelled **Review Demo — Simulated Devices** window is available from Help > Open Review Demo and `wallcast://demo`. It uses the deterministic fixture session and pre-populates simulated renderers, Now Playing, queue content, subtitles, diagnostics, and an Apple-hosted HTTPS HLS sample link. It explicitly does not claim real hardware playback.
- `com.apple.security.network.server` remains necessary: `LocalFileServer` accepts inbound LAN connections for local-file streaming, screen-cast delivery, and Jam endpoints, while SSDP discovery listens for renderer responses. Removing the entitlement would break advertised core functions.
- The final `WallCast-MAS` / `Release-MAS` unsigned compilation succeeds after these changes. The built app resolves to `org.wallmapper.WallCast`, version `1.0`, build `2`, and a universal arm64/x86_64 executable.
- macOS Developer Mode is enabled. The complete WallCast UI suite passes: 12 executed, 0 failed, including no-renderer file recovery, closing/reopening the main window, and opening/navigating the pre-populated Review Demo. Result bundle: `/tmp/wallcast-ui-live/Logs/Test/Test-WallCast-2026.08.25_21-02-23--0600.xcresult`.
- A fresh signed `WallCast-MAS` archive from the final remediation source succeeds at `/tmp/WallCast-1.0-current2-20260826.xcarchive`, resolving to `org.wallmapper.WallCast`, version `1.0`, build `2`, and passing strict app signature verification.
- A fresh Mac App Store export succeeds at `/tmp/WallCast-AppStore-Export-Final-20260826/WallCast.pkg`. The installer is signed by `3rd Party Mac Developer Installer: Abdulrehman Bhidya (J87954VAK6)`; expanded package metadata confirms bundle `org.wallmapper.WallCast`, version `1.0`, build `2`. Package SHA-256: `95d2f0766a41a34b727961c516828cc2ebe3bda435c7a80ee98d8d6f7a7cc276`.
- The current App Review regression class passes directly from the built test bundle: 8 executed, 0 failed, including Choose Files error surfacing, home drop recovery, Dock/Finder `Open With` recovery, closed-window reopening, and chooser dismissal after renderer selection. The normal app-hosted `xcodebuild test` path is currently blocked before test execution by a stale macOS `testmanagerd` control session (`Timed out after 120.0s while initiating control session with daemon`); macOS SIP prevents restarting that service from this automation session.
- Directly launching the production-signed payload after local installation is intentionally rejected by AMFI: `No matching profile found`; the system log states that production profiles are imported through Xcode and no eligible local launch profile exists. This is an App Store/TestFlight distribution boundary, not an application crash. The same `1.0 (2)` archived app launches successfully under its Apple Development signature; the production-signed package still requires a TestFlight smoke after upload.
- No observed result establishes a launch-time, CPU, memory, responsiveness, hang, or crash performance regression.

## Issue-specific remediation lanes

### Choose Files / Drop a File responsiveness

- Reproduce the button-driven file importer, drag/drop path, and Dock/Finder `Open With` path in a clean `WallCast-MAS` build on macOS 26.5.2 or the closest available release environment.
- Verify the sandbox open-panel flow, security-scoped URL acquisition, bookmark persistence, and main-thread/UI state transition independently.
- Keep deterministic tests around the proven failing boundary: file-selection fixtures cover visible renderer recovery, and source-level regression guards cover the Finder drop, Dock/Finder app-open, and picker-error handlers.
- A passing non-MAS debug build does not close this issue.

### Main-window recovery

- Add an explicit, discoverable command that reopens or focuses the primary window after it is closed.
- Verify the command from a fresh launch and after closing the only app window.
- Preserve current app/session data semantics; do not silently terminate unless that is the deliberate product behavior.

### Demo mode and sample content

- Supply a deterministic, pre-populated reviewer path that exercises the app without private infrastructure.
- Provide at least one stable sample media URL and clearly distinguish locally simulated/reviewable state from claims requiring physical casting hardware.
- Keep real network/cast failures visible; demo content must not convert a failed hardware path into a false success.

### Network-server entitlement explanation

- Map `com.apple.security.network.server` to the exact listener/server features and user actions that require inbound connections.
- If every shipped use is necessary, provide concise reviewer steps that exercise it. If no shipped MAS feature requires inbound listening, remove the entitlement and rebuild.

Prepared reply text (send only after final signed-build verification and explicit approval):

> WallCast requires `com.apple.security.network.server` for its LAN casting features. When a user casts a local file, WallCast starts an embedded HTTP listener so the selected TV or projector can request the media and byte ranges from the Mac. The same listener delivers the screen-cast transport stream and the optional LAN-only Jam page. WallCast also listens for SSDP discovery responses from compatible renderers. These listeners are started only for the corresponding user-visible local-network features; removing the entitlement would prevent those advertised workflows from functioning.

### Physical hardware demonstration

- Record the exact replacement build on a physical Mac with the designated supported renderer visible.
- Show discovery/pairing, selecting media, starting playback, transport controls, and any advertised screen-cast path end to end.
- Preserve the build number, hardware model, macOS version, renderer model, and video URL in release evidence.
- A production-signed Mac App Store package cannot be treated as locally runnable exact-binary evidence without App Store/TestFlight distribution and its receipt. Rehearse with a development-signed build, but label that evidence as rehearsal only; record the final reviewer video from build `1.0 (2)` after the authorized TestFlight upload.

Required single-take shot order:

1. Show About This Mac, renderer model, and WallCast `1.0 (2)` identity.
2. Launch WallCast, close its main window, then use Window > Show WallCast to prove recovery.
3. Open a media file through Finder `Open With WallCast` while the window is closed; show the window reopening and the renderer chooser appearing.
4. Select the physical renderer, show playback on both Mac and renderer, then exercise pause, resume, seek, and volume.
5. Repeat with Choose Files or Finder drag/drop and show visible error/recovery if the renderer is unavailable.
6. Demonstrate the advertised screen-cast path and its Screen Recording permission on the same Mac/renderer pair.
7. End on Help > Open Review Demo, showing that simulated devices are clearly labelled and separate from the physical proof.

### Guideline 2.1 / broken functionality

- Reproduce the exact reviewer flow on the reported macOS/device context.
- Preserve app logs, crash reports, screen recording, and renderer/network context from the same run.
- Add the smallest deterministic regression test that covers the proven failure.
- Fix only the causal path, then run unit tests, MAS compilation, signed archive validation, and real-hardware smoke.
- If the feature requires external hardware, make review notes explicit and ensure the non-hardware UI remains reviewable.

### Metadata, screenshots, or icon

- Change the precise listing field/asset called out by Apple.
- Confirm all screenshots depict the submitted binary and only supported functionality.
- Validate every macOS icon size and the 1024 marketing icon.
- A metadata-only change must not be described as a binary fix unless a replacement build is actually needed.

### Privacy, entitlement, or permission

- Reconcile the shipped behavior with `PrivacyInfo.xcprivacy`, `WallCast.entitlements`, generated Info.plist values, and App Store privacy answers.
- Verify Screen Recording and Local Network permission explanations match actual use.
- Preserve the MAS-only exclusion of AirPlay (`MAS_BUILD`) unless Apple’s message explicitly requires a different supported implementation.

### Review access or setup

- Supply deterministic steps that work without developer-owned private infrastructure.
- Do not provide or transmit personal credentials in this repository.
- Optional OpenSubtitles functionality must remain optional and must not block review of the core app.

## Required verification before resubmission

- [x] Exact reviewer message captured and mapped to remediation lanes above
- [x] `WallCast` unit-test scheme passes (307 executed, 0 failed, 2 skipped)
- [x] `WallCast-MAS` / `Release-MAS` compiles unsigned
- [x] Review Demo and sample link implemented with explicit simulated-device disclosure
- [ ] Exact signed build proves the native Choose Files path with no renderer and with a renderer
- [ ] Exact signed build proves a real Finder drag/drop enters visible renderer recovery or starts casting
- [x] Main-window close/reopen and Review Demo UI tests execute after macOS Developer Mode is enabled
- [x] Signed MAS archive/export validates with authorized team/signing identity
- [ ] Exact archived build installs and launches on a supported Mac
- [ ] Local-network discovery/manual-IP recovery smoke passes
- [ ] Local file cast and transport controls pass on real hardware
- [ ] Chromecast cast passes on real hardware if included in the submitted build/metadata
- [ ] Screen cast passes on real hardware because it is advertised in the listing
- [x] Privacy/product-claim tests pass and match App Store copy
- [ ] Required Mac App Store screenshots captured from build `2`
- [ ] App privacy, age rating, export compliance, and review notes rechecked
- [x] Exported installer hash recorded
- [ ] Resolution Center response names each guideline and the verified fix
- [ ] Physical Mac + renderer pairing/workflow video URL added to App Review Information

## Apple social-media age-rating readiness

Repository evidence supports the following proposed answers, which must still be checked against the exact App Store Connect wording before saving:

- Social networking or public profiles: **No**. WallCast discovers local renderers and casts media; it does not publish profiles, feeds, followers, or public posts.
- User-to-user messaging or chat: **No**. There is no messaging surface in the shipped macOS target.
- Public user-generated-content browsing: **No**. Selecting a local file or URL for casting does not expose an in-app public UGC catalog.
- Content moderation or reporting tools: **Not applicable** if the preceding social/UGC answers remain No.
- Unrestricted web access: verify the questionnaire definition against optional URL casting and external support/source links; do not infer the answer from the label alone.

Record the final saved rating and the exact question/answer set. These answers are readiness guidance, not proof that the App Store Connect questionnaire has been completed.

## External-action boundary

Uploading build `2`, changing App Store Connect metadata, replying in Resolution Center, or resubmitting are external production actions. Prepare and verify everything locally first, then obtain explicit approval immediately before those actions.
