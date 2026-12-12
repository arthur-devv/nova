import json,sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine import Engine
class ProfileTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.e=Engine(Path(self.tmp.name)/'character.sqlite3')
 def tearDown(self):self.e.close();self.tmp.cleanup()
 def test_default_title_and_unchanged_progress(self):
  self.assertEqual(self.e.snapshot()['character']['title'],'The Builder')
  self.assertEqual(self.e.snapshot()['character']['xp'],0)
 def test_title_avatar_persist_without_resetting_xp(self):
  sid=self.e.suggest('Fixture work','programming',10,False,'fixture-work');self.e.approve(sid,confirmed=True,note='Complete')
  before=self.e.snapshot()['events'];self.e.profile('Explorer','builtin:explorer','The Builder')
  self.assertEqual(self.e.snapshot()['events'],before)
  self.assertEqual(self.e.snapshot()['character']['xp'],10)
  path=self.e.path;self.e.close();self.e=Engine(path)
  self.assertEqual(self.e.snapshot()['character']['avatar'],'builtin:explorer')
  self.assertEqual(self.e.snapshot()['character']['title'],'The Builder')
 def test_legacy_profile_calls_preserve_title(self):
  self.e.profile('Explorer','builtin:maker','Maker of Things');self.e.profile('Explorer','')
  self.assertEqual(self.e.snapshot()['character']['title'],'Maker of Things')
 def test_invalid_profile_is_atomic(self):
  self.e.profile('Explorer','builtin:builder','The Builder');before=self.e.snapshot()['character']
  for avatar,title in [('builtin:missing','Valid'),('builtin:builder',''),('builtin:builder','x'*61)]:
   with self.assertRaises(ValueError):self.e.profile('Wrong',avatar,title)
   self.assertEqual(self.e.snapshot()['character'],before)
