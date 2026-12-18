"""Validate current-user ownership and reject broad write access. No ACL changes."""
import ctypes as c
import hashlib,re
from ctypes import wintypes as w
import os,sys
from pathlib import Path
from verify_release import bounded,checksafe,require
from apply_release import directory

def verify_acl(paths):
    require(os.name=="nt","Windows trust scope required")
    adv=c.WinDLL("advapi32",use_last_error=True)
    kern=c.WinDLL("kernel32",use_last_error=True)
    ptr=c.c_void_p
    getproc=kern.GetCurrentProcess;getproc.restype=w.HANDLE
    close=kern.CloseHandle;close.argtypes=[w.HANDLE]
    free=kern.LocalFree;free.argtypes=[ptr];free.restype=ptr
    open_token=adv.OpenProcessToken;open_token.argtypes=[w.HANDLE,w.DWORD,c.POINTER(w.HANDLE)]
    token_info=adv.GetTokenInformation;token_info.argtypes=[w.HANDLE,c.c_int,ptr,w.DWORD,c.POINTER(w.DWORD)]
    get_sid=adv.ConvertSidToStringSidW;get_sid.argtypes=[ptr,c.POINTER(w.LPWSTR)]
    named=adv.GetNamedSecurityInfoW
    named.argtypes=[w.LPWSTR,c.c_int,w.DWORD,c.POINTER(ptr),ptr,c.POINTER(ptr),ptr,c.POINTER(ptr)]
    named.restype=w.DWORD
    getace=adv.GetAce;getace.argtypes=[ptr,w.DWORD,c.POINTER(ptr)]
    def sid_str(value):
        t=w.LPWSTR()
        require(bool(get_sid(value,c.byref(t))),"invalid Windows SID")
        try:return t.value
        finally:free(t)
    token=w.HANDLE()
    require(bool(open_token(getproc(),8,c.byref(token))),"cannot inspect current Windows user")
    try:
        size=w.DWORD()
        token_info(token,1,None,0,c.byref(size))
        require(0<size.value<=65536,"invalid Windows token")
        buf=c.create_string_buffer(size.value)
        require(bool(token_info(token,1,buf,size,c.byref(size))),"cannot inspect Windows token")
        mine=sid_str(c.cast(buf,c.POINTER(ptr))[0])
    finally:close(token)
    trusted={mine,"S-1-3-4","S-1-5-18","S-1-5-32-544"}
    changing=0x10000000|0x40000000|0x02000000|0x000d0000|0x00000156
    for p in paths:
        owner,acl,sd=ptr(),ptr(),ptr()
        rc=named(str(p),1,5,c.byref(owner),None,c.byref(acl),None,c.byref(sd))
        require(rc==0,"cannot inspect trust path ownership")
        try:
            require(bool(owner) and sid_str(owner)==mine and bool(acl),"trust path not owned by this user or unprotected")
            size=c.c_ushort.from_address(acl.value+2).value
            count=c.c_ushort.from_address(acl.value+4).value
            require(size>=8 and count<=128,"invalid trust ACL")
            for i in range(count):
                entry=ptr()
                require(bool(getace(acl,i,c.byref(entry))),"cannot inspect trust ACL entry")
                addr=entry.value
                kind=c.c_ubyte.from_address(addr).value
                flags=c.c_ubyte.from_address(addr+1).value
                if flags&8 or kind in (1,6,10,12):continue  # inherit-only/deny
                require(kind==0,"unsupported trust ACL entry")
                mask=c.c_uint32.from_address(addr+4).value
                if mask&changing:
                    require(sid_str(addr+8) in trusted,"another principal can modify trust files")
        finally:
            if sd:free(sd)

def verify_local_runtime(trust):
    directory(trust)
    needed=[trust/n for n in ("public-key.json","inventory.json","sequence","python-path.txt","python-sha256.txt")]
    for n in ("new-widgets.json","active-install.json"):
        p=trust/n
        if os.path.lexists(p):needed.append(p)
    for p in needed:
        checksafe(p)
        require(p.is_file(),"local trust enrollment file missing")
    verify_acl([trust.parent,trust]+needed)
    path=Path(bounded(trust/"python-path.txt",2048).decode("utf8-sig").strip())
    require(path.is_absolute() and path.name.lower()=="python.exe"
            and os.path.normcase(str(path))==os.path.normcase(sys.executable),"runtime does not match local enrollment")
    checksafe(path)
    pin=bounded(trust/"python-sha256.txt",256).decode("ascii").strip()
    require(re.fullmatch(r"[a-f0-9]{64}",pin) is not None,"invalid Python digest enrollment")
    with path.open("rb") as f:
        require(hashlib.file_digest(f,"sha256").hexdigest()==pin,"Python executable failed local pin")
