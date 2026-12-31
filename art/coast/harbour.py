"""Tidal watch and citrus bar. Build with Blender -b --factory-startup -P art/coast/harbour.py.
Geometry in metres, +Y up. Rigid sections separate for the lamp, juicer and serving glass.
"""
import sys, json
from contextlib import contextmanager
from pathlib import Path
from math import degrees, radians, atan2
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (bpy,SOURCE,INVENTORY,Part,V,UP,SIDE,FRONT,
                         pi,tau,cos,sin,sqrt,lit,random,export,rotation)
from architecture import (DARK,COLUMN,BEAM,CYPRESS,LARCH,PAPER,SLATE,TILE,CLAY,
                          COPPER,BRONZE,HONEY,LIME,STONE,JADE,LAKE,column,bracket,lantern,canopy,pot)
from market import curvetube,hoop
from headland import OYSTER,ASH,LOAM,PINE,CINNABAR,MELON,BONE,BLUE
BLUEBLACK='213C45'
CELADON='4B8E88'
TARNISH='397872'
IRON='2A393A'
STONE_A='6B7779'
STONE_B='9CA6A4'
MILK='EEE2C5'
PORCELAIN='FFF3D6'
PANE='437C8B'
GOLD='DC9B46'
ROSES='A93829'
LANTERN='FFE9B3'

@contextmanager
def orient(p,theta,x=0,y=0,z=0):
    # Local +z is out through this facet. Apply only to the newly made pieces.
    start=len(p.vertices)
    yield p
    c,s=cos(theta),sin(theta)
    for i in range(start,len(p.vertices)):
        u,v,h=p.vertices[i]
        p.vertices[i]=(x+u*c-v*s,-z+u*s+v*c,y+h)

def polar(theta,r,y=0):
    return V((r*sin(theta),y,r*cos(theta)))

def octagon(p,y,h,r1,r2,dye,pieces=8):
    # Distance to corner, faces centred along the principal directions.
    with orient(p,pi/pieces):
        p.tube((0,y,0),(0,y+h,0),r1,r2,dye,pieces,smooth=False)

def parasol(p,y,w,hub,fall,lift,n=11):
    # Each tile follows one line of the roof's fan. The corner drains are
    # curved separately so that their silhouette stays crisp on the skyline.
    for sector in range(8):
        base=tau*sector/8
        def at(u,t):
            radius=hub+t*(w-hub)
            return polar(base,radius*cos(pi/8),y+fall*(1-t)**1.85+lift*abs(u)**3*t*t)+polar(base+pi/2,u*radius*sin(pi/8))
        for j in range(n):
            a,b=j*2/n-1,(j+1)*2/n-1
            for k in range(5):
                t,f=k/5,(k+1)/5
                path=[at(a,t),at(a,f),at(b,f),at(b,t)]
                p.prism(path,(0,-.052,0),lit('245051',1.+.175*sin(k*8.71+j*23+sector)))
                if j!=0:
                    p.tube(at(a,t),at(a,f)+polar(base,.014),.019+.008*t,.022+.008*f,'3F7470',7,False)
                if j%2:p.beam(at(a,t)-UP*.09,at(a,f)-UP*.09,.073,LARCH,.07)
            front=polar(base,1.)
            p.beam(at(a,1.)-UP*.102,at(b,1.)-UP*.102,.098,COLUMN,.123)
            p.beam(at(a,1.)-UP*.151+front*.029,at(b,1.)-UP*.151+front*.029,.028,GOLD)
            if j:
                p.tube(at(a,1.)-front*.011,at(a,1.)+front*.037,.043,.045,PINE,9)
                p.tube(at(a,1.)+front*.037,at(a,1.)+front*.042,.023,.023,CELADON,9)
        pts=[at(-1,j/7)+UP*(.068+.113*(j/7)**7) for j in range(8)]
        curvetube(p,pts,.072,'274948',8)
        curvetube(p,[a+UP*.063 for a in pts],.021,TARNISH,6)
        tip=pts[-1]
        p.bulb(tip,(.089,.074,.089),COPPER)
        p.tube(tip,tip+UP*.145,.058,.033,GOLD,9)
        # A bell on a leather loop.
        q=tip-UP*.351
        p.tube(q-UP*.142,q,.008,.009,DARK,6)
        p.tube(q-UP*.25,q-UP*.148,.054,.023,COPPER,10)
        p.bulb(q-UP*.278,(.021,.039,.022),BRONZE)
    octagon(p,y+fall-.09,.117,hub+.113,hub+.065,TARNISH)

