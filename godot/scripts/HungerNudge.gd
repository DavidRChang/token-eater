class_name HungerNudge
extends RefCounted
## 「別浪費」提醒（2026-12-08 David，點子來自 sleepytoken：訂閱重置時額度常常還沒用完）：
## 每週（Grok 月繳 = 每月）額度再 24 小時內重置、還剩 10% 以上 → 雞冒「餓了」的泡泡（硬幣＋紅色「!」），
## 滑鼠移上去：「再餵我一點代幣！每週額度還剩 x% · y 小時後重置」。
## 醒著、閒著 = 漫畫對話框；睡著（額度用完打盹、蓋被子等 session）= 作夢的雲。泡泡在 Hen（_hungry_*）、FxShape（"think" 的 feed）。
## 這裡只有純函式（now 由呼叫的人給，測試好寫）。pct = 已用的百分比（0–100）；resets_at = unix 秒，0 = 不知道。

const WINDOW_SEC := 86400.0     # 重置前多久開始提醒
const MIN_LEFT := 10.0          # 至少還剩這麼多 % 才提醒（快用完就不吵）
const WEEK_MIN := 10080         # 一週的分鐘數：比這短的視窗（5 小時）不提醒
const MONTH_MIN := 43200        # Grok 月繳（GrokUsage.MONTH_MIN）


## 這個視窗現在該不該提醒。w = {pct, resets_at, minutes}（各家 usage 的 long 視窗；Claude 主雞沒有 minutes = 一週）。
static func should_nudge(pct: float, resets_at: float, minutes: int, now: float) -> bool:
	if minutes < WEEK_MIN or resets_at <= now:
		return false
	return resets_at - now < WINDOW_SEC and 100.0 - pct >= MIN_LEFT


static func wants(w: Dictionary, now: float) -> bool:
	if not w.has("pct"):
		return false
	return should_nudge(float(w["pct"]), float(w.get("resets_at", 0.0)), int(w.get("minutes", 0)), now)


## 還剩幾 %（整數，往下取：寧可少講）。
static func left_pct(pct: float) -> int:
	return clampi(int(floor(100.0 - pct)), 0, 100)


## 還有幾小時重置（往上取，最少 1）。
static func hours_left(resets_at: float, now: float) -> int:
	return maxi(int(ceil((resets_at - now) / 3600.0)), 1)


## 滑鼠移上去的那句（已翻譯）。
static func tip_text(pct: float, resets_at: float, minutes: int, now: float) -> String:
	var key := "再餵我一點代幣！\n每月額度還剩 %d%% · %d 小時後重置" if minutes >= MONTH_MIN else "再餵我一點代幣！\n每週額度還剩 %d%% · %d 小時後重置"
	return Lang.t(key) % [left_pct(pct), hours_left(resets_at, now)]


static func tip_of(w: Dictionary, now: float) -> String:
	return tip_text(float(w.get("pct", 0.0)), float(w.get("resets_at", 0.0)), int(w.get("minutes", WEEK_MIN)), now)
