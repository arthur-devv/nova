#!/usr/bin/env python3
"""Private clipboard pins and history controls; no clipboard content in logs."""
import fcntl,hashlib,json,os,subprocess,sys,tempfile,time
from pathlib import Path
ROOT=Path(os.environ.get('AURORA_CLIPBOARD_ROOT',str(Path.home()/'.local/state/aurora-clipboard')))
CACHE=ROOT/'previews';PINS=ROOT/'pins.json';PAUSED=ROOT/'paused';TIMES=ROOT/'times.json'
def init():
 ROOT.mkdir(parents=True,exist_ok=True,mode=0o700);ROOT.chmod(0o700);CACHE.mkdir(exist_ok=True,mode=0o700)
def read_pins():
 try:return json.loads(PINS.read_text())
 except (OSError,ValueError):return []
def write_pins(data):write_json(PINS,data)
def write_json(path,data):
 fd,name=tempfile.mkstemp(dir=ROOT)
 with os.fdopen(fd,'w') as f:json.dump(data,f)
 os.chmod(name,0o600);os.replace(name,path)
# Copy times are ours to keep: cliphist stores no timestamps, so entries recorded
# before this existed simply have none and the UI groups them under "Earlier".
def read_times():
 try:
  data=json.loads(TIMES.read_text())
  return data if isinstance(data,dict) else {}
 except (OSError,ValueError):return {}
def command(*args,input=None):
 if args[0]=='cliphist' and os.environ.get('AURORA_CLIPHIST_DB'):args=(args[0],'-db-path',os.environ['AURORA_CLIPHIST_DB'],*args[1:])
 return subprocess.run(args,input=input,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL if args[0]=='wl-copy' else subprocess.PIPE,check=True,timeout=8).stdout
def rows():
 try:return [line.split('\t',1) for line in command('cliphist','list').decode('utf-8','replace').splitlines() if '\t' in line]
 except subprocess.CalledProcessError as e:
  if b'please store something first' in e.stderr:return []
  raise
def image_type(data):
 if data.startswith(b'\x89PNG'):return 'image/png'
 if data.startswith(b'\xff\xd8\xff'):return 'image/jpeg'
 if data.startswith((b'GIF87a',b'GIF89a')):return 'image/gif'
 if data.startswith(b'RIFF') and data[8:12]==b'WEBP':return 'image/webp'
 return 'text/plain;charset=utf-8'
def resolve(key):
 if key.startswith('p:'):
  pin=next((p for p in read_pins() if p['hash']==key[2:]),None)
  if not pin:raise ValueError('This pinned item no longer exists')
  return (ROOT/(pin['hash']+'.bin')).read_bytes()
 if key.startswith('c:') and key[2:].isdigit():return command('cliphist','decode',key[2:])
 raise ValueError('Invalid clipboard item')
def item(key,data,pinned=False,ts=None):
 mime=image_type(data);is_image=mime.startswith('image/');content=data.decode('utf-8','replace') if not is_image else ''
 preview=''
 if is_image:
  preview=CACHE/(hashlib.sha256(data).hexdigest()+'.image');
  if not preview.exists():preview.write_bytes(data);preview.chmod(0o600)
 return {'id':key,'type':'image' if is_image else 'text','content':content[:800],'image':str(preview),'pinned':pinned,'mime':mime,'ts':ts}
def list_items(query='',offset=0,limit=24):
 pins=read_pins();items=[];query=query.casefold();pinned_ids=set();times=read_times();history=rows()
 for pin in pins:
  try:
   data=(ROOT/(pin['hash']+'.bin')).read_bytes();entry=item('p:'+pin['hash'],data,True,pin.get('ts'))
   if not query or query in data.decode('utf-8','replace').casefold() or (entry['type']=='image' and query in 'image picture screenshot'):items.append(entry)
   pinned_ids.add((pin.get('originalId',''),pin['hash']))
  except OSError:continue
 matching=[]
 for ident,preview in history:
  if any(i==ident for i,h in pinned_ids):
   try:
    if (ident,hashlib.sha256(command('cliphist','decode',ident)).hexdigest()) in pinned_ids:continue
   except subprocess.SubprocessError:continue
  binary='[[ binary data' in preview
  if query and query not in preview.casefold():
   if binary:
    if query not in 'image picture screenshot':continue
   else:
    try:
     if query not in command('cliphist','decode',ident).decode('utf-8','replace').casefold():continue
    except subprocess.SubprocessError:continue
  matching.append((ident,preview,binary))
 total=len(items)+len(matching);combined=[('pin',e) for e in items]+[('clip',e) for e in matching];result=[]
 for kind,value in combined[offset:offset+limit]:
  if kind=='pin':result.append(value);continue
  ident,preview,binary=value
  try:result.append(item('c:'+ident,command('cliphist','decode',ident),False,times.get(ident)) if binary else {'id':'c:'+ident,'type':'text','content':preview,'image':'','pinned':False,'mime':'text/plain;charset=utf-8','ts':times.get(ident)})
  except subprocess.SubprocessError:continue
 # Old preview data expires; pin originals survive independently of history.
 for path in CACHE.iterdir():
  if time.time()-path.stat().st_mtime>7*86400:path.unlink(missing_ok=True)
 # Drop times for entries cliphist has already evicted, but only once they have
 # built up, so an ordinary listing stays read-only.
 live={ident for ident,_ in history}
 if len(times)>len(live)+50:
  try:write_json(TIMES,{k:v for k,v in times.items() if k in live})
  except OSError:pass
 return {'items':result,'total':total,'paused':PAUSED.exists()}
