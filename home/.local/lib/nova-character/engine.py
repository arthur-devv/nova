"""Nova Character: local, transactional progression. No third-party dependencies."""
from __future__ import annotations
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import uuid
from zoneinfo import ZoneInfo

ATTRIBUTES = [
 ('mind','Mind','#83b5ff',['Intelligence','Academic Knowledge','Focus','Creativity']),
 ('body','Body','#89c5b7',['Strength','Endurance','Mobility','Recovery & Health']),
 ('social','Social','#e7bb6a',['Conversation','Social Confidence','Friendships','Networking']),
 ('character','Character','#ed929f',['Discipline','Integrity','Resilience','Emotional Regulation']),
 ('career','Career','#c1a2f0',['Programming','Problem-Solving','AI & Technology','Entrepreneurship']),
 ('life','Life','#88cddc',['Independence','Financial Literacy','Organisation','Personal Style'])]
def slug(s): return re.sub(r'[^a-z0-9]+','-',s.lower()).strip('-')
SKILLS = {slug(s):(a,s) for a,_,_,ss in ATTRIBUTES for s in ss}
LAYERS={'character':(100,10,100),'attribute':(80,8,50),'skill':(50,5,25)}
REWARDS=(5,10,20,30,50,100)
def threshold(level, base, step): return base*(level-1)+step*(level-1)*(level-2)//2
def progress(xp,layer):
    base,step,cap=LAYERS[layer]; level=1
    while level<cap and xp>=threshold(level+1,base,step): level+=1
    floor=threshold(level,base,step); required=base+step*(level-1)
    return dict(xp=xp,level=level,cap=cap,current=xp-floor,required=required if level<cap else 0,
                fraction=min(1,(xp-floor)/required) if level<cap else 1,remaining=max(0,threshold(level+1,base,step)-xp) if level<cap else 0)
def text(value, label, maximum=300):
    if not isinstance(value,str) or not value.strip() or len(value)>maximum or any(ord(c)<32 for c in value):
        raise ValueError(f'{label} must contain 1–{maximum} printable characters')
    return value.strip()
def integer(value,low,high):
    if type(value) is not int or not low<=value<=high: raise ValueError(f'Enter a whole number from {low} to {high}')
    return value

def local_zone():
    p=Path('/etc/localtime')
    try: return str(p.resolve()).split('/zoneinfo/')[1]
    except IndexError: return 'Europe/London'

DEFAULTS={'enabled':True,'detection':True,'notifications':True,'suggestion_notifications':True,'timezone':local_zone(),
          'session_minutes':25,'apps':{'code':'programming','Code':'programming','codium':'programming','jetbrains-pycharm':'programming'},
          'integrations':{}}
