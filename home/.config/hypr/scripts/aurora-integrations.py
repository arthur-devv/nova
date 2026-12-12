#!/usr/bin/env python3
"""Tightly scoped external desktop integrations for release recovery."""
import json,hashlib,shutil,os,tempfile,re
from pathlib import Path
HOME=Path(os.environ.get('AURORA_INTEGRATIONS_HOME',str(Path.home())))
RELATIVE=['.local/bin/files','.local/bin/aurora-dolphin','.local/share/applications/org.kde.dolphin.desktop','.config/mimeapps.list','.local/share/dbus-1/services/org.kde.dolphin.FileManager1.service','.local/share/thumbnailers/aurora-audio-cover.thumbnailer','.local/share/thumbnailers/aurora-video.thumbnailer','.config/qt6ct/qt6ct.conf']+['.local/share/nautilus/scripts/'+n for n in ['Annotate image','Copy path','Open terminal here','Refresh previews']]
ALLOWED={str(HOME/p) for p in RELATIVE}
ROOT=HOME/'.config/hypr';STATE=HOME/'.local/state/aurora';STAMP=STATE/'integration-release.json'
REMOVABLE={str(HOME/p) for p in RELATIVE if p.startswith('.local/share/nautilus/scripts/') or p.endswith('/aurora-video.thumbnailer')}
def safe(value):
 p=Path(value)
 if str(p) not in ALLOWED:raise ValueError('Snapshot contains an unexpected desktop integration')
 if any(v.is_symlink() for v in [p,*p.parents] if v!=HOME.parent):raise ValueError('Cannot restore an integration through a symbolic link')
 return p
def capture(dest):
 dest.mkdir(parents=True,exist_ok=True);entries=[]
 for value in sorted(ALLOWED):
  p=safe(value)
  if not p.is_file():continue
  name=str(len(entries));shutil.copy2(p,dest/name);entries.append({'path':str(p),'file':name,'hash':hashlib.sha256(p.read_bytes()).hexdigest(),'mode':p.stat().st_mode&0o777})
 (dest/'manifest.json').write_text(json.dumps(entries,indent=2));return entries
def entries(dest):
 manifest=dest/'manifest.json'
 if not manifest.exists():return None
 rows=json.loads(manifest.read_text());seen=set()
 for r in rows:
  safe(r['path']);name=r['file']
  if not name.isdigit() or r['path'] in seen:raise ValueError('Invalid desktop integration entry')
  seen.add(r['path']);p=dest/name
  if not p.is_file() or p.is_symlink() or hashlib.sha256(p.read_bytes()).hexdigest()!=r['hash'] or r['mode']&~0o777:raise ValueError('Desktop integration integrity check failed')
 return rows
def restore(dest):
 rows=entries(dest)
 if rows is None:return
 wanted={r['path'] for r in rows}
 for value in REMOVABLE-wanted:safe(value).unlink(missing_ok=True)
 for r in rows:
  p=safe(r['path']);p.parent.mkdir(parents=True,exist_ok=True);fd,tmp=tempfile.mkstemp(dir=p.parent);os.close(fd)
  try:shutil.copyfile(dest/r['file'],tmp);os.chmod(tmp,r['mode']);os.replace(tmp,p)
  finally:Path(tmp).unlink(missing_ok=True)

 # Record the restored desktop release, not the temporary rollback snapshot ID.
 release=ROOT/'RELEASE.json'
 if release.exists():
  STATE.mkdir(parents=True,exist_ok=True,mode=0o700);STAMP.write_text(json.dumps({'id':json.loads(release.read_text()).get('snapshotId','')}))
def sync_release():
 # Older restore scripts do not know about external integrations. The restored
 # modern shell reconciles them once, preserving later preference edits.
 try:
  version=tuple(map(int,(ROOT/'VERSION').read_text().strip().split('.')))
  if version<(1,9,0):return
  ident=json.loads((ROOT/'RELEASE.json').read_text()).get('snapshotId','')
  if not re.fullmatch(r'[A-Za-z0-9_-]+',ident):return
  prior=json.loads(STAMP.read_text()).get('id','') if STAMP.exists() else ''
  if prior!=ident and (STATE/'releases'/ident/'integrations/manifest.json').exists():restore(STATE/'releases'/ident/'integrations')
 except (OSError,ValueError):return
if __name__=='__main__':sync_release()
