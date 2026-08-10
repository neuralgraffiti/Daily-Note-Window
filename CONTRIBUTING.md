# Contributing

Daily Note Window is an early Beta. Small, focused fixes are welcome.

## Before opening a pull request

1. Reproduce the issue in a development Vault. Do not use a private production Vault as a fixture.
2. Keep Markdown files as the only note source of truth.
3. Avoid changing editor behavior unless the fix cannot be made at the window or plugin boundary.
4. Run:

   ```bash
   npm ci
   npm run check
   swift test
   ```

5. Describe the macOS version, Obsidian version, display/Space setup, and whether Stage Manager was enabled.

Never include private notes, Vault paths, API keys, usernames, or screenshots of unrelated apps in an issue or pull request.
