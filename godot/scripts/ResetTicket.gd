class_name ResetTicket
extends RefCounted
## 免費重置券（2026-11-20 Daniel 轉 Threads 的建議：Claude 送重置券，要顯示、提醒去用；David 選：券插在窩裡，提醒時雞叼起來晃給你看）。
## 券 = {count, ends_at（unix 秒，最快到期那張；0 = 不知道）, type full/session/weekly/fable/mixed/""，needs_limit,
##       grants [{id?, kind, count, ends_at, needs_limit}] 照到期先後, source local/offer/fake}；{} = 沒有。
## 這裡放 Main、設定頁跟測試共用的規則、字、替身圖。
##
## 零帳號風險（2026-11-22 Daniel 定）：遊戲不冒充官方 CLI、不為了券去打 Anthropic 的未公開端點，也絕不替玩家用券。
## 玩家什麼都不用做（2026-11-23 David：要越懶越好、到期日要自動）。券從兩個地方來：
## 1. 本機（read_local）：Claude Code 自己寫在 ~/.claude.json 的兩個欄位——
##    cachedUsageUtilization.utilization.cedar_ember（它最近一次問用量時的回應；有問到券才不是 null）、
##    unusedLimitResetStatusCache {accountUuid, holdsUnusedReset, checkedAt, validUntil}（CLI 啟動時查的）。只讀這兩個鍵，別的不碰、不印。
##    11-22 David 的電腦兩個都是空的——Claude Code 平常不留，所以通常是第二層。有的話它最準（真的張數、到期）。
## 2. 我們網站上的清單（from_offers；ResetFeed.gd 下載 reset_offers.json）：Anthropic 現在送哪些券、給哪些方案、幾點到期，
##    對玩家的方案（Claude Code 登入檔的 subscriptionType／rateLimitTier）。有人其實沒有／早就用掉了：寧可多顯示一次、讓他按「已經用過了」（Gemini 11-23）。
## 用券：按鈕打開 claude.ai 的用量頁，玩家自己按「Reset for free」（一張只能用一次、用了收不回）。
## 用掉了（記在 window.json reset_used：清單那檔的 id → 用掉幾張）：「已經用過了」按鈕；遊戲開著時 session／weekly % 比它自己的重置時間
## 早一大截就掉下來（looks_used）；遊戲關著時（別台電腦、關掉遊戲時用的）開遊戲那一刻跟上次記下的 % 比（同一套規則）。
## 本來就幾乎沒用（< 5%）、裝遊戲之前就用掉的看不出來：只能靠那顆按鈕。

const URL := "https://claude.ai/settings/usage"   # 設定 > 用量：「Limit resets」那段有「Reset for free」（clau.de/reset 可能只給這一檔活動用）
const REMIND_WINDOW_SEC := 3.0 * 86400.0   # 到期前幾天開始叫你（David：最後 3 天）
const RETRY_SEC := 15.0                    # 券該繞她飛了、她卻不在窩裡（氣球帶著飛、演出中、藏著）：過多久再試
## 券繞她飛一圈（12-03 David；Main._fly_ticket_around 每 10 分鐘一趟）：u 0→1 的前 ORBIT_OUT 拔出草、最後 ORBIT_IN 插回去，中間繞一圈。
const ORBIT_OUT := 0.16
const ORBIT_IN := 0.16
const ORBIT_START := PI * 0.75    # 從她左前方起飛（World y 往下：sin > 0 = 她前面）；角度一路加 = 往左 → 她後面 → 右邊 → 繞回前面
const ORBIT_TILT_DEG := 80.0      # 飛的時候券的角度（插著是 Main.TICKET_TILT_DEG 64°）
const ORBIT_BANK_DEG := 16.0      # 往哪飛就往哪歪
const STANDIN := Vector2i(128, 128)        # 替身圖的畫布：跟正式圖（pixelize --cell-w 128 --cell-h 128）一樣大
const LOCAL_MAX_AGE_MS := 259200000.0      # 本機快取多舊就不信（跟 Claude Code 一樣 72 小時）
const USED_DROP_PCT := 20.0                # 遊戲開著：session % 一下掉這麼多點（或從 5% 以上掉到 1% 以下）……
const USED_DROP_SLOW := 15.0               # weekly %（Fable 券只退 Fable 那部分，不會歸零）、或關遊戲期間掉的：掉這麼多點就算
const USED_EARLY_SEC := 900.0              # ……而且比原本的重置時間早 15 分鐘以上 = 用了重置券（自然的重置不算；Gemini 11-23）

