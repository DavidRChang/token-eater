r"""Build the GitHub Release package of Token Eater (Open Source Edition): the Windows x64 zip, the Linux x86_64 tar.gz or
the macOS universal .dmg.

    python tools/build_release.py           # Windows; version = godot/project.godot config/version ("0.3" -> 0.3.0)
    python tools/build_release.py 0.3.0     # the same, but stop if the project says another version
    python tools/build_release.py --linux   # Linux (from any system: Godot exports it with its stock templates)
    python tools/build_release.py --macos   # macOS (only on a Mac: hdiutil makes the .dmg; .github/workflows/macos.yml)

1. Checks: godot/export_presets.cfg has the "Windows Desktop" / "Linux" / "macOS" preset (no PCK encryption, output in
   build/oss/windows/, linux/ or macos/) with this version (Windows: file / product version <version>.0).
2. tools/prepare_export.py rebuilds godot/bundle/ from scratch (nothing stale gets exported).
3. Godot --import, then --export-release -> build/oss/windows/TokenEaterOpen.exe or build/oss/linux/TokenEaterOpen.x86_64.
4. Audit of the exe's embedded PCK: every file in it is a file of this repo (or Godot's import of one); no tests;
   bundle/ holds exactly what prepare_export.py copies, byte for byte; no absolute user paths in text files.
5. build/release/TokenEater-v<version>-win64/ and its .zip (sorted entries; timestamps from SOURCE_DATE_EPOCH, else
   1980-01-01) + build/release/SHA256SUMS.txt (the zip, and the exe inside it).
   Linux: TokenEater-v<version>-linux-x86_64/, its .tar.gz (the exe is executable in it) and SHA256SUMS-linux.txt.
   macOS: TokenEater-v<version>-macos-universal/ (the app from Godot's zip), its .dmg and SHA256SUMS-macos.txt.
   Godot signs the app ad hoc. With $MACOS_SIGN_IDENTITY (a "Developer ID Application" certificate in the keychain) the
   app and the .dmg are signed with it; with $MACOS_NOTARY_APPLE_ID, $MACOS_NOTARY_PASSWORD (an app-specific one) and
   $MACOS_NOTARY_TEAM_ID as well, Apple notarizes the .dmg and the ticket is stapled to it.

The package holds the exe, README / LICENSE / PRIVACY / OBS guide and THIRD_PARTY_NOTICES.txt (Godot Engine and its
components, the Fredoka font); the zip also Run-Strict-Privacy-OTel.bat.
Exits 1 with a message on any failure. Godot 4.7: $GODOT, else C:\Godot_v4.7.2-stable_win64.exe, else "godot".
"""
import gzip
import hashlib
import os
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT_DIR = ROOT / "godot"
DEFAULT_GODOT = r"C:\Godot_v4.7.2-stable_win64.exe"
WINDOWS = {"preset": "Windows Desktop", "exe": "build/oss/windows/TokenEaterOpen.exe", "package": "win64",
           "archive": ".zip", "sums": "SHA256SUMS.txt"}
LINUX = {"preset": "Linux", "exe": "build/oss/linux/TokenEaterOpen.x86_64", "package": "linux-x86_64",
         "archive": ".tar.gz", "sums": "SHA256SUMS-linux.txt"}
MACOS = {"preset": "macOS", "exe": "build/oss/macos/TokenEaterOpen.zip", "package": "macos-universal",
         "archive": ".dmg", "sums": "SHA256SUMS-macos.txt"}
MACOS_APP = "Token Eater.app"   # Godot names it after the project (config/name)
DOCS = [("README.md", "README.md"), ("LICENSE", "LICENSE"), ("docs/PRIVACY.md", "PRIVACY.md"),
        ("docs/OBS_STREAMER_GUIDE.md", "OBS_STREAMER_GUIDE.md")]
NEEDED_IN_BUNDLE = ["config.json", "prizes.json", "reset_offers.json", "win_passthrough.ps1"]
ENGINE_FILES = {"project.binary", "icudt_godot.dat"}   # written by Godot's exporter (settings, ICU text data)
EPOCH_MIN = 315532800   # 1980-01-01 00:00:00 UTC, the earliest time a zip entry can hold
GODOT_TIMEOUT_SEC = 1800

