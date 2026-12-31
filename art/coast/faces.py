#!/usr/bin/env python3
"""Match the reviewed expression sheets by GLB texture AND actual UV bounds.

No image data is changed. Run from the repository root with --check to
validate the table or with --write after inspecting new artwork.
"""
import argparse
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIBRARY = ROOT / "project/assets/aipro_3d/kanto"
OUTPUT = ROOT / "project/scripts/coast/face_tiles.gd"

# A glTF file can wrap a coordinate by several whole turns. The neutral
# eyelids occupy the top-left tile here, and the lower-left tile below.
FORWARD = {
    1,2,3,4,5,6,7,8,9,11,13,16,17,18,19,20,21,22,23,24,26,27,28,29,30,31,
    32,33,34,36,37,38,39,43,45,50,52,53,54,55,56,57,58,59,61,62,64,65,66,67,
    68,69,70,71,73,74,75,76,78,79,80,86,87,94,104,105,107,112,115,122,123,127,
    129,130,137,138,139,142,144,145,147,148,151
}
REVERSE = {90,91,96,98,101,106,108,111,113,114,116,117,118,124,125,126,141}
# Images with generic material names or just a single pair of eyes across.
MAPPED = {1:2,6:0,94:1,90:1,91:1,96:1,98:1,101:2,106:1,108:1,111:2,113:2,
          114:2,116:1,117:0,118:2,124:1,125:1,126:4,141:1,25:1,133:1,134:1,135:0,136:0}
# A few exported atlases are split into four columns or used by multiple
# independent heads. Their non-standard offsets live in expression.gd.
FORWARD |= {35,40,84,85,89,146}
REVERSE |= {99,102,119,128}
MAPPED.update({35:0,40:2,99:1,119:1,128:1})
WIDE = {25,89,99,133,134,135,136}
UNUSUAL={35,40,128,146}
MOUTHS = {26,36,37,39,43,45,113,122,147,148,151}
MOUTHS |= {35,40}
WHOLE = FORWARD | REVERSE | WIDE

def uv_bounds(raw,model,primitive):
    a=model['accessors'][primitive['attributes']['TEXCOORD_0']]
    v=model['bufferViews'][a['bufferView']]
    code,factor={5126:('f',1.),5123:('H',1/65535.),5121:('B',1/255.)}[a['componentType']]
    fmt='<2'+code
    stride=v.get('byteStride',struct.calcsize(fmt))
    base=v.get('byteOffset',0)+a.get('byteOffset',0)
    coords=zip(*(struct.unpack_from(fmt,raw,base+i*stride) for i in range(a['count'])))
    answer=[]
    for values in coords:
        low,high=min(values)*factor,max(values)*factor
        answer.append((((high+low)*.5)%1,high-low))
    return answer

def tiles(i):
    with (LIBRARY/f'{i}.glb').open('rb') as f:
        magic,rev,size,n,chunk=struct.unpack('<4s4I',f.read(20))
        if magic!=b'glTF' or rev!=2:raise ValueError(i)
        model=json.loads(f.read(n))
        f.read(8)
        raw=f.read()
    pairs={}
    for mesh in model['meshes']:
        for p in mesh['primitives']:
            if 'material' not in p or 'TEXCOORD_0' not in p['attributes']:continue
            mat=model['materials'][p['material']]
            paint=mat.get('pbrMetallicRoughness',{}).get('baseColorTexture')
            if not paint:continue
            t=model['textures'][paint['index']]
            source=t.get('source',t.get('extensions',{}).get('EXT_texture_webp',{}).get('source'))
            if source is None:continue
            name=model['images'][source]['name']
            full=f'{i}_{name}'.lower()
            role=0
            if 'iris' in name.lower():
                role=5
            elif (i in MAPPED and name==f'Image_{MAPPED[i]}') or (i not in MAPPED and 'eye' in name.lower()) or (i==102 and name in ('Image_0','Image_1','Image_2','Image_3','Image_4')) or (i==146 and '_ey_' in name):
                role=(3 if i in (25,89) else 4) if i in WIDE else (2 if i in REVERSE else 1)
            elif i in MOUTHS and ('mouth' in name.lower() or 'mouth' in mat.get('name','').lower()):
                role=7 if i in REVERSE else 6
            if not role:continue
            if role!=5:
                (u,w),(v,h)=uv_bounds(raw,model,p)
                if i in UNUSUAL:
                    if w>.259 or h>.488:raise ValueError((i,mat['name'],'oversize custom tile',w,h))
                    pairs[full]=role
                    continue
                if h>.259 or w>(2.01 if i==99 else 1.01 if role in (3,4) else .515):
                    raise ValueError((i,mat['name'],'span',w,h))
                if abs(v-(.875 if role in (2,4,7) else .125))>.071:
                    raise ValueError((i,mat['name'],'v',v))
            pairs[full]=role
    if not any(kind<=4 for kind in pairs.values()):raise ValueError(f'No eyelids for {i}')
    return pairs

def generate():
    result=['extends RefCounted','## Generated from the local materials by art/coast/faces.py.',
            '## 1/2 tiled lids, 3/4 full-width lids, 5 iris, 6/7 mouth.',
            '## Even lid profiles and mouth 7 start at the bottom of the texture.',
            'const TILES := {']
    for i in sorted(WHOLE):
        for key,kind in tiles(i).items():
            result.append(f'\t"{key}":{kind},')
    result.extend(['}', ''])
    return '\n'.join(result)

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--write',action='store_true')
    ap.add_argument('--check',action='store_true')
    args=ap.parse_args()
    text=generate()
    if args.write:OUTPUT.write_text(text)
    if args.check and text!=OUTPUT.read_text():raise ValueError("Face table differs")
    print("UV checked:",len(WHOLE),"species,",len(text.splitlines())-6,"materials")
