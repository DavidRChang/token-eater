# Custom Pets

Put your own pet in Token Eater by dropping a folder into the game's `custom_pets` folder. No code, no tools.

## 1. Find the folder

In the game: **Dashboard → Pets → Open Custom Pets Folder**. The button creates the folder if it is not there yet.

| Version | Folder |
|---|---|
| Full game (Windows) | `%APPDATA%\Token Eater\custom_pets\` |
| Demo (Windows) | `%APPDATA%\Token Eater\demo\custom_pets\` |
| macOS | `~/Library/Application Support/Token Eater/custom_pets/` |
| Running from the repo | `<repo>/custom_pets/` (or `<--data-dir>/custom_pets/`) |

Each pet is one folder inside it. The folder name is the pet's id, for example `custom_pets/my_cat/`.
After adding or changing a pack press **Reload** on the Pets tab (or restart the game).

## 1-Click Import (.png / .zip)

The fastest way: **Dashboard → Pets → Import Pet**, pick one `.png` or `.zip`, done. The game makes the pack folder
for you, reloads, and the new pet shows up on the Pets tab with an "Imported: ..." line under the buttons.

| You pick | What the game does |
|---|---|
| A `.png` with one picture, or a 4-frame strip | Copies it as `pet.png` (same rules as section 2). |
| A `.png` sprite sheet (4 or more rows, 2 or more columns) | Cuts out the first frame of the first row as `pet.png`. The first later row with 4 or more frames becomes the walk animation (`walk_lv1..4.png` + `walk.json`, up to 8 frames). |
| A `.zip` that already holds a pack (`pet.json`, `pet.png` or `rig/anchors.json` inside) | Unpacks that pack. Only `.png` and `.json` files from the pack folder and its `rig/` folder are taken. |
| A bundle `.zip`: several pack folders side by side (for example `cat/`, `fox/`, ... each with its own `pet.json`) | Every folder becomes its own pet, all in one click. If one of them cannot be written, none are kept. Other files in the zip (a readme, a license) are left out. |
| Any other `.zip` | Takes the largest `.png` inside and imports it like a `.png`. |

- The folder name comes from the file name (`My Cat.png` becomes `custom_pets/my_cat/`). An existing pack is never
  overwritten: a second import becomes `my_cat_2`.
- Sheets are found by their empty gaps: frames must not touch each other. A tall 8 x 9 sheet with evenly sized cells
  is also recognised when its frames do touch the cell edges.
- A picture with no transparency and a solid magenta or green-screen background gets that colour removed.
- Imported pictures are shown the way they are drawn (`"facing": "left"` in `pet.json`). If your pet looks the wrong
  way, change it to `"right"` and press **Reload**. Walk rows are expected to face right.
- Safety: a zip is checked before anything is unpacked. Names with `..`, absolute paths or drive letters, or more
  than 50 MB unpacked (a bundle: 50 MB per pet, 150 MB and 16 pets at most), reject the whole zip. Nothing is ever written outside `custom_pets/`.
- If an import fails, the line under the buttons says why and the game log has a `[custom_pets] import failed` line.

## 2. The quick way: one picture

```
custom_pets/my_cat/
    pet.png
