# 由 Godot（WinPassthrough.gd）以 OS.execute_with_pipe 啟動的常駐小幫手：
# 從 stdin 逐行讀 "1"/"0"，替指定 HWND 加上／拿掉 WS_EX_TRANSPARENT（整窗滑鼠穿透到底下任何 app）。
# "set <hwnd> 1|0"（2026-12-17）：同上，改指名的那個視窗——整個遊戲只開一個小幫手，主視窗跟每隻 CoopHen 都走這行。
# "top"：把視窗拉到所有置頂視窗的最上面、不搶焦點（SetWindowPos HWND_TOPMOST + SWP_NOACTIVATE，只改 z 順序；合成時母雞要蓋過收藏頁，
# 2026-10-18）。"top <hwnd>"：同樣拉另一個視窗（合成的材料那個透明視窗要在母雞上面）。照收到的順序做，後拉的在上面。
# "focus <pid> <資料夾名>"（2026-11-27，Clawd on Desk 研究：「?」冒出來時點雞跳到在等你的那個 Claude）：
# 從 Claude 的行程往上找祖先（claude.exe ← 終端機／VS Code …），挑祖先擁有的頂層視窗拉到前面；
# 標題有那個 session 的資料夾名的優先（VS Code 好幾個視窗都屬於同一個 Code.exe）。祖先裡沒有視窗（Windows Terminal 的
# 預設終端機接手：殼的父行程是 explorer）就退而找 Windows Terminal 的視窗。"find <pid> <資料夾名>"：只挑不拉，印「hwnd 標題」（測試用）。
# Godot 的 window_move_to_foreground 是 SetForegroundWindow：玩家剛點的不是我們的視窗時會被 Windows 擋掉。
# WS_EX_TRANSPARENT 單獨設對別的程式無效（實測 WindowFromPoint 仍回我們），要搭 WS_EX_LAYERED 才穿得過去；
# LAYERED 加上後得呼叫 SetLayeredWindowAttributes（alpha 255）視窗才會顯示，實測 DWM 的每像素透明背景仍保留。
# Godot 自己的 WINDOW_FLAG_MOUSE_PASSTHROUGH 在 Windows 只回 HTTRANSPARENT，只對同一個程式的視窗有效，
# 穿不到 Chrome 之類的別的程式，所以要自己改 ex-style。stdin 關閉即結束。
param([Parameter(Mandatory = $true)][int64]$Hwnd, [int]$ParentPid = 0)
Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class ExStyle {
	[DllImport("user32.dll", SetLastError = true)] static extern IntPtr GetWindowLongPtrW(IntPtr h, int i);
	[DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowLongPtrW(IntPtr h, int i, IntPtr v);
	[DllImport("user32.dll", SetLastError = true)] static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
	[DllImport("user32.dll", SetLastError = true)] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
	const int GWL_EXSTYLE = -20; const long WS_EX_TRANSPARENT = 0x20; const long WS_EX_LAYERED = 0x80000; const uint LWA_ALPHA = 2;
	const uint SWP_NOSIZE = 0x1; const uint SWP_NOMOVE = 0x2; const uint SWP_NOACTIVATE = 0x10;
	public static void Top(IntPtr h) {
		SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE);   // -1 = HWND_TOPMOST
	}
	public static void Set(IntPtr h, bool on) {
		long ex = GetWindowLongPtrW(h, GWL_EXSTYLE).ToInt64();
		bool hadLayered = (ex & WS_EX_LAYERED) != 0;
		ex |= WS_EX_LAYERED;   // 每次都補：Godot 改視窗 style 時可能把它洗掉
		ex = on ? (ex | WS_EX_TRANSPARENT) : (ex & ~WS_EX_TRANSPARENT);
		SetWindowLongPtrW(h, GWL_EXSTYLE, new IntPtr(ex));
		if (!hadLayered) SetLayeredWindowAttributes(h, 0, 255, LWA_ALPHA);
	}
}
public static class Jump {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	struct PE32 { public uint dwSize; public uint cntUsage; public uint th32ProcessID; public IntPtr th32DefaultHeapID; public uint th32ModuleID;
		public uint cntThreads; public uint th32ParentProcessID; public int pcPriClassBase; public uint dwFlags;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExeFile; }
	delegate bool EnumProc(IntPtr h, IntPtr l);
	[DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snap, ref PE32 e);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snap, ref PE32 e);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
	[DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
	[DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
	[DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
	[DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
	[DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
	[DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
	[DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
	[DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool attach);
	[DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
	// 祖先找到這些就停（它們的視窗不是那個 Claude 的：檔案總管、系統行程）
	static readonly string[] STOP = { "explorer.exe", "svchost.exe", "services.exe", "wininit.exe", "winlogon.exe", "sihost.exe", "userinit.exe", "runtimebroker.exe" };
	// 傳統主控台視窗屬於 conhost（是殼的子行程，不在祖先裡）
	static readonly string[] HOSTS = { "conhost.exe", "openconsole.exe" };
	public static uint Skip = 0;   // 遊戲本身（AutoContinue 從遊戲開的終端機，遊戲會在祖先裡）

	// 挑視窗：祖先（含它們的 conhost）擁有的、看得到的、沒有 owner 的、有標題的頂層視窗；
	// 分數 = 標題的一段（" - " 切開）就是資料夾名 +1000、標題含資料夾名 +500、越近的祖先越好、被 DWM 藏起來的（別的虛擬桌面、UWP 殼）扣分；
	// 同分取 z 順序最上面的。祖先都沒有視窗 → 找 Windows Terminal 的視窗（標題含資料夾名或 Claude 的優先）。
	public static IntPtr Find(uint pid, string hint, out string title) {
		title = "";
		var parent = new Dictionary<uint, uint>(); var name = new Dictionary<uint, string>();
		IntPtr snap = CreateToolhelp32Snapshot(2, 0);   // TH32CS_SNAPPROCESS
		if (snap == new IntPtr(-1)) return IntPtr.Zero;
		try {
			var e = new PE32(); e.dwSize = (uint)Marshal.SizeOf(typeof(PE32));
			if (Process32FirstW(snap, ref e)) {
				do { parent[e.th32ProcessID] = e.th32ParentProcessID; name[e.th32ProcessID] = (e.szExeFile ?? "").ToLowerInvariant(); }
				while (Process32NextW(snap, ref e));
			}
		} finally { CloseHandle(snap); }
		uint self = (uint)System.Diagnostics.Process.GetCurrentProcess().Id;
		var rank = new Dictionary<uint, int>();
		uint cur = pid;
		for (int i = 0; i < 16 && name.ContainsKey(cur) && !rank.ContainsKey(cur); i++) {
			if (Array.IndexOf(STOP, name[cur]) >= 0) break;
			rank[cur] = i;
			cur = parent[cur];
		}
		if (rank.Count == 0) return IntPtr.Zero;   // 行程已經不在了
		foreach (var kv in parent) {
			if (rank.ContainsKey(kv.Value) && !rank.ContainsKey(kv.Key) && Array.IndexOf(HOSTS, name[kv.Key]) >= 0) rank[kv.Key] = rank[kv.Value];
		}
		IntPtr best = Pick(rank, name, hint, self, false, out title);
		if (best == IntPtr.Zero) best = Pick(rank, name, hint, self, true, out title);
		return best;
	}

	static IntPtr Pick(Dictionary<uint, int> rank, Dictionary<uint, string> name, string hint, uint self, bool terminal, out string title) {
		IntPtr best = IntPtr.Zero; int bestScore = int.MinValue; string bestTitle = "";
		EnumWindows((h, l) => {
			if (!IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true;   // 4 = GW_OWNER：對話框、工具視窗不要
			uint wp; GetWindowThreadProcessId(h, out wp);
			if (wp == self || wp == Skip) return true;
			int r = 0;
			if (terminal) {
				string n; if (!name.TryGetValue(wp, out n) || n != "windowsterminal.exe") return true;
			} else if (!rank.TryGetValue(wp, out r)) return true;
			var sb = new StringBuilder(512); GetWindowTextW(h, sb, 512); string t = sb.ToString();
			if (t.Length == 0) return true;
			int score = -r * 10;
			if (hint.Length > 0) {
				bool seg = false;
				foreach (var s in t.Split(new string[] { " - ", " — " }, StringSplitOptions.None)) {
					if (string.Equals(s.Trim(), hint, StringComparison.OrdinalIgnoreCase)) { seg = true; break; }
				}
				if (seg) score += 1000; else if (t.IndexOf(hint, StringComparison.OrdinalIgnoreCase) >= 0) score += 500;
			}
			if (terminal && (t.IndexOf("claude", StringComparison.OrdinalIgnoreCase) >= 0 || t.IndexOf("✳") >= 0)) score += 200;
			int cloaked = 0;
			if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) score -= 2000;   // 14 = DWMWA_CLOAKED
			if (score > bestScore) { bestScore = score; best = h; bestTitle = t; }
			return true;
		}, IntPtr.Zero);
		title = bestTitle;
		return best;
	}

	// 拉到前面：縮到工作列的先還原。玩家剛點了遊戲（前景是我們），先接上前景視窗的輸入佇列，SetForegroundWindow 才不會被擋。
	public static bool Focus(uint pid, string hint) {
		string t;
		IntPtr h = Find(pid, hint, out t);
		if (h == IntPtr.Zero) return false;
		if (IsIconic(h)) ShowWindow(h, 9);   // SW_RESTORE
		uint dummy;
		uint fg = GetWindowThreadProcessId(GetForegroundWindow(), out dummy);
		uint me = GetCurrentThreadId();
		bool attached = fg != 0 && fg != me && AttachThreadInput(me, fg, true);
		BringWindowToTop(h);
		bool ok = SetForegroundWindow(h);
		if (attached) AttachThreadInput(me, fg, false);
		return ok;
	}
}
"@
$h = [IntPtr]$Hwnd
$parent = $null
if ($ParentPid -gt 0) {
	try { $parent = [System.Diagnostics.Process]::GetProcessById($ParentPid) } catch { exit }
	[Jump]::Skip = [uint32]$ParentPid
}
$reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput())
while ($true) {
	$task = $reader.ReadLineAsync()
	while (-not $task.Wait(1000)) {
		# Godot 沒走正常結束路徑（被殺、當掉）時 stdin 不一定會關，改看父行程還在不在
		if ($null -ne $parent -and $parent.HasExited) { exit }
	}
	$line = $task.Result
	if ($null -eq $line) { exit }
	$cmd = $line.Trim()
	if ($cmd -eq "top") { [ExStyle]::Top($h) }
	elseif ($cmd.StartsWith("top ")) { [ExStyle]::Top([IntPtr][int64]$cmd.Substring(4)) }
	elseif ($cmd.StartsWith("set ")) {
		# "set <hwnd> 1|0"（2026-12-17 perf-lag-fix）：整個遊戲共用一個小幫手，每個視窗（主視窗、每隻 CoopHen）指名自己的 hwnd；
		# hwnd 不是數字就不理（不能退回去改主視窗）
		$parts = $cmd.Split(" ")
		[int64]$sh = 0
		if ($parts.Length -ge 3 -and [int64]::TryParse($parts[1], [ref]$sh) -and $sh -ne 0) {
			try { [ExStyle]::Set([IntPtr]$sh, $parts[2] -eq "1") } catch { }
		}
	}
	elseif ($cmd.StartsWith("focus ") -or $cmd.StartsWith("find ")) {
		# "focus <pid> <資料夾名>"：資料夾名可以有空白、中文（Godot 送 UTF-8）；pid 不是數字就不理
		$parts = $cmd.Split(" ", 3)
		[uint32]$fpid = 0
		if ($parts.Length -ge 2 -and [uint32]::TryParse($parts[1], [ref]$fpid)) {
			$hint = if ($parts.Length -ge 3) { $parts[2] } else { "" }
			try {
				if ($parts[0] -eq "focus") { [void][Jump]::Focus($fpid, $hint) }
				else { $t = ""; $w = [Jump]::Find($fpid, $hint, [ref]$t); [Console]::Out.WriteLine("$w $t"); [Console]::Out.Flush() }
			} catch { }
		}
	}
	else { [ExStyle]::Set($h, $cmd -eq "1") }
}
