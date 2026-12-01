#!/opt/homebrew/bin/python3
"""Apply per-monitor top gaps by display name."""
import json,re,subprocess,tomllib
from pathlib import Path
root=Path.home()/'.config/rift';cli='/opt/homebrew/bin/rift-cli'
config_path=root/'custom-animations.toml'
config=tomllib.loads(config_path.read_text())
policy=json.loads((root/'display-gaps.json').read_text())
if set(policy)!={'display_top_gaps'}:raise ValueError('display-gaps.json requires exactly display_top_gaps')
rules=policy['display_top_gaps']
if not isinstance(rules,dict):raise ValueError('display_top_gaps must be a mapping')
for name,value in rules.items():
 if not isinstance(name,str) or not isinstance(value,(int,float)) or value<0:raise ValueError('Invalid display top gap: '+repr((name,value)))
displays=json.loads(subprocess.check_output([cli,'query','displays']))
gaps=config['settings']['layout']['gaps'];overrides={}
for d in displays:
 outer=dict(gaps['outer']);inner=dict(gaps['inner'])
 for pattern,top in rules.items():
  if d['name'] is not None and re.search(pattern,d['name'],re.I):outer['top']=top;break
 overrides[d['uuid']]={'outer':outer,'inner':inner}
runtime=json.loads(subprocess.check_output([cli,'execute','config','get']))
if runtime['settings']['layout']['gaps']['per_display']!=overrides:
 subprocess.run([cli,'execute','config','set','settings.layout.gaps.per_display',json.dumps(overrides)],check=True)
print('Config sources:',config_path,root/'display-gaps.json',flush=True)
print('Resolved display gaps:',json.dumps(overrides,indent=2),flush=True)