def portal(p):
    # Door with a circular light and fitted brass hardware.
    p.box((0,1.192,1.716),(1.40,2.400,.217),SLATE)
    p.box((0,1.222,1.831),(1.152,2.234,.084),DARK)
    for k in [-1,1]:
        p.box((k*.642,1.303,1.832),(.129,2.355,.163),BEAM)
        p.box((k*.646,.227,1.833),(.154,.372,.198),ASH)
        p.box((k*.646,.429,1.833),(.164,.031,.193),COPPER)
        for j in range(4):
            p.box((k*(j+.5)*.137,1.175,1.882),(.132,2.163,.026),lit(CINNABAR,1.+sin(j*9.)*.181))
        for y in [.201,.73,1.17,2.137]:
            p.box((k*.28,y,1.91),(.538,.061,.052),COLUMN)
            for dx in [-.178,.178]:
                p.bulb((k*.28+dx,y,1.943),(.018,.018,.015),GOLD,7)
        p.box((k*.068,.958,1.923),(.084,.258,.042),BLUEBLACK)
        p.bulb((k*.068,.998,1.964),(.031,.028,.021),HONEY)
        p.ring((k*.068,.959,1.976),.046,.012,.011,GOLD,12)
        lantern(p,k*.94,1.98,1.642,.881)
        p.box((k*.936,2.366,1.57),(.08,.076,.331),COLUMN)
        bracket(p,k*.61,2.344,1.685,.754)
    p.box((0,.058,1.877),(1.631,.115,.337),STONE_B)
    p.box((0,2.325,1.847),(1.472,.134,.205),COLUMN)
    p.tube((0,1.655,1.889),(0,1.655,1.909),.293,.293,PANE,32)
    p.ring((0,1.655,1.928),.313,.052,.065,DARK,36)
    p.ring((0,1.655,1.962),.311,.013,.008,GOLD,36)
    for x in [-.117,0,.117]:
        l=sqrt(.292**2-x*x)*2.
        p.box((x,1.655,1.932),(.023,l,.034),BRONZE)
        if x:p.box((0,1.655+x,1.932),(l,.023,.034),BRONZE)
    p.box((0,2.502,1.87),(1.102,.274,.128),COPPER)
    p.box((0,2.502,1.937),(1.051,.237,.024),PINE)

def lens_panels(p,glazing):
    # An open-work screen with a small vertical slot of glazing in each bay.
    for sector in range(8):
        a=tau*sector/8
        with orient(p,a):
            for k in (-1,1):
                p.box((k*.419,10.149,1.049),(.063,1.946,.066),PINE)
            for y in [9.305,9.431,10.815,11.04]:
                p.box((0,y,1.039),(.888,.051,.072),COPPER)
            p.box((0,9.239,1.046),(.89,.115,.05),PINE)
            p.box((0,9.368,1.044),(.89,.081,.06),CELADON)
            p.box((0,10.934,1.044),(.89,.193,.05),BLUEBLACK)
            for j in (-2,-1,0,1,2):
                p.box((.144*j,10.93,1.076),(.077,.077,.03),HONEY,rotation(FRONT,45))
        with orient(glazing,a):
            glazing.box((0,10.124,1.033),(.806,1.373,.013),'80C8C0')
    for y,h,r,c in [(9.13,.213,1.18,BLUEBLACK),(9.339,.065,.8,COPPER),(9.422,.105,.614,IRON),
                    (9.548,.097,.54,BRONZE),(9.665,.045,.335,COPPER),(10.758,.113,.573,IRON)]:
        p.tube((0,y,0),(0,y+h,0),r,r,c,24)

