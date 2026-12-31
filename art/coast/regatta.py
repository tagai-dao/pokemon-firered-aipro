"""Coastal time trial kit. Blender -b --factory-startup -P art/coast/regatta.py
+Y is up, -Z is the direction of the course. Parts are one draw each.
"""
import sys,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (bpy,SOURCE,INVENTORY,Part,V,Matrix,SIDE,UP,FRONT,pi,tau,cos,sin,
                         sqrt,lit,random,export,rotation)
from architecture import (DARK,COLUMN,BEAM,CYPRESS,LARCH,PAPER,SLATE,TILE,CLAY,
                          COPPER,BRONZE,HONEY,LIME,STONE,JADE,LAKE,column,bracket,lantern)
from market import hoop,curvetube,lozenge
GOLD="F5BA53"
JADE="147C73"
MINT="57DBBB"
RED="D04F32"
TEAL="1B535C"
INK="193542"
PAPER="FFF5CE"
SUN="E69636"
BRASS="BD7E3E"

def spire():
    p=Part("SignalHouse")
    def cyl(y,h,r,t,c,n=8):
        p.tube((0,y,0),(0,y+h,0),r,t,c,n,True,False)
    def vec(j,r=1):
        return V((cos(j*pi/4)*r,0,sin(j*pi/4)*r))
    cyl(-.7,1.43,4.84,4.27,'909188')
    cyl(.66,.25,4.33,4.31,LIME)
    for level in range(5):
        y=.882+level*2.937
        w=3.26-level*.286
        cyl(y,.24,w+.39,w+.39,BEAM)
        cyl(y+.24,2.28,w,w,'FBE5B7' if level!=4 else 'FFFFC9')
        for k in range(8):
            d=vec(k)
            f=vec(k+1)
            for j in range(4):
                e=d.lerp(f,j/4.)
                point=UP*y + e*(w+.05)
                p.beam(point,point+UP*2.381,.162 if j==0 else .061,RED)
                if j==0:
                    p.bulb(point+UP*2.272,(.311,.202,.31),GOLD,6,3)
            for j in range(3):
                a=UP*(y+.86)+(w+.077)*d.lerp(f,(j+.35)/3)
                b=UP*(y+.86)+(w+.077)*d.lerp(f,(j+.89)/3)
                p.beam((a+b)*.5,(a+b)*.5+UP*1.097,(a-b).length,TEAL if level<4 else GOLD,.087)
                p.beam(a+UP*.69,b+UP*.69,.047,BRASS)
            a=d*(w+.766)+UP*(y+.203)
            b=f*(w+.766)+UP*(y+.203)
            for j in range(5):
                pt=a.lerp(b,j/5)
                p.beam(pt,pt+UP*.61,.065,RED)
            for m in [.22,.58]:p.beam(a+UP*m,b+UP*m,.072,COLUMN if m<.4 else RED)
        for h,r,c in [(.054,w+.948,TEAL),(.124,w+.967,RED),(2.16,w+.263,RED),(2.258,w+.736,BRASS)]:
            cyl(y+h,.105,r,r,c)
        for k in range(8):
            d,f=vec(k),vec(k+1)
            crest=2.66 if level<4 else 4.79
            for j in range(11):
                def vertex(t,u):
                    flare=.431*abs(t*2.-1.)**4
                    radius=(w+1.393)*(1-u)+(w-.609 if level!=4 else .184)*u
                    return d.lerp(f,t)*radius+UP*(y+2.31+flare*(1.-u)+(crest-2.31)*(u**1.55))
                edge=vertex(j/11,0);nxt=vertex((j+1)/11,0)
                p.beam(edge,nxt,.17,TEAL)
                p.beam(edge+UP*.081,nxt+UP*.081,.058,HONEY)
                for i in range(3):
                    a,b=vertex(j/11,i/3),vertex((j+1)/11,i/3)
                    c,e=vertex((j+1)/11,(i+1)/3),vertex(j/11,(i+1)/3)
                    p.face([p.point(q,lit('3F6068',.93+.09*cos(j*6.))) for q in [a,b,c,e]],outward=UP)
                    p.tube(a,e,.061 if j else .126,.05 if j else .126,SLATE if j else BRASS,5,False)
                if j==0:
                    p.tube(edge,edge+d*.113+UP*.323,.129,.022,BRASS,7)
                    if level in [0,3]:
                        p.bulb(edge-UP*.359,(.144,.211,.141),RED,9,5)
                        p.beam(edge-UP*.151,edge-UP*.809,.021,GOLD)
    y=.882+4*2.937+4.7
    cyl(y,1.557,.091,.038,BRASS)
    for i in range(6):
        r=.303-.039*i
        cyl(y+.28*i,.161,r,r*.63,GOLD,14)
    p.bulb((0,y+1.63,0),(.181,.296,.183),GOLD,12,6)
    export("signal_tower",[p],(-29,3,0))

