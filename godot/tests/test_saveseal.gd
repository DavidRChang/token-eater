extends SceneTree
## 存檔封條（SaveSeal，2026-11-18）與打包版命令列白名單 headless 測試：全部在暫存目錄，不碰玩家存檔。
##   godot --headless --path godot -s res://tests/test_saveseal.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_saveseal")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	var key := PackedByteArray()
	for i in 32:
		key.append((i * 37 + 11) % 256)
	SaveSeal.use_test_key(key)
	_test_state(tmp)
	_test_inventory(tmp)
	_test_egg_books(tmp)
	_test_player_args()
	SaveSeal.use_test_key(PackedByteArray())
	_test_dev_plain(tmp)
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## [1] state.json：封好的讀得回來；data 被改 → 退回 .bak；兩個都壞 → 從零開始、原檔留 .rejected；沒封條的舊檔不收。
func _test_state(tmp: String) -> void:
	var p := tmp.path_join("state.json")
	var s := GameState.new(p)
	s.eggs_total = 3
	s.egg_timer_sec = 120.5
	s.save()
	var raw = JSON.parse_string(_text(p))
	_check(raw is Dictionary and raw.has("data") and raw.has("seal") and not raw.has("eggs_total"), "存成 data＋seal，外層看不到欄位")
	var back := GameState.new(p)
	back.load()
	_check(back.eggs_total == 3 and is_equal_approx(back.egg_timer_sec, 120.5), "封好的讀得回來（3 顆、120.5 秒）")

	s.eggs_total = 4
	s.save()   # 現在 state.json = 4 顆，.bak = 3 顆
	_write(p, _text(p).replace("eggs_total\\\":4", "eggs_total\\\":40"))
	_check(_text(p).contains("eggs_total\\\":40"), "（測試前提）用記事本把 4 改成 40")
	back = GameState.new(p)
	back.load()
	_check(back.eggs_total == 3, "改過的不收、退回 .bak（3 顆，不是 40）（%d）" % back.eggs_total)
	_check(FileAccess.file_exists(p + ".rejected"), "改過的原檔另存 .rejected")

	_write(p + ".bak", "{\"eggs_total\": 99, \"eggs_pending\": 1}")
	_write(p, "{\"eggs_total\": 99, \"eggs_pending\": 1}")
	back = GameState.new(p)
	back.load()
	_check(back.eggs_total == 0 and not back.egg_pending, "沒封條的（舊版／手寫）都不收：從零開始（%d）" % back.eggs_total)


## [2] inventory.json：同上；改數量、換掉封條都不行。
func _test_inventory(tmp: String) -> void:
	var p := tmp.path_join("inventory.json")
	var inv := Inventory.new(p)
	inv.items = {"crown": 1}
	inv.eggs_opened = 1
	inv.save()
	var back := Inventory.new(p)
	back.load()
	_check(back.count_of("crown") == 1 and back.eggs_opened == 1, "封好的收藏讀得回來")
	if FileAccess.file_exists(p + ".bak"):
		DirAccess.remove_absolute(p + ".bak")
	var raw: Dictionary = JSON.parse_string(_text(p))
	raw["data"] = String(raw["data"]).replace("\"crown\":1", "\"crown\":5,\"samurai\":1")
	_write(p, JSON.stringify(raw))
	back = Inventory.new(p)
	back.load()
	_check(back.items.is_empty(), "改了數量、加了物品 → 不收（%s）" % str(back.items))
	raw["seal"] = "0".repeat(64)
	_write(p, JSON.stringify(raw))
	back = Inventory.new(p)
	back.load()
	_check(back.items.is_empty(), "自己亂填封條也不收")


## [3] 拼裝存檔：舊 state（窩裡還有蛋）＋新 inventory（那顆開過了）→ 窩裡那顆不算；正常的不動。
func _test_egg_books(tmp: String) -> void:
	var eng := TokenEngine.new()
	eng.state = GameState.new(tmp.path_join("books_state.json"))
	eng.inventory = Inventory.new("")
	eng.state.eggs_total = 5
	eng.state.egg_pending = true
	eng.inventory.eggs_opened = 4
	eng._check_egg_books()
	_check(eng.state.egg_pending and eng.state.eggs_total == 5, "正常：開過 4＋窩裡 1 = 生過 5，不動")
	eng.inventory.eggs_opened = 5
	eng._check_egg_books()
	_check(not eng.state.egg_pending and eng.state.eggs_total == 5, "拼裝：開過 5＋窩裡 1 > 5 → 窩裡那顆收掉")
	eng.inventory.eggs_opened = 7
	eng._check_egg_books()
	_check(eng.state.eggs_total == 7, "開過的比生過的多 → 生蛋數補齊（%d）" % eng.state.eggs_total)
	eng.free()


## [4] 打包版命令列白名單：只有 --lang= / --mute / --open-panel。
func _test_player_args() -> void:
	for a in ["--lang=en", "--mute", "--open-panel"]:
		_check(AppConfig._player_arg(a), "打包版認得 %s" % a)
	for a in ["--events=x.jsonl", "--character=dino", "--reset", "--juice=a:b", "--fake-limit=5", "--replay=x", "--hud", "--lang", "--muted"]:
		_check(not AppConfig._player_arg(a), "打包版不理 %s" % a)


## [5] 開發版（沒有金鑰）：照舊寫明文、明文讀得回來。
func _test_dev_plain(tmp: String) -> void:
	var p := tmp.path_join("dev_state.json")
	var s := GameState.new(p)
	s.eggs_total = 2
	s.save()
	var raw = JSON.parse_string(_text(p))
	_check(raw is Dictionary and int(raw.get("eggs_total", -1)) == 2, "開發版存明文（看得到 eggs_total）")
	var back := GameState.new(p)
	back.load()
	_check(back.eggs_total == 2, "開發版明文讀得回來")