def beacon():
    p=Part('Pier lantern')
    lamp=Part('Lens','brass')
    glass=Part('Glass','glazing')
    # Plinth, pedestal, banded taper, cornice and an octagonal walking deck.
    for y,h,a,b,col in [
        (-.19,.323,1.96,1.951,STONE_A),(.126,.33,1.934,1.902,STONE_B),(.436,.123,1.961,1.869,STONE_A),
        (.547,2.03,1.837,1.817,MILK),(2.549,.187,1.846,1.879,BEAM),(2.703,.126,1.923,1.864,PINE),
        (2.726,.379,1.8,1.641,BLUEBLACK),(3.053,1.314,1.638,1.548,'EFE5CF'),
        (4.289,.083,1.598,1.598,COPPER),(4.358,1.387,1.566,1.473,CINNABAR),
        (5.683,.105,1.532,1.52,COPPER),(5.784,2.184,1.468,1.314,'F3E7D4'),
        (7.858,.299,1.379,1.364,CINNABAR),(8.132,.066,1.413,1.409,COPPER),
        (8.193,.42,1.344,1.37,PINE),(8.562,.128,1.513,1.786,BEAM),(8.677,.125,1.89,1.98,COLUMN),
        (8.792,.061,2.0,2.,HONEY),(8.846,.148,2.012,1.987,PINE),(8.992,.087,2.087,2.098,BEAM),
        (9.055,.115,2.113,2.086,CYPRESS),(10.9,.118,1.327,1.516,COLUMN),(11.,.26,1.571,1.86,JADE),
        (11.205,.469,1.735,.862,SLATE)]:
        octagon(p,y,h,a,b,col)
    portal(p)
    # Coal, bronze and cloud-white along the masonry return; ordinary glazed
    # slots run up the stair at a half-storey offset.
    for i in range(8):
        a=i*pi/4
        with orient(p,a):
            for k in (0,1):
                for j in (-1,0,1):
                    p.box((.466*j,.209+k*.16,1.771-k*.011),(.458,.151,.031),lit(STONE_B,1.+.205*cos(j+k*61.+i)))
            for k in (.618,):
                p.box((k,1.565,1.702),(.091,2.113,.091),TARNISH)
                p.box((k,1.565,1.749),(.016,1.972,.012),HONEY)
            if i>0 and i!=4:
                p.box((0,1.685,1.698),(.611,1.199,.123),BEAM)
                p.box((0,1.683,1.765),(.49,1.063,.033),PANE)
                p.box((0,1.13,1.797),(.697,.099,.217),STONE)
                for x in [-.125,.0,.125]:
                    p.box((x,1.686,1.789),(.029,1.038,.029),BRONZE)
                for y in [1.37,2.03]:
                    p.box((0,y,1.793),(.538,.039,.035),BRONZE)
            if i==4:
                p.box((0,1.41,1.688),(1.12,1.541,.178),COLUMN)
                p.box((0,1.41,1.792),(.998,1.416,.066),BLUEBLACK)
                for y in [.991,1.834]:
                    p.box((0,y,1.828),(.726,.026,.017),GOLD)
                p.ring((0,1.446,1.832),.329,.019,.023,COPPER)
                for k in range(8):
                    u=k*pi*.25
                    d=V((sin(u),cos(u),0))
                    e=V((cos(u),-sin(u),0))
                    o=V((0,1.446,1.834))
                    for s in [-1,1]:
                        p.prism([o+d*.076,o+d*(.29 if k%2==0 else .208),o+d*.121+e*.053*s],(0,0,.017),GOLD if s>0 else BONE)
                p.bulb(o,(.062,.062,.042),JADE)
                for x in [-.885,.885]:lantern(p,x,2.03,1.687,.942)
            for y in ([4.976,7.014] if i%2==0 else [5.92]):
                z=1.455-(y-4.0)*.063
                p.box((0,y,z),(.46,.909,.193),MILK)
                p.box((0,y,z+.104),(.346,.796,.067),BRONZE)
                p.box((0,y,z+.141),(.276,.678,.024),PANE)
                p.box((0,y,z+.159),(.029,.696,.025),BEAM)
                p.box((0,y,z+.159),(.282,.033,.025),BEAM)
                p.box((0,y-.463,z+.083),(.571,.083,.237),STONE_A)
                p.box((0,y+.454,z+.089),(.55,.098,.183),JADE)

            bracket(p,0,8.182,1.251,1.141)
            p.box((0,8.553,1.604),(.146,.202,.706),BEAM)
            p.box((0,8.555,1.958),(.101,.147,.026),HONEY)
            # Varnished balustrade and the open aisle around the lens.
            p.box((0,9.586,1.831),(1.535,.034,.047),GOLD)
            for y in [9.268,9.378,9.831,9.974]:
                p.box((0,y,1.831),(1.534,.063,.074),BEAM)
            for j in range(-4,5):
                p.box((j*.153,9.593,1.831),(.033,.594,.038),CINNABAR)
                p.box((j*.153,9.591,1.853),(.058,.061,.028),COPPER,rotation(FRONT,45))
            bracket(p,0,10.84,1.126,.816)
            if i%2==0:lantern(p,.448,10.824,1.456,.777)
        with orient(p,a+pi/8):
            p.box((0,9.628,1.981),(.116,.977,.116),COLUMN)
            p.bulb((0,10.154,1.981),(.071,.106,.071),HONEY)
            column(p,0,1.58,1.958,9.167,.074)
            p.beam((0,10.713,1.58),(0,11.247,2.087),.118,BEAM)
    parasol(p,2.944,2.263,1.512,.627,.136,10)
    parasol(p,11.315,2.313,.234,1.133,.372,12)
    lens_panels(p,glass)
    for y,h,r,t,dye in [(12.437,.113,.262,.165,GOLD),(12.543,.125,.137,.167,JADE),(12.668,.106,.159,.12,COPPER),
                       (12.765,.205,.077,.076,BRONZE),(12.967,.42,.071,.005,GOLD)]:
        p.tube((0,y,0),(0,y+h,0),r,t,dye,14)
    p.bulb((0,12.9,0),(.136,.191,.136),HONEY,12,6)
    # The lenticular drum turns around a distinct vertical spindle.
    for k in range(11):
        r=sqrt(1.55-((k-5)*.192)**2)*.405
        lower=9.703+.089*k
        lamp.tube((0,lower,0),(0,lower+.057,0),r-.037,r,'FFF2AF',24)
        lamp.tube((0,lower+.057,0),(0,lower+.08,0),r,r-.042,'FFE3A4',24)
    for k in range(4):
        with orient(lamp,k*pi*.5):
            lamp.box((0,10.135,.529),(.036,1.07,.036),COPPER)
    for y in (9.689,10.7):lamp.tube((0,y,0),(0,y+.034,0),.568,.568,GOLD,24)
    export("harbour_beacon",[p,glass,lamp])

