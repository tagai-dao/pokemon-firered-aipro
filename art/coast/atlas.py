"""A relief model of the supplied world with a separate lacquer and brass tray.
World-space input in metres. A hundred metres on land is a unit on the chart.
Blender -b --factory-startup -t 3 --python-exit-code 1 -P art/coast/atlas.py
"""
import json
import sys
from pathlib import Path
from math import sin,cos,atan2,pi,tau,sqrt,floor,ceil,hypot
from random import Random
from functools import lru_cache
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import ROOT,Part,V,UP,SIDE,FRONT,rotation,lit,color,SOURCE,INVENTORY,bpy,export

CENTRE=(310.,-144.)
S=100.
X0,Z0=-241.,-609.
NX,NZ=190,160
STEP=5.8
X1,Z1=X0+NX*STEP,Z0+NZ*STEP
BASE=ROOT/'project'/'data'
ZONES=json.loads((BASE/'world.json').read_text())['zones']
MAPS={z['id']:json.loads((BASE/'maps'/(z['id']+'.json')).read_text()) for z in ZONES if (BASE/'maps'/(z['id']+'.json')).is_file()}
RG=Random(624212)
CITIES={'pallet_town','viridian_city','pewter_city','celadon_city','cerulean_city','saffron_city','lavender_town','fuchsia_city','vermilion_city','cinnabar_island','indigo_plateau'}
CROWNS={}
ROADS=[]
BUILDINGS=[]
FREE=[]
DARK='142F3B'
BRONZE='AD743D'
GOLD='F2BC5F'
LACQUER='8C4223'
CEDAR='AF6C41'
TEA='185456'
SLATE='24505A'
PINE='249380'
GREEN='789D45'
CLAY='B7563A'
IVORY='FFE5AC'
PORCELAIN='F9FADE'
STONE='8A9290'
MARKER='F4A23D'
POPPY='C63F24'
GLAZE='008CA1'
WALNUT='703C2F'

def pt(x,z,h=0):
    return V(((x-CENTRE[0])/S,h/S,(z-CENTRE[1])/S))

def size(w,h,d):
    return V((w,h,d))/S

def sat(k):return min(1.,max(0.,k))
def herm(a,b,t):
    p=sat((t-a)/(b-a))
    return p*p*(3.-2.*p)

def mix(a,b,t):
    t=sat(t)
    return tuple(x+(y-x)*t for x,y in zip(color(a),color(b)))

def ellipse(x,z,ox,oz,w,d):
    return (1.-hypot((x-ox)/w,(z-oz)/d))*min(w,d)

def block(x,z,ox,oz,w,d,r):
    u,v=abs(x-ox)-w+r, abs(z-oz)-d+r
    return r-hypot(max(u,0.),max(v,0.))-min(max(u,v),0.)

def river(x,z):
    return x-416.-10.*sin(.037*z)-9.*cos(.061*z)-3.*sin(.137*z)

def waves(x,z):
    return (.48*sin(x*.087+z*.061)+.34*cos(z*.239+x*.054)+
            .53*cos(.047*x-.052*z)+.106*sin(z*.528+.477*x)+.19*sin(.144*x-.285*z))

# A continuous sculpt. The zone bounds establish the playable road spines,
# then non-traversable terrain, inlets and headlands fill their surroundings.
HILLS=[(-117,-310,81,129,47),(-53,-537,73,46,49),(139,-509,123,68,65),
    (248,-468,72,62,56),(352,-502,73,57,58),(121,-325,126,66,52),
    (358,-344,52,64,47),(572,-351,45,59,31),(69,-202,46,67,37),
    (640,-532,77,55,53),(762,-489,53,77,42),(634,-305,60,88,43),
    (501,32,52,68,32),(313,-104,68,67,34),(250,-13,53,74,28),
    (103,228,31,30,21),(590,-166,63,52,28),(635,32,49,57,38)]
PLATEAUS=[]
BARRIERS=[]

def begin():
    for zone in ZONES:
        kind=zone['id']
        x,z,w,h=zone['rect']
        ox,oz=x+w*.5,z+h*.5
        if kind in CITIES:
            radius=min(w,h)*.22
            PLATEAUS.append((ox,oz,w*.51,h*.51,radius))
        elif kind not in ('route_19','route_20','route_21','route_17','route_12','route_13'):
            BARRIERS.append((ox,oz,w*.5,h*.5,min(w,h)*.38))

