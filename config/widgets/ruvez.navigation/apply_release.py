"""Apply an already signed package offline to an enrolled, stopped YASB profile."""
import argparse, csv
import hashlib
import io
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import zipfile

from verify_release import MAX_ZIP, Rejected, bounded, checksafe, js, path_set, require, verify


def digest(data):
    return hashlib.sha256(data).hexdigest()


def directory(path):
    for item in [*reversed(path.parents), path]:
        st = item.lstat()
        require(stat.S_ISDIR(st.st_mode) and not getattr(st, "st_file_attributes", 0) & 0x400,
                "unsafe directory or reparse point")


def stopped():
    require(os.name == "nt", "Windows only")
    path = Path(os.environ["SystemRoot"]) / "System32" / "tasklist.exe"
    result = subprocess.run([path, "/FO", "CSV", "/NH"],
                            capture_output=True, timeout=5, check=True)
    rows = list(csv.reader(result.stdout.decode("latin-1").splitlines()))
    require(rows and all(len(row) == 5 and row[1].strip().isdigit() for row in rows) and not result.stderr,
            "cannot verify running processes")
    require(not any(row[0].lower() == "yasb.exe" for row in rows), "close YASB before applying")


def write(path, data):
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())


def entries(files):
    path_set(files)
    for name in files:
        parts = name.split("/")
        require(parts[0] in {"widgets", "layouts", "themes"} and len(parts) >= 2
                and Path(name).suffix in {".qml", ".js"}
                and Path(name).stem.lower() not in {"config", "settings", "preferences", "state", "history"},
                "only managed QML/JS source can be updated")


def read_target(root, name):
    target = root / name
    directory(target.parent)
    checksafe(target)
    return target, bounded(target, 16 * 1024 * 1024)


def restore(root, tx, records, replace=os.replace, applied=None):
    for index, (name, hashes) in reversed(list(enumerate(records.items()))):
        if applied is not None and name not in applied:
            continue
        target, current = read_target(root, name)
        before, after = hashes
        if digest(current) == before:
            continue
        require(digest(current) == after, "changed since transaction; backup retained")
        original = tx / f"{index}.old"
        checksafe(original)
        prior = bounded(original, 16 * 1024 * 1024)
        require(digest(prior) == before, "backup integrity mismatch")
        temp = tx / f"{index}.restore"
        if temp.exists():
            checksafe(temp)
            require(temp.read_bytes() == prior, "recovery scratch mismatch")
        else:
            write(temp, prior)
        replace(temp, target)
        require(digest(read_target(root, name)[1]) == before, "rollback verification failed")


def deploy(root, trust, manifest, sig, archive, *, apply=False, replace=os.replace, check_running=stopped):
    root, trust = [Path(os.path.abspath(p)) for p in (root, trust)]
    directory(root)
    directory(trust)
    require(trust.parent == root.parent and trust != root, "trust must be a distinct sibling directory")
    floor = trust / "sequence"
    checksafe(floor)
    seq = js(bounded(floor, 64))
    require(type(seq) is int and 0 <= seq <= 2**31 - 1, "invalid locally installed sequence")
    release = verify(manifest, sig, trust/"public-key.json", trust/"inventory.json", archive, seq)
    entries(release["files"])
    package = bounded(archive, MAX_ZIP)
    require(digest(package) == release["archiveSha256"], "archive changed between check and staging")
    changed = {}
    with zipfile.ZipFile(io.BytesIO(package)) as z:
        for name in release["files"]:
            _, old = read_target(root, name)
            new = z.read(name)
            if old != new:
                changed[name] = (old, new)
    if not apply:
        return {"sequence": release["sequence"], "changes": list(changed), "applied": False}
    check_running()
    tx = trust / "pending"
    tx.mkdir()  # exclusive writer; never steal a lock left by a stopped process
    records = {n: [digest(old), digest(new)] for n,(old,new) in changed.items()}
    committed = {}
    try:
        require(js(bounded(floor, 64)) == seq, "release changed during preparation")
        for i, (old,new) in enumerate(changed.values()):
            write(tx/f"{i}.old", old)
            write(tx/f"{i}.new", new)
        write(tx/"journal.json", json.dumps({"base":seq,"next":release["sequence"],"files":records}).encode())
        check_running()
        for i, (name, (old, new)) in enumerate(changed.items()):
            target, actual = read_target(root, name)
            require(actual == old, "local concurrent edit; update abandoned")
            replace(tx/f"{i}.new", target)
            committed[name] = records[name]
            require(read_target(root, name)[1] == new, "installation verification failed")
        write(tx/"next", str(release["sequence"]).encode())
        replace(tx/"next", floor)  # commit marker; previous files saved even after success
    except Exception:
        if (tx/"journal.json").is_file() and js(bounded(floor, 64)) == seq:
            restore(root, tx, records, replace, committed)
        tx.rename(trust/f"aborted-{os.urandom(8).hex()}")
        raise
    tx.rename(trust/f"backup-{release['sequence']}")
    return {"sequence":release["sequence"], "changes":list(changed), "applied":True}


def recover(root, trust):
    root, trust = [Path(os.path.abspath(p)) for p in (root, trust)]
    directory(root)
    directory(trust)
    require(trust.parent == root.parent and trust != root, "trust must be a distinct sibling directory")
    stopped()
    tx = trust / "pending"
    directory(tx)
    floor = trust / "sequence"
    checksafe(floor)
    state = js(bounded(floor, 64))
    journal = tx / "journal.json"
    checksafe(journal)
    info = js(bounded(journal, 128*1024))
    require(type(info) is dict and set(info) == {"base", "next", "files"}
            and type(info["files"]) is dict and type(info["base"]) is int
            and type(info["next"]) is int and 0 <= info["base"] < info["next"] <= 2**31-1,
            "journal invalid; retain for manual recovery")
    require(state in (info["base"], info["next"]), "ambiguous recovery; retain backup")
    entries(info["files"])
    from verify_release import SHA
    require(all(type(v) is list and len(v) == 2 and all(type(h) is str and SHA.fullmatch(h) for h in v)
                for v in info["files"].values()), "journal digest invalid")
    if state == info["base"]:
        restore(root, tx, info["files"])
    else:
        for name, (_, after) in info["files"].items():
            require(digest(read_target(root, name)[1]) == after, "commit interrupted or local data changed")
    tx.rename(trust/f"recovered-{os.urandom(8).hex()}")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("profile", "trust"):
        p.add_argument("--"+key, type=Path, required=True)
    for key in ("manifest", "signature", "zip"):
        p.add_argument("--"+key, type=Path)
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--apply", action="store_true")
    mode.add_argument("--recover", action="store_true")
    a = p.parse_args()
    try:
        if a.recover:
            recover(a.profile,a.trust)
            print("Recovery complete.")
        else:
            require(all((a.manifest,a.signature,a.zip)), "manifest, signature and ZIP required")
            print(json.dumps(deploy(a.profile,a.trust,a.manifest,a.signature,a.zip,apply=a.apply),ensure_ascii=True))
    except (ValueError, OSError, RuntimeError, zipfile.BadZipFile, subprocess.SubprocessError) as exc:
        print("Update refused: "+(str(exc) if isinstance(exc,Rejected) else "file conflict or invalid input; check for retained backup"),
              file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