# Citrus cart. The rig in juice_cart.gd only moves parts with named pivots.
SAFFRON='F7AA37'
MANDARIN='F97B14'
VERDANT='195647'
CREAM='F8E8BF'
GRASS='72A349'
SORREL='D34D31'
SEED='FFEAA7'

def wedge(p,c,r,edge=MANDARIN,meat='FFB12D',rot=0.):
    """Painted citrus slice with pith, segments and seeds, facing +Z."""
    c=V(c)
    p.tube(c-FRONT*r*.106,c+FRONT*r*.1,r,r,edge,32)
    p.tube(c+FRONT*r*.09,c+FRONT*r*.11,r*.899,r*.899,SEED,32)
    for j in range(9):
        a,b=j*tau/9+rot,(j+1)*tau/9+rot
        def pt(t,radius):
            return c+V((cos(t)*r*radius,sin(t)*r*radius,r*.112))
        pts=[pt(a+.09,.114),pt(a+.031,.742),pt(a+.102,.789),pt(a+.28,.81),pt(b-.157,.823),pt(b-.031,.767),pt(b-.091,.114)]
        p.prism(pts,(0,0,.004),lit(meat,.85+.145*(j%3)))
        if j%3==1 and r>.07:
            p.bulb(pt(a+.28,.38)+FRONT*.002,(.024*r,.056*r,.016*r),CREAM,6,4)

