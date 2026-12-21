extends SceneTree
## 免費重置券（2026-11-20／22）headless 測試：cedar_ember 解析、本機紀錄（~/.claude.json）、手動登記與到期日、「session 提早掉下來 = 用掉了」、
## ResetTicket 的規則與字、替身圖、雞叼券（演完／被硬幣打斷／睡著不叼）。全部在記憶體裡，不碰玩家的 ~/.claude.json、window.json。
##   godot --headless --path godot --fixed-fps 60 -s res://tests/test_reset_ticket.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _world: Node2D
var _hen: Hen

const NOW := 1795000000.0   # 2026-11 某個時刻（unix 秒）


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_parse()
	_test_local()
	_test_offers()
	_test_used()
	_test_rules()
	_test_text()
	_test_standin()
	_test_orbit()
	await _test_hen_orbit_ok()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


static func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix), false) + "Z"


static func _grant(left: int, ends_at: float, extra := {}) -> Dictionary:
	var g := {"id": "g", "label": "x", "resets_left": left, "ends_at": _iso(ends_at) if ends_at > 0.0 else null, "type": "full"}
	g.merge(extra, true)
	return g


func _test_parse() -> void:
	print("[1] ResetTicket.parse_cedar（Claude Code 本機紀錄裡的 cedar_ember 那塊）")
	_check(ResetTicket.parse_cedar(null, NOW).is_empty(), "沒有 cedar_ember → 沒有券")
	_check(ResetTicket.parse_cedar("oops", NOW).is_empty(), "格式不對 → 沒有券")
	_check(ResetTicket.parse_cedar({"eligible": false, "ineligible_reason": "plan"}, NOW).is_empty(), "不符資格、沒有 grants → 沒有券")
	_check(ResetTicket.parse_cedar({"eligible": true, "grants": []}, NOW).is_empty(), "grants 空 → 沒有券")
	_check(ResetTicket.parse_cedar({"grants": [_grant(0, NOW + 86400.0)]}, NOW).is_empty(), "resets_left 0（用掉了）→ 沒有券")
	_check(ResetTicket.parse_cedar({"grants": [_grant(1, NOW + 86400.0, {"paused": true})]}, NOW).is_empty(), "paused → 不算")
	_check(ResetTicket.parse_cedar({"grants": [_grant(1, NOW - 60.0)]}, NOW).is_empty(), "過期了 → 不算")
	_check(ResetTicket.parse_cedar({"grants": ["x", 3, {"resets_left": "1"}]}, NOW).is_empty(), "壞掉的 grant（不是字典、張數不是數字）→ 跳過")
	var t := ResetTicket.parse_cedar({"eligible": true, "grants": [_grant(1, NOW + 19.0 * 86400.0)]}, NOW)
	_check(t.count == 1 and t.type == "full" and is_equal_approx(float(t.ends_at), NOW + 19.0 * 86400.0), "一張全額度券：張數、種類、到期（%s）" % t)
	_check(t.needs_limit == true, "沒寫 use_requires_limit → 跟 Claude Code 一樣當作要撞到上限才能用")
	t = ResetTicket.parse_cedar({"grants": [_grant(1, NOW + 86400.0, {"use_requires_limit": false})]}, NOW)
	_check(t.needs_limit == false, "use_requires_limit false → 隨時能用")
	t = ResetTicket.parse_cedar({"grants": [_grant(1, NOW + 86400.0, {"usable_now": true})]}, NOW)
	_check(t.needs_limit == false, "usable_now → 隨時能用")
	t = ResetTicket.parse_cedar({"grants": [_grant(1, NOW + 9.0 * 86400.0), _grant(2, NOW + 2.0 * 86400.0, {"type": "session"})]}, NOW)
	_check(t.count == 3 and t.type == "mixed" and is_equal_approx(float(t.ends_at), NOW + 2.0 * 86400.0), "兩種券：張數相加、種類 mixed、到期取最快的那張（提醒看它）")
	t = ResetTicket.parse_cedar({"grants": [_grant(1, 0.0, {"type": "weekly"})]}, NOW)
	_check(t.count == 1 and float(t.ends_at) == 0.0 and t.type == "weekly", "沒寫到期 → 一直算有（ends_at 0）")
	t = ResetTicket.parse_cedar({"grants": [{"id": "g", "resets_left": 1, "ends_at": _iso(NOW + 3600.0)}]}, NOW)
	_check(t.type == "full", "沒寫種類、沒寫 clears → full（跟 Claude Code 一樣）")
	t = ResetTicket.parse_cedar({"grants": [{"id": "g", "resets_left": 1, "clears": ["five_hour"]}]}, NOW)
	_check(t.type == "session", "沒寫種類、只清 five_hour → session")
	_check(ResetTicket.describe({}) != "" and not ResetTicket.describe(t).contains("\"g\""), "log 的一句（不印 grant id）")
	# 2026-11-20 David 帳號實測的樣子（去掉 id）：十一月的全額度券＋新模型的 Fable 券（type 也寫 full，但 gives_back_weekly）
	var real := {"at_limit": false, "eligible": true, "ineligible_reason": null, "exhausted": [], "grants": [
		{"label": "One full limit reset (November 2026)", "type": "full", "resets_left": 1.0, "resets_total": 1.0,
			"clears": ["five_hour", "seven_day", "seven_day_overage_included"], "gives_back_weekly": false, "paused": false,
			"usable_now": true, "use_requires_limit": false, "starts_at": "2026-11-10T21:30:00+00:00", "ends_at": "2026-12-10T22:00:00+00:00"},
		{"label": "New model launch: one Fable reset for Max, Team Premium and Enterprise Premium", "type": "full", "resets_left": 1.0,
			"resets_total": 1.0, "clears": ["five_hour", "seven_day_overage_included"], "gives_back_weekly": true, "paused": false,
			"usable_now": true, "use_requires_limit": false, "starts_at": "2026-11-09T18:00:00+00:00", "ends_at": "2027-03-09T07:59:00+00:00"}]}
	t = ResetTicket.parse_cedar(real, NOW)
	_check(t.count == 2 and t.type == "mixed" and t.needs_limit == false, "實測：兩張、混著、隨時能用（%s）" % t)
	_check(t.grants.size() == 2 and t.grants[0].kind == "full" and t.grants[1].kind == "fable", "實測：照到期先後，全額度（12-10）在前、Fable 券（gives_back_weekly）在後")
	var dec10 := float(PyCompat.us_to_float(PyCompat.parse_ts_us("2026-12-10T22:00:00+00:00")))
	_check(is_equal_approx(float(t.ends_at), dec10), "實測：提醒看最快到期那張（12-10 22:00 UTC）")
	_check(ResetTicket.parse_cedar({"eligible": false, "ineligible_reason": "surface", "grants": []}, NOW).is_empty(), "伺服器說 surface（這種用戶端不給看）→ 沒有券")


