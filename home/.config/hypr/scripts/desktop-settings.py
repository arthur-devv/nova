#!/usr/bin/env python3
"""Scoped desktop settings. No action runs without an explicit command."""
import array, fcntl, json, math, os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from aurora_theme import sync as sync_theme, refresh_osd
BASE = Path.home()/'.config/hypr'
SCRIPTS = BASE/'scripts'
PREFS = BASE/'desktop-menu.json'

def run(args, timeout=8):
    return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=timeout).strip()

def read(path, default):
    try: return json.loads(path.read_text())
    except (OSError, ValueError): return default

def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'w') as f: f.write(data)
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)

def idle_values(text):
    values = {'lock':0,'sleep':0,'screen':0}
    for block in re.findall(r'listener\s*\{([^{}]*)\}',text):
        t=re.search(r'^\s*timeout\s*=\s*(\d+)',block,re.M)
        a=re.search(r'^\s*on-timeout\s*=\s*(.+)',block,re.M)
        if t and a:
            for key,cmd in [('lock','loginctl lock-session'),('sleep','systemctl suspend'),('screen','hyprctl dispatch dpms off')]:
                if a[1].strip()==cmd: values[key]=int(t[1])//60
    return values

def update_idle(lock,sleep):
    if lock not in [0,5,15,30,60,120] or sleep not in [0,15,30,60,120]: raise ValueError('Unsupported idle time')
    path=BASE/'hypridle.conf';old=path.read_text()
    def remove(m):
        return '' if re.search(r'^\s*on-timeout\s*=\s*(?:loginctl lock-session|systemctl suspend)\s*$',m[0],re.M) else m[0]
    new=re.sub(r'listener\s*\{[^{}]*\}\s*',remove,old)
    for mins,cmd in [(lock,'loginctl lock-session'),(sleep,'systemctl suspend')]:
        if mins: new+='\nlistener {\n    timeout = '+str(mins*60)+'\n    on-timeout = '+cmd+'\n}\n'
    backup=BASE/('hypridle.conf.before-menu-'+str(time.time_ns()))
    shutil.copy2(path,backup);save(path,new)
    subprocess.run(['pkill','-x','hypridle'],check=False)
    run(['hyprctl','dispatch','exec','hypridle'])
    return {'message':'Automatic lock and sleep settings saved', 'idle':idle_values(new)}

def calendar_info():
    sys.path.insert(0,str(SCRIPTS/'quickshell/calendar'))
    import google_calendar as g
    available=g.calendars();selection=g.read(g.SELECTION,{'all':True})
    cached=read(Path.home()/'.cache/quickshell/calendar/events.json',{})
    return {'account': next((c['id'] for c in available if c.get('primary')), 'Google Calendar'),
            'calendars':[{'id':c['id'],'name':c.get('summaryOverride',c.get('summary','Calendar')),'selected':bool(selection.get('all') or c['id'] in selection.get('ids',[]))} for c in available],
            'lastSuccess':cached.get('last_success',''),'message':'Connected to Google Calendar'}


def linked_brightness(level=None):
    lock_path=Path.home()/'.cache/quickshell/brightness.lock'
    lock_path.parent.mkdir(parents=True,exist_ok=True)
    with lock_path.open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        return _linked_brightness(level)

def _brightness_buses(monitors):
    detected=run(['ddcutil','detect','--terse'],timeout=12)
    buses={}
    for block in re.split(r'Display \d+',detected):
        bus=re.search(r'I2C bus:\s*/dev/i2c-(\d+)',block)
        identity=re.search(r'Monitor:\s*(.+)',block)
        if bus and identity:
            for m in monitors:
                if m.get('serial') and identity[1].strip().endswith(':'+m['serial']):buses[m['serial']]=int(bus[1])
    return buses


