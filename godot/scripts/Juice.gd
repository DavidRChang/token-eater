class_name Juice
extends RefCounted
## 演出手感（juice pass 1，2026-10-16 David）：四個時刻各有幾組數字——off（= 改版前的樣子）/ A（輕）/ B（中）/ C（大），
## config.json 的 "juice" 每個時刻選一組。2026-10-16 David 看審片頁挑了：血條 B、變胖／消風／戴配件 C，
## 另外要再大得多的 D（5 秒以上：進化、放掉的氣球、變身）；2026-10-17 第二輪審片四個都挑 D，第三輪換裝挑 F「光柱」（DEFAULT 照這個）。
##   usage_bar：底欄 session % 血條（平滑填滿、殘影、被打一下的抖、危險色）  → UsageBar.gd
##   level_up ：變胖一級（蓄力 → 閃白換圖 → 彈出 → 肥肉晃停）                → Hen._play_level_up
##   deflate  ：session 重置消風（漏氣：一拍降一級、搖晃、噴氣、掉羽毛）       → Hen._play_deflate
##   equip    ：戴上配件（噗一下、掉下來壓扁、雞得意地點頭）                    → Hen.play_equip / HenRig.drop_in
##   prize    ：拿到新獎品（卡片翻面揭曉、依稀有度慶祝、飛進 ≡）                → PrizeReveal.gd / PrizeCard.gd
##   egg      ：金蛋（生出來、等人點、破殼）                                    → Egg.gd
##   craft    ：合成（材料飛進母雞嘴裡、元氣彈、生出一顆合成蛋；2026-10-18/19 David）→ Main._feast / CraftFlight.gd / Hen.request_feast
##   think    ：Claude 在想 → 點點泡泡、抬頭；回覆到了 → 燈泡「噗」→ 吃；問你 →「?」 → Hen.set_claude_state / FxShape._draw_think
##   coins    ：好幾枚硬幣一起來：每枚遠近、進場高度與角度、彈幾次都不一樣（只有一枚照舊）  → Hen._launch_bounce_coin
##   weekly_bar：底欄 Weekly／Fable 那兩格：跟 session 血條一樣填（B 的數字）＋填完反光掃過去  → UsageBar.gd（moment "weekly_bar"）
##   combo    ：連吃計數器「COMBO ×N / +N tokens」（Daniel 預告片那個；第 3 口起跳出來，這時不飄「+1」）  → ComboCounter.gd
##   multi_feast：大餐「N× 大餐！」（同一個 agent 同時開 2 個以上的 session；一隻寵物一塊）                   → AgentFeast.gd / FeastBadge.gd
## 每次演出開頭才 preset() 查（不快取）：預告片／審片腳本在記憶體改 cfg.juice 立刻生效。
## 覆寫可以是組名 "C"，或 {"preset": "B", "pop_scale": [0.95, 1.15]}——數字蓋在那組上面（陣列遇到 Vector2 欄位自動轉；
## 字典欄位（prize 各稀有度那組）只蓋寫到的鍵）。
## 尺寸單位：*_px = World px（100% 縮放時的桌面 px，跟著縮放放大）；角度單位度；時間單位秒。

const MOMENTS := ["usage_bar", "level_up", "deflate", "equip", "prize", "egg", "craft", "think", "coins", "weekly_bar", "combo", "hungry", "multi_feast"]
const DEFAULT := {"usage_bar": "B", "level_up": "D", "deflate": "D", "equip": "F", "prize": "D", "egg": "D", "craft": "A", "think": "C", "coins": "A", "weekly_bar": "B", "combo": "B", "hungry": "A", "multi_feast": "A"}

## 血條。jump_full：漲幾個百分點以上抖滿幅（平常一分鐘 +1–2% 只抖 jump_min 那麼一點）。
const USAGE_BAR := {
	"off": {"meter": false},
	"A": {"meter": true, "hold": 0.15, "fill_sec": 0.5, "shake_px": 2.0, "shake_sec": 0.2, "shake_hz": 14.0,
		"punch": 0.0, "punch_sec": 0.18, "fill_flash": 0.0, "cross_pop": 0.0, "cross_sec": 0.15,
		"full_hz": 1.0, "full_hard": false, "jump_full": 10.0, "jump_min": 0.35},
	"B": {"meter": true, "hold": 0.3, "fill_sec": 0.8, "shake_px": 4.0, "shake_sec": 0.25, "shake_hz": 13.0,
		"punch": 0.06, "punch_sec": 0.2, "fill_flash": 0.0, "cross_pop": 0.08, "cross_sec": 0.15,
		"full_hz": 2.0, "full_hard": false, "jump_full": 10.0, "jump_min": 0.35},
	"C": {"meter": true, "hold": 0.45, "fill_sec": 1.2, "shake_px": 6.0, "shake_sec": 0.3, "shake_hz": 12.0,
		"punch": 0.12, "punch_sec": 0.24, "fill_flash": 0.6, "cross_pop": 0.12, "cross_sec": 0.15,
		"full_hz": 3.0, "full_hard": true, "jump_full": 10.0, "jump_min": 0.35},
}

## 變胖一步。brace_scale 乘在舊尺寸上（蓄力壓扁），pop_scale 乘在新尺寸上（彈過頭：變高變瘦），
## settle = 從 pop_scale 衰減餘弦晃回 1。tilt_deg 負 = 喙往上（rig 原圖面向右的慣例）。chain：連升好幾級時非最後一步的時間倍率（不蓄力）。
const LEVEL_UP := {
	"off": {"legacy": true, "sec": 0.6},
	"A": {"brace_sec": 0.10, "brace_scale": Vector2(1.03, 0.96), "tilt_deg": 0.0, "tremble_deg": 0.0,
		"pop_sec": 0.16, "pop_scale": Vector2(0.99, 1.06), "settle_sec": 0.45, "settle_hz": 3.2, "settle_decay": 7.0,
		"flash": 1.25, "flash_in": 0.05, "flash_out": 0.18, "sparkles": 5, "sparkle_px": 16.0, "sparkle_life": 0.45,
		"rays": 0, "rig_jiggle": 0.0, "chain": 0.7},
	"B": {"brace_sec": 0.22, "brace_scale": Vector2(1.06, 0.91), "tilt_deg": -8.0, "tremble_deg": 0.0,
		"pop_sec": 0.15, "pop_scale": Vector2(0.96, 1.12), "settle_sec": 0.75, "settle_hz": 2.8, "settle_decay": 5.5,
		"flash": 1.7, "flash_in": 0.08, "flash_out": 0.25, "sparkles": 10, "sparkle_px": 20.0, "sparkle_life": 0.6,
		"rays": 0, "rig_jiggle": 0.6, "chain": 0.65},
	"C": {"brace_sec": 0.34, "brace_scale": Vector2(1.08, 0.86), "tilt_deg": -12.0, "tremble_deg": 1.2,
		"pop_sec": 0.13, "pop_scale": Vector2(0.93, 1.18), "settle_sec": 1.05, "settle_hz": 2.4, "settle_decay": 4.2,
		"flash": 2.2, "flash_in": 0.10, "flash_out": 0.32, "sparkles": 14, "sparkle_px": 24.0, "sparkle_life": 0.7,
		"rays": 8, "rig_jiggle": 1.0, "chain": 0.6},
	## D「進化」（2026-10-16 David：像寶可夢進化、不出字、5 秒以上）：咦？抬頭小跳 → 金光環、代幣噴出去再螺旋轉回來集氣
	## （2026-10-17 David：吃代幣的雞，集氣的星星改成代幣）、發抖 →
	## 變成純白剪影 → 新舊兩種體型的剪影越換越快 → 白光、光芒、兩圈衝擊波、星星炸開 → 褪回原色（新體型、肥肉晃）→ 開心跳兩下。
	## 一次跨好幾級就一級一級進化（2026-10-17 David：多進化幾次比較爽）。整段 hold 住硬幣，演完再吃。
	"D": {"style": "evolve", "hold_coins": true, "hop_px": 16.0, "tilt_deg": -16.0, "notice_sec": 0.45,
		"aura_r": 150.0, "aura_alpha": 0.55, "aura_white_alpha": 0.75, "aura_in": Color("#FFD65A"), "aura_out": Color("#F5C03C"),
		"tokens": 16, "token_px": 18.0, "token_out": 0.35, "token_turns": 1.25, "gather_sec": 1.4, "tremble_from": 0.5, "tremble_to": 2.0, "tremble_hz": 18.0, "breath": 1.04,
		"white_sec": 0.4, "gaps": [0.30, 0.26, 0.22, 0.18, 0.15, 0.12, 0.10, 0.08, 0.07, 0.06, 0.05, 0.05, 0.05, 0.05, 0.04], "swap_pop": 1.06,
		"bloom_r": 170.0, "rays": 14, "ray_len": 170.0, "ray_dps": 14.0, "ray_hold": 0.75, "ring_r": 190.0, "burst": 24, "burst_travel": 140.0,
		"reveal_sec": 0.6, "pop_scale": Vector2(0.93, 1.18), "settle_sec": 1.05, "settle_hz": 2.4, "settle_decay": 4.2,
		"glitter": 0, "bounce_px": [12.0, 6.0], "bounce_sec": 0.32},   # glitter：2026-10-17 David：最後臉上那撮金粉多餘，拿掉
}

