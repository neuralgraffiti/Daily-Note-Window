# Changelog

## 0.3.0-beta.2 - local build (unreleased)

- Moved launcher commands and diagnostics into a private per-user directory; upgrade the plugin and launcher together because the socket path changed.
- Made unfinished window summons cancellable and opened the note behind an inactive preliminary reveal before focusing its editor.
- Added an opt-in macOS window-order check; manual testing verified cross-Desktop summon and cold-start launch on the current build.
- Removed the static green marker beside the date because it did not communicate changing date state.

## 0.3.0-beta.1 - 2026-08-10

- First public Beta.
- Added a dedicated Obsidian-native Daily Note window with previous/next/today navigation.
- Added a lightweight macOS Launcher and global double-`Option` toggle.
- Added pinning, local light/dark appearance, window reuse, and Space-aware summon behavior.
- Kept the Markdown file as the only source of truth.
- Detached the Daily Note pop-out from its parent window during show, minimize, and restore.
- Added reproducible checks, release packaging, public documentation, privacy disclosure, and CI.

## 0.2.4 - 2026-08-10

- Isolated Daily Note window minimization from its Obsidian parent relationship.

## 0.2.3 - 2026-08-01

- Added focus-based show/hide semantics and current-Space summon behavior.

## 0.2.2 - 2026-08-01

- Added reliable toggle behavior and dedicated-window cleanup.
