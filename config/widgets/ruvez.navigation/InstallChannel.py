"""User-initiated, local, restart-safe handoff of a previously verified YASB update."""
import argparse
import csv
import hashlib
import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time

from apply_release import deploy,directory,stopped,write,restore_committed
from SignedChannel import ASSETS,apply,approved_release
from verify_release import Rejected,bounded,checksafe,js,require

WAIT_FLAGS=subprocess.CREATE_NO_WINDOW if os.name=="nt" else 0
DETACH=(subprocess.DETACHED_PROCESS|subprocess.CREATE_NEW_PROCESS_GROUP|
        subprocess.CREATE_BREAKAWAY_FROM_JOB) if os.name=="nt" else 0

class WindowsYasb:
    def __init__(self, profile):
        require(os.name=="nt","Windows only")
        self.profile=profile
        self.started=None
        self.inst=Path(os.environ["ProgramFiles"])/"YASB"
        self.exe=self.inst/"yasb.exe";self.cli=self.inst/"yasbc.exe"
        directory(self.inst)
        for path in (self.exe,self.cli):
            checksafe(path)
            require(path.is_file(),"official YASB installation required")
        require(Path(os.environ.get("YASB_CONFIG_HOME",str(profile)))==profile,"custom profile handoff unavailable")

    def pids(self,name):
        path=Path(os.environ["SystemRoot"])/"System32/tasklist.exe"
        r=subprocess.run([path,"/FO","CSV","/NH"],capture_output=True,timeout=8,check=True,creationflags=WAIT_FLAGS)
        values=list(csv.reader(r.stdout.decode("latin1").splitlines()))
        require(values and all(len(r)==5 and r[1].strip().isdigit() for r in values) and not r.stderr,"process check failed")
        return {int(x[1]) for x in values if x[0].lower()==name.lower()}

    def identity(self,pid,exe=None):
        k=ctypes.WinDLL("kernel32",use_last_error=True)
        op=k.OpenProcess;op.argtypes=[wintypes.DWORD,wintypes.BOOL,wintypes.DWORD];op.restype=wintypes.HANDLE
        query=k.QueryFullProcessImageNameW;query.argtypes=[wintypes.HANDLE,wintypes.DWORD,wintypes.LPWSTR,ctypes.POINTER(wintypes.DWORD)]
        gettime=k.GetProcessTimes;gettime.argtypes=[wintypes.HANDLE,*[ctypes.POINTER(wintypes.FILETIME)]*4]
        close=k.CloseHandle;close.argtypes=[wintypes.HANDLE]
        handle=op(0x1000,0,pid)
        require(bool(handle),"YASB owner not available")
        try:
            size=wintypes.DWORD(32768); buf=ctypes.create_unicode_buffer(size.value)
            require(query(handle,0,buf,ctypes.byref(size))!=0,"YASB image lookup failed")
            when=[wintypes.FILETIME() for _ in range(4)]
            require(gettime(handle,*map(ctypes.byref,when))!=0,"YASB process identity failed")
            birth=(when[0].dwHighDateTime<<32)|when[0].dwLowDateTime
            require(os.path.normcase(buf.value)==os.path.normcase(str(exe or self.exe)),"unexpected process executable")
            return birth
        finally:
            close(handle)

    def request_owner(self):
        host=os.getppid()
        host_image=self.profile/"widgets/ruvez.navigation/SyncHost.exe"
        checksafe(host_image)
        self.identity(host,host_image)
        k=ctypes.WinDLL("kernel32",use_last_error=True)
        class ProcessEntry(ctypes.Structure):
            _fields_=[("size",wintypes.DWORD),("usage",wintypes.DWORD),("pid",wintypes.DWORD),
                      ("heap",ctypes.c_size_t),("module",wintypes.DWORD),("threads",wintypes.DWORD),
                      ("parent",wintypes.DWORD),("priority",ctypes.c_long),("flags",wintypes.DWORD),
                      ("image",wintypes.WCHAR*260)]
        snap=k.CreateToolhelp32Snapshot;snap.argtypes=[wintypes.DWORD,wintypes.DWORD];snap.restype=wintypes.HANDLE
        first=k.Process32FirstW;first.argtypes=[wintypes.HANDLE,ctypes.POINTER(ProcessEntry)]
        follow=k.Process32NextW;follow.argtypes=[wintypes.HANDLE,ctypes.POINTER(ProcessEntry)]
        close=k.CloseHandle;close.argtypes=[wintypes.HANDLE]
        h=snap(2,0)
        require(h not in (None,0,ctypes.c_void_p(-1).value),"host parent not verifiable")
        try:
            e=ProcessEntry();e.size=ctypes.sizeof(e)
            ok=first(h,ctypes.byref(e))
            while ok:
                if e.pid==host:
                    return int(e.parent)
                ok=follow(h,ctypes.byref(e))
        finally:
            close(h)
        raise Rejected("requesting application no longer matches")
 
    def owner(self,pid,birth=None):
        require(self.pids("yasb.exe")=={pid},"exactly the requesting YASB instance must be active")
        actual=self.identity(pid)
        require(birth is None or actual==birth,"YASB owner changed")
        return actual

    def keep_intent(self):
        if self.pids("KeepDisplayLit.exe"):
            p=Path(os.environ["LOCALAPPDATA"])/"YASB/display-hold-intent.txt"
            checksafe(p)
            require(p.is_file() and bounded(p,32).strip()==b"1","cannot preserve display-hold mode")
            return True
        return False

    def stop(self,pid,birth):
        self.owner(pid,birth)
        subprocess.run([self.cli,"stop"],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL,creationflags=WAIT_FLAGS,timeout=14,check=True)
        until=time.monotonic()+12
        while time.monotonic()<until:
            if not self.pids("yasb.exe"):return
            time.sleep(.3)
        raise Rejected("YASB did not stop; nothing applied")

    def empty(self):
        return not self.pids("yasb.exe")

    def start(self):
        require(self.empty(),"another YASB instance already started")
        log=self.profile/"yasb.log"
        checksafe(log)
        offset=log.stat().st_size if log.is_file() else 0
        self.started=None
        p=subprocess.Popen([self.exe],cwd=self.inst,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL,close_fds=True,creationflags=DETACH)
        until=time.monotonic()+15
        while time.monotonic()<until:
            if self.pids("yasb.exe")=={p.pid}:
                self.started=(p.pid,self.identity(p.pid))
                if log.is_file():
                    checksafe(log)
                    with log.open("rb") as fp:
                        end=fp.seek(0,2)
                        fp.seek(max(offset if end>=offset else 0,end-65536))
                        fresh=fp.read()
                    if re.search(rb"Bar .* Created on Screen",fresh):
                        return
            require(p.poll() is None,"new YASB process did not stay active")
            time.sleep(.4)
        raise Rejected("YASB bar startup not confirmed")

    def stop_failed_start(self):
        if self.started is not None and not self.empty():
            self.stop(*self.started)

    def verify_hold(self,expected):
        if not expected:return
        until=time.monotonic()+10
        while time.monotonic()<until:
            if len(self.pids("KeepDisplayLit.exe"))==1:return
            time.sleep(.3)
        raise Rejected("YASB relaunched, but display hold was not confirmed")


