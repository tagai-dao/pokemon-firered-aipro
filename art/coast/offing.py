"""Distant landforms, a five-storey tidal observatory, a fishing hamlet and a
lateen-rigged coastal junk. These silhouettes sit beyond the playable shoals.
All distances in metres. The shoreline is the local XZ plane.
"""
from math import sin,cos,pi,tau
from random import Random
import json,sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import Part,V,UP,FRONT,SIDE,lit,color,SOURCE,INVENTORY,bpy,export
from harbour import orient,polar,octagon
from lagoons import stone

rng=Random(3217)
IRON='293F48'
SLATE='315660'
TILE='377479'
MILK='DDD4BB'
MAHOGANY='74352B'
VERMILION='C85535'
GOLD='D6A658'
EMBER='FFCA4D'
PINE='19554A'
MOSS='709855'
JUNIPER='397449'


def cliff(p,base,w,h,d,slant=.0,rows=13):
    """Broken volcanic strata with a broad fissured base and a flat mossy lip."""
    a=[(i+rng.uniform(-.17,.17))*tau/rows for i in range(rows)]
    u=[rng.uniform(.79,1.108) for _ in a]
    splits=[rng.choice([-.05,.03,.079]) for _ in a]
    levels=[(-1.3,1.11,'40505F'),(.12,1.07,'637278'),(.47,.89,'72858A'),
            (h*.37,.78,'98A49C'),(h*.72,.703,'A19580'),(h*.933,.649,'C9C6A9'),
            (h*.975,.667,JUNIPER),(h,.568,MOSS)]
    prev=[]
    for n,(height,scale,tone) in enumerate(levels):
        rim=[]
        for i,t in enumerate(a):
            jitter=splits[i]*h*min(.69,max(.0,1.-height/h))*min(1.,max(0.,height*.57))
            r=u[i]*scale
            pos=base+V((w*(r*sin(t)+slant*height/h),height+jitter,d*r*cos(t)))
            col=lit(tone,.838+.24*rng.random()+splits[i])
            rim.append(p.point(pos,col))
        if prev:
            for i in range(rows):
                p.face([prev[i-1],prev[i],rim[i],rim[i-1]],False,polar(a[i],1.))
        prev=rim
    p.face(prev,False,UP)
    return base+V((w*slant,h,0))


def pine(p,foot,h,direction,scale=1.):
    crook=foot+polar(direction,h*.17,h*.445)
    top=crook+polar(direction+.6,h*.13,h*.461)
    p.tube(foot-UP*.21,crook,h*.062,h*.032,MAHOGANY,5,False,False)
    p.tube(crook,top,h*.033,h*.019,MAHOGANY,5,False,False)
    for i in range(3):
        x=[.39,.28,.04][i]*h
        start=crook.lerp(top,.36*i)
        end=start+polar(direction+2.43*i,x,.12*h)
        if i<2:p.tube(start,end,.033*h,.014*h,IRON,4,False,False)
        r=[.325,.292,.392][i]*h*scale
        p.bulb(end,(r,h*(.139+.02*i),r*.88),[PINE,JUNIPER,'57975B'][i],6,3,.188,rng.randrange(100000),shade=.517,smooth=False)


def pagoda(p,o):
    with orient(p,.27,*o):
        octagon(p,-.23,.83,3.45,3.2,MILK)
        octagon(p,.6,.283,3.38,3.28,IRON)
        octagon(p,.88,.18,3.41,3.41,GOLD)
        y=.969
        for k in range(5):
            w=4.566-.428*k
            h=2.814-.147*k
            octagon(p,y,h,w*.524,w*.492,VERMILION)
            octagon(p,y+h*.208,h*.368,w*.533,w*.505,EMBER)
            octagon(p,y+h*.618,h*.123,w*.547,w*.543,MAHOGANY)
            for i in range(8):
                v=polar(i*pi/4+pi/8,w*.52)
                p.tube(v+UP*y,v+UP*(y+h*.84),w*.036,w*.033,MAHOGANY,5,False,False)
            # Curved hips extend up at the corners, exposing the red soffit.
            for i in range(8):
                rings=[]
                for height,radius,tip,tone in [(.68,1.,.236,VERMILION),(.75,1.02,.24,SLATE),
                                                (.851,.749,.132,TILE),(1.042,.478,.0,SLATE)]:
                    row=[]
                    for j in range(5):
                        a=pi/4*(i+(j-2)*.25)
                        gain=abs((j-2)*.5)
                        point=polar(a,w*radius*(.928+.076*gain**2),y+h*(height+tip*gain**3))
                        row.append(p.point(point,lit(tone,1.-.181*gain)))
                    if rings:
                        for j in range(4):p.face([rings[-1][j],rings[-1][j+1],row[j+1],row[j]],False,UP)
                    rings.append(row)
                finial=polar((i+.5)*pi/4,w*1.01,y+h*.975)
                p.tube(finial,finial+UP*.354,.088,.046,GOLD,5)
            y+=h
        octagon(p,y,.785,1.333,.33,SLATE)
        p.tube((0,y+.461,0),(0,y+3.439,0),.127,.034,GOLD,7)
        for i in range(4):
            p.bulb((0,y+1+i*.445,0),(.454-i*.066,.124,.454-i*.066),GOLD,8,2)
        p.bulb((0,y+3.354,0),(.183,.304,.183),GOLD,8,4)