## ~/.claude.json 的兩個欄位（只造需要的鍵；真的檔還有很多別的東西，read_local 不碰）。
func _test_local() -> void:
	print("[1b] ResetTicket.read_local（Claude Code 的 ~/.claude.json）")
	var now_ms := NOW * 1000.0
	var me := "acct-1"
	var grants := {"grants": [_grant(1, NOW + 5.0 * 86400.0, {"use_requires_limit": false})]}
	_check(ResetTicket.read_local(null, NOW).is_empty(), "讀不到檔 → 沒有")
	# 11-22 David 電腦上的樣子：有 cachedUsageUtilization，但 cedar_ember 是 null、沒有 unusedLimitResetStatusCache
	var today := {"oauthAccount": {"accountUuid": me}, "cachedUsageUtilization": {"fetchedAtMs": now_ms - 60000.0, "accountUuid": me,
		"utilization": {"five_hour": {"utilization": 12.0}, "cedar_ember": null}}}
	_check(ResetTicket.read_local(today, NOW).is_empty(), "cedar_ember 是 null（Claude Code 平常就這樣）→ 沒有")
	var cached := {"oauthAccount": {"accountUuid": me}, "cachedUsageUtilization": {"fetchedAtMs": now_ms - 60000.0, "accountUuid": me,
		"utilization": {"cedar_ember": grants}}}
	var t := ResetTicket.read_local(cached, NOW)
	_check(t.count == 1 and t.source == "local" and is_equal_approx(float(t.ends_at), NOW + 5.0 * 86400.0), "快取裡有券 → 有（source local）")
	cached.cachedUsageUtilization.accountUuid = "someone-else"
	_check(ResetTicket.read_local(cached, NOW).is_empty(), "別的帳號的快取 → 不算")
	cached.cachedUsageUtilization.accountUuid = me
	cached.cachedUsageUtilization.fetchedAtMs = now_ms - 4.0 * 86400000.0
	_check(ResetTicket.read_local(cached, NOW).is_empty(), "超過 72 小時的快取 → 不算")
	var flag := {"oauthAccount": {"accountUuid": me}, "unusedLimitResetStatusCache": {"accountUuid": me, "holdsUnusedReset": true,
		"checkedAt": now_ms - 3600000.0, "validUntil": now_ms - 3600000.0 + ResetTicket.LOCAL_MAX_AGE_MS}}
	t = ResetTicket.read_local(flag, NOW)
	_check(t.count == 1 and float(t.ends_at) == 0.0, "CLI 的「手上有沒用的券」：有，到期不知道（validUntil 只是快取期限）")
	flag.unusedLimitResetStatusCache.validUntil = now_ms + 86400000.0
	t = ResetTicket.read_local(flag, NOW)
	_check(is_equal_approx(float(t.ends_at), NOW + 86400.0), "validUntil 比 72 小時早 = 券的到期時間")
	flag.unusedLimitResetStatusCache.holdsUnusedReset = false
	_check(ResetTicket.read_local(flag, NOW).is_empty(), "holdsUnusedReset false → 沒有")