def shore(x,z):
    west=block(x,z,-42.,-263.,139.,236.,93.)
    north=block(x,z,305.,-410.,487.,139.,95.)
    east=block(x,z,466.,-240.,298.,114.,87.)
    low=block(x,z,419.,49.,210.,79.,56.)
    arm=block(x,z,210.,-97.,13.,212.,11.)
    bay=block(x,z,719.,-128.,38.,188.,33.)
    point=ellipse(x,z,475.,-119.,83.,85.)
    coral=ellipse(x,z,63.5,229.,55.,43.)
    # The ridge along the cape is surrounded by deep water except at the neck.
    head=block(x,z,19.,-5.,96.,25.,22.)
    shore=max(west,north,east,low,arm,bay,point,coral,head,
        ellipse(x,z,342.,27.,120.,84.),ellipse(x,z,626.,66.,88.,52.),
        ellipse(x,z,224.,231.,38.,23.),ellipse(x,z,788.,186.,28.,41.),
        ellipse(x,z,105.,-23.,42.,28.),ellipse(x,z,-84.,112.,21.,32.),
        ellipse(x,z,-83.,213.,32.,44.),ellipse(x,z,555.,210.,28.,15.),
        ellipse(x,z,683.,155.,16.,24.),ellipse(x,z,-144.,184.,29.,21.))
    shore+=7.42*waves(x,z)+4.42*cos(.039*x)*sin(.035*z)
    for a,b,w,h,r in BARRIERS:
        if abs(x-a)>w+13 or abs(z-b)>h+13:continue
        shore=max(shore,block(x,z,a,b,w*.93,h*.95,r)+2.*waves(x,z))
    for a,b,w,h,r in PLATEAUS:
        if abs(x-a)>w+22 or abs(z-b)>h+22:continue
        shore=max(shore,block(x,z,a,b,w+8.,h+7.,r+6.)+1.1*waves(x,z))
    for a,b,w,h in [(494,-144,32,30),(356,-45,30,34),(243,-194,18,32),(109,-100,25,57),
                     (702,-356,46,31),(40,-291,16,29),(502,-500,19,36),(673,-203,22,34)]:
        shore=min(shore,-ellipse(x,z,a,b,w,h)+3.6*waves(x,z))
    if -563.<z<-129.:
        cut=abs(river(x,z))-min(9.,(z+563.)*.38,(-129.-z)*.48)
        shore=min(shore,cut)
    return shore

def height(x,z):
    edge=shore(x,z)
    if edge<-28:return -14.
    if edge<3:return -7.6+edge*.869 if edge<-2. else edge*1.868
    g=waves(x,z)
    relief=.0
    for ox,oz,w,h,up in HILLS:
        if abs(x-ox)>w*1.1 or abs(z-oz)>h*1.11:continue
        t=sat(1.-hypot((x-ox)/w,(z-oz)/h)+.072*g)
        ridge=1.-abs(sin((x-ox)*.093+(z-oz)*.024+1.45*cos(z*.072)))
        relief+=up*t*(.816+.36*ridge+.123*g)
    land=13.24+g*2.34+1.26*sin(.078*x+.012*z)+.048*min(100.,edge)
    y=(land+relief)*(.37+.63*herm(3.,17.,edge))
    # Flatten actual civic blocks to avoid a detached foundation.
    for a,b,w,h,r in PLATEAUS:
        if abs(x-a)>w+22 or abs(z-b)>h+22:continue
        weight=herm(-22.,3.,block(x,z,a,b,w-.66,h-.66,r))
        y=y+(16.84+.18*g-y)*weight
    return y

def landpaint(x,z,h):
    if h<-.1:return '097589'
    crop=sin(.067*x+.027*z)*sin(.127*z-.0082*x)+.6*waves(x,z)
    turf=mix('559B60','B5CB60',.45+.417*crop)
    if -502<z<-270 and 560<x<712:turf=mix(turf,'D9A553',.32)
    base=mix('F5D487',turf,herm(4.1,12.4,h))
    base=mix(base,'4A7F64',herm(20.,29.,h))
    base=mix(base,'759895',herm(29.,42.,h))
    base=mix(base,'DAE7CD',herm(41.,62.,h))
    return mix(base,'FFFCDE',herm(59.,69.,h))

