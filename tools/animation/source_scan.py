"""Read local armature names without executing source files. Blender --disable-autoexec."""
from pathlib import Path
import bpy,json,re,sys,csv,struct
from collections import Counter
here=Path(__file__).resolve().parent
base=here.parents[1]
art=base/'art'
desktop=Path(sys.argv[sys.argv.index('--')+1]).expanduser()
def key(s):
    return re.sub('[^a-z0-9]','',s.lower().removeprefix('lets_go_'))
def names(file):
    with file.open('rb') as f:
        f.seek(12)
        n=struct.unpack('<I',f.read(4))[0]
        f.seek(20)
        doc=json.loads(f.read(n))
    return {doc['nodes'][j].get('name','') for skin in doc.get('skins',[]) for j in skin['joints']}
blends={}
for file in sorted([*art.glob('field_*.blend'),*art.glob('trainer*.blend'),*(art/'lets-go-trainers').glob('*.blend')]):
    with bpy.data.libraries.load(str(file),link=False) as (src,dst):
        dst.armatures=src.armatures[:]
    bones={bone.name for rig in dst.armatures if rig for bone in rig.bones}
    blends[key(file.stem)]=(str(file.relative_to(base)),bones)
    for rig in dst.armatures:
        if rig:bpy.data.armatures.remove(rig)
files=[p for p in desktop.rglob('*') if p.suffix.lower() in ['.dae','.smd','.fbx']]
print(Counter(p.suffix.lower() for p in files))
rows=[]
for row in json.loads((here/'rig_report.json').read_text())['rows']:
    model=base/'project'/row['path'][6:]
    k=key(model.stem)
    path,bones=blends.get(k,('',set()))
    glb=names(model)
    matches=[str(f.relative_to(desktop)) for f in files if key(f.relative_to(desktop).parts[0])==k]
    rows.append([row['id'],row['name'],str(model.relative_to(base)),path,len(bones),len(glb),len(bones&glb),' | '.join(matches)])
with (here/'source_map.csv').open('w',encoding='utf-8-sig',newline='') as f:
    w=csv.writer(f)
    w.writerow(['序号','名称','项目模型','同名工程候选','工程骨名数','GLB关节名数','相同骨名数','本机目录候选'])
    w.writerows(rows)
print(len(rows),sum(bool(x[3]) for x in rows),sum(bool(x[6]) for x in rows),sum(bool(x[7]) for x in rows))
