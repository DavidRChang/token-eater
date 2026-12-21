r"""Run the headless GDScript tests (godot/tests/test_*.gd) one after another and print one line per test.

    python tools/run_tests.py                 every test_*.gd
    python tools/run_tests.py otel roster     only the tests whose name contains one of these words
    python tools/run_tests.py -v otel         also print each failing test's full output
    python tools/run_tests.py --reimport      re-run Godot's import step first

A test passes when Godot exits 0, its output has "ALL OK", and no line is a FAIL / SCRIPT ERROR / Parse Error.
Exits 1 when any test fails. Godot 4.7: $GODOT, else C:\Godot_v4.7.2-stable_win64.exe, else "godot" on PATH.
The first run imports the project (godot --headless --path godot --import) so class_name scripts resolve.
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
IMPORT_TIMEOUT_SEC = 1800
FIXED_FPS_60 = {"test_juice", "test_reset_ticket"}   # timing tests: frame-stepped at 60 fps, not wall-clock
WINDOWED = {"test_share_card"}   # renders SubViewports, which draw nothing under --headless (the test parks its window off-screen)


def godot_exe():
    env = os.environ.get("GODOT", "")
    if env:
        return env
    return DEFAULT_GODOT if Path(DEFAULT_GODOT).exists() else (shutil.which("godot") or "godot")


def ensure_imported(exe, force):
    cache = ROOT / "godot" / ".godot" / "global_script_class_cache.cfg"
    if cache.exists() and not force:
        return True
    print("Importing the Godot project (first run)...", flush=True)
    t = time.time()
    r = subprocess.run([exe, "--headless", "--path", "godot", "--import"], cwd=ROOT, capture_output=True, timeout=IMPORT_TIMEOUT_SEC)
    out = (r.stdout + r.stderr).decode("utf-8", "replace")
    ok = cache.exists()
    print(f"import: exit={r.returncode} {'ok' if ok else 'FAILED'} {time.time() - t:5.1f}s", flush=True)
    if not ok:
        print("\n".join("        " + ln for ln in out.splitlines()[-20:]))
    return ok


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    flags = {"-v", "--reimport"}
    args = [a for a in sys.argv[1:] if a not in flags]
    verbose = "-v" in sys.argv[1:]
    exe = godot_exe()
    if not ensure_imported(exe, "--reimport" in sys.argv[1:]):
        sys.exit(1)
    names = sorted(p.stem for p in (ROOT / "godot/tests").glob("test_*.gd"))
    if args:
        names = [n for n in names if any(a in n for a in args)]
    failed = []
    t0 = time.time()
    for n in names:
        t = time.time()
        try:
            cmd = [exe] + ([] if n in WINDOWED else ["--headless"]) + (["--fixed-fps", "60"] if n in FIXED_FPS_60 else [])
            r = subprocess.run(cmd + ["--path", "godot", "-s", f"res://tests/{n}.gd"], cwd=ROOT,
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
        checks = sum(1 for ln in lines if ln.lstrip().startswith("ok "))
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