const GOLD := Color("#F5C03C")
const GOLD_SHADE := Color("#D99A1E")
const STUB := Color("#FFDB6E")
const INK := Color("#2B1B17")
const SHINE := Color(1.0, 1.0, 1.0, 0.85)

static var _standin: Texture2D


# ---------------------------------------------------------------- 資料來源

## Claude Code 的全域設定檔：$CLAUDE_CONFIG_DIR/.claude.json，沒設就是 ~/.claude.json（跟 Claude Code 一樣）。
static func claude_config_path() -> String:
	var d := OS.get_environment("CLAUDE_CONFIG_DIR")
	if not d.is_empty():
		return d.path_join(".claude.json")
	return Accounts.home_dir().path_join(".claude.json")   # Windows 先看 USERPROFILE（同 Claude Code、TokenEngine.claude_dir）


## 第一層：Claude Code 留在 ~/.claude.json 的紀錄（cfg = 那個檔 parse 出來的東西）→ 券；本機沒說有就回 {}。
## 不是現在登入的帳號、超過 72 小時的快取都不算（規則照 Claude Code 自己的）。
static func read_local(cfg, now: float) -> Dictionary:
	if not (cfg is Dictionary):
		return {}
	var me := ""
	if cfg.get("oauthAccount") is Dictionary:
		me = String(cfg["oauthAccount"].get("accountUuid", ""))
	var now_ms := now * 1000.0
	var cache = cfg.get("cachedUsageUtilization")
	if cache is Dictionary and _same_account(cache, me) and now_ms - float(cache.get("fetchedAtMs", 0.0)) < LOCAL_MAX_AGE_MS:
		var u = cache.get("utilization")
		if u is Dictionary and u.get("cedar_ember") is Dictionary:
			var t := parse_cedar(u["cedar_ember"], now)
			if not t.is_empty():
				t["source"] = "local"
				return t
	var flag = cfg.get("unusedLimitResetStatusCache")
	if flag is Dictionary and flag.get("holdsUnusedReset") == true and _same_account(flag, me):
		var checked := float(flag.get("checkedAt", 0.0))
		var valid := float(flag.get("validUntil", 0.0))
		if checked <= now_ms and now_ms - checked < LOCAL_MAX_AGE_MS and now_ms < valid:
			# validUntil = min(查的時間 + 72 小時, 券到期)：比 72 小時早就是券的到期時間，不然不知道
			var end := valid / 1000.0 if valid < checked + LOCAL_MAX_AGE_MS - 1000.0 else 0.0
			return combine([{"kind": "", "count": 1, "ends_at": end, "needs_limit": false}], "local")
	return {}


static func _same_account(d: Dictionary, me: String) -> bool:
	var who := String(d.get("accountUuid", ""))
	return me == "" or who == "" or who == me


## cedar_ember 那塊（Claude Code 問用量時伺服器回的）→ 券：{count, ends_at 最快到期那張, type, needs_limit, grants 照到期先後}；沒有券回 {}。
## 「手上有」跟種類都照 Claude Code 2.1.329：resets_left > 0、沒 paused、沒過期；gives_back_weekly = Fable 券（伺服器的 type 寫 full），
## 不然看 type，沒寫看 clears。
static func parse_cedar(block, now: float) -> Dictionary:
	if not (block is Dictionary) or not (block.get("grants") is Array):
		return {}
	var held_grants := []
	for g in block["grants"]:
		if not (g is Dictionary):
			continue
		var left = g.get("resets_left")
		if not (left is float or left is int) or int(left) <= 0 or g.get("paused", false) == true:
			continue
		var end_us := PyCompat.parse_ts_us(g.get("ends_at"))
		var end := 0.0 if end_us < 0 else PyCompat.us_to_float(end_us)
		if end > 0.0 and end <= now:
			continue
		held_grants.append({"kind": _grant_kind(g), "count": int(left), "ends_at": end,
			"needs_limit": g.get("use_requires_limit", true) == true and g.get("usable_now", false) != true})
	return combine(held_grants, "")