RELIEF=[]
def landscape(p):
    prev=[]
    for j in range(NZ+1):
        z=Z0+j*STEP
        row=[]
        levels=[]
        for i in range(NX+1):
            x=X0+i*STEP
            h=height(x,z)
            levels.append(h)
            row.append(p.point(pt(x,z,h),landpaint(x,z,h)))
        if j>0:
            for i in range(1,NX+1):
                for tri in [[prev[i-1],row[i-1],prev[i]],[row[i-1],row[i],prev[i]]]:
                    p.face(tri,False,UP)
        prev=row
        RELIEF.append(levels)

def top(x,z):
    u,v=(x-X0)/STEP,(z-Z0)/STEP
    i,j=min(NX-1,max(0,int(u))),min(NZ-1,max(0,int(v)))
    u,v=sat(u-i),sat(v-j)
    a,b=RELIEF[j][i:i+2]
    c,d=RELIEF[j+1][i:i+2]
    if u+v<=1.:return a+u*(b-a)+v*(c-a)
    return d+(1.-u)*(c-d)+(1.-v)*(b-d)

def rail(p,a,b,r,c,n=7):
    p.tube(a,b,r/S,r/S,c,n,False,False)

def thimble(p,o,r,h,c,r2=None,n=12):
    p.tube(o,o+UP*(h/S),r/S,(r if r2 is None else r2)/S,c,n,True,False)

def dot(p,o,d,c,n=7):
    p.bulb(o,(d/S,d/S,d/S),c,n,4,0.,3,shade=.263,smooth=False)

def edge_panels(w,p):
    hub=pt(.5*(X0+X1),.5*(Z0+Z1))
    width=X1-X0
    depth=Z1-Z0
    for y,k,c,b in [(-33,35,DARK,13),(-26,33,WALNUT,4),(-22,37,GOLD,3),(-17,38,LACQUER,8),(-12,37,BRONZE,3),(-8,36,TEA,6)]:
        w.box(hub+UP*(y/S),size(width+k,b,depth+k),c)
    for turn in range(4):
        a=pi*.5*turn
        outward=V((sin(a),0.,cos(a)))
        across=V((cos(a),0.,-sin(a)))
        span=(depth if turn%2 else width)
        r=(width if turn%2 else depth)/2.
        for offset,top_y,h,d,tone in [(5,6,14,10,'17453F'),(12.,7.,15.,7.5,BRONZE),
                     (14.,8.,14.,5.,WALNUT),(2.,7.2,12.,2.,GOLD),(10.,8.2,10.,1.5,GOLD)]:
            vol=size(span+33.,h,d) if turn%2==0 else size(d,h,span+33.)
            w.box(hub+outward*((r+offset)/S)+UP*((top_y-h*.5)/S),vol,tone)
        for j in range(-int(span/20.)+1,int(span/20.)):
            u=hub+outward*((r+6.3)/S)+UP*.073+across*(j*.1)
            s=4.64 if j%5==0 else 2.32
            dim=size(.79,.61,s) if turn%2==0 else size(s,.61,.79)
            p.box(u,dim,IVORY if j%5==0 else BRONZE)
        stud=hub+outward*((r+8.42)/S)+UP*.075+across*((span/2.+8.42)/S)
        thimble(p,stud,12.,2.6,GOLD,9.58,8)
        thimble(p,stud+UP*.024,7.78,3.33,GLAZE,7.,8)
        dot(p,stud+UP*.043,4.37,PORCELAIN)

