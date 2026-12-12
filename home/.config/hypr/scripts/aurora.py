#!/usr/bin/env python3
"""Nova's private release snapshots and reversible desktop profiles."""
import ast, datetime, fcntl, hashlib, json, os, shutil, subprocess, sys, tempfile
from pathlib import Path
ROOT=Path(os.environ.get('AURORA_CONFIG_ROOT',str(Path.home()/'.config/hypr')))
STATE=Path(os.environ.get('AURORA_STATE_ROOT',str(Path.home()/'.local/state/aurora')))
CACHE=Path(os.environ.get('AURORA_CACHE_ROOT',str(Path.home()/'.cache/quickshell')))
RUNTIME=Path(os.environ.get('AURORA_RUNTIME_ROOT',os.environ.get('XDG_RUNTIME_DIR',f'/run/user/{os.getuid()}')))/'quickshell'
DEFAULT_PROFILES={'Work':{'quiet':False,'pausePopups':True,'keepAwake':False},'Gaming':{'quiet':False,'pausePopups':True,'keepAwake':True},'Quiet':{'quiet':True,'pausePopups':True,'keepAwake':False}}

def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds')
def read(path,default=None):
    try: return json.loads(path.read_text())
    except (OSError,ValueError): return default

def write(path,value):
    path.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'w') as f: f.write(value)
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)

def safe(relative):
    p=Path(relative)
    if p.is_absolute() or '..' in p.parts or not p.parts: raise ValueError('Invalid snapshot path')
    if any((ROOT/Path(*p.parts[:i])).is_symlink() for i in range(1,len(p.parts)+1)): raise ValueError('Cannot restore through a symbolic link')
    return ROOT/p

def eligible(p):
    rel=p.relative_to(ROOT)
    forbidden={'__pycache__','node_modules','.git','venv','.venv','cache','backups','releases'}
    if any(x in forbidden or x.startswith('.') for x in rel.parts): return False
    name=p.name.lower()
    if any(word in name for word in ['token','credential','secret','oauth','before-','backup']): return False
    if p.suffix.lower() not in {'.qml','.js','.py','.sh','.conf','.json','.ini','.md','.svg','.css'} and p.name!='VERSION': return False
    return not p.is_symlink() and p.is_file() and p.stat().st_size < 2_000_000

def releases():
    result=[]
    for p in (STATE/'releases').glob('*/manifest.json'):
        m=read(p,{})
        if m.get('id')==p.parent.name: result.append({k:m.get(k,'') for k in ['id','name','version','date','notes']})
    return sorted(result,key=lambda m:m['date'],reverse=True)

def capture_displays():
    try:
        data=json.loads(subprocess.check_output(['hyprctl','monitors','-j'],text=True,stderr=subprocess.DEVNULL,timeout=3))
        return [{k:m.get(k) for k in ['name','serial','width','height','refreshRate','x','y','scale','transform']} for m in data]
    except (OSError,ValueError,subprocess.SubprocessError): return []

def apply_displays(displays):
    connected=capture_displays()
    for saved in displays:
        actual=next((m for m in connected if (saved.get('serial') and saved['serial']==m.get('serial')) or (not saved.get('serial') and saved['name']==m['name'])),None)
        if actual is None: continue
        width=int(saved['width']);height=int(saved['height']);rate=float(saved['refreshRate']);scale=float(saved['scale']);transform=int(saved.get('transform') or 0)
        if not (0<width<20000 and 0<height<20000 and 1<rate<1000 and .1<=scale<=10 and 0<=transform<=7): raise ValueError('Invalid saved display state')
        name=actual['name']
        if any(c in name for c in ',\n\r'): raise ValueError('Invalid monitor name')
        rule=f"{name},{width}x{height}@{rate:.3f},{int(saved['x'])}x{int(saved['y'])},{scale},transform,{transform}"
        answer=subprocess.check_output(['hyprctl','keyword','monitor',rule],text=True,stderr=subprocess.DEVNULL,timeout=8).strip()
        if answer!='ok': raise ValueError('Could not restore display settings')

def integrations():
    import importlib.util
    helper=ROOT/'scripts/aurora-integrations.py'
    if not helper.exists():return None
    spec=importlib.util.spec_from_file_location('aurora_release_integrations',helper)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module

