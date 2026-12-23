class_name Accounts
extends RefCounted
## 一個帳號一隻雞（2026-11-25 David：「each agent should be an individual animal (hen for now), with its own bars」）。
## 這支只管「這台電腦有哪些帳號」；雞是 Main（預設的 Claude 帳號 = 主視窗那隻）跟 CoopHen（其他每個帳號一個視窗）。
## 帳號 = 一個設定資料夾，玩家什麼都不用設：
##   Claude：預設的（$CLAUDE_CONFIG_DIR 或 ~/.claude）＋家目錄下 .claude-*／.claude_*／.claude2（`CLAUDE_CONFIG_DIR=~/.claude-work claude` 的用法），
##     裡面有登入（.credentials.json；Mac 在鑰匙圈）、.claude.json 或紀錄（projects/）才算——.claude-code-router 那種別的工具的資料夾不算。
##   Codex：預設的（--codex-dir、$CODEX_HOME 或 ~/.codex）＋家目錄下 .codex-*／.codex_*／.codex2，裡面有 sessions/ 才算。
##   Grok（2026-11-26）：預設的（--grok-dir、$GROK_HOME 或 ~/.grok）＋家目錄下 .grok-*／.grok_*／.grok2，裡面有 sessions/ 或 logs/unified.jsonl 才算。
##   Antigravity（2026-12-06）：預設的（--antigravity-dir、$ANTIGRAVITY_HOME 或 ~/.gemini/antigravity）＋ ~/.gemini 底下 antigravity-*／antigravity_*／antigravity2，
##     裡面有 brain/ 才算（AntigravityUsage.detected）。
## 字母：同一家照第一次看到的順序 A、B、C…，記在 window.json（account_letters）：之後多一個資料夾，舊的字母不會換。
## 名字：那家只有一個帳號就叫「Claude」「Codex」，兩個以上才帶字母（「Claude A」「Claude B」）。
## 同一個 Claude 帳號登在兩個資料夾（.claude.json 的 oauthAccount.accountUuid 一樣）只算一個：留預設的，不然留字母前面的。

const SERVICES := ["claude", "codex", "grok", "antigravity"]   # 排的順序
const NAMES := {"claude": "Claude", "codex": "Codex", "grok": "Grok", "antigravity": "Antigravity"}
## 選、叫醒那家的地方寫全名（設定頁那格、選擇畫面、「開 %s 叫醒這隻雞」）：2026-12-08 David，玩家會以為「Grok」是 X 上那個聊天機器人。
## 2026-12-12 (Boss / David clip review, brand rule: the product is "Grok Build", never bare "Grok"): the account label
## (usage pill "Grok Build: 92%", tooltips, the dress-up row) uses the full name too. The pill keeps its 120 px box and
## UsageBar._draw shrinks the text to fit (16 → 14 px for "Grok Build: 97%", 12 px for "Grok Build A: 100%"): nothing
## is cut off, and it is still shorter than "Antigravity A: 100%".
const LONG_NAMES := {"grok": "Grok Build"}
const TIPS := {"grok": "Grok 的終端機寫程式工具，不是 X 上的 Grok。"}   # 那家名字旁的 ⓘ（設定頁、選擇畫面）
const SOON := {}                                # 還沒接上的（2026-12-05 David 要設定頁先放一格）：灰的、寫「快來了」，不能勾。Antigravity 12-06 接上了，現在沒有
const MAX_HENS := 3                             # 一家最多幾隻（設定頁那家旁邊的 1／2／3）
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
## 羽毛色（2026-11-25 David：「Different Claude should have different hues of Orange. Same with Codex (purple blue) and Grok (black)」）：
## 照字母輪，A 是那家的 logo 色（Hen.CLAUDE_ORANGE／CODEX_PURPLE，同 11-23 兩隻雞的顏色）。著色器是「顏色 × 羽毛亮度」，
## 純黑會把陰影吃光：Grok 用幾種炭黑（2026-11-26 接上 GrokUsage）。Antigravity（2026-12-06 Boss）天藍青：跟 Claude 橘、Codex 藍紫、Grok 炭黑都分得開。
const FEATHERS := {
	"claude": ["#D97757", "#F08C2E", "#C4502A", "#F2A65A", "#E0603A", "#B8733F"],   # 珊瑚橘（logo）、橘、焦橘、杏、紅橘、銅
	"codex": ["#7A73F5", "#4A8DF0", "#A066F0", "#5B5FD6", "#6FB0F5", "#8A4FD8"],    # 藍紫（logo）、藍、紫、靛、天藍、深紫
	"grok": ["#3A3A42", "#52525C", "#2A2A30", "#64646E"],                            # 炭黑幾種
	"antigravity": ["#38BDF8", "#2DD4BF", "#22D3EE", "#34D399", "#0EA5E9", "#14B8A6"]}   # 天藍、青綠、水藍、薄荷、深天藍、深青

