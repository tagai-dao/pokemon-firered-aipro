"""Prepare an L4 local-geometry obscurance job and verify its output before packing."""
from pathlib import Path
import base64, hashlib, json, struct, sys, zlib

def glb(path):
    data=path.read_bytes()
    magic,version,size,n,kind=struct.unpack_from('<4sIII4s',data)
    assert (magic,version,size,kind)==(b'glTF',2,len(data),b'JSON')
    return json.loads(data[20:20+n]),data[28+n:]

def stream(doc,blob,index):
    a=doc['accessors'][index]
    v=doc['bufferViews'][a['bufferView']]
    assert 'byteStride' not in v and 'sparse' not in a
    width={(5126,'VEC3'):12,(5123,'SCALAR'):2}[(a['componentType'],a['type'])]
    start=v.get('byteOffset',0)+a.get('byteOffset',0)
    raw=blob[start:start+width*a['count']]
    assert len(raw)==width*a['count']
    return raw

def parts(doc,blob):
    assert len(doc['meshes'])==1
    for p in doc['meshes'][0]['primitives']:
        a=p['attributes']
        assert 'COLOR_0' not in a and p.get('mode',4)==4
        yield [base64.b64encode(zlib.compress(stream(doc,blob,i))).decode()
               for i in (a['POSITION'],a['NORMAL'],p['indices'])]

REMOTE = """
import torch as t, numpy as np, zlib, base64, hashlib, math
print('DEVICE',t.cuda.get_device_name(),flush=True)
assert 'L4' in t.cuda.get_device_name()
def decode(s,kind):
    return t.from_numpy(np.frombuffer(zlib.decompress(base64.b64decode(s)),kind).copy()).cuda().reshape(-1,3)
points=[]; normals=[]; triangles=[]
for pos,norm,idx in parts:
    x=decode(pos,'<f4')
    points.append(x)
    normals.append(decode(norm,'<f4'))
    triangles.append(x[decode(idx,'<u2').long()])
v=t.cat(points)
n=t.nn.functional.normalize(t.cat(normals),dim=1)
a,b,c=t.cat(triangles).unbind(1)
cross=t.linalg.cross(b-a,c-a)
area=cross.norm(dim=1)*.5
face=t.nn.functional.normalize(cross,dim=1)
# Four equal subtriangles approximate each surface patch. Integrate only
# mutually facing pairs, reducing distant or overlapping contributions.
center=(a+b+c)/3
occ=t.zeros(len(v),device='cuda')
for mid in [center,(center+a)*.5,(center+b)*.5,(center+c)*.5]:
    for k in range(0,len(v),192):
        p=v[k:k+192]; normal=n[k:k+192]
        d=mid[None,:,:]-p[:,None,:]
        r2=d.square().sum(-1).clamp_min_(1e-7)
        f=(d*normal[:,None,:]).sum(-1).clamp_min_(0)
        g=(-(d*face[None,:,:]).sum(-1)).clamp_min_(0)
        weight=(area*.25)/(math.pi*r2+area*.25)
        occ[k:k+192]+=((f*g/r2)*weight*(1-r2/.14**2).clamp_min_(0).square()).sum(1)
assert t.isfinite(occ).all()
values=(.54+.46*t.exp(-1.8*occ)).mul(255).round().to(t.uint8)
print('VERTICES',len(v),'TRIANGLES',len(a),'RANGE',values.min().item(),values.max().item(),flush=True)
raw=values.cpu().numpy().tobytes()
print('AO',signature,hashlib.sha256(raw).hexdigest(),base64.b64encode(zlib.compress(raw)).decode())
"""

def pack(doc,blob,values,dest):
    buf=bytearray(blob)
    start=0
    for p in doc['meshes'][0]['primitives']:
        attrs=p['attributes']
        count=doc['accessors'][attrs['POSITION']]['count']
        block=values[start:start+count]
        assert len(block)==count
        start+=count
        buf.extend(bytes(-len(buf)%4))
        view=len(doc['bufferViews'])
        doc['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=4*count,target=34962))
        attrs['COLOR_0']=len(doc['accessors'])
        doc['accessors'].append(dict(bufferView=view,componentType=5121,normalized=True,count=count,type='VEC4'))
        for value in block:buf.extend((value,value,value,255))
    assert start==len(values)
    doc['buffers'][0]['byteLength']=len(buf)
    h=json.dumps(doc,separators=(',',':')).encode()
    h+=b' '*(-len(h)%4)
    dest.write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(h)+len(buf)+28,len(h),b'JSON')+h+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

if __name__=='__main__':
    source=Path(sys.argv[1])
    doc,blob=glb(source)
    sig=hashlib.sha256(source.read_bytes()).hexdigest()
    if sys.argv[2]=='prepare':
        code='signature='+repr(sig)+'\nparts='+repr(list(parts(doc,blob)))+'\n'+REMOTE
        compile(code,'L4','exec')
        Path(sys.argv[3]).write_text(code)
    elif sys.argv[2]=='pack':
        lines=[s for s in Path(sys.argv[3]).read_text().splitlines() if s.startswith('AO ')]
        assert len(lines)==1
        _,sent,digest,encoded=lines[0].split()
        values=zlib.decompress(base64.b64decode(encoded,validate=True))
        assert sig==sent and hashlib.sha256(values).hexdigest()==digest
        assert 136<=min(values)<max(values)<=255
        pack(doc,blob,values,Path(sys.argv[4]))