# Double-click launcher. ASCII only, CRLF. No parentheses inside echo lines (cmd would end the block there).
STRICT_BAT = r"""@echo off
setlocal
REM Token Eater (Open Source Edition) - Strict Privacy Mode: local OpenTelemetry only.
REM The game reads no Claude Code files (no ~/.claude/projects transcripts, no ~/.claude/.credentials.json);
REM token counts arrive only from Claude Code's own OTLP/HTTP JSON exporter, on 127.0.0.1.
REM
REM In the terminal you start "claude" from - cmd.exe shown; in PowerShell use $env:NAME="value":
REM   set CLAUDE_CODE_ENABLE_TELEMETRY=1
REM   set OTEL_METRICS_EXPORTER=otlp
REM   set OTEL_EXPORTER_OTLP_PROTOCOL=http/json
REM   set OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318
REM To use another port, change OTEL_PORT below and the port in OTEL_EXPORTER_OTLP_ENDPOINT to match.

set "OTEL_PORT=4318"
set "GAME=%~dp0TokenEaterOpen.exe"

if not exist "%GAME%" goto :no_game
powershell -NoProfile -NonInteractive -Command "if (Get-NetTCPConnection -State Listen -LocalPort %OTEL_PORT% -ErrorAction SilentlyContinue) { exit 1 } else { exit 0 }"
if "%ERRORLEVEL%"=="1" goto :port_busy
start "" "%GAME%" --strict-privacy --otel-port=%OTEL_PORT%
exit /b 0

:no_game
echo TokenEaterOpen.exe was not found next to this file:
echo   "%GAME%"
echo Extract the whole zip first, then run this file from the extracted folder.
pause
exit /b 1

:port_busy
echo Port %OTEL_PORT% is already in use on this PC, so Token Eater cannot receive Claude Code's telemetry.
echo  - Token Eater may already be running in Strict Privacy Mode: look for the hen on your desktop.
echo  - Or another OpenTelemetry collector holds the port: stop it, or set OTEL_PORT in this file to a free port
echo    and point OTEL_EXPORTER_OTLP_ENDPOINT at http://127.0.0.1:THAT_PORT
pause
exit /b 1
"""

# Run in a throwaway project: Godot's own license, the copyright of every component compiled into the engine, and
# the full text of each of their licenses.
NOTICES_GD = """extends SceneTree

func _init() -> void:
	var out := PackedStringArray()
	var v := Engine.get_version_info()
	out.append("Godot Engine %s (https://godotengine.org)" % v.string)
	out.append("")
	out.append(Engine.get_license_text())
	out.append("")
	out.append("Components compiled into the Godot Engine binary:")
	for c: Dictionary in Engine.get_copyright_info():
		out.append("")
		out.append("- " + String(c.name))
		for part: Dictionary in c.parts:
			for line in part.copyright:
				out.append("    Copyright " + String(line))
			out.append("    License: " + String(part.license))
	var lic := Engine.get_license_info()
	var names := lic.keys()
	names.sort()
	for n in names:
		out.append("")
		out.append("----- License: %s -----" % n)
		out.append(String(lic[n]))
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("\\n".join(out) + "\\n")
	f.close()
	quit(0)
"""


class ReleaseError(Exception):
    pass


def godot_exe() -> str:
    env = os.environ.get("GODOT", "")
    if env:
        return env
    return DEFAULT_GODOT if Path(DEFAULT_GODOT).exists() else (shutil.which("godot") or "godot")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def run(cmd: list, what: str) -> str:
    try:
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, timeout=GODOT_TIMEOUT_SEC)
    except FileNotFoundError:
        raise ReleaseError(f"{what}: cannot run {cmd[0]} (set GODOT to Godot 4.7's executable)")
    except subprocess.TimeoutExpired:
        raise ReleaseError(f"{what}: no result after {GODOT_TIMEOUT_SEC} s")
    out = (r.stdout + r.stderr).decode("utf-8", "replace")
    bad = [ln for ln in out.splitlines() if "SCRIPT ERROR" in ln or "Parse Error" in ln]
    if r.returncode != 0 or bad:
        tail = "\n".join("    " + ln for ln in (bad or out.splitlines()[-30:]))
        raise ReleaseError(f"{what} failed (exit {r.returncode}):\n{tail}")
    return out