```

That is a complete pet. `pet.png` is a PNG with a transparent background.

- **One picture**: the same picture is used for all four fatness levels and grows a little each level.
- **4-frame strip**: if the picture is at least 3 times as wide as it is tall, it is cut into 4 equal frames,
  left to right = Lv1 (slim) to Lv4 (chonk).
- **Four files**: instead of `pet.png`, give `lv1.png`, `lv2.png`, `lv3.png`, `lv4.png` (all four).

With a strip or four files the sizes you drew are kept (the biggest frame fills the pet's cell), so draw Lv1 smaller
than Lv4 if you want the pet to grow. Small pixel art (96 px or less) is scaled up with hard pixels, larger art smoothly.

## 3. `pet.json` (optional)

```json
{
  "name": "My Cat",
  "author": "David",
  "facing": "left",
  "scale": 1.0,
  "accessories": false
}
```

| Field | Default | Meaning |
|---|---|---|
| `name` | folder name | Name on the Pets tab (40 characters max). |
| `author` | none | Shown as "by ..." under the name. |
| `facing` | `"left"` | Which way your picture looks. Pets face left on screen; a picture drawn facing `"right"` is mirrored. Picture packs only. |
| `scale` | `1.0` | Makes the pet bigger or smaller (0.25 to 2.0). |
| `accessories` | `false` for picture packs, `true` for full rig packs | Whether hats, glasses and neck items are drawn on this pet. Picture packs guess where the head is, so items may sit oddly. |

### Store and creator fields (all optional)

Packs sold in a store, or shared by creators, can say a little more about the pet. Every field is checked when the
pack loads; a wrong value is ignored (with a `[custom_pets]` log line) and never stops the pack from loading.

```json
{
  "name": "Moon Cat",
  "author": "Kit",
  "accessories": true,
  "incompatible_accessories": ["face_headphones", "neck_bow"],
  "personality": "Hype Coach",
  "color": "#f1a851",
  "license": "Personal use only (Kit)"
}
```

| Field | Default | Meaning |
|---|---|---|
| `incompatible_accessories` | none | Accessory ids this pet never wears (for example a neck item that does not fit its shape). Ids look like `neck_bow` (letters, digits and `_`, 64 at most); the full list is in `prizes.json`. |
| `personality` | `Zen Master` | The pet's starting personality: one of the 11 on the Pets tab, written in English (`Hype Coach`), Japanese, Korean or as the Chinese key (`熱血健身夥伴`). The player can still pick another one; their pick wins. |
| `color` | grey | The pet's colour on cards: `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`. |
| `license` | none | One short line (200 characters max) saying how the art may be used. It stays with the pack after import. |

## 4. Optional extras (any pack)

| Files | What you get | If left out |
|---|---|---|
| `nest.png` (+ `nest_front.png`) | The pet's own home. Best at 512 x 256 like the straw nest; other sizes are fitted in. `nest_front.png` is the part drawn in front of the pet and must be the same size as `nest.png`. | Straw nest |
| `bedtime.png` | The pet asleep under its quilt, shown while it waits for a session. Square (256 x 256), drawn facing right, with the quilt's bottom edge on row 202 like the hen's. | The hen's quilt picture |
| `walk_lv1.png` .. `walk_lv4.png` + `walk.json` | The pet walks to another nest when hens swap places. Each strip is one row of 256 x 256 cells, drawn facing right. | The window slides over |
| `subagent_stand.png`, `subagent_step.png`, `subagent_sit.png` | Babies that run around the pet while subagents work (all three, any size, drawn facing left). | Chicks |

`walk.json`:

```json
{
  "stand_frame": 1,
  "walk": {
    "1": {"frames": 4, "scale": 1.0},
    "2": {"frames": 4, "scale": 1.0},
    "3": {"frames": 4, "scale": 1.0},
    "4": {"frames": 4, "scale": 1.0}
  }
}
```

## 5. The full way: a rig pack

For a pet that opens its mouth, sleeps with closed eyes and wears accessories properly, use the same layout as the
built-in pets (see `godot/assets/sprites/characters/corgi/` in the repo for a working example):

```
custom_pets/my_dragon/
    pet.json                      (optional)
    rig/anchors.json              (required)
    rig/body_1.png .. body_4.png  (required)
    rig/head_1.png .. head_4.png  (optional: drawn on top, turns at the neck)
    rig/head_open_1..4.png + rig/mouth_1..4.png   (optional: open beak / mouth)
    rig/head_sleep_1..4.png       (optional: closed eyes)
    rig/head_over_1..4.png, rig/head_over_cheek_1..4.png, rig/face_over_1..4.png   (optional: front layers, see below)
    bedtime.png, nest.png, nest_front.png, walk_*.png, walk.json, subagent_*.png   (optional, see above)
```

- Every rig picture is a square 256 x 256 cell, drawn **facing right**, feet at the bottom centre.
- `rig/anchors.json` gives the points for each level on a 64 x 64 grid (cell pixels divided by 4):

```json
{
  "levels": {
    "1": {"neck": [39, 35], "hat": [39, 16], "eye": [42, 23], "beak": [57, 31], "back": [22, 38], "chest": [46, 42]},
    "2": {"neck": [40, 36], "hat": [41, 15], "eye": [49, 25], "beak": [54, 32]},
    "3": {"neck": [37, 34], "hat": [40, 14], "eye": [47, 24], "beak": [55, 31]},
    "4": {"neck": [36, 34], "hat": [40, 13], "eye": [47, 24], "beak": [55, 31]}
  }
}
```

`neck`, `hat`, `eye` and `beak` are required for all four levels (`beak` is where coins fly to). `back`, `chest`,
`scale` and `seat_dy` are optional.

Two more optional keys are for rubbing the pet's head with the mouse: `ellipse` (`[center x, center y, half width, half
height]` of the head) and `cheeks` (`[[x, y]]` or `[[x, y], [x, y]]`, where it blushes). Without them the game works both
out from the four required points.

Rig packs can also give each level its own fit for accessories, the same way the built-in pets do. Inside a level of
`rig/anchors.json`, `"acc_fit"` maps an accessory id to a fit: `image` (another picture from the game's accessories
folder, for example `neck_bow_front.png`), `offset`, `scale`, `tilt_deg`, `behind_head` / `clip_behind`, and for hats
`head_over` (`"cheek"` or `"none"`). Packs cannot bring accessory pictures of their own; `image` names one the game
already has. `godot/assets/sprites/characters/corgi/rig/anchors.json` is a working example.

Optional front layers, one per level like the head pictures: `rig/head_over_1..4.png` (drawn in front of hats, e.g. an
ear), `rig/head_over_cheek_1..4.png` (used instead for hats whose `acc_fit` says `"head_over": "cheek"`) and
`rig/face_over_1..4.png` (drawn in front of glasses, e.g. gills or a snout).

## 6. Good to know

- Custom pets are always unlocked, show a **Custom** tag, and can be worn by any of your hens (each account picks its own).
- They are local files only: they never drop from eggs, cannot be crafted or traded, and are not Steam items.
- They work in the demo too.
- If you delete a pack while a hen is wearing it, that hen goes back to the Hen.
- A broken pack never breaks the game. It is skipped and the reason is written to the game log as a line starting
  with `[custom_pets]`, for example `skip "my_cat": pet.png cannot be used`.
- Limits: PNG files only, 4096 px and 16 MB per picture at most, 64 packs. Folder names cannot start with a dot or
  contain `..`, `/`, `\` or `:`.
