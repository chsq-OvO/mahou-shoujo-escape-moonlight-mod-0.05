"""Build the unsigned 0.05 coexist package from upstream 0.05fix."""
from pathlib import Path
import hashlib
import os
import struct
import sys
import zipfile

sys.stdout.reconfigure(encoding="utf-8")
REPO = Path(__file__).resolve().parent
BASE = REPO.parent
UPDATE = BASE / "staging"
WORK = UPDATE / "android_work"
OUT = UPDATE / "apk_out"
SRC = BASE / "official_downloads/MahouEscape-0.05fix-Android.apk"
for folder in (WORK, OUT):
    folder.mkdir(parents=True, exist_ok=True)
OFFICIAL_SHA256 = "a4a0dd3a92cf0f88fdc9181a0d29540fd5af18be8b0627621161f142ef383022"
OFFICIAL_SIZE = 401922401
OFFICIAL_ENTRIES = 4879
MOD = REPO / "new_mod"
SCRIPTS = {p.relative_to(MOD).as_posix() + "c": p.name + "c" for p in sorted(MOD.rglob("*.gd"))}
assert len(set(SCRIPTS.values())) == len(SCRIPTS)
NEW_GDC = {p for p in SCRIPTS if not (BASE / "upstream_0.05fix_src" / p[:-1]).exists()}
REMAPS = {p[:-1] + ".remap": SCRIPTS[p][:-1] + ".remap" for p in NEW_GDC}
NEW_FILES = NEW_GDC | set(REMAPS)
NAME = "逃出地下工厂_改版_0.05"
SIG_FILES = {"META-INF/MANIFEST.MF", "META-INF/FACTORY.SF", "META-INF/FACTORY.RSA"}
EXPECTED_MTIME_NEW = (2026, 12, 27, 0, 0, 0)
GDC_DIRS = {
    "coexist": os.path.join(UPDATE, "compiled_android"),
}
VARIANT_FILES = {"coexist": "unsigned-coexist.apk"}


def parse_pck_dir(data):
    magic, ver, maj, minr, pat, flags = struct.unpack_from("<I5I", data, 0)
    file_base, dir_off = struct.unpack_from("<QQ", data, 24)
    assert (magic, ver, flags, file_base, dir_off) == (0x43504447, 4, 6, 0, 104), (
        hex(magic), ver, flags, file_base, dir_off
    )
    header = bytes(data[:dir_off])
    pos = dir_off
    count = struct.unpack_from("<I", data, pos)[0]
    pos += 4
    entries = []
    for _ in range(count):
        sl = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        raw = data[pos:pos + sl]
        pos += sl
        path = raw.rstrip(b"\x00").decode("utf-8")
        assert b"\x00" not in raw.rstrip(b"\x00")
        ofs, size = struct.unpack_from("<QQ", data, pos)
        pos += 16
        md5 = data[pos:pos + 16]
        pos += 16
        fl = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        entries.append([path, ofs, size, md5, fl])
    assert pos == len(data), (pos, len(data))
    return header, entries


def build_pck_dir(header, entries):
    out = bytearray(header)
    out += struct.pack("<I", len(entries))
    for path, ofs, size, md5, fl in entries:
        pb = path.encode("utf-8")
        pad = (-len(pb)) % 4
        out += struct.pack("<I", len(pb) + pad)
        out += pb + b"\x00" * pad
        out += struct.pack("<QQ", ofs, size) + md5 + struct.pack("<I", fl)
    return bytes(out)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(4 * 1024 * 1024), b""):
            h.update(b)
    return h.hexdigest()


