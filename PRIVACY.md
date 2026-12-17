# Privacy

Daily Note Window is local-first.

## Data

- Notes remain ordinary Markdown files inside the selected Obsidian Vault.
- The plugin uses Obsidian's own Vault and Daily Notes configuration.
- The project has no analytics, telemetry, account system, cloud service, or remote API.
- The Launcher and plugin communicate through a local Unix socket in a private per-user directory, `/tmp/com.nar.daily-note-window-<uid>/`.

## Keyboard permissions

The macOS Launcher asks for Accessibility and Input Monitoring permissions so it can recognize a clean double press of the `Option` modifier key while other apps are active.

The monitor does not store typed characters. Key and mouse events are only used to reject an `Option` press that was part of another keyboard or mouse chord.

## Diagnostics

The Launcher and plugin write local diagnostic state under the private `/tmp/com.nar.daily-note-window-<uid>/` directory. These files contain runtime status such as process IDs, window geometry, permission state, and startup messages. They do not contain note contents or window titles, are not uploaded by the app, and are normally removed when temporary storage is cleaned. Older Beta versions may have left diagnostic files at `/tmp/com.nar.daily-note-window-*.json` and `/tmp/com.nar.daily-note-window-*.log`; review and remove those separately if needed.

When filing an issue, review diagnostic files before attaching them. Do not publish private note content, Vault names, usernames, or unrelated application titles.
