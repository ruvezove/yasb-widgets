import json, os, shutil, sys, unittest
from pathlib import Path
from unittest.mock import patch
import test_verify_release as origin
NAV=Path(__file__).resolve().parent.parent/'config/widgets/ruvez.navigation'
sys.path.insert(0,str(NAV))
import SignedChannel as sync
import apply_release as backend
from verify_release import Rejected

class Sync(origin.Tests):
 def setUp(self):
  super().setUp()
  self.root=self.p/'clean profile'
  self.trust=self.p/'enrolled trust'
  self.trust.mkdir()
  self.target=self.root/origin.PATH
  self.target.parent.mkdir(parents=True)
  self.target.write_bytes(b'old')
  (self.root/'config.yaml').write_bytes(b'preferences')
  (self.trust/'sequence').write_text('1')
 def prep(self,seq=2):
  self.make(seq=seq)
  for a,b in [('key','public-key.json'),('inventory','inventory.json')]:
   shutil.copyfile(self.p/a,self.trust/b)
  files={'yasb-update.json':self.p/'manifest','yasb-update.sig':self.p/'sig','yasb-update.zip':self.p/'package'}
  data={'draft':False,'prerelease':False,'tag_name':'v9.0.0','assets':[]}
  self.network={}
  for name,f in files.items():
   url='https://github.com/'+sync.REPO+'/releases/download/v9.0.0/'+name
   self.network[url]=f.read_bytes()
   data['assets'].append({'name':name,'size':f.stat().st_size,'browser_download_url':url})
  self.data=data
  def get(url,limit):
   return json.dumps(self.data).encode() if url==sync.API else self.network[url]
  return get
 def test_stage_and_apply_only_after_stopped(self):
  get=self.prep()
  preview=sync.stage(self.root,self.trust,get)
  assert preview['ok'] and preview['tag']=='v9.0.0' and preview['sequence']==2
  assert self.target.read_bytes()==b'old'
  assert sync.stage(self.root,self.trust,get)==preview
  with patch.object(sync,'deploy',side_effect=lambda p,t,*a,apply=False:backend.deploy(p,t,*a,apply=apply,check_running=lambda: (_ for _ in ()).throw(Rejected("close")))):
   with self.assertRaisesRegex(Rejected,'close'):
    sync.apply(self.root,self.trust,2)
  assert self.target.read_bytes()==b'old'
  with patch.object(sync,'deploy',side_effect=lambda p,t,*a,apply=False:backend.deploy(p,t,*a,apply=apply,check_running=lambda:None)):
   assert sync.apply(self.root,self.trust,2)['applied']
  assert self.target.read_bytes()==b'Item {}'
  assert (self.root/'config.yaml').read_bytes()==b'preferences'
  assert (self.trust/'backup-2'/'0.old').read_bytes()==b'old'
  with self.assertRaises(Rejected):sync.stage(self.root,self.trust,get)
 def test_unsigned(self):
  get=self.prep();self.data['assets'].pop()
  with self.assertRaisesRegex(Rejected,'no signed'):sync.stage(self.root,self.trust,get)
 def test_other_repository(self):
  get=self.prep();self.data['assets'][0]['browser_download_url']=self.data['assets'][0]['browser_download_url'].replace('ruvezove','other')
  with self.assertRaisesRegex(Rejected,'approved repository'):sync.stage(self.root,self.trust,get)
 def test_signed_metadata_but_wrong_signature(self):
  get=self.prep();a=self.data['assets'][1]['browser_download_url'];s=self.network[a];self.network[a]=bytes([s[0]^1])+s[1:]
  with self.assertRaisesRegex(Rejected,'not trusted'):sync.stage(self.root,self.trust,get)
  assert not list(self.trust.glob('ready-*'))
 def test_downgrade_at_stage(self):
  get=self.prep(1)
  with self.assertRaisesRegex(Rejected,'downgrade'):sync.stage(self.root,self.trust,get)
 def test_missing_trust_no_network(self):
  with self.assertRaises(Rejected):sync.stage(self.root,self.trust,lambda *a:self.fail("network was called"))
