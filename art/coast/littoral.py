"""Hand-built plants, columnar rock and limestone in metric Y-up game space.
Run in Blender. Local origin is always the centre of the soil contact patch.
"""
import json
import sys
from math import sin, cos, pi, tau, sqrt
from random import Random
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent))
from build_coast import bpy, V, UP, FRONT, SIDE, Part, lit, color, export, SOURCE, INVENTORY


def east(angle):
    return cos(angle)*SIDE+sin(angle)*FRONT


def leaf(p,base,direction,width,roll,tone):
    # The raised midrib shades the two leaf halves independently.
    d=direction.normalized()
    n=d.cross(UP).normalized()
    normal=n.cross(d)
    n=cos(roll)*n+sin(roll)*normal
    normal=n.cross(d)
    a=p.point(base,lit(tone,.54))
    b=p.point(base+.39*direction-n*width,lit(tone,.89))
    c=p.point(base+.65*direction-n*width*.81,lit(tone,1.06))
    mid=p.point(base+.55*direction+normal*width*.51,lit(tone,1.22))
    e=p.point(base+.57*direction+n*width,lit(tone,.97))
    f=p.point(base+direction-normal*width*.31,lit(tone,1.42))
    for tri in [(a,b,mid),(b,c,mid),(mid,c,f),(f,e,mid),(mid,e,a)]:
        p.face(tri,False,normal)


def rosette(p,base,n,radius,petal,seed):
    rng=Random(seed)
    n=n.normalized()
    u=n.cross(UP).normalized()
    v=u.cross(n)
    for ring,(count,size,lift) in enumerate(((7,1.,.31),(5,.71,.68))):
        for i in range(count):
            a=tau*i/count+ring*.43
            d=u*cos(a)+v*sin(a)
            cross=u*sin(a)-v*cos(a)
            r=radius*size*rng.uniform(.86,1.07)
            mid=base+d*(r*.62)+n*(r*lift)
            c=lit(petal,rng.uniform(.87,1.12))
            verts=[p.point(base,lit(c,.37)),p.point(mid-cross*r*.44,c),
                   p.point(base+d*r*.88+n*r*lift*1.19-cross*r*.264,lit(c,1.31)),
                   p.point(base+d*r+n*r*lift*1.25,lit(c,1.52)),
                   p.point(base+d*r*.86+n*r*lift*1.12+cross*r*.303,lit(c,1.49)),
                   p.point(mid+cross*r*.44,lit(c,.84)),
                   p.point(mid-n*.083*r,lit(c,1.08))]
            for j in range(6):p.face((verts[j],verts[(j+1)%6],verts[-1]),True,n)
    p.bulb(base+n*radius*.384,(radius*.286,)*3,'FFBF3C',7,3)
    for i in range(6):
        pnt=base+.53*radius*n+radius*.179*(cos(i*1.04)*u+sin(i*1.04)*v)
        p.bulb(pnt,(radius*.072,)*3,'FFF396',4,2)


def camellia(variant):
    p=Part('Leaves')
    rng=Random(31733+146*variant)
    palette=[['155748','186244','428B43','78A943','ADCE5C'],
             ['194F3D','306941','3B965A','82AB4E','B5C563'],
             ['124B48','1A624C','45903E','93B648','D3BC69']][variant]
    petal=['FF3F53','FFDBB5','E64B75'][variant]
    p.tube((0,-.041,0),(.017,.311,-.01),.064,.028,'625037',7)
    for j in range(11):
        a=j*2.39996+.3
        q=.32*(1.-j*.062) if j<10 else .018
        c=east(a)*q+UP*(.235+j*.049+rng.uniform(-.051,.071))
        p.tube(UP*.137,c,.025,.012,'65432F',5)
        berry=rng.uniform(.166,.212)
        p.bulb(c,(berry,berry*.86,berry),palette[1],7,4,.18,120+j,.44)
        for k in range(43):
            az=k*2.39996+j*.648
            height=rng.uniform(-.62,1.)
            ray=east(az)*sqrt(1.-height*height)+UP*height
            pos=c+ray*(berry*.78)
            bias=ray+UP*rng.uniform(-.16,.49)
            scale=rng.uniform(.097,.169)
            tone=palette[min(4,max(0,int(.25+2.42*pos.y+height+rng.uniform(-.4,1.39))))]
            leaf(p,pos,bias.normalized()*scale,scale*rng.uniform(.183,.318),rng.uniform(-1.04,1.04),tone)
        if (j+variant)%3!=1:
            n=east(a)+UP*rng.uniform(.266,1.15)
            rosette(p,c+n.normalized()*(berry*1.47),n,rng.uniform(.059,.083),petal,j)
    export('camellia_'+str(variant),[p],(variant*1.755,0,0))

