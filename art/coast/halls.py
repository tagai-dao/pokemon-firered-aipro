"""Original cutaway modules for story interiors.
Blender --background --factory-startup -P art/coast/halls.py
Working frame +Y up, +Z points toward the street. Units are metres.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_coast as build
from build_coast import Part, V, UP, SIDE, FRONT, bpy, cos, sin, pi, tau, lit, rotation, random
from architecture import column, lantern, bracket, pot

# Replace these linear colour keys with the current building's glazes.
ENAMEL, GLAZE, LIGHT, REEDS = "FF00FF", "0000FF", "FFFF00", "00FF00"
OAK, DARK, MAPLE, TEAK, HONEY = "995738", "462D29", "C47B43", "80432B", "E8B872"
STONE, ASH, TILE, COPPER, BLACK = "AAA597", "E0D9C4", "3A474E", "B87F43", "202B2C"


def eaves():
    """2.4 m flared roof course. Deliberately below an actor's waist."""
    p = Part("CloudEaves")
    p.box((0, .315, .343), (2.4, .63, .19), TEAK)
    for y, z, h, d, c in [(.067, .41, .14, .18, STONE), (.386, .52, .26, .25, OAK),
                            (.46, .751, .152, .28, DARK), (.451, .898, .039, .025, HONEY),
                            (.65, .102, .09, .31, ENAMEL), (.712, .051, .044, .356, HONEY)]:
        p.box((0, y, z), (2.4, h, d), c)
    def pt(x, t):
        return V((x, .561 + .177 * (1 - t)**1.7, .038 + .951*t))
    for j in range(15):
        x = -1.2 + j*.16
        # Ridged rolled tiles and the pan between rolls.
        for k in range(3):
            u, v = k / 3, (k + 1) / 3
            p.prism([pt(x, u), pt(x, v), pt(x+.16, v), pt(x+.16, u)], (0, -.041, 0),
                    lit("4F6869", .973+.14*cos(j*2+k)))
            p.tube(pt(x,u)-FRONT*.016, pt(x,v)+FRONT*.021, .038, .042, GLAZE, 7, closed=False)
        drip=pt(x,1)
        p.tube(drip, drip+FRONT*.048, .052,.055, TILE, 9)
        p.tube(drip+FRONT*.044, drip+FRONT*.057, .036,.034, COPPER if j%3 == 0 else '728681', 8)
        p.box((x,.43,.721),(.078,.073,.697),DARK)
    p.tube((-1.2,.731,.048),(1.2,.731,.048),.047,.047,GLAZE,10)
    return p


def landing():
    """Stone bridge with chamfered anti-slip edging and a woven runner."""
    p = Part("Landing")
    p.box((0,-.34,.991),(2.4,.254,2.27),DARK)
    for i in range(12):
        y = .010 if i < 8 else .01-(i-7)*.138
        z=.136+i*.27
        p.box((0,y-.113,z),(2.398,.22,.267),lit(STONE,1.0+.07*cos(i*2)))
        if i>=8:
            p.box((0,y-.012,z+.119),(2.399,.031,.042),ASH)
        else:
            p.box((0,y+.001,z),(1.43,.006,.267),ENAMEL)
            for sign in (-1,1):
                p.box((sign*.659,y+.006,z),(.023,.006,.269),HONEY)
                p.box((sign*.847,y+.002,z),(.015,.007,.257),TILE)
    for j in range(2):
        for k in (-1,1):
            p.beam((k*.21,.025,.767+.23*j),(0,.025,.861+.23*j),.032,HONEY,.019)
    return p


def rails():
    p=Part("PineRail")
    p.box((0,-.238,1.339),(.243,.53,2.948),STONE)
    for y, w, h, c in [(.031,.259,.076,ASH),(.105,.132,.086,DARK),(.49,.132,.089,TEAK),(.543,.156,.042,OAK),(.563,.129,.012,HONEY)]:
        p.box((0,y,1.26),(w,h,2.487),c)
    for i in range(7):
        z=.35+i*.297
        p.box((0,.293,z),(.067,.39,.067),TEAK)
        if i%2==0:
            p.box((0,.163,z),(.094,.052,.094),MAPLE)
            p.box((0,.376,z),(.085,.082,.085),ENAMEL)
        if i:
            for sign in (-1,1):
                p.beam((0,.202,z-.136+.145*sign),(0,.374,z-.136),.034,MAPLE)
    for z in [.041,2.443]:
        p.box((0,.379,z),(.194,.644,.194),TEAK)
        for y,w,h,c in [(.215,.234,.088,OAK),(.576,.234,.082,ENAMEL),(.624,.229,.028,HONEY),(.715,.214,.077,BLACK)]:
            p.box((0,y,z),(w,h,w),c)
        p.bulb((0,.779,z),(.094,.125,.094),COPPER,10,5)
    return p


