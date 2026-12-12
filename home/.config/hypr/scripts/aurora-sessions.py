#!/usr/bin/env python3
import importlib.util,json,datetime
from aurora18lib import *
spec=importlib.util.spec_from_file_location('layouts',Path(__file__).with_name('aurora-layouts.py'));layouts=importlib.util.module_from_spec(spec);spec.loader.exec_module(layouts)
FILE=ROOT/'aurora-layouts.json'
def outputs():
 try:return [{'name':s['name'],'label':s.get('description',s['name'])} for s in json.loads(run('pactl','-f','json','list','sinks'))]
 except (OSError,subprocess.SubprocessError):return []
def default_output():
 try:return run('pactl','get-default-sink')
 except (OSError,subprocess.SubprocessError):return ''
def all_sessions():return read(FILE,{})
def checked_windows(rows):
 if not isinstance(rows,list) or not 1<=len(rows)<=80:raise ValueError('Choose between 1 and 80 applications')
 clean=[]
 for w in rows:
  if w.get('enabled',True) is False:continue
  workspace=int(number(w['workspace'],1,999));geometry=[number(v,-20,20) for v in w.get('geometry',[.15,.15,.5,.5])]
  if len(geometry)!=4 or not all(v>0 for v in geometry[2:]):raise ValueError('Invalid window size')
  app=str(w.get('appId',''));klass=str(w.get('class',''))
  if len(klass)>200 or len(app)>200 or any(ord(c)<32 for c in klass+app):raise ValueError('Invalid application')
  if app and not re.fullmatch(r'[\w.+@-]+\.desktop',app):raise ValueError('Invalid desktop application')
  monitor=w.get('monitor',{})
  clean.append({'class':klass,'title':str(w.get('title','Window'))[:400],'appId':app,'workspace':workspace,'monitor':{k:str(monitor.get(k,''))[:150] for k in ['name','serial']},'floating':bool(w.get('floating',False)),'geometry':geometry})
 if not clean:raise ValueError('Choose at least one application')
 return clean

def preview(session):
 connected=monitors();current=json.loads(hypr('clients','-j'));result=[]
 from gi.repository import Gio
 for w in session['windows']:
  m=layouts.choose_monitor(w['monitor'],connected);running=any(c.get('class','').casefold()==w['class'].casefold() for c in current)
  can_open=bool(w.get('appId') and Gio.DesktopAppInfo.new(w['appId']))
  result.append(dict(w,targetMonitor=m['name'],monitorMissing=bool(w['monitor'].get('serial') and m.get('serial')!=w['monitor']['serial']),status='Already open' if running else 'Will open' if can_open else 'Open this app manually'))
 sound=session.get('soundOutput','');return {'preview':result,'soundAvailable':not sound or any(s['name']==sound for s in outputs()),'soundOutput':sound}
def state():return {'sessions':[dict(v,name=k) for k,v in all_sessions().items()], 'monitors':[{'name':m['name'],'serial':m.get('serial',''),'label':m.get('description',m['name'])} for m in monitors()],'outputs':outputs(),'soundOutput':default_output()}
def main(args):
 action=args[0];saved=all_sessions()
 if action=='state':return state()
 if action=='capture':return {'windows':layouts.capture(),'workspaceNames':read(ROOT/'aurora-control.json',{}).get('workspaceNames',{}),'soundOutput':default_output(),**state()}
 session_name=name(args[1])
 if action=='save':
  data=json.loads(args[2]);windows=checked_windows(data['windows']);names={str(int(number(k,1,999))):str(v)[:24] for k,v in data.get('workspaceNames',{}).items()};sound=str(data.get('soundOutput',''))[:240]
  if session_name in saved and data.get('originalName','')!=session_name:raise ValueError('A session already has this name. Edit it or choose another name.')
  saved[session_name]={'windows':windows,'workspaceNames':names,'soundOutput':sound,'updatedAt':datetime.datetime.now(datetime.timezone.utc).isoformat()};old=data.get('originalName','')
  if old and old!=session_name:saved.pop(old,None)
  write(FILE,saved);return {'message':'Workspace session saved',**state()}
 if action=='delete':saved.pop(session_name,None);write(FILE,saved);return {'message':'Session deleted',**state()}
 if action=='preview':return preview(saved[session_name])
 if action=='restore':
  chosen=saved[session_name];restoring=dict(chosen,windows=[dict(w,floating=True) for w in chosen['windows']]) if len(args)>3 and args[3]=='exact' else chosen;result=layouts.restore(restoring,len(args)<3 or args[2]=='reopen');control=read(ROOT/'aurora-control.json',{});names=control.get('workspaceNames',{});names.update(chosen.get('workspaceNames',{}));control['workspaceNames']=names;write(ROOT/'aurora-control.json',control)
  output=chosen.get('soundOutput','')
  if output:
   if any(s['name']==output for s in outputs()):
    run('pactl','set-default-sink',output)
    for stream in json.loads(run('pactl','-f','json','list','sink-inputs')):run('pactl','move-sink-input',str(stream['index']),output)
   else:result['message']+=' · saved sound output is disconnected; current output kept'
  return result
 raise ValueError('Unknown session action')
if __name__=='__main__':finish(main)
