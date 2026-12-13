#!/usr/bin/env python3
"""Private Aurora preferences, notification history and safe workspace actions."""
import fcntl,json,os,re,subprocess,sys,tempfile,time
from pathlib import Path
from aurora_theme import sync as sync_theme, refresh_osd
ROOT=Path(os.environ.get('AURORA_CONFIG_ROOT',str(Path.home()/'.config/hypr')))
STATE=Path(os.environ.get('AURORA_STATE_ROOT',str(Path.home()/'.local/state/aurora')))
CACHE=Path(os.environ.get('AURORA_CACHE_ROOT',str(Path.home()/'.cache/quickshell')))
def read(p,default):
    try:return json.loads(p.read_text())
    except (OSError,ValueError):return default

def write(p,value):
    p.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
    fd,tmp=tempfile.mkstemp(dir=p.parent)
    try:
        with os.fdopen(fd,'w') as f:f.write(json.dumps(value,ensure_ascii=False))
        os.replace(tmp,p)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)

def prefs():
    return {'persistHistory':False,'retentionDays':7,'silenceUntil':0,'appPopups':{},'workspaceNames':{},'recentActions':[],**read(ROOT/'aurora-control.json',{})}

def state(name):
    try:return (CACHE/name/'state').read_text().strip()=='1'
    except OSError:return False

def set_state(name,on):
    p=CACHE/name/'state';p.parent.mkdir(parents=True,exist_ok=True);p.write_text('1\n' if on else '0\n')

def history(rows,d):
    cutoff=time.time()*1000-d['retentionDays']*86400000
    result=[]
    for row in rows[:1000]:
        if not isinstance(row,dict) or not isinstance(row.get('receivedAt'),(float,int)) or row['receivedAt']<cutoff:continue
        result.append({k:str(row.get(k,''))[:20000] for k in ['appName','summary','body','iconPath']}|{'receivedAt':row['receivedAt'], 'isRead':bool(row.get('isRead', False))})
    return result[:200]

def hypr(*args):
    return subprocess.check_output(['hyprctl',*args],text=True,timeout=4)

