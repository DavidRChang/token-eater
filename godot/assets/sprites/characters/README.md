# 粉絲角色包（characters/<id>/）

一個資料夾 = 一隻可以換掉雞的角色（prizes.json 裡 `type: "character"`、`dir: "<id>"` 的獎品；或 `--character=<id>` 直接預覽）。
檔名、座標、anchors 全部跟 `sprites/hen/` 一樣，HenRig 不分雞還是角色。缺的檔一律退回雞的同名檔（窩、被子、硬幣、孵化……）。

```
characters/<id>/
  rig/body_1..4.png        必要：四級身體（256 格、面向右、沒有頭）
  rig/head_1..4.png        必要：每級的頭（跟原格同座標，疊上身體 = 完整的角色）
  rig/anchors.json         必要：雞的那份（模板畫的頭跟雞同錨點）；fan_pack 找到畫的嘴時把 beak 搬到嘴中心 + (5, -1)
  rig/head_open_N.png + rig/mouth_N.png   可選（成對）：張嘴頭 + 嘴裡那層；缺了就不張嘴
  rig/head_sleep_N.png     可選：閉眼頭；缺了用 Lv3 的頭（角色包 = 自己的閉嘴頭）
  egg_gold_2.png           可選：512×256 兩格（靜止／發亮），蛋佔 y=6..59 格（Main.EGG_TOP_UNITS）
  egg_hatch_6.png          可選：1536×256 六格孵化
```

怎麼做出來（tools/，三步）：
1. `python tools/fan_template.py --out fanart/template` → 印 `fanart/template/fan_template.pdf` 給人畫。
2. 拍照／掃描兩頁 → `python tools/fan_scan.py photo_p1.jpg --page 1 --out-dir raw/<name>/cells`（第 2 頁同理）。
   看 `page1_rectified.png`（四角黑方塊有沒有對上）跟 `cells_check_p1.png`（切出來的格子）。
3. `python tools/fan_pack.py raw/<name>/cells --out-dir godot/assets/sprites/characters/<id> --portrait godot/assets/sprites/accessories/char_<id>.png --preview raw/<name>/<id>_pack_preview.png`
4. `godot --headless --path godot --import`，再 `--character=<id>` 看；prizes.json 加一筆 `type: character`。

獎品卡縮圖（`image`）放 `accessories/`，跟其他獎品一樣；縮圖不存在或包裡沒 `rig/anchors.json` 就不會從蛋裡擲出（PrizeTable.has_art）。
角色跟皮膚互斥（Inventory），帽／臉／頸配件照掛。`test_hen/` 是用雞自己的圖跑整條流程做出來的對照包，不進 git。