def snapshot(name,version='',notes='',ident=None):
    STATE.mkdir(parents=True,exist_ok=True,mode=0o700)
    ident=ident or datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S%f')
    if not ident or any(c not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_' for c in ident): raise ValueError('Invalid release identifier')
    dest=STATE/'releases'/ident
    if dest.exists(): raise ValueError('That snapshot already exists')
    temp=STATE/('staging-'+ident);temp.mkdir(mode=0o700)
    try:
        files={}
        for p in sorted(ROOT.rglob('*')):
            if not eligible(p): continue
            rel=str(p.relative_to(ROOT));target=temp/'files'/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,target)
            files[rel]={'hash':hashlib.sha256(target.read_bytes()).hexdigest(),'mode':p.stat().st_mode & 0o777}
        external=integrations()
        if external:external.capture(temp/'integrations')
        m={'id':ident,'name':name,'version':version,'date':now(),'notes':notes,'files':files,'displays':capture_displays()}
        write(temp/'manifest.json',json.dumps(m,indent=2));dest.parent.mkdir(parents=True,exist_ok=True,mode=0o700);temp.rename(dest)
        return {'message':'Snapshot saved','snapshot':{k:m[k] for k in ['id','name','version','date','notes']}}
    except Exception:
        shutil.rmtree(temp,ignore_errors=True);raise