## 消風：先鼓（swell），再一拍一拍降級（每拍換小一級的圖、閃一下、從嘴噴氣、縮），同時整隻以腳為軸搖晃，
## 最後壓扁一下彈回、頭暈甩頭；羽毛最後一拍才掉。max_beats：最多幾拍（降的級數比拍數多就跳著降）。
## right_lobe：往尾巴那側（螢幕右邊、視窗邊緣）晃的幅度倍率。off 用 config 的 counter.deflate_sec。
const DEFLATE := {
	"off": {"legacy": true},
	"A": {"swell_sec": 0.12, "swell_scale": Vector2(1.04, 1.04), "tremble_deg": 0.0, "max_beats": 1, "beat_sec": 0.45,
		"wobble_deg": 0.0, "wobble_hz": 2.6, "wobble_decay": 1.8, "right_lobe": 0.25,
		"puffs": 5, "puff_px": 20.0, "stream": 0.0, "flash": 1.0, "end_scale": Vector2(1.06, 0.94), "end_sec": 0.25,
		"beak_open": false, "shake_deg": 0.0, "shake_sec": 0.3, "feathers": 2, "feather_life": 1.4, "feather_px": 18.0},
	"B": {"swell_sec": 0.22, "swell_scale": Vector2(1.05, 1.05), "tremble_deg": 1.5, "max_beats": 2, "beat_sec": 0.36,
		"wobble_deg": 9.0, "wobble_hz": 2.6, "wobble_decay": 1.8, "right_lobe": 0.25,
		"puffs": 6, "puff_px": 24.0, "stream": 0.0, "flash": 1.25, "end_scale": Vector2(1.10, 0.90), "end_sec": 0.30,
		"beak_open": true, "shake_deg": 6.0, "shake_sec": 0.3, "feathers": 4, "feather_life": 1.8, "feather_px": 22.0},
	"C": {"swell_sec": 0.30, "swell_scale": Vector2(1.08, 1.06), "tremble_deg": 2.0, "max_beats": 99, "beat_sec": 0.30,
		"wobble_deg": 14.0, "wobble_hz": 3.0, "wobble_decay": 1.5, "right_lobe": 0.25,
		"puffs": 3, "puff_px": 26.0, "stream": 28.0, "flash": 1.4, "end_scale": Vector2(1.14, 0.86), "end_sec": 0.35,
		"beak_open": true, "shake_deg": 9.0, "shake_sec": 0.45, "feathers": 6, "feather_life": 2.2, "feather_px": 24.0},
	## D「放掉的氣球」（2026-10-16 David 挑的）：以窩為中心越吹越鼓（swell_scale，寬高一起長；2026-10-17 David 第六、七輪：
	## 以窩為中心、只要 Wide，不要只長高——Lv3/4 鼓到最大時尾巴超出視窗右緣被切掉一秒，David 看過選的）、發抖、臉紅 →
	## 張嘴「噗——」→ 噴著氣亂飛：
	## 2026-10-17 David「要更順、更亂，像真的氣球」——推力從嘴往尾巴（kick 起手、thrust 加速、drag 阻力、氣沒了 gravity 接手），
	## 方向被三個亂抽的正弦亂轉（turn_rate rad/s，每趟不一樣；seed 0 = 每次亂抽）、身體追著方向轉（rot_follow）、
	## 嘴巴噴氣的抖（flutter），靠近視窗邊 wall_margin px 就往裡轉、被推回來，撞到邊反彈（bounce）；
	## 邊飛邊一級一級縮（尺寸連續縮，每拍換圖）→ 最後一口氣噴到窩的正上方（頂點在落點上方 flop_apex px，水平最快 flop_vx_max；
	## 2026-10-17 David 第四輪：從旁邊被拉進窩不合重力；第六輪：往上噴要瞄準窩的正上方）、愣 hang_sec 秒 →
	## 像片葉子左右盪下來（第五輪：落地要 zigzag，衝過頭再修正）：先往空間大的那邊飄偏 zig_px，之後每盪 zig_decay 倍、
	## 一邊一次（盪回來衝過窩、再拉回來），每段 zig_sec 秒、緩起緩停（停的那下低頭看一眼窩 zig_glance 度）、
	## 盪到中間往下凹（每 px 橫移凹 zig_dip px，鐘擺）、身體往要去的那邊斜（最多 zig_bank 度）、盪的時候掉 zig_fall 成的高度，
	## 往右（窩旁）盪不出視窗（離邊 zig_margin px）→ 對準窩的正上方，照重力 flop_gravity 直直摔下去、拉長一點 →
	## 壓成一張餅、揚起灰、羽毛炸開 → 彈回瘦雞 → 頭上三顆星轉、甩頭。
	## 飛行時每格檢查轉過、縮過的身體＋頭＋帽子外框，出框就整隻推回來；坐在蛋上（頭頂空間少）就飛得扁扁的。
	## 消風前後同一級（已經最瘦還重置）演不了：退回 same_level 那組的「呼」。整段 hold 住硬幣。
	"D": {"style": "balloon", "hold_coins": true, "same_level": "C",
		"inflate_sec": 1.1, "swell_scale": Vector2(1.22, 1.20), "tremble_from": 0.5, "tremble_to": 4.0, "hz_from": 16.0, "hz_to": 26.0,
		"flush": Color(1.0, 0.70, 0.66), "strain_at": [0.55, 0.82], "beak_at": 0.73,
		"pfft_puffs": 12, "pfft_px": 30.0, "pfft_speed": 230.0, "pfft_hold": 0.2, "stream": 60.0, "stream_px": 22.0,
		"flight_sec": 2.4, "fly_scale": 0.72, "kick": 240.0, "thrust": 900.0, "drag": 2.2, "lift": 380.0, "gravity": 260.0,
		"turn_rate": 6.0, "turn_max": 10.0, "rot_follow": 9.0, "spin_max": 9.0, "flutter_deg": 9.0, "flutter_hz": 11.0,
		"wall_margin": 46.0, "wall_turn": 10.0, "wall_push": 1300.0, "bounce": 0.55, "seed": 0,
		"beat_puffs": 4, "beat_flash": 1.1,
		"flop_gravity": 1600.0, "flop_apex": 210.0, "flop_min_rise": 40.0, "flop_vx_max": 420.0, "flop_t1_min": 0.3,
		"hang_sec": 0.2, "drop_stretch": Vector2(0.92, 1.12),
		"zig_px": 90.0, "zig_decay": 0.5, "zig_sec": [0.42, 0.42, 0.34, 0.28], "zig_fall": 0.55, "zig_dip": 0.22,
		"zig_bank": 16.0, "zig_margin": 4.0, "zig_glance": 10.0,
		"pancake": Vector2(1.45, 0.55), "pancake_hold": 0.2, "dust_rx": 90.0, "feathers": 10, "feather_px": 22.0, "feather_life": 2.2,
		"pop_sec": 0.5, "dizzy_sec": 1.3, "dizzy_fling": 0.7, "shake_deg": 12.0, "shake_sec": 0.45},
}

