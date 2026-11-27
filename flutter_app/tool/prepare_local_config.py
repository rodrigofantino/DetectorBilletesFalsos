"""Prepare ignored Flutter defines from the existing local Firebase options."""
import json
import sys
from pathlib import Path

source = Path(sys.argv[1])
options = json.loads(source.read_text(encoding='utf-8-sig'))
target = Path(__file__).resolve().parents[1] / 'config' / 'local-defines.json'
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(json.dumps({'FIREBASE_OPTIONS': json.dumps(options)}), encoding='utf-8')
print('Prepared ignored local Firebase configuration. No values were printed.')
