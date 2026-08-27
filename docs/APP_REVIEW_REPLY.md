# WallCast App Review Reply — Build 1.0 (2)

Do not send this reply until every `<REQUIRED_...>` placeholder is replaced and build `1.0 (2)` is selected in App Store Connect.

## Resolution Center reply

> Hello App Review,
>
> Thank you for the detailed feedback. We addressed each issue in WallCast version 1.0, build 2.
>
> **Guideline 2.4.5(i) — `com.apple.security.network.server`**
>
> WallCast requires this entitlement for its user-initiated LAN casting features. When a user casts a local file, WallCast starts a temporary embedded HTTP listener so the selected television or projector can request the media and byte ranges from the Mac. The same local listener delivers the screen-cast stream and the optional LAN-only Jam page. WallCast also listens for SSDP discovery responses from compatible renderers. These listeners run only for the corresponding user-visible local-network features. Removing the entitlement would prevent the advertised local-file and screen-casting workflows from functioning.
>
> **Guideline 2.1(a) — Review access**
>
> Build 2 includes a deterministic, clearly labelled review path that requires no private account or hardware:
>
> 1. Launch WallCast.
> 2. Choose **Help > Open Review Demo**, or open `wallcast://demo`.
> 3. The **Review Demo — Simulated Devices** window opens with pre-populated simulated renderers, Now Playing, queue content, subtitles, diagnostics, and the Apple-hosted sample stream below.
> 4. Sample stream: https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8
>
> Simulated devices are explicitly labelled and are separate from the physical-hardware demonstration.
>
> **Guideline 2.1(a) — Choose Files / Drop a File**
>
> We repaired every local-file entry point. Choose Files, Finder drag-and-drop, and Finder **Open With WallCast** now use the same renderer-selection and visible recovery flow. If no renderer is available, WallCast opens the renderer chooser with Search Again, manual-IP, and Diagnostics options instead of silently queuing the file. File-picker errors now produce a visible recovery notice.
>
> **Guideline 4 — Main-window recovery**
>
> The Window menu now includes **Show WallCast** (`Command-0`). It recreates or focuses the main window after the user closes it. The menu-bar extra uses the same scene-reopening path.
>
> **Guideline 2.1 — Physical workflow video**
>
> Video showing WallCast 1.0 (2) on a physical Mac with the renderer visible, including discovery/pairing, local-file casting, playback controls, and screen casting:
>
> <REQUIRED_PHYSICAL_MAC_AND_RENDERER_VIDEO_URL>
>
> No account is required for core functionality. The optional OpenSubtitles integration is not required for review. This Mac App Store build excludes AirPlay and declares only the Chromecast Bonjour service it uses.
>
> Thank you for reviewing WallCast 1.0 (2).

## App Review Information — Notes

> WallCast is a DLNA/UPnP and Chromecast control point. Physical casting requires a compatible renderer on the same LAN as the review Mac.
>
> REVIEW DEMO MODE
>
> 1. Launch WallCast.
> 2. Choose Help > Open Review Demo, or open `wallcast://demo`.
> 3. Use the clearly labelled simulated devices to inspect Now Playing, Up Next, subtitles, diagnostics, and recovery UI.
> 4. Sample stream: https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8
>
> Physical workflow video: <REQUIRED_PHYSICAL_MAC_AND_RENDERER_VIDEO_URL>
>
> No account is required. AirPlay is compiled out of this Mac App Store build. Screen casting requests the standard Screen Recording permission. `com.apple.security.network.server` supports the temporary user-initiated LAN listeners used for local-file delivery, screen casting, the optional Jam page, and SSDP discovery responses.

## Evidence before sending

- Standalone source commit: `d707d19e0408d766d08fa71923fc2fe572b8a758`
- Monorepo source commit: `8168440`
- GitHub release: https://github.com/abhidya/WallCast/releases/tag/v1.0.0-build2
- Package SHA-256: `47e36054b147aabd63eaf86d817d161ee7e88f2c5e584d9046cbd6809567895a`
- Package identity: `org.wallmapper.WallCast`, version `1.0`, build `2`, universal `x86_64 arm64`
- Unit suite: 311 executed, 2 skipped, 0 failed
- Focused App Review suite: 8 executed, 0 failed
- Accepted-size review-demo screenshot: `docs/screenshots/app-review/review-demo-2560x1600.png`
- Required before sending: physical video URL, App Store screenshots, selected build, privacy/age/export answers, and final portal review