def column(p,origin,width,depth,h,seed,base,limestone):
    # Stagger the parallel cooling fractures and weather individual facets.
    rng=Random(seed)
    n=rng.randint(6,10)
    profile=[]
    azimuth=rng.uniform(-pi,pi)
    for j in range(n):
        turn=azimuth+tau*(j+rng.uniform(-.18,.18))/n
        side=east(turn)
        r=rng.uniform(.83,1.18)
        shape=V((width*side.x*r,0,depth*side.z*r))
        profile.append((shape,rng.uniform(-.058,.068)))
    offset=east(rng.uniform(-pi,pi))*rng.uniform(.09,.21)*min(width,depth)
    tilt=rng.uniform(-.15,.15)
    rings=[]
    if limestone:
        layers=[(-.13,.89,.54),(.11,1.,.76),(.43,.932,.82),(.48,.81,1.02),
                (.488,.79,.61),(.53,.9,.87),(.76,.86,1.029),(.88,.77,1.12),(1.,.44,1.3)]
    else:
        layers=[(-.16,.98,.53),(.13,1.,.71),(.55,.86,.9),(.818,.82,.93),
                (.91,.75,1.),(.985,.54,1.21)]
    for y,scale,shade in layers:
        ring=[]
        for k,(v,raise_by) in enumerate(profile):
            pt=origin+offset*y+UP*(h*(y+raise_by)+v.x*tilt)+v*scale
            ring.append(p.point(pt, lit(base,shade*rng.uniform(.91,1.07))))
        if rings:
            for j in range(n):
                m=(j+1)%n
                p.face((rings[-1][j],ring[j],ring[m],rings[-1][m]),False,profile[j][0]+profile[m][0])
        rings.append(ring)
    top=p.point(origin+offset+UP*(h*1.014),lit(base,1.17))
    for j in range(n):p.face((top,rings[-1][(j+1)%n],rings[-1][j]),False,UP)


def broken_stone(variant,lime):
    rng=Random(713+variant*347+32*lime)
    p=Part('Flint')
    tones=['A89E88','AFA897','B9AA96','948A7C','B7B699'] if lime else ['545967','555060','676770','6E6972','736B65']
    column(p,V((0.,-.014,0)),.419,.389,.834,rng.randint(0,9999),tones[variant],lime)
    for j in range(6+variant):
        angle=2.399*j+.71*variant
        pt=east(angle)*rng.uniform(.28,.467)
        scale=rng.uniform(.13,.234)
        column(p,pt,scale,scale*rng.uniform(.7,1.24),rng.uniform(.19,.594),
               rng.randint(0,9999),rng.choice(tones),lime)
    export(('chalk_' if lime else 'basalt_')+str(variant),[p],(variant*1.755,2.4 if lime else 4.8,0))