def main():
    actual_size = os.path.getsize(SRC)
    actual_sha = sha256_file(SRC)
    assert actual_size == OFFICIAL_SIZE and actual_sha == OFFICIAL_SHA256, (actual_size, actual_sha)
    print(f"official APK verified: {actual_size} bytes, sha256={actual_sha[:16]}…")

    zsrc = zipfile.ZipFile(SRC)
    orig_infos = zsrc.infolist()
    orig_names = {i.filename for i in orig_infos}
    assert zsrc.testzip() is None and SIG_FILES <= orig_names
    header_o, base_entries = parse_pck_dir(zsrc.read("assets/assets.sparsepck"))
    by_official = {e[0]: e for e in base_entries}
    assert len(by_official) == len(base_entries) == OFFICIAL_ENTRIES
    for p, ofs, size, md5, fl in base_entries:
        n = "assets/" + p
        data = zsrc.read(n)
        assert len(data) == size and hashlib.md5(data).digest() == md5 and ofs == 0 and fl == 0, p
    print("official sparse index checked:", len(base_entries), "entries; all sizes/md5 match")

    existing_targets = [rel for rel in SCRIPTS if rel in by_official]
    assert len(SCRIPTS) == 32 and len(existing_targets) == 29
    assert len(NEW_GDC) == len(REMAPS) == 3 and len(NEW_FILES) == 6
    assert set(existing_targets) == set(SCRIPTS) - NEW_GDC
    assert not (NEW_FILES & set(by_official)) and not (set(REMAPS) & set(by_official))
    print(f"existing official scripts to replace: {len(existing_targets)}; new gdc/remap files: {len(NEW_FILES)}")

    old_pkg, new_pkg = "org.mahou.escape.factory", "org.mahou.escape.modpack"
    old_label, new_label = "逃出地下工厂", "地下工厂改版"
    assert len(old_pkg) == len(new_pkg) and len(old_label) == len(new_label)

    def patched_manifest():
        d = zsrc.read("AndroidManifest.xml")
        a, b = old_pkg.encode("utf-16le"), new_pkg.encode("utf-16le")
        assert d.count(a) == 3
        d = d.replace(a, b)
        assert a not in d and b in d
        # Keep all UTF-16 pool offsets unchanged, including the terminator.
        old = b"\x07\x00" + "0.05fix".encode("utf-16le") + bytes(2)
        new = b"\x04\x00" + "0.05".encode("utf-16le") + bytes(8)
        assert d.count(old) == 1 and len(old) == len(new)
        return d.replace(old, new)

    def patched_arsc():
        d = zsrc.read("resources.arsc")
        a, b = old_label.encode("utf-16le"), new_label.encode("utf-16le")
        assert d.count(a) == 42
        d = d.replace(a, b)
        assert a not in d and b in d
        return d

    manifest_patched = patched_manifest()
    arsc_patched = patched_arsc()

    def make_payload(variant):
        gdc_dir = GDC_DIRS[variant]
        entries = [list(e) for e in base_entries]
        replacements = {}
        # --- game scripts
        for rel, compiled_name in SCRIPTS.items():
            path = os.path.join(gdc_dir, compiled_name)
            data = open(path, "rb").read()
            assert data[:4] == b"GDSC" and struct.unpack_from("<I", data, 4)[0] == 101 and struct.unpack_from("<I", data, 8)[0] == 0, (variant, rel)
            key = "assets/" + rel
            if rel in by_official:
                e = by_official[rel]
                # find the mutable entry in this fresh list
                ent = next(x for x in entries if x[0] == rel)
                ent[1] = 0
                ent[2] = len(data)
                ent[3] = hashlib.md5(data).digest()
                ent[4] = 0
                action = "replace"
            else:
                entries.append([rel, 0, len(data), hashlib.md5(data).digest(), 0])
                action = "add"
            replacements[key] = data
            print(f"  [{variant}] {action:7s} {rel:46s} {len(data):8d} md5={hashlib.md5(data).hexdigest()[:10]}")
        # --- remaps for the new scripts
        for rel_remap, compiled_name in REMAPS.items():
            data = open(os.path.join(gdc_dir, compiled_name), "rb").read()
            gdc_rel = rel_remap[:-len(".gd.remap")] + ".gdc"
            expect = ('[remap]\n\npath="res://' + gdc_rel + '"\n').encode("utf-8")
            assert data == expect, (variant, rel_remap, data)
            entries.append([rel_remap, 0, len(data), hashlib.md5(data).digest(), 0])
            replacements["assets/" + rel_remap] = data
            print(f"  [{variant}] add     {rel_remap:46s} {len(data):8d} bytes")
        new_index = build_pck_dir(header_o, entries)
        h2, e2 = parse_pck_dir(new_index)
        assert h2 == header_o and e2 == entries
        assert len(entries) == len(base_entries) + len(NEW_FILES), len(entries)
        replacements["assets/assets.sparsepck"] = new_index
        print(f"  [{variant}] sparse index: {len(entries)} entries, {len(new_index)} bytes")
        return replacements

    def build_variant(variant, out_path):
        replacements = make_payload(variant)
        replacements["AndroidManifest.xml"] = manifest_patched
        replacements["resources.arsc"] = arsc_patched
        tmp = out_path + ".part"
        with zipfile.ZipFile(tmp, "w", allowZip64=True) as zout:
            zout.comment = zsrc.comment
            for info in orig_infos:
                name = info.filename
                if name in SIG_FILES:
                    continue
                zi = zipfile.ZipInfo(name, info.date_time)
                zi.compress_type = info.compress_type
                zi.external_attr = info.external_attr
                zi.internal_attr = info.internal_attr
                zi.create_system = info.create_system
                if name in replacements:
                    data = replacements[name]
                    zi.comment = info.comment
                    zout.writestr(zi, data, compress_type=info.compress_type)
                else:
                    data = zsrc.read(info)
                    zi.extra = info.extra
                    zi.comment = info.comment
                    zout.writestr(zi, data, compress_type=info.compress_type)
            for name in sorted(NEW_FILES):
                zi = zipfile.ZipInfo("assets/" + name, EXPECTED_MTIME_NEW)
                zi.compress_type = zipfile.ZIP_DEFLATED
                zout.writestr(zi, replacements["assets/" + name], compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        os.replace(tmp, out_path)
        z = zipfile.ZipFile(out_path)
        names = set(z.namelist())
        assert len(names) == len(z.infolist()) and z.testzip() is None and not (SIG_FILES & names)
        assert all(("assets/" + n) in names for n in NEW_FILES)
        print(f"[{variant}] wrote {out_path}: {os.path.getsize(out_path)} bytes, {len(z.infolist())} entries, CRC OK")

    wanted = sys.argv[1:] or ["coexist"]
    for variant in wanted:
        assert variant in VARIANT_FILES, "only the coexist (standard) variant is built: " + variant
        build_variant(variant, os.path.join(OUT, VARIANT_FILES[variant]))


if __name__ == "__main__":
    main()
