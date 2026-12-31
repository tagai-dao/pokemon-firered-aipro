"""Build the presentation dais and the gilt mountain screen for the league.
Run Blender --background --factory-startup -P art/coast/honours.py
The scene contains no cast. Godot dresses it directly from the live party.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_coast as build
from build_coast import Part, V, UP, FRONT, SIDE, bpy, cos, sin, pi, tau, lit, rotation, random
from architecture import bracket, lantern, column

HONEY, DARK, GOLD, GILT = "DA9857", "102037", "EABC75", "FFDD93"
INK, NIGHT, PINE, OXIDE = "152D3E", "132A40", "28605E", "7D493B"
PAPER, SKY, LIGHT = "FF00FF", "0000FF", "FFFF00"


def dais():
    p=Part("Medal")
    for y,height,r,top,c in [
        (-.389,.103,1.51,1.56,DARK),(-.287,.041,1.56,1.525,HONEY),
        (-.248,.136,1.482,1.426,INK),(-.119,.028,1.435,1.445,GOLD),
        (-.093,.054,1.453,1.486,PINE),(-.04,.032,1.483,1.465,GILT),
        (-.009,.009,1.465,1.447,'4E7371')]:
        p.tube((0,y,0),(0,y+height,0),r,top,c,80,smooth=False)
    p.tube((0,.001,0),(0,.006,0),1.081,1.081,"74918A",72)
    for r,w,c in [(1.406,.013,GOLD),(1.163,.011,GOLD),(1.083,.021,LIGHT),(.917,.006,GILT)]:
        p.ring((0,.009,0),r,w,.011,c,64,False)
    for k in range(40):
        t=k*tau/40
        radial=V((sin(t),0,cos(t)))
        anchor=radial*1.254+UP*.013
        radius=.047 if k%5 else .092
        p.box(anchor,(radius,.017,radius),GILT,rotation('Y',45+9*k))
        p.box(radial*1.467-UP*.187,(.078,.078,.037),GOLD,
              rotation('Y',9*k) @ rotation('Z',45))
    return p


def disc():
    p=Part("FullMoon")
    center=V((0,2.18,-5.18))
    p.tube(center-FRONT*.08,center,1.936,1.936,PAPER,96)
    for r,w,h,c in [(2.156,.024,.03,GOLD),(2.096,.078,.10,INK),(2.04,.019,.03,HONEY),
                    (1.97,.057,.072,GOLD),(1.934,.013,.024,LIGHT)]:
        p.ring(center+FRONT*.038,r,w,h,c,96)
    for k in range(8):
        a=tau*k/8
        radial=V((sin(a),cos(a),0.))
        at=center+radial*2.137+FRONT*.117
        p.box(at,(.197,.197,.083),INK,rotation("Z",45))
        p.box(at+FRONT*.044,(.152,.152,.012),GOLD,rotation("Z",45))
        p.box(at+FRONT*.051,(.105,.105,.02),LIGHT,rotation("Z",45))
    return p


def screen():
    p=Part("NightRanges")
    p.box((0,2.88,-5.81),(29.,9.7,.49),SKY)
    p.box((0,-.52,-.42),(26.,.24,18.),'162D39')
    # Layered cut paper mountains against the silk disc.
    rng=random.Random(71)
    for k,(base,z,col) in enumerate([(2.03,-5.02,'416775'),(1.254,-4.84,'285463'),
                                      (.743,-4.68,'1B4553'),(.314,-4.39,'163443')]):
        last=None
        for i in range(101):
            x=(i-50)*.154
            h=base+.132*abs(x)+.34*sin(x*1.36+k*5.1)+.111*sin(x*4.174-k*.73)+rng.uniform(-.116,.116)
            y=max(-.284,h-.153*k-.254)
            top=p.point((x,y,z),lit(col,1.29))
            low=p.point((x,-.525,z),lit(col,.673))
            if last:
                p.face([last[0],top,low,last[1]],outward=FRONT)
                if k in [0,1]:
                    p.beam(last[2],V((x,y,z+.024)),.012,lit(GOLD,.85),.014)
            last=(top,low,V((x,y,z+.024)))
    for i in range(57):
        x,y=rng.uniform(-8.,8.),rng.uniform(.48,5.)
        if x*x+(y-2.18)**2<5.6:continue
        s=rng.uniform(.019,.057)
        p.box((x,y,-5.48),(s,s,.01),LIGHT,rotation('Z',45))
    for row in range(8):
        p.box((0,-.398,4.53-row*1.21),(20.,.012,.017),PINE)
    return p

def nave():
    p=Part("VermilionBays")
    for side in [-1,1]:
        for x,z,h in [(2.813,-4.184,4.56),(5.232,-4.184,4.56),(4.94,-.273,4.482),(5.28,3.741,4.31)]:
            column(p,side*x,z,h,-.39,.154)
            bracket(p,side*x,h-.35,z,1.79)
        for i in range(9):
            x=side*(3.101+i*.231)
            for y,sz,c in [(1.63,.11,INK),(1.63,.038,GOLD)]:
                p.box((x,y,-4.124 if sz>.1 else -4.056),(sz,4.11,.063),c)
            for y in [.574,3.24]:
                p.box((x,y,-3.988),(.076,.076,.061),GILT,rotation("Z",45))
        for y in [.238,.63,.691,2.945,3.186,3.296]:
            p.box((side*4.09,y,-4.023),(2.53,.058,.122),GOLD if y==.691 else OXIDE)
        for x,z,y,scale in [(2.231,-3.83,2.743,1.29),(3.958,-3.81,2.421,1.69),
                            (4.094,-.74,2.954,1.217)]:
            lantern(p,x*side,y,z,scale)
            p.tube((x*side,y+.25*scale,z),(x*side,5.1,z),.011,.011,GOLD,5)
        for i in range(7):
            x=(1.704+i*.467)*side
            p.box((x,-.043,-2.917),(.134,.673,.123),OXIDE)
            p.box((x,.305,-2.917),(.142,.063,.147),HONEY)
            p.tube((x,.34,-2.917),(x,.479,-2.917),.078,.112,LIGHT,8)
            p.tube((x,.48,-2.917),(x,.532,-2.917),.118,.036,GOLD,8)
    for y,h,c in [(.003,.078,OXIDE),(.115,.036,GOLD),(.166,.062,OXIDE)]:
        p.box((0,y,-2.917),(10.411,h,.095),c)
    for y,h,c in [(3.816,.081,GOLD),(4.022,.194,OXIDE),(4.158,.078,GILT)]:
        p.box((0,y,-4.077),(11.,h,.213),c)
    return p


def main():
    build.OUT=build.OUT/'halls'
    build.OUT.mkdir(exist_ok=True)
    build.export("honours",[dais(),disc(),screen(),nave()])
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(build.SOURCE/"honours.blend"))
    (build.SOURCE/"honours.json").write_text(json.dumps(build.INVENTORY,indent=2)+"\n")


if __name__=="__main__":
    main()