def leaf(p,q,t,l,w,col):
    q=V(q)
    d=V((cos(t),sin(t),.016))
    n=V((-sin(t),cos(t),.072))
    p.prism([q,q+d*l*.27+n*w*.793,q+d*l*.49+n*w,q+d*l,q+d*l*.65-n*w*.891,q+d*l*.29-n*w*.73],(0,0,-.006),col)
    p.beam(q+FRONT*.003,q+d*l*.77+FRONT*.002,w*.121,lit(col,1.7))

def canvas(p):
    # Linen strips over three steel bows and a cantilevered shopfront.
    cols=15
    span=2.262
    for x in [-.972,.972]:
        for z in [-.308,.318]:
            p.tube((x,.844,z),(x,2.04,z),.028,.026,VERDANT,10)
            for y in [1.036,1.813,1.957]:
                p.tube((x,y,z),(x,y+.043,z),.037,.034,GOLD,12)
        p.tube((x,1.677,.318),(x,1.957,.611),.017,.017,COPPER,9)
        curvetube(p,[(x,2.036,.581),(x,2.217,.249),(x,2.238,-.093),(x,2.138,-.403),(x,1.997,-.531)],.035,VERDANT)
    for z in [-.542,.621]:
        p.tube((-1.137,2.0,z),(1.137,2.,z),.028,.028,BEAM,10)
        for s in [-1,1]:
            p.bulb((1.146*s,2.,z),(.039,.038,.038),GOLD,10)
    def point(x,t):
        return V((x,2.052+.235*(sin(t*pi)**.72)+.017*cos(x*41.68),-.558+t*1.214))
    for j in range(cols):
        a=(j/cols-.5)*span
        b=a+span/cols
        c=CREAM if j%2 else 'F7A932'
        for q in range(9):
            u,t=q/9.,(q+1)/9.
            p.prism([point(a,u),point(a,t),point(b,t),point(b,u)],(0,-.019,0),c)
            p.tube(point(a,u),point(a,t),.004,.004,'F8C76B',4,False)
        for side,t in [(-1,0.),(1,1.)]:
            pts=[point(a,t),point(b,t)]
            for i in range(7):
                f=i/6.;x=b-f*(b-a)
                pts.append(point(x,t)-UP*(.104+.087*sin(pi*f)**.551)+FRONT*(side*(.028+.011*sin(x*29))))
            p.prism(pts,(0,0,.011),c)
            curvetube(p,pts[2:],.006,'FFE1A6',6)
    # Number-free illustrated sign. The live game supplies the shop's name.
    p.box((0,1.956,.706),(.945,.241,.063),GOLD)
    p.box((0,1.956,.743),(.921,.209,.029),VERDANT)
    for s in [-1,1]:
        p.box((s*.361,1.954,.769),(.031,.031,.026),HONEY,rotation(FRONT,45))
    wedge(p,(.0,2.336,.531),.243)
    for k in [-1,1]:
        leaf(p,(0,2.531,.548),.461 if k>0 else 2.815,.28,.069,'4E8A3B')
    for s in [-1.,1.]:
        lamp=V((s*.903,1.807,.497))
        p.tube(lamp,lamp+UP*.263,.006,.007,COLUMN)
        p.tube(lamp-UP*.02,lamp+UP*.063,.093,.041,VERDANT,16)
        p.tube(lamp-UP*.022,lamp-UP*.01,.099,.098,COPPER,16)
        p.bulb(lamp-UP*.046,(.044,.068,.044),LANTERN,12,5)