def lantern_post():
    p=Part("GlazedLamp")
    for y, w, h, col in [(-.223,.534,1.1,STONE),(.382,.442,.187,ASH),(.538,.342,.162,TEAK),
                          (.679,.493,.151,ENAMEL),(.779,.523,.057,HONEY),(.837,.601,.108,DARK),
                          (.943,.52,.05,COPPER),(1.145,.411,.394,LIGHT),(1.331,.515,.064,TEAK)]:
        p.box((0,y,0),(w,h,w),col)
    for x in [-.216,.216]:
        for z in [-.216,.216]:
            p.box((x,1.151,z),(.051,.42,.051),DARK)
            p.beam((x,.987,z),(x*.32,1.29,z),.018,OAK)
    for k in range(4):
        p.tube((0,1.344+k*.052,0),(0,1.39+k*.052,0),.505-.09*k,.397-.09*k,GLAZE,8,smooth=False)
    p.tube((0,1.546,0),(0,1.604,0),.114,.097,COPPER,8)
    p.bulb((0,1.651,0),(.068,.103,.068),HONEY,10,4)
    return p

def screen():
    """2.4 m battens and silk lattice. Wall-facing side looks north."""
    p=Part("ApricotScreen")
    for y,h,c,z,d in [(.127,.225,STONE,.05,.19),(.385,.267,OAK,.019,.109),
                        (.571,.084,HONEY,.05,.162),(.66,.105,TEAK,.059,.16),
                        (1.548,1.756,"E3C999",.033,.046),(2.439,.12,OAK,.082,.18),
                        (2.535,.076,ENAMEL,.07,.216),(2.61,.045,HONEY,.092,.249),
                        (2.796,.3,DARK,.03,.187),(2.965,.084,TEAK,.12,.302)]:
        p.box((0,y,z),(2.4,h,d),c)
    for i in range(4):
        x=-.9+i*.6
        for k in [-1,1]:
            p.box((x+k*.283,1.549,.102),(.047,1.73,.055),DARK)
            p.box((x+k*.184,1.549,.095),(.028,1.73,.054),TEAK)
        for j in range(3):
            y=1.012+j*.534
            for k in [-1,1]:
                p.beam((x,y-.226,.115),(x+k*.184,y,.115),.023,TEAK)
                p.beam((x+k*.184,y,.115),(x,y+.226,.115),.023,TEAK)
            p.box((x,y,.112),(.059,.059,.049),ENAMEL,rotation('Y',0) @ rotation('Z',45))
        p.box((x,2.78,.132),(.17,.203,.055),ENAMEL)
        p.box((x,2.78,.173),(.099,.099,.057),HONEY,rotation('Z',45))
    for x in (-1.138,1.138):
        column(p,x,.12,2.445,r=.085)
        bracket(p,x,2.401,.139,.64)
    return p


def pots():
    p=Part("CourtyardGreen")
    rng=random.Random(422)
    p.box((0,-.606,0),(2.407,.307,1.3),'4B5949')
    for j in range(12):
        x,z=rng.uniform(-1.194,1.194),rng.uniform(-.589,.573)
        r=rng.uniform(.092,.44)
        p.bulb((x,-.434,z),(r,.69*r,.86*r),rng.choice([ASH,STONE,'6D7D73']),7,3,.226,seed=j,smooth=False)
    for x,z,h in [(-.75,.157,.437),(.223,-.08,.509),(.835,.124,.36)]:
        c=V((x,-.4,z))
        for j in range(21):
            a=j*2.399
            d=V((sin(a),0,cos(a)))
            tangent=V((cos(a),0,-sin(a)))
            length=(.98+.258*rng.random())*h
            drop=.38+.5*rng.random()
            base=c+d*.12
            middle=base+d*length*.41+UP*length*drop
            top=base+d*length*.886+UP*(length*(drop-.243))
            col=lit(REEDS,rng.uniform(.28,.83))
            mid=p.point(middle+UP*.045,col)
            start=p.point(base,lit(col,.45))
            end=p.point(top,lit(col,1.03))
            for k in [-1,1]:
                outer=p.point(middle+tangent*k*.091,lit(col,.814))
                p.face([start,mid,outer],outward=UP)
                p.face([mid,end,outer],outward=UP)
            if j%7==1:
                q=middle+UP*.022
                for k in range(5):
                    u=q+V((.037*cos(k*1.2566),.061,.037*sin(k*1.2566)))
                    p.bulb(u,(.036,.031,.034),'E18E75' if j<10 else 'F3CB8B',5,2)
    return p


def rock():
    p=Part("QuartzShelf")
    rng=random.Random(9913)
    for i in range(23):
        x=rng.uniform(-1.2,1.2)
        z=rng.uniform(.03,1.36)
        r=.105+rng.uniform(0,.54)
        y=rng.uniform(.13,.67)
        p.bulb((x,.198-.55*z,z),(r,y,.77*r),lit("596369",.53+.64*rng.random()),
               7,4,.245,seed=27+i,smooth=False)
    for i in range(14):
        x=rng.uniform(-1.,1.)
        z=rng.uniform(.5,1.5)
        r=rng.uniform(.062,.172)
        p.bulb((x,.4-.49*z,z),(r,.72*r,r),lit("9DABB0",rng.uniform(.63,1.05)),
               5,3,.168,seed=73+i,smooth=False)
    return p