def main(args):
    cmd=args[0]
    if cmd=='lock-privacy':
        if args[1] not in ['on','off']:raise ValueError('Invalid lock privacy state')
        directory=Path(os.environ['XDG_RUNTIME_DIR'])/'quickshell/notification-privacy'
        directory.mkdir(mode=0o700,parents=True,exist_ok=True);directory.chmod(0o700)
        fd,tmp=tempfile.mkstemp(dir=directory)
        try:
            with os.fdopen(fd,'w') as f:f.write('1\n' if args[1]=='on' else '0\n')
            os.replace(tmp,directory/'state')
        finally:
            if os.path.exists(tmp):os.unlink(tmp)
        return {'locked':args[1]=='on'}
    d=prefs();file=ROOT/'aurora-control.json' 
    if cmd=='notification-settings':
        patch=json.loads(args[1]);
        if 'persistHistory' in patch:d['persistHistory']=bool(patch['persistHistory'])
        if 'retentionDays' in patch:
            days=int(patch['retentionDays'])
            if days not in [1,7,30]:raise ValueError('Choose 1, 7 or 30 days')
            d['retentionDays']=days
        if not d['persistHistory']:(STATE/'notification-history.json').unlink(missing_ok=True)
    elif cmd=='health-bar':
        if args[1] not in ('hide','show'):raise ValueError('Invalid health icon visibility')
        d['hideHealthFromBar']=args[1]=='hide'
    elif cmd=='app-popups':
        name=args[1][:200];d['appPopups'][name]=args[2]=='on'
    elif cmd in ['silence','silence-clear','bell-toggle']:
        if state('quiet-mode') and cmd not in ['silence-clear','bell-toggle']:raise ValueError('Quiet mode is managing notification popups. Turn it off first.')
        value='toggle' if cmd=='bell-toggle' else 'on' if cmd=='silence-clear' else args[1]
        if value=='toggle':value='off' if state('dnd') else 'on'
        if value not in ['off','on','30','60','tomorrow']:raise ValueError('Invalid silence duration')
        d['silenceUntil']=time.time()*1000+int(value)*60000 if value in ['30','60'] else 0
        if value == 'tomorrow':
            import datetime
            tomorrow = datetime.date.today() + datetime.timedelta(days=1)
            d['silenceUntil'] = datetime.datetime.combine(tomorrow, datetime.time(8)).timestamp() * 1000
        set_state('dnd',value!='off')
        if cmd in ['silence-clear','bell-toggle'] and state('quiet-mode'):
            prior=CACHE/'quiet-mode/previous-dnd';prior.parent.mkdir(parents=True,exist_ok=True);prior.write_text('1\n' if value!='off' else '0\n')
    elif cmd=='expire-silence':
        if d['silenceUntil'] and d['silenceUntil']<=time.time()*1000:
            if not state('quiet-mode'):set_state('dnd',False)
            else:
                prior=CACHE/'quiet-mode/previous-dnd';prior.parent.mkdir(parents=True,exist_ok=True);prior.write_text('0\n')
            d['silenceUntil']=0
    elif cmd=='history-load':
        if not d['persistHistory']:return {'history':[]}
        rows=history(read(STATE/'notification-history.json',[]),d);write(STATE/'notification-history.json',rows);return {'history':rows}
    elif cmd=='history-save':
        if d['persistHistory']:write(STATE/'notification-history.json',history(json.loads(args[1]),d))
        else:(STATE/'notification-history.json').unlink(missing_ok=True)
        return {'message':'History updated'}
    elif cmd=='workspace-name':
        ident=args[1];name=args[2].strip()
        if not re.fullmatch(r'[1-9]\d{0,2}',ident):raise ValueError('Invalid workspace')
        if len(name)>24 or any(ord(c)<32 for c in name):raise ValueError('Use a name of up to 24 characters')
        if name:d['workspaceNames'][ident]=name
        else:d['workspaceNames'].pop(ident,None)
    elif cmd=='move-window':
        ident,address=args[1:3]
        if not re.fullmatch(r'[1-9]\d{0,2}',ident) or not re.fullmatch(r'0x[0-9a-fA-F]+',address):raise ValueError('Invalid window or workspace')
        clients=json.loads(hypr('clients','-j'))
        if not any(c['address']==address for c in clients):raise ValueError('That window has closed')
        hypr('dispatch','movetoworkspacesilent',ident+',address:'+address)
        return {'message':'Window moved to workspace '+ident}
    elif cmd=='appearance':
        patch=json.loads(args[1]);old=read(ROOT/'desktop-menu.json',{});previous=dict(old)
        if patch.get('density') not in ['compact','comfortable','large']:raise ValueError('Invalid interface size')
        allowed=['showCalendar','showMedia','showTray','showDate','reducedMotion','highContrast']
        old.update({k:bool(patch[k]) for k in allowed if k in patch});old['density']=patch['density'];old['dockEnabled']=False
        try:write(ROOT/'desktop-menu.json',old);sync_theme(ROOT);refresh_osd(ROOT)
        except Exception:
            write(ROOT/'desktop-menu.json',previous);sync_theme(ROOT);refresh_osd(ROOT);raise
        return {'message':'Appearance saved'}
    elif cmd=='recent':
        entry=json.loads(args[1]);exec_=str(entry.get('exec',''))
        if not exec_.startswith(('aurora-action:','aurora-settings:')):return {'message':'Not recorded'}
        d['recentActions']=([{'name':str(entry['name'])[:100],'exec':exec_[:150]}]+[x for x in d['recentActions'] if x['exec']!=exec_])[:3]
    elif cmd=='clear-recent':d['recentActions']=[]
    else:raise ValueError('Unknown action')
    write(file,d);return {'message':'Saved', 'preferences':d, 'silenced':state('dnd')}

if __name__=='__main__':
    try:
        STATE.mkdir(parents=True,exist_ok=True,mode=0o700)
        with (STATE/'control.lock').open('a') as f:
            fcntl.flock(f,fcntl.LOCK_EX)
            print(json.dumps(main(sys.argv[1:])))
    except Exception as e:print(json.dumps({'error':str(e)}));sys.exit(1)