def wheels(p):
    # Wheels on both sides with crossed spokes, banded hubs and rear props.
    for s in [-1,1]:
        c=V((.582,.363,s*.438))
        hoop(p,c,.343,.028,'363437',36)
        hoop(p,c,.326,.013,CREAM,36)
        hoop(p,c,.311,.018,BEAM,36)
        hoop(p,c,.304,.006,HONEY,36)
        for i in range(16):
            a=i*tau/16
            v=V((cos(a),sin(a),0))
            u=V((cos(a+.243),sin(a+.243),0))
            p.tube(c+v*.057,c+u*.314,.013,.008,CYPRESS,7,False)
        for r,d,dye in [(.093,.032,BEAM),(.067,.048,VERDANT),(.04,.063,GOLD)]:
            p.tube(c-FRONT*d,c+FRONT*d,r,r,dye,14)
        p.bulb(c+FRONT*(s*.081),(.026,.026,.026),GOLD)
        p.tube((-.748,.132,s*.31),(-.748,.421,s*.31),.031,.031,VERDANT)
        p.tube((-.748,.084,s*.31-.048),(-.748,.084,s*.31+.048),.081,.081,'454239',14)
        p.tube((-.748,.085,s*.31-.054),(-.748,.085,s*.31+.054),.041,.041,GOLD,14)
        curvetube(p,[(-.932,.413,.329*s),(-1.139,.469,.329*s),(-1.296,.807,.329*s),(-1.384,.877,.329*s),(-1.473,.883,.329*s)],.023,VERDANT)
    p.tube((-1.451,.885,-.341),(-1.451,.885,.341),.03,.03,CYPRESS)
    p.tube((.581,.363,-.438),(.581,.363,.438),.046,.046,BRONZE)

def press(p,lever,piston):
    # A working manual lever press, hinge along the X axis at y=1.606, z=-.018.
    p.box((-.11,.969,-.014),(.363,.055,.487),BRONZE)
    p.box((-.11,1.011,-.014),(.346,.049,.476),'CC6846')
    p.box((-.11,1.04,-.012),(.319,.022,.416),GOLD)
    p.tube((-.11,1.02,.089),(-.11,1.053,.089),.121,.121,BRONZE,28)
    p.tube((-.11,1.047,.089),(-.11,1.057,.089),.112,.111,PINE,28)
    for i in [-1,1]:
        x=-.11+i*.153
        p.tube((x,1.031,-.168),(x,1.597,-.168),.027,.026,BRONZE,16)
        for y in [1.081,1.304,1.505]:
            p.tube((x,y,-.168),(x,y+.034,-.168),.033,.033,COPPER)
        p.beam((x,1.288,-.174),(x,1.352,.088),.022,JADE)
    for y,h,a,b,c in [(1.284,.063,.028,.078,COPPER),(1.341,.067,.077,.155,'C5713E'),
                      (1.409,.027,.158,.166,'D89057'),(1.434,.015,.171,.169,GOLD),
                      (1.447,.006,.146,.146,MILK)]:
        p.tube((-.11,y,.089),(-.11,y+h,.089),a,b,c,28)
    p.box((-.11,1.584,-.147),(.349,.076,.106),VERDANT)
    p.box((-.11,1.593,-.011),(.096,.094,.236),BEAM)
    for y,h,r,t,c in [(1.553,.034,.108,.147,BRONZE),(1.583,.05,.145,.139,COPPER),
                      (1.63,.069,.136,.053,'D2884D'),(1.691,.154,.021,.021,BRONZE)]:
        piston.tube((-.11,y,.089),(-.11,y+h,.089),r,t,c,24)
    # A cantilevered grip and visible cam on the left keep the stream in view.
    p.tube((-.37,1.606,-.018),(-.017,1.606,-.018),.024,.026,COPPER,24)
    p.tube((-.335,1.606,-.018),(-.267,1.606,-.018),.063,.054,VERDANT,28)
    p.beam((-.278,1.575,-.026),(-.264,1.424,-.165),.046,BRONZE)
    p.tube((-.339,1.606,-.018),(-.325,1.606,-.018),.052,.054,GOLD,28)
    for x0,x1,r,dye in [(-.384,-.345,.047,BRONZE),(-.393,-.383,.038,GOLD),(-.395,-.39,.023,'C95635')]:
        lever.tube((x0,1.606,-.018),(x1,1.606,-.018),r,r,dye,24)
    for j in range(8):
        a=tau*j/8
        lever.bulb((-.396,1.606+.029*sin(a),-.018+.029*cos(a)),(.0035,.0035,.0035),HONEY,6,4)
    lever.tube((-.363,1.606,-.018),(-.363,1.717,.474),.016,.018,BRONZE,16)
    for j in (.04,.12,.78,.89):
        u=V((-.363,1.606,-.018))+V((0,.111,.492))*j
        lever.tube(u,u+V((0,.00249,.011)),.0215,.0215,GOLD,16)
    lever.tube((-.467,1.717,.474),(-.259,1.717,.474),.035,.035,'BC4933',22)
    for s in [-1,1]:
        x=-.363+s*.107
        lever.bulb((x,1.717,.474),(.013,.035,.035),HONEY,16,7)
        for i in range(2):
            tx=-.363+s*(.081+i*.009)
            lever.tube((tx,1.717,.474),(tx+.003,1.717,.474),.0356,.0356,GOLD,22)
    # Brass valve beneath the ceramic funnel.
    for y,r,t,dye in [(1.271,.013,.016,BRONZE),(1.276,.018,.022,GOLD),(1.281,.021,.027,COPPER)]:
        p.tube((-.11,y,.089),(-.11,y+.006,.089),r,t,dye,20)
    # Gold gauge markings on each side of the copper bowl.
    for j in range(19):
        xy=polar(j*tau/19,.163,1.428)
        p.bulb(xy+V((-.11,0,.089)),(.007,.007,.007),HONEY,6,3)

