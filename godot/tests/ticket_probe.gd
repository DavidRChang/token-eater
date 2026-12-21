extends SceneTree
## 開發用：遊戲現在看得到哪張免費重置券？不連 Anthropic（2026-11-22 零帳號風險）。
##   godot --headless --path godot -s res://tests/ticket_probe.gd
## 印：Claude Code 的 ~/.claude.json 那兩個欄位在不在（只印有沒有、幾張）、券清單（上次下載的或遊戲附的）、
## 方案（Windows／Linux 讀 ~/.claude/.credentials.json 的 subscriptionType、rateLimitTier；不印 token）、用掉的紀錄、窩裡會出現哪張。


func _initialize() -> void:
	var now := Time.get_unix_time_from_system()
	var path := ResetTicket.claude_config_path()
	print("[probe] %s %s" % [path, "（有）" if FileAccess.file_exists(path) else "（沒有這個檔）"])
	var cfg_json = PyCompat.read_json(path) if FileAccess.file_exists(path) else null
	if cfg_json is Dictionary:
		var cache = cfg_json.get("cachedUsageUtilization")
		var cedar = cache.get("utilization", {}).get("cedar_ember") if cache is Dictionary and cache.get("utilization") is Dictionary else null
		if not (cache is Dictionary):
			print("[probe] cachedUsageUtilization：沒有")
		else:
			var age_h := (now * 1000.0 - float(cache.get("fetchedAtMs", 0.0))) / 3600000.0
			print("[probe] cachedUsageUtilization：%.1f 小時前，cedar_ember = %s" % [age_h,
				("%d 筆 grants" % cedar.get("grants", []).size()) if cedar is Dictionary else "null"])
		var flag = cfg_json.get("unusedLimitResetStatusCache")
		print("[probe] unusedLimitResetStatusCache：%s" % (("holdsUnusedReset = %s" % flag.get("holdsUnusedReset")) if flag is Dictionary else "沒有"))
	var local := ResetTicket.read_local(cfg_json, now)
	print("[probe] 本機 → %s" % ResetTicket.describe(local))
	var cache_path := AppConfig.data_dir().path_join("reset_offers_cache.json")
	var doc = null
	if FileAccess.file_exists(cache_path):
		var c = PyCompat.read_json(cache_path)
		doc = c.get("doc") if c is Dictionary else null
		print("[probe] 清單：上次下載的（%s）" % cache_path)
	if not (doc is Dictionary):
		doc = PyCompat.read_json(AppConfig.bundle_dir().path_join("reset_offers.json"))
		print("[probe] 清單：遊戲附的 reset_offers.json")
	var offers := ResetFeed.parse(doc)
	for o in offers:
		print("[probe]   %s %s %s 到 %s UTC" % [o.id, o.kind, ",".join(o.plans), Time.get_datetime_string_from_unix_time(int(o.ends_at), true)])
	var plan := ""
	var cred = PyCompat.read_json(SessionUsage.credentials_path()) if FileAccess.file_exists(SessionUsage.credentials_path()) else null
	if cred is Dictionary and cred.get("claudeAiOauth") is Dictionary:
		var o: Dictionary = cred["claudeAiOauth"]
		plan = ("%s %s" % [o.get("subscriptionType") if o.get("subscriptionType") is String else "",
			o.get("rateLimitTier") if o.get("rateLimitTier") is String else ""]).strip_edges().to_lower()
	print("[probe] 方案：%s" % (plan if plan != "" else "（不知道：macOS 在鑰匙圈，遊戲跑起來才讀得到）"))
	var cfg := AppConfig.load_default()
	print("[probe] 提醒：%s；用掉的：%s" % ["開" if cfg.reset_reminders else "關", cfg.reset_used])
	var t := local if not local.is_empty() else ResetTicket.from_offers(offers, plan, cfg.reset_used, now)
	print("[probe] 窩裡會出現：%s" % (ResetTicket.describe(t) if cfg.reset_reminders else "（提醒關著）"))
	quit(0)
