import concurrent.futures
import datetime as dt
import json
import os
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine import Engine,progress,threshold,LAYERS,SKILLS
from nova_character import Tracker

class Tests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.path=Path(self.tmp.name)/'db.sqlite3';self.time=dt.datetime(2026,10,19,10,tzinfo=dt.timezone.utc);self.e=Engine(self.path,lambda:self.time);self.i=0
 def tearDown(self):self.e.close();self.tmp.cleanup()
 def suggest(self,xp=20,skill='programming',milestone=False):
  self.i+=1;return self.e.suggest('Activity '+str(self.i),skill,xp,milestone,'unit-'+str(self.i))
 def award(self,xp=20,skill='programming',milestone=False):return self.e.approve(self.suggest(xp,skill,milestone),'A concrete meaningful outcome',True)
 def advance(self,hours=1):self.time+=dt.timedelta(hours=hours)
 def test_thresholds(self):
  for layer,(base,step,cap) in LAYERS.items():
   for level in range(1,cap+1):
    xp=threshold(level,base,step);self.assertEqual(progress(xp,layer)['level'],level)
    if level>1:self.assertEqual(progress(xp-1,layer)['level'],level-1)
   self.assertEqual(progress(999999,layer)['level'],cap);self.assertEqual(progress(999999,layer)['xp'],999999)
 def test_initial_and_allocations(self):
  s=self.e.snapshot();self.assertEqual(len(s['skills']),24);self.assertEqual(len(s['attributes']),6);self.assertEqual(s['character']['level'],1)
  self.award();self.assertEqual(self.e.total('character','1'),20);self.assertEqual(self.e.total('attribute','career'),20);self.assertEqual(self.e.total('skill','programming'),20)
 def test_no_auto_award(self):self.suggest();self.assertEqual(self.e.total('character','1'),0)
 def test_confirmation_required(self):
  s=self.suggest()
  with self.assertRaises(ValueError):self.e.approve(s,'Outcome',False)
 def test_duplicate(self):
  s=self.suggest();self.e.approve(s,'Completed code',True)
  with self.assertRaises(ValueError):self.e.approve(s,'Completed code',True)
  with self.assertRaises(ValueError):self.e.suggest('Different title','focus',20,False,'unit-1')
 def test_title_duplicate(self):
  self.suggest()
  with self.assertRaises(ValueError):self.e.suggest('Activity 1','focus',10,False,'another-unit')
 def test_splitting(self):
  self.award(5)
  with self.assertRaises(ValueError):self.award(5)
 def test_daily_cap(self):
  for _ in range(3):self.award();self.advance()
  with self.assertRaises(ValueError):self.award(5,'focus')
  self.award(100,'intelligence',True);self.assertEqual(self.e.total('character','1'),160)
 def test_weekly_cap(self):
  for day in range(5):
   self.time=dt.datetime(2026,10,19+day,10,tzinfo=dt.timezone.utc)
   for _ in range(3):self.award();self.advance()
  self.time=dt.datetime(2026,10,24,10,tzinfo=dt.timezone.utc)
  with self.assertRaises(ValueError):self.award(5)
  self.time=dt.datetime(2026,10,26,10,tzinfo=dt.timezone.utc);self.award(5)
 def test_dismiss(self):
  s=self.suggest();self.e.dismiss(s);self.assertEqual(self.e.total('character','1'),0)
  with self.assertRaises(ValueError):self.e.approve(s,'done',True)
 def test_edit(self):
  s=self.suggest();self.e.edit(s,'An edited session','focus',10,'Actual outcome');self.e.approve(s,'Done',True);self.assertEqual(self.e.total('attribute','mind'),10)
 def test_correction(self):
  eid=self.award()['event'];self.e.correct(eid,5,'Overestimated');self.assertEqual(self.e.total('character','1'),5);self.assertEqual(self.e.total('skill','programming'),5)
  self.e.correct(eid,20,'Original was correct');self.assertEqual(self.e.total('character','1'),20)
  with self.assertRaises(ValueError):self.e.correct(eid,21,'Cannot manufacture XP')
  self.assertEqual(len(self.e.snapshot()['events']),3)
 def test_append_only(self):
  self.award()
  with self.assertRaises(sqlite3.IntegrityError):self.e.db.execute('DELETE FROM xp_events')
  with self.assertRaises(sqlite3.IntegrityError):self.e.db.execute('UPDATE xp_allocations SET delta=1')
 def test_rollback(self):
  s=self.suggest();original=self.e.allocate
  def fail(*_):raise RuntimeError('Simulated crash mid-award')
  self.e.allocate=fail
  with self.assertRaises(RuntimeError):self.e.approve(s,'Done',True)
  self.assertEqual(self.e.db.execute('SELECT COUNT(*) FROM xp_events').fetchone()[0],0);self.assertEqual(self.e.snapshot()['activities'][0]['status'],'pending')
  self.e.allocate=original;self.e.approve(s,'Done',True)
 def test_restart(self):
  self.award();self.e.close();self.e=Engine(self.path,lambda:self.time);self.assertEqual(self.e.total('character','1'),20)
 def test_backup_export(self):
  self.award();self.e.backup(Path(self.tmp.name)/'backup');self.e.export(Path(self.tmp.name)/'export.json');b=Engine(Path(self.tmp.name)/'backup');self.assertEqual(b.total('character','1'),20);b.close()
  self.assertEqual(json.loads((Path(self.tmp.name)/'export.json').read_text())['format'],'nova-character-1')
 def test_quest(self):
  self.e.quest('Read a chapter','academic-knowledge',10,'daily');q=self.e.snapshot()['quests'][0]['id'];sid=self.e.complete_quest(q);self.e.approve(sid,'Summarised the key ideas',True)
  with self.assertRaises(ValueError):self.e.complete_quest(q)
  self.advance(24);self.e.complete_quest(q)
 def test_timezone_dst(self):
  self.time=dt.datetime(2026,10,25,23,30,tzinfo=dt.timezone.utc);self.assertEqual(self.e.dates()[1: ],('2026-10-25','2026-10-19'))
  self.advance();self.assertEqual(self.e.dates()[1:],('2026-10-26','2026-10-26'))
 def test_backlog_caps(self):
  pending=[]
  for _ in range(4):pending.append(self.suggest());self.advance()
  self.advance(24)
  for s in pending[:3]:self.e.approve(s,'Completed',True)
  self.advance(24)
  with self.assertRaises(ValueError):self.e.approve(pending[3],'Completed',True)
 def test_milestone_validation(self):
  with self.assertRaises(ValueError):self.suggest(100,milestone=False)
  with self.assertRaises(ValueError):self.suggest(20,milestone=True)
 def test_disabled(self):
  s=self.suggest();self.e.configure({'enabled':False})
  with self.assertRaises(ValueError):self.e.approve(s,'Done',True)
 def test_integration(self):
  with self.assertRaises(ValueError):self.e.ingest('github','abc','Change completed','programming','PR merged locally')
  self.e.configure({'integrations':{'github':True}});self.e.ingest('github','abc','Change completed','programming','PR merged locally');self.assertEqual(self.e.total('character','1'),0)
 def test_detection_once(self):
  self.assertIsNone(self.e.accumulate('programming',1490));self.assertIsNotNone(self.e.accumulate('programming',20));self.assertIsNone(self.e.accumulate('programming',2000));self.assertEqual(self.e.total('character','1'),0)
 def test_concurrent_approval(self):
  s=self.suggest()
  def approve():
   e=Engine(self.path,lambda:self.time)
   try:e.approve(s,'Done',True);return True
   except ValueError:return False
   finally:e.close()
  with concurrent.futures.ThreadPoolExecutor(2) as pool:self.assertEqual(sum(pool.map(lambda _:approve(),range(2))),1)
 def test_idle_tracker(self):
  t=Tracker();credit=sum(t.sample('Code','programming',True,n) for n in range(0,101,5));self.assertEqual(credit,35)
  self.assertEqual(t.sample('Code','programming',False,105),0);self.assertEqual(t.pending,0)
  self.assertEqual(t.sample('Code','programming',True,5000),0)
 def test_reopen(self):
  s=self.suggest();self.e.dismiss(s);self.e.reopen(s);self.assertEqual(self.e.snapshot()['pending'],1);self.assertEqual(self.e.total('character','1'),0)
  self.e.approve(s,'Done',True)
  with self.assertRaises(ValueError):self.e.reopen(s)
 def test_quest_reopen(self):
  self.e.quest('Project','programming',50,'long-term');q=self.e.snapshot()['quests'][0]['id'];s=self.e.complete_quest(q);self.e.dismiss(s);self.assertEqual(self.e.complete_quest(q),s);self.assertEqual(self.e.snapshot()['pending'],1)
 def test_achievements(self):
  self.award();self.assertTrue(next(a for a in self.e.snapshot()['achievements'] if a['id']=='first')['unlocked'])
if __name__=='__main__':unittest.main(verbosity=2)
