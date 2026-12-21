class_name AutoContinue
extends Node
## Open-source edition (v0.3.1): only job 1 below (the hen naps on a usage limit and wakes at the reset). Jobs 2 and 3
## (auto-continue) are removed: ~/.claude/settings.json is never written, ~/.claude-auto-retry is never read, Claude
## is never reopened (_can_reopen() is always false; ClaudeSettings.gd / AutoRetryMac.gd are not in this repo).
## 額度用完時的母雞與「自動繼續 Claude」（2026-11-16 Daniel：雞雞能不能套用 claude-auto-retry、額度重置後自動開始）。
## 三件事。第 1 件人人都有；2、3 要玩家在設定頁打開「自動繼續 Claude」、在同意畫面按「允許」（AppConfig.auto_continue）：
##   1. 額度用完 → nap_changed(true)：Main 讓雞睡覺、上方寫重置時間（有鬧鐘圖就擺鬧鐘）；重置 → nap_changed(false)：鬧鐘響、雞醒來
##      （消風照舊由 session % 下降演）。額度用完 = 官方 session % ≥ 100、全模型 weekly ≥ 100（SessionUsage），
##      或 macOS 上 claude-auto-retry 的狀態檔說它在等（status = waiting）。
##   2. Claude Code 自己的 autoContinueAtUsageLimit 被玩家關過（false）就打開（ClaudeSettings.gd；Main 在玩家同意時做，不在這裡）。
##   3. 只有 Windows：重開被打斷、視窗又關掉的 Claude。額度用完那一刻還開著、BUSY_WINDOW_SEC 內忙過的 interactive session
##      記下來（存 auto_continue.json，遊戲重開不會忘）；重置後等 GRACE_SEC（讓 Claude Code 內建的自動繼續先接），
##      那時視窗已經關了、重置之後紀錄也沒人寫過的，開終端機 `claude --resume <id> "<PROMPT>"` 在原本的資料夾接著做。
##      每個 session 只重開一次、一趟最多 MAX_REOPEN 個、超過 EPISODE_MAX_SEC 就作廢。還開著的不管（Claude Code 自己會接；
##      VS Code 擴充沒有自動繼續，玩家自己打）。重開的 Claude 照舊會問工具權限，不開 bypass。
## macOS 不做 3：claude-auto-retry（AutoRetryMac.gd 安裝）讓終端機裡的 claude 跑在 tmux 裡，關了視窗 tmux 還在，它自己會打 continue。
## --fake-limit=N：開遊戲 FAKE_DELAY_SEC 秒後假裝用完、再 N 秒重置（不看 API；重置後只等 FAKE_GRACE_SEC；不讀寫 auto_continue.json）；
## --reopen-dry-run：只印要跑的指令。

signal nap_changed(on: bool, until: float, gave_up: bool)   # until = 重置的 unix 秒（0 = 不知道）；gave_up = claude-auto-retry 放棄了
signal note(text: String)   # 設定頁「自動繼續 Claude」那排的小字（重開了幾個、找不到 claude）

const TICK_SEC := 2.0
const GRACE_SEC := 180.0          # 重置後先等 Claude Code 內建的自動繼續（它說「重置後不久」）
const BUSY_WINDOW_SEC := 600.0    # 額度用完前這麼久內忙過的才算「被打斷」
const MAX_REOPEN := 3
const EPISODE_MAX_SEC := 86400.0  # 一趟額度超過一天就作廢（weekly 要等好幾天：那時再開不像「接著做」）
const RETRY_POLL_SEC := 5.0
const RETRY_STALE_SEC := 300.0    # claude-auto-retry 每 5 秒寫一次狀態檔；它自己也把 300 秒沒更新的當死掉
const FAKE_DELAY_SEC := 10.0      # --fake-limit：開遊戲後多久「用完」（先讓 ClaudeStatus 看到誰在忙）
const FAKE_GRACE_SEC := 15.0      # --fake-limit 時重置後只等這麼久（測重開不用等 3 分鐘）
const STATE_FILE := "auto_continue.json"
const PROMPT := "Your usage limit has reset. Continue the task you were working on."
const BAD_PATH_CHARS := "\"&|<>^%;!`\r\n\t"   # cmd.exe / wt.exe 會另外解讀的字：資料夾名字有這些就不重開（不冒險）

