#!/opt/homebrew/bin/python3
import fcntl,json,os,subprocess,sys
from pathlib import Path
ROOT=Path.home()/'.config/rift'
sys.path.insert(0,str(ROOT/'scripts'))
import importlib.util
spec=importlib.util.spec_from_file_location('compat',ROOT/'scripts/rift-compat.py');wm=importlib.util.module_from_spec(spec);spec.loader.exec_module(wm)
event=json.loads(os.environ['RIFT_EVENT_JSON'])
if event['type'] not in ('workspace_changed','focused_window_changed','windows_changed','layout_changed'):sys.exit(0)
# Rift has no display-change event, so recheck the gaps on these.
if event['type'] in ('workspace_changed','layout_changed'):subprocess.run([str(ROOT/'scripts/display-gaps.py')],check=True,stdout=subprocess.DEVNULL)
with open(ROOT/'bridge.lock','w') as lock:
 try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BlockingIOError:sys.exit(0)
 current=wm.current()['name']; previous_file=ROOT/'previous-workspace'
 if event['type']=='workspace_changed':
  previous=previous_file.read_text().strip() if previous_file.exists() else current
  previous_file.write_text(current+'\n')
  os.environ['RIFT_FOCUSED_WORKSPACE']=current;os.environ['RIFT_PREV_WORKSPACE']=previous
  if Path('/tmp/rift-lock-active').exists() and current!='L':wm.execute('workspace','switch',wm.NAMES.index('L'))
 # Restoring the workspace after unlock is lock-watchdog.sh's job, not this one's.
 for name in ('cleanup-ghostty-blur.sh','enforce-workspace-l.sh'):
  subprocess.run([str(ROOT/'scripts'/name)],check=True)
