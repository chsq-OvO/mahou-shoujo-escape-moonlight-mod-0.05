"""Verify the exact 0.05fix delta, signatures and Android metadata."""
import shutil, hashlib, os, struct, zipfile, subprocess, re
from build_apk import (SRC, OUT, BASE, SCRIPTS, GDC_DIRS, NAME, NEW_GDC as added,
                       OFFICIAL_ENTRIES, OFFICIAL_SHA256 as OFFICIAL_SHA, SIG_FILES as SIG)

MOD_GDC = {"assets/" + p for p in SCRIPTS}
NEW_GDC = {"assets/" + p for p in added}
REMAPS = {"assets/" + p[:-1] + ".remap": f'[remap]\n\npath="res://{p}"\n'.encode() for p in added}
NEW = NEW_GDC | set(REMAPS)
MOD = MOD_GDC | set(REMAPS) | {"assets/assets.sparsepck"}
signed = BASE / "out_accept" / (NAME + ".apk")
FILES = {"coexist": ("unsigned-coexist.apk", signed)}

def parse_dir(data):
    magic, ver, maj, minr, pat, flags = struct.unpack_from("<I5I", data, 0)
    fb, do = struct.unpack_from("<QQ", data, 24)
    assert (magic, ver, flags, fb, do) == (0x43504447, 4, 6, 0, 104)
    header = data[:104]
    n = struct.unpack_from("<I", data, do)[0]
    pos = do + 4
    out = []
    for _ in range(n):
        sl = struct.unpack_from("<I", data, pos)[0]; pos += 4
        p = data[pos:pos + sl].rstrip(b"\0").decode(); pos += sl
        ofs, size = struct.unpack_from("<QQ", data, pos); pos += 16
        md5 = data[pos:pos + 16]; pos += 16
        fl = struct.unpack_from("<I", data, pos)[0]; pos += 4
        out.append((p, ofs, size, md5, fl))
    assert pos == len(data)
    return header, out


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(4 * 1024 * 1024), b""):
            h.update(b)
    return h.hexdigest()


print("official sha256:", sha256_file(SRC)); assert sha256_file(SRC) == OFFICIAL_SHA
zs = zipfile.ZipFile(SRC)
src_names = [i.filename for i in zs.infolist()]; src_set = set(src_names)
assert len(src_set) == len(src_names) and SIG <= src_set
expected_names = (src_set - SIG) | NEW
hdr, idx = parse_dir(zs.read("assets/assets.sparsepck"))
assert len(idx) == OFFICIAL_ENTRIES
assert len(MOD_GDC) == 32 and len(NEW_GDC) == len(REMAPS) == 3
assert len(NEW) == 6 and not NEW.intersection(src_set)
src_by = {p: (ofs, size, md5, fl) for p, ofs, size, md5, fl in idx}
print(f"official: {len(src_names)} zip entries, {len(idx)} sparse-index entries")

for variant in ("coexist",):
    gdc_dir = GDC_DIRS[variant]
    for phase, fname in zip(("unsigned", "signed"), FILES[variant]):
        path = os.path.join(OUT, fname)
        z = zipfile.ZipFile(path)
        names = [i.filename for i in z.infolist()]
        print(f"== {variant}/{phase}: {os.path.getsize(path)} bytes, {len(names)} entries, sha256={sha256_file(path)}")
        assert len(set(names)) == len(names) and z.testzip() is None
        extra_sig = set(names) - expected_names
        for n in extra_sig:
            assert n.startswith("META-INF/") and (n.endswith((".SF", ".RSA", ".DSA", ".EC")) or n == "META-INF/MANIFEST.MF"), n
        if phase == "unsigned":
            assert not extra_sig, sorted(extra_sig)
        assert expected_names <= set(names), sorted(expected_names - set(names))[:5]
        # index
        h2, idx2 = parse_dir(z.read("assets/assets.sparsepck"))
        assert h2 == hdr and len(idx2) == len(idx) + len(NEW), len(idx2)
        by = {p: (ofs, size, md5, fl) for p, ofs, size, md5, fl in idx2}
        assert len(by) == len(idx2)
        for p, ofs, size, md5, fl in idx2:
            n = "assets/" + p
            data = z.read(n)
            assert n in set(names) and len(data) == size and hashlib.md5(data).digest() == md5 and ofs == 0 and fl == 0, p
        assert set(by) - set(src_by) == {p[len("assets/"):] for p in NEW}
        assert set(src_by) <= set(by)
        changed = sorted(p for p, old in src_by.items() if by[p] != old)
        expected_changed = sorted(p[len("assets/"):] for p in MOD_GDC if p not in NEW_GDC)
        assert len(changed) == len(expected_changed) == 29
        assert changed == expected_changed, (changed, expected_changed)
        # gdc bytes / remaps / untouched official entries
        for p in sorted(MOD_GDC):
            want = open(os.path.join(gdc_dir, os.path.basename(p)), "rb").read()
            got = z.read(p)
            assert got == want, p
            assert want[:4] == b"GDSC" and struct.unpack_from("<I", want, 4)[0] == 101 and struct.unpack_from("<I", want, 8)[0] == 0, p
        for p, want in REMAPS.items():
            assert z.read(p) == want, p
        allowed = set(MOD) | {"AndroidManifest.xml", "resources.arsc"}
        compared = 0
        for n in names:
            if n in NEW or n in MOD or n in allowed or n in extra_sig:
                continue
            assert z.read(n) == zs.read(n), n
            compared += 1
        assert not (src_set - SIG - set(names))
        # coexist patches
        man, arsc = z.read("AndroidManifest.xml"), z.read("resources.arsc")
        assert "org.mahou.escape.factory".encode("utf-16le") not in man and man.count("org.mahou.escape.modpack".encode("utf-16le")) == 3
        assert "逃出地下工厂".encode("utf-16le") not in arsc and arsc.count("地下工厂改版".encode("utf-16le")) == 42
        print(f"   index {len(idx2)}; replaced {len(changed)}; added {len(NEW)}; gdc {len(MOD_GDC)} exact; remaps {len(REMAPS)}; unchanged bytes {compared}; coexist manifest/arsc OK; extra sig entries {len(extra_sig)}")
print("ALL ANDROID STATIC CHECKS PASSED (coexist unsigned+signed)")

bt = BASE.parent / "apk/tools/bt/android-15"
java = BASE.parent / "apk/tools/jdk/jdk-17.0.21.1+2/bin/java.exe"
def inspect(*args):
    data = subprocess.check_output(list(args), stderr=subprocess.STDOUT)
    return data.decode("utf-8", errors="replace")

signature = inspect(java, "-jar", bt/"lib/apksigner.jar", "verify", "--verbose", "--print-certs", signed)
print(signature)
for v in (2,3):
    assert re.search(rf"Verified using v{v} scheme .*: true", signature)
assert "certificate SHA-256 digest: be682692969eba394cc9baef5f86c2785f36fbeaca97ed4f6b1caa58291b0edd" in signature
# aapt.exe on Windows needs an ASCII relative path, even for UTF-8 output.
link = OUT / "signed-check.apk"
shutil.copyfile(signed,link)
assert sha256_file(link) == sha256_file(signed)
badging = subprocess.check_output([bt/"aapt.exe","dump","badging",link.name],cwd=OUT).decode("utf-8")
subprocess.run([bt/"zipalign.exe","-c","-p","4",link.name],cwd=OUT,check=True)
print(badging)
assert "package: name='org.mahou.escape.modpack' versionCode='21' versionName='0.05'" in badging
assert "application-label:'地下工厂改版'" in badging
print("Signature and badging OK")
