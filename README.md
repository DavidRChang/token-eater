# Token Eater (Open Source Edition) 🐔🐉🦫🐶

> **A cozy, open-source desktop pet that eats coins every time your AI coding agent burns tokens.**
> Works locally with **Claude Code**, **Codex**, **Antigravity**, and **Grok Build** — with **optional Zero-File-Access Local OpenTelemetry (OTel)** mode and **1-Click Custom Pet `.png` / `.zip` import** (OBS-ready for Vibestreamers!).

---

## ✨ What's Included Free & Open-Source

- **4 Free Playable Pets:**
  1. 🐔 **Golden Egg Hen** (classic desktop chonk)
  2. 🐉 **Mini Dragon** (hoards gold coins + orbiting baby dragon subagents!)
  3. 🦫 **Capybara** (chills in a hinoki onsen tub)
  4. 🐶 **Corgi** (fluffy bread loaf on a plaid cushion)
- **Full Gameplay & Accessories:** 4 chonk stages as your session % climbs, golden egg drops, hat/glasses/chain dress-up, click-to-pet + hearts + quips, double-click confetti party dance, Stardew-style pet bond progression, multi-agent walk-swaps, orbiting subagent babies, and Share Chonk Passport Cards.
- **1-Click Custom Pet Import (`.png` / `.zip` / `.tepet`):** Drop your own sprite sheet or stream mascot right onto your desktop!
- **OBS & Vibestreamer Friendly:** Transparent always-on-top window ready for Twitch / YouTube Live / Kick coding streams — see [docs/OBS_STREAMER_GUIDE.md](docs/OBS_STREAMER_GUIDE.md).
- **100% Local & Auditable Privacy:** Zero cloud analytics, zero Steamworks DRM, zero prompt/code storage — plus a **Strict Privacy Local OTel Mode** that never even opens `~/.claude/projects/`. See [docs/PRIVACY.md](docs/PRIVACY.md).

---

## 🎨 Official Pet Packs & Creator Skin Marketplace

The entire engine and 4 starter pets are **100% free and MIT open-source**.
Want to support development and collect more hand-crafted pets?

- **Official 8-Pet Collection** (*Pony, White Bunny, Inkbox Octopus, Little Lamb, Duckling, Terminal Bot, Axolotl, EggTart the Tabby Cat*):
  - **$1.99** per pet, or **$4.99** for the complete **8-Pet Bundle** on **`changbrothersgames.com`** *(launching soon)*!
- **Creator Skin Marketplace (85% to Artists!):**
  - Artists & VTuber illustrators can submit original pet packs (`.tepet`) to our curated store — creators keep **85%** (we only take a 15% commission to cover payment processing & hosting).

---

## 🚀 Quick Start (Run From Source in Godot 4)

1. Install **Godot 4.7+** (Standard Edition — no GodotSteam or C++ plugins required).
2. Clone this repo:
   ```bash
   git clone https://github.com/dcbrosstudio/token-eater-open.git
   cd token-eater-open
   ```
3. Run directly:
   ```bash
   godot --path godot
   ```

### 🔒 Strict Privacy Mode (Zero File Access — Claude Code Local OTel)

Prefer that Token Eater **never opens `~/.claude/projects/*.jsonl` at all**?
Launch with `--strict-privacy` (binds a pure-GDScript OTLP listener strictly on `127.0.0.1:4318`):

```bash
godot --path godot -- --strict-privacy
```

Then enable Claude Code's native local OpenTelemetry metrics exporter:

```bash
export CLAUDE_CODE_ENABLE_TELEMETRY=1
export OTEL_METRICS_EXPORTER=otlp
export OTEL_EXPORTER_OTLP_PROTOCOL=http/json
export OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318
```

Claude Code will push **only numeric token counters** to `127.0.0.1:4318` — Token Eater never reads a single log file!

---

## 🧪 Running Tests

```bash
python tools/run_tests.py
```

---

## 📜 License

- **Source Code (`godot/scripts/`, `godot/scenes/`, `tools/`):** Licensed under the **MIT License** (see [LICENSE](LICENSE)).
- **Art & Character Assets (`godot/assets/sprites/`):** Free for personal use and running Token Eater; **commercial redistribution or resale of Chang Brothers Games character art/sprites is prohibited** without written permission.
