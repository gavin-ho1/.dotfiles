#!/opt/homebrew/bin/python3
"""Window and workspace commands used by the lock scripts and keybindings, built on rift-cli."""
import fcntl, json, os, re, subprocess, sys, tomllib, time
from pathlib import Path
ROOT=Path.home()/'.config/rift'
CLI='/opt/homebrew/bin/rift-cli'
CONFIG=tomllib.loads((ROOT/'config.toml').read_text())
NAMES=CONFIG['virtual_workspaces']['workspace_names']
def call(*args):
 return subprocess.check_output([CLI,*map(str,args)],text=True)
def query(*args):return json.loads(call('query',*args))
def execute(*args):return call('execute',*args)
def workspaces():return query('workspaces')
def current():
 ws=workspaces()
 focused=[w for w in ws if w['is_focused']]
 if len(focused)!=1:raise RuntimeError('Rift did not report exactly one focused workspace')
 return focused[0]
def windows():return [(w,x) for w in workspaces() for x in w['windows']]
def byid(wsid):
 matches=[(w,x) for w,x in windows() if str(x['window_server_id'])==str(wsid)]
 if len(matches)!=1:raise RuntimeError(f'Window server id {wsid}: expected one match, got {len(matches)}')
 return matches[0]
def option(args,name):
 if name not in args:return None
 i=args.index(name)
 if i+1==len(args):raise ValueError(f'Missing argument for {name}')
 return args[i+1]
def nodes(n):
 yield n
 for child in n['children']:yield from nodes(child)
def spatial_focus_target(items,focused,direction):
 if direction not in ('left','right','up','down'):raise ValueError(direction)
 horizontal=direction in ('left','right');sign=1 if direction in ('right','down') else -1
 def center(w):
  f=w['frame'];return (f['origin']['x']+f['size']['width']/2,f['origin']['y']+f['size']['height']/2)
 x,y=center(focused);candidates=[]
 for w in items:
  if w['id']==focused['id']:continue
  tx,ty=center(w);dx,dy=tx-x,ty-y
  along=sign*(dx if horizontal else dy);across=dy if horizontal else dx
  coincident=abs(dx)<1 and abs(dy)<1 and w['is_floating']!=focused['is_floating']
  if along<=0 and not coincident:continue
  dimension='height' if horizontal else 'width'
  beam=abs(across)<=(focused['frame']['size'][dimension]+w['frame']['size'][dimension])/2
  candidates.append(((not beam,dx*dx+dy*dy,w['window_server_id']),w))
 return min(candidates,key=lambda item:item[0])[1] if candidates else None
def focus_direction(direction):
 ws=current();items=ws['windows'];focused=[w for w in items if w['is_focused']]
 if not any(w['is_floating'] for w in items) or len(focused)!=1:
  execute('window','focus',direction);return
 target=spatial_focus_target(items,focused[0],direction)
 if target is None:execute('window','focus',direction)
 else:execute('window','focus','--window-id',json.dumps(target['id']),'--window-server-id',target['window_server_id'])
def window_path(tree,wid):
 if tree['window_id']==wid:return [tree]
 for child in tree['children']:
  path=window_path(child,wid)
  if path:return [tree,*path]
 return []
def join_with(direction):
 if direction not in ('left','right','up','down'):raise ValueError(direction)
 with open(ROOT/'join.lock','w') as lock:
  fcntl.flock(lock,fcntl.LOCK_EX)
  ws=current(); focused=[w for w in ws['windows'] if w['is_focused']]
  if len(focused)!=1:raise RuntimeError('Expected exactly one focused window before joining')
  w=focused[0]; before=query('layout')
  if before['mode']!='traditional':raise RuntimeError('join-with requires traditional layout')
  path=window_path(before['container_tree'],w['id'])
  if not path:raise RuntimeError('Focused window is not in the tiling tree')
  axis='horizontal' if direction in ('left','right') else 'vertical'
  step=1 if direction in ('right','down') else -1
  neighbor=False
  for i in range(len(path)-2,-1,-1):
   parent=path[i]
   if parent['layout_kind'] not in (axis,axis+'_stack'):continue
   siblings=parent['children']; index=next(j for j,n in enumerate(siblings) if n['node_id']==path[i+1]['node_id'])
   if 0<=index+step<len(siblings):neighbor=True;break
  if not neighbor:return
  execute('layout','join-window',direction)
  if current()['index']!=ws['index']:raise RuntimeError('Workspace changed while joining; refusing to rotate another workspace')
  execute('window','focus','--window-id',json.dumps(w['id']),'--window-server-id',w['window_server_id'])
  joined=window_path(query('layout')['container_tree'],w['id'])
  if len(joined)<2:raise RuntimeError('Joined window has no parent container')
  kind=joined[-2]['layout_kind']
  wanted='vertical' if axis=='horizontal' else 'horizontal'
  if kind in ('horizontal','vertical') and kind!=wanted:
   execute('layout','toggle-orientation')
  # A joined pair is one sibling container, not two accumulated window shares.
  execute('layout','balance')
