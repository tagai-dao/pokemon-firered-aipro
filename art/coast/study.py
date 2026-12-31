"""Interiors built to the original room, prop, trigger and stair coordinates.
Run Blender in background mode with -P art/coast/study.py.  In game units +Z
points towards the viewer. The exposed south cut is under the camera boom.
"""
from pathlib import Path
import sys
import json
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (bpy,SOURCE,INVENTORY,Part,V,SIDE,UP,FRONT,pi,tau,cos,sin,
                         sqrt,lit,random,export,rotation)
from architecture import (DARK,COLUMN,BEAM,CYPRESS,LARCH,PAPER,SLATE,TILE,CLAY,
                          COPPER,BRONZE,HONEY,LIME,STONE,JADE,LAKE,column,bracket,lantern,pot)
from market import curvetube,hoop,lozenge,fruit_at

BRASS='E1AD60'
BIRCH='D49C62'
OAK='AB693D'
TEA='935638'
RED='B84D2D'
MIST='F6ECDC'
DEW='A5CCC0'
PINE='225151'
POND='317E7D'
INK='233538'
SKY='AFD8DE'
BEIGE='EDD09D'
PINEWOOD='C58A57'
BONE='FFEFCC'
LACQUER='482E28'
MOSS='558343'
RUST='B85233'
PALETTE=['2F7474','8A4326','BD6538','245260','D2B87B','667E49','297667','97473B','E6C590','254F54','944227','425860']
AREAS={'lodging':(6.,3.5,-2.5),'herbarium':(6.,3.5,2.5),'loft':(5.5,4,None),'gallery':(6.6,7,0)}
rng=random.Random(9128)

