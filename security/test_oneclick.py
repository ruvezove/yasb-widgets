from pathlib import Path
from unittest.mock import patch
import json,os,sys,time,hashlib
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'config/widgets/ruvez.navigation'))
import test_verify_release as fixture
import apply_release as installer, InstallChannel as host, SignedChannel as sync
from verify_release import Rejected

WIDGET="ruvez.fixture"
NAME="widgets/ruvez.fixture/Fixture.qml"
META="widgets/ruvez.fixture/manifest.json"
METABYTES=b'{"id":"ruvez.fixture","type":"widget","title":"Fixture","version":1}'
NEW=b'import QtQuick\nItem { objectName: "syntheticInstalledWidget" }\n'

class Install(fixture.Tests):
 def setUp(self):
  super().setUp()
  self.profile=self.p/'profile';self.trust=self.p/'trust';self.trust.mkdir()
  self.old=self.profile/fixture.PATH; self.old.parent.mkdir(parents=True)
  self.old.write_bytes(b'old')
  self.config=self.profile/'config.yaml';self.config.write_bytes(b'this config is not updated')
  (self.trust/'sequence').write_text('1')
 def prep(self, enrolled=True, mark=METABYTES):
  self.make(seq=2,entries=[(fixture.PATH,b'Item {}',None),(NAME,NEW,None),(META,mark,None)])
  (self.trust/'public-key.json').write_bytes((self.p/'key').read_bytes())
  (self.trust/'inventory.json').write_bytes((self.p/'inventory').read_bytes())
  if enrolled:(self.trust/'new-widgets.json').write_text(json.dumps({WIDGET:['Fixture.qml','manifest.json']}))
  self.assets=tuple(self.p/n for n in ("manifest","sig","package"))
  self.ready=self.trust/'ready-2';self.ready.mkdir()
  for a,n in zip(self.assets,sync.ASSETS):(self.ready/n).write_bytes(a.read_bytes())
 def deploy(self,**kw):
  return installer.deploy(self.profile,self.trust,*self.assets,check_running=lambda:None,**kw)
 def test_new_and_existing(self):
  self.prep()
  self.assertEqual(self.deploy()['newWidgets'],[WIDGET])
  self.assertEqual(self.deploy(apply=True)['newWidgets'],[WIDGET])
  self.assertEqual((self.profile/NAME).read_bytes(),NEW)
  self.assertEqual(self.old.read_bytes(),b'Item {}')
  self.assertEqual(self.config.read_bytes(),b'this config is not updated')
 def test_unenrolled_refuses(self):
  self.prep(False)
  with self.assertRaisesRegex(Rejected,'enrolled'): self.deploy(apply=True)
  self.assertFalse((self.profile/NAME).exists())
 def test_bad_bundle_name(self):
  self.prep(mark=METABYTES.replace(b'ruvez.fixture',b'ruvez.other'))
  with self.assertRaisesRegex(Rejected,'metadata'): self.deploy(apply=True)
 def test_package_collision(self):
  self.prep()
  (self.profile/NAME).parent.mkdir()
  (self.profile/NAME).write_bytes(b'owner existing package')
  with self.assertRaises(Rejected): self.deploy(apply=True)
  self.assertEqual((self.profile/NAME).read_bytes(),b'owner existing package')
 def test_commit_rollback_removes_new_widget(self):
  self.prep()
  def replace(src,dst):
   if str(src).endswith('next'):raise OSError('fixture failed after adding directory')
   os.replace(src,dst)
  with self.assertRaises(OSError):self.deploy(apply=True,replace=replace)
  self.assertEqual(self.old.read_bytes(),b'old')
  self.assertFalse((self.profile/NAME).exists())
  self.assertEqual((self.trust/'sequence').read_text(),'1')
 def test_failure_to_start_restores_code_and_preserves_floor(self):
  self.prep()
  log=[]
  class App:
   running=True
   def owner(self,*args):log.append("owner")
   def keep_intent(self):return True
   def stop(self,*args):self.running=False;log.append("stop")
   def empty(self):return not self.running
   def start(self):
    log.append("start")
    if log.count("start")==1:raise Rejected("first bar did not open")
    self.running=True
   def stop_failed_start(self):log.append("failed")
   def verify_hold(self,old):assert old
  with self.assertRaisesRegex(Rejected,"first bar"):
   host.worker(self.profile,self.trust,2,123,456,App(),"v0.1.2",network=lambda *a:time.monotonic(),
               executor=lambda p,t,s:self.deploy(apply=True),
               restore=lambda p,t,s:installer.restore_committed(p,t,s,guard=lambda:None))
  self.assertEqual(log,["owner","stop","start","failed","start"])
  self.assertEqual(self.old.read_bytes(),b'old')
  self.assertFalse((self.profile/NAME).exists())
  self.assertEqual((self.trust/'sequence').read_text(),'2')
 def test_unenrolled_does_not_stop(self):
  self.prep(False)
  class App:
   def owner(self,*args):raise AssertionError('must not stop')
  with self.assertRaises(Rejected):host.worker(self.profile,self.trust,2,123,456,App(),"v0.1.2")

 def test_no_breakaway_permission_leaves_existing_app(self):
  self.prep()
  class App:
   def request_owner(self):return 456
   def owner(self,*args):return 123
   def keep_intent(self):return False
   def stop(self,*args):raise AssertionError("must not stop")
  with patch.object(host.subprocess,"Popen",side_effect=PermissionError("fixture no detached handoff")):
   with self.assertRaises(PermissionError):host.handoff(self.profile,self.trust,2,App(),"v0.1.2",network=lambda *a:time.monotonic())
  self.assertFalse((self.trust/'active-install.json').exists())
  self.assertFalse((self.profile/NAME).exists())
 def test_already_active_ticket_prevents_second_worker(self):
  self.prep()
  class App:
   def request_owner(self):return 456
   def owner(self,*args):return 123
   def keep_intent(self):return False
  ticket=self.trust/'active-install.json'
  ticket.write_text('{"token":"separate active fixture"}')
  with patch.object(host.subprocess,"Popen",side_effect=AssertionError("duplicate worker spawned")):
   with self.assertRaisesRegex(Rejected,"in progress"):host.handoff(self.profile,self.trust,2,App(),"v0.1.2",network=lambda *a:time.monotonic())
  self.assertEqual(ticket.read_text(),'{"token":"separate active fixture"}')

 def test_network_loss_mid_bundle_never_prepares_install(self):
  self.prep()
  paths=dict(zip(sync.ASSETS,self.assets))
  urls={n:"https://github.com/"+sync.REPO+"/releases/download/v0.1.2/"+n for n in paths}
  cfg={"draft":False,"prerelease":False,"tag_name":"v0.1.2","assets":[
      {"name":n,"size":p.stat().st_size,"browser_download_url":urls[n]} for n,p in paths.items()]}
  def fetch(url,limit):
   if url==sync.API:return json.dumps(cfg).encode()
   if url==urls["yasb-update.sig"]:raise OSError("fixture lost connection")
   assert url==urls["yasb-update.json"]
   return paths["yasb-update.json"].read_bytes()
  for p in self.ready.iterdir():p.unlink()
  self.ready.rmdir()
  with self.assertRaises(OSError):sync.stage(self.profile,self.trust,fetch)
  self.assertFalse(self.ready.exists())
  self.assertEqual((self.trust/'sequence').read_text(),'1')
  self.assertFalse((self.profile/NAME).exists())
 def test_broad_write_acl_is_refused(self):
  import subprocess
  from TrustScope import verify_acl
  verify_acl([self.trust])
  subprocess.run(["icacls",self.trust,"/grant","*S-1-1-0:(W)"],check=True,capture_output=True)
  with self.assertRaisesRegex(Rejected,"another principal"):verify_acl([self.trust])

 def test_lost_after_preview_does_not_spawn(self):
  self.prep()
  class App:
   def request_owner(self):return 7
   def owner(self,*args):return 1
   def keep_intent(self):return False
  def offline(*args):raise OSError("offline before handoff")
  with patch.object(host.subprocess,"Popen",side_effect=AssertionError("must not detach")):
   with self.assertRaises(OSError):host.handoff(self.profile,self.trust,2,App(),"v0.1.2",network=offline)
  self.assertFalse((self.trust/"active-install.json").exists())
 def test_worker_loses_connection_does_not_stop(self):
  self.prep()
  class App:
   def owner(self,*args):return 123
   def keep_intent(self):return False
   def stop(self,*args):raise AssertionError("must not stop on late failure")
  def offline(*args):raise OSError("network lost after detach")
  with self.assertRaises(OSError):host.worker(self.profile,self.trust,2,123,456,App(),"v0.1.2",network=offline)
  with self.assertRaisesRegex(Rejected,"expired"):
   host.worker(self.profile,self.trust,2,123,456,App(),"v0.1.2",network=lambda *a:time.monotonic()-20)
 def test_release_identity_checks_all_asset_hashes(self):
  self.prep()
  paths=dict(zip(sync.ASSETS,self.assets))
  meta={n:("https://github.com/"+sync.REPO+"/releases/download/v0.1.2/"+n,p.stat().st_size,
           hashlib.sha256(p.read_bytes()).hexdigest()) for n,p in paths.items()}
  self.assertGreater(host.freshly_published(self.trust,2,"v0.1.2",check=lambda **k:("v0.1.2",meta)),0)
  broken=dict(meta);n="yasb-update.sig";broken[n]=(*meta[n][:2],"0"*64)
  with self.assertRaisesRegex(Rejected,"asset differs"):
   host.freshly_published(self.trust,2,"v0.1.2",check=lambda **k:("v0.1.2",broken))
  with self.assertRaisesRegex(Rejected,"release changed"):
   host.freshly_published(self.trust,2,"v0.1.2",check=lambda **k:("v0.1.3",meta))
 def test_current_vs_rollback_or_local_edit(self):
  self.prep();self.deploy(apply=True)
  paths=dict(zip(sync.ASSETS,self.assets))
  urls={n:"https://github.com/"+sync.REPO+"/releases/download/v0.1.2/"+n for n in paths}
  cfg={"draft":False,"prerelease":False,"tag_name":"v0.1.2","assets":[
      {"name":n,"size":p.stat().st_size,"browser_download_url":urls[n]} for n,p in paths.items()]}
  def fetch(url,limit):
   if url==sync.API:return json.dumps(cfg).encode()
   return next(paths[n].read_bytes() for n in paths if urls[n]==url)
  assert sync.stage(self.profile,self.trust,fetch)["current"]
  self.old.write_bytes(b'local change')
  self.assertTrue(sync.stage(self.profile,self.trust,fetch)["notActive"])
  self.old.write_bytes(b'Item {}')
  installer.restore_committed(self.profile,self.trust,2,guard=lambda:None)
  self.assertTrue(sync.stage(self.profile,self.trust,fetch)["rolledBack"])
  self.assertEqual((self.trust/'sequence').read_text(),'2')
