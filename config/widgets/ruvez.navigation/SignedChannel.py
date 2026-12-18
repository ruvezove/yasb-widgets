"""Stage a bounded GitHub release from one fixed repository. Never executes assets."""
import argparse, hashlib, json, os, re, shutil, stat, sys, tempfile, time
from pathlib import Path
from urllib.request import build_opener, HTTPRedirectHandler, Request
from urllib.parse import urlparse
from apply_release import deploy, directory, recover, digest, entries, read_target, verify_directory, verify_package_paths
from verify_release import MAX_MANIFEST, MAX_ZIP, REPO, Rejected, bounded, checksafe, js, require

ASSETS={"yasb-update.json":MAX_MANIFEST,"yasb-update.sig":512,"yasb-update.zip":MAX_ZIP}
TAG=re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]{1,40})?\Z")
API="https://api.github.com/repos/"+REPO+"/releases/latest"
ALLOWED_CDN={"release-assets.githubusercontent.com","objects.githubusercontent.com"}

class Redirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        u=urlparse(newurl)
        require(u.scheme=="https" and u.netloc in ALLOWED_CDN and req.full_url.startswith("https://github.com/"+REPO+"/releases/download/"),
                "release redirect outside official asset hosts")
        return super().redirect_request(req,fp,code,msg,headers,newurl)

def fetch(url,limit):
    started=time.monotonic()
    parts=[]; size=0
    with build_opener(Redirects()).open(Request(url,headers={"User-Agent":"Ruve-YASB-Sync/1","Accept-Encoding":"identity"}),timeout=8) as f:
        require(f.headers.get("Content-Encoding","identity")=="identity","unsupported transfer encoding")
        declared=f.headers.get("Content-Length")
        if declared is not None:
            require(declared.isascii() and declared.isdigit() and len(declared)<12 and int(declared)<=limit,
                    "release input exceeds limit")
        while True:
            require(time.monotonic()-started<=12,"GitHub transfer expired")
            block=f.read1(min(65536,limit+1-size))
            require(time.monotonic()-started<=12,"GitHub transfer expired")
            if not block:break
            size+=len(block)
            require(size<=limit,"release input exceeds limit")
            parts.append(block)
    return b"".join(parts)

def approved_release(get=fetch, *, with_digests=False):
    p=js(get(API,MAX_MANIFEST))
    require(type(p) is dict and p.get("draft") is False and p.get("prerelease") is False,
            "not a published stable GitHub release")
    require(type(p.get("tag_name")) is str and TAG.fullmatch(p["tag_name"]),"unexpected release tag")
    assets=p.get("assets")
    require(type(assets) is list and len(assets)<=128,"invalid asset list")
    picked={}
    for a in assets:
        if type(a) is not dict or type(a.get("name")) is not str or a["name"] not in ASSETS:
            continue
        name=a["name"]
        require(name not in picked and type(a.get("size")) is int and 0<a["size"]<=ASSETS[name],"invalid release asset")
        url="https://github.com/"+REPO+"/releases/download/"+p["tag_name"]+"/"+name
        require(a.get("browser_download_url")==url,"asset outside the approved repository")
        if with_digests:
            declared=a.get("digest")
            require(type(declared) is str and re.fullmatch(r"sha256:[a-f0-9]{64}",declared),
                    "GitHub did not report the signed asset's SHA-256")
            picked[name]=url,a["size"],declared[7:]
        else:
            picked[name]=url,a["size"]
    require(set(picked)==ASSETS.keys(),"release has no signed update package")
    return p["tag_name"],picked

