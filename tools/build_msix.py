"""Build a Microsoft Store MSIX package for Token Eater (Open Source Edition).

Usage:
    python tools/build_msix.py [version] \\
        --identity-name "ChangBrothersGames.TokenEater" \\
        --publisher "CN=XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX" \\
        --publisher-display-name "Chang Brothers Games"

Values can also be supplied via environment variables:
    MSIX_IDENTITY_NAME, MSIX_PUBLISHER, MSIX_PUBLISHER_DISPLAY_NAME

Notes:
  - Uses `rescap:runFullTrust` so TokenEaterOpen.exe runs as a normal Win32 process
    (local log reading, OTel 127.0.0.1:4318 listener, and win_passthrough.ps1 all work).
  - Microsoft Partner Center re-signs the uploaded MSIX with Microsoft's Store
    certificate during certification (no paid code-signing certificate needed for Store!).
  - Automatically finds `makeappx.exe` in Windows Kits, or downloads the official
    `Microsoft.Windows.SDK.BuildTools` NuGet package into %LOCALAPPDATA%\\TokenEaterBuildTools.
"""
import argparse
import glob
import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_VERSION = "0.3.1"   # the project version (filled in when the repo is generated)

MANIFEST_TMPL = """<?xml version="1.0" encoding="utf-8"?>
<Package
  xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
  xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
  xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
  IgnorableNamespaces="uap rescap">

  <Identity
    Name="{identity_name}"
    Publisher="{publisher}"
    Version="{msix_version}"
    ProcessorArchitecture="x64" />

  <Properties>
    <DisplayName>Token Eater</DisplayName>
    <PublisherDisplayName>{publisher_display_name}</PublisherDisplayName>
    <Logo>Assets\\StoreLogo.png</Logo>
  </Properties>

  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.17763.0" MaxVersionTested="10.0.26100.0" />
  </Dependencies>

  <Resources>
    <Resource Language="en-us" />
    <Resource Language="zh-tw" />
    <Resource Language="ja-jp" />
    <Resource Language="ko-kr" />
  </Resources>

  <Applications>
    <Application
      Id="TokenEaterOpen"
      Executable="TokenEaterOpen.exe"
      EntryPoint="Windows.FullTrustApplication">
      <uap:VisualElements
        DisplayName="Token Eater"
        Description="Open-source desktop pet that eats coins as your AI coding agent burns tokens."
        BackgroundColor="transparent"
        Square150x150Logo="Assets\\Square150x150Logo.png"
        Square44x44Logo="Assets\\Square44x44Logo.png">
        <uap:DefaultTile Wide310x150Logo="Assets\\Wide310x150Logo.png" />
        <uap:SplashScreen Image="Assets\\SplashScreen.png" />
      </uap:VisualElements>
    </Application>
  </Applications>

  <Capabilities>
    <rescap:Capability Name="runFullTrust" />
  </Capabilities>
</Package>
"""


def find_or_fetch_makeappx() -> Path:
    # 1. Check PATH
    on_path = shutil.which("makeappx")
    if on_path:
        return Path(on_path)

    # 2. Check installed Windows Kits
    for pat in [
        r"C:\Program Files (x86)\Windows Kits\10\bin\*\x64\makeappx.exe",
        r"C:\Program Files\Windows Kits\10\bin\*\x64\makeappx.exe",
    ]:
        hits = sorted(glob.glob(pat), reverse=True)
        if hits:
            return Path(hits[0])

    # 3. Check cached NuGet BuildTools
    cache_dir = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "TokenEaterBuildTools"
    cached = sorted(cache_dir.glob("**/x64/makeappx.exe"), reverse=True)
    if cached:
        return cached[0]

    # 4. Fetch official Microsoft.Windows.SDK.BuildTools from NuGet.org
    print("[msix] Downloading official Microsoft.Windows.SDK.BuildTools (makeappx.exe) from nuget.org ...")
    cache_dir.mkdir(parents=True, exist_ok=True)
    idx_url = "https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/index.json"
    with urllib.request.urlopen(idx_url, timeout=30) as resp:
        versions = json.loads(resp.read().decode("utf-8"))["versions"]
    # Pick latest stable release (no prerelease hyphen)
    stable = [v for v in versions if "-" not in v]
    ver = stable[-1] if stable else versions[-1]
    nupkg_url = f"https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/{ver}/microsoft.windows.sdk.buildtools.{ver}.nupkg"
    nupkg_path = cache_dir / f"sdk_buildtools_{ver}.nupkg"
    urllib.request.urlretrieve(nupkg_url, nupkg_path)

    extract_dir = cache_dir / ver
    with zipfile.ZipFile(nupkg_path) as zf:
        for member in zf.namelist():
            low = member.lower()
            if "/x64/" in low and not low.endswith("/"):
                zf.extract(member, extract_dir)
    nupkg_path.unlink(missing_ok=True)

    hits = sorted(extract_dir.glob("**/x64/makeappx.exe"), reverse=True)
    if not hits:
        sys.exit("ERROR: makeappx.exe not found inside Microsoft.Windows.SDK.BuildTools package.")
    print(f"[msix] Installed makeappx.exe -> {hits[0]}")
    return hits[0]