SCHEMA='''
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS characters(id INTEGER PRIMARY KEY CHECK(id=1), name TEXT NOT NULL, avatar TEXT NOT NULL DEFAULT '');
CREATE TABLE IF NOT EXISTS attributes(id TEXT PRIMARY KEY,name TEXT NOT NULL,color TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS skills(id TEXT PRIMARY KEY,attribute_id TEXT NOT NULL REFERENCES attributes(id),name TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS activities(id TEXT PRIMARY KEY,source TEXT NOT NULL,title TEXT NOT NULL,skill TEXT NOT NULL REFERENCES skills(id),occurred TEXT NOT NULL,day TEXT NOT NULL,week TEXT NOT NULL,unit TEXT NOT NULL UNIQUE,evidence TEXT NOT NULL,quest_id TEXT);
CREATE TABLE IF NOT EXISTS xp_suggestions(id TEXT PRIMARY KEY,activity_id TEXT NOT NULL UNIQUE REFERENCES activities(id),xp INTEGER NOT NULL CHECK(xp IN (5,10,20,30,50,100)),milestone INTEGER NOT NULL CHECK(milestone IN(0,1)),status TEXT NOT NULL CHECK(status IN('pending','approved','dismissed')),note TEXT NOT NULL DEFAULT '');
CREATE TABLE IF NOT EXISTS xp_events(id TEXT PRIMARY KEY,suggestion_id TEXT REFERENCES xp_suggestions(id),delta INTEGER NOT NULL,created TEXT NOT NULL,day TEXT NOT NULL,week TEXT NOT NULL,milestone INTEGER NOT NULL,correction_of TEXT REFERENCES xp_events(id),reason TEXT NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS award_once ON xp_events(suggestion_id) WHERE correction_of IS NULL;
CREATE TABLE IF NOT EXISTS xp_allocations(event_id TEXT NOT NULL REFERENCES xp_events(id),layer TEXT NOT NULL CHECK(layer IN('character','attribute','skill')),target TEXT NOT NULL,delta INTEGER NOT NULL,PRIMARY KEY(event_id,layer));
CREATE TABLE IF NOT EXISTS quests(id TEXT PRIMARY KEY,title TEXT NOT NULL,skill TEXT NOT NULL REFERENCES skills(id),xp INTEGER NOT NULL,cadence TEXT NOT NULL CHECK(cadence IN('daily','weekly','long-term')),milestone INTEGER NOT NULL,due TEXT NOT NULL,archived INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS achievements(id TEXT PRIMARY KEY,name TEXT NOT NULL,description TEXT NOT NULL,metric TEXT NOT NULL,target INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS character_achievements(achievement_id TEXT PRIMARY KEY REFERENCES achievements(id),unlocked TEXT NOT NULL,event_id TEXT NOT NULL REFERENCES xp_events(id));
CREATE TABLE IF NOT EXISTS integration_settings(id TEXT PRIMARY KEY,enabled INTEGER NOT NULL DEFAULT 0,settings TEXT NOT NULL DEFAULT '{}');
CREATE TABLE IF NOT EXISTS session_buckets(day TEXT NOT NULL,skill TEXT NOT NULL,seconds REAL NOT NULL DEFAULT 0,PRIMARY KEY(day,skill));
CREATE TABLE IF NOT EXISTS audit(id INTEGER PRIMARY KEY,created TEXT NOT NULL,action TEXT NOT NULL,detail TEXT NOT NULL);
CREATE TRIGGER IF NOT EXISTS immutable_events_update BEFORE UPDATE ON xp_events BEGIN SELECT RAISE(ABORT,'XP ledger is append-only'); END;
CREATE TRIGGER IF NOT EXISTS immutable_events_delete BEFORE DELETE ON xp_events BEGIN SELECT RAISE(ABORT,'XP ledger is append-only'); END;
CREATE TRIGGER IF NOT EXISTS immutable_allocations_update BEFORE UPDATE ON xp_allocations BEGIN SELECT RAISE(ABORT,'XP allocations are append-only'); END;
CREATE TRIGGER IF NOT EXISTS immutable_allocations_delete BEFORE DELETE ON xp_allocations BEGIN SELECT RAISE(ABORT,'XP allocations are append-only'); END;
'''
ACHIEVEMENTS=[('first','First step','Confirm your first meaningful activity','awards',1),('ten','Making time','Confirm ten activities','awards',10),('hundred','A hundred small steps','Earn 100 lifetime XP','xp',100),('thousand','Finding your rhythm','Earn 1,000 lifetime XP','xp',1000),('six','A balanced journey','Earn XP in all six attributes','attributes',6),('level10','Steady explorer','Reach character level 10','level',10)]
class Engine:
    def __init__(self,path,clock=None):
        self.path=Path(path);self.path.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
        self.db=sqlite3.connect(self.path,timeout=15);self.db.row_factory=sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON');self.db.execute('PRAGMA journal_mode=WAL');self.db.execute('PRAGMA synchronous=FULL')
        self.clock=clock or (lambda:dt.datetime.now(dt.timezone.utc))
        self.db.executescript(SCHEMA)
        with self.db:
            self.db.execute("INSERT OR IGNORE INTO meta VALUES('schema','1')")
            self.db.execute("INSERT OR IGNORE INTO meta VALUES('preferences',?)",(json.dumps(DEFAULTS),))
            self.db.execute("INSERT OR IGNORE INTO characters VALUES(1,'Player','')")
            for a,n,c,ss in ATTRIBUTES:
                self.db.execute('INSERT OR IGNORE INTO attributes VALUES(?,?,?)',(a,n,c))
                self.db.executemany('INSERT OR IGNORE INTO skills VALUES(?,?,?)',[(slug(s),a,s) for s in ss])
            self.db.executemany('INSERT OR IGNORE INTO achievements VALUES(?,?,?,?,?)',ACHIEVEMENTS)
            self.db.executemany('INSERT OR IGNORE INTO integration_settings(id) VALUES(?)',[('github',),('fitness',)])
    def close(self): self.db.close()
    def rows(self,q,args=()): return [dict(r) for r in self.db.execute(q,args)]
    def prefs(self): return json.loads(self.db.execute("SELECT value FROM meta WHERE key='preferences'").fetchone()[0])
    def now(self): return self.clock().astimezone(ZoneInfo(self.prefs()['timezone']))
    def dates(self,now=None):
        n=now or self.now();return n.isoformat(),n.date().isoformat(),(n.date()-dt.timedelta(days=n.weekday())).isoformat()
    def log(self,action,detail): self.db.execute('INSERT INTO audit(created,action,detail) VALUES(?,?,?)',(self.dates()[0],action,json.dumps(detail)))
    def total(self,layer,target): return self.db.execute('SELECT COALESCE(SUM(delta),0) FROM xp_allocations WHERE layer=? AND target=?',(layer,target)).fetchone()[0]
    def budget(self,day,week):
        return tuple(self.db.execute(f'SELECT COALESCE(SUM(delta),0) FROM xp_events WHERE {col}=? AND milestone=0 AND correction_of IS NULL',(value,)).fetchone()[0] for col,value in [('day',day),('week',week)])
    def configure(self,changes):
        p=self.prefs()
        for k,v in changes.items():
            if k in ('enabled','detection','notifications','suggestion_notifications'):
                if type(v) is not bool: raise ValueError('Expected true or false')
            elif k=='timezone':
                ZoneInfo(v)
                if v!=p[k] and self.db.execute('SELECT 1 FROM xp_events LIMIT 1').fetchone(): raise ValueError('Timezone is fixed once XP is awarded, to preserve calendar caps')
            elif k=='session_minutes': integer(v,10,120)
            elif k=='apps':
                if not isinstance(v,dict) or len(v)>100: raise ValueError('Invalid application list')
                for app,skill in v.items():
                    text(app,'Application',120)
                    if skill not in SKILLS: raise ValueError('Unknown skill')
            elif k=='integrations':
                if not isinstance(v,dict) or any(x not in ('github','fitness') or type(y) is not bool for x,y in v.items()): raise ValueError('Unknown integration')
            else: raise ValueError('Unknown preference')
            p[k]=v
        with self.db:
            self.db.execute("UPDATE meta SET value=? WHERE key='preferences'",(json.dumps(p),));self.log('preferences',changes)
            for key,on in p['integrations'].items(): self.db.execute('UPDATE integration_settings SET enabled=? WHERE id=?',(int(on),key))
        return 'Preferences saved'
    def profile(self,name,avatar='',title=None):
        name=text(name,'Character name',60)
        if title is not None:title=text(title,'Character title',60)
        if avatar.startswith('builtin:') and avatar not in ('builtin:builder','builtin:explorer','builtin:maker'):raise ValueError('Choose an available avatar')
        if avatar and not avatar.startswith('builtin:'):
            f=Path(avatar).expanduser().resolve()
            if not f.is_file() or f.suffix.lower() not in ('.png','.jpg','.jpeg','.webp') or f.stat().st_size>10_000_000: raise ValueError('Choose a local PNG, JPEG or WebP image under 10 MB')
            avatar=str(f)
        with self.db:
            self.db.execute('UPDATE characters SET name=?,avatar=? WHERE id=1',(name,avatar))
            if title is not None:self.db.execute("INSERT OR REPLACE INTO meta VALUES('character_title',?)",(title,))
            self.log('profile',{'name':name})
        return 'Profile saved'
    def suggest(self,title,skill,xp=10,milestone=False,unit='',source='manual',evidence='',quest_id=None):
        if not self.prefs()['enabled']: raise ValueError('Enable Nova Character first')
        title=text(title,'Activity');unit=text(unit,'Work item reference',160)
        if skill not in SKILLS: raise ValueError('Choose a valid skill')
        if type(xp) is not int or xp not in REWARDS: raise ValueError('Choose a supported reward')
        if type(milestone) is not bool or milestone!=(xp>=50): raise ValueError('50 and 100 XP rewards require milestone verification')
        if source not in ('manual','detected','quest','github','fitness'): raise ValueError('Unknown activity source')
        created,day,week=self.dates(); aid=str(uuid.uuid4());sid=str(uuid.uuid4())
        if self.db.execute("SELECT COUNT(*) FROM xp_suggestions WHERE status='pending'").fetchone()[0]>=500:raise ValueError('Review pending suggestions before adding more')
        # Work-unit references are global across sources, preventing quest/manual/integration double awards.
        canonical=slug(unit)
        if not canonical: raise ValueError('Use a meaningful work item reference')
        if len(evidence)>2000: raise ValueError('Evidence is too long')
        with self.db:
            self.db.execute('BEGIN IMMEDIATE')
            # Same normalized description on the same local day is also duplicate evidence.
            for row in self.db.execute('SELECT title FROM activities WHERE day=?',(day,)):
                if slug(row[0])==slug(title): raise ValueError('This activity is already recorded today; edit the pending suggestion')
            try:
                self.db.execute('INSERT INTO activities VALUES(?,?,?,?,?,?,?,?,?,?)',(aid,source,title,skill,created,day,week,canonical,evidence,quest_id))
                self.db.execute("INSERT INTO xp_suggestions VALUES(?,?,?,?, 'pending','')",(sid,aid,xp,int(milestone)))
            except sqlite3.IntegrityError as e: raise ValueError('This work item already has a suggestion or award') from e
            self.log('suggested',{'id':sid,'source':source})
        return sid
    def edit(self,sid,title,skill,xp,note=''):
        title=text(title,'Activity');note=text(note,'Meaningful outcome',1000)
        if skill not in SKILLS or type(xp) is not int or xp not in REWARDS:raise ValueError('Invalid skill or reward')
        with self.db:
            self.db.execute('BEGIN IMMEDIATE')
            row=self.db.execute("SELECT * FROM xp_suggestions WHERE id=? AND status='pending'",(sid,)).fetchone()
            if not row: raise ValueError('Suggestion is no longer pending')
            self.db.execute('UPDATE activities SET title=?,skill=? WHERE id=?',(title,skill,row['activity_id']))
            self.db.execute('UPDATE xp_suggestions SET xp=?,milestone=?,note=? WHERE id=?',(xp,int(xp>=50),note,sid));self.log('edited',{'id':sid,'title':title,'skill':skill,'xp':xp,'note':note})
        return 'Suggestion updated'
    def approve(self,sid,note,confirmed=False):
        if not self.prefs()['enabled']: raise ValueError('Enable Nova Character first')
        if confirmed is not True: raise ValueError('Confirm that meaningful work was completed')
        note=text(note,'Meaningful outcome',1000)
        with self.db:
            self.db.execute('BEGIN IMMEDIATE')
            row=self.db.execute('SELECT s.*,a.skill,a.day AS activity_day,a.week AS activity_week,a.quest_id,a.source,a.occurred FROM xp_suggestions s JOIN activities a ON a.id=s.activity_id WHERE s.id=?',(sid,)).fetchone()
            if not row or row['status']!='pending': raise ValueError('Suggestion is no longer pending')
            created,day,week=self.dates();xp=row['xp']
            # Cap by activity date, and approval date as well: neither backlogs nor calendar boundaries bypass caps.
            if not row['milestone']:
                for d,w in {(day,week),(row['activity_day'],row['activity_week'])}:
                    used_d,used_w=self.budget(d,w)
                    activity_d=self.db.execute('SELECT COALESCE(SUM(e.delta),0) FROM xp_events e JOIN xp_suggestions s ON e.suggestion_id=s.id JOIN activities a ON a.id=s.activity_id WHERE a.day=? AND e.milestone=0 AND e.correction_of IS NULL',(d,)).fetchone()[0]
                    activity_w=self.db.execute('SELECT COALESCE(SUM(e.delta),0) FROM xp_events e JOIN xp_suggestions s ON e.suggestion_id=s.id JOIN activities a ON a.id=s.activity_id WHERE a.week=? AND e.milestone=0 AND e.correction_of IS NULL',(w,)).fetchone()[0]
                    if max(used_d,activity_d)+xp>60 or max(used_w,activity_w)+xp>300: raise ValueError('Repeatable XP cap reached (60 per day, 300 per Monday-based week). Edit the reward or leave it pending.')
                # A short burst of same-skill submissions cannot be split into multiple awards.
                prior=self.rows('SELECT a.occurred FROM activities a JOIN xp_suggestions s ON s.activity_id=a.id WHERE a.skill=? AND s.status=\'approved\' AND s.milestone=0',(row['skill'],))
                if any(abs((dt.datetime.fromisoformat(row['occurred'])-dt.datetime.fromisoformat(r['occurred'])).total_seconds())<1800 for r in prior):
                    raise ValueError('Combine this work with the existing same-skill activity: one repeatable award per 30-minute work block')
            eid=str(uuid.uuid4());oldlevel=progress(self.total('character','1'),'character')['level']
            self.db.execute('INSERT INTO xp_events VALUES(?,?,?,?,?,?,?,?,?)',(eid,sid,xp,created,day,week,row['milestone'],None,note))
            self.allocate(eid,row['skill'],xp)
            self.db.execute("UPDATE xp_suggestions SET status='approved',note=? WHERE id=?",(note,sid))
            self.log('approved',{'id':sid,'event':eid});unlocked=self.unlock(eid)
            level=progress(self.total('character','1'),'character')['level']
        return {'message':f'{xp} XP approved'+(f' · Level {level}!' if level>oldlevel else '')+(' · Quest completed' if row['quest_id'] else '')+(' · '+', '.join(unlocked) if unlocked else ''),'event':eid}
    def allocate(self,eid,skill,xp):
        self.db.executemany('INSERT INTO xp_allocations VALUES(?,?,?,?)',[(eid,'character','1',xp),(eid,'attribute',SKILLS[skill][0],xp),(eid,'skill',skill,xp)])
    def dismiss(self,sid):
        with self.db:
            cur=self.db.execute("UPDATE xp_suggestions SET status='dismissed' WHERE id=? AND status='pending'",(sid,))
            if cur.rowcount!=1: raise ValueError('Suggestion is no longer pending')
            self.log('dismissed',{'id':sid})
        return 'Suggestion dismissed. Your XP is unchanged.'
    def reopen(self,sid):
        with self.db:
            cur=self.db.execute("UPDATE xp_suggestions SET status='pending' WHERE id=? AND status='dismissed'",(sid,))
            if cur.rowcount!=1:raise ValueError('Only dismissed suggestions can be reopened')
            self.log('reopened',{'id':sid})
        return 'Suggestion reopened for review; no XP awarded'
    def correct(self,eid,new_xp,reason):
        reason=text(reason,'Correction reason',1000)
        with self.db:
            self.db.execute('BEGIN IMMEDIATE')
            original=self.db.execute('SELECT * FROM xp_events WHERE id=? AND correction_of IS NULL',(eid,)).fetchone()
            if not original: raise ValueError('Choose an original award')
            integer(new_xp,0,original['delta'])
            net=original['delta']+self.db.execute('SELECT COALESCE(SUM(delta),0) FROM xp_events WHERE correction_of=?',(eid,)).fetchone()[0]
            if net==new_xp:raise ValueError('No change to correct')
            sid=self.db.execute("SELECT target FROM xp_allocations WHERE event_id=? AND layer='skill'",(eid,)).fetchone()[0]
            cid=str(uuid.uuid4());stamp,day,week=self.dates()
            self.db.execute('INSERT INTO xp_events VALUES(?,?,?,?,?,?,?,?,?)',(cid,original['suggestion_id'],new_xp-net,stamp,day,week,original['milestone'],eid,reason));self.allocate(cid,sid,new_xp-net)
            self.log('correction',{'event':eid,'net':new_xp,'reason':reason})
        return 'Correction recorded; the original award remains in your audit history'
    def unlock(self,eid):
        xp=self.total('character','1');metrics={'xp':xp,'level':progress(xp,'character')['level'],'awards':self.db.execute('SELECT COUNT(*) FROM xp_events WHERE correction_of IS NULL').fetchone()[0], 'attributes':sum(self.total('attribute',a)>0 for a,_,_,_ in ATTRIBUTES)};unlocked=[]
        for a in self.rows('SELECT * FROM achievements WHERE id NOT IN (SELECT achievement_id FROM character_achievements)'):
            if metrics[a['metric']]>=a['target']:
                self.db.execute('INSERT INTO character_achievements VALUES(?,?,?)',(a['id'],self.dates()[0],eid));unlocked.append(a['name'])
        return unlocked
    def quest(self,title,skill,xp,cadence,due='',id=None):
        title=text(title,'Quest');integer(xp,5,100)
        if skill not in SKILLS or xp not in REWARDS or cadence not in ('daily','weekly','long-term'):raise ValueError('Invalid quest')
        if xp>=50 and cadence!='long-term':raise ValueError('Milestones must be long-term objectives')
        if due:dt.date.fromisoformat(due)
        with self.db:
            if id:
                if self.db.execute('UPDATE quests SET title=?,skill=?,xp=?,cadence=?,milestone=?,due=? WHERE id=?',(title,skill,xp,cadence,int(xp>=50),due,id)).rowcount!=1:raise ValueError('Quest not found')
            else:id=str(uuid.uuid4());self.db.execute('INSERT INTO quests VALUES(?,?,?,?,?,?,?,0)',(id,title,skill,xp,cadence,int(xp>=50),due))
            self.log('quest-saved',{'id':id})
        return 'Quest saved'
    def complete_quest(self,qid):
        q=self.db.execute('SELECT * FROM quests WHERE id=? AND archived=0',(qid,)).fetchone()
        if not q:raise ValueError('Quest unavailable')
        _,day,week=self.dates();period=day if q['cadence']=='daily' else week if q['cadence']=='weekly' else 'once'
        existing=self.db.execute('SELECT s.id,s.status FROM xp_suggestions s JOIN activities a ON a.id=s.activity_id WHERE a.unit=?',(f'quest-{qid}-{period}',)).fetchone()
        if existing and existing['status']=='dismissed':self.reopen(existing['id']);return existing['id']
        return self.suggest(q['title']+' · '+period,q['skill'],q['xp'],bool(q['milestone']),f'quest-{qid}-{period}','quest','Quest completion requires your confirmation',qid)
    def archive_quest(self,qid):
        with self.db:self.db.execute('UPDATE quests SET archived=1 WHERE id=?',(qid,));self.log('quest-archived',{'id':qid})
        return 'Quest archived'
    def ingest(self,integration,external_id,title,skill,evidence):
        if not self.prefs()['integrations'].get(integration):raise ValueError('Enable this local integration first')
        return self.suggest(title,skill,20,False,f'{integration}-{text(external_id,"External ID",120)}',integration,text(evidence,'Evidence',1000))
    def accumulate(self,skill,seconds):
        if skill not in SKILLS:return None
        day=self.dates()[1]
        with self.db:
            self.db.execute('INSERT INTO session_buckets VALUES(?,?,?) ON CONFLICT(day,skill) DO UPDATE SET seconds=seconds+excluded.seconds',(day,skill,seconds))
        total=self.db.execute('SELECT seconds FROM session_buckets WHERE day=? AND skill=?',(day,skill)).fetchone()[0]
        unit=f'focus-{day}-{skill}'
        if total>=self.prefs()['session_minutes']*60 and not self.db.execute('SELECT 1 FROM activities WHERE unit=?',(unit,)).fetchone():
            return self.suggest(f'Focused {SKILLS[skill][1].lower()} session · {day}',skill,20,False,unit,'detected',f'{int(total/60)} active minutes across allowed applications; no content captured')
    def snapshot(self):
        stamp,day,week=self.dates();p=self.prefs();char=dict(self.db.execute('SELECT * FROM characters').fetchone());char.update(progress(self.total('character','1'),'character'));saved_title=self.db.execute("SELECT value FROM meta WHERE key='character_title'").fetchone();char['title']=saved_title[0] if saved_title else 'The Builder'
        attrs=[dict(id=a,name=n,color=c,**progress(self.total('attribute',a),'attribute')) for a,n,c,_ in ATTRIBUTES]
        skills=[dict(id=s,attribute=a,name=n,color=next(c for x,_,c,_ in ATTRIBUTES if x==a),**progress(self.total('skill',s),'skill')) for s,(a,n) in SKILLS.items()]
        activities=self.rows('SELECT a.*,s.id AS suggestion_id,s.xp,s.milestone,s.status,s.note FROM activities a JOIN xp_suggestions s ON s.activity_id=a.id ORDER BY (s.status=?) DESC,a.occurred DESC LIMIT 1000',('pending',))
        events=self.rows('SELECT e.*,a.title,al.target AS skill FROM xp_events e JOIN xp_suggestions s ON s.id=e.suggestion_id JOIN activities a ON a.id=s.activity_id JOIN xp_allocations al ON al.event_id=e.id AND al.layer=\'skill\' ORDER BY e.created DESC LIMIT 2000')
        quests=self.rows('SELECT * FROM quests ORDER BY archived,due,title')
        for q in quests:
            period=day if q['cadence']=='daily' else week if q['cadence']=='weekly' else 'once'
            r=self.db.execute('SELECT s.status FROM activities a JOIN xp_suggestions s ON a.id=s.activity_id WHERE a.unit=?',(f'quest-{q["id"]}-{period}',)).fetchone();q['status']=r[0] if r else 'open'
        achievements=self.rows('SELECT a.*,c.unlocked FROM achievements a LEFT JOIN character_achievements c ON c.achievement_id=a.id')
        daily,weekly=self.budget(day,week)
        return {'schema':1,'updated':stamp,'character':char,'attributes':attrs,'skills':skills,'activities':activities,'events':events,'quests':quests,'achievements':achievements,'preferences':p,'budget':{'daily':daily,'weekly':weekly},'pending':sum(a['status']=='pending' for a in activities),'daily':self.rows('SELECT day,SUM(delta) AS xp FROM xp_events GROUP BY day ORDER BY day DESC LIMIT 90'),'timeline':self.rows('SELECT day,SUM(delta) AS xp FROM xp_events GROUP BY day ORDER BY day'), 'weekly':self.rows('SELECT week,SUM(delta) AS xp FROM xp_events GROUP BY week ORDER BY week DESC'), 'monthly':self.rows('SELECT substr(day,1,7) AS month,SUM(delta) AS xp FROM xp_events GROUP BY month ORDER BY month DESC'),'integrations':self.rows('SELECT * FROM integration_settings'),'audit':self.rows('SELECT * FROM audit ORDER BY id DESC LIMIT 500')}
    def backup(self,path):
        out=Path(path).expanduser()
        if out.exists():raise ValueError('Choose a new backup filename')
        out.parent.mkdir(parents=True,exist_ok=True)
        dest=sqlite3.connect(out)
        try:self.db.backup(dest)
        finally:dest.close()
        out.chmod(0o600);return str(out)
    def export(self,path):
        out=Path(path).expanduser()
        data={t:self.rows('SELECT * FROM '+t) for t in ('meta','characters','attributes','skills','activities','xp_suggestions','xp_events','xp_allocations','quests','achievements','character_achievements','integration_settings','audit')}
        with out.open('x') as f:json.dump({'format':'nova-character-1','tables':data},f,indent=2)
        out.chmod(0o600);return str(out)
