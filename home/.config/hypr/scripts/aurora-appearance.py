#!/usr/bin/env python3
import shutil, sys, time
from aurora_theme import sync as sync_theme, refresh_osd
from aurora18lib import *
PRESETS={'Blue':'#83b5ff','Ice':'#a3d2ff','Lilac':'#b4a1ed','Mint':'#8cc8ba','Amber':'#e6bd84'}
FILE=ROOT/'aurora-appearance.json';THEME=ROOT/'scripts/quickshell/aurora-theme.json';FRAME=ROOT/'config/aurora-appearance.conf'
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'.local/lib/nova'))
POINTER=Path(os.environ.get('XDG_CACHE_HOME') or str(Path.home()/'.cache'))/'nova/theme/wallpaper'
CACHE=Path(os.environ.get('AURORA_WALLPAPER_CACHE',str(Path.home()/'.cache/quickshell/wallpaper_picker/current_wallpaper.png')))
def option(key,fallback):
 try:return json.loads(hypr('getoption',key,'-j')).get('int',fallback)
 except (OSError,ValueError,subprocess.SubprocessError):return fallback

def wallpaper_folder():
 try:
  import novasettings
  settings,_=novasettings.load()
  folder=settings.get('wallpaper',{}).get('folder') or novasettings.DEFAULTS['wallpaper']['folder']
 except Exception:
  folder='~/Pictures/Wallpapers'
 return Path(folder).expanduser()

def publish_pointer(path):
 # The current wallpaper for other Nova parts (lock screen, colours): one absolute path.
 POINTER.parent.mkdir(parents=True,exist_ok=True)
 fd,tmp=tempfile.mkstemp(dir=str(POINTER.parent),prefix='.wallpaper.')
 try:
  with os.fdopen(fd,'w') as f:f.write(str(path)+'\n')
  os.chmod(tmp,0o644);os.replace(tmp,POINTER)
 except BaseException:
  Path(tmp).unlink(missing_ok=True);raise

def state():
 menu=read(ROOT/'desktop-menu.json',{});theme=read(THEME,{});saved=read(FILE,{})
 selected_wall=saved.get('wallpaper',str(CACHE) if CACHE.exists() else '')
 if CACHE.exists() and FILE.exists() and CACHE.stat().st_mtime>FILE.stat().st_mtime+1:selected_wall=str(CACHE)
 folder=wallpaper_folder();images=[]
 if folder.is_dir():
  for p in sorted(folder.glob('**/*')):
   if p.is_file() and p.suffix.lower() in ['.png','.jpg','.jpeg','.webp']:
    images.append({'name':p.stem,'path':str(p.resolve())})
    if len(images)>=128:break
 return {'menu':menu,'theme':theme,'accent':theme.get('blue',PRESETS['Blue']),'wallpaper':selected_wall,'wallpapers':images,'rounding':saved.get('rounding',option('decoration:rounding',6)),'borderWidth':saved.get('borderWidth',option('general:border_size',1)),'presets':[{'name':k,'color':v} for k,v in PRESETS.items()]}
def checked(data):
 if data.get('density') not in ['compact','comfortable','large']:raise ValueError('Choose a supported interface size')
 if data.get('accent') not in PRESETS.values():raise ValueError('Choose a Nova accent colour')
 rounding=int(number(data.get('rounding',6),0,16));border=int(number(data.get('borderWidth',1),1,3));path=str(data.get('wallpaper',''))
 if path:
  p=Path(path).expanduser()
  if not p.is_absolute() or not p.is_file() or p.suffix.lower() not in ['.png','.jpg','.jpeg','.webp']:raise ValueError('Choose a local PNG, JPEG or WebP wallpaper')
  path=str(p.resolve())
 return dict(data,rounding=rounding,borderWidth=border,wallpaper=path)
COLLECTION = {'charcoal-plain': 'Charcoal', 'orbit': 'Orbit', 'tide': 'Tide', 'ember': 'Ember',
              'onyx': 'Onyx', 'midnight': 'Midnight'}

