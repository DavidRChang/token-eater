# Creator Skin Marketplace Guide (85% Revenue Share)

Artists, pixel artists, and VTuber illustrators can sell original Token Eater pet packs on the official Token Eater store (`changbrothersgames.com`).

## Revenue Split
- **Creators keep 85%** of net sales.
- **Platform commission: 15%** (covers payment processing, global VAT/sales tax via Merchant of Record, hosting, and manual review).
- Payouts are sent monthly once your balance reaches $20 USD (Wise / PayPal).

## Pack Format (`.zip`)
Your submission should follow the standard [Custom Pets format](CUSTOM_PETS.md) so buyers can import it in 1 click (**Dashboard -> Pets -> Import Pet**):

### Option A: Quick Sprite Pack (minimum)
```text
my_pet/
  pet.json          (name, author, facing, scale + the store fields below)
  pet.png           (single transparent PNG or 4-frame Lv1..Lv4 horizontal strip)
```

### Option B: Full Animated Rig Pack (recommended — sells best!)
```text
my_pet/
  pet.json
  rig/anchors.json                      (per-level anchors + optional "acc_fit" accessory fitting)
  rig/body_1.png .. body_4.png
  rig/head_1.png .. head_4.png          (optional)
  rig/head_open_1..4.png + mouth_1..4.png (optional)
  rig/head_sleep_1..4.png               (optional)
  rig/head_over_1..4.png, rig/face_over_1..4.png (optional front layers: ears in front of hats, gills in front of glasses)
  nest.png + nest_front.png             (optional custom home, 512x256)
  bedtime.png                           (optional sleep quilt, 256x256)
  walk_lv1.png .. walk_lv4.png + walk.json (optional walk cycle)
  subagent_stand.png, subagent_step.png, subagent_sit.png (optional orbiting babies)
```

See `godot/assets/sprites/characters/corgi/` in this repo for a complete working reference.

### Store fields in `pet.json`
These optional fields make your pet behave like a built-in one after import. Wrong values are ignored, never fatal.

```json
{
  "name": "Moon Cat",
  "author": "Your Name",
  "accessories": true,
  "incompatible_accessories": ["face_headphones", "neck_bow"],
  "personality": "Hype Coach",
  "color": "#f1a851",
  "license": "Personal use only (Your Name)"
}
```

| Field | What it does |
|---|---|
| `incompatible_accessories` | Accessory ids your pet never wears (the game never draws them on it). Ids are listed in `prizes.json`. |
| `personality` | Starting personality, one of the 11 (English, Japanese, Korean name or Chinese key, e.g. `Hype Coach`). Buyers can still change it. |
| `color` | Card colour: `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`. |
| `license` | One short line (200 characters max) that stays with the pack after import. |

Per-level accessory fitting (`acc_fit`) lives in `rig/anchors.json`, see [CUSTOM_PETS.md](CUSTOM_PETS.md#5-the-full-way-a-rig-pack).

### Bundles (several pets, one click)
Put each pet's folder side by side at the top of one `.zip`. **Import Pet** turns every folder into its own pet in a
single click (all or nothing; up to 16 pets, 50 MB per pet, 150 MB in total). Loose files such as a readme or license
text at the top of the zip are left out.

```text
My_Pet_Bundle.zip
  HOW_TO_INSTALL.txt
  LICENSE.txt
  cat/    pet.json, rig/..., nest.png, ...
  fox/    pet.json, rig/..., nest.png, ...
  owl/    pet.json, pet.png
```

## Content & Review Rules (Manually Reviewed)
Every paid listing is manually reviewed before going live:
1. **Original IP only:** You must own the rights to the artwork. Fan art or copyrighted third-party characters (e.g., Pokemon, Sanrio, anime/game IPs) cannot be sold on the store.
2. **All-ages / SFW only:** No 18+, NSFW, gore, or hate content.
3. **Working import:** Test your `.zip` inside Token Eater (**Import Pet**) before submitting to verify there are no broken frames or transparent-edge artifacts, and check the game log for `[custom_pets]` lines about ignored `pet.json` fields.
4. **Pricing:** Recommended $1.99–$4.99 per pet pack (creators choose their price).

## How to Submit (Phase 1 — Curated Store)
1. Test your `.zip` locally in Token Eater (`Dashboard -> Pets -> Import Pet`).
2. Prepare 2–3 preview images (PNG/GIF) showing your pet in action.
3. Submit your pack via the Creator Submission Form on `changbrothersgames.com` *(opening soon — or open an issue / reach out to Chang Brothers Games)*.
