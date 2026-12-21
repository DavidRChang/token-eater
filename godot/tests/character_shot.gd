extends SceneTree
## 審圖：角色包（或雞）在真的 Main 裡每一級的樣子，存成 PNG（只存我們自己的主視窗，背景透明；視窗擺在螢幕外，不在桌面上跳出來）。
## 2026-12-06 白兔（Boss 交接單）：每級 idle／張嘴／睡著，再戴兩套配件（帽＋臉＋頸），看錨點對不對。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/character_shot.gd -- --character=bunny --events=<空的 jsonl> --from-start --no-session
##       --heartbeat=99999 --mute --data-dir=<暫存資料夾> --shot-out=<目錄> [--outfits=hat_party+face_nerd_glasses+neck_bow,hat_wizard+face_shades]
## 不帶 --character 就是雞（同一套配件的對照組）。存 lv{N}_{idle,open,sleep,outfit1,outfit2…}.png（1× 主視窗，含窩）。
## --lifted：每級再存一張坐在蛋尖上的（最後那套衣服，離視窗上緣最近）；每張都印 [bounds]（頭頂、左右離視窗邊幾 px）。
## 收藏只在記憶體裡換（Inventory.equip），--data-dir 指到暫存資料夾，玩家的存檔不會動。

const OUTFITS_DEFAULT := "hat_party+face_nerd_glasses+neck_bow,hat_wizard+face_shades"

var _main: Node
var _out := ""
var _outfits: Array = []
var _lifted := false


func _init() -> void:
	var spec := OUTFITS_DEFAULT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
		elif a.begins_with("--outfits="):
			spec = a.trim_prefix("--outfits=")
		elif a == "--lifted":
			_lifted = true
	if _out == "":
		push_error("需要 --shot-out=<目錄>")
		quit(1)
		return
	for o in spec.split(",", false):
		_outfits.append(Array(o.split("+", false)))
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _offscreen() -> void:
	_main._parked = false   # Main 開場會自己搬到右下角：先說好不搬
	var right := 0
	for s in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
	DisplayServer.window_set_position(Vector2i(right + 200, 0))


func _save(tag: String) -> void:
	if _main._ticket_prop != null:
		_main._ticket_prop.visible = false   # 免費重置券（讀這台電腦的 Claude 紀錄）插在窩前會擋住角色的手：審圖不要它
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png（%d×%d）" % [tag, img.get_width(), img.get_height()])


## 頭頂（含帽、耳朵）離視窗上緣幾 px、左右邊離視窗邊幾 px（World 座標，視窗頂 y = 0；破殼小跳 Hen.HOP_H 要 30 px 的空）。
func _bounds(hen: Hen, lv: int, tag: String) -> void:
	var box := hen.visual_box_world()
	var world: Node2D = _main.world
	var ws := maxf(world.scale.x, 0.001)
	var win := Rect2(-world.position / ws, Vector2(get_root().size) / ws)   # 視窗在 World 座標裡的範圍
	print("[bounds] lv%d %s: top %.0f px, left %.0f px, right %.0f px, size %.0f×%.0f" % [
		lv, tag, box.position.y - win.position.y, box.position.x - win.position.x, win.end.x - box.end.x, box.size.x, box.size.y])


func _outfit(ids: Array) -> void:
	var inv: Inventory = _main.tailer.inventory
	for slot in ["hat", "face", "neck"]:
		inv.unequip(slot)
	for id in ids:
		var item: Dictionary = _main.tailer.prizes.by_id[String(id)]
		inv.items[String(id)] = maxi(int(inv.items.get(String(id), 0)), 1)
		inv.equip(PrizeTable.slot_of(item), item)
	_main._apply_equipment("none")


func _run() -> void:
	current_scene = _main
	_offscreen()
	await _wait(4.0)
	_offscreen()
	var hen: Hen = _main.hen
	print("[shot] character %s, rig %s" % [hen.character_dir(), hen.has_rig()])
	for lv in range(1, 5):
		_outfit([])
		hen.on_snapshot(lv, 0.0)
		await _wait(1.0)
		await _save("lv%d_idle" % lv)
		hen._rig.set_beak_open(true)
		await _wait(0.2)
		await _save("lv%d_open" % lv)
		hen._rig.set_beak_open(false)
		hen.set_nap("offline", true)
		await _wait(1.5)
		await _save("lv%d_sleep" % lv)
		hen.set_nap("offline", false)
		await _wait(0.5)
		_bounds(hen, lv, "bare")
		for i in _outfits.size():
			_outfit(_outfits[i])
			await _wait(0.8)
			await _save("lv%d_outfit%d" % [lv, i + 1])
			_bounds(hen, lv, "outfit%d" % (i + 1))
		if _lifted:   # 窩裡有蛋：坐在蛋尖上（離視窗上緣最近的時候），最後那套衣服
			hen.set_lifted(true, false)
			await _wait(0.6)
			await _save("lv%d_lifted" % lv)
			_bounds(hen, lv, "lifted")
			hen.set_lifted(false, false)
	_outfit([])
	print("ALL OK")
	quit(0)