## 幾張 grant → 一張券（照到期先後排、張數相加、種類一樣就是那種，不然 mixed）；沒有 grant 回 {}。
static func combine(grants: Array, source: String) -> Dictionary:
	if grants.is_empty():
		return {}
	var held_grants := grants.duplicate()
	held_grants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.ends_at if a.ends_at > 0.0 else INF) < (b.ends_at if b.ends_at > 0.0 else INF))
	var count := 0
	var kinds := {}
	var needs_limit := true
	for h in held_grants:
		count += int(h.count)
		kinds[h.kind] = true
		needs_limit = needs_limit and bool(h.needs_limit)
	var t := {"count": count, "ends_at": float(held_grants[0].ends_at), "type": "mixed" if kinds.size() > 1 else String(held_grants[0].kind),
		"needs_limit": needs_limit, "grants": held_grants}
	if source != "":
		t["source"] = source
	return t


static func _grant_kind(g: Dictionary) -> String:
	if g.get("gives_back_weekly", false) == true:
		return "fable"
	var t = g.get("type")
	if t is String and t in ["session", "weekly", "full"]:
		return t
	var clears: Array = g.get("clears") if g.get("clears") is Array else []
	var five := clears.has("five_hour")
	var other := clears.any(func(c) -> bool: return c != "five_hour")
	if five and not other:
		return "session"
	if other and not five:
		return "weekly"
	return "full"


## 第二層：清單（ResetFeed.parse 過的）→ 這個玩家手上的券。plan = SessionUsage.plan_known（"" = 還不知道 → 每檔都算）；
## used = window.json 的 reset_used（id → 用掉幾張）。沒開始、過期、方案不對、都用掉了的不算。
static func from_offers(offers: Array, plan: String, used: Dictionary, now: float) -> Dictionary:
	var grants := []
	for o in offers:
		if not (o is Dictionary) or now < float(o.get("starts_at", 0.0)) or now >= float(o.get("ends_at", 0.0)):
			continue
		if not plan_matches(o.get("plans", []), plan):
			continue
		var left := int(o.get("count", 1)) - int(used.get(String(o.id), 0))
		if left > 0:
			grants.append({"id": String(o.id), "kind": String(o.get("kind", "full")), "count": left, "ends_at": float(o.ends_at), "needs_limit": false})
	return combine(grants, "offer")


## 窩裡能不能插 Claude 的券（2026-12-06 Boss 交接單 4.1）：設定頁開著提醒、不是第一次開還在選用哪幾個 AI（picking）、
## 主視窗那隻跟的是 Claude（other_lead = 跟別家：Codex、Antigravity…）。--fake-reset 預覽不走這裡（Main 直接插）。
static func allowed(reminders: bool, picking: bool, other_lead: bool) -> bool:
	return reminders and not picking and not other_lead


## 窩裡該插哪張（Main._refresh_ticket；{} = 沒有）：allowed 不過 → 沒有；Claude Code 的本機紀錄（local）有 → 用它；
## 不然只有這台電腦真的有 Claude（claude_here：找得到 Claude 的資料夾／~/.claude.json、讀到過方案或 session %）才看清單（from_offers）——
## 乾淨的電腦（只用 Codex、Antigravity，或還沒裝 Claude）plan 是 ""、清單每檔都會對上，不擋就會插一張 Claude 的金券。
static func choose(reminders: bool, picking: bool, other_lead: bool, claude_here: bool, local: Dictionary,
		offers: Array, plan: String, used: Dictionary, now: float) -> Dictionary:
	if not allowed(reminders, picking, other_lead):
		return {}
	if not local.is_empty():
		return local
	if not claude_here:
		return {}
	return from_offers(offers, plan, used, now)