# ---------------------------------------------------------------------------------------------------- 1. checks

def project_version() -> str:
    text = (GODOT_DIR / "project.godot").read_text(encoding="utf-8")
    m = re.search(r'^config/version="([0-9]+(?:\.[0-9]+){0,2})"$', text, re.M)
    if not m:
        raise ReleaseError('godot/project.godot: no numeric config/version="X.Y[.Z]"')
    parts = m.group(1).split(".")
    return ".".join(parts + ["0"] * (3 - len(parts)))


def export_preset(preset: str) -> dict:
    path = GODOT_DIR / "export_presets.cfg"
    if not path.is_file():
        raise ReleaseError("godot/export_presets.cfg is missing")
    sections, cur = {}, None
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("[") and line.endswith("]"):
            cur = sections.setdefault(line[1:-1], {})
        elif cur is not None and "=" in line:
            k, v = line.split("=", 1)
            cur[k.strip()] = v.strip().strip('"')
    for name, sec in sections.items():
        if re.fullmatch(r"preset\.\d+", name) and sec.get("name") == preset:
            return {**sec, **sections.get(name + ".options", {})}
    raise ReleaseError(f'godot/export_presets.cfg has no "{preset}" preset')


def check_preset(target: dict, version: str) -> None:
    p = export_preset(target["preset"])
    want = {"platform": target["preset"], "encrypt_pck": "false", "encrypt_directory": "false",
            "export_path": "../" + target["exe"]}
    if target is MACOS:
        want.update({"binary_format/architecture": "universal",
                     "application/short_version": version, "application/version": version})
    else:
        want.update({"binary_format/embed_pck": "true", "binary_format/architecture": "x86_64"})
    if target is WINDOWS:
        want.update({"application/file_version": version + ".0", "application/product_version": version + ".0"})
    wrong = [f'{k} = "{p.get(k, "")}" (want "{v}")' for k, v in want.items() if p.get(k, "") != v]
    if wrong:
        raise ReleaseError("export preset does not match this release:\n    " + "\n    ".join(wrong))


# ---------------------------------------------------------------------------------------------------- 4. audit

def pck_files(exe: Path) -> list:
    """(path, bytes) of every file in a Godot 4 PCK (format 2..4, not encrypted): embedded at the end of an exe, or the one
    in the app in Godot's macOS zip."""
    if exe.suffix == ".zip":
        with zipfile.ZipFile(exe) as zf:
            pcks = [n for n in zf.namelist() if n.endswith(".pck") and "/Contents/Resources/" in n]
            if not pcks:
                raise ReleaseError(f"{exe.name}: no .pck found under *.app/Contents/Resources/")
            data = zf.read(pcks[0])
        base = 0
    else:
        data = exe.read_bytes()
        if data[-4:] != b"GDPC":
            raise ReleaseError(f"{exe.name}: no embedded PCK (binary_format/embed_pck must be true)")
        base = len(data) - 12 - struct.unpack_from("<Q", data, len(data) - 12)[0]
    if data[base:base + 4] != b"GDPC":
        raise ReleaseError(f"{exe.name}: embedded PCK header not found")
    fmt = struct.unpack_from("<I", data, base + 4)[0]
    flags = struct.unpack_from("<I", data, base + 20)[0]
    file_base = struct.unpack_from("<Q", data, base + 24)[0]
    if fmt not in (2, 3, 4):
        raise ReleaseError(f"{exe.name}: PCK format {fmt} is not one this audit reads")
    if flags & 1:
        raise ReleaseError(f"{exe.name}: the PCK directory is encrypted")
    p = base + struct.unpack_from("<Q", data, base + 32)[0] if fmt >= 3 else base + 32 + 16 * 4
    count = struct.unpack_from("<I", data, p)[0]
    p += 4
    out = []
    for _ in range(count):
        n = struct.unpack_from("<I", data, p)[0]
        path = data[p + 4:p + 4 + n].rstrip(b"\0").decode("utf-8")
        p += 4 + n
        ofs, size = struct.unpack_from("<QQ", data, p)
        fflags = struct.unpack_from("<I", data, p + 32)[0]
        p += 36
        if fflags & 1:
            raise ReleaseError(f"{exe.name}: {path} is encrypted")
        start = base + file_base + ofs if (flags & 2 or fmt >= 2) else ofs
        out.append((path.removeprefix("res://"), data[start:start + size]))
    return out


