class_name AutoRetryMac
extends RefCounted
## macOS 的「自動繼續 Claude」（2026-11-16 David/Daniel：Mac 直接內附 claude-auto-retry）。
## 遊戲裡附 claude-auto-retry 0.7.3（MIT，third_party/claude-auto-retry；打包版在 res://bundle/claude-auto-retry）。
## 玩家打開開關、按「允許」之後（在背景執行緒跑，Main 等結果）：
##   1. 打包版先把整包複製到資料夾（~/Library/Application Support/Token Eater/claude-auto-retry）：
##      它會在 ~/.zshrc 寫一段 claude() 包裝、指向這份 src/launcher.js 的絕對路徑，所以要放在固定、不會跟著遊戲更新搬走的地方。
##      （遊戲刪掉、檔案不見了也沒事：那段包裝看到 launcher 不在就直接跑原本的 claude。）
##   2. 用玩家的登入 shell（zsh / bash，-ilc：讀 .zprofile 跟 .zshrc，nvm、Homebrew 的 PATH 才找得到；GUI 程式自己的 PATH 沒有）
##      看 node（要 18 以上）、tmux、brew。沒 node → 叫玩家去 nodejs.org；沒 tmux 又沒 brew → 叫玩家先裝 Homebrew。
##   3. `node <那份>/bin/cli.js install`：沒 tmux 就 brew install tmux，再在 ~/.zshrc（有 .bashrc 的也一起）加那段包裝。
##   絕不跑 install-hook（設定檔不是合法 JSON 時會整個覆蓋掉）、install-timer（launchd）。
## 關掉開關：`node …/cli.js uninstall`（拿掉那段包裝；tmux 留著）。
## 只管終端機裡打的 claude：VS Code 擴充、Claude 桌面版都不經過 shell，不在範圍內。

const DIR_NAME := "claude-auto-retry"
const NODE_URL := "https://nodejs.org/"
const BREW_URL := "https://brew.sh/"
const NODE_MIN := 18


## 遊戲附的那份：打包版 res://bundle/claude-auto-retry，開發期 repo 的 third_party/claude-auto-retry。
static func source_dir() -> String:
	if AppConfig.shipped():
		return "res://bundle/" + DIR_NAME
	return AppConfig.repo_root().path_join("third_party").path_join(DIR_NAME)


## 實際裝在哪（.zshrc 那段指向這裡）：打包版 = 使用者資料夾裡的複本；開發期直接用 repo 那份。
static func install_dir() -> String:
	return AppConfig.data_dir().path_join(DIR_NAME) if AppConfig.shipped() else source_dir()


## 玩家的登入 shell：只接受 zsh、bash（fish 要手動設定，claude-auto-retry 自己也不自動裝）；不支援回 ""。
static func login_shell() -> String:
	var sh := OS.get_environment("SHELL")
	if sh == "":
		sh = "/bin/zsh"   # macOS 10.15 起的預設
	return sh if (sh.ends_with("/zsh") or sh.ends_with("/bash")) else ""


## 裝起來：回 {ok, error（給玩家看，已翻好）, need_node（缺 Node：Main 給一顆開 nodejs.org 的按鈕）}。在背景執行緒跑。
static func setup(dry_run: bool) -> Dictionary:
	var sh := login_shell()
	if sh == "":
		return _fail(Lang.t("只支援 zsh 或 bash（你的 shell：%s）") % OS.get_environment("SHELL"))
	var dir := install_dir()
	if dir.contains("'"):
		return _fail(Lang.t("遊戲資料夾的路徑有單引號，沒辦法安裝"))
	if AppConfig.shipped() and not copy_tree(source_dir(), dir):
		return _fail(Lang.t("複製 claude-auto-retry 失敗"))
	var probe := run(sh, "echo \"TE_NODE=$(node -v 2>/dev/null)\"; echo \"TE_TMUX=$(tmux -V 2>/dev/null)\"; echo \"TE_BREW=$(command -v brew 2>/dev/null)\"")
	var have := parse_probe(String(probe.out))
	print("[auto] mac 檢查：node %d、tmux %s、brew %s" % [have.node, have.tmux, have.brew])
	if int(have.node) < NODE_MIN:
		var r := _fail(Lang.t("需要 Node.js %d 以上（nodejs.org）") % NODE_MIN)
		r["need_node"] = true
		return r
	if not have.tmux and not have.brew:
		return _fail(Lang.t("需要 tmux：先裝 Homebrew（brew.sh），再打開一次"))
	var cmd := install_command(sh, dir, "install")
	if dry_run:
		print("[auto] (dry run) %s -ilc %s" % [sh, cmd])
		return {"ok": true, "error": "", "need_node": false}
	var res := run(sh, cmd)
	print("[auto] claude-auto-retry install → %d\n%s" % [res.code, res.out])
	if int(res.code) != 0:
		return _fail(Lang.t("安裝失敗：%s") % _last_line(String(res.out)))
	return {"ok": true, "error": "", "need_node": false}


