extends SceneTree
## 審圖：角色包每一級戴上 prizes.json 每一件帽子／臉飾／頸飾的樣子（2026-12-12 Boss：鴨、水豚、小飛龍的配件全面檢查）。
## 只用 HenRig（跟遊戲同一套骨架、同一份 anchors.json、同一個 HenLook.placement_for），畫進 SubViewport 存 PNG；
## 視窗擺在螢幕外，不抓桌面。要開視窗（不能 --headless）：
##   godot --path godot -s res://tests/acc_audit_shot.gd -- --out=<目錄> [--pets=duck,capybara,dragon] [--mode=audit|contact]
##       [--tilts=-16,-5,16] [--bg=6aa6d6] [--top=90]
## --top=<px>：每一格上面多留這麼多（高帽子在 Lv1／Lv2 會頂出格子：章魚 hat_scale 1.16–1.42 的巫師帽、廚師帽）。
## audit：每隻每個插槽一張（列 = Lv1–4，欄 = 沒戴＋每一件）：<pet>_hat.png、<pet>_face.png、<pet>_neck.png，
##        再一張 <pet>_tilt.png（列 = Lv1–4，欄 = 每個頭的角度：沒戴、戴一套）。pets 裡寫 hen = 雞（對照組）。
## outfits：一張 <name>.png（列 = 每隻 × Lv1–4，欄 = 沒戴＋--outfits 的每一套；2026-12-14 章魚的帽子大小、正面領結）：
##        --mode=outfits --pets=inkbox --outfits=hat_chef+neck_bow,hat_wizard+face_shades --name=inkbox_acc_audit
## contact：一張 accessories_check.png（每隻 Lv1、Lv4 × 好幾套帽＋臉＋頸，最後幾欄是歪頭看脖子接縫）。

const CELL0 := Vector2(210.0, 262.0)
const FEET0 := Vector2(105.0, 250.0)
const ZOOM0 := 0.72
const LABEL_H := 22.0
const SIDE_W := 74.0
const INK := Color(0.17, 0.11, 0.09)
## contact 的幾套（帽、臉、頸各種都有：高帽、寬帽、貼頭的、眼鏡、耳機、雷射眼、領結、項鍊、夾克）
const CONTACT_OUTFITS := [
	["hat_party", "face_nerd_glasses", "neck_bow"],
	["hat_wizard", "face_shades", "neck_gold_chain"],
	["hat_chef", "face_glasses", "neck_leather_jacket"],
	["hat_viking_king", "face_headphones", "neck_bow"],
	["hat_gpu_crown", "face_laser_eyes", "neck_gold_chain"],
	["hat_propeller", "face_shades", ""],
	["skin_samurai", "", "neck_bow"],
	["hat_rubber_duck", "face_nerd_glasses", ""],
]
const CONTACT_TILTS := [-16.0, -5.0, 16.0]

var _out := ""
var _pets: Array = ["duck", "capybara", "dragon"]
var _mode := "audit"
var _slots: Array = ["hat", "face", "neck", "tilt"]
var _levels: Array = [1, 2, 3, 4]
var _z := 1.0                # --zoom：整張放大幾倍
var CELL := CELL0
var FEET := FEET0
var ZOOM := ZOOM0
var _tilts: Array = [-16.0, -5.0, 0.0, 16.0]
var _bg := Color("6aa6d6")
var _outfits: Array = []     # --outfits=a+b,c+d：outfits 模式的每一欄
var _name := "outfits"       # --name：outfits 模式的檔名
var _top := 0.0              # --top：每一格上面多留幾 px（乘 --zoom 之前）
var _cfg: AppConfig
var _prizes: Dictionary = {}   # id → item
var _by_slot := {"hat": [], "face": [], "neck": []}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--pets="):
			_pets = Array(a.trim_prefix("--pets=").split(",", false))
		elif a.begins_with("--mode="):
			_mode = a.trim_prefix("--mode=")
		elif a.begins_with("--tilts="):
			_tilts = Array(a.trim_prefix("--tilts=").split(",", false)).map(func(s): return float(s))
		elif a.begins_with("--slots="):
			_slots = Array(a.trim_prefix("--slots=").split(",", false))
		elif a.begins_with("--levels="):
			_levels = Array(a.trim_prefix("--levels=").split(",", false)).map(func(s): return int(s))
		elif a.begins_with("--zoom="):
			_z = float(a.trim_prefix("--zoom="))
		elif a.begins_with("--outfits="):
			_outfits = Array(a.trim_prefix("--outfits=").split(",", false)).map(func(s): return Array(s.split("+", false)))
		elif a.begins_with("--top="):
			_top = float(a.trim_prefix("--top="))
		elif a.begins_with("--name="):
			_name = a.trim_prefix("--name=")
		elif a.begins_with("--bg="):
			_bg = Color(a.trim_prefix("--bg="))
	if _out == "":
		push_error("需要 --out=<目錄>")
		quit(1)
		return
	CELL = (CELL0 + Vector2(0.0, _top)) * _z
	FEET = (FEET0 + Vector2(0.0, _top)) * _z
	ZOOM = ZOOM0 * _z
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var right := 0
	for s in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
	DisplayServer.window_set_position(Vector2i(right + 200, 0))
	_cfg = AppConfig.load_default()
	var path := ProjectSettings.globalize_path("res://").path_join("../prizes.json")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		push_error("讀不到 prizes.json（%s）" % path)
		quit(1)
		return
	for it in d["items"]:
		_prizes[String(it["id"])] = it
		var t := String(it.get("type", ""))
		if _by_slot.has(t):
			_by_slot[t].append(String(it["id"]))
	print("[audit] 帽 %d、臉 %d、頸 %d" % [_by_slot.hat.size(), _by_slot.face.size(), _by_slot.neck.size()])
	if _mode == "contact":
		await _contact()
	elif _mode == "outfits":
		var ocols: Array = [{"label": "(none)", "items": []}]
		for o in _outfits:
			ocols.append({"label": " + ".join(PackedStringArray(o)), "items": o})
		var orows: Array = []
		for pet in _pets:
			for lv in _levels:
				orows.append({"label": "%s\nLv%d" % [pet, lv], "pet": pet, "lv": lv})
		await _sheet(_name, orows, ocols)
	else:
		for pet in _pets:
			for slot in ["hat", "face", "neck"]:
				if not _slots.has(slot):
					continue
				var cols: Array = [{"label": "(none)", "items": []}]
				for id in _by_slot[slot]:
					cols.append({"label": id, "items": [id]})
				var rows: Array = []
				for lv in _levels:
					rows.append({"label": "Lv%d" % lv, "pet": pet, "lv": lv})
				await _sheet("%s_%s" % [pet, slot], rows, cols)
			if not _slots.has("tilt"):
				continue
			var tcols: Array = []
			for deg in _tilts:
				tcols.append({"label": "%+d°" % int(deg), "items": [], "tilt": deg})
			for deg in _tilts:
				tcols.append({"label": "%+d° outfit" % int(deg), "items": CONTACT_OUTFITS[0], "tilt": deg})
			for deg in _tilts:
				tcols.append({"label": "%+d° outfit 2" % int(deg), "items": CONTACT_OUTFITS[1], "tilt": deg})
			var trows: Array = []
			for lv in _levels:
				trows.append({"label": "Lv%d" % lv, "pet": pet, "lv": lv})
			await _sheet("%s_tilt" % pet, trows, tcols)
	quit(0)


