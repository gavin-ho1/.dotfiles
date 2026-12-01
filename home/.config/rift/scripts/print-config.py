#!/opt/homebrew/bin/python3
from pathlib import Path
import json,tomllib
root=Path.home()/'.config/rift'
print('Rift config source:',root/'config.toml',flush=True)
print(json.dumps(tomllib.loads((root/'config.toml').read_text()),indent=2),flush=True)
print('Display gap source:',root/'display-gaps.json',flush=True)
print((root/'display-gaps.json').read_text(),flush=True)
