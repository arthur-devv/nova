#!/usr/bin/env python3
"""Local Files actions with argument-safe launches and visible feedback."""
import os,sys,subprocess,datetime,hashlib,tempfile,importlib.util,mimetypes
from pathlib import Path
from urllib.parse import urlparse,unquote

def local(value):
 if Path(value).exists():return Path(value).resolve(strict=True)
 u=urlparse(value)
 if u.scheme:
  if u.scheme!='file' or u.netloc not in ['','localhost']:raise ValueError('This action needs a local file or folder')
  value=unquote(u.path)
 return Path(value).resolve(strict=True)
def selected(args):
 if args:return [local(a) for a in args]
 uris=os.environ.get('NAUTILUS_SCRIPT_SELECTED_URIS','').splitlines()
 if uris:return [local(u) for u in uris]
 files=os.environ.get('NAUTILUS_SCRIPT_SELECTED_FILE_PATHS','').splitlines()
 return [local(p) for p in files] if files else []
def notify(message,error=False):subprocess.run(['notify-send','-a','Nova Files','-i','dialog-error' if error else 'system-file-manager','Nova Files',message],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
def run_action(action,paths):
 if action=='annotate':
  if len(paths)!=1 or paths[0].suffix.lower() not in ['.png','.jpg','.jpeg','.webp','.bmp']:raise ValueError('Select one PNG, JPEG, WebP or BMP image to annotate')
  p=paths[0];target=p.parent/(p.stem+'-annotated-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')+'.png')
  subprocess.Popen(['satty','--filename',str(p),'--output-filename',str(target),'--initial-tool','arrow','--copy-command','wl-copy','--font-family','Inter'],start_new_session=True,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);return 'Annotation opened; Save creates a new image beside the original'
 if action=='refresh-previews':
  if not paths:raise ValueError('Select the files whose previews you want to refresh')
  cache=Path.home()/'.cache/thumbnails';removed=0
  for p in paths:
   digest=hashlib.md5(p.as_uri().encode()).hexdigest()+'.png'
   for bucket in ['normal','large','x-large','xx-large','fail/gnome-thumbnail-factory']:
    target=cache/bucket/digest
    if target.is_file():target.unlink();removed+=1
  generated=0
  # Adjacent covers are available here, outside the native thumbnail sandbox.
  import gi
  gi.require_version('GnomeDesktop','4.0');from gi.repository import GnomeDesktop,GdkPixbuf
  spec=importlib.util.spec_from_file_location('artwork',Path(__file__).with_name('aurora-thumbnail.py'));artwork=importlib.util.module_from_spec(spec);spec.loader.exec_module(artwork)
  factory=GnomeDesktop.DesktopThumbnailFactory.new(GnomeDesktop.DesktopThumbnailSize.LARGE)
  for p in paths:
   mime=mimetypes.guess_type(p.name)[0] or ''
   if not mime.startswith(('audio/','video/')):continue
   try:
    with tempfile.TemporaryDirectory() as tmp:
     out=Path(tmp)/'preview.png';artwork.generate(p,out,256);pix=GdkPixbuf.Pixbuf.new_from_file(str(out));factory.save_thumbnail(pix,p.as_uri(),int(p.stat().st_mtime),None);generated+=1
   except Exception:continue
  return str(generated)+' media previews generated. Reopen the folder to see refreshed previews.'
 raise ValueError('Unknown Files action')
if __name__=='__main__':
 try:notify(run_action(sys.argv[1],selected(sys.argv[2:])))
 except Exception as e:notify(str(e) if isinstance(e,ValueError) else 'Could not complete this action. Check the selection and try again.',True);sys.exit(1)