static var _uuid_cache := {}   # .claude.json 路徑 -> [mtime, uuid]


## 家目錄（TokenEngine.claude_dir、ResetTicket.claude_config_path 也用這個）：Windows 先看 USERPROFILE，其他平台先看 HOME。
## 2026-12-10：以前一律先看 HOME。Windows 上 Claude Code（Node 的 os.homedir）、Codex、Grok、Antigravity 都用 USERPROFILE，
## 有人為了 Git／MSYS 另外設了 HOME（指到別的資料夾）時，主視窗那隻就找不到 ~/.claude、一直說沒裝。
static func home_dir(os_name := OS.get_name()) -> String:
	var order := ["USERPROFILE", "HOME"] if os_name == "Windows" else ["HOME", "USERPROFILE"]
	for k in order:
		var h := OS.get_environment(k)
		if h != "":
			return h
	return ""


static func same_dir(a: String, b: String) -> bool:
	return norm(a) == norm(b)


static func norm(p: String) -> String:
	var n := p.replace("\\", "/").simplify_path().trim_suffix("/")
	return n.to_lower() if OS.get_name() == "Windows" else n


## 家目錄下名字是 base、base-*、base_*、base<數字> 的資料夾（隱藏的也看），照名字排。
static func _siblings(base: String, home := "") -> PackedStringArray:
	var out := PackedStringArray()
	if home == "":
		home = home_dir()
	var da := DirAccess.open(home) if home != "" else null
	if da == null:
		return out
	da.include_hidden = true
	var names := da.get_directories()
	names.sort()
	for n in names:
		var rest := n.substr(base.length())
		if n.begins_with(base) and (rest == "" or rest.begins_with("-") or rest.begins_with("_") or rest.is_valid_int()):
			out.append(home.path_join(n))
	return out


static func _has_dir(list: PackedStringArray, d: String) -> bool:
	for x in list:
		if same_dir(x, d):
			return true
	return false


## 這台電腦的 Claude 設定資料夾：預設的一定在第一個。home、default_dir 給測試用。
static func claude_dirs(home := "", default_dir := "") -> PackedStringArray:
	var out := PackedStringArray([default_dir if default_dir != "" else TokenEngine.claude_dir()])
	for d in _siblings(".claude", home):
		if _has_dir(out, d):
			continue
		if FileAccess.file_exists(d.path_join(".credentials.json")) or FileAccess.file_exists(d.path_join(".claude.json")) \
				or DirAccess.dir_exists_absolute(d.path_join("projects")):
			out.append(d)
	return out


## 這台電腦的 Codex 資料夾（有 sessions/ 的）：預設的（有的話）在第一個。
## only_default：只看預設的、不掃家目錄（--codex-dir 開發用：假資料夾不要跟真的 ~/.codex 一起冒出來）。
static func codex_dirs(default_home := "", home := "", only_default := false) -> PackedStringArray:
	var out := PackedStringArray()
	var def := default_home if default_home != "" else CodexUsage.default_home()
	if CodexUsage.detected(def):
		out.append(def)
	if only_default:
		return out
	for d in _siblings(".codex", home):
		if not _has_dir(out, d) and CodexUsage.detected(d):
			out.append(d)
	return out