def page(surface,center,w,h,col='FFFFFF',tile=0,margin=.017,ang=0,flat=False):
    c=V(center)
    u=rotation('Y',ang)@SIDE
    v=-FRONT if flat else UP
    vs=[]
    for i,j in [(0,1),(1,1),(1,0),(0,0)]:
        index=surface.point(c+(i-.5)*w*u+(.5-j)*h*v,col)
        surface.uv[index]=((tile%4+margin+(1-2*margin)*i)*.25,1.-(tile//4+margin+(1-2*margin)*j)*.25)
        vs.append(index)
    surface.face(vs,outward=u.cross(v))

def framed(p,art,x,y,z,w,h,tile,ang=0):
    c=V((x,y,z))
    turn=rotation('Y',ang)
    front=turn@FRONT
    p.box(c,(w+.12,h+.12,.057),COLUMN,turn)
    p.box(c+front*.03,(w+.062,h+.062,.012),BRASS,turn)
    p.box(c+front*.039,(w+.043,h+.043,.014),MIST,turn)
    page(art,c+front*.048,w,h,tile=tile,ang=ang)

def drawer(p,x,y,z,w,h,c,labels=False):
    p.box((x,y,z),(w-.012,h-.013,.042),c)
    p.box((x,y,z+.023),(w-.052,h-.049,.018),lit(c,1.09))
    length=min(w*.35,.149)
    for side in [-1,1]:
        a=V((x+side*length*.44,y+.015,z+.033))
        p.tube(a,a+FRONT*.035,.009,.009,BRASS,6,False)
    p.tube((x-length*.52,y+.015,z+.073),(x+length*.52,y+.015,z+.073),.012,.012,BRASS,8)
    if labels:
        p.box((x,y-h*.185,z+.034),(.112,.046,.006),DARK)
        p.box((x,y-h*.185,z+.038),(.098,.031,.005),PAPER)

def cabinet(p,x,z,w,h,d,cols,rows,c,t=TEA,labels=False,y=0.):
    p.box((x,y+h*.49,z),(w-.045,h*.94,d-.06),DARK)
    for v,gain in [(.055,.82),(h-.045,1.)]:
        p.box((x,y+v,z),(w,.079,d+.006),lit(t,gain))
    for s in [-1,1]:
        p.box((x+s*(w*.5-.036),y+h*.5,z),(.068,h-.05,d),t)
    p.box((x,y+h-.014,z),(w+.033,.028,d+.04),lit(t,1.23))
    ww=(w-.14)/cols
    hh=(h-.186)/rows
    for j in range(rows):
        for i in range(cols):
            drawer(p,x+ww*(i+.5-cols*.5),y+.093+hh*(j+.5),z+d*.5-.019,
                   ww,hh,lit(c,rng.uniform(.91,1.11)),labels)

def spines(p,art,x,y,z,w,h):
    stop=x+w*.5
    a=x-w*.5+.03
    while a<stop-.052:
        front=rng.random()<.115 and stop-a>.248
        thick=rng.uniform(.18,.226) if front else rng.uniform(.046,.089)
        high=rng.uniform(.67,.93)*h
        mid=a+thick*.5
        a+=thick+.004
        c=rng.choice(PALETTE)
        depth=.055 if front else rng.uniform(.16,.24)
        b=z+rng.uniform(-.052,.016)
        p.box((mid,y+high*.5,b-depth*.5),(thick,high,depth),c)
        if front:
            page(art,(mid,y+high*.51,b+.002),thick-.009,high*.956,tile=rng.choice([0,1,2,4,5,6,7,12,13,14,15]))
        else:
            for k in [.09,.83]:
                p.box((mid,y+high*k,b+.002),(thick-.002,.009,.005),BRASS)
            if rng.random()<.63:
                p.box((mid,y+high*.58,b+.003),(thick*.56,high*.32,.005),BEIGE)
            p.box((mid,y+high,b-depth*.51),(thick-.017,.004,depth*.89),PAPER)

def shelf(p,art,x,z,w,h=2.78,steps=5,style=0,y=0.):
    cabinet(p,x,z,w,.555,.58,max(2,round(w/.52)),2,TEA if style==0 else PINE,COLUMN,True,y)
    p.box((x,y+h*.5,z-.206),(w-.042,h,.038),LACQUER)
    for s in [-1.,1.]:
        p.box((x+s*(w*.5-.041),y+h*.5,z),(.079,h,.50),BEAM)
        p.box((x+s*(w*.5-.041),y+h*.5,z+.253),(.029,h,.01),OAK)
    delta=(h-.56)/steps
    for j in range(steps):
        base=y+.557+j*delta
        if j==1 and style==1:
            for i in range(5):
                for row in range(2):
                    drawer(p,x+(i-2)*(w-.16)/5,base+(row+.5)*(delta-.04)/2,z+.208,
                           (w-.16)/5,(delta-.04)/2,TEA,True)
        else:spines(p,art,x,base,z+.217,w-.179,delta-.05)
        p.box((x,base+delta-.024,z),(w,.048,.491),TEA)
    p.box((x,y+h+.024,z),(w+.058,.058,.58),BEAM)
    p.box((x,y+h-.036,z+.25),(w,.01,.019),BRASS)

def inkpot(p,x,y,z,r,col=JADE):
    for a,b,r0,r1,c in [(0,.22,.66,.94,col),(.22,.81,.94,1.12,col),(.81,1.4,1.12,.38,col),
                           (1.4,1.88,.38,.29,col),(1.88,2.,.42,.45,BRASS)]:
        p.tube((x,y+a*r,z),(x,y+b*r,z),r*r0,r*r1,c,14)
    for i in range(9):
        u=V((cos(i*2.39),0.,sin(i*2.39)))
        a=V((x,y+1.72*r,z))
        b=a+u*r*(.5+.15*i)+UP*r*rng.uniform(1.36,3.15)
        p.tube(a,b,.005,.0035,MOSS,5,False)
        v=u.cross(UP)
        p.bulb(a.lerp(b,.75)+v*r*.24,(r*.48,r*.16,r*.27),MOSS,6,3)
        for j in range(5):
            c=b+(u*cos(j*tau/5)+v*sin(j*tau/5))*r*.25
            p.bulb(c,(r*.26,r*.28,r*.23),[RED,'FFB082',MIST][i%3],5,3)
        p.bulb(b+UP*.018,(r*.2,r*.21,r*.2),BRASS,5,3)

def pendant(p,lit_part,x,y,z,top,k=1.):
    p.tube((x,y,z),(x,top,z),.009,.012,INK,8)
    for a,b,d,e,c in [(0,.07,.31,.3,BRASS),(.07,.19,.30,.09,POND),(.19,.22,.09,.09,BRASS),(.22,.30,.049,.06,PINE)]:
        p.tube((x,y+a*k,z),(x,y+b*k,z),d*k,e*k,c,24)
    lit_part.bulb((x,y+.009*k,z),(.226*k,.112*k,.226*k),BONE,14,6)

def rails(p,a,b,steps,base=0.,cap=1.,dry=False):
    a,b=V(a),V(b)
    for i in range(steps+1):
        foot=a.lerp(b,i/steps)
        wide=i%3==0 or i==steps
        p.box(foot+UP*(cap*.5),(.082 if wide else .032,cap,.082 if wide else .032),
              PINE if not dry else COLUMN)
        if wide:
            for j in [.14,cap-.11]:
                p.box(foot+UP*j,(.091,.051,.091),BRASS)
            p.bulb(foot+UP*(cap+.042),(.053,.054,.053),OAK,8,4)
    for i in [.181,cap]:
        p.beam(a+UP*i,b+UP*i,.077 if i==cap else .04,OAK if i==cap else BEAM)

def flooring(p,key,x,z):
    lab=key=='gallery'
    cols=18 if lab else 7
    rows=(23 if lab else 39)
    dz=(z*2+.22)/rows
    w=(x*2+.28)/cols
    p.box((0,-.086,0),(x*2+.55,.11,z*2+.56),'948171') if key!='loft' else None
    rng=random.Random(142)
    for j in range(rows):
        a=-z-.11+j*dz
        b=a+dz
        shift=0. if lab else rng.uniform(.05,.97)
        spans=[(-x-.13,x+.13)]
        if key=='loft' and a<-2:spans=[(-x-.13,1.70),(3.60,x+.13)]
        for l,r in spans:
            for i in range(-1,cols):
                start=max(l,-x-.14+(i+shift)*w)
                end=min(r,-x-.14+(i+shift+1)*w)
                if end-start<.009:continue
                val=lit('E5D9C1' if lab else 'DCAD76',rng.uniform(.91,1.04) if lab else rng.uniform(.81,1.09))
                p.box(((start+end)*.5,-.025,(a+b)*.5),(end-start-.006,.054,dz-.005),val)
    for s in [-1.,1.]:
        u=x if s>0 else -x
        for i,c in [(0,PINE),(.12,COPPER)]:
            p.box((u-(.369+i)*s,.0045,0),(.055 if i==0 else .015,.004,z*2),c)
    if key=='loft':
        p.box((2.65,-1.54,-3),(2,.13,2.1),LACQUER)
        p.box((2.65,-.737,-4.031),(2.25,1.54,.121),OAK)
        p.box((1.67,-.737,-3.),(.067,1.54,2.091),TEA)
        p.box((2.65,-.737,-1.968),(2.25,1.54,.097),COLUMN)

def mat(p,x,z,w,d,c):
    p.box((x,.012,z),(w,.016,d),c)
    for i in [.037,.126]:
        for s in [-1.,1.]:
            p.box((x+s*(w*.5-i),.021,z),(.018,.003,d-i*2),BEIGE)
            p.box((x,.021,z+s*(d*.5-i)),(w-i*2,.003,.018),BEIGE)
    for t in [-1,1]:
        for j in range(int(w*11)):
            p.box((x-w*.47+j*.086,.015,z+t*(d*.5+.024)),(.013,.011,.062),BEIGE)
        for s in [-1.,1.]:
            for j in range(3):
                p.box((x+s*(w*.5-.184-.124*j),.021,z+t*(d*.5-.189)),(.055,.005,.055),BEIGE,rotation('Y',45))

def window(p,x0,x1,y0,y1,z,angle=0):
    t=rotation('Y',angle)
    base=V((x0,0,z))
    w=x1-x0
    def box(x,y,b,a,h,d,c):
        p.box(base+t@V((x,y,b)),(a,h,d),c,t)
    mid=(y0+y1)*.5
    h=y1-y0
    count=max(2,round(w/.82))
    for i in range(count+1):
        x=i*w/count
        box(x,mid,0,.107 if i in (0,count) else .044,h,.111,BEAM)
        if i in (0,count):
            box(x,mid,.058,.037,h,.018,OAK)
    for i in range(count*4+1):
        x=i*w/(count*4)
        box(x,y1-.159,-.012,.022,.345,.04,TEA)
    for y in [y0,y1-.331,y1]:
        box(w*.5,y,0,w+.09,.064,.104,COLUMN)
    box(w*.5,y0-.07,.059,w+.22,.084,.314,OAK)
    box(w*.5,y1+.096,.044,w+.23,.158,.206,BEAM)
    box(w*.5,y1+.029,.153,w+.23,.024,.014,CYPRESS)

def shell(p,art,roof,lit_part,key,x,z,door):
    lab=key=='gallery'
    w=x*2
    h=5.23 if lab else 3.52
    spans={'lodging':[(-5.58,-3.72),(.82,3.64)],
           'herbarium':[(-5.61,-4.77),(-3.31,-2.55),(1.76,3.64)],
           'loft':[(-5.18,-3.56),(-.48,1.4),(3.91,5.23)],
           'gallery':[(-6.26,-4.72),(-3.97,-.49),(1.41,2.435)]}[key]
    a=-x
    lower=1.115 if lab else 1.029
    top=2.78
    for l,r in spans+[(x,x)]:
        if l>a:
            p.box(((l+a)*.5,h*.5,-z-.064),(l-a,h,.13),'F1E7D1')
        a=r
        if r-l<.01:continue
        p.box(((r+l)*.5,lower*.5,-z-.064),(r-l,lower,.13),MIST)
        if top<h:
            p.box(((r+l)*.5,(top+h)*.5,-z-.064),(r-l,h-top,.13),MIST)
        window(p,l,r,lower,top,-z+.059)
    for y,height,c in [(.092,.18,COLUMN),(.218,.028,CYPRESS),(.883,.078,BEAM),(3.109,.18,BEAM),(3.215,.034,CYPRESS)]:
        p.box((0,y,-z+.03),(w,height,.096),c)
    for j in range(round(w/.355)):
        count=round(w/.355)
        p.box((-x+w*(j+.5)/count,.501,-z+.015),(w/count-.013,.69,.038),lit(PINE if lab else PINEWOOD,rng.uniform(.85,1.06)))
    for s in [-1,1]:
        # The side sash has a full depth sill. A separate landscape is positioned
        # well behind the joinery, giving the view convincing lateral parallax.
        p.box((s*(x+.061),.429,0),(.133,.871,z*2+.498),'E7D7B7')
        wallhead=h-2.77
        if not lab:p.box((s*(x+.061),2.77+wallhead*.5,0),(.132,wallhead,z*2+.4),MIST)
        for y in [.17,.87,2.92]:
            p.box((s*(x-.012),y,0),(.136,.124,z*2+.55),BEAM)
        rows=5 if lab else 3
        for i in range(rows):
            span=2*z/rows
            u=(i-rows*.5)*span
            window(p,s*(x-.017),s*(x-.017)+span,.877,2.796,s*u,-s*90)
            if lab:
                window(p,s*(x-.035),s*(x-.035)+span,3.46,5.21,s*u,-s*90)
                p.box((s*(x-.105),3.236,u+span*.5),(.22,.418,span),PINE)
        for j in range(rows+1):
            a=-z+j*z*2/rows
            column(p,s*(x-.129),a,h-.21,r=.102)
            if j<rows:
                bracket(p,s*(x-.124),h-.44,a,.74)
        p.box((s*(x-.058),h-.081,0),(.222,.18,z*2+.48),COLUMN)
    if not lab:
        roof.box((0,h+.068,0),(2*x+.4,.13,2*z+.42),'FAE8C2')
        for j in range(6):
            roof.box((0,h-.052,-z+.115+(2*z-.23)*j/5),(x*2,.139,.142),OAK)
        for s in [-1.,1.]:
            roof.box((s*3.5,h-.144,0),(.139,.145,z*2),COLUMN)
        for a in [-x+.145,x-.145]:
            bracket(p,a,2.67,-z+.107,.88)
    if door is not None:
        p.box((0,-.083,z+3.17),(2*x+.4,.16,6.5),'9C673F')
        for j in range(22):
            p.box((0,.002,z+.17+j*.283),(2*x+.49,.009,.275),lit(TEA,rng.uniform(.89,1.05)))
        mat(p,door,z+.04,1.87,1.05,'AA432B')
        for s in [-1,1]:
            for j in range(3):
                v=V((door+s*(.22+j*.146),.028,z-.087))
                p.beam(v,v+V((-.152*s,0,.16)),.026,BRASS)
                p.beam(v+V((-.152*s,0,.16)),v+V((-.30*s,0,.0)),.026,BRASS)

def roundtable(p,art,x,z):
    for s in [-1,1]:
        for t in [-1,1]:
            foot=V((x+s*.506,.026,z+t*.506))
            p.tube(foot,foot+UP*.687,.046,.064,OAK,10)
            p.tube(foot+UP*.069,foot+UP*.106,.051,.051,BRASS,9)
        for y,width,c in [(.65,.112,TEA),(.589,.018,BRASS)]:
            p.box((x,y,z+s*.515),(1.05,width,.063),c)
            p.box((x+s*.515,y,z),(.063,width,1.05),c)
    p.tube((x,.698,z),(x,.756,z),.78,.803,BIRCH,38)
    p.tube((x,.71,z),(x,.727,z),.794,.802,OAK,38)
    hoop(p,(x,.759,z),.717,.006,TEA,36,vertical=False)
    # Book and two porcelain cups around the tea tray.
    p.box((x+.257,.785,z+.286),(.30,.056,.309),PAPER)
    page(art,(x+.257,.816,z+.286),.302,.312,tile=2,flat=True)
    p.tube((x-.207,.756,z),(x-.207,.782,z),.297,.32,COLUMN,26)
    for i,u in enumerate([-.326,-.092]):
        a=V((x+u,.78,z+.079))
        p.tube(a,a+UP*.102,.051,.063,MIST,16)
        p.tube(a+UP*.10,a+UP*.106,.055,.056,TEA,16)
        p.tube(a+UP*.058,a+UP*.066,.058,.06,JADE,14,False)
        hoop(p,a+UP*.057+SIDE*(.06 if i else -.06),.031,.009,MIST,10)
    a=V((x-.194,.878,z-.109))
    p.bulb(a,(.139,.113,.142),PINE,12,6)
    p.bulb(a+UP*.112,(.076,.023,.076),JADE,10,4)
    p.bulb(a+UP*.146,(.022,.026,.022),BRASS,8,4)
    p.tube(a+SIDE*.087,a+SIDE*.228+UP*.114,.041,.025,PINE,10)
    hoop(p,a-SIDE*.131+UP*.021,.079,.014,JADE,12)
    inkpot(p,x+.38,.759,z-.213,.097,DEW)

def chair(p,x,z,ang):
    turn=rotation('Y',ang)
    def point(a,b,c):return V((x,b,z))+turn@V((a,0,c))
    for s in [-1.,1.]:
        for t in [-1.,1.]:
            p.tube(point(.255*s,.022,.23*t),point(.211*s,.466,.184*t),.027,.041,TEA,9)
        p.tube(point(.212*s,.415,-.196),point(.253*s,.963,-.278),.033,.027,OAK,9)
    p.box(point(0,.409,0),(.556,.09,.537),BIRCH,turn)
    p.box(point(0,.467,0),(.499,.062,.48),LAKE,turn)
    p.box(point(0,.916,-.267),(.571,.125,.059),BIRCH,turn)
    for i in range(-2,3):
        p.tube(point(i*.073,.446,-.195),point(i*.083,.882,-.265),.016,.016,OAK,7)

def screen(p,x,y,z,w,h):
    p.box((x,y+.015,z),(w*.54,.024,.253),INK)
    p.box((x,y+.106,z),(.098,.195,.079),PINE)
    p.box((x,y+.141+h*.5,z),(w,h,.082),DARK)
    p.box((x,y+.141+h*.5,z+.041),(w-.022,h-.022,.007),INK)
    p.box((x,y+.141+h*.5,z+.049),(w-.064,h-.067,.008),'39565B')
    p.box((x,y+.158,z+.05),(.039,.009,.009),BRASS)

def tv(p,x,z):
    cabinet(p,x,z,1.42,.466,.61,3,1,TEA)
    screen(p,x,.466,z-.053,1.084,.647)
    p.box((x+.514,.48,z+.198),(.091,.034,.186),PINE)
    pot(p,x-.546,.47,z+.104,.083,DEW)

def alarm(p,x,y,z):
    c=V((x,y+.162,z))
    p.tube(c-FRONT*.051,c+FRONT*.055,.155,.155,JADE,26)
    p.tube(c+FRONT*.056,c+FRONT*.06,.142,.142,MIST,26)
    for i in range(12):
        u=UP*cos(i*tau/12)+SIDE*sin(i*tau/12)
        p.beam(c+FRONT*.065+u*.112,c+FRONT*.065+u*.132,.006,INK)
    p.beam(c+FRONT*.066,c+FRONT*.066+V((-.082,.06,0)),.005,INK)
    p.beam(c+FRONT*.066,c+FRONT*.066+V((.08,.031,0)),.009,INK)
    for s in [-1,1]:
        p.bulb(c+UP*.124+SIDE*s*.115,(.07,.042,.05),JADE,10,4)
        p.beam(c+SIDE*.048*s,c+SIDE*.093*s-UP*.156,.013,BRASS)
    p.bulb(c+FRONT*.069,(.012,.012,.008),BRASS)

def kitchen(p,art):
    cabinet(p,-4.596,-3.003,1.89,.879,.832,3,2,'76ABA1','AECDC0')
    cabinet(p,-2.788,-3.09,1.558,1.018,.651,3,3,OAK,TEA)
    # A shallow sink and enamelled backsplash under the first casement.
    p.box((-4.596,.889,-3.009),(1.948,.079,.878),BONE)
    p.box((-4.787,.933,-2.993),(.687,.014,.465),'91AEAF')
    p.box((-4.787,.946,-2.993),(.605,.017,.398),'3F7276')
    zz=-3.245
    curvetube(p,[V((-4.805,.923,zz)),V((-4.805,1.162,zz)),
                 V((-4.805,1.208,zz+.041)),V((-4.805,1.208,zz+.162)),
                 V((-4.805,1.149,zz+.19))],.021,BRONZE)
    for i in range(4):
        x=-3.51+.436*i
        p.box((x,2.372,-3.21),(.431,.659,.455),'8ABCB3')
        p.box((x,2.372,-2.981),(.372,.598,.017),'AACCC4')
        p.bulb((x+.124,2.174,-2.948),(.024,.024,.024),BRASS,8,4)
    p.box((-2.868,2.004,-3.196),(1.808,.062,.5),OAK)
    p.tube((-3.433,1.833,-3.194),(-2.241,1.833,-3.194),.018,.018,BRONZE,8)
    for j in range(5):
        x=-3.27+.213*j
        a=V((x,1.849,-3.193))
        p.tube(a,a-UP*.346,.016,.016,OAK,6)
        p.bulb(a-UP*.377,(.058,.084,.022),[BRONZE,OAK,BRASS][j%3],10,4)
    for j in range(4):
        x=-2.487+j*.24
        h=.17+.025*(j%2)
        p.tube((x,1.018,-2.943),(x,1.018+h,-2.943),.091,.093,MIST,16)
        p.box((x,1.113,-2.85),(.045,.062,.01),JADE)
        p.tube((x,1.018+h,-2.943),(x,1.038+h,-2.943),.097,.097,OAK,16)
    p.box((-3.187,1.067,-3.044),(.747,.1,.55),PINE)
    p.tube((-3.204,1.126,-3.04),(-3.204,1.286,-3.04),.164,.154,RED,16)
    p.bulb((-3.204,1.291,-3.04),(.173,.051,.173),MIST,18,4)
    p.bulb((-3.204,1.358,-3.04),(.044,.031,.044),DARK,12,4)
    for s in [-1.,1.]:
        p.box((-3.204+s*.179,1.224,-3.04),(.128,.045,.047),LACQUER)
    pot(p,-3.901,.935,-3.091,.113,JADE)
    pot(p,-5.362,.93,-3.132,.126,MIST)
    framed(p,art,-.212,2.191,-3.443,1.306,.922,9)
    tv(p,-.182,-2.981)
    p.tube((-1.588,.01,-3.1),(-1.588,.524,-3.1),.208,.257,JADE,16)
    p.tube((-1.588,.505,-3.1),(-1.588,.564,-3.1),.274,.274,BIRCH,16)

def hall(p,art,roof,light,key):
    tea=key=='herbarium'
    dx=-1. if tea else 0.
    mat(p,dx,-.493,4.22,3.502,'4C857E' if not tea else '467081')
    roundtable(p,art,dx,-.5)
    chair(p,dx+1.695,-.5,-90.)
    pendant(p,light,dx,2.678,-.5,3.52,1.28)
    for s in [-1,1]:
        pot(p,s*5.15,.017,2.45,.319,JADE if s==-1 else DEW)
    if tea:
        chair(p,-1.,-1.847,0)
        for j,x in enumerate([-4.03,-1.973]):
            shelf(p,art,x,-3.112,1.245,2.657,5,j)
            pot(p,x-.204,2.716,-3.123,.139,MIST)
        framed(p,art,.475,1.673,-3.427,1.821,1.494,11)
        tv(p,4.423,-3)
        framed(p,art,4.552,2.161,-3.434,1.03,.927,1)
        for j in range(3):
            pot(p,2.15+j*.448,1.008,-3.333,.102,'9B6147' if j==0 else MIST)
    else:
        kitchen(p,art)
        chair(p,-1.712,-1.25,90)
        for j in range(10):
            y=(j+1)*.17
            x=4.02+j*.22
            p.box((x,y*.5,-2.627),(.221,y,1.68),TEA)
            p.box((x-.021,y-.028,-2.621),(.263,.049,1.737),BIRCH)
            p.box((x-.021,y-.096,-1.743),(.261,.11,.072),COLUMN)
        rails(p,(3.971,.131,-1.77),(5.954,1.682,-1.77),9,cap=.81,dry=True)
        p.beam((3.941,1.102,-3.284),(5.952,2.667,-3.284),.069,TEA)
        for i in range(3):
            framed(p,art,5.928,2.097+i*.335,-2.577+i*.08,.54,.237,8+i,-90)
        # Towels and mat near the foot of the stairs.
        mat(p,3.2,-2.693,1.036,1.386,'B1593F')
        for j in range(2):
            pot(p,1.398+j*.761,1.008,-3.347,.146,DEW)
    for j in range(4):
        # Voluminous rice-paper shades above the windows.
        x=[-5.08,-2.93,.2,4.93][j]
        lantern(p,x,2.887,-1.693,.778)

def attic(p,art,light):
    mat(p,0.,.526,4.224,3.535,POND)
    mat(p,4.29,-2.766,1.058,1.679,'B55945')
    desk=-4.5
    cabinet(p,-3.007,-3.494,1.372,1.02,.771,2,3,OAK,TEA)
    shelf(p,art,-1.464,-3.503,1.448,2.692,5)
    framed(p,art,-2.971,1.976,-3.922,1.029,1.014,8)
    alarm(p,-3.282,1.021,-3.383)
    pot(p,-2.701,1.03,-3.47,.15,JADE)
    p.box((desk,.789,-3.358),(1.522,.083,.926),BIRCH)
    for s in [-1,1]:
        for t in [-1,1]:
            a=V((desk+s*.649,.006,-3.345+t*.359))
            p.tube(a,a+UP*.77,.033,.05,OAK,9)
        drawer(p,desk+s*.365,.67,-2.98,.704,.162,BIRCH)
    p.box((desk,.678,-3.173),(1.422,.116,.348),TEA)
    p.box((desk-.21,.866,-3.482),(.666,.074,.433),PINE)
    p.box((desk-.21,1.092,-3.653),(.653,.452,.055),PINE,rotation('X',-9))
    p.box((desk-.21,1.092,-3.607),(.606,.393,.01),SKY,rotation('X',-9))
    p.box((desk-.21,.91,-3.412),(.558,.017,.208),INK)
    for i in range(3):
        p.box((desk-.21,.92,-3.488+.067*i),(.501,.002,.016),'668886')
    p.box((desk+.379,.851,-3.223),(.335,.041,.372),PAPER)
    page(art,(desk+.379,.874,-3.223),.319,.372,tile=9,flat=True)
    pot(p,desk+.456,.821,-3.624,.11,PINE)
    chair(p,-4.55,-2.254,180)
    # Timber daybed, rolled quilt, contrasting piped edges and raised headboard.
    p.box((-4.,.264,.5),(2.518,.327,1.588),OAK)
    p.box((-5.203,.686,.50),(.131,.967,1.67),TEA)
    for s in [-1.,1.]:
        for t in [-1.,1.]:
            p.box((-4.+s*1.179,.261,.499+t*.724),(.131,.512,.127),COLUMN)
    p.box((-4.,.488,.50),(2.47,.214,1.549),MIST)
    for z in [.152,.826]:
        p.bulb((-4.772,.614,z),(.409,.156,.371),MIST,16,9)
    p.box((-3.61,.617,.50),(1.762,.119,1.63),'558D90')
    p.box((-4.285,.683,.50),(.262,.121,1.612),DEW)
    p.box((-3.626,.492,1.29),(1.711,.419,.101),POND)
    for k in range(4):
        p.box((-3.531,.694,-.119+.417*k),(1.34,.018,.028),DEW)
    for k in range(6):
        p.box((-4.266+k*.247,.49,1.342),(.028,.396,.015),DEW)
    tv(p,-.37,-.981)
    pendant(p,light,-.18,2.681,.573,3.55,1.223)
    pot(p,.21,1.006,-3.819,.124,MIST)
    pot(p,1.093,1.006,-3.812,.132,TEA)
    for i in range(8):
        x=1.858+.221*i
        y=-1.29+.169*i
        p.box((x,(y-1.46)*.5,-3),(.223,y+1.46,1.974),OAK)
        p.box((x+.014,y-.021,-3),(.257,.042,1.957),BIRCH)
    rails(p,(1.678,.01,-3.822),(1.678,.01,-1.93),6,cap=.883,dry=True)
    rails(p,(1.678,.01,-1.93),(3.655,.01,-1.93),6,cap=.883,dry=True)
    framed(p,art,2.617,1.639,-3.904,1.651,1.207,10)

def conservatory(wood,ribs):
    # Two nested segmental arches. Split the trusses so shots looking down on
    # the gallery can drop obstructing roof geometry without hiding the hall.
    def arc(a,z):
        t=(a-.5)*pi
        return V((6.49*sin(t),5.166+2.685*cos(t),z))
    for j in range(7):
        z=-6.899+j*2.294
        for i in range(32):
            a,b=arc(i/32,z),arc((i+1)/32,z)
            ribs.beam(a,b,.194 if j%2==0 else .102,TEA if j%2==0 else PINE,.174 if j%2==0 else .067)
            if j%2==0:
                ribs.tube(a-UP*.092,b-UP*.092,.021,.021,BRASS,8,False)
        for s in [-1.,1.]:
            bracket(wood,s*6.32,4.736,z,.996)
            wood.box((s*6.374,4.89,z),(.274,.11,.276),HONEY)
    for i in range(17):
        a, b=arc(i/16,-6.93),arc(i/16,7.11)
        ribs.beam(a,b,.056 if i!=8 else .156,PINE)
        if i%4==0:ribs.beam(a-UP*.089,b-UP*.089,.022,BRASS)
    # Broad rear windows on the upper level.
    for j in range(33):
        a=arc(j/32,-7.01)
        if a.y>5.219:
            ribs.beam(a,(a.x,5.143,a.z),.059,PINE)
    ribs.box((0,5.156,-6.993),(13.225,.153,.15),BEAM)
    ribs.box((0,5.065,-6.99),(13.211,.029,.147),BRASS)

def aquarium(p,g,light,x,y,z,w,d,h):
    cabinet(p,x,z,w,.802,d,5,3,TEA,COLUMN,True,y)
    a=y+.809
    p.box((x,a+.031,z),(w-.047,.078,d),BRONZE)
    p.box((x,a+.08,z),(w-.127,.041,d-.088),'DDD3AC')
    p.box((x,a+h,z),(w-.027,.089,d-.033),PINE)
    light.box((x,a+h-.07,z),(w-.162,.051,d-.17),'C6FDFF')
    p.box((x,a+h+.061,z),(w+.025,.049,d+.024),OAK)
    p.box((x,a+h*.5,z-d*.5+.05),(w-.069,h-.076,.034),'12676B')
    for s in [-1.,1.]:
        for t in [-1.,1.]:
            p.box((x+s*(w*.5-.061),a+h*.51,z+t*(d*.5-.068)),(.048,h,.048),BRONZE)
        for v in [.102,h-.056]:
            p.box((x,a+v,z+(d*.5-.049)*s),(w-.093,.022,.033),BRASS)
    g.box((x,a+h*.5,z),(w-.132,h-.103,d-.131),'85DCDF')
    for i in range(25):
        u=x+(w-.45)*rng.uniform(-.5,.5)
        b=z+(d-.36)*rng.uniform(-.5,.5)
        p.bulb((u,a+.135,b),(.053+rng.random()*.083,.025+rng.random()*.107,.089),rng.choice([STONE,'A39A86',SLATE,'B2C5B6']),8,4)
    for j in range(16):
        u=x+rng.choice([-1,1])*rng.uniform(w*.227,w*.346)
        for k in range(5):
            base=V((u,a+.12,z+rng.uniform(-.233,.227)))
            top=base+V((rng.uniform(-.133,.16),rng.uniform(.166,.53),.037))
            p.prism([base-SIDE*.013,base.lerp(top,.6)+SIDE*.052,top,base.lerp(top,.5)-SIDE*.027],
                    (0,0,.003),rng.choice(['74B454','569243','407951','659977']))

def mainland(p,art,x,y,z):
    # Relief map built from irregular rings and raised elevation bands. Every
    # island is geometry. The painted chart hanging above is its study sheet.
    cabinet(p,x,z,2.582,.771,1.069,4,2,PINE,COLUMN,True,y)
    p.box((x,y+.797,z),(2.41,.052,.954),'558E95')
    for s in [-1,1]:
        p.box((x+s*1.228,y+.828,z),(.048,.079,1.008),TEA)
        p.box((x,y+.828,z+s*.491),(2.486,.084,.052),TEA)
        p.box((x,y+.874,z+s*.491),(2.486,.013,.052),BRASS)
    for u,v,k in [(-.62,-.083,.36),(.087,.066,.285),(.69,-.014,.35),(-.23,-.218,.109),(-.43,.251,.076),(.426,.26,.119)]:
        a=V((x+u,y+.822,z+v))
        for i,(c,f) in enumerate([('F4CC7F',1.),('9BBA4E',.81),('6B9F4C',.63),('438055',.496),('C99C6C',.321),('EFE4CF',.19)]):
            rings=[]
            for j in range(13):
                t=tau*j/13
                rings.append(a+(cos(t)*SIDE*1.222+sin(t)*FRONT*.832)*(k*f*rng.uniform(.885,1.109)))
            p.prism(rings,UP*k*.13,c)
            a+=V((.009,k*.123,.004))
        p.tube(a,a+UP*.093,.007,.007,COLUMN,6)
        p.prism([a+UP*.092,a+UP*.055,a+UP*.072+SIDE*.065],FRONT*.004,RED)

def specimen(p,ill,x,y,z,r):
    p.tube((x,y,z),(x,y+.094,z),r*.965,r,TEA,20)
    p.tube((x,y+.079,z),(x,y+.101,z),r*1.01,r*1.009,BRASS,20)
    p.tube((x,y+.099,z),(x,y+.133,z),r*.89,r*.87,'909064',18)
    pot(p,x,y+.124,z,r*.425,DEW)
    ill.tube((x,y+.102,z),(x,y+r*1.993,z),r*.918,r*.917,SKY,20)
    ill.bulb((x,y+r*1.99,z),(r*.92,r*.66,r*.92),SKY,20,6)
    p.bulb((x,y+r*2.684,z),(r*.126,r*.162,r*.126),BRASS,10,5)

def gallery(p,art,glass,roof,upper,light,etch):
    conservatory(p,roof)
    for j in range(4):
        x=3.+j
        shelf(p,art,x,-6.634,.994,2.715,5,j%2)
    for sign in [-1.,1.]:
        pot(p,sign*6.,.01,6.39,.37,DEW)
        if sign>0:
            shelf(p,art,5.512,3.799,1.928,2.624,5,1)
            pot(p,5.674,2.68,3.792,.171,MIST)
        else:
            # A single side-facing stack leaves a clear run up to the stair.
            for obj in (p,art):
                obj.stack=len(obj.vertices)
            shelf(p,art,0,0,1.928,2.624,5,1)
            pot(p,-.155,2.68,0,.171,MIST)
            for obj in (p,art):
                for i in range(obj.stack,len(obj.vertices)):
                    x,negz,h=obj.vertices[i]
                    obj.vertices[i]=(-6.266-negz,-4.431+x,h)
        for i,z in enumerate([-5.82,-2.92,.18,3.151,6.218]):
            if sign<0 and i in [1,2]:continue
            column(p,sign*6.309,z,3.066,r=.127)
            bracket(p,sign*6.309,2.781,z,.832)
            lantern(p,sign*5.987,2.34,z,.931)
        for j in range(3):
            z=-4.81+j*4.65
            if j==1:continue
            pendant(roof,light,sign*2.971,5.024,z,7.449,1.21)
        for j in range(3):
            pot(p,sign*6.248,.845,.81*j+.409,.156,'B98D61')
    # Original research machines are a centrifuge, a scanner and two workbenches.
    for i in range(2):
        x=-6.0+i*.934
        cabinet(p,x,-6.559,.863,.72,.685,2,2,PINE,TEA)
        p.box((x,1.097,-6.564),(.792,.771,.595),'47706B')
        p.box((x,1.279,-6.255),(.605,.289,.049),INK)
        light.box((x,1.275,-6.222),(.515,.202,.022),'A5FFDA')
        for j in range(4):
            u=x-.202+.131*j
            p.tube((u,.943,-6.284),(u,.943,-6.198),.044,.044,BRASS if j==0 else MIST,10)
            p.tube((u,1.482,-6.518),(u,1.867,-6.518),.047,.047,DEW,10)
    cabinet(p,-3.95,-6.617,1.176,.717,.674,2,2,OAK,TEA,True)
    screen(p,-3.96,.717,-6.726,.696,.42)
    for j in range(2):
        p.box((-4.144+.332*j,.746,-6.429),(.258,.048,.163),RED)
        p.box((-4.171+.332*j,.771,-6.429),(.121,.012,.101),SKY)
    cabinet(p,-1.816,-6.64,2.966,.824,.615,5,3,TEA,COLUMN,True)
    for i in range(5):
        specimen(p,glass,-2.939+.523*i,.83,-6.581,[.165,.192,.176,.197,.142][i])
    framed(p,art,.48,1.955,-6.927,1.64,1.279,11)
    cabinet(p,1.039,-6.523,1.977,.794,.75,4,2,POND,BEAM,True)
    pot(p,1.592,.796,-6.49,.151,DEW)
    spines(p,art,.74,.798,-6.27,1.166,.348)
    # The original interactable models remain on their three sockets at y=.679.
    for s in [-1.,1.]:
        for t in [-1.,1.]:
            x=3.+1.124*s
            z=-4.23+.446*t
            p.box((x,.321,z),(.161,.635,.142),COLUMN)
            p.box((x,.107,z),(.183,.054,.159),BRASS)
    p.box((3,.579,-4.23),(2.608,.129,1.062),TEA)
    p.box((3,.619,-4.23),(2.632,.037,1.079),BRASS)
    p.box((3,.649,-4.23),(2.682,.029,1.128),PINE)
    for j in range(3):
        x=2.2+.8*j
        p.tube((x,.663,-4.23),(x,.675,-4.23),.259,.258,BRASS,28)
        p.tube((x,.673,-4.23),(x,.679,-4.23),.238,.236,['597F53','9F402E','397387'][j],28)
        p.box((x,.539,-3.677),(.557,.082,.042),BRONZE)
        p.box((x,.539,-3.651),(.414,.061,.009),PAPER)
    # Glass sample drum west of the selection bench.
    c=V((-4.237,0,-3.575))
    for a,b,s,r,col in [(0,.16,.57,.58,PINE),(.16,.46,.62,.575,BEAM),(.46,.50,.6,.64,BRASS),
                        (.5,.53,.576,.577,DEW),(1.469,1.51,.639,.662,BRASS),(1.51,1.672,.66,.435,PINE),
                        (1.673,1.77,.411,.38,LARCH),(1.782,1.84,.28,.269,BRASS)]:
        p.tube(c+UP*a,c+UP*b,s,r,col,24)
    glass.tube(c+UP*.53,c+UP*1.483,.551,.55,SKY,32)
    for j in range(6):
        u=V((cos(j*tau/6),0,sin(j*tau/6)))*.563
        p.tube(c+u+UP*.495,c+u+UP*1.479,.026,.026,COPPER,8)
    light.tube(c+UP*.534,c+UP*.59,.456,.447,'89FEE1',22)
    pot(p,c.x,.596,c.z,.227,JADE)
    for sign in [1.,-1.]:
        for j in range(3):
            u=sign*(.766+j*.044)
            p.box((u,.006,.428),(.009 if j!=1 else .022,.006,9.781),PINE if j!=1 else COPPER)
    for r,col in [(1.69,PINE),(1.73,COPPER),(1.799,PINE),(1.168,COPPER)]:
        p.ring((0,.008,.814),r,.017,.003,col,60,False)
    for j in range(16):
        t=j*pi/8
        c=V((1.412*cos(t),.011,.814+1.412*sin(t)))
        p.box(c,(.079,.005,.079),PINE,rotation('Y',45.-22.5*j))
    # Public access stair, 19 timber treads and continuous physics ramp.
    for j in range(19):
        dz=5.34/19
        z=2.54-dz*(j+.5)
        h=(j+.53)*3.24/19
        p.box((-5.449,h*.5,z),(1.726,h,dz+.002),TEA)
        p.box((-5.449,h-.039,z+.015),(1.823,.078,dz+.034),BIRCH)
        p.box((-5.449,h-.064,z+dz*.5+.035),(1.846,.018,.013),BRASS)
    for s in [-1.,1.]:
        x=-5.45+.857*s
        rails(p,(x,.042,2.539),(x,3.249,-2.815),18,cap=.926)
        p.beam((x,-.128,2.554),(x,3.104,-2.821),.144,COLUMN)
    # Structural soffit with timber joists and Song-inspired bracket sets.
    upper.box((0,3.138,-4.91),(13.29,.175,4.206),TEA)
    upper.box((0,3.201,-4.91),(13.31,.071,4.206),BIRCH)
    for i in range(13):
        upper.box((0,3.221,-6.897+i*.329),(13.291,.037,.321),lit(BIRCH,rng.uniform(.91,1.03)))
    upper.box((.957,3.018,-2.809),(11.179,.256,.193),PINE)
    upper.box((.957,3.037,-2.707),(11.186,.025,.017),BRASS)
    rails(upper,(-4.57,3.244,-2.804),(6.427,3.244,-2.804),33,cap=1.006)
    for x in [-3.553,-.958,5.967]:
        column(p,x,-2.959,2.686,r=.145)
        bracket(p,x,2.566,-2.96,1.)
    for x in [-2.992,.07,3.075,5.273]:
        upper.box((x,3.774,-2.643),(1.3,.249,.328),TEA)
        upper.box((x,3.895,-2.643),(1.368,.053,.357),OAK)
        for j in range(4):
            pot(upper,x-.494+.328*j,3.849,-2.651,.141,PINE)
    aquarium(upper,glass,light,-2.067,3.248,-5.88,3.313,1.168,1.278)
    mainland(upper,etch,2.377,3.248,-5.878)
    for j in range(2):
        x=4.561+1.219*j
        shelf(upper,etch,x,-6.546,1.19,2.076,4,1,3.243)
    for x in [-5.767,-5.017,-4.262]:
        for j in range(2):
            framed(upper,etch,x,4.071+.879*j,-6.896,.621,.684,(int(abs(x)*3)+j*2)%8)
    for x,t in [(2.32,11),(-2.087,5)]:
        framed(upper,etch,x,5.491,-6.898,1.993,1.338,t)
    for x in [-5.774, .077, 5.916]:
        pot(upper,x,3.24,-5.427,.317,DEW)

def assemble(key,index):
    rng.seed(717+index)
    x,z,door=AREAS[key]
    p=Part('Cabinetry')
    floor=Part('Boards')
    art=Part('Illustrations')
    glass=Part('Antiquarium')
    roof=Part('Rafters')
    upper=Part('Mezzanine')
    light=Part('Pendants')
    etch=Part('Engravings')
    flooring(floor,key,x,z)
    shell(p,art,roof,light,key,x,z,door)
    if key=='gallery':
        gallery(p,art,glass,roof,upper,light,etch)
    elif key=='loft':
        attic(p,art,light)
    else:hall(p,art,roof,light,key)
    export(key,[p,art,floor,glass,roof,upper,light,etch],((index%2)*17,-(index//2)*17,0))

if __name__=='__main__':
    for i,key in enumerate(AREAS):assemble(key,i)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'study.blend'),compress=True)
    (SOURCE/'study.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
