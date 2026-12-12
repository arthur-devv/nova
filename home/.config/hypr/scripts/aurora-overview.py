#!/usr/bin/env python3
from aurora18lib import *
def main(args):
 address=args[0];workspace=int(number(args[1],1,999));monitor=args[2] if len(args)>2 else ''
 if not re.fullmatch(r'0x[0-9a-fA-F]+',address):raise ValueError('Invalid window')
 if not any(c['address']==address for c in json.loads(hypr('clients','-j'))):raise ValueError('That window has closed')
 if monitor:
  m=next((m for m in monitors() if m['name']==monitor),None)
  if not m:raise ValueError('That display is disconnected')
  workspace=m['activeWorkspace']['id']
 hypr('dispatch','movetoworkspacesilent',str(workspace)+',address:'+address)
 return {'message':'Window moved to '+(monitor or 'workspace '+str(workspace))}
if __name__=='__main__':finish(main)