func _test_offers() -> void:
	print("[1c] 我們網站上的清單（ResetFeed.parse → ResetTicket.from_offers）")
	var doc = PyCompat.read_json(AppConfig.repo_root().path_join("reset_offers.json"))
	var offers := ResetFeed.parse(doc)
	_check(offers.size() >= 2 and offers.all(func(o: Dictionary) -> bool: return o.ends_at > 0.0 and o.id != ""), "repo 的 reset_offers.json 讀得懂（%d 檔）" % offers.size())
	_check(ResetFeed.parse({"offers": [{"id": "x"}, {"ends_at": "2026-12-10T22:00:00Z"}, "junk", {"id": "ok", "ends_at": "2026-12-10T22:00:00Z"}]}).size() == 1, "沒 id、沒到期、不是字典的那筆跳過")
	_check(ResetFeed.parse(null).is_empty() and ResetFeed.parse({"offers": "x"}).is_empty(), "整個壞掉 → 空清單")
	var p: Dictionary = ResetFeed.parse({"offers": [{"id": "a", "kind": "weird", "plans": ["MAX"], "count": 0, "ends_at": "2026-12-10T22:00:00Z"}]})[0]
	_check(p.kind == "full" and p.plans == ["max"] and p.count == 1 and p.starts_at == 0.0, "不認得的 kind → full、方案轉小寫、count 至少 1、沒寫開始 = 0")
	var nov := float(PyCompat.us_to_float(PyCompat.parse_ts_us("2026-11-20T00:00:00Z")))
	var t := ResetTicket.from_offers(offers, "max default_claude_max_5x", {}, nov)
	_check(t.count == 2 and t.type == "mixed" and t.source == "offer" and t.grants[0].id == "2026-11-full" and t.grants[1].kind == "fable", "Max（David）11-20：全額度＋Fable 兩張，全額度先到期（%s）" % ResetTicket.describe(t))
	t = ResetTicket.from_offers(offers, "pro", {}, nov)
	_check(t.count == 1 and t.type == "full", "Pro：只有全額度那張（Fable 券沒給 Pro）")
	_check(ResetTicket.from_offers(offers, "free", {}, nov).is_empty(), "免費方案：沒有")
	_check(ResetTicket.from_offers(offers, "", {}, nov).count == 2, "還不知道方案：先都算（寧可多顯示）")
	t = ResetTicket.from_offers(offers, "max", {"2026-11-full": 1}, nov)
	_check(t.count == 1 and t.type == "fable", "全額度那張用掉了 → 只剩 Fable")
	_check(ResetTicket.from_offers(offers, "max", {"2026-11-full": 1, "2026-11-fable": 1}, nov).is_empty(), "兩張都用掉 → 沒有")
	var dec11 := float(PyCompat.us_to_float(PyCompat.parse_ts_us("2026-12-11T00:00:00Z")))
	t = ResetTicket.from_offers(offers, "max", {}, dec11)
	_check(t.count == 1 and t.type == "fable", "12-11：全額度過期了，只剩 Fable")
	var early := float(PyCompat.us_to_float(PyCompat.parse_ts_us("2026-11-01T00:00:00Z")))
	_check(ResetTicket.from_offers(offers, "max", {}, early).is_empty(), "還沒開始的不算")
	var three := ResetFeed.parse({"offers": [{"id": "t", "count": 3, "ends_at": "2026-12-10T22:00:00Z"}]})
	_check(ResetTicket.from_offers(three, "max", {"t": 1}, nov).count == 2, "一檔好幾張：用掉一張還剩兩張")
	_check(ResetTicket.hidden_count(offers, "max", {"2026-11-full": 1, "2026-11-fable": 1}, nov) == 2, "藏起來的：兩張都記成用掉 → 2（設定頁「顯示藏起來的券（2）」）")
	_check(ResetTicket.hidden_count(offers, "pro", {"2026-11-fable": 1}, nov) == 0, "藏起來的：方案沒有那張就不算")
	_check(ResetTicket.hidden_count(offers, "max", {"2026-11-full": 1}, dec11) == 0, "藏起來的：過期的不算")
	_check(ResetTicket.hidden_count(offers, "max", {"2026-11-full": 5}, nov) == 1, "藏起來的：最多算到那檔的張數")
	_check(ResetTicket.plan_matches(["team"], "team_premium") and not ResetTicket.plan_matches(["pro"], "max") and ResetTicket.plan_matches([], "free"), "方案比對：字串包含、空清單 = 每個方案")
	t = ResetTicket.from_offers(offers, "max", {}, nov)
	_check(ResetTicket.pick_used(t, "fable").kind == "fable" and ResetTicket.pick_used(t, "full").id == "2026-11-full" and ResetTicket.pick_used(t).id == "2026-11-full", "用掉哪張：照提示，沒提示就最快到期那張")
	_test_choose(offers, nov)


