# Architecture

Daily Note Window deliberately separates global macOS input from Obsidian editor behavior.

## Components

### macOS Launcher

- Swift/AppKit executable packaged as an `LSUIElement` background app.
- Detects a clean double press of `Option`.
- Sends `show` or `toggle` to a local Unix socket.
- Starts Obsidian in the background when the plugin endpoint is unavailable.

### Obsidian plugin

- Owns the local socket endpoint.
- Resolves the Daily Notes folder, filename format, and template from `.obsidian/daily-notes.json`.
- Creates or reuses one pop-out `MarkdownView`.
- Adds scoped date, theme, pin, and open-in-main-window controls.
- Uses Electron window APIs for focus, visibility, always-on-top, Space summon, and parent detachment.

### Markdown file

- Remains the only content source of truth.
- Is read and edited by Obsidian's native editor.
- Is never copied into a second note database.

## Window state contract

- Focused Daily Note + double `Option` → hide.
- Hidden, minimized, background, or another Space + double `Option` → summon and focus.
- Pinning changes window level only; it does not change toggle semantics.
- Space summon temporarily makes the pop-out visible across workspaces, then binds it back to the active Space. A dismissal invalidates pending Space-release and activation callbacks.
- Summon opens the note behind an inactive preliminary reveal; once the file is ready it focuses the pop-out and its editor. A hide request invalidates an unfinished summon so it cannot later refocus or redisplay the window.
- Window display, bounds, editor instance, selected date, and pin state are preserved.
- The pop-out is detached from any Electron parent during show, minimize, and restore.

## Boundaries

The visual window is dedicated, but the editor process belongs to Obsidian. This preserves native editing behavior and is also why macOS may still group it with Obsidian in Stage Manager. `showInactive()` requests a preliminary reveal without focusing the window; whether Obsidian activates during creation or final focus, and whether macOS leaves its main window behind another app, requires on-device verification. The ordering must be checked on-device with the opt-in window-order scenario. Cold-start main-window exposure remains a known limitation.

The current socket path and Launcher identity support one active Vault. Multi-Vault selection requires a versioned routing protocol rather than another window-level workaround.
