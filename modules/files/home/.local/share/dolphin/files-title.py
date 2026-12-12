#!/usr/bin/env python3
"""Set Files as the display name once per process, without polling."""
import ast,fcntl,json,os,re,socket,subprocess,time
from pathlib import Path
runtime=Path(os.environ.get('XDG_RUNTIME_DIR',f'/run/user/{os.getuid()}'))
lock=(runtime/'files-title.lock').open('w')
try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
except BlockingIOError:raise SystemExit(0)
sig=os.environ.get('HYPRLAND_INSTANCE_SIGNATURE','')
path=runtime/'hypr'/sig/'.socket2.sock'
if not sig or not path.exists():raise SystemExit(0)
named=set()
def run(args):return subprocess.check_output(args,text=True,stderr=subprocess.DEVNULL,timeout=3).strip()
def rename():
 try:clients=json.loads(run(['hyprctl','clients','-j']))
 except Exception:return
 for pid in {c['pid'] for c in clients if c.get('class')=='org.kde.dolphin'}-named:
  dest=f'org.kde.dolphin-{pid}'
  try:
   run(['gdbus','call','--session','--dest',dest,'--object-path','/MainApplication','--method','org.freedesktop.DBus.Properties.Set','org.qtproject.Qt.QGuiApplication','applicationDisplayName',"<'Files'>"])
   tree=run(['gdbus','introspect','--session','--dest',dest,'--object-path','/dolphin'])
   for name in re.findall(r'node (Dolphin_\d+)\s*\{',tree):
    base=['gdbus','call','--session','--dest',dest,'--object-path','/dolphin/'+name,'--method']
    reply=run(base+['org.freedesktop.DBus.Properties.Get','org.qtproject.Qt.QWidget','windowTitle'])
    match=re.fullmatch(r'\(<(.*)>,\)',reply)
    if match:
     title=ast.literal_eval(match[1])
     run(base+['org.qtproject.Qt.QWidget.setWindowTitle',title+' '])
     run(base+['org.qtproject.Qt.QWidget.setWindowTitle',title])
   named.add(pid)
  except Exception:continue
sock=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM);sock.connect(str(path));rename()
buffer=b''
while True:
 data=sock.recv(8192)
 if not data:break
 buffer+=data
 while b'\n' in buffer:
  line,buffer=buffer.split(b'\n',1)
  event,_,payload=line.decode(errors='replace').partition('>>')
  if event=='openwindow' and ',org.kde.dolphin,' in payload:
   for _ in range(5):
    time.sleep(0.2)
    rename()
