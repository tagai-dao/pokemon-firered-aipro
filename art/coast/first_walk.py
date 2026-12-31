#!/usr/bin/env python3
"""Check that the unchanged Studio UI reached the wardrobe or partner garden.

A Zone log proves a map loaded, even while the first-night menu lock is active.
Use the actual screenshots to reject a sequence of keys that only moved the
trainer or changed a tooltip. Review the full resolution photos for labels.
"""
from itertools import combinations
from pathlib import Path
import json
import struct
import subprocess
import sys

from verify_packs import require

def measure(folder):
    data=json.loads((folder/"launch.json").read_text())
    require(data["studio"] and not data["errors"] and not data["blockedOrigins"],"Studio entry")
    coast=data["checkpoint"]=="coast"
    groups=data.get("journey",{})
    require(coast or all(groups.get(k) for k in ("woods","night","wake")),"finish the night prologue first")
    names=(["coast","companion-watch","companion-garden"] if coast else
           ["morning","field-watch","guide-off","guide-on","outfit-1","outfit-2","outfit-3","outfit-4","field-return","field-journal"])
    inputs=[(folder/(n+".png")).read_bytes() for n in names]
    require(all(im.startswith(b"\x89PNG") and struct.unpack(">II",im[16:24])==(1280,720) for im in inputs),"frame dimensions")
    # Read-only decoding. Divide each screenshot into 10 x 10 pixel cells.
    cmd=["ffmpeg","-nostdin","-v","error","-threads","1","-filter_threads","1","-f","image2pipe","-c:v","png","-i","-",
         "-vf","scale=128:72:flags=area","-pix_fmt","rgb24","-f","rawvideo","-"]
    raw=subprocess.run(cmd,input=b"".join(inputs),stdout=subprocess.PIPE,check=True).stdout
    length=128*72*3
    require(len(raw)==len(names)*length,"frame count")
    frames={n:raw[i*length:(i+1)*length] for i,n in enumerate(names)}

    def change(a,b,box=(0,0,128,72)):
        left,top,width,height=box
        def crop(frame):
            return b"".join(frame[(y*128+left)*3:(y*128+left+width)*3] for y in range(top,top+height))
        first,second=crop(frames[a]),crop(frames[b])
        return round(100*sum(abs(p-q)>24 for p,q in zip(first,second))/len(first),2)

    if coast:
        ratios={"wrist":change("coast","companion-watch"),"garden":change("companion-watch","companion-garden")}
        require(min(ratios.values())>35,"partner screen or garden did not open")
        return ratios

    # Four separate models, same fitting-room camera. Compare the character
    # region only, excluding the list of choices on the right.
    looks=min(change(a,b,(21,4,22,56)) for a,b in combinations(names[4:8],2))
    ratios={"wrist":change("morning","field-watch"),"fitting":change("guide-on","outfit-1"),
            "confirm":change("outfit-4","field-return"),"journal":change("field-return","field-journal")}
    require(min(ratios.values())>35,"a menu did not change")
    player=change("morning","field-return",(52,19,22,38))
    room=change("morning","field-return",(5,14,39,45))
    require(looks>8 and player>2 and room<6 and room<player,"wardrobe or return to the same room")
    require(change("guide-off","guide-on",(101,52,27,20))>1,"guide control did not change")
    return dict(ratios,looks=looks,player=player,room=room)

if __name__=="__main__":
    print("STUDIO_INPUT_OK",json.dumps(measure(Path(sys.argv[1])),sort_keys=True))
