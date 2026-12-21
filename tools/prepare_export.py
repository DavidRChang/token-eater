r"""Copy the files an exported build reads from res://bundle/ into godot/bundle/ (ignored by git), then export with
the stock Godot 4.7 export templates:

    python tools/prepare_export.py
    godot --headless --path godot --export-release "Windows Desktop"    # -> build/oss/windows/TokenEaterOpen.exe

godot/bundle/ is rebuilt from scratch every time (anything else left in it - an old save key, a stray file - would be
exported into the build). tools/build_release.py runs this, exports, audits the build and packs the GitHub Release zip.

An exported build keeps its saves in the "Token Eater Open" user-data folder (never the Steam edition's). There is no
save key in this edition, so saves are plain JSON.
"""
import shutil
import stat
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUNDLE = ROOT / "godot" / "bundle"
FILES = ["config.json", "prizes.json", "reset_offers.json", "tools/win_passthrough.ps1"]
FOLDERS = ["third_party/claude-auto-retry"]   # macOS auto-continue helper (AutoRetryMac.gd), MIT


def sources() -> dict:
    """bundle-relative path -> repo file it is copied from (tools/build_release.py checks the export against this)."""
    out = {}
    for rel in FILES:
        out[Path(rel).name] = ROOT / rel
    for rel in FOLDERS:
        src = ROOT / rel
        for f in sorted(src.rglob("*")):
            if f.is_file():
                out[(Path(src.name) / f.relative_to(src)).as_posix()] = f
    return out


def _writable(func, path, _exc):
    Path(path).chmod(stat.S_IWRITE)
    func(path)


def main() -> int:
    missing = [rel for rel in FILES + FOLDERS if not (ROOT / rel).exists()]
    if missing:
        print("missing: " + ", ".join(missing), file=sys.stderr)
        return 1
    if BUNDLE.is_symlink() or (BUNDLE.exists() and not BUNDLE.is_dir()):
        print(f"{BUNDLE} is not a plain folder; refusing to clear it", file=sys.stderr)
        return 1
    if BUNDLE.exists():   # read-only files are made writable first (onexc on Python 3.12+, onerror before)
        shutil.rmtree(BUNDLE, **({"onexc": _writable} if sys.version_info >= (3, 12) else {"onerror": _writable}))
    for rel, src in sources().items():
        dst = BUNDLE / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
    for rel in FILES:
        print(f"bundle/{Path(rel).name}  <-  {rel}")
    for rel in FOLDERS:
        print(f"bundle/{Path(rel).name}/  <-  {rel}/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