def quartz():
    """Separate clusters let a passage scatter minerals without repeating the shelf."""
    p=Part("Vein")
    rng=random.Random(9156)
    for k in range(7):
        angle=k*2.401
        offset=.077*k
        root=V((cos(angle)*offset,-.23,sin(angle)*offset*.63))
        height=.84-.08*k+rng.uniform(-.073,.07)
        stem=root+V((.23*cos(angle),height,.135*sin(angle)))
        tip=stem+(stem-root)*.285
        p.tube(root,stem,.145,.092,'458098',5,smooth=False)
        p.tube(stem,tip,.092,.002,'00FFFF',5,smooth=False)
        p.tube(root+(stem-root)*.93,stem,.1,.10,'89CFD7',5,smooth=False)
    return p


def crags():
    """A broken band of slate and ice. The back is flush with the wall."""
    p=Part("Strata")
    rng=random.Random(145)
    intervals=[-1.20,-.91,-.554,-.101,.145,.634,.861,1.2]
    def cell(x,y,w,h):
        a,b=w*rng.uniform(.14,.261),h*rng.uniform(.12,.217)
        corners=[(x,y+b),(x+a,y),(x+w-a,y),(x+w,y+b),(x+w,y+h-.6*b),
                 (x+w-a,y+h),(x+.53*a,y+h),(x,y+h-b)]
        rings=[]
        depth=rng.uniform(.089,.217)
        grade=rng.uniform(.82,1.17)
        for z,contraction,shade in [(-.019,0.,.43),(.51*depth,.048,.697),(depth,.177,1.)]:
            row=[]
            for j,(u,v) in enumerate(corners):
                xx=u+contraction*(x+.5*w-u)
                yy=v+contraction*(y+.5*h-v)
                color=lit("8796a3",grade*shade*(.591+.619*yy/2.8)*rng.uniform(.86,1.13))
                row.append(p.point((xx,yy,z*(1.+rng.uniform(-.138,.14))),color))
            rings.append(row)
        for lo,hi in zip(rings,rings[1:]):
            for k in range(len(lo)):
                p.face([lo[k-1],lo[k],hi[k],hi[k-1]])
        top=p.point((x+.59*w,y+.644*h,depth*1.234),lit("9daeb7",grade*(.87+.21*y)))
        for k in range(len(rings[-1])):
            p.face([rings[-1][k-1],rings[-1][k],top],outward=FRONT)
    for i,(left,right) in enumerate(zip(intervals,intervals[1:])):
        belt=rng.uniform(.276,.547)
        seam=rng.uniform(1.142,2.55)
        cell(left-.012,-.03,right-left+.026,belt+.073)
        cell(left-.012,belt,right-left+.026,seam-belt+.08)
        cell(left-.012,seam,right-left+.026,2.82-seam)
    return p


def night_steps():
    p=Part("Underpass")
    for i in range(12):
        y=.021-max(i-3,0)*.077
        z=.146+.278*i
        gain=.28+.79*(1.-i/12.)
        p.box((0,y-.119,z),(2.399,.232,.279),lit("62717c",gain))
        p.box((0,y-.005,z+.12),(2.373,.01,.028),lit("9cabb4",gain))
        for sign in [-1,1]:
            p.box((sign*1.112,y+.05,z),(.181,.187,.265),lit("94a1a6",gain))
            if i%3==1:
                p.box((sign*1.112,y+.149,z),(.104,.015,.075),"00ffff")
    for j in [0,1]:
        for sign in [-1,1]:
            p.beam((sign*.214,.034,.413+.219*j),(0,.034,.51+.219*j),.026,"b7e5d8",.024)
    return p


def brass():
    p=Part("CopperStanchion")
    for y,h,w,c in [(-.25,.66,.365,BLACK),(.092,.132,.313,TILE),(.241,.21,.165,ENAMEL),
                   (.432,.152,.193,GLAZE),(.566,.156,.207,LIGHT),(.684,.119,.27,COPPER)]:
        p.box((0,y,0),(w,h,w),c)
    return p


def main():
    work=build.OUT/'halls'
    work.mkdir(exist_ok=True)
    build.OUT=work
    parts=[eaves(),landing(),rails(),lantern_post(),screen(),pots(),rock(),brass(),quartz(),crags(),night_steps()]
    build.export("gatehouse",parts)
    # Separate the parts in the .blend source for visual inspection.
    for i,part in enumerate(parts):
        bpy.data.objects[part.name].location=(3.34*(i%4),-4.427*(i//4),0)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(build.SOURCE/"gatehouse.blend"))
    (build.SOURCE/"gatehouse.json").write_text(json.dumps(build.INVENTORY, indent=2)+"\n")


if __name__=="__main__":
    main()
