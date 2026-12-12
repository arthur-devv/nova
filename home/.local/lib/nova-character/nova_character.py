#!/usr/bin/env python3
"""Serialized command API and fail-closed local activity service."""
import argparse
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import selectors
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time
from engine import Engine, SKILLS
os.umask(0o077)
ROOT=Path(os.environ.get('NOVA_CHARACTER_DATA',str(Path(os.environ.get('XDG_DATA_HOME',str(Path.home()/'.local/share')))/'nova-character')))
DB=ROOT/'character.sqlite3'
HERE=Path(__file__).resolve().parent

def atomic(path,data):
    path.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
    fd,tmp=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'w') as f:json.dump(data,f);f.flush();os.fsync(f.fileno())
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)

def publish(e):atomic(ROOT/'state.json',e.snapshot())

def hypr(command):
    try:return json.loads(subprocess.check_output(['hyprctl','-j',command],text=True,timeout=2,stderr=subprocess.DEVNULL))
    except (OSError,subprocess.SubprocessError,ValueError):return None

def locked():
    # Existing Nova lock privacy signal plus compositor input-inhibition covers other session lockers.
    try:
        f=Path(os.environ.get('XDG_RUNTIME_DIR','/nonexistent'))/'quickshell/notification-privacy/state'
        if f.exists() and f.read_text().strip()=='1':return True
        state=hypr('locked')
        if isinstance(state,dict) and 'locked' in state:return bool(state['locked'])
        # Hyprland versions without `locked`: refuse tracking if lock process is present.
        procs=subprocess.check_output(['ps','-u',str(os.getuid()),'-o','args='],text=True,timeout=2)
        return any('quickshell' in l and '/Lock.qml' in l or l.strip().split(' ')[0].endswith(('hyprlock','swaylock')) for l in procs.splitlines())
    except (OSError,subprocess.SubprocessError):return True