def verified_request(profile,trust,seq):
    require(type(seq) is int and 0<seq<2**31,"bad update sequence")
    directory(profile); directory(trust)
    # Refuse unsafe directories and pre-existing incomplete installations before stopping YASB.
    require(not os.path.lexists(trust/"pending"),"resolve prior update before continuing")
    ready=trust/f"ready-{seq}"
    directory(ready)
    preview=deploy(profile,trust,*(ready/n for n in ASSETS))
    require(preview["sequence"]==seq and bool(preview["changes"] or preview["newWidgets"]),"no content to install")
    return preview


def freshly_published(trust,seq,tag,*,check=approved_release):
    # Recheck the exact one GitHub Release endpoint. Do not trust a Boolean,
    # stale XHR, tag alone or filenames alone when deciding to stop YASB.
    directory(trust/f"ready-{seq}")
    latest,assets=check(with_digests=True)
    require(latest==tag,"GitHub release changed; check again")
    for name,(_,size,digest) in assets.items():
        local=trust/f"ready-{seq}"/name
        checksafe(local)
        payload=bounded(local,ASSETS[name])
        require(len(payload)==size and hashlib.sha256(payload).hexdigest()==digest,
                "GitHub asset differs from the verified staged package")
    return time.monotonic()


def worker(profile,trust,seq,pid,birth,app,tag,*,executor=apply,restore=restore_committed,network=freshly_published):
    preview=verified_request(profile,trust,seq)
    app.owner(pid,birth)
    hold=app.keep_intent()
    fresh=network(trust,seq,tag)
    require(time.monotonic()-fresh<=3,"GitHub check expired; no stop")
    try:
        app.stop(pid,birth)
        require(app.empty(),"YASB is still active")
        result=executor(profile,trust,seq)
    except Exception:
        # Never start a failed/incomplete profile that still needs journal recovery.
        if app.empty() and not os.path.lexists(trust/"pending"):
            app.start()
            app.verify_hold(hold)
        raise
    try:
        app.start()
        app.verify_hold(hold)
    except Exception:
        app.stop_failed_start()
        if app.empty():
            restore(profile,trust,seq)
            app.start()
            app.verify_hold(hold)
        raise
    return result