def service(p,glass):
    # Preserves, cordial and drinking cups beneath the awning.
    rng=random.Random(384)
    for j in range(7):
        x=-.748+j*.233
        p.tube((x,.94,-.342),(x,1.264,-.342),.095,.095,('CB5335','E3AC59','B46C2E','92A041')[j%4],16)
        p.tube((x,1.013,-.342),(x,1.124,-.342),.096,.096,CREAM,16)
        p.tube((x,1.237,-.342),(x,1.278,-.342),.098,.099,HONEY,16)
        p.tube((x,1.263,-.342),(x,1.292,-.342),.1,.098,VERDANT if j%2 else SORREL,16)
        wedge(p,(x,1.067,-.246),.035)
    for j in range(2):
        x=.327+.158*j
        for i in range(4):
            low=.943+.039*i
            p.tube((x,low,-.113),(x,low+.135,-.113),.042,.068,CREAM,18)
            p.tube((x,low+.12,-.113),(x,low+.132,-.113),.069,.069,'59897F',18)
    for j in [-1,1]:
        x=.789*j
        for k in range(6):
            p.tube((x,1.3,-.235),(x+sin(k*2.4)*.064,1.475+cos(k*2.4)*.049,-.223+cos(k*2.4)*.037),.006,.006,HONEY if k%2 else JADE,6)
        p.tube((x,1.239,-.235),(x,1.39,-.235),.057,.065,CELADON,14)
    # Tapered handwoven crates. Character scale mandarins and small limes.
    for j,(x,dye) in enumerate([(-.628,'F2821D'),(.61,'AAD346')]):
        z=.126
        for k in range(8):
            y=.957+.014*k
            p.tube((x,y,z),(x,y+.014,z),.194+.004*k,.197+.004*k,BEAM if k%2 else LARCH,25)
        p.tube((x,1.061,z),(x,1.078,z),.242,.236,HONEY,27)
        p.tube((x,1.078,z),(x,1.081,z),.222,.222,COLUMN,27)
        for k in range(19):
            t=k*2.396
            center=V((x,1.19-.138*(k/19.)**2,z))+polar(t,.204*sqrt(k/18.))
            r=.046+rng.random()*.017
            p.bulb(center,(r,.92*r,r),lit(dye,.91+rng.random()*.241),11,6,rough=.021,seed=k*32)
            p.tube(center+UP*(r-.004),center+UP*(r+.011),.005,.003,BEAM,5)
            if k%3==0:leaf(p,center+UP*(r*.943),.39 if k%2 else 2.7,r*1.23,.017,'63923D')
        for k in range(16):
            d=polar(tau*k/16,.21)
            p.beam((x+d.x,.952,z+d.z),(x+d.x*1.105,1.071,z+d.z*1.105),.013,CYPRESS)
        p.box((x,1.014,.358),(.126,.066,.012),MILK)
        wedge(p,(x,1.013,.366),.029,edge=dye)
    for j in [-1,1]:
        x=j*.985
        p.box((x,1.095,-.027),(.173,.045,.476),VERDANT)
        for k in range(3):
            z=-.183+k*.152
            p.tube((x,1.108,z),(x,1.212,z),.051,.063,'BF6A3C',10)
            for a in range(5):
                with orient(p,tau*a/5,x,1.212,z):
                    leaf(p,(0,0,0),.59+.319*(a%3),.126+.095*rng.random(),.038,'6A9941' if a%2 else JADE)