def main(a):
 if not a:raise ValueError('Command required')
 op,*args=a
 if op=='list-workspaces':
  if args==['--focused']:print(current()['name'])
  elif args==['--all']:print('\n'.join(w['name'] for w in workspaces()))
  else:raise ValueError(f'Unsupported workspace query: {args}')
 elif op=='list-windows':
  allowed={'--all','--monitor','--workspace','--format','--app-bundle-id'}
  if any(v.startswith('--') and v not in allowed for v in args):raise ValueError(args)
  fmt=option(args,'--format')
  if fmt is None:raise ValueError('list-windows requires --format')
  wsfilter=option(args,'--workspace'); app=option(args,'--app-bundle-id')
  for ws in workspaces():
   if wsfilter is not None and ws['name']!=wsfilter:continue
   full=set()
   if '%{window-is-fullscreen}' in fmt and ws['is_active']:
    tree=query('layout','--workspace-id',ws['index'])['container_tree']
    full={json.dumps(n['window_id'],sort_keys=True) for n in nodes(tree) if n['window_id'] is not None and (n['is_fullscreen'] or n['is_fullscreen_within_gaps'])}
   for w in ws['windows']:
    if app is not None and w['bundle_id']!=app:continue
    fields={'window-id':w['window_server_id'],'app-pid':w['id']['pid'],'app-name':w['app_name'],'window-title':w['title'],'workspace':ws['name'],'workspace-is-visible':str(ws['is_active']).lower(),'window-is-fullscreen':str(json.dumps(w['id'],sort_keys=True) in full).lower()}
    def field(m):
     if m[1] not in fields:raise ValueError('Unsupported format field '+m[1])
     if fields[m[1]] is None:raise ValueError('Missing Rift field '+m[1])
     return str(fields[m[1]])
    print(re.sub(r'%\{([^}]+)\}',field,fmt))
 elif op=='workspace':
  if len(args)!=1:raise ValueError(args)
  if args[0] in ('next','prev'):execute('workspace',args[0],'false')
  else:execute('workspace','switch',NAMES.index(args[0]))
 elif op=='mode':
  if len(args)!=1:raise ValueError(args)
  execute('binding-mode','default' if args[0]=='main' else args[0])
 elif op=='fullscreen':execute('window','toggle-fullscreen-within-gaps')
 elif op=='join-with':
  if len(args)!=1:raise ValueError(args)
  join_with(args[0])
 elif op=='focus-direction':
  if len(args)!=1:raise ValueError(args)
  focus_direction(args[0])
 elif op=='focus':
  ws,w=byid(option(args,'--window-id'))
  execute('window','focus','--window-id',json.dumps(w['id']),'--window-server-id',w['window_server_id'])
 elif op=='close':execute('window','close','--window-id',option(args,'--window-id'))
 elif op=='move-node-to-workspace':
  target=NAMES.index(args[0]); wsid=option(args,'--window-id')
  if wsid is None:execute('workspace','move-window',target)
  else:
   _,w=byid(wsid);execute('workspace','move-window',target,w['id']['idx'])
 elif op=='next-display':
  displays=query('displays')
  # Query displays exposes is_focused on the display containing the focused workspace.
  focus=current()['display_uuid']; i=next(i for i,d in enumerate(displays) if d['uuid']==focus)
  if len(displays)>1:execute('display','move-workspace','--index',(i+1)%len(displays))
 elif op=='layout':
  layout=query('layout'); kind=layout['container_tree']['layout_kind']
  # With traditional layout these operate on the selected container.
  if args==['tiles']:
   if kind in ('horizontal_stack','vertical_stack'):execute('layout','toggle-stack')
  elif args[0]=='tiles':
   if kind in ('horizontal_stack','vertical_stack'):execute('layout','toggle-stack')
   else:execute('layout','toggle-orientation')
  elif args[0]=='accordion':
   if kind in ('horizontal_stack','vertical_stack'):execute('layout','toggle-orientation')
   else:execute('layout','toggle-stack')
  else:raise ValueError(args)
 elif op=='move-retain-focus':
  if len(args)!=1 or args[0] not in ('left','right','up','down'):raise ValueError(args)
  focused=[x for _,x in windows() if x['is_focused']]
  if len(focused)!=1:raise RuntimeError('Expected exactly one focused window before moving')
  w=focused[0]
  execute('layout','move-node',args[0])
  # Rift's move can select the destination tile. Restore the original window
  # after the movement animation so both focus and pointer follow that window.
  time.sleep(CONFIG['settings']['animation_duration'])
  execute('window','focus','--window-id',json.dumps(w['id']),'--window-server-id',w['window_server_id'])
 elif op=='flatten':
  # Rift exposes unjoin for flatten.
  execute('layout','unjoin');execute('layout','balance')
 elif op=='close-others':
  ws=current(); focused=[w for w in ws['windows'] if w['is_focused']]
  if len(focused)!=1:raise RuntimeError('No unique focused window; refusing to close anything')
  for w in ws['windows']:
   if w['id']!=focused[0]['id']:execute('window','close','--window-id',w['window_server_id'])
 else:raise ValueError('Unsupported command: '+op)
if __name__=='__main__':
 try:main(sys.argv[1:])
 except Exception as e:print(f'rift compatibility error: {e}',file=sys.stderr);sys.exit(1)
