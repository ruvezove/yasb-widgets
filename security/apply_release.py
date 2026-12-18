"""Apply an already signed package offline to an enrolled, stopped YASB profile."""
import argparse, csv
import hashlib
import io
import json
import os, re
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


def approved_new(root, trust, names):
    """Only wholly new, explicitly enrolled flat ruvez add-ons. Existing files still use entries()."""
    missing={}
    existing=[]
    path_set(names)
    for n in names:
        parts=n.split("/")
        if len(parts)==3 and parts[0]=="widgets" and not os.path.lexists(root/"/".join(parts[:2])):
            require(re.fullmatch(r"ruvez\.[a-z][a-z0-9]{1,47}",parts[1]),"invalid new widget ID")
            missing.setdefault(parts[1],[]).append(parts[2])
        else:
            existing.append(n)
    entries(existing)
    if missing:
        directory(root/"widgets")
        policy=trust/"new-widgets.json"
        checksafe(policy)
        require(policy.is_file(),"new widget must be enrolled locally before installing")
        allowed=js(bounded(policy,64*1024))
        require(type(allowed) is dict,"invalid new widget policy")
        for ident, fs in missing.items():
            verify_package_paths(ident,fs)
            require(type(allowed.get(ident)) is list and sorted(allowed[ident])==sorted(fs),
                    "new widget file set not approved")
    return existing,missing


def verify_package_paths(ident, fs):
    require(type(fs) is list and 2<=len(fs)<=24,"invalid widget file count")
    require(re.fullmatch(r"ruvez\.[a-z][a-z0-9]{1,47}",ident) is not None,"invalid widget ID")
    require(all(type(n) is str and "/" not in n for n in fs),"new widget must be flat")
    path_set(fs)
    require("manifest.json" in fs,"new widget missing manifest")
    entries(["widgets/"+ident+"/"+n for n in fs if n!="manifest.json"])
    require(any(n.lower()==ident.split(".")[1]+".qml" for n in fs),"missing widget entry point")


def verify_widget_manifest(ident,data):
    require(len(data)<=8192,"widget metadata too big")
    meta=js(data)
    require(type(meta) is dict and {"id","type","title","version"}<=set(meta)
            and set(meta)<={"id","type","title","version","description","released"}
            and meta["id"]==ident and meta["type"]=="widget"
            and type(meta["version"]) is int and 1<=meta["version"]<2**31,
            "invalid new widget metadata")
    for k in ("title","description","released"):
        if k in meta:require(type(meta[k]) is str and 0<len(meta[k])<=256
                             and all(ord(ch)>=32 for ch in meta[k]),"invalid widget text")


def verify_directory(base, file_hashes):
    directory(base)
    require(set(p.name for p in base.iterdir())==set(file_hashes),"widget folder changed; retain journal")
    for leaf, expected in file_hashes.items():
        p=base/leaf
        checksafe(p)
        require(digest(bounded(p,16*1024*1024))==expected,"new widget digest mismatch")


