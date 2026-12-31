"""Prepare copies of the supplied fixtures and additional negative cases."""
import hashlib
import json
import shutil
import sys
import zipfile
from pathlib import Path

src, dst = map(Path, sys.argv[1:])
dst.mkdir(parents=True, exist_ok=True)
for f in src.glob("*.zip"):
    if f.name.startswith(("real_", "valid_", "optional_", "invalid_", "legacy_004_bad_", "legacy_004_traversal", "legacy_003_")):
        shutil.copyfile(f, dst / f.name)
real = dst / "real_004_moonlight_save_test.zip"
assert hashlib.sha256(real.read_bytes()).hexdigest() == "789cd3579708039590f8ef91deaffbc807e0a83d49e6a00597d5c93b071580ec"
with zipfile.ZipFile(real) as z:
    data = {n: z.read(n) for n in z.namelist()}
meta = json.loads(data.pop("manifest.json"))
progress = "g2_escape_progress.cfg"


def pack(name, files, prefix="", **overrides):
    manifest = dict(meta, files={k: dict(size=len(v), sha256=hashlib.sha256(v).hexdigest())
                                 for k, v in files.items()})
    manifest.update(overrides)
    with zipfile.ZipFile(dst / (name + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for k, v in {**files, "manifest.json": json.dumps(manifest, ensure_ascii=False).encode()}.items():
            z.writestr(zipfile.ZipInfo(prefix + k), v)
        if name == "invalid_duplicate":
            z.writestr(zipfile.ZipInfo(progress), files[progress])


pack("valid_nested_slot4", {progress: b"[escape]\ncredit=4000\nplay_seconds=63.5\n"}, "folder/",
     source_slot=4, source_slot_name="槽位 4")
pack("invalid_duplicate", data)
pack("invalid_role", {**data, "g2_unrecognized.cfg": b"xyz"})
pack("invalid_double_role", {**data, "g2_escape_progress_preset.cfg": data[progress]})
pack("invalid_mixed", {progress: data[progress], "g3_talents.cfg": data["g2_talents.cfg"]})
pack("invalid_format", data, format=2)
pack("invalid_object", {**data, "g2_talents.cfg": b'[a]\nb=Object("Node")\n'})
pack("invalid_empty", {progress: b"[escape]\ncredit=0\n"})
for name, offset in [("encrypted", 6), ("localname", 30), ("localcrc", 14), ("localsize", 18)]:
    raw = bytearray(real.read_bytes())
    raw[offset] ^= 1
    (dst / ("invalid_" + name + ".zip")).write_bytes(raw)
