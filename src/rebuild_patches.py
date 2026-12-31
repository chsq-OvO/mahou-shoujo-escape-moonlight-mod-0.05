"""Regenerate both LF patches, apply to a second full 0.05fix copy, compare bytes."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import time

repo = Path(__file__).resolve().parents[1]
up = repo.parent / "upstream_0.05fix_src"
work = repo.parent / "staging" / ("patch-" + str(time.time_ns()))
delta = repo / "new_mod"
original = work / "base"
test = work / "apply"
patches = repo / "patches"
log = repo.parent / "out_accept" / "patches.log"
changes = []
additions = []
original.mkdir(parents=True)
patches.mkdir(exist_ok=True)
log.parent.mkdir(exist_ok=True)


def git(path, *args):
    return subprocess.check_output(["git", "-c", "core.autocrlf=false", "-c", "core.quotepath=false",
                                    "-c", "safe.directory=" + path.as_posix(), *args], cwd=path)


git(original, "init", "-q")
for file in sorted(delta.rglob("*.gd")):
    rel = file.relative_to(delta)
    source = up / rel
    dest = original / rel
    dest.parent.mkdir(exist_ok=True, parents=True)
    if source.is_file():
        dest.write_bytes(source.read_bytes().replace(b"\r\n", b"\n"))
        assert dest.read_bytes() != file.read_bytes(), rel
        changes.append(rel.as_posix())
    else:
        additions.append(rel.as_posix())
    assert b"\r" not in file.read_bytes(), rel
git(original, "add", "--", *changes)
for rel in changes + additions:
    shutil.copyfile(delta / rel, original / rel)
git(original, "add", "-N", "--", *additions)
paths = []
for group, names in [("changed-official", changes), ("new-files", additions)]:
    path = patches / f"{group}-{len(names)}.patch"
    data = git(original, "diff", "--no-color", "--no-ext-diff", "--", *names)
    assert data.count(b"diff --git ") == len(names) and b"\r" not in data
    path.write_bytes(data)
    paths.append(str(path))

shutil.copytree(up, test, ignore=shutil.ignore_patterns(".git", ".godot"))
for f in test.rglob("*.gd"):
    f.write_bytes(f.read_bytes().replace(b"\r\n", b"\n"))
git(test, "init", "-q")
git(test, "apply", "--check", *paths)
git(test, "apply", *paths)
with log.open("w", encoding="utf-8", newline="\n") as stream:
    print(test, file=stream)
    for rel in changes + additions:
        expected = (delta / rel).read_bytes()
        assert (test / rel).read_bytes() == expected, rel
        print(hashlib.sha256(expected).hexdigest(), rel, file=stream)
    result = f"git apply: exact {len(changes)} replacements + {len(additions)} additions"
    print(result, file=stream)
    print(result)
