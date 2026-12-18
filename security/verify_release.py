"""Offline verification only. Does not fetch, extract, execute or change state."""
import argparse, hashlib, hmac, json, os, re, stat, sys, zipfile
from pathlib import Path

REPO = "ruvezove/yasb-widgets"
MAX_MANIFEST = 128 * 1024
MAX_ENTRIES = 512
MAX_FILE = 16 * 1024 * 1024
MAX_ZIP = 32 * 1024 * 1024
MAX_TOTAL = 64 * 1024 * 1024
SHA = re.compile(r"[a-f0-9]{64}\Z")
PART = re.compile(r"[A-Za-z0-9_.-]{1,96}\Z")
DEVICE = re.compile(r"(?:con|prn|aux|nul|com[0-9]|lpt[0-9]|conin|conout)\Z", re.I)
DIGESTINFO = bytes.fromhex("3031300d060960864801650304020105000420")

class Rejected(ValueError):
    pass

def require(cond, reason):
    if not cond:
        raise Rejected(reason)

def object_pairs(pairs):
    out = {}
    for key, value in pairs:
        require(key not in out, "duplicate JSON member")
        out[key] = value
    return out

def js(data):
    return json.loads(data.decode("utf-8"), object_pairs_hook=object_pairs,
                      parse_constant=lambda _: require(False, "invalid JSON number"))

def bounded(path, limit):
    with Path(path).open("rb") as fp:
        data = fp.read(limit + 1)
    require(len(data) <= limit, "input too large")
    return data

def pin(path):
    obj = js(bounded(path, 4096))
    require(type(obj) is dict and set(obj) == {"n", "e"} and obj["e"] == 65537 and type(obj["e"]) is int,
            "pinned key schema")
    n = obj["n"]
    require(type(n) is str and len(n) in (512, 768, 1024) and re.fullmatch("[89a-f][0-9a-f]*", n),
            "pinned modulus schema")
    n = int(n, 16)
    require(n % 2 == 1, "pinned modulus must be odd")
    return n

def signature(data, sig, n):
    k = (n.bit_length() + 7) // 8
    require(len(sig) == k, "signature length")
    s = int.from_bytes(sig, "big")
    require(0 < s < n, "signature range")
    encoded = pow(s, 65537, n).to_bytes(k, "big")
    tail = DIGESTINFO + hashlib.sha256(data).digest()
    want = b"\x00\x01" + b"\xff" * (k - len(tail) - 3) + b"\x00" + tail
    require(hmac.compare_digest(want, encoded), "manifest signature not trusted")

def path_parts(name):
    require(type(name) is str and 0 < len(name) <= 220, "invalid entry path")
    parts = name.split("/")
    require(all(PART.fullmatch(p) and p not in (".", "..") and not p.endswith(".")
                and not DEVICE.fullmatch(p.partition(".")[0]) for p in parts), "invalid entry path")
    return parts

def path_set(names):
    paths, dirs = set(), {}
    for name in names:
        parts = path_parts(name)
        folded = name.lower()
        require(folded not in paths, "case-colliding entries")
        paths.add(folded)
        for i in range(1, len(parts)):
            prefix = "/".join(parts[:i])
            key = prefix.lower()
            require(dirs.setdefault(key, prefix) == prefix, "case-colliding directories")
    require(not paths.intersection(dirs), "file-directory collision")

def checksafe(path):
    """Best-effort path audit; caller still owns safe filesystem transactions."""
    p = Path(os.path.abspath(path))
    for item in [*reversed(p.parents), p]:
        try:
            st = item.lstat()
        except FileNotFoundError:
            continue
        require(not stat.S_ISLNK(st.st_mode) and not (getattr(st, "st_file_attributes", 0) & 0x400),
                "link or reparse path")
        if item == p:
            require(stat.S_ISREG(st.st_mode) and st.st_nlink == 1, "input must be regular non-hardlinked file")

def verify(manifest, sig, public_key, inventory, archive, installed_sequence):
    for path in (manifest, sig, public_key, inventory, archive):
        checksafe(path)
    n = pin(public_key)
    raw = bounded(manifest, MAX_MANIFEST)
    signature(raw, bounded(sig, 512), n)
    m = js(raw)
    require(type(m) is dict and set(m) == {"schema", "repository", "sequence", "archiveSha256", "files"},
            "manifest schema")
    require(type(m["schema"]) is int and m["schema"] == 1 and m["repository"] == REPO, "release identity")
    seq = m["sequence"]
    require(type(seq) is int and 0 <= installed_sequence < seq <= 2**31-1, "same version or downgrade")
    allowed = js(bounded(inventory, MAX_MANIFEST))
    require(type(allowed) is list and 0 < len(allowed) <= MAX_ENTRIES, "trusted inventory schema")
    path_set(allowed)
    files = m["files"]
    require(type(files) is dict and 0 < len(files) <= MAX_ENTRIES, "file inventory schema")
    path_set(files)
    require(set(files) <= set(allowed), "entry outside trusted inventory")
    valid_hash = lambda v: type(v) is str and SHA.fullmatch(v) is not None
    require(valid_hash(m["archiveSha256"]), "invalid archive digest")
    total = 0
    for name, record in files.items():
        require(type(record) is dict and set(record) == {"size", "sha256"}
                and type(record["size"]) is int and 0 <= record["size"] <= MAX_FILE
                and valid_hash(record["sha256"]), "invalid file record")
        total += record["size"]
    require(total <= MAX_TOTAL, "expanded archive too large")
    # Hash and parse the exact same bytes in memory; no intervening file swap.
    import io
    package = bounded(archive, MAX_ZIP)
    require(hmac.compare_digest(hashlib.sha256(package).hexdigest(),m["archiveSha256"]), "archive digest mismatch")
    with zipfile.ZipFile(io.BytesIO(package)) as z:
        entries = z.infolist()
        require(len(entries) == len(files), "archive inventory mismatch")
        path_set([entry.orig_filename for entry in entries])
        require({entry.orig_filename for entry in entries} == set(files), "archive inventory mismatch")
        for entry in entries:
            require(entry.orig_filename == entry.filename and not entry.is_dir() and not entry.flag_bits & 1,
                    "special archive entry")
            unix_type = stat.S_IFMT(entry.external_attr >> 16)
            dos = entry.external_attr & 0xffff
            require(unix_type in (0, stat.S_IFREG) and not dos & (0x10 | 0x400), "special archive entry")
            require(entry.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED), "unsupported compression")
            rec = files[entry.filename]
            require(entry.file_size == rec["size"], "size mismatch")
            with z.open(entry) as fp:
                payload = fp.read(rec["size"] + 1)
            require(len(payload) == rec["size"] and hmac.compare_digest(hashlib.sha256(payload).hexdigest(), rec["sha256"]),
                    "file digest mismatch")
    return {"repository":REPO,"sequence":seq,"archiveSha256":m["archiveSha256"],"files":files}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("manifest", "signature", "public-key", "inventory", "zip"):
        parser.add_argument("--"+key, required=True)
    parser.add_argument("--installed-sequence", required=True, type=int)
    a = parser.parse_args()
    try:
        print(json.dumps(verify(a.manifest,a.signature,a.public_key,a.inventory,a.zip,a.installed_sequence),sort_keys=True))
    except (ValueError, OSError, RuntimeError, OverflowError, zipfile.BadZipFile) as error:
        print("Verification rejected: " + (str(error) if isinstance(error, Rejected) else "invalid input"),file=sys.stderr)
        return 2
    return 0

if __name__ == "__main__":
    sys.exit(main())
