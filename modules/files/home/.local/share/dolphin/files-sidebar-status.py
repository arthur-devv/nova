#!/usr/bin/env python3
"""Refresh the pinned Homeserver label without opening its filesystem."""
from pathlib import Path
import socket,subprocess,json,xml.etree.ElementTree as ET,os,fcntl
home=Path.home(); cache=home/'.cache/files';cache.mkdir(exist_ok=True,parents=True)
with (cache/'sidebar.lock').open('w') as lock:
 try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BlockingIOError:raise SystemExit(0)
 try:
  clients=json.loads(subprocess.check_output(['hyprctl','clients','-j'],timeout=2,stderr=subprocess.DEVNULL))
 except (OSError,ValueError,subprocess.SubprocessError):raise SystemExit(0)
 if not any(c.get('class')=='org.kde.dolphin' for c in clients):raise SystemExit(0)
 mounted=any(line.split()[4]==str(home/'Homeserver') and ' - fuse.sshfs ' in line for line in Path('/proc/self/mountinfo').read_text().splitlines())
 status='Not mounted'
 if mounted:
  try:
   cfg=subprocess.check_output(['ssh','-G','homeserver'],text=True,timeout=2,stderr=subprocess.DEVNULL)
   fields=dict(line.split(' ',1) for line in cfg.splitlines() if ' ' in line)
   with socket.create_connection((fields['hostname'],int(fields.get('port','22'))),timeout=1):pass
   status='Connected'
  except (OSError,ValueError,KeyError,subprocess.SubprocessError):status='Unavailable'
 path=home/'.local/share/user-places.xbel'
 ET.register_namespace('bookmark','http://www.freedesktop.org/standards/desktop-bookmarks');ET.register_namespace('kdepriv','http://www.kde.org/kdepriv');ET.register_namespace('mime','http://www.freedesktop.org/standards/shared-mime-info')
 try:tree=ET.parse(path)
 except (OSError,ET.ParseError):raise SystemExit(0)
 for bookmark in tree.getroot().findall('bookmark'):
  id=bookmark.find('./info/metadata[@owner="http://www.kde.org"]/ID')
  if id is not None and id.text=='files-pinned-homeserver':
   title=bookmark.find('title');value='Homeserver · '+status
   if title.text!=value:
    title.text=value;ET.indent(tree,space=' ')
    temp=path.with_name(path.name+'.sidebar-tmp');tree.write(temp,encoding='UTF-8',xml_declaration=True);os.replace(temp,path)
   break
 (cache/'homeserver-status.json').write_text(json.dumps({'mounted':mounted,'status':status}))