## 戴配件。entry：pop（從小彈到原尺寸）/ drop（從上面掉下來，帽 1×、臉 0.4×、頸 0.6× 的高度）。
## land_scale：落地壓扁（x 變寬、y 變矮）再衰減晃回。poof：出現時那一團煙；dust：落地時帽簷兩邊的灰（只有 C）。
const EQUIP := {
	"off": {"none": true},
	"A": {"entry": "pop", "pop_from": 0.3, "entry_sec": 0.28, "drop_px": 0.0, "spin_deg": 0.0,
		"land_scale": Vector2.ONE, "land_sec": 0.0, "poof": 0, "poof_px": 22.0, "poof_life": 0.4, "sparkles": 3, "dust": 0,
		"bob_deg": 0.0, "bob_sec": 0.35, "neck_pop": 0.0, "body_jiggle": 0.0, "stagger": 0.07},
	"B": {"entry": "drop", "pop_from": 1.0, "entry_sec": 0.16, "drop_px": 18.0, "spin_deg": 0.0,
		"land_scale": Vector2(1.18, 0.82), "land_sec": 0.30, "poof": 6, "poof_px": 22.0, "poof_life": 0.4, "sparkles": 4, "dust": 0,
		"bob_deg": 6.0, "bob_sec": 0.35, "neck_pop": 0.0, "body_jiggle": 0.0, "stagger": 0.07},
	"C": {"entry": "drop", "pop_from": 1.0, "entry_sec": 0.22, "drop_px": 36.0, "spin_deg": 14.0,
		"land_scale": Vector2(1.25, 0.75), "land_sec": 0.42, "poof": 9, "poof_px": 28.0, "poof_life": 0.45, "sparkles": 8, "dust": 3,
		"bob_deg": 12.0, "bob_sec": 0.45, "neck_pop": 0.06, "body_jiggle": 0.5, "stagger": 0.07},
	## D「變身」（2026-10-16 David：像美少女戰士變身；只有在收藏頁按「穿上」才演，試穿時是鬼影）：粉紫光環、抬喙 →
	## 原地轉三圈（先快後慢、浮起一點）、兩條緞帶繞著往上、窩邊冒閃光柱 → 一件一件：脫掉的化成星屑，穿上的先是白色剪影
	## 從上面飄下來、落定褪成原色、「叮」→ 挺胸抬喙擺姿勢、背後放光、彩紙 → 收。整段 hold 住硬幣；雞在吃就等吃完那口。
	"D": {"style": "transform", "hold_coins": true, "aura_in": Color("#FF9BD2"), "aura_out": Color("#C9A2FF"), "aura_r": 140.0, "aura_alpha": 0.55,
		"intro_sec": 0.5, "intro_tilt": -8.0, "twinkles": 6,
		"spin_sec": 2.0, "spin_turns": 3.0, "hover_px": 10.0, "ribbons": [Color("#FF7EB6"), Color("#7EC8FF")], "ribbon_r": 70.0,
		"ribbon_turns": 2.5, "ribbon_w": 6.0, "column_rate": 40.0, "column_px": 14.0,
		"step_sec": 0.6, "item_sec": 0.9, "drop_px": 26.0, "dissolve_sec": 0.45, "glint_px": 28.0,
		"pose_scale": Vector2(0.94, 1.10), "pose_sec": 0.25, "pose_tilt": -14.0, "pose_hold": 0.6, "release_sec": 0.5,
		"starburst": 10, "confetti": 40, "outro_sec": 0.6},
	## 2026-10-17 David：「方向對，但變身要有轉圈、星星以外的選項」——E、F、G 三種給他挑（跟 D 一樣排隊、hold 硬幣、鎖收藏頁）。
	## E「煙霧」：蹲一下 → 「碰」一團卡通雲把雞蓋住 → 雲裡乒乒乓乓（雲抖、鼓起來、雲邊噴小煙），舊配件從雲裡被甩出去 →
	## 雲散開，雞穿好新的擺姿勢、頭上冒驚訝線、背後一點光。
	"E": {"style": "smoke", "hold_coins": true, "crouch_sec": 0.28, "crouch_scale": Vector2(1.07, 0.9), "intro_tilt": -8.0,
		"poof_sec": 0.18, "cloud_pad": 14.0, "rumble_sec": 1.5, "rumble_px": 3.0, "bumps": 3,
		"fling_at": 0.4, "fling_speed": 300.0, "fling_spin": 9.0, "fling_sec": 1.1, "clear_sec": 0.4,
		"pose_scale": Vector2(0.94, 1.10), "pose_sec": 0.25, "pose_tilt": -14.0, "pose_hold": 0.7, "release_sec": 0.5,
		"starburst": 8, "outro_sec": 0.4},
	## F「光柱」：腳下畫出一個魔法陣 → 光柱從陣裡升起、雞浮起來變成白色剪影 → 舊的化掉、新的從光柱上面降下來扣上 →
	## 光柱收成一條線、閃一下、魔法陣碎掉 → 雞落地、褪回原色、擺姿勢。
	"F": {"style": "pillar", "hold_coins": true, "color": Color("#8FE8FF"), "circle_sec": 0.6, "circle_pad": 26.0,
		"rise_sec": 0.35, "hover_px": 14.0, "white": 0.85, "white_sec": 0.4, "pillar_w": 1.0,
		"step_sec": 0.6, "item_sec": 0.9, "drop_px": 80.0, "dissolve_sec": 0.5, "glint_px": 26.0,
		"collapse_sec": 0.35, "land_sec": 0.3, "pose_scale": Vector2(0.94, 1.10), "pose_sec": 0.25, "pose_tilt": -14.0,
		"pose_hold": 0.6, "release_sec": 0.5, "outro_sec": 0.4},
	## G「布幕」：舞台布幕從上面降下來、兩片拉上把雞蓋住 → 布後面窸窸窣窣（布鼓起來、下面揚灰），舊配件從布幕上面被丟出去 →
	## 布幕「唰」地拉開，聚光燈打在穿好新衣服的雞身上、擺姿勢 → 布幕往上收走。
	"G": {"style": "curtain", "hold_coins": true, "drop_sec": 0.4, "close_sec": 0.3, "rustle_sec": 1.5, "bumps": 3,
		"fling_at": 0.45, "fling_speed": 330.0, "fling_spin": 7.0, "fling_sec": 1.2, "open_sec": 0.35,
		"spot_alpha": 0.45, "pose_scale": Vector2(0.94, 1.10), "pose_sec": 0.25, "pose_tilt": -14.0, "pose_hold": 0.9,
		"release_sec": 0.5, "lift_sec": 0.45, "outro_sec": 0.3},
}

