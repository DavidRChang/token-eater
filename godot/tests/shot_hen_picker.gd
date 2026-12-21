extends SceneTree
## 審圖：收藏／寵物頁上面那排「幫誰換裝」（2026-12-10 per-hen-outfits），用假收藏庫，不碰玩家存檔。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/shot_hen_picker.gd -- <輸出目錄> [--lang=en]
## 輸出 picker_inv_claude.png（幫 Claude 換裝：巫師帽被 Antigravity 戴走 → 變暗、0/1）、picker_inv_antigravity.png、
## picker_pets.png（寵物頁）、picker_solo.png（只有一隻雞：什麼都不多）。

const A := "claude|a"
const B := "antigravity|b"
const C := "codex|c"

var _out := ""
var _dash: Dashboard


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	for a in args:
		if a.begins_with("--lang="):
			Lang.apply(a.trim_prefix("--lang="))
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var inv := Inventory.new("")
	inv.set_accounts([A, B, C], A, prizes)
	inv.items = {"hat_propeller": 2, "hat_party": 3, "face_shades": 1, "neck_bow": 2, "hat_wizard": 1, "hat_pirate": 1, "hat_gpu_crown": 1, "char_dragon": 1}
	inv.equip("hat", prizes.by_id["hat_party"], A)
	inv.equip("neck", prizes.by_id["neck_bow"], A)
	inv.equip("hat", prizes.by_id["hat_wizard"], B)
	inv.equip("face", prizes.by_id["face_shades"], B)
	inv.equip("hat", prizes.by_id["hat_party"], C)
	inv.equip("character", prizes.by_id["char_dragon"], C)
	_dash = Dashboard.new()
	get_root().add_child(_dash)
	_dash.set_data(inv, prizes)
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _save(name: String) -> void:
	var path := _out.path_join(name)
	_dash.get_texture().get_image().save_png(path)
	print("[shot] " + path)


func _run() -> void:
	var hens := [{"id": C, "label": "Codex", "color": Accounts.feather("codex", 0)}, {"id": B, "label": "Antigravity", "color": Accounts.feather("antigravity", 0)},
		{"id": A, "label": "Claude", "color": Accounts.feather("claude", 0)}]
	_dash.open_at(Vector2i(700, 900), 1.0, 1000, 1.0)
	await _wait(10)
	_save("picker_solo.png")
	_dash.set_hens(hens, A)
	await _wait(10)
	_save("picker_inv_claude.png")
	_dash.set_hens(hens, B)
	await _wait(10)
	_save("picker_inv_antigravity.png")
	_dash.set_hens(hens, C)
	_dash._set_tab(Dashboard.TAB_PETS)
	await _wait(10)
	_save("picker_pets.png")
	quit(0)