## 那家的全名（LONG_NAMES；沒有就同 NAMES）。
static func long_name(service: String) -> String:
	return String(LONG_NAMES.get(service, NAMES.get(service, service)))


## 這台電腦的 Grok 資料夾（GrokUsage.detected 的）：預設的（有的話）在第一個。only_default 同 codex_dirs（--grok-dir）。
static func grok_dirs(default_home := "", home := "", only_default := false) -> PackedStringArray:
	var out := PackedStringArray()
	var def := default_home if default_home != "" else GrokUsage.default_home()
	if GrokUsage.detected(def):
		out.append(def)
	if only_default:
		return out
	for d in _siblings(".grok", home):
		if not _has_dir(out, d) and GrokUsage.detected(d):
			out.append(d)
	return out


## Antigravity 資料夾（AntigravityUsage.detected 的）：預設的（有的話）在第一個，再來 ~/.gemini 底下 antigravity-*／antigravity_*／antigravity2…
## （Antigravity 的資料夾在 .gemini 裡面，不在家目錄）。only_default 同 codex_dirs（--antigravity-dir）。
static func antigravity_dirs(default_home := "", home := "", only_default := false) -> PackedStringArray:
	var out := PackedStringArray()
	var def := default_home if default_home != "" else AntigravityUsage.default_home()
	if AntigravityUsage.detected(def):
		out.append(def)
	if only_default:
		return out
	if home == "":
		home = home_dir()
	if home == "":
		return out
	for d in _siblings("antigravity", home.path_join(".gemini")):
		if not _has_dir(out, d) and AntigravityUsage.detected(d):
			out.append(d)
	return out


## 這台電腦的帳號，照 Claude、Codex、Grok、Antigravity，各自照字母排：{id（"claude|<路徑>"）, service, dir, letter, order, label, main（預設的 Claude = 主視窗那隻）}。
## 新看到的資料夾給下一個字母，寫進 c.account_letters（c 有 window_path 就存檔）。home、預設資料夾給測試用。
static func list(c: AppConfig, home := "", claude_default := "", codex_default := "", grok_default := "", antigravity_default := "") -> Array:
	var store: Dictionary = c.account_letters if c != null else {}
	var cdef := claude_default if claude_default != "" else TokenEngine.claude_dir()
	if c != null and not c.reads_agents():   # Strict Privacy Mode / Pet-Only Mode: no folder scan; only the default Claude (fed by OpenTelemetry / by clicks)
		return [{"id": "claude|" + norm(cdef), "service": "claude", "dir": cdef, "letter": "A", "order": 0,
			"main": true, "label": long_name("claude")}]
	var xdef := codex_default if codex_default != "" else (c.codex_home() if c != null else "")
	var gdef := grok_default if grok_default != "" else (c.grok_home() if c != null else "")
	var adef := antigravity_default if antigravity_default != "" else (c.antigravity_home() if c != null else "")
	var found := []
	for d in claude_dirs(home, cdef):
		found.append(["claude", d])
	for d in codex_dirs(xdef, home, c != null and c.codex_dir != ""):   # --codex-dir／--grok-dir：只看假資料夾
		found.append(["codex", d])
	for d in ([] if AppConfig.demo() else Array(grok_dirs(gdef, home, c != null and c.grok_dir != ""))):   # 試玩版沒有 Grok（David 12-04）
		found.append(["grok", d])
	for d in antigravity_dirs(adef, home, c != null and c.antigravity_dir != ""):   # --antigravity-dir：只看假資料夾；試玩版也有（Boss 12-06）
		found.append(["antigravity", d])
	var dirty := false
	var out := []
	for f in found:
		var key := "%s|%s" % [f[0], norm(f[1])]
		if not store.has(key):
			store[key] = _next_letter(store, f[0])
			dirty = true
		var letter := String(store[key])
		out.append({"id": key, "service": f[0], "dir": f[1], "letter": letter, "order": LETTERS.find(letter),
			"main": f[0] == "claude" and same_dir(f[1], cdef), "label": ""})
	out.sort_custom(_less)
	out = _drop_dups(out)
	for s in SERVICES:
		var mine := out.filter(func(a): return a.service == s)
		for a in mine:
			a.label = long_name(s) if mine.size() == 1 else "%s %s" % [long_name(s), a.letter]
	if dirty and c != null and c.window_path != "":
		c.save_window()
	return out