def junk():
    p=Part("Oriole")
    hull=[]
    for k in range(17):
        t=k/8.-1.
        z=t*4.41
        r=.39+1.057*(1.-t**4)
        y=.858+t**4*(.78-.33*t)
        ring=[]
        for s,h,c in [(-1,y,BEAM),(-.856,.028,'703529'),(-.673,-.33,TEAL),(.673,-.33,TEAL),(.856,.028,'703529'),(1,y,BEAM)]:
            ring.append(V((s*r,h,z)))
        if k:
            for j in range(6):
                c=BEAM if j==0 else ('6A4431' if j!=3 else TEAL)
                p.prism([ring[j-1],ring[j],hull[-1][j],hull[-1][j-1]],UP*.013,c)
            for s,j in [(-1,0),(1,-1)]:
                a,b=hull[-1][j],ring[j]
                for h,c,w in [(-.224,TEAL,.186),(-.094,GOLD,.053),(.018,CYPRESS,.078),(.323,RED,.061)]:
                    p.beam(a+UP*h,b+UP*h,w,c)
                p.beam(b,b+UP*.327,.061,COLUMN)
        hull.append(ring)
    for ring in [hull[0],hull[-1]]:
        p.prism([ring[0],ring[1],ring[4],ring[5]],FRONT*.036,COLUMN)
    for i,(z,h,w,c) in enumerate([(-1.331,7.396,3.746,RED),(1.704,5.053,2.742,PAPER)]):
        p.tube((0,.18,z),(0,h+.733,z),.106,.048,BEAM,9)
        def sail(t,j):
            angle=j*.119
            loa=w*(1.-.33*t*t)
            return V((-loa*.44+loa*j,1.52+(h-1.52)*t+.37*j,(z+.918*(j-.45))+.34*sin(j*pi)-.174*t*t))
        for a in range(8):
            for j in range(8):
                u,v=a/8.,(a+1)/8.
                s,t=j/8.,(j+1)/8.
                pts=[sail(u,s),sail(u,t),sail(v,t),sail(v,s)]
                p.prism(pts,FRONT*.017,lit(c,1.-.23*j/8.) if a!=2 else (PAPER if i==0 else RED))
                p.tube(pts[0],pts[1],.027,.026,COLUMN,6,False)
            p.beam(sail(u,0),sail(v,0),.046,BEAM)
            p.beam(sail(u,1),sail(v,1),.046,BEAM)
        top=V((0,h+.68,z))
        p.prism([top,top-UP*.424,top+FRONT*1.275-UP*.092],SIDE*.034,GOLD if not i else TEAL)
        for s in [-1,1]:
            p.tube(top-UP*.345,(s*.89,1.071,z+s*1.816),.019,.019,DARK,5,False)
    p.box((0,1.171,2.593),(1.661,.815,1.567),TEAL)
    for j in range(9):
        p.box(((j-4)*.234,1.758-.0097*(j-4)**2,2.545),(.271,.129,1.762),COLUMN,rotation('Z',-(j-4)*4.9))
    export("oriole",[p],(-16,3,0))

def surfboard():
    p=Part('Skimmer')
    def point(t,u):
        z=1.193*t
        x=(.513-.119*abs(t)**4-.373*(max(0.,-t-.51)/.49)**2)*u
        return V((x,.155+.236*max(0.,-.48-t)**2+.043*t**4+.015*(1.-u*u),z))
    rails=[-1,-.928,-.857,-.607,-.52,-.18,-.052,.052,.18,.52,.607,.857,.928,1.]
    for j in range(16):
        a,b=j/8.-1.,(j+1)/8.-1.
        for k in range(13):
            u,v=rails[k],rails[k+1]
            c=[TEAL,GOLD,PAPER,RED,PAPER,JADE,GOLD,JADE,PAPER,RED,PAPER,GOLD,TEAL][k]
            p.prism([point(a,u),point(a,v),point(b,v),point(b,u)],-UP*.073,c)
        for s in [-1.,1.]:
            p.tube(point(a,s)-UP*.034,point(b,s)-UP*.034,.04,.041,INK,8,False)
    for s in [-1,1]:
        x=.241*s
        p.prism([(x,.129,.702),(x,-.131,1.04),(x,.085,1.088)],SIDE*.034,INK)
    hoop(p,(0,.204,.822),.192,.011,GOLD,24,vertical=False)
    p.tube((0,.196,.822),(0,.207,.822),.174,.174,TEAL,24)
    p.box((0,.217,.822),(.107,.009,.107),GOLD,rotation('Y',45.))
    export('skimmer',[p],(-7,14,0))

