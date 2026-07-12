# WallCast User Stories & UX Acceptance

Status: Draft acceptance artifact
Last refreshed: 2026-06-07
Audience: product, design, QA, release reviewers, and nontechnical users

## Source Evidence

- `REQUIREMENTS.md`: market pain points, v0.1 requirements, no ads/subscriptions/tracking, manual-IP fallback, local files, media servers, full free controls.
- `DESIGN.md`: UPnP control-point architecture, local ephemeral file server, no dependencies, LAN-only traffic, testing strategy, privacy/security posture.
- `UX_COMPETITOR_MAP.md`: competitor UI archetypes and WallCast UX direction.
- Current SwiftUI views:
  - `Views/ContentView.swift`
  - `Views/DeviceListView.swift`
  - `Views/NowPlayingView.swift`
  - `Views/RendererChooserView.swift`
  - `Views/ServerBrowserView.swift`
  - `Views/AboutView.swift`

## Product Promise

WallCast helps a person cast their own local files or DLNA media-server items to a TV, projector, console, or receiver on the same network without ads, time caps, paywalls, accounts, tracking, cloud storage, or a hosted backend.

Important wording:

- "No server required" means no WallCast account, cloud service, subscription backend, or separate hosted server is required for local-file casting.
- WallCast may still use two local-network mechanisms: DLNA/UPnP devices already on the user's LAN, and an in-app temporary local HTTP file server while a selected local file is casting.
- Browsing a DLNA media server is optional and only applies when the user already has a NAS, Plex/Twonky/MiniDLNA, FireStream, or similar server on the same LAN.
- OpenSubtitles search/download is optional and requires the user to enter their own API key and account credentials. It is not needed for LAN casting, WallCast does not bundle shared credentials, and the OpenSubtitles password is saved in the user's Keychain.

## UX Principles

1. Keep the first run simple: open WallCast, find devices, choose what to cast, control playback.
2. Use plain language first and protocol language only when useful for troubleshooting.
3. Make trust visible without turning the main workflow into marketing.
4. Never imply web-video sniffing, DRM bypassing, cloud sync, or "cast any website."
5. Always provide a recovery path when discovery fails.
6. Keep all playback controls free and available in the app.
7. Prefer native SwiftUI controls and platform conventions over custom chrome.

## Story Index

| ID | Story | Primary user outcome | Current UI support | Release priority |
|---|---|---|---|---|
| WC-US-001 | Discover devices | See TVs/projectors and media servers on the LAN | Supported | v0.1 must |
| WC-US-002 | Add device manually | Recover when auto-discovery misses a device | Supported | v0.1 must |
| WC-US-003 | Cast local file | Send a chosen local video/audio/photo to a renderer | Supported from home quick action and renderer screen | v0.1 must |
| WC-US-004 | Control playback | Pause, resume, seek, stop, volume, mute for free | Supported | v0.1 must |
| WC-US-005 | Browse shared media | Navigate folders on a DLNA server | Supported | v0.1 must |
| WC-US-006 | Fling server item | Choose a server item and send it to a renderer | Supported | v0.1 must |
| WC-US-007 | Understand errors | See readable failure messages and useful recovery actions | Supported; UI automation partial | v0.1 must |
| WC-US-008 | Trust the app | Verify no ads, no caps, no tracking, no IAP | Supported in About and copy | v0.1 must |
| WC-US-009 | Use without cloud/backend | Cast on the LAN without account or hosted service | Supported by architecture | v0.1 must |
| WC-US-010 | Avoid web-sniffing confusion | Know WallCast casts files and server items, not websites | Supported by scope/copy | v0.1 must |
| WC-US-011 | Manual hardware QA | Prove real-TV behavior not covered by mocks | Evidence required | v0.1 release gate |
| WC-US-012 | Simple modern UI | Keep workflow native, compact, and approachable | Supported, with known improvements | v0.1 must |
| WC-US-013 | Find and load subtitles | Auto-search OpenSubtitles from a local filename, review ranked matches, and load the best, local, or downloaded subtitle | Supported; renderer display needs hardware QA | v0.1 must |
| WC-US-014 | Queue and loop playback | Keep videos running without a paid playlist feature or external server | Supported; renderer transition behavior needs hardware QA | v0.1 must |
| WC-US-015 | Photo slideshow without media server | Rotate local photos on a renderer without a server/account/backend | Supported; renderer display needs hardware QA | v0.1 must |
| WC-US-016 | Use WallMapper project files | Open a local WallMapper project, review walls/categories, repair missing file access, and cast readable categories | Supported; renderer display needs hardware QA | v0.1 must |

## Stories & Acceptance Criteria

### WC-US-001: Discover Devices

As a person who wants to cast to a TV, projector, console, or receiver, I want WallCast to find compatible devices on my local network so I can start without setup.

Acceptance criteria:

- Given WallCast launches with no known devices, when discovery is running, the toolbar shows progress.
- Given renderers are found, they appear under `Cast to a TV or Projector` with a TV icon, friendly name, and available manufacturer/model detail.
- Given media libraries are found, they appear under `Browse Shared Media` with a storage icon, friendly name, and available manufacturer/model detail.
- Given other network devices are found, they appear under `Other Network Devices` and are not presented as cast targets.
- Given no devices are found after discovery completes, the empty state says "No devices found yet" and tells the user to check same Wi-Fi, refresh, or add by IP.
- Given a user taps Refresh, WallCast starts another discovery attempt without requiring an app restart.

