# CastController is a thin state holder over deep collaborators

`CastController` had grown into a god-object orchestrating seven unrelated jobs (discovery, casting, transport, Up Next, slideshow, subtitles, persistence) with ~23 published properties and a fleet of single-adapter seams existing only to make it testable. We decided to keep `CastController` as a thin `@MainActor` SwiftUI state holder and move orchestration into deep modules — the **Up Next engine** (Up Next + slideshow deck + progression), **Subtitle session** (subtitle state + search/load/download), **Discovery service** (devices + scan + manual add + diagnostics), and the existing **Casting session** — with **Subtitle search** split as a pure module from the **OpenSubtitles client** network shell.

The trade-off: more files and one extra layer of indirection, in exchange for locality (each concern has one home), interfaces that are the test surface, and the collapse of seams (`SlideshowSleeping`, the OpenSubtitles stores, `WallCastDataStore`) from top-level injection points into internal collaborators. A future reviewer seeing the indirection should not re-merge these back into the controller.

Status: accepted