def spines():
    yield [(-133,-422),(-136,-359),(-133,-222),(-117,-123),(-71,-119),(-11,-126),(-3,-144),(1,-201),(0,-288),(-8,-372),(0,-417)]
    yield [(-17,-423),(42,-425),(98,-421),(187,-431),(233,-420),(284,-419),(332,-415),(386,-427),(443,-427),(469,-415),(483,-427),(579,-425),(630,-419),(691,-431),(748,-425),(740,-339),(739,-270)]
    yield [(474,-418),(479,-487),(483,-513),(534,-522),(615,-523)]
    yield [(-8,-149),(1,-89),(-6,-45),(2,-12),(2,0),(48,-3),(88,-8),(110,-4)]
    yield [(324,-265),(438,-264),(474,-278),(525,-262),(642,-267),(742,-263)]
    yield [(471,-418),(478,-329),(486,-269),(486,-195),(480,-142),(461,-84)]
    yield [(463,-83),(501,-67),(542,-75),(628,-76),(736,-73)]
    yield [(322,-266),(262,-263),(214,-258),(208,-245),(211,-86),(208,54),(216,87),(274,90),(341,90),(372,107)]
    yield [(363,87),(368,49),(381,5),(355,-41)]
    yield [(739,-267),(739,-133),(739,-71),(730,-31),(734,45),(679,42),(614,53),(597,87),(598,123),(515,121),(430,113),(371,109)]

def route(road,sleeper,seq,wide):
    # Follow the actual triangle sampler for both edges of each inlaid path.
    prev=None
    keep=False
    distance=0
    for (x,z),(u,v) in zip(seq,seq[1:]):
        d=hypot(u-x,v-z)
        n=ceil(d/3.48)
        ux,uz=(v-z)/d,(x-u)/d
        for j in range(0 if prev is None else 1,n+1):
            t=j/n
            a,b=x+(u-x)*t,z+(v-z)*t
            if j%2==0:ROADS.append((a,b))
            s=top(a,b)
            bridge=(s<7. or (195.<a<228. and -226.<b<62.))
            w=wide if not bridge else wide*1.13
            points=[]
            for side in [-1,1]:
                q,r=a+side*ux*w,b+side*uz*w
                y=max(8.9,top(q,r),s)+(1.62 if bridge else 1.08)
                points.append(pt(q,r,y))
            if prev is not None:
                ink=('CE7456' if bridge else 'EECB89')
                verts=(prev[0],prev[1],points[1],points[0])
                road.face([road.point(v,ink) for v in verts],False,UP)
                if keep and bridge:
                    for lo,hi in zip(prev,points):
                        rail(sleeper,lo+UP*.026,hi+UP*.026,.47,POPPY,4)
                    if distance%3==0:
                        for p in points:
                            thimble(sleeper,p-UP*.083,.793,12.,CLAY,.613,5)
                if bridge:
                    rail(sleeper,*points,.28,IVORY,4)
            prev=points
            distance+=1
            keep=bridge

def boulevards(lanes):
    for town in sorted(CITIES):
        for a,b,w,h in MAPS[town].get('paths',[]):
            if max(w,h)<8 or min(w,h)<1.96:continue
            s=min(3.,w*.5)
            v=min(3.,h*.5)
            x,z=a+w*.5,b+h*.5
            if w>h:v=min(4.,h*.765);s=w*.5
            else:s=min(4.,w*.675);v=h*.5
            if top(x,z)<10:continue
            lanes.box(pt(x,z,16.864),size(2*s,.264,2*v),'E7C38C')

def canopy(p,o,w,d,h,tone,detail=True):
    # Double hipped roof with separated corner tips.
    ridge=[]
    for sign in [-1.,1.]:
        ridge.append(o+size(sign*w*.265,h,0))
    for sign in [-1.,1.]:
        row=[]
        for u in (-1.,-.61,0.,.61,1.):
            row.append(o+size(u*w*.5,(abs(u)**5)*h*.256,sign*d*.51))
        top=[ridge[0],ridge[0],o+size(0,h*.968,0),ridge[1],ridge[1]]
        for k in range(len(row)-1):
            a,b=row[k],row[k+1]
            poly=[a,b,top[k+1]]
            if top[k]!=top[k+1]:poly.append(top[k])
            p.face([p.point(v,lit(tone,.806 if v in row else 1.029)) for v in poly],False,UP)
            if detail:rail(p,a,b,w*.017,GOLD,5)
        apex=ridge[0] if sign<0 else ridge[-1]
        p.face([p.point(o+size(sign*w*.5,h*.256,b*d*.51),tone) for b in [-1.,1.]]+
               [p.point(apex,lit(tone,1.22))],False,UP)
    if detail:
        p.beam(ridge[0]-SIDE*w*.00054,ridge[1]+SIDE*w*.00054,w*.00044,BRONZE)
        for end in ridge:dot(p,end,w*.037,GOLD,5)

