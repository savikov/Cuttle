# Changelog

## 0.1.0-alpha.23 — 2026-12-09

- Give the workspace shadow room to fade below the panel.
- Match the dark success wave to the final panel and blend back to Liquid Glass more gradually.

## 0.1.0-alpha.22 — 2026-12-09

- Show a readable Converting status immediately while short jobs finish without opening the full progress screen.
- Use the original rotating BorderBeamKit effect at the showcase scale, rendered in monochrome.
- Match the light success wave to the final panel and shorten its fading edge and particles.

## 0.1.0-alpha.21 — 2026-12-08

- Skip the progress screen for conversions that finish within one second.
- Use the original BorderBeamKit component in monochrome and show a rolling percentage, with reduced-motion support.
- Add optional success auto-close with a custom delay in seconds. The delay starts after the success animation; errors stay open.
- Cancel pending auto-close when returning to the current files or replacing the selection, and pause it during file selection or a drag over the panel.

## 0.1.0-alpha.19 — 2026-12-08

- Fixed a native progress control appearing as a yellow placeholder during the success wave after longer conversions.
- Rendered conversion progress with monochrome SwiftUI shapes and kept native checking controls out of the shader layer.

## 0.1.0-alpha.18 — 2026-12-08

Release candidate for the first GitHub prerelease.

- Added a minimal file-and-plus drop target with eased arrival and blur.
- Separated the drop target and conversion panel to keep their positions stable during handoff.
- Added the original DistortionWavesKit success transition with a monochrome palette and checkmark.
- Kept result actions available while the wave settles and restored the wave for repeat conversions.
- Placed full-width **Show in Finder** above a centered text **Back** action.
- Fixed menu-driven Settings and drop target visibility.
- Translated public documentation and issue reporting into English, updated screenshots, and packaged separate Apple Silicon and Intel builds.
- Set default conversion quality to 100% and simplified the About version to **Alpha 18**.

## 0.1.0-alpha.10 — 2026-12-07

- Added single-file and batch conversion from Finder and the menu bar.
- Bundled media and office engines for offline processing.
- Added image quality, resizing, metadata removal, PDF actions, and archive creation.
- Added output-folder selection, launch at login, and light and dark materials.
- Added partial-result reporting, invalid-input feedback, and source replacement by dropping onto the panel.