def _linked_brightness(level=None):
    monitors=json.loads(run(['hyprctl','monitors','-j']))
    if level is not None and not 0<=level<=100:raise ValueError('Brightness must be between 0 and 100 percent')
    # Only reuse DDC routes for the same connectors and physical displays.
    # A full read also refreshes the maximum (not all panels use 0..100).
    cache = Path(os.environ.get('XDG_RUNTIME_DIR') or Path.home()/'.cache/quickshell') / 'nova-brightness.json'
    topology = [[m['name'], m.get('serial'), m.get('model')] for m in monitors]
    saved = read(cache, {})
    if not isinstance(saved, dict):
        saved = {}
    warm = (saved.get('topology') == topology and isinstance(saved.get('detected'), (int, float))
            and 0 <= time.time() - saved['detected'] < 300
            and isinstance(saved.get('buses'), dict) and isinstance(saved.get('maxima'), dict)
            and all(type(saved['buses'].get(m.get('serial'))) is int
                    and type(saved['maxima'].get(m.get('serial'))) is int
                    and saved['maxima'][m['serial']] > 0 for m in monitors))
    if warm:
        buses = saved['buses']
    else:
        buses = _brightness_buses(monitors)
    def change(m):
        name=m['name'];serial=m.get('serial','')
        try:
            if not serial or serial not in buses:raise ValueError('No monitor identity')
            selector=['ddcutil','--bus',str(buses[serial])]
            def command(args):
                if warm:
                    try:
                        return run(selector + ['--skip-ddc-checks'] + args, timeout=12)
                    except subprocess.CalledProcessError:
                        # Older ddcutil versions may not support the fast path.
                        pass
                return run(selector + args, timeout=12)

            if warm and level is not None:
                maximum = saved['maxima'][serial]
            else:
                value = command(['getvcp', '10', '--terse'])
                match = re.search(r'VCP 10 C (\d+) (\d+)', value)
                if not match or int(match[2]) <= 0:
                    raise ValueError('Brightness unavailable')
                current, maximum = map(int, match.groups())
            if level is not None:
                target = round(maximum * level / 100)
                # setvcp verifies the value itself. Avoid a second readback.
                command(['--verify', 'setvcp', '10', str(target)])
                current = target
            return {'name':name,'serial':serial,'level':round(current/maximum*100),'value':current,'maximum':maximum,'available':True}
        except Exception:return {'name':name,'serial':serial,'available':False}
    with ThreadPoolExecutor(max_workers=3) as pool:results=list(pool.map(change,monitors))
    available=[m for m in results if m['available']]
    failed=[m['name'] for m in results if not m['available']]
    if failed:
        cache.unlink(missing_ok=True)
    elif available:
        save(cache, json.dumps({'topology': topology, 'buses': buses,
                                'detected': saved['detected'] if warm else time.time(),
                                'maxima': {m['serial']: m['maximum'] for m in available}}))
    return {'brightness':available[0]['level'] if available else 0,'maximum':100,'brightnessMonitors':results,'mixed':len({m['level'] for m in available})>1,'message':('Brightness updated on all '+str(len(results))+' monitors' if level is not None else str(len(available))+' monitors connected') if not failed else 'Brightness unavailable on '+', '.join(failed),'error':('Brightness unavailable on '+', '.join(failed)) if failed else ''}