def display_wallpaper(path, reduced_motion):
   run('awww','img',path,'--transition-type','none' if reduced_motion else 'fade','--transition-duration','0.2')
   try:run('pkill','-u',str(os.getuid()),'-x','mpvpaper')
   except subprocess.CalledProcessError:pass
   CACHE.parent.mkdir(parents=True,exist_ok=True)
   if Path(path)!=CACHE:shutil.copyfile(path,CACHE)
   publish_pointer(path)

def collection(choice=None):
 folder=wallpaper_folder()
 saved=read(FILE,{})
 items=[]
 for key,label in COLLECTION.items():
  image=folder/f'nova-{key}-3840x2160.png'
  items.append(dict(key=key,name=label,path=str(image.resolve()),available=image.is_file()))
 if choice is not None:
  item=next((i for i in items if i['key']==choice and i['available']),None)
  if not item:raise ValueError('Wallpaper unavailable. Check your wallpaper folder.')
  path=item['path']
  before={p:p.read_bytes() if p.exists() else None for p in (FILE,CACHE,POINTER)}
  try:
   write(FILE,dict(saved,wallpaper=path))
   display_wallpaper(path,read(ROOT/'desktop-menu.json',{}).get('reducedMotion'))
  except Exception:
   for p,value in before.items():
    if value is None:p.unlink(missing_ok=True)
    else:p.write_bytes(value)
   raise
  saved['wallpaper']=path
 return dict(items=items,current=saved.get('wallpaper',''))

def restore():
 # At login: show the saved wallpaper once the awww daemon answers (it may still be starting).
 path=read(FILE,{}).get('wallpaper','')
 if not path or not Path(path).is_file():return {'message':'No saved wallpaper to restore'}
 for _ in range(100):
  if subprocess.run(['awww','query'],capture_output=True).returncode==0:break
  time.sleep(0.1)
 else:raise ValueError('The awww wallpaper daemon is not running')
 run('awww','img',path,'--transition-type','none');publish_pointer(path)
 return {'message':'Wallpaper restored'}
def main(args):
 if args[0]=='collection':return collection(*args[1:2])
 if args[0]=='restore':return restore()
 if args[0]=='sync':return {'message':'Nova surfaces synchronised','changed':sync_theme(ROOT)}
 if args[0]=='state':return state()
 if args[0]!='apply':raise ValueError('Unknown appearance action')
 d=checked(json.loads(args[1]));wall_changed=d['wallpaper']!=state()['wallpaper'];paths=[ROOT/'desktop-menu.json',THEME,FRAME,FILE];before={p:p.read_bytes() if p.exists() else None for p in paths}
 old_cache=CACHE.read_bytes() if CACHE.exists() else None;old_pointer=POINTER.read_bytes() if POINTER.exists() else None
 menu=read(paths[0],{});menu.update({k:bool(d[k]) for k in ['showCalendar','showMedia','showTray','showDate','reducedMotion','highContrast'] if k in d});menu.update(density=d['density'],dockEnabled=False)
 theme=read(THEME,{});theme['blue']=d['accent'];hex_=d['accent'].lstrip('#');theme['sapphire']='#'+''.join(f'{round(int(hex_[i:i+2],16)*.65+255*.35):02x}' for i in [0,2,4])
 try:
  write(paths[0],menu);write(THEME,theme);write(FILE,{k:d[k] for k in ['wallpaper','rounding','borderWidth']});sync_theme(ROOT);hypr('reload')
  if hypr('configerrors'):raise ValueError('Window appearance was rejected; previous settings restored')
  if d['wallpaper'] and wall_changed:
   display_wallpaper(d['wallpaper'],d.get('reducedMotion'))
  refresh_osd(ROOT)
 except Exception:
  for p,value in before.items():
   if value is None:p.unlink(missing_ok=True)
   else:p.write_bytes(value)
  if old_cache is not None:CACHE.write_bytes(old_cache)
  if old_pointer is not None:POINTER.write_bytes(old_pointer)
  sync_theme(ROOT);refresh_osd(ROOT);hypr('reload');raise
 return {'message':'Appearance applied',**state()}
if __name__=='__main__':finish(main)
