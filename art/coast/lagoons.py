"""Coastal species and tidal outcrops. Metres, world +Y is up.
The route builder instances these at existing boulder and shrub coordinates.
"""
import sys
from pathlib import Path
from random import Random
from math import sin,cos,pi,tau
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import Part,INVENTORY,bpy,export,UP,V,FRONT,SIDE,lit,json,SOURCE,color
from harbour import polar,orient
from market import lozenge
from architecture import lantern
from landmarks import tile_roof,TEAL,SIENNA,GLASS,GOLD
rng=Random(24164)
LIGHT='CF994F'
SALT='F1E5C8'
RED='DC5A37'
WET='535359'
SAND='E0B774'

def mix(a,b,t):return tuple(x*(1-t)+y*t for x,y in zip(color(a),color(b)))

def stone(p,o,d,c,ne=9,moss=True):
    a,b,w=d
    rotation=rng.uniform(-pi,pi)
    noise=[rng.uniform(.77,1.207) for j in range(ne)]
    angles=[rotation+tau*(j+rng.uniform(-.218,.218))/ne for j in range(ne)]
    skew=polar(rotation,rng.uniform(.11,.39))
    drift=rng.uniform(-.13,.13)
    rows=[]
    for y,spread,intensity in [(-.31,.729,.427),(.069,1.,.711),(.287,.884,.936),(.882,.625,1.18),(.974,.49,1.35)]:
        ring=[]
        for j,t in enumerate(angles):
            x,z=sin(t),cos(t)
            k=noise[j]*spread
            top=y>.78
            h=y+drift*x*(1. if top else .23)+rng.uniform(-.055,.051)
            v=o+V((a*(k*x+skew.x*y),b*h,w*(k*z+skew.z*y)))
            tint=mix(c,'859153',.642 if y>.9 else .289) if moss and top else c
            ring.append(p.point(v,lit(tint,intensity*rng.uniform(.822,1.14))))
        if rows:
            prev=rows[-1]
            for j in range(ne):
                p.face([prev[j-1],prev[j],ring[j],ring[j-1]],False,polar(angles[j]-.19,1))
        rows.append(ring)
    hub=p.point(o+V((a*skew.x,1.005*b,w*skew.z)),lit(c,1.485))
    for j in range(ne):
        p.face([ring[j-1],ring[j],hub],False,UP)
    p.face(rows[0],False,-UP)

def leaf(p,start,reach,h,variation,base,tip,spine=True):
    width=reach.cross(UP).normalized()
    axis=reach.normalized()
    k=rng.uniform(.075,.133)*reach.length
    def point(t,w):
        out=sin(pi*t)**.56 if 0.<t<1. else .04
        return start+t*reach+UP*(h*t+variation*sin(pi*t*.906)-abs(w)*.37*k)+width*(k*w*out)
    count=7
    for s in [-1.,1.]:
        r=None
        for j in range(count+1):
            t=j/count
            left=point(t,.0)
            right=point(t,s)
            cur=[p.point(left,mix(base,tip,t*.796)),p.point(right,mix(base,tip,min(1.,t+.125)))]
            if r:p.face([r[0],r[1],cur[1],cur[0]],True,UP)
            r=cur
    if spine:
        for j in range(6):
            a=j/7.
            t=(j+1)/7.
            p.tube(point(a,0)+UP*.004,point(t,0)+UP*.004,.021*(1-a),.021*(1-t),tip,4,False)
        # Alternating leaflets bend out from the windward edge. A slit
        # separates each pair so the frond remains legible against the sun.
        for s in [-1.,1.]:
            for j in range(9):
                t=.152+j*.081+rng.uniform(-.016,.014)
                w=rng.uniform(1.339,2.159)
                root=point(t,.756*s)
                side=width*s
                end=point(t+.074,s*w)+axis*.093-UP*.142
                p.face([p.point(root,mix(base,tip,t)),p.point(point(t+.067,s*.75),mix(base,tip,t)),
                        p.point(end+axis*.059,tip),p.point(end,mix(base,tip,t*.883))],True,UP)


def palm(p,o,height,angle,sweep):
    def centre(t):return o+polar(angle,sweep*t*(1.409-.409*t))+UP*(t*height)
    n=max(8,int(height/.223))
    for i in range(-1,n):
        t=i/n
        a,b=centre(t),centre((i+1)/n)
        r=.174-t*.071+.059*max(0.,1.-5*t)
        p.tube(a,b,r,r*.883,lit('83503A',rng.uniform(.842,1.352)),9,False)
        p.tube(a,a.lerp(b,.135),r*1.062,r*.978,'C49468',9,False)
    crown=centre(1.)
    for i in range(9):
        t=i*tau/9
        p.tube(o+polar(t,.39,-.017),centre(.109),.054,.089,'765543',6)
    for i in range(14):
        t=i/14.
        a=tau*.381966*i+angle
        length=(.462+.538*sin(t*pi)**.77)*rng.uniform(1.992,2.847)
        lift=rng.uniform(.752,1.093)
        base=rng.choice(['145345','1E6843','345B35'])
        tip=rng.choice(['8CBC42','4DA648','A9BC3E','5FAD57'])
        leaf(p,crown+UP*(t*.27),polar(a,length),t*2.344-1.229,lift,base,tip)
    for j in range(5):
        p.bulb(crown+polar(j*2.01,.18,rng.uniform(-.258,.051)),(.14,.176,.15),'98602F' if j%2 else 'CD8F28',7,4)