Current UI support:

- `DeviceListView`: navigation title `WallCast`, device sections, `DeviceRow`, Refresh toolbar button, progress indicator, empty state.

Test evidence needed:

- Automated: SSDP parser and device-kind classification tests pass; `WallCastUITests.testFirstRunShowsMinimalRecoveryActions` covers first-run quick actions and empty-state recovery CTAs.
- Manual: screenshot or screen recording showing discovery progress, at least one TV/projector section, at least one shared-media section if hardware is available, and empty state on a network with no devices or with discovery blocked.
- Hardware: test on at least one real renderer and one real or mockable media server before App Store release.

### WC-US-002: Add Device Manually

As a person whose TV does not appear automatically, I want to add it manually by IP address so discovery failures do not block me.

Acceptance criteria:

- Given automatic discovery misses a device, the toolbar offers `Add TV Manually`.
- Given the user opens Add TV Manually, WallCast asks for a TV IP address such as `192.168.1.50`; advanced users can still paste a setup URL.
- Given the user submits a valid UPnP device, WallCast adds it to the correct section and marks it as manual in the row details.
- Given the user relaunches WallCast, manually added devices are restored locally without cloud sync or account login.
- Given the user used a renderer before relaunch, the last renderer ID is restored locally and prioritized when it is available.
- Given the user submits an invalid address, WallCast shows a readable error asking the user to check the IP address or setup URL.
- Given the user cancels the dialog, no device is added and the field is cleared.

Current UI support:

- `DeviceListView`: Add TV Manually toolbar button, empty-state Add TV Manually button, `added manually` badge in `DeviceRow`.
- `WallCastPersistence`: local saved manual devices and preferred renderer ID.
- `ContentView`: global `WallCast` error alert and shared Add TV Manually prompt.

Test evidence needed:

- Automated: manual probe parsing/description loading tests where available; `WallCastPersistenceTests` cover local round trip, corrupt data fallback, clearing, controller load, preferred renderer persistence, refresh preserving manual devices, and manual-add success/failure through fake probes. `ManualAddE2ETests` covers `CastController.addManually` through the real `DeviceProbe` and localhost device-description HTTP path. `WallCastUITests.testManualAddPromptUsesHumanCopy` covers the prompt title, placeholder, and non-protocol copy.
- Manual: valid IP add, full setup URL add, bad IP error, cancel behavior, `added manually` badge screenshot.
- Hardware: test with a renderer where SSDP is blocked or unreliable but its setup URL is reachable.

### WC-US-003: Cast Local Files

As a person with a video, audio file, or photo on my device, I want to choose that file and cast it directly to a selected renderer without uploading it anywhere.

Acceptance criteria:

- Given the user taps `Cast Photos, Video, or Music` on the home screen, the platform file picker opens without requiring a renderer-detail detour first.
- Given the user selects a renderer, WallCast opens the renderer's Now Playing screen.
- Given the user taps `Choose Photos, Video, or Music` on Now Playing, the platform file picker opens.
- Given playback is active, the same primary action becomes `Add Photos or Files`.
- Given the user selects one supported video, audio, or image file, WallCast starts casting it to the selected renderer.
- Given one renderer exists, WallCast can start quick-cast directly after file selection.
- Given multiple renderers exist, WallCast shows the shared renderer chooser before casting.
- Given no renderer exists, WallCast keeps the selected file pending and offers Search Again or manual IP from the chooser.
- Given casting starts, the Now Playing title changes from `Ready to cast` to the selected item's title.
- Given the renderer requests the file, WallCast serves it over the local network with byte-range support so renderer-side seeking can work.
- Given the user stops casting, the temporary local file-serving session is cleaned up.
- Given the selected local file is an image, video-only controls such as seek, skip, volume, and subtitles are hidden.
- WallCast does not upload the file to cloud storage or require a hosted backend.

Current UI support:

- `DeviceListView`: first-screen `Cast Photos, Video, or Music` quick action and file importer.
- `RendererChooserView`: shared renderer picker with last-used ordering, Refresh, and manual-IP recovery.
- `NowPlayingView`: `Choose Photos, Video, or Music` / `Add Photos or Files` button, file importer for movie/video/audio/image, Now Playing title area.
- `CastingSession` and `LocalFileServer` support the underlying behavior.

Test evidence needed:

- Automated: local file server tests for `200`, `206`, `404`, `416`, range math, and DLNA headers; end-to-end cast flow against `MockUPnPDevice`; `RendererSelectionTests` and `CastSourceRoutingTests` for single-renderer quick cast, multi-renderer chooser, empty selection, no-source behavior, and last-used ordering; `WallCastUITests` fixtures for single-renderer quick-cast bypass and multi-renderer chooser routing without driving the native picker.
- Manual: cast one video, one audio file, and one photo where renderer support exists; verify playback starts and stop cleanup works.
- Privacy: observe that no account, cloud upload, or external service is used during the local-file flow.

### WC-US-004: Control Playback

As a viewer, I want playback controls in WallCast so I do not need a paid unlock or a hardware remote for basic actions.

Acceptance criteria:

- Given a renderer is selected, Now Playing shows current playback state text.
- Given duration is known, the seek slider is enabled and displays elapsed and total time.
- Given duration is unknown or zero, the seek slider is disabled instead of pretending seeking is available.
- Given the user taps play/pause, WallCast sends the matching renderer command.
- Given the user taps back 15 seconds or forward 15 seconds, WallCast seeks to the adjusted position.
- Given the user taps Stop, WallCast stops playback and clears the visible casting title.
- Given the user changes volume, WallCast sends the selected volume after the slider interaction completes.
- Given the user taps mute, WallCast toggles mute state.
- Given playback polling repeatedly loses contact with the renderer, WallCast offers Reconnect and attempts to resume near the last known position.
- None of these controls are behind ads, subscriptions, in-app purchases, time caps, or separate purchases.

Current UI support:

- `NowPlayingView`: hero TV/play icon, casting title, transport state, seek slider, elapsed/total labels, back 15, play/pause, forward 15, stop, mute, volume slider.
- `AboutView`: explicitly states pause, seek, and volume are free.

Test evidence needed:

- Automated: end-to-end SOAP assertions for Play, Pause, Seek, Stop, position polling, volume, mute where covered; controller tests cover reconnect/resume recovery state.
- Manual: screen recording of play/pause, seek slider, +/-15 seconds, stop, volume, mute, and Reconnect after an interruption on a real renderer.
- Release copy: App Store and About text must not mention paid controls, unlocks, trial limits, or time caps.

### WC-US-013: Find and Load Subtitles

As a person casting a local video, I want WallCast to search OpenSubtitles from the filename, show the best matches first, and load a local or downloaded subtitle with minimal setup.

Acceptance criteria:

- Given the user casts a local file from the home screen or Now Playing, WallCast derives a readable query from the filename.
- Given no OpenSubtitles API key is saved, Now Playing shows a subtitle settings path instead of silently failing.
- Given auto filename search is enabled and an API key is saved, search starts automatically after a local video starts casting.
- Given auto filename search is disabled, Now Playing keeps the filename query ready and shows a Search action without making the network request.
- Given the user saves an API key, username, and language list, settings are stored locally and reused.
- Given the user enters an OpenSubtitles password, WallCast saves it in Keychain and reuses it for that username.
- Given search runs, WallCast calls OpenSubtitles with the user API key, app User-Agent, normalized languages, and filename query.
- Given results return, WallCast shows a ranked list with a Best Match badge on the top result plus language, downloads, rating, and quality badges such as Trusted, HD, Hearing impaired, AI translated, Machine translated, or Exact when present.
- Given results return, `Use Best Match` downloads the first ranked downloadable result, even if a higher information-only row lacks a file ID.
- Given the user taps the load action on a downloadable result, WallCast logs in with the user's account, downloads an SRT file, serves it over the local file server, and refreshes the renderer metadata with subtitle hints.
- Given the user chooses `Choose Subtitle File`, WallCast lets them select an SRT/VTT sidecar and applies it to the current cast.
- Given OpenSubtitles returns remaining quota, WallCast displays the download count without claiming to bypass account limits.
- Given the user taps a result link, WallCast opens the OpenSubtitles webpage for that subtitle.
- WallCast does not bundle an OpenSubtitles API key, shared account, or subtitle backend.
- WallCast does not claim every renderer will display external subtitles; real devices must be verified because DLNA subtitle support is vendor-specific.

Current UI support:

- `NowPlayingView`: Subtitles panel, Search/Search Again button, Use Best Match button, Choose Subtitle File button, search-from-video-name setting, ranked result rows with Best Match badges and visible Load actions.
- `DeviceListView` and `NowPlayingView`: automatic search after successful local-file cast.
- `OpenSubtitlesClient`: search, login, download request building, decoding, and ranking.
- `OpenSubtitlesCredentialStore`: Keychain-backed password load/save/delete behind a deterministic test seam.
- `CastingSession`, `MediaResourceDescriptor`, `AVTransportClient`, and `LocalFileServer`: local/downloaded sidecar serving and renderer metadata refresh.

Test evidence needed:

- Automated: `OpenSubtitlesFilenameTests`, `OpenSubtitlesSearchPolicyTests`, `OpenSubtitlesRankingTests`, `OpenSubtitlesClientTests`, and controller subtitle/credential-store tests cover query cleanup including common release tags/groups, automatic filename search defaults, language normalization, ranking, first-downloadable best-match selection, official headers, login, download, request parameters, JSON decoding, password load/save/clear behavior, and missing-key behavior.
- Automated: `MediaResourceDescriptorTests`, MIME tests, and `AVTransportE2ETests.testSetMediaIncludesExternalSubtitleHints` cover subtitle sidecar metadata and renderer hint emission.
- Automated: `WallCastUITests.testOpenSubtitlesFixtureShowsFilenameSearchRankedResultsAndLoadsBest` covers the filename-derived query label, ranked results, Best Match badge, visible Load action, `Use Best Match`, loaded SRT name, and quota text with deterministic fixture responses.
- Manual: enter a real user API key and credentials, relaunch to confirm Keychain reuse, cast a realistically named file, confirm live results, badges, links, download/load, quota text, and wrong-password recovery.
- Gap evidence: real Samsung/LG/Sony/projector subtitle display remains hardware QA work.

### WC-US-014: Queue and Loop Playback

As a person using WallCast for a long session or WallMapper display, I want to queue files and loop playback without running a server or paying for playlist controls.

Acceptance criteria:

- Given the user selects multiple local files from Home or Now Playing, WallCast starts the first file when idle and puts the rest in `Up Next`.
- Given playback is already active, `Choose Photos, Video, or Music` becomes `Add Photos or Files` and selected files are added to `Up Next`.
- Given a server item is visible while playback is active, WallCast offers a small add-to-queue action without opening extra setup screens.
- Given `Up Next` has items, Now Playing shows only the upcoming titles and remove controls.
- Given `Up Next` is empty, the queue section is hidden.
- Given Loop is off and the renderer reports the current item stopped, WallCast advances once to the next queued item, or returns idle when the queue is empty.
- Given Loop is on, WallCast repeats the current queue; with one item it repeats that item.
- Queue/loop controls are free and do not require accounts, subscriptions, IAP, or a hosted backend.

Current UI support:

- `DeviceListView` and `NowPlayingView`: multi-file local selection.
- `NowPlayingView`: `Up Next`, remove item, clear queue, and Loop button.
- `ServerBrowserView`: small add-to-queue action while casting.
- `PlaybackQueue`: pure queue/loop progression rules.
- `CastController`: advances sender-driven playback from renderer `STOPPED` polling.

Test evidence needed:

- Automated: `PlaybackQueueTests` cover title/icon mapping, enqueue/advance, loop progression, single-item repeat, remove, and clear.
- Automated: `WallCastPersistenceTests.testControllerAdvancesQueuedFileWhenRendererReportsStopped` covers sender-driven controller advance after renderer `STOPPED`.
- Automated: existing AVTransport tests still cover SetAVTransportURI/Play primitives used for each queue transition.
- Manual: queue two local videos, queue a server item, toggle Loop, and verify transition behavior on real renderer hardware.
- Gap evidence: renderer-specific queue transition matrix remains future hardening work.

### WC-US-015: Photo Slideshow Without Media Server

As a person showing family photos or a WallMapper display, I want selected photos to rotate on a TV or projector without setting up a DLNA server, account, cloud library, or paid slideshow unlock.

Acceptance criteria:

- Given the user selects two or more local image files while idle, WallCast starts the first photo and puts the rest in `Up Next`.
- Given every selected file is an image, WallCast starts a sender-timed slideshow automatically.
- Given the current item is a photo slideshow, Now Playing hides seek, skip, volume, and subtitles.
- Given a photo slideshow is active, Now Playing shows a compact `Slideshow` row with `Photo X of Y`, previous/next, pause/resume, and slide duration controls.
- Given Loop is off, Previous is disabled on the first photo and Next is disabled on the last photo.
- Given Loop is on, Previous wraps from first to last photo and Next wraps from last to first photo.
- Given the user pauses the slideshow timer, previous/next still work manually.
- Given the user changes the duration, WallCast clamps it to a simple 3-60 second range and uses the new interval for the next slide.
- Given Loop is on, WallCast repeats the photo batch.
- Given Loop is off and no upcoming photos remain, WallCast stops the slideshow timer and leaves the current photo session alone.
- Given a local image is cast, WallCast does not search OpenSubtitles.
- Slideshow controls are free and do not require accounts, subscriptions, IAP, or a hosted backend.

Current UI support:

- `DeviceListView`: multi-file local selection for photos.
- `NowPlayingView`: photo-mode control hiding, `Slideshow` deck row, photo count, previous/next, interval, pause/resume, Loop, and non-deck `Up Next`.
- `PlaybackQueue`: image kind detection and queue progression.
- `PhotoSlideshow`: autostart, interval, current-index/count, previous/next, edge, and loop policy.
- `CastController`: sender-side timer advances still images because renderers may not report useful `STOPPED` transitions for photos.

Test evidence needed:

- Automated: `PlaybackQueueTests` cover local/server image kind detection, photo slideshow autostart policy, and interval clamping.
- Automated: `SlideshowDeckTests` cover count labels, previous/next, edge disabled behavior, loop wrapping, mixed-media refusal, removal, and single-photo navigation rules.
- Automated: `WallCastPersistenceTests.testControllerPhotoSlideshowTimerAdvancesNextPhoto` and `testControllerStopCancelsPendingPhotoSlideshowTimer` cover controller timed advance and stop cancellation through an injected sleeper.
- Automated: existing AVTransport/local file server tests cover the SetAVTransportURI and LAN file-serving primitives used for each photo transition.
- Manual: select five JPEG/PNG photos, verify photo display, count label, previous/next, interval changes, pause/resume, Loop, stop cleanup, and internet-off/LAN-on behavior on real renderer hardware.
- Gap evidence: HEIC renderer support and hardware slideshow matrix remain future hardening work.

### WC-US-016: Use WallMapper Project Files

As a WallMapper user, I want to open the local project file, see its walls/categories, repair missing file access, and cast categories without running a hosted server.

Acceptance criteria:

- Given no project is open, Home shows `Open WallMapper Project` with `Choose your WallMapper project file. No account or cloud upload needed.`
- Given the user imports valid `wall -> category -> [mask paths]` JSON, Home shows the project filename and a ready/missing file summary.
- Given the project shape is invalid, WallCast shows `Could not open project` and offers `Choose Different File`.
- Given the project contains walls and categories, `WallMapper Project` shows walls as sections and categories as rows.
- Given a category has no files, the category row remains visible and says `No files`.
- Given file paths are missing or outside app access, WallCast keeps the project open, marks missing counts, and shows `Some files need access` with `Choose Folder`.
- Given the chosen folder resolves missing relative paths, unavailable counts update and readable categories can be cast.
- Given a category has readable local masks, tapping its play button sends those masks through the existing renderer chooser/photo-deck path.
- Given no readable masks exist for a category, WallCast shows no cast CTA for that row.
- WallCast does not ask for account login, backend URL, cloud storage, or server setup during project import.

