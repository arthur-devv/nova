#!/usr/bin/env python3
"""Choose the desktop output and move the selected player's streams with it."""
import json,subprocess,sys,re
def run(*args):return subprocess.check_output(args,text=True,timeout=5)
def key(value):return re.sub('[^a-z0-9]','',value.casefold())
def main(name,identity,desktop):
 sinks=json.loads(run('pactl','-f','json','list','sinks'))
 if not any(s['name']==name for s in sinks):raise ValueError('Output disconnected')
 subprocess.run(['pactl','set-default-sink',name],check=True,timeout=5)
 identities={key(identity),key(desktop),key(desktop.split('.')[-1])}-{''}
 moved=0
 for stream in json.loads(run('pactl','-f','json','list','sink-inputs')):
  props=stream.get('properties',{});values={key(props.get('application.name','')),key(props.get('application.process.binary',''))}-{''}
  if identities.intersection(values):
   subprocess.run(['pactl','move-sink-input',str(stream['index']),name],check=True,timeout=5);moved+=1
 return {'message':'Sound output changed','movedStreams':moved}
if __name__=='__main__':
 try:print(json.dumps(main(*sys.argv[1:4])))
 except Exception:print(json.dumps({'error':'Could not switch this player’s output. Try Sound settings.'}));sys.exit(1)
