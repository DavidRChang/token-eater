extends SceneTree
## 看 GrokUsage 讀到什麼（開發用，同 accounts_probe.gd）：印狀態、硬幣、額度的變化。不寫任何檔。
##   godot --headless --path godot -s res://tests/grok_probe.gd -- --grok-dir=<資料夾> [--sec=40]
## 配 python tools/fake_grok.py --dir <資料夾> 一起跑；不給 --grok-dir 就看真的 ~/.grok。

var _u: GrokUsage
var _t0 := 0.0
var _sec := 40.0


func _init() -> void:
	var dir := GrokUsage.default_home()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grok-dir="):
			dir = a.trim_prefix("--grok-dir=")
		elif a.begins_with("--sec="):
			_sec = float(a.trim_prefix("--sec="))
	_t0 = Time.get_unix_time_from_system()
	_u = GrokUsage.new()
	_u.tokens.connect(func(n: int) -> void: _say("tokens %d" % n))
	_u.reply.connect(func() -> void: _say("reply"))
	_u.state_changed.connect(func(s: String) -> void: _say("state %s  open=%s" % [s, str(_u._open.keys())]))
	_u.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: _say("limits short=%s long=%s reached=%s" % [str(s), str(l), r]))
	root.add_child(_u)
	_u.start(dir)
	create_timer(_sec).timeout.connect(func() -> void: quit(0))


func _say(msg: String) -> void:
	print("[%5.1f] %s" % [Time.get_unix_time_from_system() - _t0, msg])
