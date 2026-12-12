#!/usr/bin/env python3
"""Named application/workspace layouts, with physical display identity fallback."""
import json,os,re,subprocess,sys,tempfile,time
from pathlib import Path
ROOT=Path(os.environ.get('AURORA_CONFIG_ROOT',str(Path.home()/'.config/hypr')));FILE=ROOT/'aurora-layouts.json'
def hypr(*args):return subprocess.check_output(['hyprctl',*args],text=True,timeout=5)
def read():
 try:return json.loads(FILE.read_text())
 except (OSError,ValueError):return {}
def write(value):
 fd,name=tempfile.mkstemp(dir=ROOT)
 with os.fdopen(fd,'w') as f:json.dump(value,f,indent=2)
 os.replace(name,FILE)
def normal(value):return re.sub('[^a-z0-9]','',value.lower())
def applications():
 import gi
 from gi.repository import Gio
 result=[]
 for app in Gio.AppInfo.get_all():
  if not app.should_show():continue
  ident=app.get_id() or ''
  klass=app.get_startup_wm_class() if hasattr(app,'get_startup_wm_class') else ''
  result.append((normal(klass or ''),normal(ident.removesuffix('.desktop')),ident))
 return result
def app_id(klass,apps):
 key=normal(klass)
 exact=next((i for wm,stem,i in apps if key and key in [wm,stem]),'')
 if exact:return exact
 return next((i for wm,stem,i in apps if key and (stem.endswith(key) or key.endswith(stem))),'')
def bounds(m):
 scale=m.get('scale',1);res=m.get('reserved',[0,0,0,0]);w,h=m['width'],m['height']
 if m.get('transform',0)%2:w,h=h,w
 return [m['x']+res[0],m['y']+res[1],w/scale-res[0]-res[2],h/scale-res[1]-res[3]]
def choose_monitor(saved,monitors):
 if not monitors:raise ValueError('No connected monitors')
 return next((m for m in monitors if saved.get('serial') and m.get('serial')==saved['serial']),None) or next((m for m in monitors if m.get('name')==saved.get('name')),None) or next((m for m in monitors if m.get('focused')),monitors[0])
def geometry(saved,monitor):
 x,y,w,h=bounds(monitor);g=saved.get('geometry',[0,0,0.5,0.5]);ww=max(120,min(w,g[2]*w));hh=max(80,min(h,g[3]*h));xx=max(x,min(x+w-ww,x+g[0]*w));yy=max(y,min(y+h-hh,y+g[1]*h));return [round(xx),round(yy),round(ww),round(hh)]
def capture(selected=None):
 clients=json.loads(hypr('clients','-j'));monitors=json.loads(hypr('monitors','-j'));apps=applications();windows=[]
 for c in clients:
  if c['workspace']['id']<=0 or (selected is not None and c['address'] not in selected):continue
  m=next((m for m in monitors if m['id']==c['monitor']),None)
  if not m:continue
  x,y,w,h=bounds(m)
  windows.append({'class':c.get('class',''),'title':c.get('title','Window'),'appId':app_id(c.get('class',''),apps),'workspace':c['workspace']['id'],'monitor':{'serial':m.get('serial',''),'name':m['name']},'floating':c.get('floating',False),'geometry':[(c['at'][0]-x)/w,(c['at'][1]-y)/h,c['size'][0]/w,c['size'][1]/h],'address':c['address']})
 return windows
def restore(layout,reopen):
 monitors=json.loads(hypr('monitors','-j'));original=json.loads(hypr('activewindow','-j'));remaining=json.loads(hypr('clients','-j'));used=set();placed=0;missing=[];fallbacks=set();workspaces={}
 from gi.repository import Gio
 for saved in layout['windows']:
  candidates=[c for c in remaining if c['address'] not in used and c.get('class','').casefold()==saved['class'].casefold()]
  if not candidates and reopen and saved.get('appId'):
   app=Gio.DesktopAppInfo.new(saved['appId'])
   if app:
    app.launch([],None)
    until=time.monotonic()+8
    while time.monotonic()<until:
     remaining=json.loads(hypr('clients','-j'));candidates=[c for c in remaining if c['address'] not in used and c.get('class','').casefold()==saved['class'].casefold()]
     if candidates:break
     time.sleep(.2)
  if not candidates:missing.append(saved['class']);continue
  client=next((c for c in candidates if c.get('title')==saved['title']),candidates[0]);address=client['address'];used.add(address);m=choose_monitor(saved['monitor'],monitors)
  if saved['monitor'].get('serial') and m.get('serial')!=saved['monitor']['serial']:fallbacks.add(saved['monitor'].get('name','display'))
  workspace=str(int(saved['workspace']));workspaces.setdefault(workspace,m['name'])
  hypr('dispatch','movetoworkspacesilent',workspace+',address:'+address);hypr('dispatch','moveworkspacetomonitor',workspace,workspaces[workspace])
  if bool(client.get('floating'))!=bool(saved['floating']):hypr('dispatch','togglefloating','address:'+address)
  if saved['floating']:
   x,y,w,h=geometry(saved,m);hypr('dispatch','resizewindowpixel',f'exact {w} {h},address:{address}');hypr('dispatch','movewindowpixel',f'exact {x} {y},address:{address}')
  placed+=1
 if original.get('address'):hypr('dispatch','focuswindow','address:'+original['address'])
 message=f'Placed {placed} window'+('' if placed==1 else 's')
 if missing:message+=' · could not open '+', '.join(sorted(set(missing)))
 if fallbacks:message+=' · missing displays placed on a connected monitor'
 return {'message':message,'placed':placed,'missing':missing,'fallbacks':sorted(fallbacks)}
def main(args):
 action=args[0];layouts=read()
 if action=='state':return {'layouts':[dict(name=name,windows=d['windows']) for name,d in layouts.items()]}
 if action=='capture':return {'windows':capture()}
 name=args[1].strip()
 if not name or len(name)>40 or any(ord(c)<32 for c in name):raise ValueError('Choose a name of up to 40 characters')
 if action=='save':
  selected=json.loads(args[2]) if len(args)>2 else None;windows=capture(selected)
  if not windows:raise ValueError('Choose at least one open window')
  layouts[name]={'windows':windows};write(layouts);return {'message':'Layout saved','layouts':[dict(name=n,windows=d['windows']) for n,d in layouts.items()]}
 if action=='delete':layouts.pop(name,None);write(layouts);return {'message':'Layout deleted'}
 if action=='restore':return restore(layouts[name],len(args)>2 and args[2]=='reopen')
 raise ValueError('Unknown layout action')
if __name__=='__main__':
 try:print(json.dumps(main(sys.argv[1:])))
 except Exception:print(json.dumps({'error':'Could not update the layout. Check the selected windows and try again.'}));sys.exit(1)
