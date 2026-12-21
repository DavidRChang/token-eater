extends SceneTree
## 除錯：把第一次開的「你用哪幾個 AI？」（AgentPicker）和設定頁的雞開關存成 PNG，不碰玩家存檔。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/shot_agents.gd -- <輸出目錄> [--lang=en] [--ui-scale=2]
## 輸出 picker_all.png（四家都找到）、picker_claude.png（只找到 Claude）、picker_none.png（都沒勾：開始鈕灰掉）、
## picker_grok_tip.png、settings_grok_tip.png（Grok Build 旁 ⓘ 的小氣泡）、settings_hens.png（設定頁「母雞」那排：每家一格勾勾，勾著的旁邊「1 ▾」，Grok 沒找到字淡一點，Antigravity 勾著）、
## settings_count_menu.png（Codex 的「2 ▾」攤開）、settings_refuse.png（最後一隻取消不了的小氣泡）、settings_codex_only.png（Claude 關掉：只跟 Claude 有關的那幾排藏起來）。

var _out := ""
var _ui := 1.0
var _hen := "res://assets/sprites/hen/"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	for a in args:
		if a.begins_with("--lang="):
			Lang.apply(a.trim_prefix("--lang="))
		elif a.begins_with("--ui-scale="):
			_ui = maxf(float(a.trim_prefix("--ui-scale=")), 1.0)
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _save(win: Window, name: String) -> void:
	var path := _out.path_join(name)
	win.get_texture().get_image().save_png(path)
	print("[shot] " + path)


func _picker(found: Dictionary, current := {}) -> AgentPicker:
	var p := AgentPicker.new()
	p.setup(Accounts.SERVICES, found, _hen, current)
	get_root().add_child(p)
	p.open_on(0, _ui)
	return p


func _run() -> void:
	var p := _picker({"claude": true, "codex": true, "grok": true, "antigravity": true})
	await _wait(12)
	_save(p, "picker_all.png")
	var p_i: Button = p._tiles["grok"].find_children("*", "Button", true, false).filter(func(n): return n.text == "i")[0]
	p._show_bubble(p_i, Accounts.TIPS.grok)   # 滑過 Grok Build 旁的 ⓘ
	await _wait(6)
	_save(p, "picker_grok_tip.png")
	p.queue_free()
	p = _picker({"claude": true, "codex": false, "grok": false})
	await _wait(12)
	_save(p, "picker_claude.png")
	p.queue_free()
	p = _picker({"claude": true, "codex": false, "grok": false})
	p._tiles["claude"].pressed.emit()   # 把唯一勾著的那家點掉：開始鈕變灰
	await _wait(12)
	_save(p, "picker_none.png")
	p.queue_free()

	var dash := Dashboard.new()
	get_root().add_child(dash)
	var inv := Inventory.new("")
	dash.set_data(inv, PrizeTable.new(AppConfig.repo_root().path_join("prizes.json")))
	dash.open_at(Vector2i(700, 900), 1.0, 1000, _ui)
	dash._set_tab(Dashboard.TAB_SETTINGS)
	dash.hen_rows = [
		{"id": "agent:claude", "label": "Claude", "on": true, "count": 1},
		{"id": "agent:codex", "label": "Codex", "on": true, "count": 2},
		{"id": "agent:grok", "label": "Grok Build", "on": false, "note": "這台電腦還沒找到", "count": 1, "tip": Accounts.TIPS.grok},
		{"id": "agent:antigravity", "label": "Antigravity", "on": true, "count": 1},
	]
	dash.set_claude_on(true)
	await _wait(12)
	_save(dash, "settings_hens.png")
	var d_i: Button = dash._hen_btns["agent:grok"].get_parent().get_children().filter(func(n): return n is Button and n.text == "i")[0]
	dash._show_bubble(d_i, Accounts.TIPS.grok)   # 滑過 Grok Build 旁的 ⓘ
	await _wait(6)
	_save(dash, "settings_grok_tip.png")
	dash._hide_bubble()
	dash._open_count_menu(dash._count_btns["agent:codex"], "agent:codex")
	await _wait(6)
	_save(dash, "settings_count_menu.png")
	dash._close_count_menu()
	dash.refuse_hen("agent:codex", "至少要留一隻雞")
	await _wait(6)
	_save(dash, "settings_refuse.png")
	dash._hide_bubble()
	dash.hen_rows = [   # Claude 關掉：只跟 Claude 有關的那幾排藏起來
		{"id": "agent:claude", "label": "Claude", "on": false, "count": 1},
		{"id": "agent:codex", "label": "Codex", "on": true, "count": 1},
		{"id": "agent:grok", "label": "Grok Build", "on": false, "note": "這台電腦還沒找到", "count": 1, "tip": Accounts.TIPS.grok},
		{"id": "agent:antigravity", "label": "Antigravity", "on": false, "note": "這台電腦還沒找到", "count": 1},
	]
	dash.set_claude_on(false)
	await _wait(12)
	_save(dash, "settings_codex_only.png")
	quit()