def audit(exe: Path) -> int:
    sys.path.insert(0, str(ROOT / "tools"))
    import prepare_export   # noqa: E402  (its sources() is what bundle/ must hold)
    bundle_src = prepare_export.sources()
    files = pck_files(exe)
    problems, seen_bundle = [], set()
    user_path = re.compile(rb"[A-Za-z]:[\\/]+Users[\\/]+[^\\/\s\"']+|/Users/[^/\s\"']+/|/home/[^/\s\"']+/")
    for path, blob in files:
        if path.startswith("tests/") or "/tests/" in path:
            problems.append(f"test file in the build: {path}")
        if path.startswith("bundle/"):
            rel = path[len("bundle/"):]
            seen_bundle.add(rel)
            src = bundle_src.get(rel)
            if src is None:
                problems.append(f"unexpected file in bundle/: {path}")
            elif src.read_bytes() != blob:
                problems.append(f"bundle/{rel} differs from {src.relative_to(ROOT).as_posix()}")
            continue   # compared byte for byte with its repo source above (the path scan below is for exported game files)
        elif path.startswith(".godot/") or path in ENGINE_FILES:
            pass   # Godot's import / script cache of the files checked below, and the exporter's own files
        else:
            src = path
            for suffix, repl in ((".remap", ""), (".import", ""), (".gdc", ".gd")):
                if src.endswith(suffix):
                    src = src[:-len(suffix)] + repl
                    break
            if not (GODOT_DIR / src).is_file():
                problems.append(f"file in the build that is not in godot/: {path}")
        if path.endswith((".cfg", ".json", ".remap", ".import", ".md", ".txt", ".ps1", ".js", ".sh", ".plist")):
            if b"res://tests/" in blob:
                problems.append(f"{path} points into res://tests/")
            m = user_path.search(blob)
            if m:
                problems.append(f"{path} names a user folder: {m.group(0)[:60]!r}")
    for rel in NEEDED_IN_BUNDLE:
        if rel not in seen_bundle:
            problems.append(f"bundle/{rel} is missing from the build")
    for rel in bundle_src:
        if rel not in seen_bundle:
            problems.append(f"bundle/{rel} (from prepare_export.py) is missing from the build")
    ps1 = dict(files).get("bundle/win_passthrough.ps1", b"")
    if ps1 and not ps1.startswith(b"\xef\xbb\xbf") and any(b > 127 for b in ps1):
        problems.append("bundle/win_passthrough.ps1 has non-ASCII text but no UTF-8 BOM (Windows PowerShell 5.1 would misread it)")
    if problems:
        raise ReleaseError("build audit failed:\n    " + "\n    ".join(problems))
    return len(files)


# ---------------------------------------------------------------------------------------------------- 5. package