var cfg: AppConfig
var claude: ClaudeStatus     # null（tail 模式、回放）= 不記誰在忙、不重開
var data_dir := ""
var retry_dir := ""          # ~/.claude-auto-retry/status（只有 macOS / Linux 才看）

var _session_pct := -1.0     # -1 = 還沒讀到
var _session_until := 0.0
var _weekly_pct := -1.0
var _weekly_until := 0.0
var _retry := {"waiting": false, "until": 0.0, "gave_up": false}
var _fake_from := -1.0
var _fake_until := -1.0
var _limited := false
var _until := 0.0
var _gave_up := false
var _busy := {}              # sid -> 最後一次看到 busy 的 unix 秒
var _episode := {}           # {started, until, sessions: [{sid, cwd, entry}], reset_at（0 = 還沒重置）, reopened: [sid], done}
var _retry_acc := 0.0


func setup(c: AppConfig, cs: ClaudeStatus, data: String) -> void:
	cfg = c
	claude = cs
	data_dir = data
	retry_dir = ""   # open-source edition: no claude-auto-retry, ~/.claude-auto-retry is never read
	if cfg.fake_limit_sec > 0.0:   # 假的那趟只放記憶體：不讀也不寫 auto_continue.json（不跟真的混在一起）
		_fake_from = _now() + FAKE_DELAY_SEC
		_fake_until = _fake_from + cfg.fake_limit_sec
		print("[auto] --fake-limit：%.0f 秒後假裝額度用完，再 %.0f 秒重置" % [FAKE_DELAY_SEC, cfg.fake_limit_sec])
	else:
		_load()


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = TICK_SEC
	t.timeout.connect(_tick)
	add_child(t)
	t.start()


static func _now() -> float:
	return Time.get_unix_time_from_system()


func is_limited() -> bool:
	return _limited


func until() -> float:
	return _until


func gave_up() -> bool:
	return _gave_up


## SessionUsage.updated（Main 接在自己的 _on_session_usage 前面：重置那一筆先叫醒雞，再演消風）。
func on_session(pct: float, resets_at: float) -> void:
	_session_pct = pct
	_session_until = resets_at
	_evaluate(_now())


func on_weekly(key: String, pct: float, resets_at: float) -> void:
	if key != SessionUsage.WEEKLY_ALL:
		return   # Fable weekly 只管那個模型：換模型就能繼續，不算用完
	_weekly_pct = pct
	_weekly_until = resets_at
	_evaluate(_now())


func _tick() -> void:
	var now := _now()
	_track_busy(now)
	_retry_acc += TICK_SEC
	if retry_dir != "" and _retry_acc >= RETRY_POLL_SEC:
		_retry_acc = 0.0
		_retry = read_retry_dir(retry_dir, now)
	_evaluate(now)
	_check_episode(now)


func _evaluate(now: float) -> void:
	var st := limit_state({"session_pct": _session_pct, "session_until": _session_until, "weekly_pct": _weekly_pct,
		"weekly_until": _weekly_until, "retry": _retry, "fake_from": _fake_from, "fake_until": _fake_until}, now)
	_apply_limit(bool(st[0]), float(st[1]), bool(st[2]), now)


