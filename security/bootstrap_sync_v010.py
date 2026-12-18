"""Bootstrap a reviewed Sync add-on onto exact Setup v0.1.0; offline only."""
import argparse, hashlib, os, stat, tempfile
from pathlib import Path
from apply_release import directory, stopped, read_target, write
from verify_release import checksafe, require, bounded

OLD = "65f2bd5de00670d876f4db4847ab69947715691912eaf2608b1b559a0e8d072e"
NAMES = ("WidgetUpdates.qml","SignedChannel.py","Sync-Widgets.ps1","verify_release.py","apply_release.py")
PACKAGES = Path("widgets/ruvez.navigation")

def upgrade(profile,bundle,apply=False,guard=stopped,replace=os.replace):
    profile=Path(os.path.abspath(profile))
    target=profile/PACKAGES; source=bundle/"config"/PACKAGES
    directory(target); directory(source)
    before={}
    for name in NAMES:
        p=target/name
        checksafe(p)
        before[name]=bounded(p,256*1024) if p.exists() else None
    require(before[NAMES[0]] is not None and hashlib.sha256(before[NAMES[0]]).hexdigest()==OLD
            and all(before[n] is None for n in NAMES[1:]),"unrecognized setup or local modifications; not changed")
    after={}
    for n in NAMES:
        p=source/n; checksafe(p)
        after[n]=bounded(p,256*1024)
    if not apply:
        return NAMES
    guard()
    tx = Path(tempfile.mkdtemp(prefix="ruvez-sync-bootstrap-",dir=profile.parent))
    applied=[]
    for n,data in after.items():
        write(tx/n,data)
    write(tx/"WidgetUpdates.original.qml",before[NAMES[0]])
    try:
        guard()
        for n in (*NAMES[1:],NAMES[0]):
            p=target/n
            checksafe(p)
            if n==NAMES[0]:
                require(bounded(p,256*1024)==before[n],"profile changed during migration")
                replace(tx/n,p)
                applied.append(n)
            else:
                require(not p.exists(),"profile changed during migration")
                os.rename(tx/n,p)  # Windows refuses an existing destination
                applied.append(n)
            require(bounded(p,256*1024)==after[n],"copy verification failed")
    except Exception:
        for n in reversed(applied):
            p=target/n; checksafe(p)
            require(bounded(p,256*1024)==after[n],"local edit during migration; backup retained")
            if n==NAMES[0]:
                original=tx/"WidgetUpdates.original.qml"
                scratch=tx/"WidgetUpdates.recover.qml"
                write(scratch,bounded(original,256*1024))
                replace(scratch,p)
            else:
                p.unlink()
        raise
    return tx

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--apply",action="store_true")
    a=p.parse_args()
    profile=Path(os.environ["USERPROFILE"])/".config/yasb"
    result=upgrade(profile,Path(__file__).resolve().parent.parent,a.apply)
    print(f"Backup: {result}" if a.apply else "Exact v0.1.0 found. Five files can be migrated; nothing applied.")
