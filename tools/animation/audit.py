from pathlib import Path
import json,struct,shutil,collections
here=Path(__file__).resolve().parent
root=here.parents[1]
src=root/'project/assets/aipro_3d'
site=root/'web/animation-lab'
site.mkdir(exist_ok=True)
species=json.loads((root/'project/data/species.json').read_text())
names={str(v.get('dex_no')):k for k,v in species.items() if isinstance(v,dict)}
def inspect(p):
 with p.open('rb') as f:
  magic,version,total,n,kind=struct.unpack('<4sIII4s',f.read(20))
  if (magic,version,total,kind)!=(b'glTF',2,p.stat().st_size,b'JSON'):raise ValueError(p)
  g=json.loads(f.read(n))
 nodes=g['nodes']
 joints=set(i for s in g.get('skins',[]) for i in s['joints'])
 bones=[nodes[i].get('name',str(i)) for i in sorted(joints)]
 clips=[]
 for a in g.get('animations',[]):
  times=[g['accessors'][s['input']] for s in a['samplers']]
  duration=max(x['max'][0] for x in times)-min(x['min'][0] for x in times)
  if duration<=0:raise ValueError(p)
  clips.append([a.get('name','clip'),round(duration,3),len(a['channels'])])
 tri=sum(g['accessors'][q['indices'] if 'indices' in q else q['attributes']['POSITION']]['count']//3 for m in g['meshes'] for q in m['primitives'] if q.get('mode',4)==4)
 target=site/('samples' if p.parent==here/'out' else 'models')/p.name
 target.parent.mkdir(exist_ok=True)
 shutil.copy2(p,target)
 for im in g.get('images',[]):
  uri=im.get('uri','')
  if uri and not uri.startswith('data:'):
   if Path(uri).name!=uri:raise ValueError(uri)
   shutil.copy2(p.parent/uri,target.parent/uri)
 return dict(name=names.get(p.stem,p.stem),url=str(target.relative_to(site)),bones=bones,clips=clips,tri=tri,size=total)
rows=[inspect(p) for p in sorted((here/'out').glob('*.glb'))]
rows.extend(inspect(src/f'kanto/{i}.glb') for i in range(1,152))
rows.extend(inspect(p) for p in sorted(src.glob('*.glb')))
(site/'report.json').write_text(json.dumps(rows,ensure_ascii=False,indent=1))
shutil.copytree(root.parent/'FireRed-3D/vendor',site/'vendor',dirs_exist_ok=True)
shutil.copy2(here/'index.html',site)
print(len(rows),collections.Counter((bool(r['bones']),bool(r['clips'])) for r in rows if Path(r['url']).stem.isdigit()))
for r in rows[:3]:print(r['name'],len(r['bones']),r['clips'])
if (here/'mesh_contacts.json').exists():
 shutil.copy2(here/'mesh_contacts.json',site)
shutil.copy2(here/'roster.html',site)
import re
visual=(root/'project/scripts/aipro_model_visual.gd').read_text()
ids=json.loads('['+re.search(r'const Z_UP_KANTO := \[([^\]]+)',visual)[1].strip().rstrip(',')+']')
(site/'upright.json').write_text(json.dumps([f'models/{i}.glb' for i in ids]))
if (here/'optimized.json').exists():
 shutil.copy2(here/'optimized.json',site)
for filename in ('rig_review.html','rig_review.csv','rig_report.json','contact_summary.json','contact_pairs.csv'):
 if (here/filename).exists():
  shutil.copy2(here/filename,site)
