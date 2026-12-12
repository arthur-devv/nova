import json,os,subprocess,tempfile,math,re
from pathlib import Path
ROOT=Path(os.environ.get('AURORA_CONFIG_ROOT',str(Path.home()/'.config/hypr')))
STATE=Path(os.environ.get('AURORA_STATE_ROOT',str(Path.home()/'.local/state/aurora')))
def read(path,default=None):
 try:return json.loads(Path(path).read_text())
 except (OSError,ValueError):return default

def write(path,value):
 path=Path(path);path.parent.mkdir(parents=True,exist_ok=True);fd,name=tempfile.mkstemp(dir=path.parent)
 try:
  with os.fdopen(fd,'w') as f:json.dump(value,f,indent=2);f.write('\n')
  if path.exists():os.chmod(name,path.stat().st_mode&0o777)
  os.replace(name,path)
 finally:
  if os.path.exists(name):os.unlink(name)
def run(*args,**kw):return subprocess.check_output(list(args),text=True,timeout=kw.pop('timeout',8),**kw).strip()
def hypr(*args):return run('hyprctl',*args)
def monitors():return json.loads(hypr('monitors','-j'))
def name(value):
 value=str(value).strip()
 if not value or len(value)>40 or any(ord(c)<32 for c in value):raise ValueError('Choose a name of up to 40 characters')
 return value
def number(value,low,high):
 n=float(value)
 if not math.isfinite(n) or not low<=n<=high:raise ValueError('Value outside the supported range')
 return n
def finish(main):
 import sys
 try:print(json.dumps(main(sys.argv[1:])))
 except (ValueError,KeyError,TypeError,OSError,subprocess.SubprocessError) as e:
  message=str(e) if isinstance(e,ValueError) else 'Could not complete this action. Refresh and try again.'
  print(json.dumps({'error':message}));sys.exit(1)
