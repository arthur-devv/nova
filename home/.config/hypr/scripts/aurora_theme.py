"""Pure render/export helpers for the existing Nova appearance backend.
No watcher, daemon or external dependency. Desktop templates have one owner.
"""
import json, os, re, tempfile, subprocess, signal, time, configparser, io
from pathlib import Path
from string import Template

def load_design(root):
    theme=json.loads((root/'scripts/quickshell/aurora-theme.json').read_text())
    for key,value in theme.items():
        if isinstance(value,str) and not re.fullmatch(r'#[0-9a-fA-F]{6}',value):raise ValueError('Invalid Nova colour: '+key)
    for key,value in theme['tokens'].items():
        if not isinstance(value,(int,float)) or not 0<=value<=1000:raise ValueError('Invalid Nova token: '+key)
    for key,value in theme['contrast'].items():
        if not re.fullmatch(r'#[0-9a-fA-F]{6}',value):raise ValueError('Invalid contrast colour: '+key)
    for value in theme['roles'].values():
        if value not in theme or not isinstance(theme[value],str):raise ValueError('Invalid semantic colour role')
    menu=json.loads((root/'desktop-menu.json').read_text())
    return theme,menu

def rgb(hex_):return [int(hex_[i:i+2],16)/255 for i in (1,3,5)]
def luminance(hex_):
    c=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in rgb(hex_)]
    return .2126*c[0]+.7152*c[1]+.0722*c[2]
def ratio(a,b):
    a,b=sorted([luminance(a),luminance(b)]);return (b+.05)/(a+.05)
def foreground(bg,theme):return max([theme['crust'],theme['text']],key=lambda c:ratio(bg,c))
def mix(a,b,amount):
    values=[round((x*(1-amount)+y*amount)*255) for x,y in zip(rgb(a),rgb(b))]
    return '#'+''.join(f'{v:02x}' for v in values)

def context(theme,menu):
    values={k:v for k,v in theme.items() if isinstance(v,str)};values.update(theme['tokens'])
    if menu.get('highContrast'):values.update(theme['contrast'])
    values.update(fontFamily=menu.get('fontFamily','Inter'),onAccent=foreground(values['blue'],values),
        border=values.get('outline',mix(values['base'],values['text'],.14)),hoverBorder=mix(values['base'],values['blue'],.5),
        selection=mix(values['base'],values['blue'],.14),osdTextPixels=round(values['typeBody']*menu.get('textScale',1)),
        panel=values['base'],blueHex=values['blue'][1:],
        motionFast=0 if menu.get('reducedMotion') else values['motionFast'],
        shadowOpacity=0 if menu.get('highContrast') else values['shadowOpacity'])
    values['borderHex']=values['border'][1:]
    if values['fontFamily'] not in ('Inter','Noto Sans'):raise ValueError('Unsupported interface font')
    return values