## ResetTicket.choose（2026-12-06 Boss 交接單 4.1：不用 Claude 的玩家永遠看不到 Claude 的券）。
## 參數：reminders, picking（第一次開還在選）, other_lead（主視窗那隻跟 Codex／Antigravity…）, claude_here（這台電腦有 Claude）, local, offers, plan, used, now。
func _test_choose(offers: Array, nov: float) -> void:
	print("[1c2] 窩裡插哪張（choose）：只給真的有 Claude 的玩家")
	var local := ResetTicket.combine([{"kind": "full", "count": 1, "ends_at": nov + 86400.0, "needs_limit": false}], "local")
	_check(ResetTicket.choose(true, false, false, true, {}, offers, "", {}, nov).count == 2, "有 Claude、還不知道方案：清單的券照常插")
	_check(ResetTicket.choose(true, false, false, true, local, offers, "max", {}, nov) == local, "本機紀錄有：用本機的（最準）")
	_check(ResetTicket.choose(true, false, true, true, local, offers, "max", {}, nov).is_empty(), "只用 Codex（主視窗那隻跟 Codex）：沒有")
	_check(ResetTicket.choose(true, false, true, false, {}, offers, "", {}, nov).is_empty(), "只用 Antigravity、這台沒有 Claude：沒有")
	_check(ResetTicket.choose(true, false, false, false, {}, offers, "", {}, nov).is_empty(), "乾淨的電腦（沒有 ~/.claude、~/.claude.json、方案、session %）：清單對得上也不插")
	_check(ResetTicket.choose(true, false, false, true, {}, offers, "max default_claude_max_5x", {}, nov).count == 2, "找得到 Claude／讀到方案：照常")
	_check(ResetTicket.choose(true, true, false, true, local, offers, "max", {}, nov).is_empty(), "第一次開、還在選用哪幾個 AI：沒有（選完才插）")
	_check(ResetTicket.choose(false, false, false, true, local, offers, "max", {}, nov).is_empty(), "設定頁關掉提醒：沒有")
	_check(ResetTicket.allowed(true, false, false) and not ResetTicket.allowed(true, true, false) and not ResetTicket.allowed(true, false, true) and not ResetTicket.allowed(false, false, false),
		"allowed：提醒開著、不是在選、跟的是 Claude")