## 現在還有效、方案也對，但被記成用掉（reset_used）而藏起來的有幾張：設定頁「顯示藏起來的券（N）」用（2026-11-25 David：按錯「已經用過了」救不回來）。
static func hidden_count(offers: Array, plan: String, used: Dictionary, now: float) -> int:
	var n := 0
	for o in offers:
		if not (o is Dictionary) or now < float(o.get("starts_at", 0.0)) or now >= float(o.get("ends_at", 0.0)):
			continue
		if plan_matches(o.get("plans", []), plan):
			n += mini(int(used.get(String(o.id), 0)), int(o.get("count", 1)))
	return n


## 這檔券給不給這個方案：plans 空 = 每個方案；plan 空 = 還不知道 → 算（寧可多顯示）；不然 plans 裡任一個字出現在 plan 裡就算（"max" ⊂ "max default_claude_max_5x"）。
static func plan_matches(plans: Array, plan: String) -> bool:
	if plans.is_empty() or plan == "":
		return true
	for p in plans:
		if String(p) != "" and plan.contains(String(p)):
			return true
	return false


## % 一下掉很多，而且比它原本的重置時間早一大截 = 玩家用了重置券（2026-11-22 Daniel；Gemini 11-23 加 weekly、關遊戲期間）。
## drop = 掉幾點才算（session 開著時 USED_DROP_PCT，另外從 5% 以上掉到 1% 以下也算；weekly、關遊戲期間 USED_DROP_SLOW）。
## 自然的重置也會掉到 0：要比 prev_resets_at 早 USED_EARLY_SEC 以上才算。prev_pct < 0 或不知道重置時間 = 不判斷。
static func looks_used(prev_pct: float, prev_resets_at: float, pct: float, now: float, drop := USED_DROP_PCT) -> bool:
	if prev_pct < 0.0 or prev_resets_at <= 0.0:
		return false
	var dropped := prev_pct - pct >= drop or (pct <= 1.0 and prev_pct >= 5.0)
	return dropped and now < prev_resets_at - USED_EARLY_SEC


## 用掉的是哪一張：weekly（全模型）掉了 → 全額度券；只有 Fable weekly 掉了 → Fable 券；看不出來（只有 session）→ 最快到期那張。
static func pick_used(t: Dictionary, hint := "") -> Dictionary:
	var grants: Array = t.get("grants", [])
	if grants.is_empty():
		return {}
	for g in grants:
		if hint != "" and String(g.get("kind", "")) == hint:
			return g
	return grants[0]


## 印 log 用（只有張數、種類、到期、哪來的；不印 grant id）。
static func describe(t: Dictionary) -> String:
	if t.is_empty():
		return "沒有免費重置券"
	var end := "沒寫到期"
	if float(t.get("ends_at", 0.0)) > 0.0:
		end = Time.get_datetime_string_from_unix_time(int(t.ends_at), true) + " UTC 到期"
	var ids := PackedStringArray()
	for g in t.get("grants", []):
		if String(g.get("id", "")) != "":
			ids.append(String(g.id))   # 清單那檔的 id（我們自己取的，例如 2026-11-full），不是 Anthropic 的 grant id
	return "免費重置券 ×%d %s %s（%s%s）" % [int(t.get("count", 1)), String(t.get("type", "")), end, String(t.get("source", "?")),
		(" " + ",".join(ids)) if not ids.is_empty() else ""]


# ---------------------------------------------------------------- 規則與字

## 手上有沒有券（ends_at 沒寫 = 不會過期）。
static func held(t: Dictionary, now: float) -> bool:
	return not t.is_empty() and int(t.get("count", 0)) > 0 and (float(t.get("ends_at", 0.0)) <= 0.0 or float(t.ends_at) > now)


## 快到期了嗎（最後 REMIND_WINDOW_SEC）：券一閃一閃。
static func urgent(t: Dictionary, now: float) -> bool:
	return held(t, now) and float(t.ends_at) > 0.0 and float(t.ends_at) - now <= REMIND_WINDOW_SEC


