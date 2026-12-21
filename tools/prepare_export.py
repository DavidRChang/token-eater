r"""Copy the files an exported build reads from res://bundle/ into godot/bundle/ (ignored by git), then export with
the stock Godot 4.7 export templates:

    python tools/prepare_export.py
    godot --headless --path godot --export-release "Windows Desktop"    # -> build/oss/windows/TokenEaterOpen.exe

An exported build keeps its saves in the "Token Eater Open" user-data folder (never the Steam edition's). There is no
save key in this edition, so saves are plain JSON.
"""
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = ["config.json", "prizes.json", "reset_offers.json", "tools/win_passthrough.ps1"]
FOLDERS = ["third_party/claude-auto-retry"]   # macOS auto-continue helper (AutoRetryMac.gd), MIT


def main():
    bundle = ROOT / "godot" / "bundle"
    bundle.mkdir(parents=True, exist_ok=True)
    for rel in FILES:
        src = ROOT / rel
        shutil.copyfile(src, bundle / src.name)
        print(f"bundle/{src.name}  <-  {rel}")
    for rel in FOLDERS:
        src = ROOT / rel
        dst = bundle / src.name
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
        print(f"bundle/{src.name}/  <-  {rel}/")


if __name__ == "__main__":
    main()