def main(args):
    cmd=args[0] if args else 'state'
    if cmd=='about':
        version_path=BASE/'VERSION'
        version=version_path.read_text().strip() if version_path.is_file() else 'Not yet versioned'
        changelog=BASE/'CHANGELOG.md'
        notes=changelog.read_text()[:12000] if changelog.is_file() else 'No release notes have been recorded yet.'
        distro='Linux'
        for line in Path('/etc/os-release').read_text().splitlines():
            if line.startswith('PRETTY_NAME='): distro=line.split('=',1)[1].strip('"')
        try: hypr=json.loads(run(['hyprctl','version','-j'])).get('version','Unknown')
        except Exception: hypr='Unavailable'
        metadata=read(BASE/'RELEASE.json',{})
        return {'name':metadata.get('name','Nova Desktop'),'version':version,'date':metadata.get('date',''),'system':distro,'hyprland':hypr,'path':str(BASE),'notes':metadata.get('notes',notes)}
    if cmd=='state':
        return {'idle':idle_values((BASE/'hypridle.conf').read_text()),'preferences':read(PREFS,{'reducedMotion':False,'highContrast':False})}
    if cmd=='idle': return update_idle(int(args[1]),int(args[2]))
    if cmd=='preferences':
        changes=json.loads(args[1]);data=read(PREFS,{'reducedMotion':False,'highContrast':False,'dockEnabled':True,'dockAutoHide':True});previous=dict(data);data.update({k:bool(changes[k]) for k in ['reducedMotion','highContrast','dockEnabled','dockAutoHide'] if k in changes})
        try:save(PREFS,json.dumps(data));sync_theme(BASE);refresh_osd(BASE)
        except Exception:
            save(PREFS,json.dumps(previous));sync_theme(BASE);refresh_osd(BASE);raise
        return {'message':'Appearance updated','preferences':data}
    if cmd=='power':
        action=args[1]
        if action=='lock': run(['loginctl','lock-session'])
        elif action in ['suspend','reboot','poweroff']: run(['systemctl',action])
        else: raise ValueError('Unknown power action')
        return {'message':'Action requested'}
    if cmd=='calendar': return calendar_info()
    if cmd=='calendar-save':
        ids=json.loads(args[1]);assert isinstance(ids,list) and all(isinstance(i,str) for i in ids)
        sys.path.insert(0,str(SCRIPTS/'quickshell/calendar'));import google_calendar as g
        g.save(g.SELECTION,{'all':False,'ids':ids});g.save(g.SNAPSHOT,{})
        return {'message':'Calendar selection saved. Choose Refresh events to sync.'}
    if cmd=='calendar-sync':
        data=json.loads(run(['python3',str(SCRIPTS/'quickshell/calendar/gcal.py'),'--json','--force'],timeout=90))
        if data.get('errors'): return {'error':' '.join(data['errors']),'lastSuccess':data.get('last_success','')}
        return {'message':str(len(data.get('events',[])))+' events refreshed','lastSuccess':data.get('last_success','')}
    if cmd=='displays':
        monitors=json.loads(run(['hyprctl','monitors','-j']))
        return {'monitors':[{'name':m['name'],'model':m.get('model',m['name']),'serial':m.get('serial',''),'width':m['width'],'height':m['height'],'rate':round(m['refreshRate']),'scale':m['scale'],'x':m['x'],'y':m['y']} for m in monitors]}
    if cmd=='brightness-all':return linked_brightness(int(args[1]) if len(args)>1 else None)
    if cmd=='brightness':
        serial=args[1]
        monitors=json.loads(run(['hyprctl','monitors','-j']))
        if not serial or not any(m.get('serial')==serial for m in monitors): raise ValueError('Display is no longer connected')
        if len(args)>2:
            level=int(args[2]);assert 0<=level<=100
            return linked_brightness(level)
        value=run(['ddcutil','--sn',serial,'getvcp','10','--terse'],timeout=12)
        match=re.search(r'VCP 10 C (\d+) (\d+)',value)
        if not match: raise ValueError('Brightness control is unavailable for this display')
        return {'brightness':int(match[1]),'maximum':int(match[2]),'serial':serial,'message':'Brightness updated' if len(args)>2 else 'Brightness control available'}
    if cmd=='level':
        # Only run while the microphone page is open; audio stays in memory.
        p=subprocess.Popen(['parec','--raw','--format=s16le','--rate=16000','--channels=1','--latency-msec=30'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
        try: data,_=p.communicate(timeout=.18)
        except subprocess.TimeoutExpired:
            p.terminate();data,_=p.communicate(timeout=2)
        samples=array.array('h',data[:len(data)//2*2])
        return {'level':min(1, math.sqrt(sum(x*x for x in samples)/len(samples))/32768*4) if samples else 0,'available':bool(samples)}
    raise ValueError('Unknown action')

if __name__=='__main__':
    try: print(json.dumps(main(sys.argv[1:])))
    except Exception as exc:
        msg=str(exc) if isinstance(exc,ValueError) or exc.__class__.__name__=='CalendarError' else 'Could not complete this action. Check the device or connection and try again.'
        print(json.dumps({'error':msg}));sys.exit(1)
