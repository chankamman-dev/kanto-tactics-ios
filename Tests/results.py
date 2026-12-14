import json, pathlib
root = pathlib.Path('build/results')
def read(name):
    v=json.loads((root/(name+'.json')).read_text())
    p=json.loads(v['page'])
    return v,p
for name in ['site','site-open','site-close','cache']:
    x,p=read(name)
    print(name,x['failed'],p.get('net'),p.get('stage'),p.get('buttons'))
tokens=set()
for name in ['local','touched','open','book','closed','panel','panel-open']:
    x,p=read(name)
    assert not x['failed'] and p.get('fixture')=='loaded' and p.get('resize'), name
    if not name.startswith('panel'): tokens.add(p['session'])
    assert abs(x['rect'][2]-p['w']*x['z'])<2 and abs(x['rect'][3]-p['h']*x['z'])<2
assert len(tokens)==1
assert read('book')[0]['fold']
assert read('panel')[1]['localCount']=='2'
print('WebKit local module, JSON, retained page, persistent storage and fold checks passed.')
