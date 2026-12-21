class_name ResetFeed
extends Node
## 免費重置券的清單（2026-11-23 David：到期日要自動、玩家什麼都不用做）：Anthropic 現在送哪些券、給哪些方案、幾點到期，
## 開源版：只讀 repo 根的 reset_offers.json（打包進 bundle），不從任何網站下載。
## 啟動先用上次下載存的（data_dir/reset_offers_cache.json），沒有就用遊戲裡附的那份（bundle 的 reset_offers.json）；
## 接著下載最新的，之後每 EVERY_SEC（± JITTER_SEC）一次。只是下載一個公開檔案：不帶任何帳號資料（零帳號風險，Daniel 11-22）。
## ETag 沒變伺服器回 304；下載失敗就繼續用手上那份。

signal offers_changed(offers: Array)   # parse 過的清單（見 parse）；內容有變才發

const URL := ""   # open-source edition: no download; only the bundled reset_offers.json is read
const EVERY_SEC := 6.0 * 3600.0
const JITTER_SEC := 1800.0
const RETRY_SEC := 600.0   # 下載失敗：10 分鐘後再試
const KINDS := ["full", "session", "weekly", "fable"]

var offers: Array = []
var _http: HTTPRequest
var _timer: Timer
var _cache_path := ""
var _etag := ""


## cache_path：下載的存哪（可寫）；bundled_path：遊戲裡附的那份（唯讀）。先發一次手上的，再去下載。
func start(cache_path: String, bundled_path: String) -> void:
	_cache_path = cache_path
	var cached = PyCompat.read_json(cache_path) if FileAccess.file_exists(cache_path) else null
	if cached is Dictionary and cached.get("doc") is Dictionary:
		_etag = String(cached.get("etag", ""))
		_use(parse(cached["doc"]), "上次下載的")
	elif FileAccess.file_exists(bundled_path):
		_use(parse(PyCompat.read_json(bundled_path)), "遊戲附的")
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	_http.request_completed.connect(_on_done)
	add_child(_http)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_fetch)
	add_child(_timer)
	_fetch()


func _fetch() -> void:
	if URL == "":
		return   # open-source edition: the feed is offline (nothing is requested)
	var headers := PackedStringArray(["User-Agent: TokenEater"])
	if _etag != "":
		headers.append("If-None-Match: " + _etag)
	if _http.request(URL, headers) != OK:
		_timer.start(RETRY_SEC)


func _on_done(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or (code != 200 and code != 304):
		print("[offers] 下載不到清單（HTTP %d，result %d）：先用手上的" % [code, result])
		_timer.start(RETRY_SEC)
		return
	_timer.start(EVERY_SEC + randf_range(-JITTER_SEC, JITTER_SEC))
	if code == 304:
		return
	var doc = JSON.parse_string(body.get_string_from_utf8())
	if not (doc is Dictionary):
		print("[offers] 清單不是 JSON：先用手上的")
		return
	for h in headers:
		if h.to_lower().begins_with("etag:"):
			_etag = h.substr(5).strip_edges()
	var f := FileAccess.open(_cache_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"etag": _etag, "doc": doc}, "  ", false))
		f.close()
	_use(parse(doc), "剛下載的")


func _use(list: Array, where: String) -> void:
	if list == offers:
		return
	offers = list
	print("[offers] %s清單：%d 檔" % [where, list.size()])
	offers_changed.emit(offers)


## reset_offers.json → [{id, kind, plans（小寫）, count, starts_at, ends_at（unix 秒）}]；壞掉的那筆跳過（id、ends_at 一定要有）。
static func parse(doc) -> Array:
	var out := []
	if not (doc is Dictionary) or not (doc.get("offers") is Array):
		return out
	for o in doc["offers"]:
		if not (o is Dictionary) or String(o.get("id", "")) == "":
			continue
		var end_us := PyCompat.parse_ts_us(o.get("ends_at"))
		if end_us < 0:
			continue
		var start_us := PyCompat.parse_ts_us(o.get("starts_at"))
		var plans := []
		if o.get("plans") is Array:
			for p in o["plans"]:
				plans.append(String(p).to_lower())
		var kind := String(o.get("kind", "full"))
		var n = o.get("count", 1)
		out.append({"id": String(o.id), "kind": kind if kind in KINDS else "full", "plans": plans,
			"count": maxi(int(n), 1) if (n is int or n is float) else 1,
			"starts_at": 0.0 if start_us < 0 else PyCompat.us_to_float(start_us), "ends_at": PyCompat.us_to_float(end_us)})
	return out