func _test_used() -> void:
	print("[1d] % 提早掉下來 = 用掉了（Daniel 11-22；Gemini 11-23：weekly、關遊戲期間、15 分鐘）")
	var reset_at := NOW + 3.0 * 3600.0   # 這一段還有 3 小時才重置
	_check(ResetTicket.looks_used(80.0, reset_at, 0.0, NOW), "80% → 0%，還有 3 小時才重置 → 用掉了")
	_check(ResetTicket.looks_used(62.0, reset_at, 30.0, NOW), "一下掉 32 點 → 用掉了")
	_check(ResetTicket.looks_used(6.0, reset_at, 0.0, NOW), "從 6% 歸零 → 用掉了")
	_check(not ResetTicket.looks_used(80.0, NOW + 600.0, 0.0, NOW), "10 分鐘後本來就要重置（不到 15 分鐘）= 自然的重置 → 不算")
	_check(not ResetTicket.looks_used(80.0, reset_at, 0.0, reset_at + 5.0), "過了重置時間 → 不算")
	_check(not ResetTicket.looks_used(40.0, reset_at, 31.0, NOW), "session 掉 9 點 → 不算")
	_check(ResetTicket.looks_used(40.0, reset_at, 24.0, NOW, ResetTicket.USED_DROP_SLOW), "weekly 掉 16 點（Fable 券只退 Fable 那部分）→ 用掉了")
	_check(not ResetTicket.looks_used(40.0, reset_at, 30.0, NOW, ResetTicket.USED_DROP_SLOW), "weekly 掉 10 點 → 不算")
	_check(not ResetTicket.looks_used(3.0, reset_at, 0.0, NOW), "本來就幾乎沒用（3%）→ 看不出來，不算（要按「已經用過了」）")
	_check(not ResetTicket.looks_used(80.0, 0.0, 0.0, NOW), "不知道重置時間 → 不判斷")
	_check(not ResetTicket.looks_used(-1.0, reset_at, 0.0, NOW), "還沒讀到過 → 不判斷")


func _test_rules() -> void:
	print("[2] ResetTicket.held / urgent")
	var t := {"count": 1, "ends_at": NOW + 5.0 * 86400.0, "type": "full", "needs_limit": false}
	_check(ResetTicket.held(t, NOW) and not ResetTicket.held(t, NOW + 6.0 * 86400.0), "到期前算有、過了就沒有")
	_check(not ResetTicket.held({}, NOW), "{} = 沒有")
	_check(ResetTicket.held({"count": 1, "ends_at": 0.0}, NOW + 9e8), "沒寫到期一直算有")
	_check(not ResetTicket.urgent(t, NOW), "還有 5 天：不催")
	_check(ResetTicket.urgent(t, NOW + 2.5 * 86400.0), "剩 2.5 天：最後 3 天，券開始閃")
	_check(not ResetTicket.urgent({"count": 1, "ends_at": 0.0}, NOW), "沒寫到期：不催")