## 繞一圈的第 u（0→1）刻：home / home_rot = 插在窩裡的中心與角度；lift = 順著券的方向拔出草的那一點；c / r = 軌道（扁圓）的中心與半徑（World）。
## 拔出來、插回去那兩段 in_grass = true（窩前緣草堆照樣蓋住券的下緣）。depth：+1 她正前面、−1 她正後面、0 在她左右兩邊或還沒上軌道。
## face：券面朝外繞（像月亮），左右兩端轉成側面（≈ 0）、到她後面看到的是背面（負 = 左右翻過來）——前後層就在券最薄的那一刻換，
## 她胖到貼著視窗邊、軌道右端還壓在她身上時也看不出跳一下。
## 起飛、降落各有一小段從 lift 滑上／滑下軌道；角度慢起慢停（中間最快），上下軌道時都在她前面。
static func orbit_pose(u: float, home: Vector2, home_rot: float, lift: Vector2, c: Vector2, r: Vector2) -> Dictionary:
	if u < ORBIT_OUT:
		return {"pos": home.lerp(lift, ease(u / ORBIT_OUT, 0.4)), "rot": home_rot, "depth": 0.0, "face": 1.0, "in_grass": true}
	if u > 1.0 - ORBIT_IN:
		return {"pos": lift.lerp(home, ease((u - 1.0 + ORBIT_IN) / ORBIT_IN, 2.2)), "rot": home_rot, "depth": 0.0, "face": 1.0, "in_grass": true}
	var v := (u - ORBIT_OUT) / (1.0 - ORBIT_OUT - ORBIT_IN)
	var a := ORBIT_START + TAU * (0.5 - 0.5 * cos(PI * v))
	var w := smoothstep(0.0, 0.18, v) * (1.0 - smoothstep(0.82, 1.0, v))
	return {
		"pos": lift.lerp(c + Vector2(cos(a), sin(a)) * r, w),
		"rot": lerp_angle(home_rot, deg_to_rad(ORBIT_TILT_DEG - ORBIT_BANK_DEG * sin(a)), w),
		"depth": sin(a) * w,
		"face": lerpf(1.0, sin(a), w),
		"in_grass": false,
	}


## 氣泡第一排：「免費全額度重置券 ×1」（依種類；好幾種混著就「免費重置券 ×2」，下面一張一排）。
static func title(t: Dictionary) -> String:
	var n := int(t.get("count", 1))
	match String(t.get("type", "")):
		"full":
			return Lang.t("免費全額度重置券 ×%d") % n
		"session":
			return Lang.t("免費 5 小時重置券 ×%d") % n
		"weekly":
			return Lang.t("免費 Weekly 重置券 ×%d") % n
		"fable":
			return Lang.t("免費 Fable 重置券 ×%d") % n
	return Lang.t("免費重置券 ×%d") % n


## 氣泡標題下面一張 grant 一排（每排後面一顆「已經用過了」，Main）：只有一張 → 「到期 ⏳ 19d 5h」（沒寫到期就空白）；
## 好幾張 → 「全額度 · 到期 ⏳ 19d 5h」「Fable · 到期 ⏳ 108d 7h」，要撞到上限才能用的多「· 撞到上限才能用」（只有一張時 Main 另外一排寫）。
static func detail_lines(t: Dictionary, now: float) -> PackedStringArray:
	var out := PackedStringArray()
	for g in t.get("grants", []):
		out.append(grant_line(t, g, now))
	return out


static func grant_line(t: Dictionary, g: Dictionary, now: float) -> String:
	var many := (t.get("grants", []) as Array).size() > 1
	var parts := PackedStringArray()
	if many:
		var k := kind_name(String(g.get("kind", "")))
		if int(g.get("count", 1)) > 1:
			k += " ×%d" % int(g.count)
		parts.append(k)
	var e := expiry_text(g, now)
	if e != "":
		parts.append(e)
	if many and bool(g.get("needs_limit", false)):
		parts.append(Lang.t("撞到上限才能用"))
	return " · ".join(parts)


static func kind_name(kind: String) -> String:
	match kind:
		"full":
			return Lang.t("全額度")
		"session":
			return Lang.t("5 小時")
		"weekly":
			return "Weekly"
		"fable":
			return "Fable"
	return Lang.t("重置券")