Current UI support:

- `DeviceListView`: project row, file importer, folder repair importer, renderer chooser handoff, and cast of readable category file URLs.
- `WallMapperManifestView`: project summary, missing-file banner, wall sections, category rows, `Choose Folder`, `Change Project`, and category cast buttons.
- `WallMapperManifest`: manifest decode, relative path resolution, availability counts, empty-category labels, and repair against a chosen folder.
- `PhotoSlideshow` and `CastController`: category masks cast as the existing local photo deck.

Test evidence needed:

- Automated: `WallMapperManifestTests` cover manifest shape, relative path resolution, missing mask preservation, folder repair, and empty-category behavior; `WallMapperProjectReviewStateTests` cover ready/missing copy and folder-repair CTA policy.
- Automated: existing renderer chooser, photo slideshow, AVTransport, and local file server tests cover the downstream cast path used by readable masks.
- Manual: import a real `wallmapper/manifest.py` JSON, repair folder access if needed, cast one readable mask category, and verify renderer display.
- Gap evidence: versioned device-to-video auto-play manifest schema remains roadmap work.

### WC-US-005: Browse Shared Media

As a person with media already on a NAS or DLNA server, I want to browse its folders in WallCast so I can pick something to play.

Acceptance criteria:

- Given a media library is found, it appears under `Browse Shared Media`.
- Given the user selects the media library, WallCast opens a folder list titled with the library or folder name.
- Given a folder/container appears, tapping it navigates deeper.
- Given a media item appears, tapping it prepares a cast action instead of local playback.
- Given an item has no playable resource URL, WallCast disables it.
- Given the server is loading, WallCast shows a progress row and `Loading...`.
- Given browsing fails, WallCast shows the readable error in the list.

Current UI support:

- `DeviceListView`: shared-media section and navigation.
- `ServerBrowserView`: recursive folder navigation, loading row, error row, media item buttons, disabled items without resource URLs.

Test evidence needed:

- Automated: DIDL-Lite parsing and ContentDirectory browsing tests with realistic server fixtures.
- Manual: browse root folder and nested folder on at least one real DLNA server; verify disabled behavior for an item without a playable resource if available.
- Screenshot: server list, nested folder, loading state, and error state.

### WC-US-006: Fling Server Item To Renderer

As a person browsing a media server, I want to send a chosen item to any available renderer so the server streams directly to the TV or projector.

Acceptance criteria:

- Given the user taps a playable server item, WallCast shows the shared renderer chooser titled `Cast "<item>" to`.
- Given renderers are available, each renderer appears as a destination row.
- Given the user chooses a renderer, WallCast starts casting the server item to that renderer.
- Given the user cancels, WallCast closes the chooser without starting playback.
- Given no renderer exists, the chooser offers Search Again and manual IP instead of stranding the user.

Current UI support:

- `ServerBrowserView`: launches the shared renderer chooser for playable server items.
- `RendererChooserView`: renderer rows, Cancel, Search Again, and manual IP.
- `CastController`: `castServerItem` error if no playable resource URL.

Test evidence needed:

- Automated: end-to-end server item cast through mock ContentDirectory and AVTransport.
- Manual: choose a server item, choose a renderer, verify playback starts; cancel chooser and verify no playback starts.
- Gap evidence: capture no-renderer behavior and verify Refresh/Add TV Manually remains reachable from this path.

### WC-US-007: Understand Errors

As a nontechnical user, I want errors to tell me what went wrong and what to try next so I can recover without understanding UPnP internals.

Acceptance criteria:

- Given a global casting, discovery, manual-add, or transport error occurs, WallCast shows a short alert title, plain-language message, and a relevant CTA such as Search Again, Add TV Manually, or Diagnostics.
- Given manual add fails, the message asks the user to check the IP address or paste the setup URL.
- Given a server browse fails, the error appears in the server browser with a Try Again CTA instead of silently showing an empty list.
- Given subtitle search/download fails, WallCast offers Open Settings, Choose Subtitle File, or Try Again without interrupting LAN playback controls.
- Given playback connection is interrupted, WallCast offers Reconnect and Diagnostics instead of ending the session silently.
- Error copy should avoid raw protocol jargon unless no clearer wording is available.
- Given troubleshooting is needed, the Diagnostics sheet shows a summary first, keeps raw details behind a Details toggle, and can copy a report.
- The copyable report includes scan time, search targets, LOCATION URLs, description fetch results, counts, and recent failures without local file paths.

Current UI support:

- `RecoverySuggestion`: maps raw failures to plain titles, messages, and CTAs.
- `ContentView`: global recovery alert with Search Again, Add TV Manually, and Diagnostics actions when relevant, plus the shared manual-add prompt.
- `DeviceListView`: Diagnostics toolbar action, and empty-state Add TV Manually / Diagnostics recovery buttons.
- `DiagnosticsView`: summary-first report, recent failures, recovery guidance, Details toggle for discovery details, and Copy Report.
- `ServerBrowserView`: inline recovery notice with Try Again.
- `NowPlayingView`: subtitle recovery notices with Settings, Choose Subtitle File, and Try Again actions.
- `DiagnosticsReport`: records discovery, manual-add, cast/control, playback-interruption, and server-browse failures.