func _test_text() -> void:
	print("[3] ResetTicket 的字（中英）")
	Lang.apply("zh")
	var t := {"count": 1, "ends_at": NOW + 19.0 * 86400.0 + 5.0 * 3600.0 + 30.0, "type": "full"}
	_check(ResetTicket.title(t) == "免費全額度重置券 ×1", "中文：全額度（%s）" % ResetTicket.title(t))
	_check(ResetTicket.expiry_text(t, NOW) == "到期 ⏳ 19d 5h", "中文：一天以上寫天＋小時（%s）" % ResetTicket.expiry_text(t, NOW))
	_check(ResetTicket.expiry_text({"ends_at": NOW + 3725.0}, NOW) == "到期 ⏳ 1:02:05", "不到一天 h:mm:ss")
	_check(ResetTicket.expiry_text({"ends_at": 0.0}, NOW) == "", "沒寫到期 → 不寫那排")
	Lang.apply("en")
	_check(ResetTicket.title(t) == "Free full reset ×1", "英文：full（%s）" % ResetTicket.title(t))
	_check(ResetTicket.title({"count": 2, "type": "session"}) == "Free 5-hour reset ×2", "英文：5-hour")
	_check(ResetTicket.title({"count": 1, "type": "weekly"}) == "Free weekly reset ×1", "英文：weekly")
	_check(ResetTicket.title({"count": 2, "type": "mixed"}) == "Free reset ×2", "英文：混著 → 通用")
	_check(ResetTicket.title({"count": 1, "type": "fable"}) == "Free Fable reset ×1", "英文：Fable")
	_check(ResetTicket.expiry_text(t, NOW) == "Expires in ⏳ 19d 5h", "英文到期（%s）" % ResetTicket.expiry_text(t, NOW))
	var mixed := {"count": 2, "type": "mixed", "ends_at": NOW + 86400.0 * 19.0 + 3600.0 * 5.0 + 30.0, "grants": [
		{"kind": "full", "count": 1, "ends_at": NOW + 86400.0 * 19.0 + 3600.0 * 5.0 + 30.0, "needs_limit": false},
		{"kind": "fable", "count": 1, "ends_at": NOW + 86400.0 * 108.0 + 3600.0 * 7.0 + 30.0, "needs_limit": true}]}
	var lines := ResetTicket.detail_lines(mixed, NOW)
	_check(lines.size() == 2 and lines[0] == "Full · Expires in ⏳ 19d 5h" and lines[1] == "Fable · Expires in ⏳ 108d 7h · needs a limit hit", "英文：混著一種一排（%s）" % [lines])
	Lang.apply("zh")
	lines = ResetTicket.detail_lines(mixed, NOW)
	_check(lines[0] == "全額度 · 到期 ⏳ 19d 5h" and lines[1] == "Fable · 到期 ⏳ 108d 7h · 撞到上限才能用", "中文：混著一種一排（%s）" % [lines])
	var one := ResetTicket.combine([{"id": "x", "kind": "full", "count": 1, "ends_at": t.ends_at, "needs_limit": false}], "offer")
	_check(ResetTicket.detail_lines(one, NOW) == PackedStringArray(["到期 ⏳ 19d 5h"]), "只有一張：那排只寫到期")


func _test_standin() -> void:
	print("[4] 替身圖")
	var tex := ResetTicket.standin()
	_check(tex != null and tex.get_size() == Vector2(ResetTicket.STANDIN), "128×128 畫布")
	var body := ResetTicket.body_rect(tex)
	_check(body.size.x > 100.0 and body.size.x < 112.0 and body.size.y > 52.0 and body.size.y < 62.0, "券本體約 104×56（%s）" % body)
	_check(absf(body.get_center().x) < 2.0 and absf(body.get_center().y) < 2.0, "置中")
	var img := tex.get_image()
	_check(img.get_pixel(64, 64).a > 0.9 and img.get_pixel(64 - 52, 64).a < 0.1, "中間有畫、左邊半圓缺口是空的")


# ---------------------------------------------------------------- 雞叼券