def notify(message,suggestion=False):
    try:
        with guard():
            e=Engine(DB);p=e.prefs();e.close()
        if not p['enabled'] or not p['notifications'] or (suggestion and not p['suggestion_notifications']):return
        active=hypr('activewindow')
        if active is None or active.get('fullscreen',0) or locked():return
        # Existing notification daemon owns Quiet mode, app controls, and history.
        subprocess.run(['notify-send','--app-name=Nova Character','--urgency=low','--expire-time=4500','--hint=string:desktop-entry:nova-character','Nova Character',message],timeout=3,check=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    except (OSError,subprocess.SubprocessError):pass

class guard:
    def __enter__(self):
        ROOT.mkdir(parents=True,exist_ok=True,mode=0o700);self.f=(ROOT/'access.lock').open('a');fcntl.flock(self.f,fcntl.LOCK_EX);return self
    def __exit__(self,*args):self.f.close()

def restore(e,path,confirmation):
    if confirmation!='RESTORE':raise ValueError('Type RESTORE to replace character data; an automatic backup is kept')
    source=Path(path).expanduser().resolve()
    if source==DB.resolve() or not source.is_file():raise ValueError('Choose a separate Nova SQLite backup')
    src=sqlite3.connect(source.as_uri()+'?mode=ro',uri=True)
    try:
        if src.execute('PRAGMA integrity_check').fetchone()[0]!='ok' or src.execute('PRAGMA foreign_key_check').fetchall():raise ValueError('Backup integrity check failed')
        if src.execute("SELECT value FROM meta WHERE key='schema'").fetchone()[0]!='1':raise ValueError('Unsupported backup version')
        # Compare schema to this engine, rejecting injected SQL, triggers, missing tables or columns.
        schema=lambda db:sorted(tuple(r) for r in db.execute("SELECT type,name,sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'"))
        if schema(src)!=[tuple(r) for r in schema(e.db)]:raise ValueError('Backup schema does not match Nova Character')
        if src.execute("SELECT COUNT(*) FROM characters WHERE id=1").fetchone()[0]!=1:raise ValueError('Character missing')
        prefs=json.loads(src.execute("SELECT value FROM meta WHERE key='preferences'").fetchone()[0]);from zoneinfo import ZoneInfo;ZoneInfo(prefs['timezone'])
        if src.execute('SELECT event_id FROM xp_allocations GROUP BY event_id HAVING COUNT(*)!=3 OR MIN(delta)!=MAX(delta)').fetchall():raise ValueError('Allocation integrity failed')
        if src.execute('SELECT e.id FROM xp_events e LEFT JOIN xp_allocations a ON a.event_id=e.id GROUP BY e.id HAVING COUNT(a.layer)!=3 OR MIN(a.delta)!=e.delta').fetchall():raise ValueError('Ledger integrity failed')
        backup=e.backup(ROOT/('before-restore-'+str(time.time_ns())+'.sqlite3'))
        src.backup(e.db)
        return 'Backup restored. Previous data saved to '+backup
    finally:src.close()

def command(action,args):
    with guard():
        e=Engine(DB)
        try:
            if action=='state':result=''
            elif action=='profile':result=e.profile(**args)
            elif action=='configure':result=e.configure(args)
            elif action=='suggest':result={'id':e.suggest(**args),'message':'Suggestion saved. Confirm it in Activity when ready.'}
            elif action=='edit':result=e.edit(**args)
            elif action=='approve':result=e.approve(**args)
            elif action=='dismiss':result=e.dismiss(**args)
            elif action=='reopen':result=e.reopen(**args)
            elif action=='correct':result=e.correct(**args)
            elif action=='quest':result=e.quest(**args)
            elif action=='complete-quest':result={'id':e.complete_quest(**args),'message':'Completion ready for verification in Activity'}
            elif action=='archive-quest':result=e.archive_quest(**args)
            elif action=='ingest':result={'id':e.ingest(**args),'message':'Integration evidence queued for review'}
            elif action=='export':result='Export saved to '+e.export(**args)
            elif action=='backup':result='Backup saved to '+e.backup(**args)
            elif action=='restore':result=restore(e,**args)
            elif action=='clear-dismissed':
                if args.get('confirmation')!='CLEAR':raise ValueError('Type CLEAR to remove dismissed activity details')
                with e.db:
                    e.db.execute("UPDATE activities SET title='Dismissed activity (details cleared)',evidence='' WHERE id IN (SELECT activity_id FROM xp_suggestions WHERE status='dismissed')")
                    e.db.execute("UPDATE xp_suggestions SET note='' WHERE status='dismissed'")
                    e.log('privacy-clear',{'scope':'dismissed details; deduplication references retained'})
                result='Dismissed details cleared; award history is preserved'
            elif action=='reset':
                if args.get('confirmation')!='RESET':raise ValueError('Type RESET to start a new character. A backup will be kept.')
                backup=e.backup(ROOT/('before-reset-'+str(time.time_ns())+'.sqlite3'));e.close()
                DB.unlink();Path(str(DB)+'-wal').unlink(missing_ok=True);Path(str(DB)+'-shm').unlink(missing_ok=True)
                e=Engine(DB);result='Character reset. Backup: '+backup
            else:raise ValueError('Unknown action')
            publish(e)
            return result if isinstance(result,dict) else {'message':result}
        finally:e.close()

class Tracker:
    """Two good consecutive samples; drop uncertainty, idle tail and suspend gaps."""
    def __init__(self):self.previous=None;self.pending=0.0
    def sample(self,app,skill,active,stamp):
        previous=self.previous;self.previous=(app,skill,active,stamp)
        if not previous or not active or not previous[2] or app!=previous[0] or skill!=previous[1] or not 0<stamp-previous[3]<=10:
            self.pending=0;return 0
        self.pending+=stamp-previous[3]
        # Delay credit by 65s, so all time preceding an idle notification is discarded.
        credit=max(0,self.pending-65);self.pending-=credit;return credit

def daemon():
    ROOT.mkdir(parents=True,exist_ok=True,mode=0o700)
    lease=(ROOT/'daemon.lock').open('a')
    try:fcntl.flock(lease,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError:raise ValueError('Nova Character service is already running')
    command('state',{})
    tracker=Tracker();idle=None;watcher=None;sel=selectors.DefaultSelector();next_restart=0;last_notify=0;last_sample=0;status_before=None
    stopping=False
    def stop(*_):nonlocal stopping;stopping=True
    signal.signal(signal.SIGTERM,stop);signal.signal(signal.SIGINT,stop)
    try:
        while not stopping:
            now=time.monotonic()
            if watcher is None and now>=next_restart:
                try:
                    watcher=subprocess.Popen([str(HERE/'nova-idle')],stdout=subprocess.PIPE,text=True,bufsize=1,stderr=subprocess.DEVNULL);sel.register(watcher.stdout,selectors.EVENT_READ);idle=None
                except OSError:watcher=None;next_restart=now+30
            for key,_ in sel.select(timeout=1):
                line=key.fileobj.readline().strip()
                if line:idle={'idle':True,'active':False}.get(line)
                else:sel.unregister(key.fileobj);key.fileobj.close();watcher.wait();watcher=None;idle=None;next_restart=now+10
            if now-last_sample<5:continue
            last_sample=now
            with guard():
                e=Engine(DB)
                try:
                    p=e.prefs();is_locked=locked() if p['enabled'] and p['detection'] else True
                    window=hypr('activewindow') if p['enabled'] and p['detection'] and not is_locked else None
                    app=window.get('class','') if window else '';skill=p['apps'].get(app)
                    active=p['enabled'] and p['detection'] and idle is False and not is_locked and skill is not None
                    seconds=tracker.sample(app,skill,active,now)
                    sid=e.accumulate(skill,seconds) if seconds else None
                    status={'state':'paused' if not p['enabled'] or not p['detection'] else 'locked' if is_locked else 'idle monitor unavailable' if watcher is None else 'waiting for activity' if idle is None else 'idle' if idle else 'tracking' if active else 'application not monitored','app':app if skill else '', 'idle_available':watcher is not None,'updated':e.dates()[0]}
                    atomic(ROOT/'service.json',status)
                    status_key=(status['state'],e.dates()[1])
                    if sid or status_key!=status_before:publish(e)
                    status_before=status_key
                finally:e.close()
            if sid and now-last_notify>300:notify('A focused session is ready to review. XP waits for your confirmation.',True);last_notify=now
    finally:
        if watcher:
            watcher.terminate()
            try:watcher.wait(timeout=3)
            except subprocess.TimeoutExpired:watcher.kill();watcher.wait()
        atomic(ROOT/'service.json',{'state':'stopped','updated':dt.datetime.now(dt.timezone.utc).isoformat()})
        lease.close()

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('action');parser.add_argument('payload',nargs='?',default='{}');ns=parser.parse_args()
    try:
        if ns.action=='launch':
            shell=Path.home()/'.config/hypr/scripts/quickshell/Shell.qml'
            called=subprocess.run(['quickshell','-p',str(shell),'ipc','call','main','handleCommand','open','character','Overview'],capture_output=True,text=True,timeout=5)
            if called.returncode or 'ERROR' in called.stdout or 'ERROR' in called.stderr:
                raise ValueError('The Nova desktop menu is unavailable. Please restart the desktop shell and try again.')
        elif ns.action=='daemon':daemon()
        else:
            payload=json.loads(ns.payload)
            if not isinstance(payload,dict):raise ValueError('Expected a JSON object')
            result=command(ns.action,payload);print(json.dumps(result))
            if ns.action in ('approve','suggest','complete-quest'):notify(result.get('message','Activity updated'),ns.action!='approve')
    except (ValueError,TypeError,KeyError,sqlite3.Error,OSError) as error:
        print(json.dumps({'error':str(error)}));sys.exit(1)
