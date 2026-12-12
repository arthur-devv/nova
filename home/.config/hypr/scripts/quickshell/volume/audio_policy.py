#!/usr/bin/env python3
"""Remember explicitly chosen audio outputs and reconcile reconnect events."""
import fcntl,json,os,subprocess,sys,tempfile
from pathlib import Path
from get_audio_state import get_data
ROOT=Path(os.environ.get('AURORA_CONFIG_ROOT',str(Path.home()/'.config/hypr')))
CACHE=Path(os.environ.get('AURORA_CACHE_ROOT',str(Path.home()/'.cache/quickshell')))
PREF=ROOT/'aurora-audio.json'
STATE=CACHE/'audio-policy.json'
try:BOOT=Path('/proc/sys/kernel/random/boot_id').read_text().strip()
except OSError:BOOT='unknown'
def read(path,default):
    try:return json.loads(path.read_text())
    except (ValueError,OSError):return default

def write(path,value):
    path.parent.mkdir(parents=True,exist_ok=True)
    fd,name=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'w') as f:json.dump(value,f)
        os.replace(name,path)
    finally:
        if os.path.exists(name):os.unlink(name)

def target_for(prefs,previous,outputs):
    """Switch on connection changes; leave subsequent manual choices alone."""
    names={o['name'] for o in outputs};preferred=prefs.get('preferredOutput','');fallback=prefs.get('fallbackOutput','')
    if not prefs.get('automatic') or not preferred:return ''
    before=set(previous.get('outputs',[]))
    if preferred in names and (not previous or preferred not in before):return preferred
    if preferred in before and preferred not in names and previous.get('default')==preferred and fallback in names:return fallback
    return ''

def main(args):
    action=args[0] if args else 'state';prefs={'preferredOutput':'','preferredDescription':'','fallbackOutput':'','fallbackDescription':'','automatic':False,**read(PREF,{})}
    data=get_data()
    if data.get('error'):
        write(STATE,{'boot':BOOT,'outputs':[],'default':''})
        return dict(data,preferences=prefs)
    outputs=data['outputs']
    if action in ['prefer','fallback']:
        name=args[1];device=next((o for o in outputs if o['name']==name),None)
        if not device:raise ValueError('That output is no longer connected. Refresh and try again.')
        key='preferred' if action=='prefer' else 'fallback';prefs[key+'Output']=name;prefs[key+'Description']=device['description'];write(PREF,prefs)
    elif action=='automatic':
        if args[1] not in ['on','off']:raise ValueError('Choose on or off')
        prefs['automatic']=args[1]=='on';write(PREF,prefs)
    elif action=='forget':
        prefs.update(preferredOutput='',preferredDescription='',fallbackOutput='',fallbackDescription='',automatic=False);write(PREF,prefs)
    elif action!='state':raise ValueError('Unknown audio preference')
    previous=read(STATE,{})
    if previous.get('boot')!=BOOT:previous={}
    target=target_for(prefs,previous,outputs) if action=='state' else ''
    if target:
        subprocess.run(['pactl','set-default-sink',target],check=True,capture_output=True,timeout=4)
        for o in outputs:o['is_default']=o['name']==target
        data['routingMessage']='Reconnected '+next(o['description'] for o in outputs if o['name']==target)
    write(STATE,{'boot':BOOT,'outputs':[o['name'] for o in outputs],'default':next((o['name'] for o in outputs if o['is_default']),'')})
    return dict(data,preferences=prefs)

if __name__=='__main__':
    try:
        CACHE.mkdir(parents=True,exist_ok=True)
        with (CACHE/'audio-policy.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX)
            print(json.dumps(main(sys.argv[1:])))
    except Exception:
        print(json.dumps({'error':'Could not apply the sound preference. Check the connection and try again.'}));sys.exit(1)