def glider():
    p=Part("KitePlane")
    for sign in [-1.,1.]:
        def wing(u,v):
            return V((sign*(.33+u*1.83),.15+.377*u-.163*sin(v*pi)+.056*sin(2*pi*u),
                      -.6+u*.794+v*(1.584-.768*u)+.113*sin(u*tau*1.5)))
        for i in range(12):
            for j in range(6):
                u,v=i/12.,j/6.
                w,h=(i+1)/12.,(j+1)/6.
                c=TEAL if j==0 else (GOLD if i in [2,9] else (RED if (i==0 or i>=10) else PAPER))
                if j>4:c=RED if i%2 else TEAL
                p.prism([wing(u,v),wing(w,v),wing(w,h),wing(u,h)],-UP*.012,c)
            p.tube(wing(u,0),wing(w,0),.042,.042,COLUMN,8,False)
            if i%3==0:
                curvetube(p,[wing(u,j/6)+UP*.007 for j in range(7)],.016,BRASS,6)
        for j in [0.,1.]:
            p.tube((0,.18,.309),wing(.783,j),.028,.023,TEAL,7)
        a=wing(1.,.3)
        p.bulb(a,(.081,.092,.117),GOLD,8,4)
        p.prism([a,a-FRONT*.127,a+FRONT*.825-UP*.102],UP*.012,MINT)
    export("kite_wings",[p],(-3,13,0))

def trailhead():
    p=Part("WindGate")
    for s in [-1,1]:
        x=s*6.098
        column(p,x,0,5.733,-.46,.338)
        for v,c in [(1.13,GOLD),(1.29,JADE),(4.142,GOLD),(4.854,GOLD)]:
            p.tube((x,v,0),(x,v+.128,0),.37,.37,c,14)
        bracket(p,x,5.191,-.062,1.971)
        p.beam((x,3.947,0),(x-s*1.296,5.086,0),.187,COLUMN)
        lantern(p,x-s*1.281,4.321,.029,1.733)
        for t in [-1,1]:
            p.box((x+s*.2,1.551,t*.413),(.194,3.211,.187),TEAL)
    for y,h,w,c in [(5.139,.251,14.61,RED),(5.367,.137,14.415,TEAL),(5.517,.239,14.39,COLUMN),(5.724,.094,14.397,GOLD)]:
        p.box((0,y,0),(w,h,.275),c)
    # Hand-set curved tiled ridge. Roof sweeps up at both ends of the gate.
    def edge(u,v):
        return V((u*7.795,6.681+.837*u**6-.711*(abs(v)**.62),v*1.134))
    for j in range(84):
        a,b=j/42.-1.,(j+1)/42.-1.
        p.tube(edge(a,0),edge(b,0),.114,.114,TEAL,8,False)
        for s in [-1,1]:
            for i in range(3):
                u,w=i/3*s,(i+1)/3*s
                c=lit('36535A',1.+.2*(j%3))
                p.prism([edge(a,u),edge(b,u),edge(b,w),edge(a,w)],-UP*.055,c)
                p.tube(edge(a,u),edge(a,w),.051,.055,'466776',6,False)
            p.beam(edge(a,s)-UP*.065,edge(b,s)-UP*.065,.126,BEAM)
    p.box((0,5.372,.278),(3.194,.896,.155),BRASS)
    p.box((0,5.372,.371),(3.073,.791,.042),TEAL)
    for j in range(5):
        a=V(((j-2)*.571,5.364,.409))
        lozenge(p,a,.139,.251,GOLD if j%2==0 else MINT)
        lozenge(p,a+FRONT*.017,.068,.123,TEAL)
    export("windgate",[p],(7,3,0))

def route_fittings():
    p=Part("Gust")
    p.tube((0,-.32,0),(0,3.54,0),.076,.042,LARCH,10)
    p.bulb((0,3.61,0),(.109,.149,.109),GOLD,9,4)
    for i in range(3):
        p.tube((0,.16*i,0),(0,.16*i+.131,0),.131,.131,RED if i%2 else PAPER,10)
    def pole(u,v):
        return V((.937*u+.051,3.364-(1.-u*.796)*v-u*.278,.084*sin(u*6.+v*1.179)))
    for i in range(9):
        for j in range(5):
            a,b=i/9,(i+1)/9
            u,v=j/5,(j+1)/5
            p.prism([pole(a,u),pole(a,v),pole(b,v),pole(b,u)],FRONT*.012,[PAPER,RED,PAPER,RED,RED,RED,RED,RED,RED][i])
    export("regatta_flag",[p],(13,11,0))
    p=Part("Buoy")
    for y,h,r,t,c in [(-.32,.77,.801,.763,RED),(.449,.263,.76,.631,PAPER),(.693,.39,.645,.35,RED),
                  (1.08,.13,.362,.354,TEAL),(1.201,.184,.196,.181,GOLD)]:
        p.tube((0,y,0),(0,y+h,0),r,t,c,16)
    for j in range(8):
        t=j*pi/4
        p.box((.789*cos(t),.289,-.789*sin(t)),(.13,.113,.493),INK,rotation('Y',j*45.))
    export("course_buoy",[p],(17,11,0))
    p=Part("RacingBarrier")
    for s in [-1,1]:
        p.box((s*.643,.552,0),(.146,1.231,.216),TEAL)
        p.box((s*.643,.104,0),(.261,.169,.72),INK)
        p.box((s*.643,1.204,0),(.201,.071,.23),GOLD)
    p.box((0,.737,0),(1.918,.665,.168),PAPER)
    for j in range(-2,3):
        p.box((j*.351,.743,.089),(.207,.586,.024),RED,rotation('Z',-24.))
    export("course_barrier",[p],(20,9,0))
    p=Part("Fence")
    for x in [-.021,.021]:
        p.box((x,.415,0),(.097,.927,.112),CYPRESS)
    for y in [.243,.691]:
        p.box((0,y,1.51),(.098,.136,3.045),PAPER)
    p.box((0,.937,0),(.146,.087,.151),TEAL)
    export("coast_rail",[p],(23,8,0))