## 新獎品（2026-10-16 David：拿到新獎品要有自己的演出；獎品不再自己穿上，飛進 ≡ 收藏、標 NEW）。
##   off：改版前那張卡（正面朝上從蛋升起、光暈一閃一閃，點一下或 hold_sec 秒後飛走），只是改成飛進 ≡。
##   D「揭曉」：卡片背面朝上從蛋裡噴出來、劃一道弧停到舞台（2026-10-17 David：雞的正上方，卡片中心在她坐好時的頭頂上方
##   stage_rise px、每個稀有度一樣高；雞藏著時用 stage），天上打下一道稀有度色的光柱 →
##   越稀有抖得越久、光暈閃得越快（2026-10-17 拿掉傳說、神話的星星匯聚：David 說多餘）→ 翻面（神話慢動作，翻到側面那刻衝擊波 + 白光）→
##   依稀有度慶祝 → 蓋 NEW（重複的蓋 ×N）→ 停 hold_sec 秒 → 飛進 ≡（≡ 彈一下、冒星星、亮紅點）。
##   合成的：先有 craft_orbs 顆合成材料那個稀有度色的光點從四面匯聚到舞台、蹦出卡片，接著一樣。
##   點卡：還沒翻就馬上翻（翻完只停 skip_hold 秒），翻了就馬上飛走。
## 各稀有度一組：card_scale 卡多大、beam_* 光柱（hold 秒、寬、兩側斜光、白芯）、shake_px / strobe_hz 翻面前的抖與光暈閃
## （[開始, 結束] 每秒幾下，0 = 不閃）、gather 匯聚的星、flip_at / flip_sec 第幾秒翻、翻多久、rays / ray_layers 光芒、
## sparkles / glitter / confetti / burst 慶祝、shine 卡面掃過一道反光、ring 翻到側面的衝擊波、hen_hop 母雞跳多高、hold_sec 翻完停多久。
const PRIZE := {
	"off": {"style": "card", "hold_sec": 3.0, "fly_sec": 0.5},
	"D": {"style": "reveal", "stage": Vector2(288.0, 200.0), "stage_rise": 72.0, "burst_sec": 0.45, "arc_px": 70.0, "fly_sec": 0.55,
		"craft_orbs": 10, "craft_sec": 0.6, "stamp_delay": 0.3, "skip_hold": 1.2,
		"common": {"card_scale": 1.0, "beam_sec": 0.35, "beam_w": 26.0, "side_beams": false, "core": false,
			"shake_px": 0.0, "strobe_hz": [0.0, 0.0], "gather": 0, "flip_at": 0.50, "flip_sec": 0.25, "slowmo": false,
			"rays": 0, "ray_layers": 1, "sparkles": 6, "glitter": 0, "confetti": 0, "burst": 0, "shine": false, "ring": false,
			"hen_hop": 0.0, "hold_sec": 2.5},
		"rare": {"card_scale": 1.05, "beam_sec": 0.45, "beam_w": 34.0, "side_beams": false, "core": false,
			"shake_px": 1.5, "strobe_hz": [0.0, 0.0], "gather": 0, "flip_at": 0.85, "flip_sec": 0.30, "slowmo": false,
			"rays": 8, "ray_layers": 1, "sparkles": 10, "glitter": 0, "confetti": 0, "burst": 0, "shine": true, "ring": false,
			"hen_hop": 0.0, "hold_sec": 2.8},
		"legendary": {"card_scale": 1.12, "beam_sec": 0.6, "beam_w": 44.0, "side_beams": true, "core": false,
			"shake_px": 3.0, "strobe_hz": [6.0, 6.0], "gather": 0, "flip_at": 1.30, "flip_sec": 0.40, "slowmo": false,
			"rays": 12, "ray_layers": 1, "sparkles": 10, "glitter": 30, "confetti": 0, "burst": 0, "shine": true, "ring": false,
			"hen_hop": 12.0, "hold_sec": 3.0},
		"mythic": {"card_scale": 1.2, "beam_sec": 0.8, "beam_w": 56.0, "side_beams": true, "core": true,
			"shake_px": 4.0, "strobe_hz": [8.0, 14.0], "gather": 0, "flip_at": 1.75, "flip_sec": 0.90, "slowmo": true,
			"rays": 16, "ray_layers": 2, "sparkles": 14, "glitter": 20, "confetti": 60, "burst": 20, "shine": true, "ring": true,
			"hen_hop": 24.0, "hold_sec": 3.5},   # 卡在頭頂上方固定高度：跳太高會撞到卡
	},
}

## 金蛋（2026-10-17 David：要把金蛋做得更 juicy）→ Egg.gd。off = 改版前（生出來直接出現、每 1.6 秒閃一下、點了逐格破殼 1.2 秒）。
## D：生出來「啵」地彈出來（拉長、壓扁、彈回；金色衝擊波、星星、頂端「叮」）→ 等人點：背後金光一明一暗（glow_alpha 之間、glow_hz）、
## 每 nudge_every 秒（第一次 nudge_first 秒）照破殼時敲的樣子晃一下（nudge_deg；2026-10-17 David：引人注意）、一道反光掃過、
## 冒兩顆星，坐在上面的雞被頂一下、低頭看；滑鼠在上面一直抖（hover_deg / hover_hz）、變亮 →
## 點下去：敲三下（knock_deg 一下比一下大、每下裂得更開、裂縫透出金光 leak_rays / leak_len）→ 縮一下蓄力（squeeze）→
## 「碰」殼炸開（白閃、衝擊波、蛋殼碎片 shards、星星、雞被彈起來）→ 剩下半個殼停 hold_sec → 獎品卡噴出來。
## 坐在上面的雞（2026-10-17 David 第五輪：蛋一直抖的時候雞也要有反應）：蛋怎麼歪她就怎麼晃——屁股跟著蛋尖挪 ride_follow 成
## （最多 ride_max px）、身體跟著歪 ride_tilt 成（最多 ride_tilt_max 度）；滑鼠一移上去嚇一跳（被頂 startle_px、驚訝線，
## startle_sec 秒內不再跳），然後低頭盯著蛋 watch_deg 度，移開才抬頭。
const EGG := {
	"off": {"style": "plain"},
	"D": {"style": "juicy",
		"pop_sec": 0.42, "pop_ring": 130.0, "pop_sparkles": 10, "pop_glint": 34.0,
		"glow_alpha": [0.22, 0.42], "glow_hz": 0.6, "glow_hover": 0.25, "glow_scale": 1.3,
		"nudge_first": 2.0, "nudge_every": 5.0, "nudge_deg": 10.0, "nudge_sec": 0.3, "shine_sec": 0.55,
		"hover_deg": 3.0, "hover_hz": 7.0, "hover_bright": 1.12,
		"ride_follow": 0.8, "ride_max": 10.0, "ride_tilt": 0.7, "ride_tilt_max": 6.0,
		"startle_px": 7.0, "startle_sec": 1.0, "watch_deg": 16.0,
		"knock_deg": [7.0, 11.0, 16.0], "knock_sec": 0.24, "knock_gap": [0.22, 0.16, 0.1],
		"leak_rays": [6, 8, 10], "leak_len": [46.0, 70.0, 96.0],
		"squeeze": Vector2(1.12, 0.86), "squeeze_sec": 0.1,
		"burst_ring": 170.0, "shards": 14, "burst_stars": 16, "flash": 2.2, "hold_sec": 0.4},
}