def cabin(q,lamps,o,w,d,h,palette,trim=False):
    tone,wall=palette
    def at(a,b,c):return o+size(w*a,h*b,d*c)
    q.box(at(0,.09,0),size(w*.946,h*.231,d*.954),WALNUT if trim else STONE)
    q.box(at(0,.428,0),size(w*.784,h*.593,d*.73),wall)
    canopy(q,at(0.,.698,0.),w,d,h*.367,tone,trim)
    if trim:
        for j in (-.345,-.097,.097,.345):
            q.box(at(j,.436,.365),size(w*.041,h*.585,w*.051),CLAY)
        q.box(at(0,.382,.386),size(w*.155,h*.495,d*.043),TEA)
        for s in [-1.,1.]:
            lamps.box(at(.228*s,.452,.369),size(w*.177,h*.284,d*.026),GOLD)
        q.box(at(0.,.643,.364),size(w*.826,h*.055,d*.042),BRONZE)
        q.box(at(.0,.064,.526),size(w*.388,h*.097,d*.235),IVORY)
    else:
        lamps.box(at(0,.436,.37),size(w*.61,h*.232,d*.027),'FDB150')

def pagoda(p,lamps,o,w,tiers,tiles=SLATE):
    h=w*.515
    for k in range(tiers):
        r=w*(1.-.089*k)
        c=o+UP*k*h*.00748
        p.box(c+UP*.0021*h,size(r*.618,h*.55,r*.618),CLAY if k%2==0 else WALNUT)
        for j in [1.,-1.]:
            lamps.box(c+size(0,h*.317,r*.312*j),size(r*.486,h*.193,r*.031),GOLD)
            lamps.box(c+size(r*.312*j,h*.317,0),size(r*.03,h*.193,r*.46),GOLD)
        p.box(c+UP*h*.00456,size(r*.737,r*.062,r*.737),IVORY)
        canopy(p,c+UP*h*.0051,r,r,r*(.205 if k<tiers-1 else .4),tiles,True)
    tip=o+UP*((tiers-.23)*h*.00748)
    thimble(p,tip,.89,w*.327,GOLD,.214,7)
    dot(p,tip+UP*w*.003,1.15,GOLD)

def glass_hall(q,lamps,o,w):
    q.box(o+UP*w*.0013,size(w,w*.285,w*.785),IVORY)
    for j in range(4):
        q.box(o+size((j-1.5)*w*.209,w*.205,w*.407),size(w*.158,w*.17,w*.081),TEA)
    q.box(o+UP*w*.00296,size(w*1.096,w*.068,w*.847),CLAY)
    top=o+UP*w*.0034
    thimble(q,top,w*.386,w*.197,TEA)
    dome=top+UP*w*.00169
    q.bulb(dome,(w*.00358,w*.00329,w*.00358),'60CECB',16,8,shade=.438)
    for k in range(10):
        heading=V((sin(tau*k/10),0,cos(tau*k/10)))
        prev=dome+heading*w*.00365
        for i in range(1,5):
            a=pi*.125*i
            at=dome+heading*cos(a)*w*.00366+UP*sin(a)*w*.00341
            rail(q,prev,at,w*.015,IVORY,4)
            prev=at
    dot(lamps,dome+UP*w*.00353,w*.063,GOLD)

def beacon(q,lamps,o):
    thimble(q,o,11.,4.,STONE,10.)
    for i in range(4):
        thimble(q,o+size(0,4+7*i,0),8.52-i,7.,IVORY if i!=2 else POPPY,7.48-i)
    thimble(q,o+UP*.316,8.8,1.73,LACQUER)
    thimble(lamps,o+UP*.333,4.8,7.3,'FFE495')
    for j in range(8):
        s=o+size(4.94*sin(j*pi*.25),32.8,4.94*cos(j*pi*.25))
        thimble(q,s,.526,8.72,CLAY,n=5)
    canopy(q,o+UP*.414,18.,18.,6.,'256779')
    thimble(q,o+UP*.477,.418,4.15,BRONZE)
    dot(q,o+UP*.52,1.49,GOLD)
    for j in range(8):
        q.box(o+size(0,-4.5,j*2.1),size(5.,11.,2.047),'92633F')

