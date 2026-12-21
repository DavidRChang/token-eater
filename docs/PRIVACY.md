# Privacy & Security Architecture

Token Eater is built for developers who care deeply about local privacy.

## Guarantee
- **Zero telemetry / zero analytics:** No usage data, prompts, filenames, or code are ever sent to our servers.
- **100% open-source & auditable:** Every line of file-watching and OTel code lives in `godot/scripts/`.

## Two Ways to Feed Token Counts

### Mode 1: Strict Privacy Mode (Recommended for Security-First Devs)
Launch with `--strict-privacy` (or set `"strict_privacy": true` in `config.json`).
- **Files touched:** **ZERO.** Token Eater does not open `~/.claude/projects/` and does not spawn WSL/PowerShell.
- **How it works:** `godot/scripts/OtelReceiver.gd` binds a local HTTP listener strictly on `127.0.0.1:4318` and parses only `claude_code.token.usage` numeric counters pushed by Claude Code's native OpenTelemetry exporter.

### Mode 2: Zero-Setup Local Log Mode (Default)
- `godot/scripts/UsageWatcher.gd` reads only the numeric `usage` token counters from local session files and immediately discards all other fields. Nothing is stored or transmitted.