## 這一版有哪幾家（試玩版沒有 Grok，同 list；Antigravity 兩版都有）：選擇畫面、設定頁那幾排照這個順序。
static func services() -> Array:
	return SERVICES.filter(func(s): return s != "grok" or not AppConfig.demo())


## 那家預設的資料夾：還找不到帳號時，那隻雞看這裡、等它出現。
static func default_dir(c: AppConfig, service: String) -> String:
	match service:
		"codex":
			return c.codex_home() if c != null else CodexUsage.default_home()
		"grok":
			return c.grok_home() if c != null else GrokUsage.default_home()
		"antigravity":
			return c.antigravity_home() if c != null else AntigravityUsage.default_home()
	return TokenEngine.claude_dir()


## 這台電腦找得到這家嗎（list 的結果裡有、資料夾也真的在）：選擇畫面的「找到了」、預設勾不勾、設定頁的「這台電腦沒有」。
## Claude 預設的資料夾 list 一定會列（主視窗那隻一直都在），所以要看資料夾在不在。
static func found(accounts: Array, service: String) -> bool:
	for a in accounts:
		if a.service == service and (a.has("demo") or DirAccess.dir_exists_absolute(String(a.dir))):
			return true
	return false


## 要有雞的帳號（2026-12-04 David：玩家選用哪幾家，Claude 也可以不要），照 list 的順序（Claude → Codex → Grok → Antigravity，同一家照字母）。
## Main 讓第一隻住主視窗（蛋、收藏、≡ 都在她那裡），其他各一個 CoopHen。回傳的是複本（名字照那家幾隻重取）。
##   c.agents[家] = false：整家沒有雞。沒有那個鍵（沒選過）：這台電腦找得到才有。
##   幾隻 = count（2026-12-05 David：設定頁 1／2／3，預設 1）：照字母前幾個帳號；帳號不夠就給佔位的（placeholder，蓋被子等那個資料夾出現）。
##   名字：那家一隻就叫「Codex」，兩隻以上帶字母（「Codex A」「Codex B」）。
## 一隻都沒有（不該發生：選擇畫面、設定頁都留至少一隻）由 Main 退回預設的 Claude。c = null（測試）：找到的全部都有。
static func hens(c: AppConfig, accounts: Array) -> Array:
	if c != null and c.pet_only:   # Pet-Only Mode: no agent has a hen; the one pet lives in the main window
		return []
	if c != null and c.strict_privacy:   # Strict Privacy Mode: one hen, the default Claude; no other agent's folder is read
		return accounts.filter(func(a): return a.service == "claude" and a.get("main", false)).map(func(a): return a.duplicate())
	var out := []
	for s in services():
		var mine := accounts.filter(func(a): return a.service == s)
		if c == null:
			out.append_array(mine)
			continue
		if c.agents.get(s, true) == false or (mine.is_empty() and c.agents.get(s, false) != true):
			continue
		var n := count(c, s)
		var picked := mine.slice(0, n)
		var used := picked.map(func(a): return String(a.letter))
		for i in range(picked.size(), n):
			var p := placeholder(c, s, i)
			var k := i
			while LETTERS[k] in used:
				k += 1
			p.letter = LETTERS[k]
			p.order = k
			used.append(p.letter)
			picked.append(p)
		for a in picked:
			var h: Dictionary = a.duplicate()
			h.label = long_name(s) if n == 1 else "%s %s" % [long_name(s), h.letter]
			out.append(h)
	return out


