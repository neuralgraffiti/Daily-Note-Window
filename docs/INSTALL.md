# Beta installation

Daily Note Window currently ships as two cooperating components:

1. an Obsidian plugin;
2. a lightweight macOS Launcher.

## Requirements

- macOS 14+
- Apple Silicon Mac for the prebuilt Beta Launcher
- Obsidian 1.8+
- an existing Vault with the Daily Notes core plugin configured

## Install the Obsidian plugin

1. Download the plugin archive for your chosen version (for the original GitHub Beta, `daily-note-window-plugin-0.3.0-beta.1.zip`; for a local build, use the archive in `release/`).
2. Unzip it. The archive contains a `daily-note-window-v2` folder.
3. Copy that folder to `<your-vault>/.obsidian/plugins/`.
4. In Obsidian, open **Settings → Community plugins** and enable **Daily Note Window**.

The on-disk plugin directory intentionally keeps the historical ID `daily-note-window-v2` so existing Beta users can upgrade without creating a duplicate plugin.

## Install the macOS Launcher

1. Download the launcher archive for your chosen version (for the original GitHub Beta, `Daily-Note-Window-macOS-arm64-0.3.0-beta.1.zip`; for a local build, use the archive in `release/`).
2. Unzip it and move `Daily Note Window Standalone.app` to `~/Applications` or `/Applications`.
3. Open the app once. It runs as a menu-less background utility.
4. In **System Settings → Privacy & Security**, grant the app:
   - Accessibility
   - Input Monitoring
5. Open Obsidian and double-press `Option`.

The Beta app is ad-hoc signed and not notarized. If Gatekeeper blocks the first launch, open **System Settings → Privacy & Security** and choose **Open Anyway** after confirming that the archive checksum matches `SHA256SUMS.txt` in the Release.

## Start at login

The Launcher must remain running for the global shortcut to work. To register its login item:

```bash
open -a "Daily Note Window Standalone" --args --install-login-item
```

macOS may ask you to approve the item in **System Settings → General → Login Items**.

## Upgrade

1. Quit the Launcher from Activity Monitor if it is running.
2. Replace the app with the new version and open it again.
3. Replace the three plugin files inside `.obsidian/plugins/daily-note-window-v2/`.
4. Reload Obsidian or reload the plugin.

Upgrade the plugin and launcher together: starting with local version `0.3.0-beta.2`, both components use a private per-user socket path that is incompatible with the original GitHub Beta endpoint. Keep a copy of the original archives for rollback. Your Daily Note Markdown files and Daily Notes configuration are not stored in either component.

## Uninstall

1. Disable **Daily Note Window** in Obsidian.
2. Remove `<your-vault>/.obsidian/plugins/daily-note-window-v2/`.
3. Remove `Daily Note Window Standalone.app`.
4. Remove or disable its Login Item in System Settings.

Uninstalling does not delete Daily Note files.

## Troubleshooting

- **Double Option does nothing:** confirm the Launcher process is running and both macOS permissions are enabled.
- **The wrong Vault responds:** only one Vault currently owns the local socket. Close other Obsidian Vault windows, then reload the plugin in the intended Vault.
- **The main Obsidian window appears:** the editor still runs inside Obsidian. Full cold-start isolation is a known Beta limitation.
- **Stage Manager groups the windows:** macOS may group both windows because they belong to the same Obsidian process, even though the Daily Note pop-out has no parent window.
