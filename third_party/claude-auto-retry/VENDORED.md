# claude-auto-retry (vendored)

- Source: npm `claude-auto-retry@0.7.3` (https://github.com/cheapestinference/claude-auto-retry), MIT — see LICENSE.
- Tarball: https://registry.npmjs.org/claude-auto-retry/-/claude-auto-retry-0.7.3.tgz
- sha256: 5b07a40601bc38fb96bd7f8d6c5894cbea206eca6b90a5c8236e1472c533ae9f
- Copied unchanged: bin/, src/, launchd/, systemd/, LICENSE, package.json (README, CHANGELOG, llms.txt and tests left out).

Shipped in the macOS build (tools/prepare_export.py copies this folder into godot/bundle/claude-auto-retry/).
Token Eater only runs `node bin/cli.js install` / `uninstall` after the player turns on
"Auto-continue Claude" and allows it (godot/scripts/AutoRetryMac.gd). Never `install-hook` / `install-timer`.
To update: replace these files from a newer npm tarball and update the version + sha above.