## 合成（2026-10-18 David：合成拿到的卡在收藏頁後面演，連拿到什麼都看不到；要「十件材料飛進母雞嘴裡 → 母雞發光、
## 像魔法一樣抖 → 把新東西吐出來」）。
##   off：改版前（十顆光點在舞台匯聚、蹦出卡片，接著獎品揭曉——收藏頁開著時整段在它後面，看不到）。
##   A「吞下去再生出來」（原本是吐出來；2026-10-19 David 第四輪：改成生一顆蛋，比較合主題，玩家還是有開蛋的快感）：
##   按「合成」→ 母雞的視窗跳到收藏頁前面、收藏頁鎖住（「合成中…」）→
##   十件材料從合成格浮起來（lift_px、lift_sec；母雞在忙就浮著等她）、一件接一件（stagger）沿弧線（往上拱 arc、
##   往旁邊拐 swirl，都是距離的幾成；最後一段順著喙、從喙前面 approach_px 倒著飛進喙尖——2026-10-18 David 第二輪：
##   原本像從喙上面飛過去、落到喙根）被吸進她張開的嘴：越飛越快、轉圈、起飛時長到 grow 倍（格子裡的圖只有 40 px）、
##   最後縮進嘴裡（end_scale），進嘴時喙尖冒幾顆星（pop_px）
##   （CraftFlight：合成視窗、收藏頁、母雞是三個原生視窗，另開一個透明置頂的視窗畫，螢幕 px）；
##   她抬頭張嘴接（open_tilt），每吞一件咕嚕一下、身體鼓一點（最後鼓到 swell）→ 最後一件閉嘴大口吞 →
##   元氣彈（照成品的稀有度各一組，magic_sec 秒；2026-10-19 David 第三輪：魔法陣拿掉——跟換裝的光柱太像，改成像元氣彈）：
##   視窗各處陸續冒出光球（orbs 顆，越後面越密；orb_px 大小、orb_sec 飛多久、離肚子至少 orb_min_dist），越飛越快被吸進肚子，
##   肚子裡一團光越長越大（core_r），她慢慢抬頭（gather_tilt）、越吸越鼓（charge_swell）、像果凍一樣抖（jiggle 振幅、hz 頻率
##   都從前一個數字長到後一個）、發抖（tremble 度）、浮起來（hover_px）、發成品色的光（glow）而且越來越白（white），
##   成品色的光環；傳說以上背後放光芒（rays）、身體周圍劈哩啪啦冒電（lightning 道，長 bolt_px；第二輪：像超級賽亞人 2），
##   神話再加天雷（strikes 道從視窗頂上劈在她頭上，越後面越密，每一下她整隻閃白；第三輪 David：最高級要更多電，像雷神索爾集雷）、
##   灑金粉（glitter）（第二輪拿掉往身上螺旋收的星星、材料的拖尾星星：David 說很亂）→
##   生蛋（第四輪 David：吐改成生一顆蛋；第五輪：跟平常生蛋一模一樣）：落回原本的樣子（settle_sec：不鼓、不浮、不白）→
##   平常的生蛋動作（HenRig.lay，lay_sec 秒）→ pop 那格合成蛋生在窩裡、「啵」地彈出來、她被頂到蛋上坐著（叫 release；Main 放蛋）。
##   合成蛋是金蛋同一張圖，背後的光、破殼時裂縫透出來的光都是成品的稀有度色（egg_glow_alpha、egg_glow_scale：比一般金蛋亮、大；
##   egg_glow_core：半徑這麼多以內不減，光貼著蛋；第四輪 David：蛋要有照合成結果著色的光環），再加一圈貼著輪廓的色光
##   （egg_aura：[放大倍數, alpha] 一層一個、外圈先寫——白底的桌面上也看得出顏色，神話的金色也跟一般金蛋分得出來）；
##   等玩家點（第五輪：點了才破殼）：跟金蛋一樣敲三下（色光一下比一下大）、炸開、獎品卡噴出來揭曉。
##   窩裡最多一顆：窩裡有蛋（金蛋或合成蛋）時合成視窗的按鈕寫「先打開窩裡的蛋」不能按；合成蛋在窩裡時平常的蛋時間到了也先不生，
##   等合成蛋開掉才生（Hen.nest_busy）。合成蛋不經過後端、不碰生蛋計時（第四輪 David）。
##   整段 hold 住硬幣。母雞睡著、藏著（待機畫面）、畫不出切件骨架就退回 off 的卡片揭曉，但一樣把母雞的視窗拉到前面。
const CRAFT := {
	"off": {"style": "orbs"},
	"A": {"style": "feast", "hold_coins": true,
		"lift_px": 12.0, "lift_sec": 0.25, "stagger": 0.08, "fly_sec": [0.55, 0.75], "arc": [0.15, 0.35], "swirl": [0.0, 0.3],
		"approach_px": 70.0, "spin_turns": [0.75, 1.5], "grow": 1.5, "end_scale": 0.3, "pop_px": 16.0, "wait_max": 8.0,
		"open_tilt": -14.0, "open_sec": 0.2, "swell": 1.1, "gulp_sec": 0.22, "final_gulp_sec": 0.35,
		"rare": {"magic_sec": 1.8, "aura_r": 120.0, "aura_alpha": 0.5, "jiggle": [0.015, 0.05], "hz": [5.0, 9.0], "tremble": [0.0, 1.5],
			"glow": 0.45, "white": 0.4, "hover_px": 6.0, "charge_swell": 0.05, "orbs": 30, "core_r": [5.0, 22.0],
			"rays": 0, "lightning": 0, "strikes": 0, "glitter": 0},
		"legendary": {"magic_sec": 2.4, "aura_r": 140.0, "aura_alpha": 0.55, "jiggle": [0.02, 0.07], "hz": [5.0, 11.0], "tremble": [0.5, 2.5],
			"glow": 0.55, "white": 0.55, "hover_px": 10.0, "charge_swell": 0.07, "orbs": 46, "core_r": [6.0, 28.0],
			"rays": 10, "lightning": 4, "strikes": 0, "glitter": 0},
		"mythic": {"magic_sec": 3.0, "aura_r": 160.0, "aura_alpha": 0.6, "jiggle": [0.025, 0.09], "hz": [5.0, 13.0], "tremble": [1.0, 3.5],
			"glow": 0.65, "white": 0.7, "hover_px": 14.0, "charge_swell": 0.09, "orbs": 80, "core_r": [8.0, 42.0],
			"rays": 16, "lightning": 9, "strikes": 12, "glitter": 24},
		"orb_px": [10.0, 19.0], "orb_sec": [0.55, 0.9], "orb_min_dist": 150.0, "gather_tilt": -12.0,
		"bolt_px": [26.0, 58.0], "bolt_color": Color("#9EDCFF"),
		"settle_sec": 0.4, "lay_sec": 1.4, "egg_glow_alpha": [0.55, 0.85], "egg_glow_scale": 2.0, "egg_glow_core": 0.5,
		"egg_aura": [[1.24, 0.15], [1.18, 0.3], [1.13, 0.5], [1.08, 0.75], [1.04, 0.95]]},
}