Test evidence needed:

- Automated: `RecoverySuggestionTests` cover discovery, manual-add, cast/control, playback-interruption, server-browse, and subtitle failure copy/CTA mapping.
- Automated: `DiagnosticsReportTests` cover scan counts/search targets, LOCATION/destination-description success/failure, and redacted copy report output.
- Automated: `WallCastUITests` cover empty-state recovery CTA visibility, manual-add prompt copy, and Diagnostics sheet summary/details/copy behavior.
- Manual: trigger failed manual add, interrupted playback, unreachable renderer command, failed server browse, subtitle setup failure, and no playable resource URL; record message text and copied diagnostics.
- QA copy review: nontechnical reader verifies each message includes a likely next step.
- Gap evidence: UI automation still does not prove alert button wiring or inline recovery layout.

### WC-US-008: Trust The App

As a person tired of ads, subscriptions, tracking, and hidden limits, I want WallCast to make its trust posture clear before I invest time using it.

Acceptance criteria:

- About screen identifies WallCast as a free and open-source DLNA/UPnP caster.
- About screen states: no ads, no subscriptions or in-app purchases, no tracking/zero data collected, free pause/seek/volume, manual IP fallback, and MIT license.
- No primary workflow contains ad slots, upgrade prompts, subscription copy, time-cap warnings, analytics consent, or sign-in requirements.
- App Store release checklist uses price tier Free and privacy questionnaire "Data Not Collected."
- Source link is published in release copy when available.

Current UI support:

- `AboutView`: trust checklist and Done button.
- `README.md` and `REQUIREMENTS.md`: no monetization/tracking and App Store packaging notes.

Test evidence needed:

- Automated: `WallCastUITests.testAboutShowsTrustCopyWithoutPaidGates` opens About with a deterministic fixture and asserts free/open-source, no ads, no subscriptions/IAP, no tracking, free controls, manual-add fallback, MIT/open-source copy, and no premium/upgrade/trial/unlock/paywall copy.
- Static review: `PrivacyAndProductClaimTests` confirm no ad SDKs, analytics SDKs, in-app purchase code paths, subscription copy, or usage limits.
- Manual: screenshot of About screen for App Store/release notes.
- Release review: confirm App Store metadata says Free and Data Not Collected.

### WC-US-009: Use Without Cloud Or Hosted Backend

As a privacy-conscious user, I want casting to happen on my local network without creating an account or sending my files through WallCast's cloud.

Acceptance criteria:

- WallCast does not require account creation, login, cloud storage, remote pairing service, analytics backend, or subscription backend.
- Local-file casting uses an ephemeral in-app local HTTP server that serves only the selected file while casting is active.
- Media-server casting uses the user's existing DLNA server URL; WallCast does not proxy that media through an external service.
- Network activity is limited to user-initiated LAN discovery/control/media transfer, plus platform-required local-network prompts.
- User-facing copy distinguishes "no hosted backend required" from the optional presence of a user's own DLNA media server.

Current UI support:

- No sign-in or account UI exists in current SwiftUI views.
- `AboutView`: no tracking, no subscription, open source.
- `DESIGN.md`: documents LAN-only traffic and temporary local file server.

Test evidence needed:

- Static review: no remote backend URLs, analytics keys, account screens, sign-in buttons, or third-party SDKs.
- Manual: local-file cast with internet disconnected but LAN active.
- Network review: verify only local-network DLNA/UPnP/control/file-serving traffic during core flows.

### WC-US-010: Avoid Web-Sniffing Confusion

As a user, I want to know exactly what WallCast can cast so I do not expect brittle browser-video detection.

Acceptance criteria:

- WallCast describes itself as casting local files and DLNA media-server items.
- WallCast does not claim to cast any website, streaming service, protected video, or browser tab.
- File picker accepts local movie/video/audio/image files.
- Server browser casts media items exposed by DLNA ContentDirectory.
- If unsupported web-video expectations appear in support/QA, release copy should clarify the difference without blaming the user.

Current UI support:

- `NowPlayingView`: `Choose Photos, Video, or Music`.
- `DeviceListView`: `Browse Shared Media`.
- `UX_COMPETITOR_MAP.md`: explicitly rejects web-video caster patterns.

Test evidence needed:

- Copy review: README, App Store draft, About, and screenshots use "local files" and "media servers" language.
- Manual: unsupported website flow is absent from UI.
- Support readiness: one FAQ answer explains that WallCast does not sniff web pages or bypass DRM.

### WC-US-011: Manual Hardware QA

As a release reviewer, I want repeatable manual QA evidence for real networks and TVs because automated mocks cannot prove every DLNA vendor behavior.

Acceptance criteria:

- Manual QA covers at least one real renderer on the same LAN.
- Manual QA covers at least one real media server where available.
- Manual QA covers discovery success, discovery failure recovery, local-file cast, server browse, server-item cast, playback controls, stop cleanup, and error recovery.
- Manual QA records device brand/model, OS version, WallCast build, network type, file type, server type, result, screenshots/recordings, and known gaps.
- If a story cannot be tested due to missing hardware, the release notes must say exactly what was not tested.

Current UI support:

- All current SwiftUI surfaces are manually testable.
- `DESIGN.md` already identifies real-TV compatibility and multicast discovery as not automatable.

Test evidence needed:

