# Token Eater (Open Source Edition) 🐔🐉🦫🐶

> **A cozy, open-source desktop pet that eats coins every time your AI coding agent burns tokens.**
> Works locally with **Claude Code**, **Codex**, **Antigravity**, and **Grok Build** — with an optional **Strict Privacy Mode** (Claude Code's own local OpenTelemetry, zero file access) and **1-click custom pet `.png` / `.zip` import** (OBS-ready for vibestreamers!).

---

## ⬇️ Download (Windows)

- **Microsoft Store (Recommended — free, Microsoft-signed, no SmartScreen warning):**
  https://apps.microsoft.com/detail/9P039WVD51WH
- **GitHub Releases (portable `.zip` + `SHA256SUMS.txt`):**
  https://github.com/DavidRChang/token-eater/releases/latest

---

## ✨ What's Included

- **4 free playable pets:**
  1. 🐔 **Golden Egg Hen** (classic desktop chonk)
  2. 🐉 **Mini Dragon** (hoards gold coins + orbiting baby dragon subagents!)
  3. 🦫 **Capybara** (chills in a hinoki onsen tub)
  4. 🐶 **Corgi** (fluffy bread loaf on a plaid cushion)
- **Full gameplay & accessories:** 4 chonk stages, golden egg drops, hat/glasses/chain dress-up, click-to-pet + hearts + quips, head rubs (move the mouse back and forth over the pet's head), double-click party dance, pet bond progression, multi-agent hens, orbiting subagent babies, and share cards.
- **Custom pet import (`.png` / `.zip` / `.tepet`):** drop your own sprite sheet or stream mascot onto your desktop — see [docs/CUSTOM_PETS.md](docs/CUSTOM_PETS.md).
- **OBS & vibestreamer friendly:** transparent always-on-top window — see [docs/OBS_STREAMER_GUIDE.md](docs/OBS_STREAMER_GUIDE.md).
- **Local and auditable:** no analytics, no Steamworks, nothing sent to us. Exactly what is read, where, and when is in [docs/PRIVACY.md](docs/PRIVACY.md).

---

## 🎨 Official Pet Packs & Creator Skin Marketplace

The engine and 4 starter pets are **free and open source** (MIT code; see the art notice in [LICENSE](LICENSE)).
Want to support development and collect more hand-crafted pets?

- **Official 8-Pet Collection** (*Pony, White Bunny, Inkbox Octopus, Little Lamb, Duckling, Terminal Bot, Axolotl, EggTart the Tabby Cat*):
  - **$1.99** per pet, or **$4.99** for the complete **8-Pet Bundle** at **[changbrothersgames.com/games/token-eater/store](https://changbrothersgames.com/games/token-eater/store)**!
- **Creator Skin Marketplace (85% to Artists!):**
  - Artists & VTuber illustrators can submit original pet packs (`.tepet`) to our curated store — creators keep **85%** (we only take a 15% commission to cover payment processing & hosting).

---

## 🚀 Quick Start (run from source in Godot 4)

1. Install **Godot 4.7** (standard edition — no GodotSteam or C++ plugins required).
2. Clone and import once:
   ```bash
   git clone https://github.com/DavidRChang/token-eater.git
   cd token-eater
   godot --headless --path godot --import
   ```
3. Run:
   ```bash
   godot --path godot
   ```

### 🐧 Linux

- **Needs a 64-bit Intel/AMD PC (x86_64) and glibc 2.28 or newer**, which any mainstream distribution of the last few years
  has. Not built for ARM (Raspberry Pi) or for Alpine (musl).
- **Needs X11, or XWayland on a Wayland desktop** (most desktops have it already): Wayland itself lets no app place its own
  window or stay on top. Godot picks X11 by itself.
- **Tested on KDE Plasma 6, GNOME 46 and 51 (Wayland) and Xfce 4.18 (X11)**; the package starts on Ubuntu 22.04, 24.04 and
  26.04, Debian 12, Fedora 45 and Arch. Tiling window managers (Sway, Hyprland, i3) are untested.
- On an X11 desktop, **window compositing has to be on** (it usually is), or the pet sits in a black box.
- On Wayland a mouse that rests for 3 seconds counts as gone (the game is not told when it moves on to another app), so an
  open bubble closes; move the mouse and it is back. Clicks are not affected.
- On KDE a **full-screen app you are using covers the pet**; it is back once you leave full screen. On GNOME and Xfce the
  pet stays on top.
- To build a portable `.tar.gz`, see [Exporting a build](#-exporting-a-build).

### 🍎 macOS

- **Apple silicon with macOS 13 or newer, Intel with macOS 11 or newer** (one app for both).
- To build a `.dmg`, see [Exporting a build](#-exporting-a-build). If it is **not notarized**, macOS blocks the first start: open
  the app once, close the warning (not "Move to Trash"), then choose **System Settings → Privacy & Security → Open Anyway**
  within an hour.

### 💡 Good to know

- **Usage % appears a few minutes after you start using your AI agent** (until then, the bar shows live tokens eaten).
  Antigravity's % comes from Antigravity's own local server, so it shows up once Antigravity is open and in use.
- **Read-only on `~/.claude`:** Token Eater Open never modifies `~/.claude/settings.json` or any other Claude Code file.
  There is no auto-continue in this edition.

### 🐣 Pet-Only Mode (no AI agent needed)

If the first launch finds no AI agent on your computer, the picker offers **"I haven't installed an AI agent yet, I just
want a cute pet"**, already ticked. In this mode no agent folder is read and nothing asks you to install one:

- **Click the pet** to toss it a coin: +10,000 tokens each, with combos, Lv1 to Lv4, and a deflate at 100% (100 coins).
- **Rub its head** with the mouse (no button held) for a blush, hearts and friendship points.

Installed an agent later? Tick it under **Settings → Number of agents**. Your pet, its outfit, eggs and friendship stay.

### 🔒 Strict Privacy Mode (zero file access — Claude Code local OpenTelemetry)

In the default mode Token Eater reads Claude Code's local transcripts for token counts (see [docs/PRIVACY.md](docs/PRIVACY.md)).
If you'd rather it **never opens anything under `~/.claude`**, use Strict Privacy Mode: the only token source is a listener on
`127.0.0.1` that accepts Claude Code's own OpenTelemetry metrics.

```bash
godot --path godot -- --strict-privacy                 # or "strict_privacy": true in config.json
godot --path godot -- --strict-privacy --otel-port=4319  # another port (1024-65535), or "otel_port" in config.json
```

Then turn on Claude Code's OTLP/HTTP **JSON** metrics exporter (in the shell you start `claude` from):

```bash
export CLAUDE_CODE_ENABLE_TELEMETRY=1
export OTEL_METRICS_EXPORTER=otlp
export OTEL_EXPORTER_OTLP_PROTOCOL=http/json
export OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318
export OTEL_METRIC_EXPORT_INTERVAL=5000   # optional: report every 5 s instead of every 60 s
```

Only `POST /v1/metrics` with JSON is accepted (protobuf / gzip get a clear `415`; logs and traces get `404`), and only the
`claude_code.token.usage` counts are used. In this mode the session % / weekly bars, other agents' hens, the "?" jump
and reset tickets are off, because each of them needs a file under `~/.claude` or another agent's folder.

### ⚙️ Settings in `config.json`

| Key | Default | Meaning |
| --- | --- | --- |
| `strict_privacy` | `false` | Strict Privacy Mode (same as `--strict-privacy`) |
| `otel_port` | `4318` | Port of the local OTel listener in Strict Privacy Mode (same as `--otel-port=`), clamped to 1024–65535 |
| `session_usage.enabled` | `true` | Default mode: show Claude's official session % (asks `api.anthropic.com` with Claude Code's own login; see PRIVACY.md) |

---

## 📦 Exporting a build

```bash
python tools/prepare_export.py        # copies config.json, prizes.json, reset_offers.json, win_passthrough.ps1 into godot/bundle/
godot --headless --path godot --export-release "Windows Desktop"   # or "Linux", "macOS"
```

The presets use the stock Godot 4.7 export templates (no PCK encryption) and write to `build/oss/windows/`, `linux/` or
`macos/`; create that folder first (`build_release.py` below does it for you). Exported builds keep
their saves in their own **`Token Eater Open`** user-data folder, so they never touch the Steam edition's saves.

**GitHub Release (Windows x64):**

```bash
python tools/build_release.py         # version from godot/project.godot -> build/release/TokenEater-v<version>-win64.zip
```

It rebuilds `godot/bundle/`, exports, audits the exe's embedded PCK (only files from this repo, no tests), and packs
the exe with `Run-Strict-Privacy-OTel.bat`, the docs and `THIRD_PARTY_NOTICES.txt` into a zip with fixed timestamps,
plus `build/release/SHA256SUMS.txt`.

**Linux (x86_64):**

```bash
python tools/build_release.py --linux # -> build/release/TokenEater-v<version>-linux-x86_64.tar.gz + SHA256SUMS-linux.txt
```

Same steps and checks, on any system with Godot's Linux export templates. To play, unpack it and run `./TokenEaterOpen.x86_64`
(Strict Privacy Mode: `./TokenEaterOpen.x86_64 --strict-privacy`).

**macOS (`.dmg`, Apple silicon and Intel):**

- On GitHub: **Actions → macOS build → Run workflow**, or push a `v*` tag; the `.dmg` is under the run's artifacts. Signing and
  notarization start once the secrets listed in [`.github/workflows/macos.yml`](.github/workflows/macos.yml) are set.
- On a Mac, with `GODOT=/Applications/Godot.app/Contents/MacOS/Godot` and Godot's export templates installed:
  `python3 tools/build_release.py --macos` -> `build/release/TokenEater-v<version>-macos-universal.dmg` +
  `SHA256SUMS-macos.txt`.

---

## 🧪 Running Tests

```bash
python tools/run_tests.py             # imports the project on first run, then every godot/tests/test_*.gd
python tools/run_tests.py otel roster # only some
```

---

## 📜 License

- **Source code (`godot/scripts/`, `godot/scenes/`, `godot/tests/`, `tools/`):** MIT License (see [LICENSE](LICENSE)).
- **Art & character assets (`godot/assets/`):** free to use for running, building and modding Token Eater for personal use; **commercial redistribution or resale of Chang Brothers Games character art/sprites is prohibited** without written permission.