## Claude 在想事情（2026-10-18 David：Claude 在忙的時候雞也要「想」，閒著才發呆；2026-10-19 挑 C 並定案整個循環）
## → Hen.set_claude_state / think_reply / FxShape._draw_think。狀態來自 ClaudeStatus（Claude Code 自己的 sessions/<pid>.json）：
## busy / waiting（停下來問你：權限、問題）/ idle；「想完了」只看得到「回覆落地」（紀錄檔一則回覆寫完才一次寫進去）＝ 引擎的 tick。
##   Claude 在忙、她沒在吃 → 頭旁邊冒泡泡（跟煙霧同一種奶油色雲、深色外框），點點一顆一顆變多 "..." → "......"（每 dot_step_sec 一顆），
##     偶爾慢慢抬頭想一下（ponder_*）。
##   這一趟的第一則回覆 → 點點變燈泡（aha_sec）→ 泡泡「噗」散成一團一團小雲（不冒星星）→ 吃這則的代幣（硬幣先 hold 到噗完）；
##   之後的回覆 → 點點泡泡停 settle_sec 再直接噗 → 吃。吃的時候不冒泡泡；吃完（eat_hold_sec 沒在吃）Claude 還在忙就再冒點點。
##   Claude 停下來問你 →「?」（紅色），硬幣先等；你回了 → 燈泡 → 噗 → 吃；Claude 不做了 →「?」縮掉、照吃。
##   回覆落地跟「停下來問你」誰先到不一定：燈泡／settle 那一下之內變 waiting 就換成「?」，不噗。
## grace_sec：Claude 閒下來先等這麼久再收（馬上又忙就接著想，不會一閃一閃）；min_show_sec：冒出來至少停這麼久。
## 泡泡中心 = 坐好時頭頂前緣（她面向左）+ offset；size = 半寬、半高（World px，放得下 6 個點）；閃開帽子、夾在視窗裡。
## 抬頭只在閒著、頭空著的時候：喙往上 ponder_up_deg（最多 5°，跟吃硬幣的蓄力一樣：再大肉垂會跟胸口裂開），中間再點一下 nod；
## 硬幣、啄地、演出一來就讓它們（HenRig.ponder 不佔 busy）。陣列 [a, b] = 每次在 a～b 之間挑。seed：0 = 每次隨機（審片固定一個數字）。
## （2026-10-18 第一輪另有 A 只有泡泡、B 只抬頭兩組，David 挑 C 後拿掉。）
const THINK := {
	"off": {"off": true},
	"C": {"bubble": true, "ponder": true,
		"size": Vector2(34.0, 21.0), "offset": Vector2(-44.0, -36.0), "pop_sec": 0.3, "out_sec": 0.25, "bob_px": 2.0, "bob_sec": 2.4,
		"dot_px": 3.0, "dot_gap": 9.0, "dot_step_sec": 0.45,
		"ask_color": Color("#E5483B"), "ask_hop_sec": 1.6, "ask_hop_px": 4.0,
		"aha_sec": 0.6, "settle_sec": 0.4, "bulb_color": Color("#FFD84D"), "done_sec": 0.6, "done_swell": 1.12,
		"eat_hold_sec": 0.8, "grace_sec": 0.6, "min_show_sec": 1.2,
		"ponder_first": 1.2, "ponder_every": [4.0, 7.0], "ponder_up_deg": [3.0, 4.5], "ponder_in_sec": 0.7, "ponder_hold_sec": [0.9, 1.6],
		"ponder_out_sec": 0.8, "ponder_nod_deg": 2.5, "ponder_rest_sec": 1.5, "seed": 0},
}

## 「餓了」的泡泡（2026-12-08 David；HungerNudge）：每週額度 24 小時內重置、還剩 10% 以上 → 頭旁邊冒泡泡，裡面一枚硬幣＋紅色「!」。
## 位置、大小、彈出來、浮動都照想事情的泡泡（同一個位置：她在想、在吃的時候這顆先收起來）。醒著 = 漫畫對話框、睡著 = 作夢的雲。
## grace_sec：條件成立先等這麼久才冒（不會一閃一閃）；eat_hold_sec：剛吃完先等這麼久。不出聲、不改她的動作。
const HUNGRY := {
	"off": {"off": true},
	"A": {"size": Vector2(34.0, 21.0), "offset": Vector2(-44.0, -36.0), "pop_sec": 0.3, "out_sec": 0.25, "bob_px": 2.0, "bob_sec": 2.4,
		"coin_px": 26.0, "coin_x": -9.0, "bang_x": 13.0, "ask_color": Color("#E5483B"), "ask_hop_sec": 1.6, "ask_hop_px": 4.0,
		"bed_offset": Vector2(-10.0, -46.0), "eat_hold_sec": 1.5, "grace_sec": 0.6},
}

## 硬幣彈進嘴（2026-10-20 David：只有一枚的時候照舊，大小、路線都剛好；好幾枚一起來才要有變化才 juicy）→ Hen._launch_bounce_coin。
## 「好幾枚」= 佇列裡還有、這一餐已經飛過別枚、或金幣雨（一口好幾枚）。每枚自己抽：
##   遠近：起飛時是原本大小的 depth 倍（對數均勻），照 t^depth_ease 在進嘴前變回原本大小（嘴在雞的那個深度）；
##     近的畫在遠的前面、抽到飛行時間快的那頭；遠的彈點往上一點（地面往後退），最多 depth_ground_px。
##   進場：從視窗左緣外面飛進來，高度從頂下 entry_top_px（再加硬幣半徑）到地面上 entry_low_px 之間；起飛角 entry_deg
##     （負 = 往下俯衝、正 = 往上拋），弧高照角度算、頂點不出視窗；第一次落地在身體最前面之外。終點一定是張開的嘴。
##   彈幾次（2026-10-20 David 挑 A、改成各 10%）：bounce0_chance 不彈、直接拋進嘴（swish：從嘴的高度附近拋，進嘴時往下 swish_deg 度，
##     不會砸在上喙），bounce2_chance 彈兩次（遠的一下、高高跳 skip_px、再照常跳進嘴），其餘照常彈一次。
##   速度（2026-10-20 David：都一個速度很無聊）：flight_sec 0.3–0.9 秒（只有一枚的 0.4–0.65 不變），近的偏快、遠的偏慢
##     （試過「大多慢、偶爾一枚快的」：David 說慢慢飄不像地球上的物理，退回）；
##     彈兩次的又高又慢：中間那一跳 skip_px 72–96 px，在空中的時間照重力 skip_gravity_px 算、至少 skip_hang_min_sec
##     （72 px 0.6 秒、96 px 0.69 秒），進場、進嘴那兩段用只有一枚時的速度範圍再慢 bounce2_slow 倍，整枚約 0.85–1.6 秒。
## 陣列 [a, b] = 每枚在 a～b 之間挑。seed：0 = 每次隨機（審片固定一個數字）。off = 每枚都照只有一枚的飛法。
const COINS := {
	"off": {"off": true},
	"A": {"depth": [0.6, 1.6], "depth_ease": 1.5, "depth_ground_px": 10.0,
		"entry_top_px": 40.0, "entry_low_px": 30.0, "entry_deg": [-60.0, 50.0],
		"flight_sec": [0.3, 0.9], "bounce0_chance": 0.1, "bounce2_chance": 0.1,
		"skip_px": [72.0, 96.0], "skip_gravity_px": 1600.0, "skip_hang_min_sec": 0.6, "bounce2_slow": 1.25,
		"swish_deg": [0.0, 15.0], "seed": 0},
}