## 拿掉（開關關掉）：只有裝過那份還在才跑；回 {ok, error}。
static func teardown(dry_run: bool) -> Dictionary:
	var sh := login_shell()
	var dir := install_dir()
	if sh == "" or dir.contains("'") or not FileAccess.file_exists(dir.path_join("bin").path_join("cli.js")):
		return {"ok": true, "error": ""}
	var cmd := install_command(sh, dir, "uninstall")
	if dry_run:
		print("[auto] (dry run) %s -ilc %s" % [sh, cmd])
		return {"ok": true, "error": ""}
	var res := run(sh, cmd)
	print("[auto] claude-auto-retry uninstall → %d\n%s" % [res.code, res.out])
	return {"ok": int(res.code) == 0, "error": "" if int(res.code) == 0 else _last_line(String(res.out))}


## 給 shell 的那一行：SHELL 明講（cli.js 看 $SHELL 決定改 .zshrc 還是 .bashrc；GUI 程式的環境不一定有），路徑單引號包起來。
static func install_command(sh: String, dir: String, verb: String) -> String:
	return "export SHELL='%s'; node '%s' %s 2>&1" % [sh, dir.path_join("bin").path_join("cli.js"), verb]


## 檢查那幾行輸出：{node: 主版本（沒有 = 0）, tmux: bool, brew: bool}。.zshrc 自己印的雜訊不影響（只看 TE_ 開頭的行）。
static func parse_probe(text: String) -> Dictionary:
	var r := {"node": 0, "tmux": false, "brew": false}
	for line in text.split("\n", false):
		var l := line.strip_edges()
		if l.begins_with("TE_NODE="):
			var v := l.trim_prefix("TE_NODE=").trim_prefix("v")
			if v.get_slice(".", 0).is_valid_int():
				r.node = int(v.get_slice(".", 0))
		elif l.begins_with("TE_TMUX="):
			r.tmux = l.trim_prefix("TE_TMUX=").begins_with("tmux")
		elif l.begins_with("TE_BREW="):
			r.brew = l.trim_prefix("TE_BREW=") != ""
	return r


## 用登入 + 互動 shell 跑一行（讀得到玩家的 PATH）；stdin 是空的，.zshrc 要問問題也只會讀到 EOF。
static func run(sh: String, cmd: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(sh, ["-ilc", cmd], out, true)
	return {"code": code, "out": "\n".join(PackedStringArray(out))}


## 整包複製（res:// 的 pck 也能列目錄）；已經有的覆蓋。
static func copy_tree(from: String, to: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(to) != OK:
		return false
	var d := DirAccess.open(from)
	if d == null:
		return false
	for f in d.get_files():
		var bytes := FileAccess.get_file_as_bytes(from.path_join(f))
		var w := FileAccess.open(to.path_join(f), FileAccess.WRITE)
		if w == null:
			return false
		w.store_buffer(bytes)
		w.close()
	for sub in d.get_directories():
		if not copy_tree(from.path_join(sub), to.path_join(sub)):
			return false
	return true


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "need_node": false}


static func _last_line(text: String) -> String:
	var lines := text.strip_edges().split("\n", false)
	return lines[lines.size() - 1].strip_edges() if not lines.is_empty() else "?"