## 現在算不算額度用完：[用完了沒, 重置的 unix 秒（0 = 不知道）, claude-auto-retry 放棄了沒]。
## 有 --fake-limit 就只看它；不然 session、全模型 weekly、claude-auto-retry 任一個說用完就是用完，重置時間取最晚的那個。
static func limit_state(inp: Dictionary, now: float) -> Array:
	var fake_from := float(inp.get("fake_from", -1.0))
	if fake_from >= 0.0:
		var fake_until := float(inp.get("fake_until", -1.0))
		return [now >= fake_from and now < fake_until, fake_until, false]
	var lim := false
	var until := 0.0
	if float(inp.get("session_pct", -1.0)) >= 100.0:
		lim = true
		until = maxf(until, float(inp.get("session_until", 0.0)))
	if float(inp.get("weekly_pct", -1.0)) >= 100.0:
		lim = true
		until = maxf(until, float(inp.get("weekly_until", 0.0)))
	var retry: Dictionary = inp.get("retry", {})
	if retry.get("waiting", false) == true:
		lim = true
		until = maxf(until, float(retry.get("until", 0.0)))
	return [lim, until, lim and retry.get("gave_up", false) == true]


func _apply_limit(lim: bool, until: float, gave_up: bool, now: float) -> void:
	if lim == _limited and is_equal_approx(until, _until) and gave_up == _gave_up:
		return
	var started := lim and not _limited
	var ended := _limited and not lim
	_limited = lim
	_until = until
	_gave_up = gave_up
	if started:
		_start_episode(now, until)
	elif lim and not _episode.is_empty():
		_episode["until"] = until
		_save()
	if ended and not _episode.is_empty() and float(_episode.get("reset_at", 0.0)) <= 0.0:
		_episode["reset_at"] = now
		_save()
		print("[auto] 額度重置了：%.0f 秒後看被打斷的 Claude 有沒有人接" % (FAKE_GRACE_SEC if _fake_from >= 0.0 else GRACE_SEC))
	nap_changed.emit(lim, until, gave_up)


func _start_episode(now: float, until: float) -> void:
	if not _episode.is_empty() and not bool(_episode.get("done", false)):
		# 同一趟：遊戲在等額度時重開（從檔案讀回來的），或剛重置還在等 GRACE 又用完（例如接著 weekly 也滿了）
		_episode["reset_at"] = 0.0
		_episode["until"] = until
		_save()
		return
	var live: Array = claude.sessions() if claude != null else []
	var picked := interrupted(live, _busy, now)
	if cfg != null and cfg.reopen_only != "":   # 測試用：只留那個 session／那個資料夾裡的
		var only := cfg.reopen_only
		picked = picked.filter(func(s: Dictionary) -> bool:
			return String(s.sid).to_lower() == only.to_lower() if is_uuid(only) else in_dir(String(s.cwd), only))
	_episode = {"started": now, "until": until, "sessions": picked, "reset_at": 0.0, "reopened": [], "done": false}
	_save()
	print("[auto] 額度用完（重置 %s）：被打斷的 Claude %d 個" % [
		Time.get_datetime_string_from_unix_time(int(until), true) if until > 0.0 else "?", (_episode.sessions as Array).size()])


## 額度用完那一刻被打斷的：還開著（狀態檔在）、interactive（-p、背景的不算）、正在忙或 BUSY_WINDOW_SEC 內忙過、
## sessionId 像 UUID、資料夾名字安全。[{sid, cwd, entry}]
static func interrupted(live: Array, busy: Dictionary, now: float) -> Array:
	var out: Array = []
	var seen := {}
	for s: Dictionary in live:
		var sid := String(s.get("sid", ""))
		var kind := String(s.get("kind", ""))
		if seen.has(sid) or not is_uuid(sid) or (kind != "" and kind != "interactive"):
			continue
		var was_busy := String(s.get("status", "")) == "busy" or (busy.has(sid) and now - float(busy[sid]) <= BUSY_WINDOW_SEC)
		var cwd := String(s.get("cwd", ""))
		if not was_busy or not safe_dir(cwd, false):
			continue
		seen[sid] = true
		out.append({"sid": sid, "cwd": cwd, "entry": String(s.get("entry", ""))})
	return out


func _track_busy(now: float) -> void:
	if claude == null:
		return
	for s: Dictionary in claude.sessions():
		if String(s.get("status", "")) == "busy":
			_busy[String(s.get("sid", ""))] = now
	for sid in _busy.keys():
		if now - float(_busy[sid]) > BUSY_WINDOW_SEC * 2.0:
			_busy.erase(sid)