- Complete the checklist in the Manual QA Matrix below.
- Keep failures as issues or release-blocking notes, not private memory.

### WC-US-012: Simple Modern UI

As a nontechnical user, I want the interface to feel direct and native so I can cast without learning DLNA vocabulary.

Acceptance criteria:

- First screen uses a short app title, familiar list sections, native toolbar actions, and clear empty state copy.
- Device rows show names first, then manufacturer/model detail second.
- Primary actions use platform-standard labels and SF Symbols.
- Now Playing uses familiar media controls and does not expose protocol configuration.
- Server browsing uses folder/item navigation rather than service tables.
- About keeps trust claims grouped and scannable.
- Technical detail stays out of the main path unless needed for diagnostics.

Current UI support:

- `DeviceListView`, `NowPlayingView`, `RendererChooserView`, `ServerBrowserView`, and `AboutView` use SwiftUI-native `List`, `NavigationStack`, `NavigationLink`, `Button`, `Slider`, `Label`, `alert`, `sheet`, and `confirmationDialog`.

Test evidence needed:

- Manual: screenshots at small iPhone, iPad, and Mac window sizes where feasible.
- Accessibility: VoiceOver labels are understandable from visible labels/SF Symbols; dynamic type and long device names do not make the main flows unusable.
- Copy review: no unnecessary protocol jargon in the first-run path.

## Required UI Elements

These are the minimum visible UI elements needed to satisfy v0.1 acceptance.

| Surface | Required UI elements | Purpose | Current support |
|---|---|---|---|
| App shell | Navigation stack, global recovery alert, Search Again/Add TV Manually/Diagnostics CTAs when relevant, dismiss button | Stable navigation and recoverable errors | `ContentView`, `RecoverySuggestion` |
| Home / devices | Title `WallCast`, `Cast Photos, Video, or Music`, `Open WallMapper Project`, `Browse Shared Media` when libraries exist, discovery progress indicator, Refresh button, More menu for About/Add TV Manually/Diagnostics | First-run entry, retry, recovery, trust | `DeviceListView` |
| Empty state | Wi-Fi warning icon, `No devices found yet`, same-Wi-Fi guidance, Search Again, Add TV Manually, Diagnostics | Nontechnical recovery when nothing appears | `ContentUnavailableCompatView` |
| Device sections | `Cast to a TV or Projector`, `Browse Shared Media`, `Other Network Devices` | Separate user actions from protocol device types | `DeviceListView` |
| Device row | Device icon, friendly name, manufacturer/model, `added manually` marker | Let users identify the correct target | `DeviceRow` |
| Manual add | Address field, Add button, Cancel button, explanatory text | Discovery fallback | `DeviceListView` |
| Now Playing header | Renderer title, state icon, casting title or `Ready to cast`, transport state | Show what is playing where | `NowPlayingView` |
| Position controls | Seek slider, elapsed time, total time, disabled state for unknown duration | Seeking without false affordances | `NowPlayingView` |
| Transport controls | Back 15, play/pause, forward 15, loop, stop; photo mode hides seek/skip | Free basic controls and repeat playback without false photo affordances | `NowPlayingView` |
| Volume controls | Mute button, volume slider; hidden for photo mode | Free audio controls | `NowPlayingView` |
| Slideshow | `Slideshow`, `Photo X of Y`, previous/next, pause/resume, slide duration, Loop | Local photo rotation without server/library setup | `NowPlayingView`, `PhotoSlideshow` |
| Queue | `Up Next`, upcoming titles, remove item, clear queue | Long-session playback without playlist bloat | `NowPlayingView`, `PlaybackQueue` |
| Local cast action | `Cast Photos, Video, or Music`, `Choose Photos, Video, or Music`, `Add Photos or Files`, multi-file picker for video/audio/image | Main local-file flow and queue/slideshow entry | `DeviceListView`, `NowPlayingView` |
| WallMapper project | `Open WallMapper Project`, `WallMapper Project`, ready/missing file summary, missing-file banner, Choose Folder, Change Project, wall/category rows, category play buttons | Local WallMapper setup without backend or technical protocol detail | `DeviceListView`, `WallMapperManifestView`, `WallMapperManifest` |
| Server browser | Folder navigation, media item buttons, disabled unplayable items, loading row, inline recovery notice with Try Again | Shared-media flow | `ServerBrowserView`, `RecoveryNotice` |
| Subtitle recovery | Missing setup, failed search/download, Settings, Choose Subtitle File, Try Again | Keep subtitle failures recoverable without blocking LAN playback | `NowPlayingView`, `RecoveryNotice` |
| Renderer chooser | Sheet, renderer rows, last-used marker, Refresh/Search Again, manual-IP field, Cancel | Fling local files and server items to renderers | `RendererChooserView` |
| Diagnostics | Summary, device counts, recent failures, recovery guidance, Details toggle for discovery details, Copy Report, Done | Troubleshoot discovery/control failures without making protocol detail the default UI | `DiagnosticsView` |
| About | App icon, WallCast name, free/open-source subtitle, trust bullets, Done button | Trust and nontechnical reassurance | `AboutView` |

## Manual QA Matrix

Use this matrix before a public v0.1 release. Each row should produce a pass/fail note and, where practical, a screenshot or short recording.