## 那家要幾隻（設定頁的 1／2／3；沒設 = 1）。
static func count(c: AppConfig, service: String) -> int:
	return clampi(int(c.hen_count.get(service, 1)), 1, MAX_HENS) if c != null else 1


## 帳號不夠時先給的那隻：第 i 隻（0 起算）。第一隻看預設資料夾（id 跟之後真的找到時一樣）；
## 再來的看家目錄下 .codex2、.codex3（Claude：.claude2…；_siblings 本來就會掃到）——玩家用別的名字（.codex-work）也行，找到了就換成真的那個。
## Antigravity 的在 ~/.gemini 底下：.gemini/antigravity2、antigravity3（antigravity_dirs 掃得到）。
static func placeholder(c: AppConfig, service: String, i := 0) -> Dictionary:
	var d := default_dir(c, service)
	if i > 0:
		d = home_dir().path_join(".gemini/antigravity%d" % (i + 1)) if service == "antigravity" else home_dir().path_join(".%s%d" % [service, i + 1])
	return {"id": "%s|%s" % [service, norm(d)], "service": service, "dir": d, "letter": LETTERS[i], "order": i,
		"main": false, "label": long_name(service), "placeholder": true}


## 那個帳號的羽毛色：照字母（order 0 = A）在那家的色盤上輪。
static func feather(service: String, order: int) -> Color:
	var pal: Array = FEATHERS.get(service, FEATHERS["claude"])
	return Color(String(pal[posmod(order, pal.size())]))


static func _less(x: Dictionary, y: Dictionary) -> bool:
	if x.service != y.service:
		return SERVICES.find(x.service) < SERVICES.find(y.service)
	return int(x.order) < int(y.order)


static func _next_letter(store: Dictionary, service: String) -> String:
	var used := {}
	for k in store:
		if String(k).begins_with(service + "|"):
			used[String(store[k])] = true
	for ch in LETTERS:
		if not used.has(ch):
			return ch
	return "?"


## 同一個 Claude 帳號登在好幾個資料夾：留預設的，不然留字母前面的（list 已經照字母排好）。
static func _drop_dups(list: Array) -> Array:
	var claude := list.filter(func(a): return a.service == "claude")
	if claude.size() < 2:
		return list
	var seen := {}
	var drop := {}
	var ordered := claude.filter(func(a): return a.main) + claude.filter(func(a): return not a.main)
	for a in ordered:
		var u := uuid_of(claude_json(a.dir, a.main))
		if u == "":
			continue
		if seen.has(u):
			drop[a.id] = true
		seen[u] = true
	return list.filter(func(a): return not drop.has(a.id))


## 那個 Claude 資料夾的設定檔：預設資料夾（沒設 CLAUDE_CONFIG_DIR）是家目錄那份 ~/.claude.json（同 ResetTicket），其他的在資料夾裡。
static func claude_json(dir: String, is_default: bool) -> String:
	if is_default and OS.get_environment("CLAUDE_CONFIG_DIR") == "":
		return dir.get_base_dir().path_join(".claude.json")
	return dir.path_join(".claude.json")


## 那個設定檔登入的帳號（oauthAccount.accountUuid）；讀不到回 ""。檔案沒變就用上次的（預設那份可能好幾 MB）。
static func uuid_of(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var mt := FileAccess.get_modified_time(path)
	var cached = _uuid_cache.get(path)
	if cached is Array and int(cached[0]) == mt:
		return String(cached[1])
	var re := RegEx.create_from_string("\"oauthAccount\"\\s*:\\s*\\{[^}]*?\"accountUuid\"\\s*:\\s*\"([^\"]+)\"")
	var m := re.search(FileAccess.get_file_as_string(path))
	var u := m.get_string(1) if m != null else ""
	_uuid_cache[path] = [mt, u]
	return u
