import hashlib,json, pathlib,stat,subprocess,sys,tempfile,unittest,zipfile
from verify_release import verify,Rejected

SIGN = r"""
param($p)
$r=[Security.Cryptography.RSA]::Create(2048)
try {
 $pub=$r.ExportParameters($false)
 $hash=[Security.Cryptography.HashAlgorithmName]::SHA256
 $pad=[Security.Cryptography.RSASignaturePadding]::Pkcs1
 $n=[Convert]::ToHexString($pub.Modulus).ToLowerInvariant()
 [IO.File]::WriteAllText((Join-Path $p 'key'),(ConvertTo-Json @{n=$n;e=65537} -Compress))
 $sig=$r.SignData([IO.File]::ReadAllBytes((Join-Path $p 'manifest')),$hash,$pad)
 [IO.File]::WriteAllBytes((Join-Path $p 'sig'),$sig)
} finally {$r.Dispose()}
"""
PATH="widgets/example/Example.qml"
def hx(b):return hashlib.sha256(b).hexdigest()

class Tests(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory()
  self.addCleanup(self.temp.cleanup)
  self.p=pathlib.Path(self.temp.name)
 def make(self,seq=2,entries=None,declared=None,allowed=None):
  entries=[(PATH,b"Item {}",None)] if entries is None else entries
  with zipfile.ZipFile(self.p/"package","w") as z:
   for name,data,mode in entries:
    inf=zipfile.ZipInfo(name)
    if mode is not None:inf.external_attr=mode
    z.writestr(inf,data)
  self.m={"schema":1,"repository":"ruvezove/yasb-widgets","sequence":seq,
          "archiveSha256":hx((self.p/"package").read_bytes()),
          "files":declared if declared is not None else {n:{"size":len(b),"sha256":hx(b)} for n,b,_ in entries}}
  (self.p/"inventory").write_text(json.dumps(allowed if allowed is not None else list(self.m["files"])),encoding="utf8")
  self.sign()
 def sign(self):
  (self.p/"manifest").write_text(json.dumps(self.m),encoding="utf8")
  (self.p/"sign.ps1").write_text(SIGN,encoding="utf8")
  subprocess.run(["pwsh","-NoProfile","-File",str(self.p/"sign.ps1"),str(self.p)],check=True,capture_output=True)
 def verify(self,floor=1):return verify(*(self.p/n for n in ["manifest","sig","key","inventory","package"]),floor)
 def test_success(self):
  self.make();self.assertEqual(self.verify()["sequence"],2)
 def test_downgrade_same(self):
  self.make(seq=2)
  for seq in (2,3):
   with self.subTest(seq=seq),self.assertRaisesRegex(Rejected,"downgrade"):self.verify(seq)
 def test_signature(self):
  self.make()
  data=(self.p/"sig").read_bytes()
  (self.p/"sig").write_bytes(bytes([data[0]^1])+data[1:])
  with self.assertRaisesRegex(Rejected,"not trusted"):self.verify()
 def test_archive_hash(self):
  self.make()
  with (self.p/"package").open("ab") as f:f.write(b"!")
  with self.assertRaisesRegex(Rejected,"archive digest"):self.verify()
 def test_file_hash(self):
  self.make(declared={PATH:{"size":7,"sha256":hx(b"notmatch")}})
  with self.assertRaisesRegex(Rejected,"file digest"):self.verify()
 def test_traversal(self):
  self.make(entries=[("widgets/../escape.qml",b"x",None)])
  with self.assertRaisesRegex(Rejected,"path"):self.verify()
 def test_case_directory_collision(self):
  self.make(entries=[("Widgets/a.qml",b"x",None),("widgets/b.qml",b"x",None)])
  with self.assertRaisesRegex(Rejected,"case-colliding"):self.verify()
 def test_allowlist(self):
  self.make(allowed=["widgets/example/Other.qml"])
  with self.assertRaisesRegex(Rejected,"outside"):self.verify()
 def test_link(self):
  self.make(entries=[(PATH,b"link",stat.S_IFLNK<<16)])
  with self.assertRaisesRegex(Rejected,"special"):self.verify()
 def test_reparse(self):
  self.make(entries=[(PATH,b"link",0x400)])
  with self.assertRaisesRegex(Rejected,"special"):self.verify()
 def test_ntfs_stream(self):
  self.make(entries=[(PATH+":stream",b"x",None)])
  with self.assertRaisesRegex(Rejected,"path"):self.verify()

if __name__ == "__main__":unittest.main(verbosity=2)
