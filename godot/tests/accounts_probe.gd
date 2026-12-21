extends SceneTree
## 開發用：這台電腦找到哪些帳號（一個帳號一隻雞）、別的 Claude 帳號讀不讀得到額度（真的資料夾、真的端點，同遊戲；不印 token、email）。
##   godot --headless --path godot -s res://tests/accounts_probe.gd            等 12 秒（第一輪讀數）
##   godot --headless --path godot -s res://tests/accounts_probe.gd -- --sec=30
##   godot --headless --path godot -s res://tests/accounts_probe.gd -- --self   主視窗那個帳號也用 ClaudeSource 讀一次（只有一個帳號時試讀數那條路）
## 不寫 window.json（字母只放記憶體）。Mac：其他 Claude 資料夾的鑰匙圈名字還沒對過，看這裡印的那排是不是讀得到。

func _init() -> void:
	_run()


func _run() -> void:
	var sec := 12.0
	var self_too := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sec="):
			sec = float(a.trim_prefix("--sec="))
		elif a == "--self":
			self_too = true
	await process_frame
	var list := Accounts.list(null)
	print("帳號（* = 主視窗那隻）：")
	for a in list:
		print("  %-9s%s %s" % [a.label, "*" if a.main else " ", a.dir])
	var probes := []
	for a in list:
		if a.service != "claude" or (a.main and not self_too):
			continue
		var src := ClaudeSource.new()
		var got := {"limits": null}
		src.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: got.limits = [s, l, r])
		root.add_child(src)
		src.start(String(a.dir), 3600.0)
		src._usage.unavailable.connect(func(why: String) -> void: print("  %s 讀不到額度：%s" % [a.label, why]))
		probes.append([a, got])
	if probes.is_empty():
		print("（沒有別的 Claude 帳號；Codex 的額度看本機紀錄，不用問）")
		quit(0)
		return
	await create_timer(sec).timeout
	for p in probes:
		var l = p[1].limits
		if l == null:
			print("  %s：%d 秒內沒讀到額度" % [p[0].label, int(sec)])
		else:
			print("  %s：5 小時 %s%%、每週 %s%%、用完 %s" % [p[0].label, l[0].get("pct", "-"), l[1].get("pct", "-"), l[2]])
	quit(0)
