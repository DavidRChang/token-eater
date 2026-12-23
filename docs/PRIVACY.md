# Privacy & Security — Token Eater (Open Source Edition)

This page lists **everything** the open-source edition reads, runs, opens and sends. Every item points at the script
that does it (all under `godot/scripts/`), so you can check it yourself. There are three modes:

- **Default Mode** — zero setup: reads your AI agents' local usage logs.
- **Strict Privacy Mode** — `--strict-privacy` or `"strict_privacy": true` in `config.json`: reads nothing under
  `~/.claude` or any other agent's folder; Claude Code pushes token counts to a local OpenTelemetry listener instead.
- **Pet-Only Mode** — for players without an AI agent, chosen in the first-launch picker: reads no agent's folder and has
  no token source at all; clicks feed the pet.

## In every mode

- **No analytics, no telemetry, no Steamworks.** `Telemetry.gd` and `AbTest.gd` are no-op stubs in this edition and
  there is no GodotSteam addon.
- **Nothing is ever sent to Chang Brothers Games.** The reset-offer feed download is disabled (`ResetFeed.URL` is
  empty); only the `reset_offers.json` that ships with the game is read.
- **Prompts, code and message text are never stored or sent.** When a log line is parsed, only its token counts,
  model name, session id, request/message id and timestamp are used, in memory.
- **Read-only on `~/.claude` and every other agent's folder.** Token Eater Open never modifies `~/.claude/settings.json`
  (or any other file there), never installs anything into your shell and never reopens Claude Code. The Steam
  edition's optional "Auto-continue Claude" is not part of this edition (removed in 0.3.1, with `ClaudeSettings.gd`,
  `AutoRetryMac.gd` and the vendored `claude-auto-retry` helper).
- **What Token Eater writes:** its own data folder only — the repository root when run from source, or the
  `Token Eater Open` user-data folder in an exported build (Windows `%APPDATA%\Token Eater Open`, macOS
  `~/Library/Application Support/Token Eater Open`, Linux `~/.local/share/Token Eater Open`). That holds progress
  (`state.json`, `inventory.json`, `pet_bonds.json`, `daily_burn.json`, `window.json`) and two local logs,
  `events.jsonl` and `token_samples.jsonl`, which record token counts, model names and times. Share cards you save go
  to `Pictures/Token Eater/`. Custom pets you import are copied into `custom_pets/`.
- **Local ports:** `127.0.0.1:47231` (TCP) so only one copy runs at a time (`SingleCopy.gd`); in Strict Privacy Mode
  also `127.0.0.1:<otel_port>` (below). Nothing listens on other interfaces.
