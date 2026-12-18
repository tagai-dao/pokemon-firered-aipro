"""Project-specific lossless buffer packing and static fire material fallback."""
from pathlib import Path
import struct,json,sys,hashlib
root=Path(__file__).resolve().parents[2]/'project/assets/aipro_3d'

def read(data):
    tag,v,size,n,kind=struct.unpack_from('<4sIII4s',data)
    length,chunk=struct.unpack_from('<I4s',data,20+n)
    if (tag,v,size,kind,chunk,length+28+n)!=(b'glTF',2,len(data),b'JSON',b'BIN\0',len(data)):
        raise ValueError("unexpected GLB layout")
    doc=json.loads(data[20:20+n])
    if len(doc['buffers'])!=1 or 'uri' in doc['buffers'][0]:
        raise ValueError("external buffers")
    blocks=[]
    for view in doc['bufferViews']:
        start=28+n+view.get('byteOffset',0)
        block=data[start:start+view['byteLength']]
        if len(block)!=view['byteLength'] or view['buffer']!=0 or 'extensions' in view:
            raise ValueError(view)
        blocks.append(block)
    return doc,blocks

def optimize(data,fire):
    doc,blocks=read(data)
    if doc.get('extensionsUsed') and not fire:return data
    if fire:
        for m in doc['materials']:
            if not m['name'].startswith('Fire'):continue
            core='Core' in m['name']
            rgb=(1,.78,.16) if core else (1,.29,.035)
            linear=[round(((x+.055)/1.055)**2.4 if x>.04045 else x/12.92,7) for x in rgb]
            pbr=m['pbrMetallicRoughness']
            pbr.pop('baseColorTexture',None)
            pbr['baseColorFactor']=linear+[1 if core else .38]
            m['alphaMode']='OPAQUE' if core else 'BLEND'
            m.setdefault('extensions',{})['KHR_materials_unlit']={}
        used=doc.setdefault('extensionsUsed',[])
        if 'KHR_materials_unlit' not in used:used.append('KHR_materials_unlit')
    elif sum(map(len,blocks))-sum(map(len,set(blocks)))<100000:return data
    buf=bytearray()
    offsets={}
    for v,b in zip(doc['bufferViews'],blocks):
        if b not in offsets:
            offsets[b]=len(buf)
            buf.extend(b)
            buf.extend(bytes(-len(buf)%4))
        v['byteOffset']=offsets[b]
    doc['buffers'][0]['byteLength']=len(buf)
    j=json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode()
    j+=b' '*(-len(j)%4)
    result=struct.pack('<4sIII4s',b'glTF',2,28+len(j)+len(buf),len(j),b'JSON')+j+struct.pack('<I4s',len(buf),b'BIN\0')+buf
    if read(result)!=(doc,blocks):raise ValueError('round trip failed')
    return result

if __name__=='__main__':
    rows={}
    for p in sorted([*root.glob('*.glb'),*(root/'kanto').glob('*.glb')]):
        before=p.read_bytes()
        fire=p.parent.name=='kanto' and p.stem in ('78','126')
        after=optimize(before,fire)
        if before==after:continue
        if optimize(after,fire)!=after:raise ValueError(p)
        rows[str(p.relative_to(root))]=[len(before),len(after),hashlib.sha256(after).hexdigest()]
        if '--apply' in sys.argv:
            if before!=p.read_bytes():raise ValueError('concurrent edit')
            tmp=p.with_suffix('.glb.tmp')
            with tmp.open('xb') as f:f.write(after)
            tmp.replace(p)
    print(len(rows),sum(a-b for a,b,_ in rows.values()))
    if rows and '--apply' in sys.argv:
        Path(__file__).with_name('optimized.json').write_text(json.dumps(rows,indent=2))
