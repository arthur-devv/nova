#!/usr/bin/env python3
"""Bounded audio artwork and video previews for GNOME Files."""
import json,subprocess,sys,tempfile
from pathlib import Path
from PIL import Image,ImageOps
Image.MAX_IMAGE_PIXELS=40_000_000
ART_NAMES=['cover.jpg','cover.png','folder.jpg','folder.png','front.jpg','front.png','album.jpg','album.png']
def probe(path):
 return json.loads(subprocess.check_output(['/usr/bin/ffprobe','-v','error','-show_streams','-show_format','-of','json',str(path)],timeout=8))
def output_image(source,output,size):
 with Image.open(source) as img:
  img=ImageOps.exif_transpose(img);img.thumbnail((size,size),Image.Resampling.LANCZOS);img.convert('RGBA').save(output,'PNG')
def generate(source,output,size):
 source=Path(source).resolve();output=Path(output);size=max(32,min(1024,int(size)))
 data=probe(source);streams=data.get('streams',[]);art=next((s for s in streams if s.get('codec_type')=='video' and s.get('disposition',{}).get('attached_pic')),None)
 video=next((s for s in streams if s.get('codec_type')=='video' and not s.get('disposition',{}).get('attached_pic')),None)
 if not art and not video:
  candidates=[source.with_suffix('.jpg'),source.with_suffix('.png')]+[source.parent/n for n in ART_NAMES]
  for p in candidates:
   if p.is_file() and p.stat().st_size<20_000_000:
    try:output_image(p,output,size);return
    except (OSError,ValueError):continue
  raise ValueError('No artwork available')
 stream=art or video
 with tempfile.TemporaryDirectory() as tmp:
  frame=Path(tmp)/'frame.png';seek=[]
  if not art:
   duration=float(data.get('format',{}).get('duration') or 0);seek=['-ss',str(min(30,max(0,duration*.1)))]
  subprocess.run(['/usr/bin/ffmpeg','-nostdin','-loglevel','error','-threads','1',*seek,'-i',str(source),'-map','0:'+str(stream['index']),'-frames:v','1','-an','-vf',f'scale={size}:{size}:force_original_aspect_ratio=decrease','-threads','1','-y',str(frame)],check=True,timeout=20,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  output_image(frame,output,size)
if __name__=='__main__':
 try:generate(*sys.argv[1:])
 except Exception:sys.exit(1)