def dwelling(p,foot,w,tiles,angle):
    with orient(p,angle,*foot):
        h=w*rng.uniform(.42,.557)
        p.box((0,h*.418,0),(w,h*1.13,w*.579),MILK)
        for sign in [-1.,1.]:
            p.box((0,h*.559,sign*w*.294),(w*.786,h*.317,.071),EMBER)
            for i in range(5):
                p.box(((i-2)*w*.209,h*.556,sign*w*.304),(.131,h,.099),MAHOGANY)
            row=[]
            for i in range(7):
                x=i/3.-1.
                edge=V((x*w*.615,h*(.903+x**6*.225),sign*w*.442))
                ridge=V((x*w*.395,h*1.52,0))
                row.append([p.point(edge,tiles),p.point(edge.lerp(ridge,.53)-UP*.118,tiles),p.point(ridge,SLATE)])
            for i in range(6):
                for j in range(2):
                    p.face([row[i][j],row[i+1][j],row[i+1][j+1],row[i][j+1]],False,UP)
            p.beam((-.493*w,h*1.513,0),(.493*w,h*1.513,0),.147,IRON)
            p.face([p.point(v,tiles)for v in [(sign*w*.615,h*1.11,-w*.442),
                    (sign*w*.615,h*1.11,w*.442),(sign*w*.395,h*1.52,0)]],False,sign*SIDE)


def orchard(p,u,radius,h,n):
    for i in range(n):
        theta=(i+rng.random()*.64)*tau/n
        foot=u+polar(theta,radius*rng.uniform(.63,1.),-.14)
        pine(p,foot,h*rng.uniform(.59,1.38),theta+rng.uniform(-.31,.31))


def shoreline(p,u,w,n):
    for j in range(n):
        theta=j*tau/n
        at=u+polar(theta,w*rng.uniform(.84,1.07))
        size=rng.uniform(.7,2.3)
        stone(p,at,(size,size*rng.uniform(.47,.863),size*1.18),'87888B',6,j%2==0)


def watch_hill():
    p=Part('Bell Keep')
    crown=cliff(p,V((0,0,0)),11.26,7.46,9.02,-.14,19)
    pagoda(p,crown)
    orchard(p,crown,4.22,3.525,10)
    hill=cliff(p,V((5,0,-4)),5.78,10.79,6.1,.121,11)
    pine(p,hill+SIDE*1.64,5.338,1.578)
    pine(p,hill+FRONT*.92,3.64,.26)
    foot=cliff(p,V((-8,0,2)),7.21,3.51,5.86,-.371,11)
    dwelling(p,foot,4.051,SLATE,-.64)
    for i in [-1,1]:
        stone(p,foot+SIDE*(i*2.36),(.97,.617,1.2),'888677',7)
    pine(p,foot-SIDE*2.63,2.938,-1.344)
    shoreline(p,V((0,0,0)),9.,17)
    shoreline(p,V((-9,0,2)),6.,9)
    export('outer_keep',[p])