def restore(ident,live=True):
    if ident not in [r['id'] for r in releases()]: raise ValueError('Choose an available snapshot')
    source=STATE/'releases'/ident;m=read(source/'manifest.json',{});files=m.get('files',{})
    if not files: raise ValueError('Snapshot is empty')
    # Validate everything before any write, including modes and parent paths.
    for rel,entry in files.items():
        safe(rel);p=source/'files'/rel
        if p.is_symlink() or not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=entry['hash']: raise ValueError('Snapshot integrity check failed')
        if entry['mode'] & ~0o777: raise ValueError('Invalid snapshot permissions')
    external=integrations()
    if external:external.entries(source/'integrations')
    previous=snapshot('Before restore',notes='Automatically saved before restoring '+m['name'])
    before=previous['snapshot']['id'];current=read(STATE/'releases'/before/'manifest.json')['files']
    tracked=set(files)|set(current)
    watcher=None
    if live:
        import importlib.util
        helper=ROOT/'scripts/aurora-clipboard-watchers.py'
        if not helper.exists():helper=STATE/'clipboard-watchers.py'
        if helper.exists():
            spec=importlib.util.spec_from_file_location('aurora_recovery_watchers',helper)
            watcher=importlib.util.module_from_spec(spec);spec.loader.exec_module(watcher)
            watcher.settings_watcher(stop=True)
    try:
        for rel in sorted(tracked,key=lambda name:(name=="settings.json",name)):
            target=safe(rel)
            if rel in files:
                target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source/'files'/rel,target);target.chmod(files[rel]['mode'])
            elif target.exists(): target.unlink()
        if external:external.restore(source/'integrations')
        if live:
            subprocess.run(['hyprctl','reload'],check=True,capture_output=True)
            errors=subprocess.check_output(['hyprctl','configerrors'],text=True).strip()
            if errors: raise ValueError('The restored desktop configuration failed validation')
            apply_displays(m.get('displays',[]))
    except Exception:
        rollback=STATE/'releases'/before/'files'
        for rel in sorted(tracked,key=lambda name:(name=="settings.json",name)):
            target=safe(rel)
            if rel in current:
                target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(rollback/rel,target);target.chmod(current[rel]['mode'])
            elif target.exists(): target.unlink()
        if external:external.restore(STATE/'releases'/before/'integrations')
        if live:
            subprocess.run(['hyprctl','reload'],capture_output=True)
            apply_displays(read(STATE/'releases'/before/'manifest.json',{}).get('displays',[]))
        if watcher:watcher.reconcile()
        raise
    if live:
        # Reconcile collectors even when restoring a release before pause support.
        import importlib.util
        helper=ROOT/'scripts/aurora-clipboard-watchers.py'
        if not helper.exists(): helper=STATE/'clipboard-watchers.py'
        if helper.exists():
            spec=importlib.util.spec_from_file_location('aurora_clipboard_watchers',helper)
            module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);module.reconcile()
        # Let the calling Settings process receive its result before shell reload.
        subprocess.Popen(['bash','-c','sleep 1; quickshell -p "$HOME/.config/hypr/scripts/quickshell/Shell.qml" ipc call main forceReload'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
    return {'message':'Restored '+m['name']+'. Your previous setup was saved first.','previous':before}

PROFILE_FILES=[CACHE/'quiet-mode/state',CACHE/'quiet-mode/previous-dnd',CACHE/'dnd/state',RUNTIME/'keep-awake-state']
def profile_state(): return {'profiles':read(ROOT/'aurora-profiles.json',DEFAULT_PROFILES),'active':read(STATE/'active-profile.json',{}).get('name','Custom')}
def set_profile(name,values=None):
    profiles=profile_state()['profiles']
    if name not in DEFAULT_PROFILES: raise ValueError('Unknown profile')
    if values is not None:
        if set(values)!={'quiet','pausePopups','keepAwake'} or not all(isinstance(v,bool) for v in values.values()): raise ValueError('Invalid profile options')
        profiles[name]=values;write(ROOT/'aurora-profiles.json',json.dumps(profiles,indent=2));return {'message':'Profile saved',**profile_state()}
    session=read(STATE/'active-profile.json',{})
    original=session.get('original')
    if original is None: original={str(p):p.read_text() if p.exists() else None for p in PROFILE_FILES}
    silence=session.get('originalSilenceUntil',read(ROOT/'aurora-control.json',{}).get('silenceUntil',0))
    set_silence_until(0)
    apply_values(profiles[name]);write(STATE/'active-profile.json',json.dumps({'name':name,'original':original,'originalSilenceUntil':silence}));return {'message':name+' profile applied',**profile_state()}

def set_silence_until(value):
    control=read(ROOT/'aurora-control.json',{});control['silenceUntil']=value;write(ROOT/'aurora-control.json',json.dumps(control))

def apply_values(values):
    write(CACHE/'quiet-mode/state','1\n' if values['quiet'] else '0\n')
    write(CACHE/'dnd/state','1\n' if values['pausePopups'] or values['quiet'] else '0\n')
    if values['quiet']: write(CACHE/'quiet-mode/previous-dnd','1\n' if values['pausePopups'] else '0\n')
    else: (CACHE/'quiet-mode/previous-dnd').unlink(missing_ok=True)
    write(RUNTIME/'keep-awake-state','on\n' if values['keepAwake'] else 'off\n')

def reset_profile():
    session=read(STATE/'active-profile.json',{})
    allowed={str(p) for p in PROFILE_FILES}
    for name,value in session.get('original',{}).items():
        if name not in allowed: raise ValueError('Invalid saved profile state')
        if value is None: Path(name).unlink(missing_ok=True)
        else: write(Path(name),value)
    deadline=session.get('originalSilenceUntil',0)
    if deadline and deadline<=datetime.datetime.now().timestamp()*1000:
        deadline=0
        if not (CACHE/'quiet-mode/state').exists() or (CACHE/'quiet-mode/state').read_text().strip()!='1':write(CACHE/'dnd/state','0\n')
    set_silence_until(deadline)
    (STATE/'active-profile.json').unlink(missing_ok=True)
    return {'message':'Your previous desktop choices were restored',**profile_state()}

def main(args):
    cmd=args[0] if args else 'releases'
    if cmd=='releases': return {'releases':releases()}
    if cmd=='snapshot': return snapshot('Personal snapshot',notes='Saved from Nova Desktop settings')
    if cmd=='restore': return restore(args[1])
    if cmd=='profiles': return profile_state()
    if cmd=='profile-save': return set_profile(args[1],json.loads(args[2]))
    if cmd=='profile-apply': return set_profile(args[1])
    if cmd=='profile-reset': return reset_profile()
    raise ValueError('Unknown Nova action')

if __name__=='__main__':
    try:
        STATE.mkdir(parents=True,exist_ok=True,mode=0o700)
        with (STATE/'operation.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX | fcntl.LOCK_NB)
            print(json.dumps(main(sys.argv[1:])))
    except Exception as exc: print(json.dumps({'error':str(exc)}));sys.exit(1)
