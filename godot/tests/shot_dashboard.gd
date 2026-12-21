extends SceneTree
## 除錯：用假收藏庫把 Dashboard 各種狀態存成 PNG，不碰玩家存檔。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/shot_dashboard.gd -- <輸出目錄> [--lang=en] [--ui-scale=2]
## --ui-scale=F：當作電腦的顯示比例是 F（UiScale，2026-11-21）：視窗整窗放大 F 倍，存下來的 PNG 也是 F 倍大（看字、圖示銳不銳利）。
## 輸出 dash_new.png（NEW 標籤）、dash_craft.png、craft.png、dash_preview.png（試穿：換巫師帽＋試脫領結，下面「取消／穿上」）、
## dash_locked.png（變身中）、dash_inv.png（按了穿上之後）、dash_settings.png（大小 125%、Weekly 開著、Codex／Antigravity Weekly 那兩排）、
## dash_settings_codex_only.png（只用 Codex：Claude 那幾排藏起來）、dash_settings_muted.png（靜音）、
## dash_settings_auto.png / _auto_err.png（自動繼續 Claude 開著＋ⓘ 氣泡／缺 Node.js）、dash_consent_windows.png / _macos.png（同意畫面）。
## 試穿的邏輯跟 Main 一樣用 Outfit；試穿那一排左邊的小預覽用雞的切件骨架（Lv2）畫（這裡沒有主視窗的雞）。

const MainScript := preload("res://scripts/Main.gd")

var _out := ""
var _dash: Dashboard
var _inv: Inventory
var _prizes: PrizeTable
var _sel: Array = []
var _ui := 1.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	for a in args:
		if a.begins_with("--lang="):
			Lang.apply(a.trim_prefix("--lang="))   # 英文介面的版面（字比較長）
		elif a.begins_with("--ui-scale="):
			_ui = maxf(float(a.trim_prefix("--ui-scale=")), 1.0)
	var repo := AppConfig.repo_root()
	_prizes = PrizeTable.new(repo.path_join("prizes.json"))
	_inv = Inventory.new("")
	# 2026-09-23 起收藏頁只列有圖且持有的配件；placeholder 物品放著也不會出現（順便驗這點）
	# 四種稀有度都有一件以上：框的粗細、傳說／神話的框上效果（2026-10-18）都看得到
	_inv.items = {"feather_white": 5, "shell_shard": 4, "hat_propeller": 2, "hat_party": 3, "face_shades": 1, "neck_bow": 2, "hat_wizard": 1,
		"hat_pirate": 1, "hat_gpu_crown": 1}
	_inv.equipped = {"skin": "", "eat_anim": "", "nest_deco": "", "hat": "hat_party", "face": "", "neck": "neck_bow", "character": "", "back": ""}
	_inv.unseen = {"hat_wizard": true, "face_shades": true}
	_inv.eggs_opened = 7
	_dash = Dashboard.new()
	_dash.hen_rows = [{"id": "codex|x", "label": "Codex"}, {"id": "claude|b", "label": "Claude B"}]   # 主視窗以外每隻雞一排（真的遊戲裡照找到的帳號）
	get_root().add_child(_dash)
	_dash.set_data(_inv, _prizes)
	_dash.preview_toggled.connect(_on_preview_toggled)
	_dash.preview_cancelled.connect(func() -> void:
		_sel.clear()
		_dash.set_preview({}))
	_dash.wear_requested.connect(func() -> void:
		_inv.set_equipped(Outfit.fold(_inv.equipped, _sel, _prizes), _prizes)
		_sel.clear()
		_dash.set_preview({}))
	_run.call_deferred()


func _on_preview_toggled(item: Dictionary) -> void:
	_inv.mark_seen(String(item.id))
	_sel = Outfit.toggle(_sel, _inv.equipped, item)
	var eq := Outfit.fold(_inv.equipped, _sel, _prizes)
	var m := Outfit.marks(_inv.equipped, eq)
	_dash.set_preview(m, Outfit.summary(_prizes, m), "", _look(eq))