| QA ID | Story coverage | Scenario | Evidence to capture |
|---|---|---|---|
| QA-001 | WC-US-001 | Launch on LAN with renderer online | Renderer section screenshot, device model, scan result |
| QA-002 | WC-US-001 | Launch on LAN with media server online | Server section screenshot, server model/app |
| QA-003 | WC-US-001, WC-US-007 | Launch where no devices are found | Empty state screenshot and same-Wi-Fi guidance |
| QA-004 | WC-US-002 | Add renderer manually by IP | Manual dialog, row with `added manually` marker, playback readiness |
| QA-005 | WC-US-002, WC-US-007 | Enter bad IP or unreachable URL | Recovery alert text and Add TV Manually/Search Again actions |
| QA-006 | WC-US-003 | Cast local MP4/MOV video | File type, renderer model, playback start recording |
| QA-007 | WC-US-003 | Cast local audio file | File type, renderer behavior, title update |
| QA-008 | WC-US-003 | Cast local photo where supported | Renderer behavior or unsupported-format message |
| QA-009 | WC-US-004 | Use play/pause/seek/skip/stop | Recording of controls and renderer response |
| QA-010 | WC-US-004 | Use volume and mute | Recording or notes on renderer response |
| QA-011 | WC-US-005 | Browse shared-media root and nested folder | Server browser screenshots |
| QA-012 | WC-US-006 | Cast server item to renderer | Dialog screenshot and playback result |
| QA-013 | WC-US-006 | Cancel server item cast chooser | Confirm no playback starts |
| QA-014 | WC-US-007 | Trigger failed server browse | Inline recovery screenshot, Try Again action, and diagnostics report |
| QA-015 | WC-US-008 | Open About | Trust claims screenshot |
| QA-016 | WC-US-009 | Repeat local-file cast with internet off and LAN on | Network condition, result, any failures |
| QA-017 | WC-US-010 | Review visible copy for web-sniffing claims | Copy review note: pass/fail |
| QA-018 | WC-US-012 | Check small iPhone, iPad, and Mac layouts | Screenshots and any truncation/overlap notes |
| QA-019 | WC-US-012 | VoiceOver/Dynamic Type smoke check | Notes on labels, focus order, large text usability |
| QA-020 | WC-US-014 | Queue two local files and let first end | `Up Next` screenshot and transition result |
| QA-021 | WC-US-014 | Toggle Loop for one-item and multi-item playback | Loop button state and repeat behavior |
| QA-022 | WC-US-014 | Add server item to Up Next while local file plays | Server row action and transition result |
| QA-023 | WC-US-015 | Select five JPEG/PNG photos and start slideshow | Slideshow row, photo count, interval, renderer result |
| QA-024 | WC-US-015 | Use previous/next, pause/resume, and Loop | Deck controls, disabled/wrap behavior, and repeat result |
| QA-025 | WC-US-015 | Cast photos with internet off and LAN on | Confirms no hosted backend/account needed |
| QA-026 | WC-US-016 | Open a valid WallMapper project file | Home project row, `WallMapper Project`, wall/category rows |
| QA-027 | WC-US-016 | Open a project with missing file paths, then choose containing folder | Missing-file banner, Choose Folder action, repaired counts |
| QA-028 | WC-US-016 | Cast readable mask category | Renderer chooser or auto-cast result, slideshow/photo behavior |

## Automated Evidence Expected

Run before claiming v0.1 acceptance:

```sh
xcodebuild test -project WallCast.xcodeproj -scheme WallCast -destination 'platform=macOS'
```

Expected coverage from the existing test suite:

- UPnP time parsing and formatting.
- SSDP response parsing.
- Device-description XML parsing and service discovery.
- Device-kind classification.
- DIDL-Lite media parsing.
- SOAP request/response/fault behavior.
- AVTransport cast flow against `MockUPnPDevice`.
- ContentDirectory browsing against mock server behavior.
- Local file server HTTP behavior, including byte ranges and DLNA headers.
- Playback queue and loop progression rules.
- Controller queue advance after renderer `STOPPED`.
- Photo media-kind, slideshow interval/autostart rules, slideshow deck rules, and controller timed slideshow advance/cancel behavior.
- WallMapper manifest decode, path resolution, missing-mask preservation, folder repair, and empty category labels.
- Diagnostics report scan counts, failure recording, and copied report redaction.
- Static product-claim guards for StoreKit/ad/analytics/tracking SDKs, unexpected hard-coded remote hosts, paywall copy, and cast caps.
- UI smoke coverage for first-run quick actions, empty-state recovery CTAs, manual-add prompt copy, About trust/no-paid-gates copy, Diagnostics summary/details/copy behavior, quick-cast routing fixtures, and OpenSubtitles filename-query/ranked-list/Use Best Match loading.

Known limits:

- Real multicast discovery, vendor-specific renderer behavior, local-network permissions, reconnect/resume, and real-TV seeking must be validated manually.
- iOS-specific behavior requires an installed iOS platform in Xcode and physical/simulator testing.

## Open UX Gaps For Future Work

These gaps do not contradict v0.1, but they should be tracked after the current artifact:

- Real hardware diagnostics samples, copied reports from vendor-specific failures, and live OpenSubtitles account behavior remain manual QA.
- Manual-device persistence and last-renderer relaunch ordering now have unit coverage, but not UI relaunch automation.
- Hardware reconnect/resume proof, renderer subtitle compatibility profiles, hardware queue/loop/slideshow matrices, and WallMapper device-to-video auto-play flows are roadmap items.
