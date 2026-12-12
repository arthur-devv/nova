#!/usr/bin/env python3
"""Expose shared desktop recent-file history as managed links for Files."""
from pathlib import Path
from urllib.parse import urlsplit,unquote
from datetime import datetime
import hashlib,json,os,stat,xml.etree.ElementTree as ET
root=Path.home()
source=root/'.local/share/recently-used.xbel'
cache=root/'.cache/files'
view=cache/'Recents'
view.mkdir(parents=True,exist_ok=True,mode=0o700)
manifest=cache/'recents-links.json'
try:old=json.loads(manifest.read_text())
except (OSError,ValueError):old={}
try:bookmarks=ET.parse(source).getroot().findall('bookmark')
except FileNotFoundError:bookmarks=[]
except (OSError,ET.ParseError):raise SystemExit(1)
entries={}
for b in bookmarks:
 if b.find('.//{http://www.freedesktop.org/standards/desktop-bookmarks}private') is not None:continue
 u=urlsplit(b.get('href',''))
 if u.scheme!='file' or u.netloc not in ('','localhost'):continue
 target=Path(unquote(u.path))
 if target.is_relative_to(view):
  try:target=target.resolve(strict=True)
  except OSError:continue
 # Do not activate remote mounts while refreshing the history list.
 if target.is_relative_to(root/'Homeserver'):continue
 try:
  if not stat.S_ISREG(target.stat().st_mode):continue
 except OSError:continue
 dates=[]
 for key in ('visited','modified','added'):
  try:dates.append(datetime.fromisoformat(b.get(key,'').replace('Z','+00:00')).timestamp())
  except ValueError:pass
 entries[str(target)]=max(entries.get(str(target),0),max(dates,default=0))
chosen=sorted(entries.items(),key=lambda pair:pair[1],reverse=True)[:100]
new={}
for target,timestamp in chosen:
 p=Path(target);name=p.name
 if name in new:
  name=f'{p.stem} ({p.parent.name}){p.suffix}'
  if name in new:name=f'{p.stem} ({hashlib.sha256(target.encode()).hexdigest()[:6]}){p.suffix}'
 link=view/name
 # Existing user-created files are never overwritten or removed.
 if link.exists() or link.is_symlink():
  if name not in old or not link.is_symlink():continue
  if os.readlink(link)!=target:link.unlink();link.symlink_to(target)
 else:link.symlink_to(target)
 os.utime(link,(timestamp,timestamp),follow_symlinks=False)
 new[name]=target
for name,target in old.items():
 link=view/name
 if name not in new and link.is_symlink() and os.readlink(link)==target:link.unlink()
tmp=manifest.with_suffix('.tmp');tmp.write_text(json.dumps(new,ensure_ascii=False,indent=2));tmp.replace(manifest)
print(f'Recents: {len(new)} available files')
