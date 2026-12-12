#!/usr/bin/env python3
import time,uuid,sys,fcntl
from aurora18lib import *
FILE=ROOT/'aurora-display-profiles.json';PENDING=STATE/'display-preview.json'
def compact(m):return {'name':m['name'],'serial':m.get('serial',''),'description':m.get('description',m['name']),'width':m['width'],'height':m['height'],'rate':round(m.get('refreshRate',m.get('rate',60)),3),'scale':m['scale'],'x':m['x'],'y':m['y'],'transform':m.get('transform',0),'modes':m.get('availableModes',[])}
def size(m):
 w,h=m['width'],m['height']
 if m.get('transform',0)%2:w,h=h,w
 return w/m['scale'],h/m['scale']
def match(saved,connected):return next((m for m in connected if saved.get('serial') and saved['serial']==m.get('serial')),None) or next((m for m in connected if m['name']==saved.get('name')),None)
def plan(rows,connected=None):
 connected=connected if connected is not None else monitors();result=[];used=set()
 if not connected:raise ValueError('No connected displays')
 if not isinstance(rows,list) or not rows:raise ValueError('Choose a display arrangement')
 for saved in rows:
  actual=match(saved,connected)
  if not actual:continue
  if actual['name'] in used:raise ValueError('Each display must appear once')
  used.add(actual['name']);m=compact(actual)
  for key,low,high in [('width',320,10000),('height',240,10000),('rate',20,1000),('scale',.5,4),('x',-20000,20000),('y',-20000,20000),('transform',0,3)]:
   if key in saved:m[key]=number(saved[key],low,high)
   if key in ['width','height','x','y','transform']:m[key]=int(m[key])
  supported=[]
  for mode in actual.get('availableModes',[]):
   found=re.match(r'(\d+)x(\d+)@([\d.]+)',mode)
   if found:supported.append(tuple(map(float,found.groups())))
  if supported and not any(w==m['width'] and h==m['height'] and abs(rate-m['rate'])<.05 for w,h,rate in supported):raise ValueError('Choose a supported resolution and refresh rate')
  w,h=size(m)
  if abs(w-round(w))>.02 or abs(h-round(h))>.02:raise ValueError('This scale does not fit the selected resolution. Choose another size.')
  result.append(m)
 # New or unlisted displays stay enabled, beside the saved arrangement.
 edge=max((m['x']+size(m)[0] for m in result),default=0)
 for actual in connected:
  if actual['name'] not in used:
   m=compact(actual);m['x']=round(edge);m['y']=0;result.append(m);edge+=size(m)[0]
 for i,m in enumerate(result):
  w,h=size(m)
  for n in result[i+1:]:
   nw,nh=size(n)
   if min(m['x']+w,n['x']+nw)-max(m['x'],n['x'])>1 and min(m['y']+h,n['y']+nh)-max(m['y'],n['y'])>1:raise ValueError('Displays overlap. Drag them beside one another before applying.')
 return result

def apply(rows):
 for m in rows:
  if any(c in m['name'] for c in ',\n\r'):raise ValueError('Invalid display name')
  rule=f"{m['name']},{m['width']}x{m['height']}@{m['rate']},{m['x']}x{m['y']},{m['scale']},transform,{m.get('transform',0)}"
  if hypr('keyword','monitor',rule)!='ok':raise ValueError('Display configuration was rejected')
def rollback(token):
 p=read(PENDING,{})
 if p.get('token')!=token:return {'message':'Display preview already finished'}
 connected=monitors();restored=[dict(m,name=match(m,connected)['name']) for m in p['before'] if match(m,connected)]
 apply(restored);PENDING.unlink(missing_ok=True);return {'message':'Previous display arrangement restored'}
def commit(rows):
 s=read(ROOT/'settings.json',{});s['monitors']=[{'name':m['name'],'description':m['description'],'resW':m['width'],'resH':m['height'],'rate':m['rate'],'scale':m['scale'],'x':m['x'],'y':m['y'],'transform':m.get('transform',0)} for m in rows];write(ROOT/'settings.json',s)
def state():
 p=read(PENDING,{});return {'monitors':[compact(m) for m in monitors()],'profiles':[{'name':k,'monitors':v} for k,v in read(FILE,{}).items()],'pending':p.get('token',''),'secondsRemaining':max(0,int(p.get('deadline',0)-time.time()))}
def main(args):
 action=args[0]
 if action=='state':return state()
 if action=='preview':
  if read(PENDING,{}):raise ValueError('Keep or revert the current display preview first')
  rows=plan(json.loads(args[1]));before=[compact(m) for m in monitors()];token=uuid.uuid4().hex
  write(PENDING,{'token':token,'before':before,'after':rows,'deadline':time.time()+20})
  try:apply(rows)
  except Exception:rollback(token);raise
  subprocess.Popen([sys.executable,str(Path(__file__).resolve()),'guard',token],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
  return {'message':'Preview active · keep the arrangement within 20 seconds','pending':token,'secondsRemaining':20}
 if action=='keep':
  p=read(PENDING,{})
  if p.get('token')!=args[1] or time.time()>p['deadline']:raise ValueError('This preview expired. Refresh and try again.')
  rows=plan(p['after']);apply(rows);commit(rows);PENDING.unlink(missing_ok=True);return {'message':'Display arrangement saved',**state()}
 if action=='guard':return rollback(args[1])
 if action=='revert':return {**rollback(args[1]),**state()}
 saved=read(FILE,{});profile=name(args[1])
 if action=='save-profile':saved[profile]=plan(json.loads(args[2]));write(FILE,saved);return {'message':'Display profile saved',**state()}
 if action=='load-profile':return {'draft':plan(saved[profile]),'message':'Profile loaded into preview; apply when ready'}
 if action=='delete-profile':saved.pop(profile,None);write(FILE,saved);return {'message':'Display profile deleted',**state()}
 raise ValueError('Unknown display action')
if __name__=='__main__':
 if len(sys.argv)>1 and sys.argv[1]=='guard':time.sleep(20)
 STATE.mkdir(parents=True,exist_ok=True)
 with (STATE/'displays.lock').open('a') as lock:fcntl.flock(lock,fcntl.LOCK_EX);finish(main)
