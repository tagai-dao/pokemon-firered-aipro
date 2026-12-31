"""Tidewatch signalling station, battened sailboat, tug, and lateen packet.
Original geometry, metres, Y up, bow to +X. Free pivots are local to the GLB.
"""
from pathlib import Path
import sys, json
sys.path.insert(0,str(Path(__file__).resolve().parent))
from curios import (bpy, SOURCE, INVENTORY, export, V, UP, SIDE, FRONT, Part,
    INK, BRONZE, BRICK, HONEY, DEW, RED, TEA, DENIM, GOLD,
    SLATE, OAK, BRASS, BONE, CREAM, BIRCH, FIR, LAKE, SAIL, SWEET, LAMP, PLUM,
    CLAY, EDGE, MIRROR, JADE, NAVY, WHEAT, PORCELAIN, STEEL, GLASS, LACQUER,
    pi, tau, cos, sin, sqrt, lit, rotation, disc, turn, bead, badge, curvetube, hoop)
from harbour import orient
from mathutils import Matrix

DARK='162E36'
TIDE='1D5559'
COPPER='AF5B34'
GREEN='36877D'
MILK='FFEDCD'
DULL='77604F'
CITRUS='EAA52A'
CHAR='3C2F2E'
WINE='862E35'
AZURE='4279A6'
PALE='C9E1DC'
WHITE='FFF6DC'
PAPER='F4E3C1'
NAVY='243C50'
GILT='FFC264'

def station():
    p=Part('Binnacle')
    f=Part('Spyglass','brass')
    v=Part('Flint','glazing')
    bulb=Part('Quartz')
    turn(p,(0,0,0),[(0,.348,DARK),(.058,.348,COPPER),(.114,.298,GOLD),(.135,.298,TIDE),
        (.175,.242,TIDE),(.202,.208,BONE),(.248,.203,TIDE),(.57,.153,DARK),(.623,.18,GOLD),
        (.66,.18,COPPER),(.74,.303,TIDE),(.764,.31,GILT),(.8,.308,TIDE),(.829,.28,MILK),
        (.84,.279,MILK)],n=32)
    for i in range(12):
        a=tau*i/12
        with orient(p,a):
            p.beam((0,.225,.196),(0,.604,.145),.027,GOLD,.021)
            disc(p,(0,.129,.304),.017,.021,BRONZE,FRONT,8)
            if not i%3:
                p.prism([(-.037,.841,.204),(0,.841,.267),(.037,.841,.204),(0,.841,.159)],
                      (0,.008,0),RED if not i else TIDE)
    disc(p,(0,.855,0),.146,.051,GOLD)
    disc(p,(0,.901,0),.093,.059,TIDE)
    for s in [-1,1]:
        p.beam((s*.1,.9,0),(s*.169,.994,0),.055,BRONZE,.074)
        p.beam((s*.169,.984,0),(s*.169,1.17,0),.057,GOLD,.098)
        disc(p,(s*.174,1.17,0),.077,.094,TIDE,SIDE)
        disc(p,(s*.218,1.17,0),.05,.021,GOLD,SIDE,14)
        disc(p,(s*.243,1.17,0),.028,.035,COPPER,SIDE,8)
    # The instrument nods around this local axle, not around the plinth.
    disc(f,(0,0,0),.035,.36,BRONZE,SIDE)
    turn(f,(0,0,0),[(-.406,.058,DARK),(-.379,.061,GOLD),(-.352,.057,COPPER),
        (-.316,.047,TIDE),(-.271,.05,GOLD),(-.249,.091,GOLD),(-.223,.098,TIDE),
        (.048,.112,GOLD),(.067,.121,BRONZE),(.12,.121,GILT),(.142,.122,COPPER),
        (.285,.155,TIDE),(.315,.153,GOLD),(.35,.174,GILT),(.369,.173,TIDE),(.409,.168,DARK),
        (.409,.13,DARK)],axis=FRONT,n=32)
    for s in [-1,1]:
        f.beam((s*.073,0,-.205),(s*.225,-.047,-.274),.018,GOLD)
        f.tube((s*.225,-.042,-.27),(s*.225,-.164,-.295),.026,.029,TIDE)
        bead(f,(s*.225,-.166,-.296),.03,COPPER)
    for z,r in [(-.188,.102),(-.15,.104),(.222,.15),(.247,.153),(.264,.155)]:
        disc(f,(0,0,z),r,.011,GOLD,FRONT)
    v.bulb((0,0,.412),(.146,.146,.045),GLASS,24,10)
    v.bulb((0,0,-.407),(.049,.049,.017),AZURE,20,8)
    bead(bulb,(.032,.054,.45),.021,PALE)
    badge(p,(0,.437,-.196),.079,RED,GOLD)
    # Make the badge readable on the side facing the causeway.
    for s in [-1,1]:
        p.box((s*.256,.852,-.019),(.028,.02,.087),DARK)
    export("pilot_station",[p,f,v,bulb],(0,0,0))

    for part in ['Spyglass','Flint','Quartz']:
        bpy.data.objects[part].location.z += 1.17

