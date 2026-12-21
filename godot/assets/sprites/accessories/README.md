# 配件圖（帽 / 臉 / 領）、皮膚的招牌配件、窩飾

`prizes.json` 裡 type 為 `hat` / `face` / `neck` 的獎品，`image` 欄位就是這個資料夾下的檔名。
缺檔時遊戲用 `PrizeArt.make_accessory_texture` 畫的剪影頂著（並在 console 印一行「圖還沒畫」），不會壞。

2026-09-24 起另外兩類也放這裡（`PrizeTable.has_art` 只看 image 在不在，所以有圖就擲得出來、收藏頁就會列）：

- **皮膚（`skin`）的招牌配件**：皮膚還是染色（tint / glow），另帶一件畫好的配件：`image` + `slot`（`hat` / `face` / `neck`），
  位置欄位跟配件完全一樣（下表）。掛法：該 slot **沒裝配件時**才畫皮膚那件；玩家明確裝了帽子就帽子優先。
  美術只要一張（臉飾兩張：側面 + Lv4 的 3/4），不用每級各畫——`ART_PROMPTS.md` 第七批 #25。
- **窩飾（`nest_deco`）**（2026-10-05 起目錄裡沒有窩飾：稻草／草垛／紅頂冠羽 David 定刪除，機制保留）：`image` 的**底邊中心**貼在窩左前緣草堆上（`Main.NEST_DECO_ANCHOR`，窩圖 128×64 格制的 (24, 46)），
  掛在 NestFront 底下所以永遠在雞前面；`offset [dx, dy]`（格）、`scale` 可省。沒圖就不畫（不畫剪影）。
  窩是正面偏俯視，窩飾也照這個視角畫；轉檔同 `accessory.py --width`——`ART_PROMPTS.md` 第七批 #26。

規格（見 `tools/accessory.py`、`HenRig.set_accessory`）：

- 64 格制、每格 4 px（跟 `hen/rig/` 同比例）；雞面向右畫，遊戲裡整隻鏡射。
- `hat`：圖的底邊中心對頭骨頂（`anchors.json` 的 `hat`）。跟著頭轉。
- `face`：圖的中心對眼睛；「戴在眼睛上的那片」要在圖正中央。跟著頭轉。
- `neck`：圖的中心對胸口（肉垂正下方、胸口前緣，`chest`）。跟著身體，畫在身體前面、頭後面——肉垂會蓋住領結上緣，低頭啄時頭從它前面過。
- （`back`：背脊，rig 有插槽、目前沒有物品用，欄位沒開。）
- 頭的視角：Lv1–3 是**純側面**（一隻眼），Lv4 是 3/4 面（兩隻眼）而且頭只有 2/3 大。跟視角有關的臉飾主圖畫側面版
  （一片鏡片＋往後的鏡腳＋往喙方向的一截鼻樑），Lv4 另給一張。

位置欄位（`prizes.json`，都可省；單位格、座標以雞面向右為準）：

| 欄位 | 意思 |
|---|---|
| `offset: [dx, dy]` | 從錨點再移多少 |
| `tilt_deg` | 繞錨點轉幾度，負 = 往尾巴那邊倒（派對帽 −18：斜戴、蓋住冠） |
| `scale` | 執行期縮放：只給個別肥度微調；主要大小在轉檔 `--width` 決定，畫質才好 |
| `clip_behind` | 只有 face：離眼睛往後腦超過這麼多格的部分（鏡腳）由頭的輪廓裁切，超出頭的看不到，像繞到頭後面 |
| `by_level: {"4": {...}}` | 某一級個別覆寫以上任何一項，或用 `image` 換另一張圖 |
| `flash_image` / `flash_sec` | 可省：咬一口／點雞時短暫換成這張圖幾秒（雷射眼：待機只有眼盤 `image`、光束在 `flash_image`，0.1 秒）；主圖與 by_level 都可給 |
| `behind_head` | 只有 neck：畫在頭後面、身體前面（皮夾克；領結要在頭前面，不設） |
| `front_image` | 只有 neck：同尺寸同位置的第二張圖，畫在頭前面、固定在身體上（皮夾克：整個前半＋頭蓋得到的範圍；`painted_extract.py` 切出 `_front.png`）。配 `behind_head` 的主圖 → 三層：前領／頭／後領＋身體 |

**手擺（2026-10-05 起，帽類首選）**：`tilt_deg` / `offset` / `scale` 用猜的很難蓋住冠又好看，改讓 David 在 Pixlr 把帽子圖層直接擺在頭上：
`python tools/fit_accessory.py --make-kit` 產生 `raw/fit/`（每級 `head_N.png` ＋ 配件照目前位置畫好的 `<item>_on_N.png`，256×384 畫布、頭在底部；步驟見 `raw/fit/README.md`），
David 存回只有配件那層的 `<item>_fit_N.png`，`--apply <item>` 就裁成 `accessories/<item>_N.png` 並把 `by_level[N]` 寫成 `{image, offset, tilt_deg 0, scale 1}`
（頭跟配件同為 4 px/格，旋轉烤在像素裡、位置從 bbox 底邊中心算，遊戲畫出來跟他擺的一樣；沒 fit 檔的級沿用數字欄位）。新 PNG 要 `--import`。
**2026-10-06 `--rebake <item>`**：David 在 Pixlr 放大的是 4 px/格的小圖，放大就糊——rebake 只比 alpha 遮罩反推他的縮放／旋轉（面積比 + 掃角度 IoU）、質心定位，
再用 raw/ 大圖以 4 倍解析度重做同一變換、LANCZOS 縮回，邊緣乾淨；輸出同 `--apply`。IoU < 0.9 表示他改了形狀（維京王擦掉前面頭髮），那件就用 `--apply` 保留他的圖層。`SOURCES` 表記每件的 raw 與 --width。

轉檔：

```bash
python tools/accessory.py raw/hat_party.png --width 22 --out godot/assets/sprites/accessories/hat_party.png
python tools/accessory.py raw/skin_samurai_kabuto.png --width 26 --out godot/assets/sprites/accessories/skin_samurai_kabuto.png   # 皮膚招牌配件、窩飾同一支工具
& "C:\Godot_v4.7.2-stable_win64.exe" --headless --path godot --import
# 看四級效果（lv1–lv4）：
& "C:\Godot_v4.7.2-stable_win64.exe" --path godot -- --events=tools/preview_events/acc_lv1.jsonl --from-start --heartbeat=99999
# 皮膚招牌配件 + 窩飾：一個預覽檔只看得到一件皮膚（皮膚只有一欄）——
#   skin_lv1–4 武士盔、skin_gilded_lv1–4 金冠（賽博眼罩、白羽毛 2026-09-24 作廢；窩飾 2026-10-05 刪除）、
#   skin_hat_lv2 武士皮膚 + 派對帽（帽子優先）。
#   config.json 的 session_usage.enabled = true 時肥度看 Claude session %，檔名的 Lv 沒用；加 --no-session 這次就照檔案的 Lv。
& "C:\Godot_v4.7.2-stable_win64.exe" --path godot -- --events=tools/preview_events/skin_lv1.jsonl --from-start --heartbeat=99999 --no-session
```