## 跟 Main._look_of 同一套（沒有皮膚、角色的簡化版）：雞的骨架 Lv2，穿上 eq 的帽／臉／頸。
func _look(eq: Dictionary) -> Dictionary:
	var cfg := AppConfig.load_default()
	var acc := {}
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var item: Dictionary = _prizes.by_id.get(String(eq.get(slot, "")), {})
		var p := cfg.accessory_dir + String(item.get("image", ""))
		if not item.is_empty() and ResourceLoader.exists(p):
			acc[slot] = {"tex": load(p), "placement": MainScript.placement_for(item, cfg.accessory_dir)}
	return {"dir": cfg.hen_dir, "level": 2, "acc": acc, "tint": Color.WHITE}


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _save(win: Window, name: String) -> void:
	var path := _out.path_join(name)
	win.get_texture().get_image().save_png(path)
	print("[shot] " + path)


func _run() -> void:
	_dash.open_at(Vector2i(700, 900), 1.0, 1000, _ui)
	await _wait(10)
	_save(_dash, "dash_new.png")
	_dash._toggle_craft()
	for id in ["hat_party", "hat_party", "neck_bow", "face_shades"]:   # 都是稀有：裝備中的那件各保留 1
		_dash._on_cell(_dash._prizes.by_id[id])
	await _wait(10)
	_save(_dash, "dash_craft.png")
	_save(_dash._craft, "craft.png")
	_dash._toggle_craft()
	_dash._on_cell(_dash._prizes.by_id["hat_wizard"])   # 試穿巫師帽（換掉派對帽）
	_dash._on_cell(_dash._prizes.by_id["neck_bow"])     # 正戴著的領結：試脫
	await _wait(10)
	_save(_dash, "dash_preview.png")
	_dash.set_locked(true, "變身中…")
	await _wait(6)
	_save(_dash, "dash_locked.png")
	_dash.set_locked(false)
	_dash.wear_requested.emit()
	await _wait(10)
	_save(_dash, "dash_inv.png")
	_dash._set_tab(Dashboard.TAB_SETTINGS)
	_dash._step_zoom(1)   # 大小 + 一下：125%
	_dash.set_weekly(SessionUsage.WEEKLY_ALL, true)
	_dash.set_hen("codex|x", true)
	_dash.set_hen("claude|b", true)
	_dash.set_active_services({"claude": true, "codex": true, "antigravity": true})   # Codex／Antigravity Weekly 那兩排也出來（2026-12-06）
	_dash.set_weekly(AppConfig.WEEKLY_CODEX, true)
	_dash.set_weekly(AppConfig.WEEKLY_ANTIGRAVITY, false)
	await _wait(10)
	_save(_dash, "dash_settings.png")
	_dash.set_active_services({"codex": true})   # 只用 Codex：Claude 那幾排（Weekly、Fable、自動繼續、重置券）藏起來，只剩 Codex Weekly
	await _wait(10)
	_save(_dash, "dash_settings_codex_only.png")
	_dash.set_active_services({"claude": true, "codex": true, "antigravity": true})
	_dash.set_sound(false, 0.7)   # 靜音的樣子（標題列喇叭打叉、音量那排變淡）
	await _wait(10)
	_save(_dash, "dash_settings_muted.png")
	_dash.set_auto_continue(true)   # 自動繼續 Claude 開著（Windows：不寫字，只有開關）
	_dash._show_bubble(_dash._ac_info, Dashboard.AC_TIP)   # 滑過 ⓘ：小氣泡
	await _wait(10)
	_save(_dash, "dash_settings_auto.png")
	_dash._hide_bubble()
	_dash.set_auto_continue(false, Lang.t("需要 Node.js %d 以上（nodejs.org）") % 18, false, "https://nodejs.org/")
	await _wait(10)
	_save(_dash, "dash_settings_auto_err.png")
	for os_name in ["Windows", "macOS"]:   # 同意畫面兩種
		_dash._show_consent(os_name)
		await _wait(10)
		_save(_dash, "dash_consent_%s.png" % os_name.to_lower())
		_dash._close_consent()
		await _wait(2)
	quit(0)
