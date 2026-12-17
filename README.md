# Daily Note Window

> Turn your Obsidian Daily Note into a lightweight macOS floating window you can bring back at any time.

[![Beta](https://img.shields.io/badge/status-beta-f05a5a)](https://github.com/Nar101/Daily-Note-Window/releases)
[![CI](https://github.com/Nar101/Daily-Note-Window/actions/workflows/ci.yml/badge.svg)](https://github.com/Nar101/Daily-Note-Window/actions/workflows/ci.yml)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111)](docs/INSTALL.md)
[![MIT License](https://img.shields.io/badge/license-MIT-3da639)](LICENSE)

<p align="center">
  <img src="docs/assets/daily-note-window-hero.png" width="720" alt="Daily Note Window showing a privacy-safe demo note">
</p>

Daily Note Window keeps Obsidian's native Markdown editing capabilities while offering a lightweight, Raycast-like entry point: double-tap `Option` to show or hide today's note.

## Features

- Double-tap `Option` anywhere to show or hide the window.
- Edit the actual Daily Note Markdown file directly—no second copy of your data.
- Use Obsidian's native editor, including heading folding, task lists, images, links, shortcuts, and plugin features.
- Go to the previous or next day; click the date to return to today.
- Pin the window on top, switch its light or dark appearance independently, and resize it.
- Bring it back from another macOS Space without changing its display or size.
- Keep the Daily Note window independent of other Obsidian windows when minimizing or restoring it.

## What it isn't

Daily Note Window isn't a standalone Markdown editor or a quick-capture text box. It's an **Obsidian-powered macOS utility**:

- The Obsidian plugin opens and reuses a native `MarkdownView`.
- The lightweight macOS Launcher handles the global double-tap `Option` shortcut and launches Obsidian when needed.
- Your Markdown file remains the single source of truth.

```mermaid
flowchart LR
    A["Double Option"] --> B["macOS Launcher"]
    B -->|"local Unix socket"| C["Obsidian plugin"]
    C --> D["Native MarkdownView pop-out"]
    D <--> E["Daily Note Markdown file"]
```

## Beta requirements

- macOS 14 or later.
- Obsidian 1.8 or later.
- The Launcher in the current release is built for Apple Silicon (`arm64`).
- To detect a global double-tap of `Option`, the Launcher needs Accessibility and Input Monitoring permissions.

For installation, upgrades, permissions, and uninstallation, see [docs/INSTALL.md](docs/INSTALL.md).

## Known limitations

- The editing window runs inside Obsidian, so macOS may still group it with Obsidian when switching between apps.
- The beta app is ad-hoc signed, not notarized by Apple; Gatekeeper may require manual confirmation.
- Only one vault at a time can use the Launcher socket. Vault selection is not yet supported in the UI.
- The double-tap `Option` shortcut is currently fixed; there is no graphical shortcut setting.
- The beta is not in the Obsidian community plugin directory and must be installed manually.

## Privacy

Daily Note Window doesn't upload notes, include telemetry, or run a network service. The Launcher listens only for modifier keys and whether another keyboard or mouse combination occurs; it does not record what you type. See [PRIVACY.md](PRIVACY.md).

## Development

```bash
npm ci
npm run check
swift test
./scripts/build-all.sh
./scripts/package-release.sh
```

For architecture and system boundaries, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Roadmap

- Graphical vault and shortcut selection.
- Developer ID signing, notarization, and an easier installer.
- Intel/Universal builds and more complete multi-display testing.
- Decide whether to submit to the Obsidian community plugin directory based on beta feedback.

## License

[MIT](LICENSE) © 2026 Nar