def outputs(root,home=None):
    home=Path(home or Path.home());theme,menu=load_design(root);c=context(theme,menu)
    templates=home/'.config/matugen/templates'
    targets={
      '.config/swayosd/style.css':'swayosd.css.template',
      '.cache/matugen/colors-gtk.css':'gtk.css.template',
      '.config/gtk-3.0/polished-dark.css':'gtk-polish.css.template',
      '.config/gtk-4.0/polished-dark.css':'gtk-polish.css.template',
      '.config/qt5ct/colors/matugen.conf':'qtct.conf.template',
      '.config/qt6ct/colors/matugen.conf':'qtct.conf.template',
      '.config/qt5ct/qss/matugen-style.qss':'qt-style.qss.template',
      '.config/qt6ct/qss/matugen-style.qss':'qt-style.qss.template',
      '.config/qt6ct/qss/dolphin-modern.qss':'dolphin-style.qss.template',
      '.config/hypr/colors.conf':'hyprland.conf.template'}
    result={home/rel:Template((templates/tpl).read_text()).substitute(c) for rel,tpl in targets.items()}
    # GTK4/libadwaita's supported CSS variables supplement legacy named colours.
    names=['window','view','headerbar','popover','dialog','card']
    roles={'window':'base','view':'crust','headerbar':'mantle','popover':'surface0','dialog':'base','card':'surface0'}
    variables=':root {\n'+''.join(' --'+n+'-bg-color: '+c[roles[n]]+'; --'+n+'-fg-color: '+c['text']+';\n' for n in names)
    variables+=' --accent-bg-color: '+c['blue']+'; --accent-fg-color: '+c['onAccent']+'; --accent-color: '+c['blue']+';\n}\n'
    result[home/'.config/gtk-4.0/polished-dark.css']=variables+result[home/'.config/gtk-4.0/polished-dark.css']
    # Files (Nautilus) is GTK4-only; GTK3 rejects some of these properties.
    result[home/'.config/gtk-4.0/polished-dark.css']+='\n'+Template((templates/'gtk4-files.css.template').read_text()).substitute(c)
    # Change only the font field, preserving unrelated toolkit preferences and formatting.
    for version in ('3.0','4.0'):
        path=home/('.config/gtk-'+version+'/settings.ini')
        text=path.read_text() if path.exists() else '[Settings]\n'
        value='gtk-font-name='+c['fontFamily']+' '+str(c['applicationFontPoints'])
        if re.search(r'^gtk-font-name\s*=',text,re.M):text=re.sub(r'^gtk-font-name\s*=.*$',value,text,flags=re.M)
        else:text=text.rstrip()+'\n'+value+'\n'
        result[path]=text
    # Compatibility palette for legacy consumers; modern surfaces use AuroraTheme.
    result[root/'scripts/quickshell/qs_colors.json']=json.dumps({k:v for k,v in c.items() if k in theme and isinstance(v,str)},indent=2)+'\n'
    saved=json.loads((root/'aurora-appearance.json').read_text())
    if not isinstance(saved['borderWidth'],int) or not 1<=saved['borderWidth']<=3 or not isinstance(saved['rounding'],int) or not 0<=saved['rounding']<=16:raise ValueError('Invalid window dimensions')
    result[root/'config/aurora-appearance.conf']='# Nova window appearance\ngeneral {\n    border_size = '+str(saved['borderWidth'])+'\n    col.active_border = rgba('+mix(c['base'],c['text'],.35)[1:]+'ff)\n    col.inactive_border = rgba('+c['borderHex']+'66)\n}\ndecoration {\n    rounding = '+str(saved['rounding'])+'\n}\n'
    return result

def refresh_osd(root):
    """Reload only this user's existing SwayOSD, retaining its launch arguments."""
    if os.environ.get('AURORA_THEME_NO_RELOAD')=='1':return
    for p in Path('/proc').iterdir():
        if not p.name.isdigit():continue
        try:
            if p.stat().st_uid!=os.getuid() or (p/'comm').read_text().strip()!='swayosd-server':continue
            args=(p/'cmdline').read_bytes().decode().rstrip('\0').split('\0')
            env=dict(x.split('=',1) for x in (p/'environ').read_bytes().decode().rstrip('\0').split('\0') if '=' in x)
            if env.get('WAYLAND_DISPLAY'):env['GDK_BACKEND']='wayland'
            os.kill(int(p.name),signal.SIGTERM)
            for attempt in range(50):
                if not p.exists() or (p/'stat').read_text().split()[2]=='Z':break
                time.sleep(.02)
            else:raise RuntimeError('SwayOSD did not stop for its style reload')
            subprocess.Popen(args,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
            return
        except (OSError,UnicodeError):continue

def sync(root,home=None):
    rendered=outputs(root,home);before={p:p.read_bytes() if p.exists() else None for p in rendered};changed=[]
    try:
        for p,text in rendered.items():
            data=text.encode()
            if before[p]==data:continue
            p.parent.mkdir(parents=True,exist_ok=True)
            fd,tmp=tempfile.mkstemp(dir=p.parent)
            try:
                with os.fdopen(fd,'wb') as stream:stream.write(data)
                os.chmod(tmp,p.stat().st_mode&0o777 if p.exists() else 0o644);os.replace(tmp,p)
            finally:Path(tmp).unlink(missing_ok=True)
            changed.append(str(p))
    except Exception:
        for p in rendered:
            if before[p] is None:p.unlink(missing_ok=True)
            else:p.write_bytes(before[p])
        raise
    return changed
