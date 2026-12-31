"""Cross-sections of a supplied skinned mount, in rider space and metres.

Pass a scratch folder created by verification/rider_album.gd with
'metrics shell' to this script. Mesh samples stay outside the shipped files.
"""
from pathlib import Path
import json
import argparse
import numpy as np


def surfaces(path):
    parts=[]
    for material,vertices,indices in json.loads(path.read_text()):
        array=np.asarray(vertices,dtype=float).reshape(-1,3)
        parts.append((material,array[np.asarray(indices).reshape(-1,3)] if indices else array.reshape(-1,3,3)))
    return np.concatenate([p[1] for p in parts])


def cross(tris,x,z,cap=10.):
    a=tris[:,0]
    e=tris[:,1]-a
    f=tris[:,2]-a
    det=e[:,0]*f[:,2]-e[:,2]*f[:,0]
    with np.errstate(invalid='ignore',divide='ignore'):
        u=((x-a[:,0])*f[:,2]-(z-a[:,2])*f[:,0])/det
        v=(e[:,0]*(z-a[:,2])-e[:,2]*(x-a[:,0]))/det
        alt=a[:,1]+u*e[:,1]+v*f[:,1]
    cut=alt[(u>=-1e-6)&(v>=-1e-6)&(u+v<=1.000001)&(alt<cap)]
    return round(cut.max().item(),3) if cut.size else None


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('folder',type=Path)
    opts=ap.parse_args()
    for path in sorted(opts.folder.glob('*-surface.json')):
        label=path.name.split('-')[0]
        tris=surfaces(path)
        print(label,len(tris))
        center={'Arcanine':.301,'Dragonite':-.264,'Lapras':-.2}[label]
        for dz in [-.336,-.224,-.112,0.,.112,.224,.336]:
            z=center+dz
            print('%.3f'%z,[cross(tris,x,z) for x in (0.,.11,.16,.22,.28,.34,.40,.46,.52,.58,.64)])
if __name__=='__main__':
    main()
