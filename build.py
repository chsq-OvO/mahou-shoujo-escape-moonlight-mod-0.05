"""Windows build from the supplied 0.05fix binaries. Run with Python 3.12+."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import os
import subprocess
import shutil
import sys
import zipfile
import hashlib
import struct

from build_apk import (BASE, UPDATE, REPO, MOD, NAME, SCRIPTS, REMAPS, GDC_DIRS,
                       OUT, OFFICIAL_ENTRIES, NEW_FILES, sha256_file)

if not __debug__:
    raise RuntimeError("Run without -O")
ROOT = BASE.parent
REPORT = BASE / "out_accept"
REPORT.mkdir(exist_ok=True)
PC = BASE / "official_pc_0.05fix/逃出地下工厂.exe"
EXE = REPORT / (NAME + ".exe")
APK = REPORT / (NAME + ".apk")
GDC = UPDATE / "compiled"
ANDROID = Path(GDC_DIRS["coexist"])
GDRE = ROOT / "game_probe/gdre/gdre_tools.exe"
BT = ROOT / "apk/tools/bt/android-15"
JAVA = ROOT / "apk/tools/jdk/jdk-17.0.21.1+2/bin/java.exe"
KEY = ROOT / "apk/keystore/mahou_cosmetic.jks"
PASSWORD = "MAHOU_KEYSTORE_PASS"


def run(name, *args, signing=False):
    env = os.environ.copy()
    if not signing:
        env.pop(PASSWORD, None)
    home = UPDATE / "build_env" / name
    home.mkdir(exist_ok=True, parents=True)
    env.update(APPDATA=str(home), TEMP=str(home), TMP=str(home))
    log = REPORT / (name + ".log")
    with log.open("wb") as f:
        code = subprocess.run(args, cwd=home, env=env, stdout=f, stderr=subprocess.STDOUT, timeout=600).returncode
    (REPORT / (name + ".exit")).write_text(str(code))
    text = log.read_text(encoding="utf-8", errors="replace")
    if code or "ERROR:" in text.replace("ERROR: Failed to read the root certificate store.", ""):
        raise RuntimeError(f"{name} exit={code}, inspect {log}")
    return text


def compile_one(rel):
    src = MOD / rel[:-1]
    target = GDC / SCRIPTS[rel]
    target.unlink(missing_ok=True)
    log = run("compile_" + src.stem, GDRE, "--headless", "--compile=" + src.as_posix(),
              "--bytecode=4.5.0-stable", "--output=" + GDC.as_posix())
    assert "Compilation complete" in log and target.read_bytes()[:4] == b"GDSC", rel
    return f"{rel} {sha256_file(src)} {sha256_file(target)}"


def receipt():
    return [f"{rel} {sha256_file(MOD / rel[:-1])} {sha256_file(GDC / dest)}" for rel, dest in SCRIPTS.items()]


def compile_scripts():
    GDC.mkdir(exist_ok=True, parents=True)
    with ThreadPoolExecutor(3) as pool:
        result = list(pool.map(compile_one, SCRIPTS))
    for rel, dest in REMAPS.items():
        (GDC / dest).write_bytes(f'[remap]\n\npath="res://{rel[:-6]}c"\n'.encode())
    assert result == receipt()
    (REPORT / "compile.txt").write_text("\n".join(result) + "\n", encoding="utf-8", newline="\n")
    print(len(result), "GDRE scripts compiled", flush=True)


def check_receipt():
    assert receipt() == (REPORT / "compile.txt").read_text().splitlines(), "Recompile modified scripts"
    for rel, dest in REMAPS.items():
        assert (GDC / dest).read_bytes() == f'[remap]\n\npath="res://{rel[:-6]}c"\n'.encode()


def pck_hashes(path):
    with path.open("rb") as f:
        f.seek(-12, 2)
        length, magic = struct.unpack("<Q4s", f.read(12))
        assert magic == b"GDPC"
        offset = f.tell() - 12 - length
        f.seek(offset)
        magic, version, *_, flags, data, directory = struct.unpack("<4s5IQQ", f.read(40))
        assert (magic, version, flags) == (b"GDPC", 4, 2)
        f.seek(offset + directory)
        entries = {}
        for _ in range(int.from_bytes(f.read(4), "little")):
            size = int.from_bytes(f.read(4), "little")
            name = f.read(size).rstrip(b"\0").decode()
            assert name not in entries
            entries[name] = struct.unpack("<QQ16sI", f.read(36))
        result = {}
        for name, (pos, size, md5, flags) in entries.items():
            f.seek(offset + data + pos)
            content = f.read(size)
            assert len(content) == size and not flags
            result[name] = hashlib.sha256(content).hexdigest()
        return result


def verify_pc(path):
    source, target = pck_hashes(PC), pck_hashes(path)
    files = SCRIPTS | REMAPS
    assert len(source) == OFFICIAL_ENTRIES and len(target) == len(source) + len(NEW_FILES)
    assert set(target) == set(source) | set(files)
    for rel in target:
        assert target[rel] == (sha256_file(GDC / files[rel]) if rel in files else source[rel]), rel
    summary = f"PCK official {len(source)} -> mod {len(target)}, exact {len(files)}, unchanged {len(target)-len(files)}"
    (REPORT / "pck.txt").write_text(summary + "\n")
    print(summary, flush=True)


def pc():
    check_receipt()
    assert PC.stat().st_size == 478021048
    assert sha256_file(PC) == "4edb12f0022a1d74a2434fc16b251cc17f152f93a95a5c97144a3143158e71dd"
    files = SCRIPTS | REMAPS
    patch = ["--patch-file=" + (GDC / dest).as_posix() + "=res://" + rel for rel, dest in files.items()]
    temp = UPDATE / "patched.exe"
    temp.unlink(missing_ok=True)
    run("patch_pc", GDRE, "--headless", "--pck-patch=" + PC.as_posix(), *patch,
        "--embed=" + PC.as_posix(), "--output=" + temp.as_posix())
    listing = run("list_pc", GDRE, "--headless", "--list-files=" + temp.as_posix())
    for rel in files:
        assert rel in listing, rel
    verify_pc(temp)
    run("smoke_pc", temp, "--headless", "--quit-after", "120", "--log-file", (REPORT / "pc_engine.log").as_posix())
    engine = (REPORT / "pc_engine.log").read_text(encoding="utf-8", errors="replace")
    assert "Godot Engine" in engine and "ERROR:" not in engine.replace("ERROR: Failed to read the root certificate store.", "")
    try:
        os.replace(temp, EXE)
    except PermissionError:
        # Windows may keep the just-executed file temporarily locked for rename.
        shutil.copyfile(temp, EXE)
        assert sha256_file(temp) == sha256_file(EXE)
    print(EXE, sha256_file(EXE), flush=True)


def android():
    check_receipt()
    node = shutil.which("node") or r"D:\Node.js\node.exe"
    run("gdc_android", node, REPO / "gdc_to_android.js", GDC, ANDROID)
    for dest in REMAPS.values():
        shutil.copyfile(GDC / dest, ANDROID / dest)
    run("build_apk", sys.executable, "-X", "utf8", "-B", REPO / "build_apk.py")
    run("align", BT / "zipalign.exe", "-p", "-f", "4", OUT / "unsigned-coexist.apk", OUT / "aligned.apk")


def sign():
    check_receipt()
    if not os.environ.get(PASSWORD):
        raise RuntimeError("Set " + PASSWORD + " in the signing process")
    run("sign", JAVA, "-jar", BT / "lib/apksigner.jar", "sign", "--ks", KEY,
        "--ks-key-alias", "cosmetic", "--ks-pass", "env:" + PASSWORD, "--key-pass", "env:" + PASSWORD,
        "--v2-signing-enabled", "true", "--v3-signing-enabled", "true", "--v4-signing-enabled", "false",
        "--out", APK, OUT / "aligned.apk", signing=True)
    print(APK, sha256_file(APK), flush=True)


def verify():
    check_receipt()
    verify_pc(EXE)
    folder = UPDATE / "decompile"
    folder.mkdir(exist_ok=True)
    with zipfile.ZipFile(APK) as z:
        for rel, marker in [("factory/cosmetic_restraints", "SHOCK_COLLAR"),
                            ("mods/k9/portrait_rules", "k9_portrait_body"),
                            ("factory/display_options", "swapped_ui"),
                            ("factory/save_transfer", "convert_profile")]:
            src = folder / (Path(rel).name + ".gdc")
            src.write_bytes(z.read("assets/" + rel + ".gdc"))
            dst = src.with_suffix(".gd")
            dst.unlink(missing_ok=True)
            run("decompile_" + src.stem, GDRE, "--headless", "--decompile=" + src.as_posix(), "--bytecode=4.5.0-stable",
                "--output=" + folder.as_posix())
            assert marker in dst.read_text(encoding="utf-8"), marker
    run("verify_apks", sys.executable, "-X", "utf8", "-B", REPO / "verify_apks.py")
    print("APK verified", flush=True)


if __name__ == "__main__":
    operations = {"compile": compile_scripts, "pc": pc, "android": android, "sign": sign, "verify": verify}
    for op in sys.argv[1:] or list(operations):
        operations[op]()
