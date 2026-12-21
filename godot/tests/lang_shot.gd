extends SceneTree
## 英文（或中文、日文、韓文）介面的合成視窗截圖：Steam 截圖工具開不到合成視窗，這支單獨開一個，放幾件物品進合成格，存 PNG 後結束。
##   godot --path godot -s res://tests/lang_shot.gd -- --lang=en --out=C:/tmp/craft_en.png [--items=hat_party,face_shades]
## 不讀寫 state / inventory；需要真的視窗（不能 --headless）。

var _win: CraftWindow
var _out := ""
var _frames := 0


func _initialize() -> void:
	var lang := "en"
	var ids := ["hat_party", "face_shades", "neck_bow", "hat_chef", "face_headphones", "hat_tinfoil", "face_glasses"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.trim_prefix("--lang=")
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--items="):
			ids = Array(a.trim_prefix("--items=").split(",", false))
	Lang.apply(lang)
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var pot: Array = []
	for id in ids:
		if prizes.by_id.has(id):
			pot.append(id)   # 合成格存 id（Dashboard._pot 也是）
	_win = CraftWindow.new()
	root.add_child(_win)
	_win.refresh(pot, prizes, PrizeTable.ACCESSORY_DIR, "")
	_win.show()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 20:
		var img := _win.get_texture().get_image()
		img.save_png(_out if _out != "" else "user://craft_shot.png")
		print("[lang_shot] saved %s" % _out)
		return true
	return false