- **Helper processes:**
  - Windows: a hidden PowerShell runs `tools/win_passthrough.ps1` (`WinPassthrough.gd`; an exported build copies the
    bundled script to its user-data folder first). It makes the pet window click-through and keeps windows on top.
    In Default Mode, clicking the hen's "?" also has it list running processes and window titles to bring the
    waiting Claude terminal to the front. It reads no files and makes no network connections. If the script is
    missing, the game runs without click-through.
  - When you copy a share card: PowerShell (Windows) puts the image on the clipboard; on macOS `open -R` shows it in
    Finder (`ShareCard.gd`).
  - Links (for example Claude's usage settings page) open in your browser only when you click them.

## Default Mode — what is read

| What | Read by | Why |
| --- | --- | --- |
| `~/.claude/projects/**/*.jsonl` (or `$CLAUDE_CONFIG_DIR/projects`) | `UsageWatcher.gd` via `TokenEngine.gd` | Token counts of Claude Code replies. Lines are parsed as JSON in memory. Files are read from where reading stopped; a session that becomes active is read from its start (new lines are what count). |
| `~/.claude/sessions/<pid>.json` and subagent metadata | `ClaudeStatus.gd` | Busy / waiting / idle state (the thinking bubble, the "?"), number of parallel sessions and subagents. |
| `~/.claude/.credentials.json` (macOS: the Keychain item `Claude Code-credentials` via `/usr/bin/security`) | `SessionUsage.gd` | Claude Code's login token, sent **only** to `https://api.anthropic.com/api/oauth/usage` every 60 s to show the official session % / weekly bars. On by default (`session_usage.enabled` in `config.json`); off with `"enabled": false`. |
| `~/.claude.json` | `Main.gd` / `ResetTicket.gd` | Only the free-reset-ticket fields, to show a ticket reminder. |
| Other `~/.claude*` folders, `~/.codex` (`$CODEX_HOME`), `~/.grok` (`$GROK_HOME`), `~/.gemini/antigravity` (`$ANTIGRAVITY_HOME`) | `Accounts.gd`, `ClaudeSource.gd`, `CodexUsage.gd`, `GrokUsage.gd`, `AntigravityUsage.gd` | Found accounts can get their own hen; the hens you keep read those agents' local usage logs. Antigravity quota is asked from Antigravity's own language server on `127.0.0.1`. |
| Claude Code inside WSL (Windows) | `WslClaude.gd` | Runs `cmd.exe /c wsl.exe …` in the background to find and read Claude Code logs inside running WSL distros (a stopped distro is not started). |

Everything in this table is only **read**. When Claude hits a usage limit the hen naps until the reset
(`AutoContinue.gd`, which only watches the session % above); nothing is changed in Claude Code's settings.

The usage % (Claude's session bar, Codex / Antigravity bars) appears a few minutes after you start using your AI agent;
until then, the bar shows live tokens eaten.

## Pet-Only Mode

Offered (and ticked) in the first-launch picker when no AI agent was found; saved as `"pet_only": true` in `window.json`.
Finding that out is Default Mode's look at the agent folders above, so it happens once, before you press Start.
Strict Privacy Mode does not look for agents, so its picker does not offer this.

From then on nothing in the Default Mode table is opened, listed or read, WSL is not asked, no request goes to
Anthropic, and the Strict Privacy Mode listener is not opened either. Each click on the pet adds 10,000 tokens to its own count
(`TokenEngine.feed_coin`). Ticking an agent under Settings → Number of agents ends this mode and starts Default Mode
(or Strict Privacy Mode, if that is on).

## Strict Privacy Mode

Turn on with `--strict-privacy` (allowed in exported builds) or `"strict_privacy": true` in `config.json`
(repository root when run from source; `godot/bundle/config.json` via `tools/prepare_export.py` for an export).
Port: `--otel-port=<port>` or `"otel_port"` (default 4318, clamped to 1024–65535).

**Never opened, listed or read in this mode:** `~/.claude/projects`, `~/.claude/sessions`, `~/.claude/.credentials.json`,
the macOS Keychain, `~/.claude.json`, `~/.claude/settings.json`, `~/.claude-auto-retry`, other `~/.claude*` folders,
Codex / Grok / Antigravity folders, and WSL. No request goes to Anthropic or anywhere else.

**Turned off, because each needs one of those files:** session % and weekly bars, hens for other agents and accounts,
the busy / waiting bubble and the "?" jump, reset-ticket reminders.

**What still happens:**
- `OtelReceiver.gd` listens on `127.0.0.1:<otel_port>`. It accepts only `POST /v1/metrics` with
  `Content-Type: application/json` (plain or chunked), refuses requests that carry an `Origin` header (web pages) or a
  `Host` other than 127.0.0.1 / localhost, and answers `415` to protobuf or compressed bodies. If the port is taken,
  the pet shows the error instead of silently counting nothing.
- Claude Code's exporter sends all its metrics (cost, lines changed, commits, active time …) with attributes such as
  session id, app version and account / organization ids. Token Eater uses **only** `claude_code.token.usage` values
  with their `type`, `model` and `session.id`; everything else is discarded and never stored.
- Existence checks (no listing, no reading): whether the default `~/.claude` folder exists (for example the
  "found" label in the agent picker).
- The Windows click-through helper, the single-copy port, the share-card clipboard helper and the game's own data
  folder, as in "In both modes".

## Reporting a problem

Found something that reads, writes or sends more than this page says? Please open an issue — that is a bug.