# Common edge-planked clinker hull. The underside closes around a central
# keel. Ribs at the forefoot are tighter than those at the stern.
def boat(p,kind,col):
    length=[2.02,1.86,2.19][kind]
    width=[.683,.828,.64][kind]
    def rib(u,t):
        r=width*(1.-.974*abs(u)**(2.08 if u>0 else 3.12))
        shear=(.12+.14*(u>0))*abs(u)**2.25
        return V((length*u,-.469+shear+.94*abs(t)**1.72,t*r))
    trim=[CHAR,DARK,NAVY,WINE,RED,WHITE,col,col,GOLD]
    for j in range(20):
        u=j*.1-1.
        for side in [-1,1]:
            for i in range(9):
                c=lit(trim[i],.91+.09*((j*3)%5)/4.)
                ring=[rib(u+du*.1,side*(i+dt)/9.) for du,dt in [(0,0),(1,0),(1,1),(0,1)]]
                p.face([p.point(a,c) for a in ring],smooth=True,outward=FRONT*side-UP*.45)
            a=rib(u,side);b=rib(u+.1,side)
            p.tube(a,b,.039,.039,GOLD,6)
            for i in range(6):
                pts=[]
                for du,dt in [(0,0),(1,0),(1,1),(0,1)]:
                    v=rib(u+du*.1,side)
                    v.z*=.167*(i+dt)
                    pts.append(p.point(v,lit(OAK,.84+i%2*.17)))
                p.face(pts,outward=UP)
        for u2 in [-1.,1.] if j==0 else []:
            p.beam(rib(u2,0),rib(u2,1)+UP*.195,.069,DARK,.078)
    for side in [-1,1]:
        for i in [-.82,-.55,.16,.57,.842]:
            q=rib(i,side)
            p.tube(q,q+UP*.196,.022,.022,GILT,7)
        curvetube(p,[rib(t/10.,side)+UP*.178 for t in range(-9,10)],.019,CHAR,6)
        for u in [-.572,.298]:
            hinge=rib(u,side)+UP*.188+FRONT*.064*side
            p.tube(hinge,hinge-UP*.201,.013,.013,DULL,6)
            f=hinge-UP*.239
            # A life ring stowed vertically against the gunwale.
            for k in range(20):
                a=tau*k/20
                b=tau*(k+1)/20
                p.tube(f+(SIDE*cos(a)+UP*sin(a))*.133,
                       f+(SIDE*cos(b)+UP*sin(b))*.133,
                       .035,.035,WHITE if k%5 in [2,3] else RED,6)
    for i in range(4):
        disc(p,(.99,.536+.037*i,0),.168-i*.004,.037,BIRCH,UP,13)
    disc(p,(.99,.675,0),.104,.025,TEA,UP,13)
    for s in [-1,1]:
        q=rib(-.82,s*.48)+UP*.524
        disc(p,q,.048,.084,COPPER,UP,10)
    # Rudder and folded oar
    p.box((-length-.041,.226,0),(.179,.612,.069),TIDE)
    p.beam((-.865,.79,-width),(.723,.779,-width),.04,BRONZE)

def deckhouse(p,x,w,h,col,depth,roof,cabin=True):
    y=.522
    p.box((x,y+h*.5,0),(w,h,depth),col)
    p.box((x,y+.061,0),(w+.061,.122,depth+.045),TIDE)
    for s in [-1,1]:
        for dx in [-1,1]:
            p.box((x+dx*(w*.5-.034),y+h*.5,s*depth*.5),(.077,h,.056),BONE)
        if cabin:
            for j in range(3):
                u=x+w*(j-1)*.257
                p.box((u,y+h*.579,s*(depth*.5+.012)),(w*.236,h*.571,.063),GILT)
                p.box((u,y+h*.579,s*(depth*.5+.049)),(w*.182,h*.471,.018),DARK)
                p.box((u,y+h*.635,s*(depth*.5+.064)),(w*.159,h*.302,.014),GLASS)
            p.box((x+s*(w*.5+.014),y+h*.57,0),(.033,h*.566,depth*.773),BRONZE)
            p.box((x+s*(w*.5+.036),y+h*.57,0),(.026,h*.438,depth*.677),GLASS)
    p.box((x,y+h,0),(w+.17,.078,depth+.176),roof)
    p.box((x,y+h+.055,0),(w+.085,.058,depth+.084),lit(roof,1.18))
    for s in [-1,1]:p.box((x,y+h+.026,s*(depth*.5+.087)),(w+.191,.034,.021),GILT)

def flag(p,top,col,k=.96):
    def at(u,v):
        return top+V((-u*.61,-v*.287-.085*u+.074*sin(u*4.),sin(u*8.)*u*.143))*k
    for j in range(9):
        for i in range(3):
            c=WHITE if (i==1 and j in range(3,7)) else col
            q=[p.point(at((j+a)/9,(i+b)/3),c) for a,b in [(0,0),(1,0),(1,1),(0,1)]]
            p.face(q);p.face(q[::-1])