def main(args):
 action=args[0]
 if action=='store':
  data=sys.stdin.buffer.read()
  if data and not PAUSED.exists() and os.environ.get('CLIPBOARD_STATE')!='sensitive':
   with (ROOT/'mutation.lock').open('a') as lock:
    fcntl.flock(lock,fcntl.LOCK_EX)
    if not PAUSED.exists():
     command('cliphist','store',input=data)
     # cliphist assigns the id, so read it back: the newest row is this copy.
     try:
      current=rows()
      if current:
       times=read_times();times[current[0][0]]=time.time();write_json(TIMES,times)
     except (OSError,ValueError,subprocess.SubprocessError):pass
  return None
 if action=='list':return list_items(args[1] if len(args)>1 else '',int(args[2]) if len(args)>2 else 0)
 if action=='preview':
  data=resolve(args[1]);return item(args[1],data) | {'fullText':data.decode('utf-8','replace')[:1000000] if not image_type(data).startswith('image/') else ''}
 if action=='copy':
  data=resolve(args[1]);command('wl-copy','--type',image_type(data),input=data);return {'message':'Copied to clipboard'}
 with (ROOT/'mutation.lock').open('a') as lock:
  fcntl.flock(lock,fcntl.LOCK_EX)
  if action=='pause':PAUSED.touch(mode=0o600);return {'message':'Clipboard history paused','paused':True}
  if action=='resume':PAUSED.unlink(missing_ok=True);return {'message':'Clipboard history resumed','paused':False}
  if action=='pin':
   data=resolve(args[1]);digest=hashlib.sha256(data).hexdigest();pins=read_pins()
   if not any(p['hash']==digest for p in pins):
    origin=args[1][2:] if args[1].startswith('c:') else ''
    path=ROOT/(digest+'.bin');path.write_bytes(data);path.chmod(0o600)
    pins.insert(0,{'hash':digest,'originalId':origin,'ts':read_times().get(origin)});write_pins(pins)
   return {'message':'Clipboard item pinned'}
  if action in ['unpin','delete']:
   data=resolve(args[1]);digest=hashlib.sha256(data).hexdigest();pins=read_pins();write_pins([p for p in pins if p['hash']!=digest]);(ROOT/(digest+'.bin')).unlink(missing_ok=True)
   if action=='delete':
    for ident,preview in rows():
     if args[1]=='c:'+ident or any(p['hash']==digest and p.get('originalId')==ident for p in pins):
      if hashlib.sha256(command('cliphist','decode',ident)).hexdigest()==digest:command('cliphist','delete',input=(ident+'\t'+preview).encode())
   return {'message':'Clipboard item '+('deleted' if action=='delete' else 'unpinned')}
  if action=='clear':
   command('cliphist','wipe');write_pins([])
   for path in ROOT.glob('*.bin'):path.unlink()
   for path in CACHE.iterdir():path.unlink(missing_ok=True)
   command('wl-copy','--clear');return {'message':'Clipboard cleared'}
  raise ValueError('Unknown clipboard action')
if __name__=='__main__':
 try:
  init();result=main(sys.argv[1:])
  if result is not None:print(json.dumps(result))
 except Exception:
  if len(sys.argv)<2 or sys.argv[1]!='store':print(json.dumps({'error':'Could not update clipboard. Refresh and try again.'}))
  sys.exit(1)