## Weekly／Fable 那兩格（2026-10-20 David：「juice up the Weekly and Fable percentage bars」）：手感照 David 挑的 session 血條 B
## （填色、殘影、被打一下的抖、跨級彈一下、100% 閃紅），分界固定 25 / 50 / 80%。另加反光：填色停下來那刻兩道斜白光掃過填色
## （glint_sec 秒，往下退完 = 重置那次掃整條空槽、亮度減半）；換色走色相環（hue_mix：藍變紅中間是紫，不是髒灰）。off = 改版前的淺灰字格「Weekly: 42%」。
## A = 跟 session 血條同一套危險色（綠 → 黃 → 橘 → 紅）；B = 自己的顏色（Weekly 藍、Fable 紫），到 80% 才變紅（2026-10-29 David 挑 B，DEFAULT 照這個）。
const WEEKLY_BAR := {
	"off": {"meter": false},
	"A": {"meter": true, "hold": 0.3, "fill_sec": 0.8, "shake_px": 4.0, "shake_sec": 0.25, "shake_hz": 13.0,
		"punch": 0.06, "punch_sec": 0.2, "fill_flash": 0.0, "cross_pop": 0.08, "cross_sec": 0.15,
		"full_hz": 2.0, "full_hard": false, "jump_full": 10.0, "jump_min": 0.35,
		"glint_sec": 0.45, "glint_w": 9.0, "glint_alpha": 0.6, "hue_mix": true},
	"B": {"meter": true, "hold": 0.3, "fill_sec": 0.8, "shake_px": 4.0, "shake_sec": 0.25, "shake_hz": 13.0,
		"punch": 0.06, "punch_sec": 0.2, "fill_flash": 0.0, "cross_pop": 0.08, "cross_sec": 0.15,
		"full_hz": 2.0, "full_hard": false, "jump_full": 10.0, "jump_min": 0.35,
		"glint_sec": 0.45, "glint_w": 9.0, "glint_alpha": 0.6, "hue_mix": true,
		"own_colors": {"all": Color("#3D9BE9"), "fable": Color("#9C6ADE")}},
}

## 連吃（2026-11-09 David：把 Daniel 預告片裡的「COMBO ×27 / +270,000 tokens」做進遊戲；樣子照 ads/video/src/Overlays.tsx 的 Combo）
## → ComboCounter.gd。一口（CoinQueue.bite，「+1」跳出來那刻）連吃 +1，一口 = 一枚幣 = counter.tokens_per_count 個 token。
## David 挑的規則：第 min_combo 口才跳出來（一出來就是 ×3；一兩枚照舊只飄「+1」）；跳出來之後不飄「+1」（hide_plus_one：
## 大量時「+1」疊成一柱看不清）；一趟一趟算（2026-12-03 Daniel：進化不該斷連吃；雞在想事情也不斷，prompt 是玩家送出去的、
## 後面是 AI 自己在想）：Claude 還在做事（在忙、在問你）就不收，她吃完在等的時候整塊 dim_sec 秒淡到 wait_alpha、下一口亮回來；
## 大演出（進化、消風、變身、合成）字先收起來、口數記著，演完下一口在新位置彈回來接著數；
## Claude 閒下來、她吃完 hold_sec 秒內沒有新的一口才收掉，下一趟從 ×1 重算；睡著、看不到她就立刻收。
## （以前：一批一批算，吃完 hold_sec 秒就收；演出／想事情把佇列 hold 住就立刻收。）
## 進場：整塊從 in_from 倍彈到 1（過衝，in_sec 秒，前三分之一淡入）；每一口 ×N 那行放大 punch 再 punch_sec 秒退回；
## 收：out_sec 秒縮到 out_to 倍、淡出。整塊歪 tilt_deg 度。
## 字：Fredoka 700（中文缺的字退回系統字）；「COMBO／連吃」size_label、×N size_n（num_color 金）、token 那行 size_tokens（字級 World px）；
## 墨色 ink 外框 outline × 字級（Godot 的外框比 CSS 描邊細一半：0.4 才跟預告片的 0.2 一樣粗，並排比過）、
## 硬陰影往下 shadow_drop × 字級（ink、透明度 shadow_alpha）。
## 位置：坐在雞上面、尾巴那側（她的框含帽子）：中心 x = 框右緣 − anchor_x × 寬；整塊底邊 = 框頂 + anchor_y × 高（壓一點點在背上）；
## 整塊（含歪斜）夾在視窗內——上面沒位子（Lv4 戴高帽）才會往下壓到她身上。第一版放在頭頂高度會蓋到臉（Lv1 蓋到眼睛）。
## A = 預告片原樣；B = A ＋ 里程碑：milestones 那串（×10、×25、×50），之後每 milestone_every 口（×100、×200、×300…）那口 ×N 換色
##   （tier_colors 第 i 個 = 過了第 i 個里程碑：×10 橘、×25 紅、×50 粉、×100 紫（前四個 = 11-10 David 挑的 B）、×200 藍、×300 青、
##   ×400 綠、×500 黃綠、×600 洋紅、×700 薄荷、×800 珊瑚、×900 銀；第 rainbow_from 個里程碑（×1000）起
##   ×N 是跑馬燈彩虹：沿字一道彩虹漸層（一整圈 rainbow_span × size_n px）往右跑，一秒 rainbow_hz 圈、飽和度 rainbow_s
##   （ComboCounter.RAINBOW_SHADER；2026-11-11 David：×400 以上要更多顏色；彩虹要一秒一圈、像招牌那樣漸層一直跑）；每次都從白閃過去）、彈更大（milestone_punch）、數字上冒星星（milestone_sparkles 顆、milestone_px）＋衝擊波（ring_r）、
##   整塊抖 shake_px／shake_sec，milestone 訊號帶音高：ding_steps = 第 i 個里程碑比 combo_ding 原音高幾個半音
##   （2026-11-16 David：收銀機 cha-ching、照 do re mi fa so la 唱上去——大調音階，×10 是原音 do，×25 re、×50 mi、×100 fa、×200 so、×300 la…，
##   爬兩個八度到 ×1200 的高音 do 之後就停在那個音；2026-11-10 David：要像音階越來越高；聲音本身是音效那邊的 combo_ding）。
##   （只給 milestones 或只給 milestone_every 也行；兩個都給 = 先那串、再每 milestone_every 口，那串裡 >= milestone_every 的不算。）
## 2026-11-10 David 看審片挑 B（「B is much juicier」）→ DEFAULT。
## 2026-11-11 David（看到 ×1070）：跳一下＋叮改成每 100 口一次（原本 ×10／×25／×50／×100，過了 ×100 就再也沒有）。
## 2026-11-16 David（平常一則回覆只吃 5–40 枚，都到不了 ×100，一直是金色）：×10、×25、×50 加回來，×100 以上照舊每 100 口一次。
const COMBO := {
	"off": {"off": true},
	"A": {"min_combo": 3, "hold_sec": 0.9, "in_sec": 0.3, "in_from": 0.55, "out_sec": 0.17, "out_to": 0.85,
		"punch": 0.22, "punch_sec": 0.2, "tilt_deg": 6.0,
		"size_label": 20, "size_n": 52, "size_tokens": 18, "outline": 0.4, "shadow_drop": 0.09, "shadow_alpha": 0.35,
		"cream": Color("#FFF4DC"), "ink": Color("#2B1B17"), "num_color": Color("#FFD65A"),
		"anchor_x": 0.15, "anchor_y": 0.06, "hide_plus_one": true, "wait_alpha": 0.55, "dim_sec": 0.3, "milestones": []},
	"B": {"min_combo": 3, "hold_sec": 0.9, "in_sec": 0.3, "in_from": 0.55, "out_sec": 0.17, "out_to": 0.85,
		"punch": 0.22, "punch_sec": 0.2, "tilt_deg": 6.0,
		"size_label": 20, "size_n": 52, "size_tokens": 18, "outline": 0.4, "shadow_drop": 0.09, "shadow_alpha": 0.35,
		"cream": Color("#FFF4DC"), "ink": Color("#2B1B17"), "num_color": Color("#FFD65A"),
		"anchor_x": 0.15, "anchor_y": 0.06, "hide_plus_one": true, "wait_alpha": 0.55, "dim_sec": 0.3,
		"milestones": [10, 25, 50], "milestone_every": 100,
		"tier_colors": [Color("#FFA53A"), Color("#FF5B3D"), Color("#FF4FA3"), Color("#B46BFF"), Color("#4D8DFF"),
			Color("#2ED8E6"), Color("#43E06B"), Color("#C5F23F"), Color("#E84DFF"), Color("#3DF5C0"), Color("#FF8C6B"),
			Color("#D8E2EE")],
		"rainbow_from": 12, "rainbow_hz": 1.0, "rainbow_span": 2.6, "rainbow_s": 0.6,
		"milestone_punch": 0.45, "milestone_sparkles": 10, "milestone_px": 14.0, "ring_r": 64.0,
		"shake_px": 3.0, "shake_sec": 0.2, "ding_steps": [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19, 21, 23, 24]},
}