def village():
    p=Part('Cliff town')
    for j in range(4):
        x=j*5.43-8.145
        z=rng.uniform(-.848,.923)
        o=V((x,0,z))
        level=(2.632,3.646,4.211,1.932)[j]
        here=cliff(p,o,5.531,level,6.19,rng.uniform(-.079,.079))
        dwelling(p,here,rng.uniform(4.124,4.994),TILE if j%2 else SLATE,rng.uniform(-.251,.251))
        pine(p,here+V((-1.747,0,-1.779)),2.944,.644)
        cliff(p,o+V((2.,0.,4.271)),2.033,rng.uniform(.857,1.679),2.,-.186,9)
    summit=cliff(p,V((.859,0,-5.3)),8.728,9.866,5.49,.276)
    dwelling(p,summit,5.48,IRON,.112)
    for j in range(4):
        pine(p,summit+V(((j-1.5)*1.729,0,-1.67)),rng.uniform(3.26,5.43),j-1.5)
    for i in [-1,1]:
        apex=cliff(p,V((i*8.2,0.,-5.17)),5.337,6.22 if i==1 else 4.832,5.754,i*.133,9)
        orchard(p,apex,1.871,4.126,5)
    shoreline(p,V((-6.,0.,-1.)),6.7,11)
    shoreline(p,V((7.,0.,-1.)),6.4,9)
    # Timber trestle with two warm lights.
    p.box((-.2,1.,7.3),(13.27,.27,1.84),MAHOGANY)
    for j in range(7):
        x=2.09*(j-3)-.2
        p.box((x,.46,7.959),(.211,1.876,.211),IRON)
        if not j%3:
            p.box((x,1.93,7.959),(.147,1.24,.147),IRON)
            p.box((x,2.7,7.959),(.351,.57,.351),EMBER)
    export('outer_town',[p],(35,0,0))


def stacks():
    p=Part('Pines at sea')
    for x,z,w,h,tilt in [(-6.27,1.82,3.92,6.318,-.293),(-2.4,-1.91,5.637,12.91,.39),
                          (.957,1.5,3.49,8.331,.16),(4.743,-.975,4.314,14.716,.046),(8.,2.,3.821,3.952,.367)]:
        o=cliff(p,V((x,0,z)),w,h,w*.813,tilt,9)
        orchard(p,o,w*.387,2.82+(h>11)*.68,3)
    shoreline(p,V((0,0,0)),5.92,16)
    export('outer_pines',[p],(67,0,0))


def trader():
    p=Part('Travelling junk')
    hull=[]
    for h,s,tone in [(-.53,.66,IRON),(.211,.937,'984E39'),(.712,1.,MAHOGANY),(.817,1.,GOLD)]:
        ring=[]
        for i in range(16):
            t=i*tau/16
            ring.append(p.point((4.44*s*sin(t),h+abs(sin(t))**4*.611*s,1.249*s*cos(t)),tone))
        if hull:
            for j in range(16):
                p.face([hull[-1][j-1],hull[-1][j],ring[j],ring[j-1]],False,polar(j*tau/16,1))
        hull.append(ring)
    p.face(hull[-1],True,UP)
    p.box((-1.87,1.113,0),(2.829,.658,1.24),MAHOGANY)
    p.box((-1.87,1.45,0),(2.827,.27,1.248),EMBER)
    p.box((-1.87,1.697,0),(3.129,.286,1.84),SLATE)
    for j,(x,y,w,h,cloth) in enumerate([(-1.61,2.209,-2.21,3.971,'E7804A'),(.941,1.868,-2.274,5.989,'EBB663'),(2.928,1.61,-1.676,3.76,'E8D6AA')]):
        p.tube((x,.877,0),(x,y+h+.513,0),.09,.049,MAHOGANY,6)
        def surface(t,u):
            return V((x+w*(u-.174)*(1.-.21*t)-.21*sin(pi*t),y+h*t+u*t*.48,
                      -.39*sin(pi*u)-.082*sin(4*pi*t)))
        last=[]
        for k in range(7):
            line=[surface(k/6,u/5) for u in range(6)]
            if last:
                for a,b,c,d in zip(last,last[1:],line,line[1:]):
                    p.face([p.point(v,lit(cloth,.799 if v in last else 1.))for v in (a,c,d,b)],False,FRONT)
            p.beam(line[0],line[-1],.048,MAHOGANY)
            last=line
        pole=V((x,y+h+.46,0))
        p.face([p.point(v,VERMILION)for v in [pole,pole-UP*.467,pole-SIDE*1.324-UP*.16]])
    export('outer_junk',[p],(88.,0.,0.))


if __name__=='__main__':
    watch_hill()
    village()
    stacks()
    trader()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'offing.blend'),compress=True)
    (SOURCE/'offing.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