def juice():
    p=Part('Barrow')
    moving=Part('Handle','copper')
    piston=Part('Ram','brass')
    glass=Part('Tumbler','glazing')
    liquid=Part('Juice')
    garnish=Part('Garnish')
    canvas(p)
    wheels(p)
    p.box((0,.574,0),(1.975,.561,.747),VERDANT)
    for j in range(22):
        x=-.945+j*.09
        for k in (1,-1):
            p.box((x,.588,k*.379),(.086,.539,.018),lit('328974',.83+.17*sin(j*34.7)))
    for y,h,w,d,c in [(.301,.054,2.039,.807,BEAM),(.341,.028,2.014,.793,CYPRESS),
            (.827,.062,2.054,.825,BEAM),(.862,.041,2.136,.886,CREAM),(.9,.076,2.194,.926,CYPRESS)]:
        p.box((0,y,0),(w,h,d),c)
    for j in range(9):
        p.box((0,.937,-.41+j*.101),(2.171,.018,.098),lit('CF9460',.91+.13*sin(j+71)))
    for z in [-.397,.397]:
        for x in [-.956,-.497,.244,.946]:
            p.box((x,.574,z),(.038,.457,.037),BEAM)
            for y in [.403,.77]:
                p.bulb((x,y,z*1.059),(.011,.011,.01),HONEY)
    p.box((-.198,.578,.418),(1.128,.328,.038),HONEY)
    p.box((-.198,.578,.445),(1.082,.296,.019),PINE)
    wedge(p,(-.548,.594,.47),.193)
    leaf(p,(-.531,.752,.492),.45,.21,.04,'77AC4B')
    press(p,moving,piston)
    service(p,glass)
    # One continuous drinking glass with visible lip, base and facet lines.
    for y,h,r,t in [(1.055,.019,.063,.065),(1.073,.151,.065,.082),(1.223,.008,.084,.084)]:
        glass.tube((-.11,y,.089),(-.11,y+h,.089),r,t,'B1E5D9',32,closed=y<1.06)
    hoop(glass,(-.11,1.231,.089),.082,.003,'E6FAED',32,1.,False)
    hoop(glass,(-.11,1.072,.089),.065,.003,'E6FAED',32,1.,False)
    for j in range(12):
        a=j*pi/6.
        low=polar(a,.064,1.063)+V((-.11,0,.089))
        high=polar(a,.073,1.14)+V((-.11,0,.089))
        glass.tube(low,high,.0016,.0013,'B1DCC9',5)
    from frost import serving
    parts=serving(p,liquid,garnish)
    export("citrus_bar",[p,moving,piston,glass,liquid,garnish]+parts,(5,0,0))

if __name__=="__main__":
    beacon()
    juice()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'harbour.blend'),compress=True)
    (SOURCE/'harbour.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
