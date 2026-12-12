#!/usr/bin/env python3
"""Reading preferences synchronise Aurora surfaces and application fonts; no device changes."""
from aurora18lib import *
from aurora_theme import sync as sync_theme, refresh_osd
KEYS={'textScale','fontFamily','readingSpace','colorfulControls','extraReadingTime','reducedMotion'}
DEFAULT={'textScale':1.0,'fontFamily':'Inter','readingSpace':False,'colorfulControls':True,'extraReadingTime':False,'reducedMotion':False}
def menu_state():
 p=ROOT/'desktop-menu.json'
 if not p.exists():return {}
 try:d=json.loads(p.read_text())
 except (OSError,ValueError):raise ValueError('Could not read your desktop preferences. No changes were saved.')
 if not isinstance(d,dict):raise ValueError('Could not read your desktop preferences. No changes were saved.')
 return d

def state():
 d=menu_state()
 if not isinstance(d,dict):raise ValueError('Could not read your desktop preferences.')
 return {'preferences':{k:d.get(k,v) for k,v in DEFAULT.items()}}
def checked(d):
 if not isinstance(d,dict) or set(d)!=KEYS:raise ValueError('Choose the reading and comfort options shown here.')
 if type(d['textScale']) not in (int,float) or d['textScale'] not in (1,1.12,1.25):raise ValueError('Choose a supported text size.')
 if d['fontFamily'] not in ('Inter','Noto Sans'):raise ValueError('Choose Inter or Noto Sans.')
 if any(type(d[k]) is not bool for k in KEYS-{'textScale','fontFamily'}):raise ValueError('Choose On or Off for each option.')
 return d

def main(args):
 if args[0]=='state':return state()
 if args[0]!='apply':raise ValueError('Unknown reading preference action.')
 d=checked(json.loads(args[1]));p=ROOT/'desktop-menu.json';menu=menu_state()
 if not isinstance(menu,dict):raise ValueError('Could not read your existing desktop preferences.')
 previous=dict(menu);menu.update(d)
 try:write(p,menu);sync_theme(ROOT);refresh_osd(ROOT)
 except Exception:
  write(p,previous);sync_theme(ROOT);refresh_osd(ROOT);raise
 return {'message':'Reading and comfort saved.',**state()}
if __name__=='__main__':finish(main)
