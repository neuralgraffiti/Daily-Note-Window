Daily Note Window turns the current Obsidian Daily Note into a focused macOS floating window that can be summoned with a double press of `Option`.

This first public Beta includes:

- Obsidian-native Markdown editing instead of a second editor implementation.
- Global double-`Option` show/hide through a lightweight Swift Launcher.
- Previous day, next day, and return-to-today navigation.
- Always-on-top and local light/dark appearance.
- Space-aware summon behavior that preserves display and window bounds.
- Explicit parent-window detachment during show, minimize, and restore.

Before installing, read [the Beta installation guide](https://github.com/Nar101/Daily-Note-Window/blob/main/docs/INSTALL.md).

Important Beta limitations:

- Requires Obsidian to provide the editor.
- The prebuilt Launcher targets Apple Silicon and macOS 14+.
- The app is ad-hoc signed and not notarized.
- Stage Manager may still group the editor with Obsidian because both windows belong to the same process.
- Multi-Vault selection and shortcut configuration are not yet available.
