"""Check sampled rotations in Blender's packed float GLB exports."""
from pathlib import Path
import os,shutil,struct,json,math,subprocess,tempfile
base=Path(__file__).resolve().parent
names=('Arcanine','Dragonite','Pikachu')
out=base/'out'
temporary=None
if any(not (out/(name+'.glb')).is_file() for name in names):
 temporary=tempfile.TemporaryDirectory(prefix='animation-verify-')
 baked=Path(temporary.name)
 blender=shutil.which('blender') or '/Applications/Blender.app/Contents/MacOS/Blender'
 env=os.environ.copy()
 env.update(ANIMATION_BAKE_OUT=str(baked), BLENDER_USER_CONFIG=str(baked/'config'))
 subprocess.run([blender,'-b','-t','4','--python-exit-code','1','-P',str(base/'bake.py')],check=True,env=env)
for name,targets in {'Arcanine':'Neck Head Tail1 Tail2','Dragonite':'Wing_L Wing_R','Pikachu':'LEar1 REar1 Head Tail1'}.items():
 path=out/(name+'.glb')
 data=(path if path.is_file() else baked/(name+'.glb')).read_bytes()
 n=struct.unpack_from('<I',data,12)[0]
 doc=json.loads(data[20:20+n])
 def read(i,k):
  a=doc['accessors'][i]
  b=doc['bufferViews'][a['bufferView']]
  assert a['componentType']==5126
  offset=28+n+b.get('byteOffset',0)+a.get('byteOffset',0)
  return [struct.unpack_from('<'+'f'*k,data,offset+j*b.get('byteStride',4*k)) for j in range(a['count'])]
 found=set()
 for anim in doc['animations']:
  for ch in anim['channels']:
   t=ch['target']
   joint=doc['nodes'][t['node']]['name']
   if joint not in targets.split() or t['path']!='rotation':continue
   s=anim['samplers'][ch['sampler']]
   times=read(s['input'],1)
   q=read(s['output'],4)
   assert len(times)==len(q) and abs(times[-1][0]-times[0][0]-2)<.001
   def distance(a,b):
    return min(math.dist(a,b),math.dist(a,[-v for v in b]))
   seam=distance(q[0],q[-1])
   assert seam<.001 and max(distance(q[0],a) for a in q)>.01
   found.add(joint)
   print(name,joint,len(q),round(seam,6))
 assert found==set(targets.split()),found
