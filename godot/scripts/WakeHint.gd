class_name WakeHint
extends RefCounted
## 待機畫面（蓋被子睡覺的雞，Main._begin_session_wait）上面那句提示：還沒讀到第一筆 session % 時，告訴玩家要做什麼她才會醒
## （2026-12-04 上架計畫：第一次開要零設定、10 秒內醒來；找不到 Claude Code、沒登入不能只是一直睡）。
## SessionUsage.hint 給原因，這裡換成一句話＋ⓘ 的說明（David 11-21：遊戲裡的字 TL;DR，細節收進 ⓘ，滑過去才出來）。
## 字都是中文原句（翻譯鍵），英文在 i18n/en.json。原因：
##   ""          還沒結果（剛開，正常的話一秒內就讀到、她就醒了）
##   "none"      這台電腦沒有 Claude Code（沒有憑證、也沒有 ~/.claude 資料夾）
##   "no_login"  有 Claude Code、沒登入（沒有憑證檔、憑證裡沒 OAuth token、macOS 鑰匙圈沒有那筆）；用 API key 的人也是這樣
##   "expired"   token 過期或被拒（很久沒開 Claude Code）：Claude Code 一開就會換新，SessionUsage 看憑證檔一變就重抓
##   "offline"   連不上（沒網路、DNS）；"server" 連上了但沒拿到（逾時、429、5xx、格式不對）：兩個同一句
##   "denied"    macOS 鑰匙圈不給讀
## WSL 裡的 Claude（另一條分支）：Windows 這邊沒有 ~/.claude 會先寫 "none"，等她吃到第一枚硬幣就醒（Main._on_count）；要更準就改 kind_for。

const LINES := {
	"": ["開一個 Claude session 叫醒這隻雞", ""],
	"expired": ["開一個 Claude session 叫醒這隻雞", "她跟著你的 Claude Code 用量走。在終端機打 claude、說句話，她幾秒內就醒。"],
	"none": ["沒找到 Claude Code：裝好登入就醒", "她吃的是這台電腦上 Claude Code 用掉的 token。裝好 Claude Code、在終端機打 claude 登入，幾秒內就醒，不用其他設定。"],
	"no_login": ["登入 Claude Code 叫醒這隻雞", "在終端機打 claude，照指示登入你的 Claude 帳號（Pro 或 Max）。用 API key 的話，Claude 第一次回覆她就醒，只是沒有 session %。"],
	"offline": ["連不上 Claude，重試中…", "她會自己再試，連上就醒，不用重開遊戲。"],
	"denied": ["允許讀取鑰匙圈，她才看得到用量", "macOS 問的是讀 Claude Code 的登入（只讀、不改）。重開遊戲會再問一次；選「永遠允許」以後就不問。"],
}
const INFO := " ⓘ"   # 有說明的那句後面加這個，滑過去出說明
## 別家（Codex、Grok Build、Antigravity、預設以外的 Claude 資料夾）的雞還在蓋被子時那句（Main 跟別家、CoopHen；2026-12-10）：
## 新電腦上選了 Codex、可是還沒裝（或裝了還沒用過，沒有 sessions/）時，以前也寫「開 Codex 叫醒這隻雞」，玩家開了 Codex 找不到東西開。
const AGENT_START := "開 %s 叫醒這隻雞"
const AGENT_MISSING := "還沒找到 %s：裝好、用一次就醒"
const AGENT_REFRESH_SEC := 3.0   # 等的時候多久重看一次那家的資料夾（剛裝好、第一次用：那句跟著換）


## SessionUsage 的原因 + Claude Code 的設定資料夾 → 提示的種類（LINES 的鍵）。只看資料夾在不在，不讀任何檔。
static func kind_for(reason: String, claude_dir: String) -> String:
	if reason == "no_login" and not DirAccess.dir_exists_absolute(claude_dir):
		return "none"
	if reason == "server":
		return "offline"
	return reason if LINES.has(reason) else ""


## 那句話（已翻好；有說明就帶 ⓘ）。
static func line(kind: String) -> String:
	var l: Array = LINES.get(kind, LINES[""])
	return Lang.t(l[0]) + (INFO if l[1] != "" else "")


## ⓘ 的說明（已翻好；"" = 沒有）。
static func tip(kind: String) -> String:
	var l: Array = LINES.get(kind, LINES[""])
	return Lang.t(l[1]) if l[1] != "" else ""


## 別家那隻雞等的時候那句（已翻好）：那家的資料夾這台電腦還沒有 → AGENT_MISSING，有了 → AGENT_START。只看資料夾在不在，不讀檔。
static func agent_line(service: String, dir: String) -> String:
	return Lang.t(AGENT_START if agent_found(service, dir) else AGENT_MISSING) % Accounts.long_name(service)


## 那家在這個資料夾留過紀錄了嗎（同 Accounts 認帳號的規則）：Codex 要有 sessions/、Grok、Antigravity 照它們的 detected；Claude 看資料夾在不在。
static func agent_found(service: String, dir: String) -> bool:
	if dir == "":
		return false
	match service:
		"codex":
			return CodexUsage.detected(dir)
		"grok":
			return GrokUsage.detected(dir)
		"antigravity":
			return AntigravityUsage.detected(dir)
	return DirAccess.dir_exists_absolute(dir)
