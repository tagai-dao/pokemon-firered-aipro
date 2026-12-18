from mesh_weights import SOURCE, audit, FLOAT
from tempfile import TemporaryDirectory
from pathlib import Path
import json,struct

with TemporaryDirectory() as folder:
    data = bytearray((SOURCE/'kanto/59.glb').read_bytes())
    n = struct.unpack_from('<I',data,12)[0]
    g = json.loads(data[20:20+n])
    i = g['meshes'][next(x['mesh'] for x in g['nodes'] if 'skin' in x)]['primitives'][0]['attributes']['WEIGHTS_0']
    a = g['accessors'][i]
    w = 28+n+a.get('byteOffset',0)+g['bufferViews'][a['bufferView']].get('byteOffset',0)
    src = Path(folder)/'input.glb'
    dst = Path(folder)/'review.glb'
    FLOAT.pack_into(data,w,0.25,0.25,0,0)
    src.write_bytes(data)
    assert audit(src,dst)['drift']>=1
    assert audit(dst)['drift']==0
    assert src.read_bytes()==data
    try:
        audit(src,dst)
    except FileExistsError:
        pass
    else:
        raise AssertionError('overwrote copy')
    FLOAT.pack_into(data,w,0,0,0,0)
    src.write_bytes(data)
    try:
        audit(src,Path(folder)/'bad.glb')
    except ValueError:
        pass
    else:
        raise AssertionError('accepted zero weights')
print('PASS normalization, overwrite protection, zero rejection')
