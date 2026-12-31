"""Report cross sections of an unquantized, single-mesh Tripo glTF (from gltfpack -noq).
Positive z faces the street. Each column gives median depth across a doorway.
Use with check_facades.py to avoid cutting a balcony at lintel height.
"""
from pathlib import Path
import sys, struct, json, statistics
from math import sin, cos, radians

def read(src):
    with Path(src).open("rb") as f:
        magic,_,_,n,_=struct.unpack("<4sIIII",f.read(20))
        assert magic==b"glTF"
        j=json.loads(f.read(n))
        assert len(j["meshes"])==1
        p=j["meshes"][0]["primitives"][0]
        a=j["accessors"][p["attributes"]["POSITION"]]
        assert a["componentType"]==5126
        b=j["bufferViews"][a["bufferView"]]
        f.seek(8+b.get("byteOffset",0)+a.get("byteOffset",0),1)
        k=b.get("byteStride",12)
        data=f.read(a["count"]*k)
    return [struct.unpack_from("<fff",data,i*k) for i in range(a["count"])]

def profile(name, angle=0., width=.32, height=.36):
    a=radians(angle)
    vs=[(x*cos(a)+z*sin(a),y,z*cos(a)-x*sin(a)) for x,y,z in read(name)]
    print(Path(name).name, *[(round(min(u),4), round(max(u),4)) for u in zip(*vs)])
    for step in range(9):
        y=(step+.5)*height/9
        row=[]
        for i in range(-5,6):
            x=width*i/10
            ds=[z for u,v,z in vs if abs(u-x)<width*.05 and abs(y-v)<height/18 and z>.035]
            row.append("%4d"%round(statistics.median(ds)*1000) if ds else "   .")
        print("%5.3f"%y,*row)
if __name__=="__main__":
    profile(sys.argv[1], *map(float, sys.argv[2:]))
