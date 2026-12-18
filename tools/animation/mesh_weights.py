"""Audit the project's GLB subset. Write only explicit new review copies."""
from pathlib import Path
import struct, json, argparse, math

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1]/'project/assets/aipro_3d'
FLOAT = struct.Struct('<4f')

def audit(path, output=None):
    data = bytearray(path.read_bytes())
    magic,version,size,n,kind = struct.unpack_from('<4sIII4s',data)
    if (magic,version,size,kind) != (b'glTF',2,len(data),b'JSON'):
        raise ValueError(path)
    doc = json.loads(data[20:20+n])
    start = 28+n

    def stream(index, formats):
        a = doc['accessors'][index]
        view = doc['bufferViews'][a['bufferView']]
        codec = formats[a['componentType']]
        off = a.get('byteOffset',0)
        stride = view.get('byteStride',codec.size)
        begin = start + view.get('byteOffset',0)
        if (view['buffer'] != 0 or 'sparse' in a or a.get('normalized') or
            a['type']!='VEC4' or stride < codec.size or off < 0 or
            off+(a['count']-1)*stride+codec.size > view['byteLength'] or
            begin < start or begin+view['byteLength'] > len(data)):
            raise ValueError((path,index))
        return range(begin+off,begin+off+stride*a['count'],stride),codec

    seen = set()
    vertices = invalid = drift = 0
    maximum = 0.
    patches = {}
    for node in doc['nodes']:
        if 'skin' not in node:
            continue
        count = len(doc['skins'][node['skin']]['joints'])
        for primitive in doc['meshes'][node['mesh']]['primitives']:
            attrs = primitive['attributes']
            if 'WEIGHTS_1' in attrs:
                raise ValueError('multiple influence sets unsupported')
            key = (attrs['WEIGHTS_0'],attrs['JOINTS_0'],count)
            if key in seen:
                continue
            seen.add(key)
            ws,_ = stream(key[0],{5126:FLOAT})
            js,codec = stream(key[1],{5121:struct.Struct('<4B'),5123:struct.Struct('<4H')})
            if len(ws)!=len(js) or len(ws)!=doc['accessors'][attrs['POSITION']]['count']:
                raise ValueError(path)
            vertices += len(ws)
            for w,j in zip(ws,js):
                values = FLOAT.unpack_from(data,w)
                total = sum(values)
                if not math.isfinite(total) or total<=1e-8 or min(values)<0 or max(codec.unpack_from(data,j))>=count:
                    invalid += 1
                    continue
                err = abs(total-1)
                maximum = max(maximum,err)
                if err>1e-5:
                    drift += 1
                    if output:
                        if any(k in doc['accessors'][key[0]] for k in ('min','max')):
                            raise ValueError('weight bounds require re-export')
                        patches[w] = tuple(v/total for v in values)
    if output:
        if invalid or not drift:
            raise ValueError('invalid or no repairable weights')
        for offset,values in patches.items():
            FLOAT.pack_into(data,offset,*values)
        with output.open('xb') as f:
            f.write(data)
    return dict(vertices=vertices,invalid=invalid,drift=drift,max_error=maximum)

if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--normalize',nargs=2,type=Path)
    args = ap.parse_args()
    if args.normalize:
        src,dst = args.normalize
        print(audit(src,dst),audit(dst))
    else:
        rows = {str(p.relative_to(SOURCE)):audit(p) for p in sorted(SOURCE.rglob('*.glb'))}
        if not rows:
            raise ValueError(SOURCE)
        (HERE/'mesh_weights.json').write_text(json.dumps(rows,indent=2)+'\n')
        print(len(rows),sum(bool(r['vertices']) for r in rows.values()))
        for key in ['vertices','invalid','drift']:
            print(key,sum(r[key] for r in rows.values()))