func _make_hen() -> void:
	if _world:
		_world.queue_free()
		await process_frame
	var cfg := AppConfig.load_default()
	_world = Node2D.new()
	root.add_child(_world)
	_hen = Hen.new()
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	_hen.add_child(q)
	_hen.position = Vector2(284, 464)
	_world.add_child(_hen)
	_hen.setup(cfg)
	_hen.queue.eat_base_sec = 0.05
	_hen.queue.burst_drain_sec = 0.2
	_hen.set_home(Vector2(288, 464))
	var fx := JuiceFx.new()
	_world.add_child(fx)
	fx.setup(_hen.texture_for)
	_hen.fx = fx


func _wait(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await process_frame
		t += maxf(_hen.get_process_delta_time(), 1.0 / 60.0)
	return false


## 券繞她飛一圈的路線（12-03 David：不再叼到喙上）。
func _test_orbit() -> void:
	print("[5] 券繞她飛一圈：ResetTicket.orbit_pose")
	var home := Vector2(240, 420)
	var home_rot := deg_to_rad(64.0)
	var lift := home - Vector2.RIGHT.rotated(home_rot) * 15.0
	var c := Vector2(280, 360)
	var r := Vector2(110, 33)
	var p0 := ResetTicket.orbit_pose(0.0, home, home_rot, lift, c, r)
	var p1 := ResetTicket.orbit_pose(1.0, home, home_rot, lift, c, r)
	_check(p0.pos.distance_to(home) < 0.01 and p1.pos.distance_to(home) < 0.01 and p0.in_grass and p1.in_grass, "從窩裡那格起飛、回到同一格（插在草裡）")
	_check(is_equal_approx(p1.rot, home_rot), "回去的角度跟原本一樣")
	var behind := 0
	var flips := []
	var last_front := true
	var thin := true
	var max_jump := 0.0
	var prev: Vector2 = p0.pos
	var left := INF
	var right := -INF
	for i in range(1, 401):
		var p := ResetTicket.orbit_pose(i / 400.0, home, home_rot, lift, c, r)
		var front: bool = p.depth >= 0.0
		if not front:
			behind += 1
		if front != last_front:
			flips.append(p.pos)
			thin = thin and absf(p.face) < 0.05
			last_front = front
		max_jump = maxf(max_jump, p.pos.distance_to(prev))
		prev = p.pos
		left = minf(left, p.pos.x)
		right = maxf(right, p.pos.x)
	_check(behind > 60, "有一段繞到她後面（後面那半圈最快）（%d / 400）" % behind)
	_check(flips.size() == 2, "前後只換兩次（%d）" % flips.size())
	var at_sides: bool = flips.size() == 2 and flips[0].x < c.x - r.x * 0.97 and flips[1].x > c.x + r.x * 0.97
	_check(at_sides, "換前後層的時候在軌道左右兩端（她旁邊，不在她身上）：%s" % [flips])
	_check(thin, "換前後層的時候券轉成側面（最薄）")
	_check(left < c.x - r.x * 0.99 and right > c.x + r.x * 0.99, "左右都繞到")
	_check(max_jump < 6.0, "一路連續、不跳格（最大一步 %.1f px）" % max_jump)
	var first_side := 0.0
	for i in range(1, 201):
		var p := ResetTicket.orbit_pose(i / 400.0, home, home_rot, lift, c, r)
		if absf(p.pos.x - lift.x) > 20.0:
			first_side = signf(p.pos.x - lift.x)
			break
	_check(first_side < 0.0, "先往左飛")


func _test_hen_orbit_ok() -> void:
	print("[6] 什麼時候可以繞她飛")
	await _make_hen()
	await process_frame
	_check(_hen.can_ticket_orbit(), "閒著：可以")
	_hen.set_nap("limit", true)
	await process_frame
	_check(_hen.can_ticket_orbit(), "睡著也可以（額度用完正是用券的時候）")
	_hen.set_nap("limit", false)
	_hen._pos_owned = true
	_check(not _hen.can_ticket_orbit(), "被氣球帶著飛：不行")
	_hen._pos_owned = false
	_hen.visible = false
	_check(not _hen.can_ticket_orbit(), "藏著（待機畫面）：不行")
	_hen.visible = true


func _frames(n: int) -> void:
	for i in n:
		await process_frame