def civic(p,lamps,kind,id,x,z):
    h=max(top(x,z)-.276,9.)
    o=pt(x,z,h)
    if id=='poke_tower':pagoda(p,lamps,o,24.,7)
    elif id=='silph_co':
        for k in range(6):
            r=24.-k*1.793
            mid=o+UP*.064*k
            p.box(mid+UP*.032,size(.88*r,6.43,.88*r),'248390')
            p.box(mid+UP*.064,size(r,1.4,r),IVORY)
            for s in [-1.,1.]:
                lamps.box(mid+size(0,3.15,s*.451*r),size(r*.679,1.11,.577),GOLD)
                p.box(mid+size(s*.39*r,3.13,.435*r),size(1.6,6.71,1.72),CLAY)
        canopy(p,o+UP*.389,18.,18.,6.,TEA)
    elif id in ['lab','cn_lab']:glass_hall(p,lamps,o,19.6 if id=='lab' else 15.)
    elif id=='museum':
        for i in range(2):
            cabin(p,lamps,o+size(0,13*i,0),32.-i*5.,20.-i*5.,19.-i*2.,(PINE,IVORY),True)
        for j in [-1.,1.]:thimble(p,o+size(j*12.2,1.12,8.8),1.1,11.,LACQUER,n=7)
    elif id=='dept_store':
        for i in range(3):
            cabin(p,lamps,o+size(0,8.46*i,0),22.-i*1.5,16.-i*1.5,12.5,(CLAY,IVORY),True)
    elif id=='battle_gear':pagoda(p,lamps,o,33.,5,'435075')
    elif id=='bike_shop':
        cabin(p,lamps,o,22.,14.,16.,(GLAZE,PORCELAIN),True)
        p.ring(o+size(0,12.,7.),.063,.017,.012,GOLD,24,True)
    elif id in ['trainer_school','fc_office']:
        cabin(p,lamps,o,19.,14.,17.,(POPPY if id=='trainer_school' else GREEN,IVORY),True)
        for side in [-1.,1.]:
            cabin(p,lamps,o+size(12.4*side,.5,3.8),9.,11.,9.,(PINE,IVORY),False)
    elif id=='lighthouse':beacon(p,lamps,o)
    else:return False
    BUILDINGS.append((x,z,13.86))
    CROWNS[kind]=[round(x,3),round(z,3),round(h,3)]
    return True

def clear(x,z,r,crowd):
    return all((u-x)**2+(v-z)**2>(r+d)**2 for u,v,d in crowd)

def city(q,lamps):
    for kind in sorted(CITIES):
        for b in MAPS[kind].get('buildings',[]):
            if 'pos' not in b:continue
            x,z=b['pos'][:2]
            civic(q,lamps,kind,b['id'],x,z)
    for kind in sorted(MAPS):
        for b in MAPS[kind].get('buildings',[]):
            if 'pos' not in b:continue
            x,z=b['pos'][:2]
            h=top(x,z)
            if h<3.:continue
            s=RG.uniform(4.63,8.38)
            if kind=='pallet_town':s=12.
            if kind.startswith('route'):s=6.215
            if not clear(x,z,s*.39,BUILDINGS):continue
            name=b['id']
            key=RG.choice([TEA,TEA,'395879','426F78',CLAY,LACQUER])
            if 'center' in name:key=POPPY
            if 'mart' in name:key=GLAZE
            if 'gym' in name or kind=='saffron_city':mult=RG.uniform(1.176,2.397)
            else:mult=RG.uniform(.674,1.186)
            cabin(q,lamps,pt(x,z,h-.167),s,s*.834,s*mult,(key,RG.choice([IVORY,'EFE1B9','DFB37A','AA6938'])),s>9.)
            BUILDINGS.append((x,z,s*.386))
    # Moon gate, tea stall and its red parasol above the water.
    head=pt(41.,-3.,max(5.,top(41.,-3.)))
    q.ring(head+UP*.079,.086,.026,.031,TEA,22)
    for t in [-1.,1.]:
        q.box(head+size(t*12.,6.,0),size(8.,12.8,4.),IVORY)
        canopy(q,head+size(t*12.,12.,0),11.,6.,4.,PINE)
    o=pt(113.,-2.,top(113.,-2.))
    cabin(q,lamps,o,15.,11.,11.,(CLAY,IVORY),True)
    stand=o+size(10.,0.,4.)
    thimble(q,stand,.677,10.,CEDAR,n=6)
    thimble(q,stand+UP*.1,8.,3.,POPPY,1.7,10)
    BUILDINGS.extend([(41.,-3.,15.),(113.,-2.,13.)])
    CROWNS['windward_cape']=[113.,-2.,round(o.y*S,3)]