def stage(profile,trust,get=fetch):
    directory(profile); directory(trust)
    for name in ("public-key.json","inventory.json","sequence"):
        checksafe(trust/name)
        require((trust/name).is_file(),"no local signing policy enrolled")
    tag, assets=approved_release(get)
    tx=Path(tempfile.mkdtemp(prefix="preview-",dir=trust))
    try:
        for name,(url,size) in assets.items():
            b=get(url,ASSETS[name])
            require(len(b)==size,"release size changed")
            (tx/name).write_bytes(b)
        # Recognize an already applied release without loosening the monotonic apply gate.
        # Equality is proven by exact bytes of the previously verified package and a fresh signature check.
        floor_file=trust/"sequence"
        checksafe(floor_file)
        floor=js(bounded(floor_file,64))
        require(type(floor) is int and 0<=floor<2**31, "invalid sequence")
        if floor>0:
            previous=trust/f"ready-{floor}"
            if previous.is_dir():
                directory(previous)
                for n in ASSETS:
                    checksafe(previous/n)
                if all(bounded(tx/n,ASSETS[n])==bounded(previous/n,ASSETS[n]) for n in ASSETS):
                    from verify_release import verify
                    checked=verify(tx/"yasb-update.json",tx/"yasb-update.sig",trust/"public-key.json",
                                   trust/"inventory.json",tx/"yasb-update.zip",floor-1)
                    require(checked["sequence"]==floor,"unexpected installed sequence")
                    backup=trust/f"backup-{floor}"
                    directory(backup)
                    journal=backup/"journal.json";checksafe(journal)
                    record=js(bounded(journal,128*1024))
                    require(record.get("next")==floor,"invalid signed installation receipt")
                    marker=backup/"startup-rolled-back"
                    checksafe(marker)
                    if marker.is_file():
                        return {"ok":True,"tag":tag,"sequence":floor,"rolledBack":True,"changes":[],"newWidgets":[]}
                    prior=record["files"]; added=record.get("new",{})
                    entries(prior)
                    require(type(added) is dict,"invalid signed install receipt")
                    active=True
                    for name,pair in prior.items():
                        require(type(pair) is list and len(pair)==2,"invalid installed file receipt")
                        try:
                            active &= digest(read_target(profile,name)[1])==pair[1]
                        except (OSError,Rejected):
                            active=False
                    for ident,expected in added.items():
                        verify_package_paths(ident,list(expected))
                        try:
                            verify_directory(profile/"widgets"/ident,expected)
                        except (OSError,Rejected):
                            active=False
                    if not active:
                        return {"ok":True,"tag":tag,"sequence":floor,"notActive":True,"changes":[],"newWidgets":[]}
                    return {"ok":True,"tag":tag,"sequence":floor,"current":True,"changes":[],"newWidgets":[]}
        staged=deploy(profile,trust,*(tx/n for n in ASSETS))
        seq=staged["sequence"]
        dest=trust/f"ready-{seq}"
        if dest.exists():
            directory(dest)
            require(all(bounded(tx/n,ASSETS[n])==bounded(dest/n,ASSETS[n]) for n in ASSETS),
                    "different payload already staged for this sequence")
        else:
            tx.rename(dest)
        return {"ok":True,"tag":tag,"sequence":seq,"changes":staged["changes"],"newWidgets":staged["newWidgets"]}
    finally:
        if tx.exists():
            for n in ASSETS:
                f=tx/n
                if f.exists():
                    checksafe(f)
                    f.unlink()
            tx.rmdir()

def apply(profile,trust,seq):
    require(type(seq) is int and 0<seq<2**31,"invalid release sequence")
    ready=trust/f"ready-{seq}"
    directory(ready)
    preview=deploy(profile,trust,*(ready/n for n in ASSETS))
    require(preview["sequence"]==seq,"release does not match chosen sequence")
    return deploy(profile,trust,*(ready/n for n in ASSETS),apply=True)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("mode",choices=("stage","apply","recover"))
    parser.add_argument("--sequence",type=int,default=0)
    a=parser.parse_args()
    base=Path(os.environ["USERPROFILE"])/".config"
    profile,trust=base/"yasb",base/"ruvez-yasb-update"
    try:
        from TrustScope import verify_local_runtime
        verify_local_runtime(trust)
        if a.mode=="stage":
            result=stage(profile,trust)
        elif a.mode=="apply":
            result=apply(profile,trust,a.sequence)
        else:
            recover(profile,trust); result={"ok":True,"recovered":True}
        print(json.dumps(result,ensure_ascii=True)); return 0
    except (OSError,ValueError,RuntimeError) as exc:
        print(json.dumps({"ok":False,"error":str(exc) if isinstance(exc,Rejected) else "Нет доверенной настройки, файл занят или GitHub недоступен."},ensure_ascii=True))
        return 2
if __name__=="__main__":
    sys.exit(main())
