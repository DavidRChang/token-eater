"""Run the headless GDScript tests (godot/tests/test_*.gd) one after another and print one line per test.

    python tools/run_tests.py                 every test_*.gd
    python tools/run_tests.py gemini feast    only the tests whose name contains one of these words
    python tools/run_tests.py -v demo         also print each failing test's full output

A test passes when Godot exits 0, its output has "ALL OK", and no line is a FAIL / SCRIPT ERROR / Parse Error.
Exits 1 when any test fails. Godot: $GODOT, else C:\\Godot_v4.7.2-stable_win64.exe (CLAUDE.md), else "godot" on PATH.
"""
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GODOT = r"C:\Godot_v4.7.2-stable_win64.exe"
BAD = re.compile(r"^\s*FAIL\b|SCRIPT ERROR|Parse Error|^\s*\d+ FAIL")
TIMEOUT_SEC = 600


def godot_exe():
    env = os.environ.get("GODOT", "")
    if env:
        return env
    return DEFAULT_GODOT if Path(DEFAULT_GODOT).exists() else (shutil.which("godot") or "godot")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if a != "-v"]
    verbose = "-v" in sys.argv[1:]
    names = sorted(p.stem for p in (ROOT / "godot/tests").glob("test_*.gd"))
    if args:
        names = [n for n in names if any(a in n for a in args)]
    exe = godot_exe()
    failed = []
    t0 = time.time()
    for n in names:
        t = time.time()
        try:
            r = subprocess.run([exe, "--headless", "--path", "godot", "-s", f"res://tests/{n}.gd"], cwd=ROOT,
                               capture_output=True, timeout=TIMEOUT_SEC)
            out = (r.stdout + r.stderr).decode("utf-8", "replace")
            code = r.returncode
        except subprocess.TimeoutExpired as e:
            out = ((e.stdout or b"") + (e.stderr or b"")).decode("utf-8", "replace") + f"\nTIMEOUT after {TIMEOUT_SEC}s"
            code = -1
        lines = out.splitlines()
        bad = [ln for ln in lines if BAD.search(ln)]
        errors = [ln for ln in lines if ln.startswith(("ERROR:", "WARNING:"))]
        ok = code == 0 and "ALL OK" in out and not bad
        checks = sum(1 for ln in lines if ln.startswith("  ok "))
        print(f"{'PASS' if ok else 'FAIL'}  {n:<26} exit={code} checks={checks} engine_msgs={len(errors)} {time.time() - t:5.1f}s", flush=True)
        if not ok:
            failed.append(n)
            for ln in (lines if verbose else bad[:12] or lines[-8:]):
                print("        " + ln)
        elif verbose:
            for ln in errors[:20]:
                print("        " + ln)
    print(f"\n{len(names) - len(failed)}/{len(names)} tests passed in {time.time() - t0:.0f}s" + (f"; FAILED: {', '.join(failed)}" if failed else ""))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
