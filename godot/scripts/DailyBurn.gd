extends RefCounted
## 今天吃掉多少 token（曬圖卡用，2026-12-04 上市計畫「病毒循環」）：每隻雞各記一本（agent = "claude" / "codex" / "grok"…；
## 之後一個帳號一隻雞也能用 "claude:<帳號>" 之類的 key），以本機日期（YYYY-MM-DD，同 GameState.hour_key 的時區）分天，只留最近 KEEP_DAYS 天。
## 數的是原始 token（input + output + cache 建立 + cache 讀取，不加權）：跟底欄計數（counter.weighted = false）、ccusage 同一把尺。
## 只算遊戲開著時吃到的（引擎開場只記基準、不補算以前的紀錄）。
## 存 daily_burn.json（遊戲資料夾；打包版照樣封條，SaveSeal）。Main 開遊戲時 open(路徑) 才會落地；沒 open（測試、回放、錄影）只記在記憶體。
## 寫檔最多每 SAVE_EVERY_SEC 秒一次（引擎忙的時候每 2 秒就有新紀錄），關遊戲時 Main 叫 flush()。
## 同一本也記今天最好的連吃（2026-12-04 David：「the combo number also has to be in the share card」）：ComboCounter 數到看得見的 ×N
## 就 note_combo，那天那隻取最大的；存在同一個檔、key 是 "combo:<agent>"（一樣分天、留 KEEP_DAYS 天、封條）。
## 不註冊 class_name：用的地方 preload（新檔不用等 --import 重建全域類別快取）。

const KEEP_DAYS := 14
const SAVE_EVERY_SEC := 30.0
const COMBO := "combo:"   # 連吃那本的 key 前綴（"combo:claude"）

static var _path := ""
static var _books := {}            # agent -> {"YYYY-MM-DD": token 數}
static var _dirty := false
static var _saved_msec := -1000000


## 開遊戲時叫：讀上次存的（壞了、封條不對就從零開始），之後 add 的會寫回這個檔。path 空 = 只記在記憶體。
static func open(path: String) -> void:
	_path = path
	_books = {}
	_dirty = false
	_saved_msec = -1000000
	if path == "" or not FileAccess.file_exists(path):
		return
	var raw = SaveSeal.unwrap(PyCompat.read_json(path), path)
	if not raw is Dictionary:
		return
	for agent in raw:
		var src = raw[agent]
		if not src is Dictionary:
			continue
		var book := {}
		for day in src:
			var v = src[day]
			if (v is float or v is int) and _is_day(String(day)) and v >= 0:
				book[String(day)] = int(v)
		_books[String(agent)] = book


## 吃到 tokens 個 token（ts = 紀錄的 unix 秒；不給 = 現在）：記到那天那本。
static func add(agent: String, tokens: int, ts := -1.0) -> void:
	if tokens <= 0 or agent == "":
		return
	var day := day_key(ts if ts >= 0.0 else Time.get_unix_time_from_system())
	var book: Dictionary = _books.get(agent, {})
	book[day] = int(book.get(day, 0)) + tokens
	_prune(book)
	_books[agent] = book
	_dirty = true
	if Time.get_ticks_msec() - _saved_msec >= int(SAVE_EVERY_SEC * 1000.0):
		flush()


## 這隻雞今天（本機日期）吃了幾個 token。
static func today(agent: String) -> int:
	return on_day(agent, day_key(Time.get_unix_time_from_system()))


static func on_day(agent: String, day: String) -> int:
	return int((_books.get(agent, {}) as Dictionary).get(day, 0))


## 連吃數到 ×n（ComboCounter 每口叫）：比那天記的大才記（一趟 Claude 任務一個連吃，取今天最好的那趟）。
static func note_combo(agent: String, n: int, ts := -1.0) -> void:
	if n <= 0 or agent == "":
		return
	var day := day_key(ts if ts >= 0.0 else Time.get_unix_time_from_system())
	var book: Dictionary = _books.get(COMBO + agent, {})
	if n <= int(book.get(day, 0)):
		return
	book[day] = n
	_prune(book)
	_books[COMBO + agent] = book
	_dirty = true
	if Time.get_ticks_msec() - _saved_msec >= int(SAVE_EVERY_SEC * 1000.0):
		flush()


## 這隻雞今天最好的連吃（0 = 今天還沒有）。
static func best_combo(agent: String) -> int:
	return on_day(COMBO + agent, day_key(Time.get_unix_time_from_system()))


## 有沒寫的就寫檔（關遊戲時叫；沒 open 過就什麼都不做）。
static func flush() -> void:
	if not _dirty or _path == "":
		return
	_saved_msec = Time.get_ticks_msec()
	if PyCompat.write_json_atomic(_path, SaveSeal.wrap(_books)):
		_dirty = false


## unix 秒 → 本機日期 "YYYY-MM-DD"。
static func day_key(ts: float) -> String:
	return GameState.hour_key(ts).substr(0, 10)


## 只留最近 KEEP_DAYS 天（日期字串照字典序就是時間序）。
static func _prune(book: Dictionary) -> void:
	if book.size() <= KEEP_DAYS:
		return
	var days := book.keys()
	days.sort()
	for i in days.size() - KEEP_DAYS:
		book.erase(days[i])


static func _is_day(s: String) -> bool:
	return s.length() == 10 and s[4] == "-" and s[7] == "-" and s.replace("-", "").is_valid_int()