def blossom(p,at,k):
    normal=UP
    for j in range(5):
        d=polar(tau*j/5,1)
        s=d.cross(UP)
        pts=[at,at+k*(d*.096+s*.057+UP*.044),at+k*(d*.139+UP*.062),at+k*(d*.093-s*.054+UP*.042)]
        p.face([p.point(pt,'EA8755' if v==0 else 'FFF3E1') for v,pt in enumerate(pts)],False,normal)
    p.bulb(at+UP*.024,(.039,.041,.039),'F9B636',5,3)

def clump(p,o,k,dense):
    for i in range(12 if dense else 5):
        v=o+polar(i*.71,k*rng.uniform(.04,.52),.0)
        for j in range(6):
            size=rng.uniform(.37,.68)*k
            leaf(p,v,polar(j*1.117,size),size*rng.uniform(.2,.98),size*.351,'1F6D51',
                 rng.choice(['95C451','B1C552','5EAE6D']),False)
        if i%2:
            end=v+UP*(k*rng.uniform(.45,.692))
            p.tube(v,end,.015,.009,'72983E',4,False)
            for n in range(4):blossom(p,end+polar(n*1.81,k*.108,k*.06*sin(n)),k*.86)

def reef():
    for i,name in enumerate(['spray','limestone','reef','rill','bastion','shoal']):
        p=Part(name)
        hue=['7F8381','BAA88C','736963','A99E87','655D5A','998E7E'][i]
        h=[.532,1.2,.71,.846,1.851,.362][i]
        stone(p,V((0,0,0)),(rng.uniform(.71,1.214),h,.827),hue,9,i in [1,4])
        for j in range(2+i%3):
            t=tau*j/(2+i%3)+.46
            stone(p,polar(t,.665,-.013),(.53,h*rng.uniform(.216,.83),.548),hue,7,False)
        for j in range(4):
            stone(p,polar(j*1.521+.268,.936,-.04),(.316,.173,.315),'AAA095',6,False)
        if i in [1,4]:
            clump(p,V((.145,h-.056,.0)),.606,False)
        export('islet_'+name,[p],(i*4.,0.,0.))

def woods():
    for i in range(3):
        p=Part('Crown')
        palm(p,V((0,0,0)),[4.039,5.191,3.45][i],i*2.64,[.986,1.371,.566][i])
        if i==1:palm(p,V((.395,0.,.023)),2.892,.084,.91)
        for j in range(5):
            stone(p,polar(j*1.772,.433,.003),(.333,rng.uniform(.167,.414),.385),'AB9E83',7,False)
        clump(p,V((0,.004,0)),1.165,True)
        export('windpalm_'+str(i),[p],(i*8.,0.,9.))
    for i in range(2):
        p=Part('Strand')
        clump(p,V((0.,-.052,0)),1.172 if not i else .759,True)
        export('beachpea_'+str(i),[p],(i*5.+22.,0.,9.))

def beacon():
    p=Part('Light')
    stone(p,V((0,0,0)),(1.244,.826,1.053),'7C8076')
    for j in range(4):
        stone(p,polar(tau*j/4,.815),(.492,.478,.553),'AD9C88',7,False)
    for a,b,t,c in [(.632,.816,1.14,'C0A683'),(.816,.935,1.017,'2C554F'),
                    (.935,1.57,.753,RED),(1.57,1.717,.884,'E7CA8F'),
                    (1.717,1.912,.794,TEAL)]:
        p.box((0,(a+b)*.5,0),(t,b-a,t),c)
    p.box((0,2.319,0),(.669,.84,.662),'FFE691')
    for j in range(4):
        with orient(p,.5*pi*j):
            p.box((.34,2.314,.34),(.091,1.017,.092),TEAL)
            for dx in [-.15,0.,.15]:
                p.box((dx,2.329,.339),(.021,.934,.022),SIENNA)
            p.box((0,2.241,.358),(.669,.023,.019),TEAL)
            p.box((0,2.629,.358),(.669,.078,.042),SIENNA)
    tile_roof(p,0.,1.388,1.368,2.763,.416,.155,SIENNA,'33585C',spacing=.193)
    p.tube((0,3.171,0),(0,3.484,0),.064,.025,GOLD)
    p.bulb((0,3.392,0),(.096,.096,.096),GOLD,8,4)
    export('islet_glow',[p],(29.,0.,0.))


def build():
    reef()
    woods()
    beacon()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'lagoons.blend'),compress=True)
    (SOURCE/'lagoons.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

if __name__=='__main__':build()
