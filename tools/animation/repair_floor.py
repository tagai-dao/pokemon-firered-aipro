"""Bake the existing field_skin boundary relaxation into the static source mesh."""
from optimize_glb import read,root,struct,json,hashlib,Path
import sys
path=root/'kanto/136.glb'
data=path.read_bytes()
g,b=read(data)
node=next(n for n in g['nodes'] if n['name']=='Object_86_baked')
p=g['meshes'][node['mesh']]['primitives'][0]
a=g['accessors'][p['attributes']['POSITION']]
v=list(struct.iter_unpack('<3f',b[a['bufferView']]))
if min(x[1] for x in v)>=0:sys.exit('already repaired')
assert len(v)==1138 and a['min'][1]<-1.9
idx=[x for x, in struct.iter_unpack('<H',b[g['accessors'][p['indices']]['bufferView']])]
edges={}
for i in range(0,len(idx),3):
    face=[v[k] for k in idx[i:i+3]]
    for x in face:
        if x[1]<0:edges.setdefault(x,set()).update(set(face)-{x})
solved=dict.fromkeys(edges,(0,-.12,0))
for _ in range(32):
    for x,neighbors in edges.items():
        solved[x]=tuple(sum(axis)/len(neighbors) for axis in zip(*(solved.get(y,y) for y in sorted(neighbors))))
raw=b''.join(struct.pack('<3f',*solved.get(x,x)) for x in v)
points=list(struct.iter_unpack('<3f',raw))
a['min']=list(map(min,zip(*points)))
a['max']=list(map(max,zip(*points)))
print(len(edges),a['min'],a['max'])
assert a['min'][1]>=0
j=json.dumps(g,separators=(',',':')).encode()
j+=b' '*(-len(j)%4)
offset=g['bufferViews'][a['bufferView']]['byteOffset']
blob=bytearray(data[28+struct.unpack_from('<I',data,12)[0]:])
blob[offset:offset+len(raw)]=raw
result=struct.pack('<4sIII4s',b'glTF',2,28+len(j)+len(blob),len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+blob
b[a['bufferView']]=raw
assert read(result)==(g,b)
if '--apply' in sys.argv:
    manifest=Path(__file__).with_name('optimized.json')
    rows=json.loads(manifest.read_text())
    rows['kanto/136.glb']=[len(data),len(result),hashlib.sha256(result).hexdigest()]
    assert path.read_bytes()==data
    tmp=path.with_suffix('.glb.tmp')
    with tmp.open('xb') as f:f.write(result)
    tmp.replace(path)
    manifest.write_text(json.dumps(rows,indent=2))