def lug(hull,canvas,x,y,w,h,col,lateen=False,fore=1):
    deck=.564
    top=V((x,deck+h+y+.347,0))
    hull.tube((x,.476,0),top,.057,.029,OAK,10)
    bead(hull,top,.067,GILT)
    flag(canvas,top-UP*.04,col,.711)
    def at(u,v):
        over=.42+.22*v if not lateen else .098+.006*v
        hori=fore*((u-over)*w*(1.-(.41 if not lateen else .987)*v))
        bend=sin(u*pi)*w*.167
        lift=deck+y+v*h+.167*(u-.32)*(1.-v*.58)
        return V((x+hori,lift,bend-.065*hori))
    for i in range(11):
        for j in range(8):
            c=col
            if lateen:
                if i in [1,2] or j in [1]:c=WHITE
            elif j in [1,2,4,5,6]:
                c=lit(MILK,1.0-j*.027)
            tile=[canvas.point(at((i+di)/11,(j+dj)/8),c) for di,dj in [(0,0),(1,0),(1,1),(0,1)]]
            canvas.face(tile);canvas.face(tile[::-1])
    for v in ([.0] if lateen else [i/8 for i in range(9)]):
        curvetube(canvas,[at(i/10,v)+FRONT*.012 for i in range(11)],.016 if lateen else .014,BRONZE,6)
    for u in [0,1]:
        curvetube(hull,[at(u,i/5) for i in range(6)],.016,GILT,6)
        hull.tube(top-UP*.117,at(u,1),.007,.007,BONE,5)

def fleet(kind,name,col):
    p=Part('Planking_'+name)
    cloth=Part('Canvas_'+name)
    lights=Part('Lamp_'+name)
    boat(p,kind,col)
    if kind==0:
        deckhouse(p,-1.044,.819,.562,CLAY,.733,TIDE)
        lug(p,cloth,.169,.407,2.024,1.955,TIDE)
        p.tube((.17,3.157,.0),(1.818,.844,0),.012,.012,PAPER,6)
        p.tube((.17,3.157,.0),(-1.714,.844,0),.012,.012,PAPER,6)
    if kind==1:
        deckhouse(p,.222,1.11,.879,CITRUS,1.05,TIDE)
        turn(p,(-.79,.526,0),[(0,.228,CHAR),(.164,.219,STEEL),(.21,.171,COPPER),
            (.84,.153,WINE),(1.105,.166,RED),(1.248,.178,MILK),(1.395,.185,DARK),
            (1.477,.226,CHAR),(1.542,.226,CHAR)],n=18)
        disc(p,(-.79,2.077,0),.172,.025,DARK,UP,18)
        mast=V((.161,2.72,0))
        flag(cloth,mast-UP*.048,RED)
        p.tube((.16,1.4,0),mast,.04,.029,OAK,10)
        p.beam((.161,2.287,-.551),(.161,2.287,.551),.037,GOLD)
        for s in [-1.,1.]:
            q=V((.161,2.287,s*.51))
            p.tube(mast-UP*.1,q,.011,.011,BONE,5)
            p.tube(q,q-UP*.23,.01,.01,DARK,5)
            bead(lights,q-UP*.255,.065,WHITE,8)
            bead(p,(.884,1.44,s*.493),.088,TIDE,10)
        p.tube((-.103,1.66,.11),(.411,1.66,.11),.044,.117,GOLD,10)
        for i in range(4):
            disc(p,(-1.37,.711+i*.063,0),.161,.077,BRONZE,UP,14)
    if kind==2:
        deckhouse(p,-.431,.841,.339,GLASS,.711,COPPER,False)
        lug(p,cloth,-.189,.461,1.994,2.415,BRICK,True,1)
        lug(p,cloth,-.96,.512,1.014,1.672,WINE,True,-1)
        for a,b in [((-.965,2.93,0),(-.188,3.74,0)),((-.188,3.74,0),(1.983,.849,0))]:
            p.tube(a,b,.012,.012,BONE,5)
    # A distinct, animated lamp on the bow of each incoming vessel.
    at=V(([1.645,1.42,1.82][kind],1.201,0))
    p.tube(at-UP*.603,at+UP*.398,.035,.027,OAK,9)
    disc(p,at+UP*.205,.147,.06,COPPER)
    p.tube(at+UP*.241,at+UP*.373,.154,.044,TIDE,10)
    disc(p,at-UP*.161,.132,.079,GOLD,UP,12)
    lights.bulb(at,(.132,.18,.132),WHITE,12,7)
    export("pilot_"+name,[p,cloth,lights],(5+5*kind,0,0))

if __name__=="__main__":
    station()
    for i,(name,pigment) in enumerate(zip(['junk','tug','packet'],[GREEN,CITRUS,BRICK])):
        fleet(i,name,pigment)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'pilots.blend'),compress=True)
    (SOURCE/'pilots.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
