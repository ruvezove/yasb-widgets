from pathlib import Path
from unittest.mock import patch
import os,sys,tempfile,zipfile,hashlib,json,shutil
def main():
 stage=Path.cwd(); area=stage.parent
 sys.path.insert(0,str(stage/'security'))
 from bootstrap_sync_v010 import upgrade
 sys.path.insert(0,str(stage/'config/widgets/ruvez.navigation'))
 import SignedChannel as channel
 import apply_release as backend
 from verify_release import Rejected
 strict=Path(os.environ['TEMP'])/'yasb-theme-fixes-release'/'Sync Strict Тест'/'strict-phase'
 with tempfile.TemporaryDirectory(prefix='sync-after-close-') as c:
  work=Path(c)
  profile=work/'profile';trust=work/'trust'
  shutil.copytree(strict/'profile',profile);shutil.copytree(strict/'trust',trust)
  prior=profile/'widgets/example/Example.qml'
  assert prior.read_bytes()==b'old'
  assert (trust/'ready-2'/'yasb-update.json').is_file()
  def gate():
   raise Rejected("fixture YASB running")
  real=channel.deploy
  with patch.object(channel,'deploy',side_effect=lambda p,t,*a,apply=False:real(p,t,*a,apply=apply,check_running=gate)):
   try: channel.apply(profile,trust,2)
   except Rejected: pass
   else: raise AssertionError('running not refused')
  assert prior.read_bytes()==b'old'
  def simulated_lock(src,dst):
   if Path(src).name=='next':raise PermissionError('synthetic failed commit after replacing payload')
   os.replace(src,dst)
  with patch.object(channel,'deploy',side_effect=lambda p,t,*a,apply=False:real(p,t,*a,apply=apply,replace=simulated_lock,check_running=lambda:None)):
   try: channel.apply(profile,trust,2)
   except PermissionError: pass
   else: raise AssertionError('expected commit failure')
  assert prior.read_bytes()==b'old' and (trust/'sequence').read_text()=='1'
  with patch.object(channel,'deploy',side_effect=lambda p,t,*a,apply=False:real(p,t,*a,apply=apply,check_running=lambda:None)):
   assert channel.apply(profile,trust,2)['applied']
  assert prior.read_bytes()==b'Item {}' and (trust/'backup-2'/'0.old').read_bytes()==b'old'
  assert (profile/'config.yaml').read_bytes()==b'preferences'
  print('PASS actual staged Qt-selected artifact refused running, rolled back failed commit, then applied with saved original')
  package=area/'YASB-v3-Ruvez-21-Setup-Verified.zip'
  assert hashlib.sha256(package.read_bytes()).hexdigest()=='109c0fb90db98845af05c4225f87d03ac8c0972a2f6e7b551d1b23f81c738eca'
  with zipfile.ZipFile(package) as z:
   for label in ('upgrade','blocked'):
    cr=work/label
    for name in z.namelist():
     if name.startswith('config/'):
      to=cr/name.removeprefix('config/')
      to.parent.mkdir(parents=True,exist_ok=True)
      to.write_bytes(z.read(name))
    old=cr/'widgets/ruvez.navigation/WidgetUpdates.qml'
    old_original=old.read_bytes()
    before={p.relative_to(cr):p.read_bytes() for p in cr.rglob('*') if p.is_file()}
    assert len(upgrade(cr,stage,guard=lambda:None))==5
    if label=='blocked':
     def unavailable(src,dst):raise OSError('simulated lock')
     try:upgrade(cr,stage,True,guard=lambda:None,replace=unavailable)
     except OSError:pass
     else:raise AssertionError('expected lock')
     after={p.relative_to(cr):p.read_bytes() for p in cr.rglob('*') if p.is_file()}
     assert after==before
    else:
     backup=upgrade(cr,stage,True,guard=lambda:None)
     assert (backup/'WidgetUpdates.original.qml').read_bytes()==old_original
     after={p.relative_to(cr):p.read_bytes() for p in cr.rglob('*') if p.is_file()}
     delta={str(k) for k in after if after[k]!=before.get(k)}
     assert len(delta)==5 and all(s.startswith('widgets\\ruvez.navigation\\') for s in delta),delta
     try:upgrade(cr,stage,True,guard=lambda:None)
     except Rejected:pass
     else:raise AssertionError('repeat migration')
  print('PASS exact public Setup v0.1.0 migration: preview/apply/locked/repeat; 5 exact file changes, other config byte-identical')

if __name__=="__main__":main()