def undo_new(root, tx, new_records, installed=None):
    for ident, hashes in reversed(list(new_records.items())):
        if installed is not None and ident not in installed:
            continue
        target=root/"widgets"/ident
        if not os.path.lexists(target):
            continue
        verify_directory(target,hashes)
        restored=tx/("undo-"+ident)
        require(not os.path.lexists(restored),"rollback collision")
        target.rename(restored)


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
    existing,missing=approved_new(root,trust,release["files"])
    package = bounded(archive, MAX_ZIP)
    require(digest(package) == release["archiveSha256"], "archive changed between check and staging")
    changed = {}
    new_payload = {}
    with zipfile.ZipFile(io.BytesIO(package)) as z:
        for ident,fs in missing.items():
            new_payload[ident]={n:z.read("widgets/"+ident+"/"+n) for n in fs}
            verify_widget_manifest(ident,new_payload[ident]["manifest.json"])
        for name in existing:
            _, old = read_target(root, name)
            new = z.read(name)
            if old != new:
                changed[name] = (old, new)
    if not apply:
        return {"sequence": release["sequence"], "changes": list(changed), "newWidgets":list(new_payload), "applied": False}
    check_running()
    tx = trust / "pending"
    tx.mkdir()  # exclusive writer; never steal a lock left by a stopped process
    records = {n: [digest(old), digest(new)] for n,(old,new) in changed.items()}
    committed = {}
    new_committed=[]
    new_records={ident:{n:digest(d) for n,d in files.items()} for ident,files in new_payload.items()}
    try:
        require(js(bounded(floor, 64)) == seq, "release changed during preparation")
        for i, (old,new) in enumerate(changed.values()):
            write(tx/f"{i}.old", old)
            write(tx/f"{i}.new", new)
        for ident,files in new_payload.items():
            fresh=tx/("new-"+ident)
            fresh.mkdir()
            for n,data in files.items():write(fresh/n,data)
        write(tx/"journal.json", json.dumps({"base":seq,"next":release["sequence"],"files":records,"new":new_records}).encode())
        check_running()
        for i, (name, (old, new)) in enumerate(changed.items()):
            target, actual = read_target(root, name)
            require(actual == old, "local concurrent edit; update abandoned")
            replace(tx/f"{i}.new", target)
            committed[name] = records[name]
            require(read_target(root, name)[1] == new, "installation verification failed")
        for ident,hashes in new_records.items():
            target=root/"widgets"/ident
            require(not os.path.lexists(target),"new widget already appeared; no overwrite")
            (tx/("new-"+ident)).rename(target)
            new_committed.append(ident)
            verify_directory(target,hashes)
        write(tx/"next", str(release["sequence"]).encode())
        replace(tx/"next", floor)  # commit marker; previous files saved even after success
    except Exception:
        if (tx/"journal.json").is_file() and js(bounded(floor, 64)) == seq:
            undo_new(root,tx,new_records,new_committed)
            restore(root, tx, records, replace, committed)
        tx.rename(trust/f"aborted-{os.urandom(8).hex()}")
        raise
    tx.rename(trust/f"backup-{release['sequence']}")
    return {"sequence":release["sequence"], "changes":list(changed), "newWidgets":list(new_payload), "applied":True}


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
    require(type(info) is dict and set(info) in ({"base", "next", "files"},{"base","next","files","new"})
            and type(info["files"]) is dict and type(info["base"]) is int
            and type(info["next"]) is int and 0 <= info["base"] < info["next"] <= 2**31-1,
            "journal invalid; retain for manual recovery")
    require(state in (info["base"], info["next"]), "ambiguous recovery; retain backup")
    entries(info["files"])
    from verify_release import SHA
    require(all(type(v) is list and len(v) == 2 and all(type(h) is str and SHA.fullmatch(h) for h in v)
                for v in info["files"].values()), "journal digest invalid")
    added=info.get("new",{})
    require(type(added) is dict,"invalid new widget journal")
    for ident, hashes in added.items():
        require(type(hashes) is dict,"invalid new widget journal")
        verify_package_paths(ident,list(hashes))
        require(all(type(h) is str and SHA.fullmatch(h) for h in hashes.values()),"invalid new widget hash")
    if state == info["base"]:
        undo_new(root,tx,added)
        restore(root, tx, info["files"])
    else:
        for ident,hashes in added.items():verify_directory(root/"widgets"/ident,hashes)
        for name, (_, after) in info["files"].items():
            require(digest(read_target(root, name)[1]) == after, "commit interrupted or local data changed")
    tx.rename(trust/f"recovered-{os.urandom(8).hex()}")


def restore_committed(root,trust,seq,guard=stopped):
    """Restore exact originals after a failed startup; never decrease signed sequence."""
    directory(root);directory(trust)
    guard()
    tx=trust/f"backup-{seq}"
    directory(tx)
    journal=tx/"journal.json"; floor=trust/"sequence"
    checksafe(journal); checksafe(floor)
    info=js(bounded(journal,128*1024))
    require(info.get("next")==seq==js(bounded(floor,64)),"rollback mismatched sequence")
    records=info["files"]; added=info.get("new",{})
    entries(records)
    from verify_release import SHA
    for item, pair in records.items():
        require(type(pair) is list and len(pair)==2 and all(type(h) is str and SHA.fullmatch(h) for h in pair),
                "invalid old widget journal")
        require(digest(read_target(root,item)[1])==pair[1],"installed file changed; no startup rollback")
    for ident,hashes in added.items():
        verify_package_paths(ident,list(hashes))
        verify_directory(root/"widgets"/ident,hashes)
    undo_new(root,tx,added)
    restore(root,tx,records)
    write(tx/"startup-rolled-back",b"Signed sequence retained; code restored.\n")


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
