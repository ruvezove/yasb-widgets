import json, os
from pathlib import Path
import unittest
from unittest.mock import patch
from apply_release import deploy, recover
from verify_release import Rejected
import test_verify_release as fixture

SECOND="widgets/example/Other.qml"

class TestDeploy(fixture.Tests):
 def setUp(self):
  super().setUp()
  self.root=self.p/"Clean User"
  self.trust=self.p/"trust"
  self.root.mkdir();self.trust.mkdir()
  (self.root/PATH).parent.mkdir(parents=True)
  for name in (PATH,SECOND):
   (self.root/name).write_bytes(b"original")
  (self.root/"config.yaml").write_bytes(b"settings")
  (self.trust/"sequence").write_text("1")
 def prep(self,entries=None,seq=2):
  self.make(seq=seq,entries=entries)
  for before,after in (("key","public-key.json"),("inventory","inventory.json")):
   (self.trust/after).write_bytes((self.p/before).read_bytes())
 def apply_zip(self,**kw):
  return deploy(self.root,self.trust,*(self.p/n for n in ["manifest","sig","package"]),check_running=lambda:None,**kw)
 def test_apply_and_repeat(self):
  self.prep()
  self.assertFalse(self.apply_zip()["applied"])
  self.assertEqual((self.root/PATH).read_bytes(),b"original")
  self.assertTrue(self.apply_zip(apply=True)["applied"])
  self.assertEqual((self.root/PATH).read_bytes(),b"Item {}")
  self.assertEqual((self.root/"config.yaml").read_bytes(),b"settings")
  self.assertEqual((self.trust/"backup-2"/"0.old").read_bytes(),b"original")
  with self.assertRaisesRegex(Rejected,"downgrade"): self.apply_zip(apply=True)
 def test_invalid_signature(self):
  self.prep()
  data=(self.p/"sig").read_bytes()
  (self.p/"sig").write_bytes(bytes([data[0]^1])+data[1:])
  with self.assertRaisesRegex(Rejected,"not trusted"): self.apply_zip(apply=True)
  self.assertEqual((self.root/PATH).read_bytes(),b"original")
 def test_locked_second_file_rolls_back_first(self):
  self.prep([(PATH,b"A",None),(SECOND,b"B",None)])
  def replace(src,dst):
   if str(src).endswith("1.new"):
    raise PermissionError("fixture lock")
   os.replace(src,dst)
  with self.assertRaises(PermissionError): self.apply_zip(apply=True,replace=replace)
  for name in (PATH,SECOND):
   self.assertEqual((self.root/name).read_bytes(),b"original")
  self.assertEqual((self.trust/"sequence").read_text(),"1")
  self.assertFalse((self.trust/"pending").exists())
 def test_nonmanaged_even_if_signed(self):
  self.prep([("config.yaml",b"other",None)])
  with self.assertRaisesRegex(Rejected,"only managed"): self.apply_zip(apply=True)
 def test_traversal_apply(self):
  self.prep([("../escape.qml",b"other",None)])
  with self.assertRaisesRegex(Rejected,"path"): self.apply_zip(apply=True)
 def test_signed_unchanged_no_write_to_payload(self):
  self.prep([(PATH,b"original",None)])
  self.assertEqual(self.apply_zip(apply=True)["changes"],[])
  self.assertEqual((self.trust/"sequence").read_text(),"2")
 def test_interrupted_recovery(self):
  self.prep()
  class Stop(Exception): pass
  def replace(src,dst):
   if str(src).endswith("next"):
    raise KeyboardInterrupt()
   os.replace(src,dst)
  with self.assertRaises(KeyboardInterrupt): self.apply_zip(apply=True,replace=replace)
  self.assertEqual((self.root/PATH).read_bytes(),b"Item {}")
  with patch("apply_release.stopped"):
   recover(self.root,self.trust)
  self.assertEqual((self.root/PATH).read_bytes(),b"original")

PATH=fixture.PATH