def entrance():
    # Inside height 2.8 m, clear span 3.2 m. Rock turns into the recess, so
    # the portal reads from an oblique angle as well as head-on.
    stone=Part('CaveRock')
    trim=Part('Supports')
    moss=Part('Ferns')
    lantern=Part('WarmLight','glazing')
    rng=Random(8481)
    palette=['747583','696F7B','645E6B','776F68','7B7473']
    count=25
    inner=[]
    outer=[]
    for i in range(count):
        a=pi*(1.-i/(count-1))
        # The jambs begin below ground. The shape becomes a low shallow vault.
        f=1.-abs(2.*i/(count-1)-1.)
        x=1.63*cos(a)*(.993+(.09 if i%3==0 else .013)*sin(a))
        y=-.24+2.991*max(.0,sin(a))**.737
        inpoint=V((x,y+(.04 if i%4==0 else -.019),0.))
        u=V((cos(a),sin(a),0.))
        inner.append(inpoint)
        outer.append(inpoint+u*(.731+.26*rng.random()+.14*f))
    # Slanted voussoirs, a bevel, a shaded soffit, and the dark rear face.
    for i in range(count-1):
        col=rng.choice(palette)
        z=.518+rng.uniform(-.16,.297)
        a,b,c,d=inner[i],inner[i+1],outer[i+1],outer[i]
        rings=[]
        for depth,wide,light in [(-1.682,1.15,.337),(-.3,1.105,.46),(.17,1.015,.703),(z-.081,1.,.96),(z,.836,1.13)]:
            center=(a+b+c+d)*.25+FRONT*depth
            ring=[stone.point(center+(q-(a+b+c+d)*.25)*wide,lit(col,light*rng.uniform(.84,1.07))) for q in (a,b,c,d)]
            if rings:
                for j in range(4):
                    k=(j+1)%4
                    stone.face((rings[-1][j],ring[j],ring[k],rings[-1][k]))
            rings.append(ring)
        stone.face(rings[-1],False,FRONT)
        if i%2==0 and 2<=i<=21:
            r=rng.uniform(.39,.75)
            column(stone,(d+c)*.5-FRONT*.3-UP*r*.39,r*.79,.731,r,60+i,rng.choice(palette),False)
    for i in (-1,1):
        for k in range(7):
            x=i*rng.uniform(2.,2.52)
            h=rng.uniform(.38,2.23)
            column(stone,V((x,.0,rng.uniform(-.483,.616))),rng.uniform(.25,.443),.38,h,k+270,rng.choice(palette),False)
        mark=V((1.984*i,.0,1.02))
        trim.tube(mark-UP*.09,mark+UP*1.684,.059,.048,'603B2A',9)
        trim.tube(mark-UP*.03,mark+UP*.237,.106,.087,'37485A',8)
        for y in (.245,1.292,1.504):
            trim.tube(mark+UP*y,mark+UP*(y+.032),.069,.069,'CC9D52',8)
        top=mark+UP*1.695
        trim.tube(top,top+.067*UP,.179,.143,'3F403A',8)
        trim.tube(top+UP*.39,top+UP*.521,.236,.017,'214142',8,True,False)
        trim.tube(top+UP*.369,top+UP*.395,.201,.235,'BA854F',8)
        trim.bulb(top+UP*.515,(.041,.062,.041),'D6AA69',7,4)
        for angle in range(6):
            off=east(angle*pi/3)*.138
            trim.tube(top+off,top+UP*.383+off,.012,.012,'3B3023',5)
        lantern.tube(top+UP*.054,top+UP*.374,.13,.13,'FFE6A6',10)
        for k in range(8):
            root=mark+V((i*rng.uniform(.152,.313),.012,rng.uniform(-.14,.18)))
            column(stone,root,.235,.298,rng.uniform(.124,.379),k+35,rng.choice(palette),True)
    for j in range(12):
        q=outer[rng.randint(4,20)]+FRONT*rng.uniform(.425,.713)
        end=q-V((rng.uniform(-.16,.16),rng.uniform(.35,.841),-.159))
        moss.tube(q,end,.018,.01,'3E5639',6)
        for k in range(15):
            t=k/15.
            leaf(moss,q.lerp(end,t),V((rng.choice((-1.,1.))*rng.uniform(.072,.174),rng.uniform(-.153,.044),.074)),
                 .051*(1.-.5*t),rng.uniform(-.75,.73),rng.choice(('547B37','95B04B','748F40','B1C461')))
    export('sea_cavern',[stone,trim,moss,lantern],(8,0,0))


def main():
    entrance()
    for i in range(3):
        camellia(i)
        broken_stone(i,True)
        broken_stone(i,False)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'littoral.blend'),compress=True)
    (SOURCE/'littoral.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')


if __name__=='__main__':main()