def third_party_notices(exe_godot: str, exe_name: str) -> str:
    with tempfile.TemporaryDirectory(prefix="te_notices_") as tmp:
        proj = Path(tmp)
        (proj / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        (proj / "notices.gd").write_text(NOTICES_GD, encoding="utf-8")
        out = proj / "godot_notices.txt"
        run([exe_godot, "--headless", "--path", str(proj), "-s", "res://notices.gd", "--", str(out)], "Godot license text")
        if not out.is_file():
            raise ReleaseError("Godot did not write its license text")
        godot = out.read_text(encoding="utf-8")
    font = (GODOT_DIR / "assets" / "fonts" / "OFL.txt").read_text(encoding="utf-8")
    sep = "\n" + "=" * 100 + "\n"
    return sep.join([
        "Token Eater (Open Source Edition) - third-party notices\n\n"
        f"The game's own code is MIT (LICENSE); its art is covered by LICENSE too. {exe_name} also contains:\n"
        "  1. Godot Engine and the components compiled into it (MIT and others, below)\n"
        "  2. Fredoka font (SIL Open Font License 1.1)\n",
        "1. " + godot.strip() + "\n",
        "2. Fredoka font\n\n" + font.strip() + "\n",
    ]).replace("\r\n", "\n")


def package_epoch() -> int:
    return max(int(os.environ.get("SOURCE_DATE_EPOCH", EPOCH_MIN)), EPOCH_MIN)


def write_zip(stage: Path, zip_path: Path, pkg: str) -> None:
    stamp = time.gmtime(package_epoch())[:6]
    tmp = zip_path.with_suffix(".zip.tmp")
    with zipfile.ZipFile(tmp, "w") as zf:
        for fp in sorted(p for p in stage.rglob("*") if p.is_file()):
            rel = fp.relative_to(stage).as_posix()
            zi = zipfile.ZipInfo(f"{pkg}/{rel}", date_time=stamp)
            zi.create_system = 3   # Unix: the mode bits below are honoured by unzip
            zi.external_attr = (0o100755 if rel.endswith((".exe", ".bat")) else 0o100644) << 16
            zf.writestr(zi, fp.read_bytes(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(tmp) as zf:
        broken = zf.testzip()
        if broken:
            raise ReleaseError(f"zip check failed at {broken}")
    os.replace(tmp, zip_path)


def write_tar_gz(stage: Path, tar_path: Path, pkg: str, exe_name: str) -> None:
    epoch = package_epoch()
    tmp = tar_path.with_suffix(".gz.tmp")
    with open(tmp, "wb") as raw, gzip.GzipFile("", "wb", 9, raw, mtime=epoch) as gz, tarfile.open(fileobj=gz, mode="w") as tf:
        for fp in sorted(p for p in stage.rglob("*") if p.is_file()):
            rel = fp.relative_to(stage).as_posix()
            ti = tarfile.TarInfo(f"{pkg}/{rel}")
            ti.size, ti.mtime, ti.mode = fp.stat().st_size, epoch, 0o755 if rel == exe_name else 0o644
            with open(fp, "rb") as f:
                tf.addfile(ti, f)
    os.replace(tmp, tar_path)


def sign_macos(path: Path, *options: str) -> bool:
    identity = os.environ.get("MACOS_SIGN_IDENTITY", "")
    if identity:
        run(["codesign", "--force", "--timestamp", *options, "--sign", identity, str(path)], f"signing {path.name}")
    return identity != ""


def write_dmg(stage: Path, dmg: Path) -> None:
    apps = sorted(p for p in stage.iterdir() if p.is_dir() and p.suffix == ".app")
    if not apps:
        raise ReleaseError(f"no .app bundle found in {stage}")
    app = apps[0]
    with tempfile.TemporaryDirectory(prefix="te_ent_") as tmp:
        ent_opts: list = []
        r = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(app)], capture_output=True)
        if r.returncode == 0 and b"<plist" in r.stdout:
            ent = Path(tmp) / "entitlements.plist"
            ent.write_bytes(r.stdout[r.stdout.index(b"<plist"):])
            ent_opts = ["--entitlements", str(ent)]
        sign_macos(app, "--options", "runtime", *ent_opts)   # preserve Godot entitlements + hardened runtime for notarization
    run(["codesign", "--verify", "--strict", "--deep", str(app)], "signature check")
    (stage / "Applications").symlink_to("/Applications")   # drag the app onto it to install
    for tries_left in (4, 3, 2, 1, 0):   # "Resource busy" comes and goes on GitHub's Macs (actions/runner-images#7522)
        try:
            run(["hdiutil", "create", "-volname", "Token Eater", "-srcfolder", str(stage), "-format", "UDZO", "-ov", str(dmg)],
                "hdiutil")
            break
        except ReleaseError as e:
            if not tries_left or "Resource busy" not in str(e):
                raise
            time.sleep(10)
    signed = sign_macos(dmg)
    apple_id, password, team = (os.environ.get("MACOS_NOTARY_" + k, "") for k in ("APPLE_ID", "PASSWORD", "TEAM_ID"))
    notarize = bool(signed and apple_id and password and team)
    print("      " + ("signed, notarizing" if notarize else "signed, NOT notarized" if signed else "signed ad hoc, NOT notarized"))
    if notarize:
        print(run(["xcrun", "notarytool", "submit", str(dmg), "--wait", "--apple-id", apple_id, "--password", password,
                   "--team-id", team], "notarization"))
        run(["xcrun", "stapler", "staple", str(dmg)], "stapling (did Apple accept it? see xcrun notarytool log)")


def main() -> int:
    sys.stdout.reconfigure(line_buffering=True)   # keep our lines in order with the child processes' output
    args = [a for a in sys.argv[1:] if a.strip()]
    target = MACOS if "--macos" in args else LINUX if "--linux" in args else WINDOWS
    args = [a for a in args if a not in ("--linux", "--macos")]
    if target is MACOS and sys.platform != "darwin":
        raise ReleaseError("--macos needs a Mac (hdiutil, codesign): run it there, or the macOS build workflow on GitHub")
    preset, exe_name = target["preset"], MACOS_APP if target is MACOS else Path(target["exe"]).name
    version = project_version()
    if args:
        asked = args[0].lstrip("vV")
        if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", asked):
            raise ReleaseError(f"version must look like 1.2.3 (got {args[0]!r})")
        if asked != version:
            raise ReleaseError(f"asked for {asked}, but godot/project.godot says {version}: bump config/version (and the export presets) first")
    exe_godot = godot_exe()
    pkg = f"TokenEater-v{version}-{target['package']}"
    print(f"Token Eater (Open Source Edition) {version} -> build/release/{pkg}{target['archive']}   (Godot: {exe_godot})")

    print("[1/5] export preset + version")
    check_preset(target, version)

    print("[2/5] godot/bundle/ (tools/prepare_export.py)")
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "prepare_export.py")], cwd=ROOT)
    if r.returncode != 0:
        raise ReleaseError(f"prepare_export.py failed (exit {r.returncode})")

    print(f'[3/5] Godot import + export "{preset}"')
    out_exe = ROOT / target["exe"]
    out_exe.parent.mkdir(parents=True, exist_ok=True)
    if out_exe.exists():
        out_exe.unlink()
    run([exe_godot, "--headless", "--path", str(GODOT_DIR), "--import"], "Godot import")
    run([exe_godot, "--headless", "--path", str(GODOT_DIR), "--export-release", preset], "Godot export")
    if not out_exe.is_file():
        raise ReleaseError(f"Godot reported success but {target['exe']} was not written (are the 4.7 export templates installed?)")
    print(f"      {target['exe']}  {out_exe.stat().st_size / 2**20:.1f} MB")

    print("[4/5] audit of the PCK")
    n = audit(out_exe)
    print(f"      {n} files: all from this repo, no tests, bundle/ = prepare_export.py's copies")

    print("[5/5] package")
    release = ROOT / "build" / "release"
    stage = release / pkg
    if stage.exists():
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    if target is MACOS:
        run(["ditto", "-x", "-k", str(out_exe), str(stage)], "unpacking the app")
    else:
        shutil.copyfile(out_exe, stage / exe_name)
    if target is WINDOWS:
        (stage / "Run-Strict-Privacy-OTel.bat").write_bytes(STRICT_BAT.replace("\r\n", "\n").replace("\n", "\r\n").encode("ascii"))
    for src, dst in DOCS:
        shutil.copyfile(ROOT / src, stage / dst)
    (stage / "THIRD_PARTY_NOTICES.txt").write_bytes(third_party_notices(exe_godot, exe_name).encode("utf-8"))
    archive = release / f"{pkg}{target['archive']}"
    if target is WINDOWS:
        write_zip(stage, archive, pkg)
    elif target is LINUX:
        write_tar_gz(stage, archive, pkg, exe_name)
    else:
        write_dmg(stage, archive)
    sums = [f"{sha256_file(archive)}  {archive.name}"]
    if target is not MACOS:   # the app is a folder
        sums.append(f"{sha256_file(stage / exe_name)}  {pkg}/{exe_name}")
    (release / target["sums"]).write_bytes(("\n".join(sums) + "\n").encode("utf-8"))
    print(f"\n  {archive}  {archive.stat().st_size / 2**20:.1f} MB")
    for line in sums:
        print(f"  SHA256  {line}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except ReleaseError as e:
        sys.exit(f"RELEASE STOPPED: {e}")
