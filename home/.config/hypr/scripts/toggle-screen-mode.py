#!/usr/bin/env python3
"""Toggle the bar and fullscreen, preserving the selected window's prior mode."""
import fcntl,json,os,subprocess
from pathlib import Path

def ctl(*args):
    return subprocess.check_output(['hyprctl',*args],text=True)

def batch(commands):
    response=ctl('--batch','; '.join(commands))
    if any(line.strip() and line.strip()!='ok' for line in response.splitlines()):
        raise RuntimeError(response.strip())

runtime=Path(os.environ['XDG_RUNTIME_DIR'])/'quickshell'
runtime.mkdir(exist_ok=True)
path=runtime/'screen-mode.json'
instance=os.environ.get('HYPRLAND_INSTANCE_SIGNATURE','')
with (runtime/'screen-mode.lock').open('w') as lock:
    fcntl.flock(lock,fcntl.LOCK_EX)
    try: saved=json.loads(path.read_text())
    except (OSError,ValueError): saved={}
    current=json.loads(ctl('activewindow','-j'))
    if saved.get('enabled') and saved.get('instance')==instance:
        target=next((w for w in json.loads(ctl('clients','-j')) if w['address']==saved.get('address')),None)
        if target:
            commands=['dispatch focuswindow address:'+target['address'], 'dispatch fullscreen 0 unset', 'dispatch fullscreen 1 unset']
            mode=saved.get('fullscreen',0)
            if mode in (1,2): commands.append('dispatch fullscreen '+('1' if mode==1 else '0')+' set')
            if current.get('address') and current['address']!=target['address']:
                commands.append('dispatch focuswindow address:'+current['address'])
            batch(commands)
        payload={'enabled':False,'instance':instance}
    else:
        if not current.get('address'): raise SystemExit(0)
        payload={'enabled':True,'instance':instance,'address':current['address'],'fullscreen':current.get('fullscreen',0)}
        batch(['dispatch fullscreen 0 set'])
        subprocess.run(['bash',str(Path.home()/'.config/hypr/scripts/qs_manager.sh'),'close'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    temporary=path.with_suffix('.tmp')
    temporary.write_text(json.dumps(payload))
    temporary.replace(path)