func _contact() -> void:
	var cols: Array = [{"label": "(none)", "items": []}]
	for o in CONTACT_OUTFITS:
		var names := PackedStringArray()
		for id in o:
			if id != "":
				names.append(String(id).trim_prefix("hat_").trim_prefix("face_").trim_prefix("neck_").trim_prefix("skin_"))
		cols.append({"label": " + ".join(names), "items": o})
	for deg in CONTACT_TILTS:
		cols.append({"label": "head tilt %+d° (seam)" % int(deg), "items": [], "tilt": deg})
	for deg in CONTACT_TILTS:
		cols.append({"label": "tilt %+d° + party set" % int(deg), "items": CONTACT_OUTFITS[0], "tilt": deg})
	var rows: Array = []
	for pet in _pets:
		for lv in [1, 4]:
			rows.append({"label": "%s\nLv%d" % [pet, lv], "pet": pet, "lv": lv})
	await _sheet("accessories_check", rows, cols)


func _dir_of(pet: String) -> String:
	return _cfg.hen_dir if pet == "hen" else "res://assets/sprites/characters/%s/" % pet


## 一張表：rows = [{label, pet, lv}]，cols = [{label, items: [id…], tilt?}]。
func _sheet(name: String, rows: Array, cols: Array) -> void:
	var size := Vector2(SIDE_W + CELL.x * cols.size(), LABEL_H + CELL.y * rows.size())
	var vp := SubViewport.new()
	vp.size = Vector2i(size)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = _bg
	bg.size = size
	vp.add_child(bg)
	for c in cols.size():
		_label(vp, String(cols[c].label), Vector2(SIDE_W + CELL.x * c, 2.0), CELL.x, 12)
		if c > 0:
			var line := ColorRect.new()
			line.color = Color(1, 1, 1, 0.25)
			line.position = Vector2(SIDE_W + CELL.x * c, 0.0)
			line.size = Vector2(1.0, size.y)
			vp.add_child(line)
	for r in rows.size():
		_label(vp, String(rows[r].label), Vector2(2.0, LABEL_H + CELL.y * r + CELL.y * 0.4), SIDE_W - 4.0, 14)
		var hl := ColorRect.new()
		hl.color = Color(1, 1, 1, 0.25)
		hl.position = Vector2(0.0, LABEL_H + CELL.y * r)
		hl.size = Vector2(size.x, 1.0)
		vp.add_child(hl)
		for c in cols.size():
			var holder := Node2D.new()
			holder.position = Vector2(SIDE_W + CELL.x * c, LABEL_H + CELL.y * r) + FEET
			holder.scale = Vector2.ONE * ZOOM
			vp.add_child(holder)
			var rig := HenRig.new()
			holder.add_child(rig)
			if not rig.setup(null, _dir_of(String(rows[r].pet)), Hen.CELL):
				push_error("rig 載不起來：%s" % rows[r].pet)
				continue
			rig.set_level(int(rows[r].lv))
			var ch_item: Dictionary = _prizes.get("char_" + String(rows[r].pet), {})
			for id in cols[c].items:
				if String(id) == "":
					continue
				if not HenLook.is_compatible(ch_item, String(id)):
					continue
				var it: Dictionary = _prizes[String(id)]
				var slot := String(it["type"])
				rig.set_accessory(slot, HenLook.accessory_texture(_cfg, slot, it), HenLook.placement_for(it, _cfg.accessory_dir))
			if cols[c].has("tilt"):
				rig._neck.rotation = deg_to_rad(float(cols[c].tilt))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var out := _out.path_join(name + ".png")
	img.save_png(out)
	print("[audit] %s（%d×%d）" % [out, img.get_width(), img.get_height()])
	vp.queue_free()
	await process_frame


func _label(vp: Node, text: String, at: Vector2, w: float, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.position = at
	l.size = Vector2(w, LABEL_H)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.clip_text = true
	vp.add_child(l)
