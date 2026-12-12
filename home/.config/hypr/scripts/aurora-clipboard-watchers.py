#!/usr/bin/env python3
"""Reconcile only Aurora's two clipboard collectors after installation or recovery."""
import os,signal,subprocess,hashlib
from pathlib import Path
ROOT=Path.home()/'.config/hypr'
def same_session(path):
    """Never reconcile another Wayland session's collectors or watchers."""
    try:
        env = dict(row.split(b'=', 1) for row in (path/'environ').read_bytes().split(b'\0') if b'=' in row)
        runtime = os.environ.get('XDG_RUNTIME_DIR', '/run/user/'+str(os.getuid()))
        display = os.environ.get('WAYLAND_DISPLAY', 'wayland-0')
        theirs_runtime = os.fsdecode(env.get(b'XDG_RUNTIME_DIR', b''))
        theirs_display = os.fsdecode(env.get(b'WAYLAND_DISPLAY', b''))
        if not theirs_runtime or not theirs_display:
            return False
        ours_socket = (Path(runtime)/display).resolve()
        theirs_socket = (Path(theirs_runtime)/theirs_display).resolve()
        if ours_socket != theirs_socket:
            return False
        ours_signature = os.environ.get('HYPRLAND_INSTANCE_SIGNATURE', '')
        theirs_signature = os.fsdecode(env.get(b'HYPRLAND_INSTANCE_SIGNATURE', b''))
        return not (ours_signature and theirs_signature and ours_signature != theirs_signature)
    except (OSError, ValueError):
        return False

def settings_watcher(stop=False):
 script=ROOT/'scripts/settings_watcher.sh'
 # Settings are now watched by nova-settings-watch.service; nothing to manage.
 if not script.exists():return
 state=Path.home()/'.local/state/aurora/settings-watcher-hash'
 digest=hashlib.sha256(script.read_bytes()).hexdigest()
 processes={}
 for path in Path('/proc').iterdir():
  if not path.name.isdigit():continue
  try:
   if path.stat().st_uid!=os.getuid() or not same_session(path):continue
   cmd=(path/'cmdline').read_bytes().decode().rstrip('\0').split('\0')
   parent=int(next(line.split()[1] for line in (path/'status').read_text().splitlines() if line.startswith('PPid:')))
   processes[int(path.name)]=(cmd,parent)
  except (OSError,ValueError,UnicodeError,StopIteration):continue
 targets={pid for pid,(cmd,parent) in processes.items() if cmd in [['bash',str(script)],['/usr/bin/bash',str(script)]]}
 # A saved digest survives logout and reboot; it is not proof of a live watcher.
 # The pipeline's read-loop subshell shares argv with its parent, so count roots.
 roots={pid for pid in targets if processes[pid][1] not in targets}
 if not stop and len(roots)==1 and state.exists() and state.read_text()==digest:return
 changed=True
 while changed:
  more={pid for pid,(cmd,parent) in processes.items() if parent in targets};changed=bool(more-targets);targets|=more
 for pid in targets:
  try:os.kill(pid,signal.SIGTERM)
  except ProcessLookupError:pass
 if stop:
  state.unlink(missing_ok=True);return
 subprocess.Popen(['bash',str(script)],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
 state.parent.mkdir(parents=True,exist_ok=True);state.write_text(digest)
def reconcile():
 settings_watcher()
 backend=ROOT/'scripts/aurora-clipboard.py'
 commands=[['wl-paste','--type',kind,'--watch',*(['python3',str(backend),'store'] if backend.exists() else ['cliphist','store'])] for kind in ['text','image']]
 allowed=[['wl-paste','--type',kind,'--watch',*collector] for kind in ['text','image'] for collector in [['cliphist','store'],['python3',str(backend),'store']]]
 present=set()
 for path in Path('/proc').iterdir():
  if not path.name.isdigit():continue
  try:
   if path.stat().st_uid!=os.getuid() or not same_session(path):continue
   cmd=(path/'cmdline').read_bytes().decode().rstrip('\0').split('\0')
   if cmd not in allowed:continue
   index=commands.index(cmd) if cmd in commands else -1
   if index>=0 and index not in present:present.add(index)
   else:os.kill(int(path.name),signal.SIGTERM)
  except (OSError,ValueError,UnicodeError):continue
 for i,command in enumerate(commands):
  if i not in present:subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
if __name__=='__main__':reconcile()