def generate_store_logos(icon_path: Path, assets_dir: Path) -> None:
    try:
        from PIL import Image
    except ImportError:
        sys.exit("ERROR: Pillow is required to generate MSIX store logos (pip install pillow).")

    assets_dir.mkdir(parents=True, exist_ok=True)
    src = Image.open(icon_path).convert("RGBA")

    # (filename, width, height, padding_ratio)
    specs = [
        ("StoreLogo.png", 50, 50, 0.06),
        ("Square44x44Logo.png", 44, 44, 0.06),
        ("Square150x150Logo.png", 150, 150, 0.10),
        ("Wide310x150Logo.png", 310, 150, 0.12),
        ("SplashScreen.png", 620, 300, 0.18),
    ]
    for name, w, h, pad in specs:
        canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        box = int(min(w, h) * (1.0 - 2.0 * pad))
        resized = src.resize((box, box), Image.Resampling.LANCZOS)
        x = (w - box) // 2
        y = (h - box) // 2
        canvas.paste(resized, (x, y), resized)
        canvas.save(assets_dir / name, "PNG")


def normalize_msix_version(ver: str) -> str:
    parts = [int(p) for p in ver.lstrip("v").split(".") if p.isdigit()]
    while len(parts) < 4:
        parts.append(0)
    return ".".join(str(p) for p in parts[:4])


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description="Build Microsoft Store MSIX for Token Eater Open")
    parser.add_argument("version", nargs="?", default=DEFAULT_VERSION, help="Semver (e.g. 0.3.1)")
    parser.add_argument("--identity-name", default=os.environ.get("MSIX_IDENTITY_NAME", "ChangBrothersGames.TokenEater"))
    parser.add_argument("--publisher", default=os.environ.get("MSIX_PUBLISHER", "CN=PLACEHOLDER-REPLACE-FROM-PARTNER-CENTER"))
    parser.add_argument("--publisher-display-name", default=os.environ.get("MSIX_PUBLISHER_DISPLAY_NAME", "Chang Brothers Games"))
    parser.add_argument("--skip-export", action="store_true", help="Reuse existing build/oss/windows/TokenEaterOpen.exe")
    args = parser.parse_args()

    version = args.version.lstrip("v")
    msix_ver = normalize_msix_version(version)
    exe_path = ROOT / "build" / "oss" / "windows" / "TokenEaterOpen.exe"

    if not args.skip_export or not exe_path.exists():
        print(f"[1/4] Building Windows release exe via tools/build_release.py {version} ...")
        subprocess.run([sys.executable, str(ROOT / "tools" / "build_release.py"), version], cwd=ROOT, check=True)
    else:
        print(f"[1/4] Reusing exported {exe_path} ...")

    makeappx = find_or_fetch_makeappx()

    stage_dir = ROOT / "build" / "msix_stage"
    if stage_dir.exists():
        shutil.rmtree(stage_dir)
    stage_dir.mkdir(parents=True, exist_ok=True)

    print("[2/4] Generating MSIX logos & AppxManifest.xml ...")
    generate_store_logos(ROOT / "godot" / "assets" / "icon.png", stage_dir / "Assets")
    shutil.copy2(exe_path, stage_dir / "TokenEaterOpen.exe")
    for src_rel, dst_name in [
        ("README.md", "README.md"),
        ("LICENSE", "LICENSE"),
        ("docs/PRIVACY.md", "PRIVACY.md"),
        ("docs/OBS_STREAMER_GUIDE.md", "OBS_STREAMER_GUIDE.md"),
    ]:
        shutil.copy2(ROOT / src_rel, stage_dir / dst_name)
    notices = ROOT / "build" / "release" / f"TokenEater-v{version}-win64" / "THIRD_PARTY_NOTICES.txt"
    if notices.exists():
        shutil.copy2(notices, stage_dir / "THIRD_PARTY_NOTICES.txt")

    manifest_xml = MANIFEST_TMPL.format(
        identity_name=escape(args.identity_name),
        publisher=escape(args.publisher),
        msix_version=msix_ver,
        publisher_display_name=escape(args.publisher_display_name),
    )
    (stage_dir / "AppxManifest.xml").write_text(manifest_xml, encoding="utf-8", newline="\r\n")

    out_msix = ROOT / "build" / "release" / f"TokenEater-v{version}-win64.msix"
    out_msix.parent.mkdir(parents=True, exist_ok=True)
    if out_msix.exists():
        out_msix.unlink()

    print(f"[3/4] Packing {out_msix.name} via {makeappx.name} ...")
    res = subprocess.run(
        [str(makeappx), "pack", "/o", "/d", str(stage_dir), "/p", str(out_msix)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if res.returncode != 0 or not out_msix.exists():
        print(res.stdout)
        print(res.stderr)
        sys.exit(f"makeappx pack failed (exit={res.returncode})")

    print("[4/4] Verifying MSIX contents ...")
    with zipfile.ZipFile(out_msix) as zf:
        names = zf.namelist()
        assert "AppxManifest.xml" in names, "AppxManifest.xml missing!"
        assert "TokenEaterOpen.exe" in names, "TokenEaterOpen.exe missing!"
        assert "Assets/StoreLogo.png" in names, "StoreLogo.png missing!"

    digest = sha256_file(out_msix)
    print(f"\nDONE!")
    print(f"  MSIX:      {out_msix} ({out_msix.stat().st_size / (1024 * 1024):.2f} MB)")
    print(f"  Identity:  {args.identity_name}  ({msix_ver})")
    print(f"  Publisher: {args.publisher}")
    print(f"  SHA256:    {digest}")
    if "PLACEHOLDER" in args.publisher:
        print("\n  NOTE: Replace --identity-name and --publisher with your exact values from")
        print("        Microsoft Partner Center -> Product management -> Product Identity before uploading!")


if __name__ == "__main__":
    main()