def pine(q,x,z,h,w,choice):
    root=pt(x,z,top(x,z)-.931)
    if choice<=1:
        thimble(q,root,w*.918,h*.706,RG.choice(['286254','26695A','216558']),.082,6)
        thimble(q,root+UP*h*.00343,w*.731,h*.749,RG.choice(['397652','318860','4F9847']),.04,6)
    else:
        tone=RG.choice(['4C9842','619E48','61983A','71AC55','83A630'])
        if choice==5:tone=RG.choice(['EFA7AA','F8BFAC','DD6484'])
        if choice==6:tone=RG.choice(['E39C37','DA582C'])
        thimble(q,root,w*.236,h*.69,WALNUT,w*.16,4)
        q.bulb(root+UP*h*.00765,(w/S,h*.00567,w/S),tone,6,3,.089,floor(z*3+x),shade=.316,smooth=False)

def trees(q):
    # Favour the supplied forest and wooded path, keep toy roofs and roads
    # clear by the actual crown span. The map has one tree draw surface.
    for i in range(4873):
        x=RG.uniform(X0+9,X1-9)
        z=RG.uniform(Z0+9,Z1-9)
        h=top(x,z)
        if not 9.<h<38.:continue
        street=False
        for a,b,w,d,r in PLATEAUS:
            if abs(x-a)<w and abs(z-b)<d:street=True
        if street and RG.random()<.667:continue
        if not street and h<22. and RG.random()<.175:continue
        q0=RG.random()
        choice=RG.randrange(2 if h>23. else 7)
        if q0>.838:choice=RG.randrange(2,5)
        if -26.<z<9. and -95<x<139:choice=5
        w=RG.uniform(2.962,6.386)
        if street:w*=.764
        ht=w*RG.uniform(1.97,3.988) if choice<2 else w*RG.uniform(1.114,2.44)
        if not clear(x,z,w*.72,BUILDINGS):continue
        if not clear(x,z,w*.52,FREE):continue
        if any(abs(u-x)<w+4 and abs(v-z)<w+4 for u,v in ROADS):continue
        pine(q,x,z,ht,w,choice)
        FREE.append((x,z,w*.68))

def offshore(p):
    for x,z in [(40,80),(43,134),(46,183),(106,229),(154,239),(180,240),
                (267,220),(308,219),(357,196),(366,156)]:
        if top(x,z)<2.:
            c=pt(x,z,1.24)
            thimble(p,c,2.63,1.66,'FCF3CF',2.25,8)
            thimble(p,c+UP*.016,1.56,1.7,POPPY,n=8)
    for j in range(3):
        v=pt(129.+j*19.,85.+6.*(j-1)**2,7.93)
        p.ring(v,.078,.023,.022,GOLD if j!=1 else POPPY,18,True)
    # Small compass rose on the ocean at the lower right.
    root=pt(722.,231.,.91)
    for k in range(16):
        a=k*tau/16
        along=V((sin(a),0.,-cos(a)))
        side=V((cos(a),0.,sin(a)))
        long=(.431 if k%4==0 else (.277 if k%2==0 else .178))
        outer=root+along*long
        mid=root+UP*.043
        for s in [-1.,1.]:
            ink=POPPY if k==0 else (GOLD if s>0 else PORCELAIN)
            p.face([p.point(v,ink) for v in [mid,outer,root+side*s*.067+along*.068]],False,UP)
        peg=root+along*.501
        rail(p,peg,peg+along*(.083 if k%4==0 else .033),.768,GOLD,4)
    p.ring(root,.384,.011,.009,GOLD,40,False)
    dot(p,root+UP*.047,3.78,POPPY)

