#!/usr/bin/env python3
import ast,operator,importlib.util
from urllib.parse import urlencode, urlsplit
from aurora18lib import *
OPS={ast.Add:operator.add,ast.Sub:operator.sub,ast.Mult:operator.mul,ast.Div:operator.truediv,ast.FloorDiv:operator.floordiv,ast.Mod:operator.mod,ast.Pow:operator.pow}
def calculate(expression):
 expression=expression.strip().removeprefix('=').strip().replace('×','*').replace('÷','/').replace('^','**')
 if not expression or len(expression)>120 or not re.fullmatch(r'[\d\s.eE+*/%()\-]+',expression):return None
 
 def visit(node):
  if isinstance(node,ast.Constant) and type(node.value) in [int,float]:value=node.value
  elif isinstance(node,ast.UnaryOp) and isinstance(node.op,(ast.UAdd,ast.USub)):value=visit(node.operand)*(1 if isinstance(node.op,ast.UAdd) else -1)
  elif isinstance(node,ast.BinOp) and type(node.op) in OPS:
   left,right=visit(node.left),visit(node.right)
   if isinstance(node.op,ast.Pow) and abs(right)>12:raise ValueError('Exponent too large')
   value=OPS[type(node.op)](left,right)
  else:raise ValueError('Unsupported calculation')
  if not isinstance(value,(int,float)) or not math.isfinite(value) or abs(value)>1e15:raise ValueError('Calculation outside range')
  return value
 try:return format(visit(ast.parse(expression,mode='eval').body),'.12g')
 except (ValueError,SyntaxError,ZeroDivisionError,OverflowError):return None

def intent(query):
 text=query.lstrip()
 if text.strip().lower() in ('clip','clipboard'):return 'Clipboard',''
 if re.match(r'^run(?:\s|$)',text,re.I):return 'Terminal',text[3:].strip()
 if text.startswith('='):return 'Calculations',text[1:].strip()
 if text.startswith('?'):return 'Web',text[1:].strip()
 if text.startswith('>'):return 'Actions',text[1:].strip()
 match=re.match(r'^(apps?|files?|settings?|clip(?:board)?|commands?|web)\s+(.*)$',text,re.I)
 if match:
  key=match[1].lower();category='Clipboard' if key.startswith('clip') else 'Apps' if key.startswith('app') else 'Files' if key.startswith('file') else 'Settings' if key.startswith('setting') else 'Actions' if key.startswith('command') else 'Web'
  return category,match[2].strip()
 return 'All',text.strip()

def file_roots():
 # Personal folders only; no system tree, hidden files or content indexing.
 return [Path.home()/name for name in ['Documents','Downloads','Desktop','Pictures','Music','Videos'] if (Path.home()/name).is_dir()]

def search_files(query):
 words=query.casefold().split()
 if not words or len(query)<2:return []
 roots=file_roots()
 if not roots:return []
 command=['fd','--color','never','--print0','--ignore-case','--fixed-strings','--max-depth','10','--max-results','2000','--exclude','node_modules','--exclude','__pycache__','--exclude','.venv','--exclude','build','--exclude','target','--',words[0],*[str(p) for p in roots]]
 try:data=subprocess.run(command,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=1.5,check=True).stdout
 except (OSError,subprocess.SubprocessError):return []
 found=[]
 for raw in data.split(b'\0'):
  if not raw:continue
  p=Path(os.fsdecode(raw));name=p.name.casefold()
  if not all(word in name for word in words):continue
  score=40 if name==query.casefold() else 80 if name.startswith(query.casefold()) else 240
  found.append({'name':p.name,'appId':'aurora-file-'+str(p),'exec':'aurora-file:'+str(p),'subtitle':'File · '+str(p.parent).replace(str(Path.home()),'~',1),'sectionLabel':'Files','score':score})
 return sorted(found,key=lambda row:(row['score'],row['name'].casefold(),row['appId']))[:12]

def site_url(query):
 if not query or any(ch.isspace() or ord(ch)<32 for ch in query):return None
 explicit=query.lower().startswith(('https://','http://'))
 url=query if explicit else 'https://'+query
 try:
  parts=urlsplit(url)
  host=parts.hostname
  _ = parts.port
 except ValueError:return None
 if not host or parts.username is not None or parts.password is not None:return None
 if not explicit and not re.fullmatch(r'(?:[a-z0-9-]+\.)+[a-z]{2,63}',host,re.I):return None
 return url

def web_url(query):
 if not query.strip() or len(query)>2048:raise ValueError('Enter a web search of up to 2048 characters')
 return site_url(query) or 'https://www.google.com/search?'+urlencode({'q':query.strip()})

def open_file(value):
 p=Path(value).resolve(strict=True)
 if not any(p.is_relative_to(root.resolve()) for root in file_roots()):raise ValueError('Choose a file in your personal folders')
 subprocess.Popen(['xdg-open',p.as_uri()],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
 return {'message':'File opened'}

def main(args):
 action=args[0]
 if action=='copy':subprocess.run(['wl-copy'],input=args[1].encode(),check=True,timeout=5);return {'message':'Calculation copied'}
 if action=='terminal':
  command=args[1].strip()
  if not command:raise ValueError('Enter a command')
  subprocess.Popen(['kitty','--hold','bash','-c',command],cwd=Path.home(),start_new_session=True,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  return {'message':'Terminal opened'}
 if action=='open-file':return open_file(args[1])
 if action=='web':
  url=web_url(args[1]);subprocess.Popen(['/usr/bin/firefox','--new-tab',url],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True);return {'message':'Opened in Firefox'}
 if action!='search':raise ValueError('Unknown search action')
 query=args[1].strip();category,search=intent(args[1]);rows=[];value=calculate(query) if category=='Calculations' or (category=='All' and re.search(r'[+*/%()×÷^\-]',query)) else None
 if value is not None:rows.append({'name':query.removeprefix('=').strip()+' = '+value,'appId':'aurora-calculation','exec':'aurora-calc:'+value,'subtitle':'Enter to copy the result','sectionLabel':'Calculations','score':0})
 if (category=='All' and value is None and not site_url(search)) or category=='Files':rows.extend(search_files(search))
 if category=='Clipboard':
  spec=importlib.util.spec_from_file_location('clips',Path(__file__).with_name('aurora-clipboard.py'));clips=importlib.util.module_from_spec(spec);spec.loader.exec_module(clips)
  try:
   clips.init();result=clips.main(['list',search,'0'])
   for entry in result.get('items',[])[:12]:rows.append({'name':str(entry.get('content','Copied image'))[:160] or 'Copied image','appId':'aurora-clip-'+entry['id'],'exec':'aurora-clip:'+entry['id'],'subtitle':'Pinned copy' if entry.get('pinned') else 'Clipboard history','sectionLabel':'Clipboard','score':0})
  except (ValueError,OSError,subprocess.SubprocessError):pass
 if search and category in ['All','Web'] and value is None:rows.append({'name':('Open website · ' if site_url(search) else 'Search the web · ')+search,'appId':'aurora-web','exec':'aurora-web:'+search,'subtitle':'Open in Firefox','sectionLabel':'Web','score':0 if site_url(search) else 10000})
 return {'query':query,'rows':rows}
if __name__=='__main__':finish(main)