func _check_episode(now: float) -> void:
	if _episode.is_empty():
		return
	if now - float(_episode.get("started", now)) > EPISODE_MAX_SEC:
		print("[auto] 這趟額度超過 24 小時，作廢")
		_episode = {}
		_save()
		return
	if bool(_episode.get("done", false)) or _limited:
		return
	if float(_episode.get("reset_at", 0.0)) <= 0.0:
		if _session_pct < 0.0 and _fake_from < 0.0:
			return   # 還沒讀到 %：不知道重置了沒
		_episode["reset_at"] = now   # 遊戲關著的時候重置了（重開遊戲讀到的 % 已經不滿）
		_save()
		return
	if now < float(_episode.reset_at) + (FAKE_GRACE_SEC if _fake_from >= 0.0 else GRACE_SEC):
		return
	_episode["done"] = true
	if _can_reopen():
		_reopen_now()
	_save()


func _can_reopen() -> bool:
	return false   # open-source edition: auto-continue is removed; Claude is never reopened


func _reopen_now() -> void:
	var live: Array = []
	for s: Dictionary in claude.sessions():
		live.append(String(s.get("sid", "")))
	var writes := {}
	for s: Dictionary in _episode.get("sessions", []):
		writes[String(s.sid)] = claude.last_write_sec(String(s.sid))
	var picks := pick_reopen(_episode, live, writes)
	if picks.is_empty():
		print("[auto] 重置了：被打斷的 Claude 都還開著（或有人接手了），不用重開")
		return
	var exe := find_claude()
	if exe == "":
		print("[auto] 找不到 claude 指令（PATH、~/.local/bin、npm、VS Code 擴充都沒有）：沒辦法重開")
		note.emit(Lang.t("找不到 claude 指令，沒辦法重開 Claude"))
		return
	var wt := _where("wt", "wt.exe")
	var n := 0
	for s: Dictionary in picks:
		var cwd := String(s.cwd)
		(_episode.reopened as Array).append(String(s.sid))
		if not safe_dir(cwd, true):
			print("[auto] %s 的資料夾不見了或名字不安全，不重開：%s" % [s.sid, cwd])
			continue
		var cmd := launch_command(exe, cwd, String(s.sid), wt)
		if cfg.reopen_dry_run:
			print("[auto] (dry run) %s %s" % [cmd[0], " ".join(PackedStringArray(cmd[1]))])
			n += 1
			continue
		var pid := OS.create_process(String(cmd[0]), PackedStringArray(cmd[1]))
		print("[auto] 重開 Claude（%s）在 %s → pid %d" % [s.sid, cwd, pid])
		if pid > 0:
			n += 1
	if n > 0:
		note.emit(Lang.t("額度重置了：重開了 %d 個 Claude") % n)


## 要重開哪些：還開著的跳過（Claude Code 自己會接）、已經重開過的跳過、重置之後紀錄有人寫過的跳過（玩家自己 resume 了）；
## 連同已經重開過的最多 MAX_REOPEN 個。live_sids = 現在還活著的 sessionId；last_write = sid -> 紀錄檔最後寫入的 unix 秒（-1 = 沒有）。
static func pick_reopen(ep: Dictionary, live_sids: Array, last_write: Dictionary) -> Array:
	var out: Array = []
	var done: Array = ep.get("reopened", [])
	var reset_at := float(ep.get("reset_at", 0.0))
	for s: Dictionary in ep.get("sessions", []):
		if out.size() + done.size() >= MAX_REOPEN:
			break
		var sid := String(s.get("sid", ""))
		if sid in done or sid in live_sids:
			continue
		if float(last_write.get(sid, -1.0)) > reset_at:
			continue
		out.append(s)
	return out