def write_result(trust, result):
    name=trust/"last-install.json"
    checksafe(name)
    scratch=trust/(secrets.token_hex(16)+".status")
    write(scratch,json.dumps(result,ensure_ascii=True).encode())
    os.replace(scratch,name)


def release_ticket(trust, token):
    ticket=trust/"active-install.json"
    checksafe(ticket)
    if ticket.is_file() and js(bounded(ticket,512)).get("token")==token:
        ticket.unlink()


def handoff(profile,trust,seq,app,tag,*,network=freshly_published):
    preview=verified_request(profile,trust,seq)
    pid=app.request_owner()
    birth=app.owner(pid)
    app.keep_intent()
    verified_at=network(trust,seq,tag)
    require(time.monotonic()-verified_at<=3,"GitHub check expired; no handoff")
    require(getattr(sys,"executable",None) and Path(sys.executable).name.lower()=="python.exe","trusted Windows Python not available")
    script=Path(__file__).absolute()
    checksafe(script)
    token=secrets.token_hex(16)
    ticket=trust/"active-install.json"
    checksafe(ticket)
    require(not os.path.lexists(ticket),"another installation is in progress; no restart")
    write(ticket,json.dumps({"token":token,"sequence":seq,"ownerPid":pid,"birth":birth,"tag":tag}).encode())
    command=[sys.executable,"-E","-s","-S","-B","-X","utf8",str(script),"worker",str(seq),tag,str(pid),str(birth),token]
    try:
        subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,close_fds=True,
                         creationflags=DETACH)
    except Exception:
        release_ticket(trust,token)
        raise
    return {"ok":True,"sequence":seq,"accepted":True,"ticket":token}


def main():
    p=argparse.ArgumentParser()
    p.add_argument("mode",choices=("handoff","worker","status"))
    p.add_argument("sequence",type=int)
    p.add_argument("tag")  # status uses this position for its receipt ID
    p.add_argument("pid",type=int,nargs="?")
    p.add_argument("birth",type=int,nargs="?")
    p.add_argument("token",nargs="?")
    a=p.parse_args()
    base=Path(os.environ["USERPROFILE"])/".config"
    profile,trust=base/"yasb",base/"ruvez-yasb-update"
    accepted=False
    try:
        from TrustScope import verify_local_runtime
        verify_local_runtime(trust)
        if a.mode=="status":
            require(re.fullmatch(r"[0-9a-f]{32}",a.tag) is not None,"bad receipt")
            result=trust/"last-install.json"
            checksafe(result)
            response={"pending":True}
            if result.is_file():
                receipt=js(bounded(result,2048))
                if receipt.get("ticket")==a.tag and receipt.get("sequence")==a.sequence:
                    response={"pending":False,"ok":receipt.get("ok") is True}
            print(json.dumps(response))
            return 0
        from SignedChannel import TAG
        require(type(a.tag) is str and TAG.fullmatch(a.tag),"invalid GitHub release tag")
        app=WindowsYasb(profile)
        if a.mode=="handoff":
            response=handoff(profile,trust,a.sequence,app,a.tag)
        else:
            require(a.pid is not None and a.birth is not None and isinstance(a.token,str)
                    and re.fullmatch(r"[0-9a-f]{32}",a.token),"missing update owner")
            ticket=trust/"active-install.json"
            checksafe(ticket)
            require(js(bounded(ticket,512))=={"token":a.token,"sequence":a.sequence,"ownerPid":a.pid,"birth":a.birth,"tag":a.tag},
                    "invalid update handoff; no restart")
            accepted=True
            response=worker(profile,trust,a.sequence,a.pid,a.birth,app,a.tag)
            release_ticket(trust,a.token)
            accepted=False
            write_result(trust,{"ok":True,"sequence":a.sequence,"ticket":a.token})
        print(json.dumps(response)); return 0
    except Exception as exc:
        msg=str(exc) if isinstance(exc,Rejected) else "Windows не завершила безопасное обновление."
        if accepted:
            try:
                release_ticket(trust,a.token)
                accepted=False
                write_result(trust,{"ok":False,"sequence":a.sequence,"ticket":a.token,"error":msg})
            except Exception:pass
        print(json.dumps({"ok":False,"error":msg},ensure_ascii=True));return 2
    finally:
        if accepted:release_ticket(trust,a.token)

if __name__=="__main__":
    sys.exit(main())
