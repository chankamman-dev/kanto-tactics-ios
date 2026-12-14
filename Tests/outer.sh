#!/bin/bash
# A fresh simulator, an anonymous session. Only numerical layout data leaves the app.
set -euo pipefail
device="$DUO_ID"
bundle=com.kantotactics.app
mkdir -p build/results
dir="$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents"
mkdir -p "$dir"
"$RUNNER_TEMP/ctl" "$device" hinge 0 1
xcrun simctl launch --terminate-running-process "$device" "$bundle" --probe -AppleLanguages '(zh-Hans)'
python3 - "$dir" <<'PY'
from pathlib import Path
import json,sys,time
d=Path(sys.argv[1])
out=Path('build/results')
session = None
for name,pose,cmd in [('portrait','outerPortrait',''),('landscape','outerLandscape','landscape'),('return','outerPortrait','portrait')]:
    if cmd: (d/'rotate.txt').write_text(cmd)
    deadline=time.monotonic()+100
    while time.monotonic()<deadline:
        time.sleep(1)
        if not (d/'status.json').exists(): continue
        s = json.loads((d/'status.json').read_text())
        p = json.loads(s['page'])
        (out/(name+'-last.json')).write_text(json.dumps(s))
        if s['pose']!=pose or s['loading'] or not p.get('resize') or not p.get('hub'): continue
        w,h=s['window']
        if abs(p['w']*s['z']-w)>1 or abs(p['h']*s['z']-h)>1: continue
        if p.get('edge')!=pose or abs(p['hub'][2]-p['w'])>1: continue
        if p.get('stage') != ('portrait' if w<h else 'landscape'): continue
        assert s['rect']==[0,0,w,h] and s['web']==[0,0,w,h]
        if not session: session=p['session']
        assert session==p['session']
        (out/(name+'.json')).write_text(json.dumps(s))
        print(name,s,flush=True)
        break
    else: raise RuntimeError('No full-screen sample for '+name)
PY