def moon_bridge():
    """Stone ribs, open spandrels, painted railing and a shallow hump."""
    p=Part('DawnBridge')
    granite=['897E72','9C9283','AB9F8D','B3A795','A29786','A49781']
    cap='D9BF96'
    soap='827C70'
    def ring(pt,rx,ry,z):
        return (cos(pt)*rx, sin(pt)*ry, z)
    n=35
    # Each voussoir is a wedge. Raised keys and inset joints break the skyline.
    for j in range(n):
        a=pi*(j+.025)/n
        b=pi*(j+.975)/n
        key=(j==n//2)
        lining=[ring(a,12.39,11.23,-2.25),ring(b,12.39,11.23,-2.25),
                ring(b,14.1,12.8,-2.25),ring(a,14.1,12.8,-2.25)]
        p.prism(lining,(0,0,4.50),granite[(3*j+1)%6])
        for side in [-1,1]:
            z=side*2.22
            for rx,ry,w,c in [(12.29,11.21,.27,cap),(12.56,11.48,1.07,granite[(j*7)%6]),(13.63,12.55,.36,cap)]:
                q=[ring(a,rx,ry,z),ring(b,rx,ry,z),ring(b,rx+w,ry+w,z),ring(a,rx+w,ry+w,z)]
                p.prism(q,(0,0,side*(.37 if key else (.252 if c==cap else .126))),c)
    for s in [-1,1]:
        p.box((s*17.88,5.98,0),(7.86,13.93,4.47),soap)
        p.box((s*22.9,9,0),(3.7,9.,4.35),soap)
        # Ribs fan out over the arch rather than a solid wall.
        for j in range(1,7):
            a=pi*.5*j/7.
            x=14.*cos(a)
            y=12.66*sin(a)-.24
            for side in [-1.,1.]:
                z=side*1.719
                p.box((s*x,(13.86+y)*.5,z),(.71,13.86-y,1.041),granite[j-1])
                p.box((s*x,13.295,z),(1.06,.441,1.32),cap)
    for j in range(-12,12):
        x=j*2.
        y=14.2+.46*cos((x+1)*pi/28.)
        p.box((x+1,y-.87,0),(2.04,1.51,4.603),soap)
        p.box((x+1,y-.252,0),(1.998,.417,5.18),cap)
        for side in [-1.,1.]:
            z=side*2.36
            for h,c,w in [(-1.196,granite[(j+18)%6],.325),(-.762,TEAL,.53),(-.471,BRASS,.139),(.16,LARCH,.16),(.98,RED,.177),(1.103,BRASS,.109)]:
                p.box((x+1.,y+h,z),(2.014,w,.27),c)
            for xx in [x+.46,x+1.,x+1.54]:
                p.box((xx,y+.55,z),(.124,.73,.147),RED)
            p.box((x,y+.564,z),(.262,1.44,.309),TEAL)
            p.box((x,y+1.284,z),(.382,.137,.42),GOLD)
            if j%3==0 and abs(j)<10:
                p.box((x,y+1.74,z),(.162,1.295,.171),RED)
                p.box((x,y+2.402,z+side*.39),(.19,.143,1.161),TEAL)
                lantern(p,x,y+1.82,z+side*.72,1.62)
    for side in [-1.,1.]:
        for j in range(4):
            p.box((.0,12.18+j*.12,side*2.84),(1.33-j*.173,.36,.092),BRASS)
    export("moon_bridge",[p],(-8,49,0))


if __name__=="__main__":
    moon_bridge()
    spire()
    junk()
    surfboard()
    glider()
    trailhead()
    route_fittings()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'regatta.blend'),compress=True)
    (SOURCE/'regatta.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