## 終端機指令：[程式, 參數陣列]。有 Windows Terminal 就 `wt.exe -d <cwd> <claude> --resume <sid> "<PROMPT>"`，
## 沒有就 `cmd.exe /c start "<標題>" /D <cwd> <claude> ...`（開一個新的主控台視窗）。npm 裝的 claude.cmd 要經 cmd.exe /c。
## 參數一個一個交給 OS.create_process（Godot 會幫有空白、特殊字元的加引號）；cwd 先過 safe_dir，sid 先過 is_uuid。
static func launch_command(exe: String, cwd: String, sid: String, wt: String) -> Array:
	var run: Array = [exe, "--resume", sid, PROMPT]
	if exe.to_lower().ends_with(".cmd"):
		run = ["cmd.exe", "/c"] + run
	if wt != "":
		return [wt, ["-d", cwd] + run]
	return ["cmd.exe", ["/c", "start", "Claude (Token Eater)", "/D", cwd] + run]


## 找 claude：PATH（where.exe）、原生安裝的 ~/.local/bin、npm 全域、VS Code／Cursor 擴充附的（取最新版）。只認 .exe / .cmd。
static func find_claude() -> String:
	var cands: Array = []
	var out: Array = []
	if OS.execute("where.exe", ["claude"], out, false) == 0 and not out.is_empty():
		for line in String(out[0]).split("\n", false):
			cands.append(line.strip_edges())
	var home := OS.get_environment("USERPROFILE")
	var appdata := OS.get_environment("APPDATA")
	if home != "":
		cands.append(home.path_join(".local").path_join("bin").path_join("claude.exe"))
	if appdata != "":
		cands.append(appdata.path_join("npm").path_join("claude.cmd"))
	if home != "":
		for root in [".vscode", ".vscode-insiders", ".cursor"]:
			var ext := home.path_join(root).path_join("extensions")
			var names := DirAccess.get_directories_at(ext) if DirAccess.dir_exists_absolute(ext) else PackedStringArray()
			var best := newest_extension(names)
			if best != "":
				cands.append(ext.path_join(best).path_join("resources").path_join("native-binary").path_join("claude.exe"))
	return pick_claude(cands, func(p: String) -> bool: return FileAccess.file_exists(p))


## 候選裡第一個存在的 .exe / .cmd（where.exe 也會列出 npm 那個沒副檔名的 sh 腳本：不能直接跑）；路徑換成反斜線。
static func pick_claude(cands: Array, exists: Callable) -> String:
	for c in cands:
		var p := String(c).strip_edges()
		var low := p.to_lower()
		if (low.ends_with(".exe") or low.ends_with(".cmd")) and exists.call(p):
			return p.replace("/", "\\")
	return ""


## VS Code 擴充資料夾（anthropic.claude-code-2.1.325-win32-x64）裡版本最新的那個；沒有回 ""。
static func newest_extension(names: PackedStringArray) -> String:
	var re := RegEx.create_from_string("^anthropic\\.claude-code-(\\d+)\\.(\\d+)\\.(\\d+)")
	var best := ""
	var best_v := [-1, -1, -1]
	for n in names:
		var m := re.search(n)
		if m == null:
			continue
		var v := [int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3))]
		if v[0] > best_v[0] or (v[0] == best_v[0] and (v[1] > best_v[1] or (v[1] == best_v[1] and v[2] > best_v[2]))):
			best = n
			best_v = v
	return best


static func _where(name: String, want: String) -> String:
	var out: Array = []
	if OS.execute("where.exe", [name], out, false) != 0 or out.is_empty():
		return ""
	for line in String(out[0]).split("\n", false):
		var p := line.strip_edges()
		if p.to_lower().ends_with(want):
			return p
	return ""


## 星期（週日開頭，跟 Time 的 weekday 一樣）；沒列的語言用中文那排。每排是那個語言自己的字，不走翻譯表（check_i18n 看「各語言原文」略過）。
const WEEKDAYS := {
	"en": ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
	"zh": ["週日", "週一", "週二", "週三", "週四", "週五", "週六"],   # 各語言原文
	"ja": ["日曜", "月曜", "火曜", "水曜", "木曜", "金曜", "土曜"],   # 各語言原文
	"ko": ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"],
}


