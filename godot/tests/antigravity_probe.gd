extends SceneTree
## 看 AntigravityUsage 讀到什麼（開發用，同 grok_probe.gd）：印找到幾個對話、狀態、硬幣的變化、問到的 5 小時／每週 %。只讀、不寫任何檔，不印對話內容、不印 hub 的 token。
##   godot --headless --path godot -s res://tests/antigravity_probe.gd -- [--antigravity-dir=<資料夾>] [--sec=40]
## 配 python tools/fake_antigravity.py 一起跑；不給 --antigravity-dir 就看真的 ~/.gemini/antigravity（或 ANTIGRAVITY_HOME）。

var _u: AntigravityUsage
var _t0 := 0.0
var _sec := 40.0
var _total := 0
var _replies := 0


func _init() -> void:
	var dir := AntigravityUsage.default_home()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--antigravity-dir="):
			dir = a.trim_prefix("--antigravity-dir=")
		elif a.begins_with("--sec="):
			_sec = float(a.trim_prefix("--sec="))
	_t0 = Time.get_unix_time_from_system()
	print("[probe] %s  detected=%s" % [dir, AntigravityUsage.detected(dir)])
	_u = AntigravityUsage.new()
	_u.tokens.connect(func(n: int) -> void:
		_total += n
		_say("tokens %d  (total %d since start)" % [n, _total]))
	_u.reply.connect(func() -> void:
		_replies += 1
		_say("reply #%d" % _replies))
	_u.state_changed.connect(func(s: String) -> void: _say("state %s" % s))
	_u.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: _say("limits short=%s long=%s reached=%s" % [str(s), str(l), r]))
	root.add_child(_u)
	_u.start(dir)
	_summary()
	create_timer(_sec).timeout.connect(func() -> void:
		_summary()
		quit(0))


## 每個對話：id 前 8 碼、讀到哪（位元組）、看過的最大 step、狀態、幾秒前寫過（只印這些，不印內容）。
func _summary() -> void:
	var now := Time.get_unix_time_from_system()
	var has_log := 0
	for cid in _u._convs:
		var s: Dictionary = _u._convs[cid]
		if FileAccess.file_exists(String(s.path)):
			has_log += 1
	_say("%d conversations (%d with transcript.jsonl), state %s, %d replies / %d tokens since start, model %s, quota %s" % [_u._convs.size(), has_log, _u.state,
		_replies, _total, _u._model if _u._model != "" else "?", "from hub " + _u._hub_ok.get_file() if _u._hub_ok != "" else "none yet"])
	for cid in _u._convs:
		var s: Dictionary = _u._convs[cid]
		if int(s.mt) == 0:
			continue
		_say("  %s  off=%d  max_step=%d  %s  pending=%d %s  %s  modified %ds ago" % [String(cid).substr(0, 8), int(s.off), int(s.max_step), String(s.state),
			int(s.pending), ("wait=" + String(s.wait_kind)) if String(s.wait_kind) != "" else "", "(old, no tail read)" if bool(s.base) else "",
			int(now - float(s.mt))])


func _say(msg: String) -> void:
	print("[%5.1f] %s" % [Time.get_unix_time_from_system() - _t0, msg])
