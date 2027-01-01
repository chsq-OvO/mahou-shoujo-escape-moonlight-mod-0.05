"""Prepare disposable Godot projects and run checks without changing upstream."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
import zipfile

REPO = Path(__file__).resolve().parents[1]
BASE = REPO.parent
UP = BASE / "upstream_0.05fix_src"
ST = BASE / "staging"
OUT = BASE / "out_accept"
GAME = ST / "game"
CLEAN = ST / "clean"
GODOT = next((BASE.parent / "godot_env/editor").glob("*console.exe"))
SUITE = "rooms items spells restraints hud_refresh save_stock rpg_saves autosave legacy_conversion profile_transfer portable_progress".split()
sys.path.insert(0, str(REPO / "selftest"))
import ui_probes


def execute(name, path, args):
    sandbox = ST / ("test_" + name + "_" + str(os.getpid()))
    sandbox.mkdir(exist_ok=True)
    cache = sandbox / "localappdata"
    cache.mkdir(exist_ok=True)
    log = OUT / (name + ".log")
    env = dict(os.environ, APPDATA=str(sandbox), LOCALAPPDATA=str(cache),
               XDG_DATA_HOME=str(sandbox / "data"), XDG_CACHE_HOME=str(sandbox / "cache"))
    with log.open("wb") as stream:
        proc = subprocess.run([GODOT, "--headless", "--path", path, *args],
                              cwd=sandbox, env=env,
                              stdout=stream, stderr=subprocess.STDOUT, timeout=480)
    (OUT / (name + ".exit")).write_text(str(proc.returncode))
    text = log.read_text(encoding="utf-8", errors="replace")
    print(name, proc.returncode, text.strip().split("\n")[-1:], flush=True)
    if proc.returncode or "ERROR:" in text.replace("ERROR: Failed to read the root certificate store.", "") or "Invalid call" in text or "[MSTEST] FAIL" in text:
        raise RuntimeError(str(log))
    return text


def prepare():
    for path in (CLEAN, GAME):
        if path.exists() and (path.is_junction() or path.is_symlink()):
            raise RuntimeError(str(path))
        if not path.exists():
            shutil.copytree(UP, path, ignore=shutil.ignore_patterns(".godot", ".git"))
        # The gate update also changes translated menu text in existing sandboxes.
        shutil.copyfile(UP / "factory/menu.tsv", path / "factory/menu.tsv")
        for source in UP.rglob("*.gd"):
            dest = path / source.relative_to(UP)
            dest.write_bytes(source.read_bytes().replace(b"\r\n", b"\n"))
        try:
            import certifi
            pem = Path(certifi.where()).as_posix()
            (path / "override.cfg").write_text(f'[network]\ntls/certificate_bundle_override="{pem}"\n',encoding="utf-8")
        except ImportError:
            pass
        if not (path / ".godot/global_script_class_cache.cfg").exists():
            execute("import_" + path.name, path, ["--import"])
        for source in (REPO / "new_mod").rglob("*.gd"):
            rel = source.relative_to(REPO / "new_mod")
            if path == CLEAN:
                if not (UP / rel).exists():
                    (path / rel).unlink(missing_ok=True)
            else:
                (path / rel).parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(source, path / rel)
        shutil.copyfile(REPO / "selftest/legacy_zip.gd", path / "tools/verify_legacy_zip.gd")

    # These optional art files are present only in the official distribution.
    with zipfile.ZipFile(BASE / "official_downloads/MahouEscape-0.05fix-Android.apk") as z:
        for key in z.namelist():
            if not key.startswith("assets/mods/k9/art/") or not key.endswith(".png.import"):
                continue
            data = z.read(key)
            dest = GAME / key[7:]
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
            for name in re.findall('^path.*?="res://(.*?ctex)"', data.decode(), re.M):
                if "assets/" + name in z.namelist():
                    (GAME / name).write_bytes(z.read("assets/" + name))
    ui_probes.prepare(GAME / "tools")
    subprocess.run([sys.executable, "-X", "utf8", "-B", REPO / "selftest/prepare_samples.py",
                    BASE / "accept_fixtures", ST / "samples"], check=True)


def verify(name):
    args = ["--script", f"res://tools/verify_{name}.gd"]
    if name.endswith("_005"):
        args.extend(["--fixed-fps", "60"])
    execute(name, GAME, args)


def workshop():
    script = GAME / "factory/cosmetic_restraints.gd"
    production = (REPO / "new_mod/factory/cosmetic_restraints.gd").read_bytes()
    shutil.copyfile(REPO / "selftest/workshop.gd", GAME / "tools/verify_workshop.gd")
    try:
        script.write_bytes(production + b"\n" + (REPO / "selftest/tests.gd").read_bytes())
        text = execute("workshop", GAME, ["--script", "res://tools/verify_workshop.gd","--quit-after","1800"])
        summary = re.search(r"SUMMARY pass=(\d+) fail=0\b",text)
        if not summary or int(summary[1]) < 345:
            raise RuntimeError("Incomplete workshop test")
    finally:
        script.write_bytes(production)

def extras_zip():
    shutil.copyfile(REPO / "selftest/extras_zip.gd", GAME / "tools/verify_extras_zip.gd")
    text = execute("extras_zip", GAME, ["--script", "res://tools/verify_extras_zip.gd", "--quit-after", "1800"])
    summary = re.search(r"EXTRAS ZIP checks=(\d+) FAIL=(\d+)", text)
    if not summary or summary[2] != "0" or int(summary[1]) < 28:
        raise RuntimeError("Incomplete extras zip test")


def main():
    OUT.mkdir(exist_ok=True)
    ST.mkdir(exist_ok=True)
    prepare()
    tests = sys.argv[1:] or ["suite", "legacy_zip", "official", "workshop", "home_pause", "extras_zip"]
    for name in tests:
        if name == "suite":
            with ThreadPoolExecutor(3) as pool:
                list(pool.map(verify, SUITE))
        elif name in ("legacy_zip", "official"):
            args = ["--script", "res://tools/verify_legacy_zip.gd", "--", ST / "samples",
                    OUT / "converted_005.zip", name]
            text = execute(name, CLEAN if name == "official" else GAME, args)
            if "FAIL=0" not in text:
                raise RuntimeError("Incomplete legacy test")
        elif name == "workshop":
            workshop()
        elif name == "home_pause":
            shutil.copyfile(REPO / "selftest/home_pause.gd", GAME / "tools/verify_home_pause.gd")
            text = execute("home_pause", GAME, ["--script", "res://tools/verify_home_pause.gd", "--quit-after", "1800"])
            summary = re.search(r"\[HOMEPAUSE\] checks=(\d+) errors=(\d+)", text)
            if not summary or summary[2] != "0" or int(summary[1]) < 8:
                raise RuntimeError("Incomplete home pause test")
        elif name == "extras_zip":
            extras_zip()
        else:
            verify(name)


if __name__ == "__main__":
    main()
