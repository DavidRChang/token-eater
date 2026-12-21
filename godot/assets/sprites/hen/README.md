# 正式母雞素材放這裡

`tools/pixelize.py` 的輸出目的地。

第一批（有佔位版，缺檔自動退回 `assets/sprites/placeholder/` 的色塊，檔名與幀數必須一致）：
`hen_idle_6.png`、`hen_peck_4.png`、`hen_eat_6.png`、`hen_lay_egg_8.png`、`hen_sleep_2.png`、
`egg_gold_2.png`、`coin_4.png`、`nest.png`。

第二批（2026-09-13 接入遊戲；沒有佔位版，缺檔就退回第一批做法）：
- `hen_sit_eat_6.png` / `hen_sit_peck_4.png` / `hen_sit_lay_6.png`（第四批，ART_PROMPTS #18–#20）：吃幣、啄地、坐窩生蛋的坐姿版，幀數與幀義同 `hen_eat_6` / `hen_peck_4` / `hen_nest_lay_6`；有檔就用坐姿，缺哪張退回站姿那張。三張 2026-09-17 到位；`hen_sit_eat_6` 重轉的話要重量第 3 格嘴裡硬幣的格內座標、更新 `Hen.gd` 的 `COIN_BEAK["sit_eat"]`（現值 (54.5, 26.5)）。轉檔先跑 `tools/square_cells.py`，尺寸才會跟 `hen_sit_4` 一致。
- `hen_sit_4.png`（2026-09-16，第三批）：坐在窩裡的 idle，四級肥度各一格，Lv1 也坐；缺檔退回下面的 `hen_fat_4` 站姿。
- `hen_fat_4.png`：（沒有 `hen_sit_4` 時）idle 時依肥度顯示對應格，另加小幅 scale（1.0 / 1.08 / 1.15 / 1.2）；缺檔改回純 scale（1 / 1.25 / 1.6 / 2）。
- 吃幣（每口 `count`）由 config `hen.eat_style` 決定：預設 `bounce` = 程式畫的硬幣從右邊飛來、地上隨機一點彈一下、進嘴，雞播 `hen_eat_6.png`（第 1–2 格畫死的硬幣已用 `--erase-rect` 清掉，第 3 格嘴裡的硬幣保留）；`peck_coin` = 獎品動畫 `hen_peck_coin_6.png`（丟腳邊、啄食，M2 由收藏庫裝備）；`classic` = 只播 `hen_eat_6.png`。`hen_catch_coin_6.png`（往上拋接）已淘汰未使用。
- `hen_walk_4.png` + `hen_nest_lay_6.png`：生蛋 = 走去窩 → 坐窩生 → 走回；兩張缺一就退回原地 `hen_lay_egg_8.png`。
- `hen_walk_lv1.png`..`hen_walk_lv4.png`（各 4 格）+ `hen_stand_sit_lv1.png`（2 格）+ `hen_walk.json`（2026-12-10，第二十批）：照用量換位置時雞走去新的窩（`HenWalkSwap.gd`），面向右、腳底貼格子底邊；`hen_walk.json` 的 `scale` = 遊戲裡再放大多少才跟 `hen_sit_4` 同大小。`tools/hen_walk.py` 從 `raw/hen_walk/` 轉；缺一張就退回整排視窗滑過去。舊的 `hen_walk_4.png`（走去窩生蛋，已停用）不動。
- `egg_hatch_6.png`：點蛋開殼的破殼動畫（`Egg.gd`）；缺檔蛋直接消失。

M2（2026-09-14）：獎品都還是程式畫的 placeholder（`PrizeArt.gd` 色塊）——目錄在專案根 `prizes.json`。之後每件獎品的圖放這裡時，
把 `prizes.json` 的 color / tint / shape 欄位換成圖檔名即可（皮膚 = 整套 hen sheet、窩飾 = 一張小圖、吃法 = 動畫 sheet）。
`hen.eat_style` 仍是沒裝備時的預設；收藏庫裝了吃法就覆蓋。