## 氣泡第二排：「到期 ⏳ 19d 5h」；不到一天 h:mm:ss；沒寫到期回 ""。
static func expiry_text(t: Dictionary, now: float) -> String:
	var end := float(t.get("ends_at", 0.0))
	if end <= 0.0:
		return ""
	var sec := maxi(int(end - now), 0)
	if sec >= 86400:
		return Lang.t("到期 ⏳ %dd %dh") % [sec / 86400, sec % 86400 / 3600]
	return Lang.t("到期 ⏳ %s") % PyCompat.hmmss(sec)


## 券實際有畫的範圍（貼圖 px，以貼圖中心為原點）：正式圖周圍有留白，叼的位置、點擊範圍都照這個算。
static func body_rect(tex: Texture2D) -> Rect2:
	var size := tex.get_size()
	var img := tex.get_image()
	var used := Rect2(Vector2.ZERO, size)
	if img != null:
		if img.is_compressed():
			img.decompress()
		var r := img.get_used_rect()
		if r.has_area():
			used = Rect2(r)
	return Rect2(used.position - size / 2.0, used.size)


## 正式圖（ART_PROMPTS 第十四批 reset_ticket.png）還沒畫好前的替身：金色票券、兩側半圓缺口、右邊撕線隔出票根、中間一個 ↻。
static func standin() -> Texture2D:
	if _standin == null:
		_standin = JuiceFx._raster(STANDIN, _ticket_px)
	return _standin


## p 以畫布中心為原點。券 104×56、圓角 8、外框 3.2。
static func _ticket_px(p: Vector2) -> Color:
	var half := Vector2(52.0, 28.0)
	var q := p.abs() - half + Vector2(8.0, 8.0)
	var rect := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 8.0
	var notch := minf(p.distance_to(Vector2(-half.x, 0.0)), p.distance_to(Vector2(half.x, 0.0))) - 9.0
	var d := maxf(rect, -notch)   # 圓角矩形挖掉兩個半圓
	if d > 0.0:
		return Color(0, 0, 0, 0)
	if d > -3.2:
		return INK
	var perf_x := 22.0
	if absf(p.x - perf_x) < 1.3 and fposmod(p.y + 2.0, 7.0) < 3.6:
		return INK.lerp(GOLD_SHADE, 0.35)   # 撕線
	if _arrow(p - Vector2(-14.0, 0.0)):
		return INK
	var base := STUB if p.x > perf_x else GOLD
	if p.y > half.y - 10.0:
		base = GOLD_SHADE if p.x <= perf_x else STUB.lerp(GOLD_SHADE, 0.5)   # 下緣一條陰影
	if Vector2((p.x + 36.0) / 9.0, (p.y + 15.0) / 4.0).length() <= 1.0:
		return SHINE   # 左上一點反光
	return base


## ↻：半徑 12、粗 4.4 的圓環，頂端偏右缺一段，缺口左端接一個順時針的箭頭。
static func _arrow(v: Vector2) -> bool:
	var r := v.length()
	var ang := fposmod(atan2(v.y, v.x), TAU)   # y 往下：角度增加 = 畫面上順時針；-90°（270°）是正上方
	var gap_from := deg_to_rad(262.0)
	var gap_to := deg_to_rad(320.0)
	if absf(r - 12.0) <= 2.2 and not (ang > gap_from and ang < gap_to):
		return true
	# 箭頭：底邊在圓環 gap_from 那點、沿徑向 ±6.5，尖端順時針往前 8
	var c := Vector2(cos(gap_from), sin(gap_from)) * 12.0
	var radial := Vector2(cos(gap_from), sin(gap_from))
	var tangent := Vector2(-sin(gap_from), cos(gap_from))
	var a := c + radial * 6.5
	var b := c - radial * 6.5
	var tip := c + tangent * 8.0
	return _in_tri(v, a, b, tip)


static func _in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := (p - b).cross(a - b)
	var d2 := (p - c).cross(b - c)
	var d3 := (p - a).cross(c - a)
	var neg := d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var pos := d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (neg and pos)
