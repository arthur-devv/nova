import json,os,sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import nova_character as svc
from engine import Engine
class ServiceTests(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name);self.old=(svc.ROOT,svc.DB);svc.ROOT=self.root;svc.DB=self.root/'character.sqlite3';svc.command('state',{})
 def tearDown(self):svc.ROOT,svc.DB=self.old;self.temp.cleanup()
 def test_restore_reset(self):
  svc.command('profile',{'name':'Test','avatar':''});svc.command('backup',{'path':str(self.root/'safe.sqlite3')})
  svc.command('reset',{'confirmation':'RESET'});self.assertEqual(json.loads((self.root/'state.json').read_text())['character']['name'],'Player')
  svc.command('restore',{'path':str(self.root/'safe.sqlite3'),'confirmation':'RESTORE'});self.assertEqual(json.loads((self.root/'state.json').read_text())['character']['name'],'Test')
 def test_restore_rejects_invalid(self):
  (self.root/'invalid').write_text('bad')
  with self.assertRaises(Exception):svc.command('restore',{'path':str(self.root/'invalid'),'confirmation':'RESTORE'})
  svc.command('state',{});self.assertEqual(json.loads((self.root/'state.json').read_text())['character']['xp'],0)
 def test_reset_confirmation(self):
  with self.assertRaises(ValueError):svc.command('reset',{'confirmation':'yes'})
 def test_export_no_overwrite(self):
  p=str(self.root/'export.json');svc.command('export',{'path':p})
  with self.assertRaises(FileExistsError):svc.command('export',{'path':p})
 def test_notification_suppression(self):
  from unittest.mock import patch
  with patch.object(svc,'hypr',return_value={'fullscreen':1}),patch.object(svc.subprocess,'run') as run:
   svc.notify('Quiet');run.assert_not_called()
  with patch.object(svc,'hypr',return_value={}),patch.object(svc,'locked',return_value=True),patch.object(svc.subprocess,'run') as run:
   svc.notify('Locked');run.assert_not_called()
 def test_notification_routing(self):
  from unittest.mock import patch
  with patch.object(svc,'hypr',return_value={}),patch.object(svc,'locked',return_value=False),patch.object(svc.subprocess,'run') as run:
   svc.notify('Test');self.assertEqual(run.call_args[0][0][0],'notify-send')
 def test_pause_immediate(self):
  svc.command('configure',{'detection':False});self.assertFalse(json.loads((self.root/'state.json').read_text())['preferences']['detection'])
if __name__=='__main__':unittest.main()