def junk():
    p=Part("Sails")
    thimble(p,V((0.,0.,0.)),.96,25.,TEA,n=5)
    p.bulb(V((0.,.033,.0)),(.057,.037,.148),'93472E',8,4,smooth=False)
    p.box((0.,.066,.0),(.103,.018,.203),IVORY)
    for k in range(4):
        h=.079+k*.045
        a=-.083+.011*k
        b=.062-.006*k
        pts=[V((t,h+dy,z)) for dy,t,z in [(0.,0.,a),(0.,.021,.0),(.0,.0,b),(.042,.0,b-.004),(.042,.015,.0),(.042,.0,a+.007)]]
        for j in range(2):
            p.face([p.point(pts[i],IVORY if k%2==0 else 'DF5535') for i in [j,j+1,4-j,5-j]],False,SIDE)
        rail(p,pts[0],pts[2],.71,WALNUT,5)
    dot(p,V((0,.253,0)),1.12,GOLD)
    export('atlas_junk',[p],(-2.46,0,.6))

def write_places():
    """Project the old illustrated map's selectable IDs into game world space."""
    def door(route, ident, group='doors'):
        item=next(p for p in MAPS['route_'+str(route)][group] if p.get('id')==ident)
        return item['pos'][:2]
    def mid(a,b):
        return tuple((x+y)*.5 for x,y in zip(a,b))
    centres={}
    for zone in ZONES:
        x,z,w,d=zone['rect']
        centres[zone['id']]=(x+w*.5,z+d*.5)
    centres.update({k:t[:2] for k,t in CROWNS.items()})
    centres.update({
        'mt_moon':mid(door(3,'mtmoon_west'),door(4,'mtmoon_east')),
        'victory_road':mid(door(23,'victory_road_1f'),door(23,'victory_road_2f')),
        'rock_tunnel':mid(door(10,'rock_tunnel_north'),door(10,'rock_tunnel_south')),
        'seafoam_islands':mid(door(20,'seafoam_east'),door(20,'seafoam_west')),
        'sea_cottage':door(25,'sea_cottage','buildings'),
    })
    # Put the two route crests clear of the island and mountain glyphs.
    centres['route_20']=(159.,235.)
    centres['route_10']=(738.,-321.)
    places=json.loads((BASE/'town_map.json').read_text())['places']
    items=['extends RefCounted', '## Generated by art/coast/atlas.py. Keep the original place IDs.',
           '## Vector3(ground X metres, relief altitude, ground Z metres).', 'const PINS:={']
    for place in places:
        k=place['id']
        x,z=centres[k.replace('rt_','route_')]
        h=max(1.,top(x,z))*.01
        if k in CITIES: h+=.21
        if k in ('lavender_town','indigo_plateau','vermilion_city'):h+=.28
        items.append(f'\t"{k}":Vector3({x:.3f},{h:.4f},{z:.3f}),')
    items.append('}')
    (ROOT/'project/scripts/coast/atlas_points.gd').write_text('\n'.join(items)+'\n')
    print('RELIEF places',len(places))


def build():
    begin()
    frame=Part('Lacquer','paint',.007)
    gold=Part('Ornament','brass')
    terrain=Part('Relief')
    road=Part('Ways')
    lanes=Part('Boulevard')
    village=Part('Capitals')
    trees_p=Part('Woods')
    lamps=Part('Windowlight')
    edge_panels(frame,gold)
    landscape(terrain)
    for r in spines():route(road,village,r,3.17)
    boulevards(lanes)
    city(village,lamps)
    trees(trees_p)
    offshore(gold)
    write_places()
    export('atlas_world',[terrain,frame,gold,village,road,lanes,trees_p,lamps])
    junk()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'atlas.blend'),compress=True)
    (SOURCE/'atlas.json').write_text(json.dumps({'models':INVENTORY,'towns':CROWNS,
        'woods':len(FREE),'blocks':len(BUILDINGS),'zones':len(ZONES),
        'zones_read':len(MAPS)},indent=2)+'\n')
    print('RELIEF',len(ZONES),len(MAPS),len(FREE),len(BUILDINGS))

if __name__=='__main__':
    build()