## 大餐（2026-12-10 Boss 交接單 Task 4；AgentFeast 偵測、FeastBadge 畫）。2026-12-17 David：改成一隻寵物一塊——那隻的 agent 同時有 2 個以上的
## session 在忙（變少撐 AgentFeast.DROP_GRACE_SEC 秒才降）→ 那隻寵物頭頂上方一塊牌子「N× 大餐！」（英文「N× FEAST!」）。不是連吃：一隻雞連吃再久也不會出來。
## 字：Fredoka 700（ComboCounter.font）font_px、金色 num_color、墨色 ink 外框 outline × 字級、硬陰影往下 shadow_drop × 字級；整塊歪 tilt_deg 度
##   （連吃歪 +6° 往尾巴那側，這個往頭那側歪 −5°，兩塊疊在一起也分得出來）。背後一團暖金色的軟光（JuiceFx.soft_ball，glow_color）
##   直徑 glow_scale × 字寬，透明度在 glow_alpha 兩個數字之間每 glow_sec 秒一明一暗。
## 位置：中心 x = 雞的框（含帽子）中心；底邊 = 雞的框頂、想事情的泡泡（頭頂上 bubble_clear px）、連吃計數器（在畫面上時）三者最上緣再往上 gap px；
##   整塊夾在視窗內（JuiceFx.BOUNDS），上面沒位子（Lv4 戴高帽）才會往下壓。跟著雞移動時每秒 follow 倍的速度滑過去（不跳）。
## 進場：in_from 倍彈到 1（過衝，in_sec 秒，前三分之一淡入）＋ 衝擊波（ring_r）＋ 字周圍冒 sparkles 顆星星；
## 升級（2× → 3×）：彈 up_punch、衝擊波 ring_r × up_ring、星星 up_sparkles 顆、整塊抖 shake_px／shake_sec；降級：彈 down_punch；
## 大餐中每 beat_sec 秒字輕輕跳一下（beat_punch，像在一起嚼）；收：out_sec 秒縮到 out_to 倍、淡出。
## 只看不點：Label 全部 MOUSE_FILTER_IGNORE、不在 Main._hit_at 裡（點得穿、不搶焦點）。睡著、藏著（待機畫面、會議模式）就先收，醒來還在大餐再彈出來。
const MULTI_FEAST := {
	"off": {"off": true},
	"A": {"font_px": 34, "outline": 0.4, "shadow_drop": 0.09, "shadow_alpha": 0.35, "tilt_deg": -5.0,
		"num_color": Color("#FFD65A"), "ink": Color("#2B1B17"),
		"glow_color": Color("#FFB347"), "glow_scale": 1.5, "glow_alpha": [0.28, 0.5], "glow_sec": 1.2,
		"bubble_clear": 64.0, "gap": 6.0, "follow": 10.0,
		"in_from": 0.4, "in_sec": 0.35, "out_sec": 0.25, "out_to": 0.8,
		"ring_r": 70.0, "ring_color": Color("#FFC24A"), "sparkles": 8, "sparkle_px": 14.0,
		"up_punch": 0.35, "up_ring": 1.35, "up_sparkles": 14, "down_punch": 0.12, "punch_sec": 0.25,
		"shake_px": 3.0, "shake_sec": 0.25, "beat_sec": 1.1, "beat_punch": 0.06},
}

const TABLES := {"usage_bar": USAGE_BAR, "level_up": LEVEL_UP, "deflate": DEFLATE, "equip": EQUIP, "prize": PRIZE, "egg": EGG, "craft": CRAFT, "think": THINK, "coins": COINS, "weekly_bar": WEEKLY_BAR, "combo": COMBO, "hungry": HUNGRY, "multi_feast": MULTI_FEAST}
const EQUIP_ORDER := ["hat", "face", "neck"]   # 一次換好幾件：照這個順序一件接一件掉下來

static var _warned := {}


## 這個時刻現在用哪組數字（含覆寫），回傳的字典另帶 "name"（組名）。cfg 為 null（測試）就用 DEFAULT。
static func preset(cfg: AppConfig, moment: String) -> Dictionary:
	var table: Dictionary = TABLES[moment]
	var want: Variant = DEFAULT[moment]
	if cfg != null and cfg.juice.has(moment):
		want = cfg.juice[moment]
	var extra := {}
	var name := ""
	if want is Dictionary:
		extra = want
		name = String(want.get("preset", DEFAULT[moment]))
	else:
		name = String(want)
	name = name.strip_edges()
	name = "off" if name.to_lower() == "off" else name.to_upper()
	if not table.has(name):
		var key := "%s:%s" % [moment, name]
		if not _warned.has(key):
			_warned[key] = true
			push_warning("juice.%s 不認得「%s」，改用 %s" % [moment, name, DEFAULT[moment]])
		name = DEFAULT[moment]
	var p: Dictionary = table[name].duplicate(true)   # D 的數字裡有陣列、字典：深拷貝，改了不會動到常數表
	for k in extra:
		if k == "preset" or String(k).begins_with("//"):
			continue
		var v: Variant = extra[k]
		if p.get(k) is Vector2 and v is Array and v.size() == 2:
			v = Vector2(float(v[0]), float(v[1]))
		elif p.get(k) is Color and v is String:
			v = Color(v)
		elif p.get(k) is Dictionary and v is Dictionary:
			var merged: Dictionary = p[k]
			merged.merge(v, true)
			v = merged
		p[k] = v
	p["name"] = name
	return p


## 指定某一組（不看 cfg）：D 遇到它演不了的情況（例如消風前後同一級）時退回這組。
static func named(moment: String, name: String) -> Dictionary:
	var table: Dictionary = TABLES[moment]
	var p: Dictionary = table.get(name, table[DEFAULT[moment]]).duplicate(true)
	p["name"] = name if table.has(name) else DEFAULT[moment]
	return p


## 換裝前後每個插槽的變化（變身用）：[{slot, from, to}]，照 EQUIP_ORDER 再接皮膚；卸下（to == ""）也算。
static func outfit_diff(prev: Dictionary, now: Dictionary) -> Array:
	var out: Array = []
	for slot in EQUIP_ORDER + ["skin"]:
		var a := String(prev.get(slot, ""))
		var b := String(now.get(slot, ""))
		if a != b:
			out.append({"slot": slot, "from": a, "to": b})
	return out


## 換裝前後（slot → item id，"" = 沒裝）比一比：哪些插槽戴上了新東西（照 EQUIP_ORDER）。卸下不算。
static func equip_changes(prev: Dictionary, now: Dictionary) -> Array:
	var out: Array = []
	for slot in EQUIP_ORDER:
		var id := String(now.get(slot, ""))
		if id != "" and id != String(prev.get(slot, "")):
			out.append(slot)
	return out