## 重置時間給提示用（本地時間）：英文「3:45 PM」、中文／日文／韓文「15:45」；超過 20 小時（weekly）前面加星期。unix <= 0 回 ""。
static func clock_text(unix: float, now: float, lang: String) -> String:
	if unix <= 0.0:
		return ""
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))   # 分鐘
	var d := Time.get_datetime_dict_from_unix_time(int(unix) + bias * 60)
	var h := int(d.hour)
	var t := "%d:%02d %s" % [(h + 11) % 12 + 1, int(d.minute), "AM" if h < 12 else "PM"] if lang == "en" else "%d:%02d" % [h, int(d.minute)]
	if unix - now > 20.0 * 3600.0:
		var days: Array = WEEKDAYS.get(lang, WEEKDAYS["zh"])
		t = "%s %s" % [days[int(d.weekday)], t]
	return t


## path 是不是 dir 本身或在它底下（不分大小寫、斜線方向）。
static func in_dir(path: String, dir: String) -> bool:
	var p := path.replace("\\", "/").to_lower().trim_suffix("/") + "/"
	var d := dir.replace("\\", "/").to_lower().trim_suffix("/") + "/"
	return p.begins_with(d)


static func is_uuid(s: String) -> bool:
	return RegEx.create_from_string("^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$").search(s) != null


## 能不能在這個資料夾開終端機：絕對路徑、沒有 cmd／wt 會另外解讀的字；must_exist 再看資料夾還在不在。
static func safe_dir(path: String, must_exist: bool) -> bool:
	if path == "" or not path.is_absolute_path():
		return false
	for ch in BAD_PATH_CHARS:
		if path.contains(ch):
			return false
	return not must_exist or DirAccess.dir_exists_absolute(path)


## claude-auto-retry 的狀態檔（每個 tmux pane 一個 <socket>_<pane>.json，monitor 每 5 秒寫）：讀資料夾裡全部的 .json。
static func read_retry_dir(dir: String, now: float) -> Dictionary:
	var items: Array = []
	if DirAccess.dir_exists_absolute(dir):
		for n in DirAccess.get_files_at(dir):
			if n.ends_with(".json"):
				var text := FileAccess.get_file_as_string(dir.path_join(n))
				var json := JSON.new()
				if text.length() < 16384 and json.parse(text) == OK:
					items.append(json.data)
	return parse_retry(items, now)


## {waiting: 有 pane 在等額度重置, until: 最晚的 waitUntil（unix 秒）, gave_up: 有 pane 放棄了}；超過 RETRY_STALE_SEC 沒更新的不算。
static func parse_retry(items: Array, now: float) -> Dictionary:
	var r := {"waiting": false, "until": 0.0, "gave_up": false}
	for d in items:
		if not (d is Dictionary):
			continue
		var upd: Variant = d.get("updatedAt")
		if not (upd is int or upd is float) or now - float(upd) > RETRY_STALE_SEC:
			continue
		var st: Variant = d.get("status")
		var wu: Variant = d.get("waitUntil")
		if st is String and st == "waiting" and (wu is int or wu is float) and float(wu) > 0.0:
			r.waiting = true
			r.until = maxf(float(r.until), float(wu))
		if d.get("gaveUp") is bool and d.gaveUp:
			r.gave_up = true
	return r


func _state_path() -> String:
	return data_dir.path_join(STATE_FILE)


func _save() -> void:
	if data_dir == "" or _fake_from >= 0.0:
		return
	if _episode.is_empty():
		if FileAccess.file_exists(_state_path()):
			DirAccess.remove_absolute(_state_path())
		return
	PyCompat.write_json_atomic(_state_path(), _episode)


func _load() -> void:
	if data_dir == "" or not FileAccess.file_exists(_state_path()):
		return
	var d: Variant = PyCompat.read_json(_state_path())
	if not (d is Dictionary) or not (d.get("sessions") is Array) or _now() - float(d.get("started", 0.0)) > EPISODE_MAX_SEC:
		return
	if not (d.get("reopened") is Array):
		d["reopened"] = []
	_episode = d
	print("[auto] 接著上次的額度那一趟（被打斷的 Claude %d 個）" % (d.sessions as Array).size())
