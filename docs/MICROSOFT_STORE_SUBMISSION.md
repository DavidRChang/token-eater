# Microsoft Store (MSIX) Submission Guide

This guide packages **Token Eater (Open Source Edition)** as a `runFullTrust` Windows Desktop MSIX so Windows users can install it from the Microsoft Store with zero SmartScreen warnings (Microsoft re-signs the package during certification).

## 1. Reserve Your App in Microsoft Partner Center
1. Open [Microsoft Partner Center](https://partner.microsoft.com/dashboard) (individual developer registration is free).
2. Go to **Apps and games -> New product -> MSIX or PWA app**, reserve the name **Token Eater**.
3. Open **Product management -> Product Identity** and copy these three values:
   - `Package/Identity/Name`
   - `Package/Identity/Publisher` (`CN=...`)
   - `Package/Properties/PublisherDisplayName`

## 2. Build the Store-Ready `.msix`
Run from the repo root with your exact Partner Center values:

```powershell
python tools/build_msix.py 0.3.1 --skip-export `
  --identity-name "YOUR_IDENTITY_NAME" `
  --publisher "CN=YOUR-PUBLISHER-GUID" `
  --publisher-display-name "YOUR_PUBLISHER_DISPLAY_NAME"
```

Output: `build/release/TokenEater-v0.3.1-win64.msix` (unsigned — Microsoft Partner Center re-signs it automatically during certification).

## 3. Recommended Store Listing Settings
- **Category:** `Utilities & tools` (or `Personalization`)
- **Pricing:** Free
- **Age rating:** Everyone (no user-generated online chat, no violence, no gambling)
- **Privacy policy URL:** `https://github.com/DavidRChang/token-eater/blob/main/docs/PRIVACY.md`

## 4. Notes for Certification (Copy-Paste)
```text
Token Eater is an open-source Windows desktop pet for developers using local AI coding tools (Claude Code, Codex, Antigravity, Grok Build).
Full source code: https://github.com/DavidRChang/token-eater

Why runFullTrust is required:
1. Read-only local usage monitoring: Reads numeric token usage counters from local AI CLI tool folders (e.g., ~/.claude/projects/, ~/.codex/sessions/) or receives local OpenTelemetry metrics on 127.0.0.1:4318. It never modifies agent configuration files and never uploads prompts or code.
2. Transparent click-through window: Launches a small, bundled, open-source PowerShell helper (win_passthrough.ps1) that toggles the Win32 WS_EX_TRANSPARENT window flag so clicks pass through transparent areas of the pet overlay to the user's editor underneath.

How to test without any AI coding tool installed:
1. Launch Token Eater and pick a starter pet on the onboarding window.
2. Click the pet to pet it (hearts and speech quips), double-click for the party dance, or click the menu button next to the bottom bar to open the Dashboard (Collection, Pets, Settings, and custom PNG pet import).
```
