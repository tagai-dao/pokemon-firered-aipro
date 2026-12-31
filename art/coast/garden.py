"""Build the open-air play court and its hand-stitched silk ball.
Run Blender -b --factory-startup -t 3 --python-exit-code 1 -P art/coast/garden.py.
The origin is the surface at the centre of the circular play deck, +Y up.
"""
import sys
import json
from pathlib import Path
from random import Random
from math import pi,tau,cos,sin,sqrt
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import limb, bpy, SOURCE, INVENTORY, Part, V, UP, SIDE, FRONT, lit, color, export, rotation
from architecture import column, bracket, pot
from market import curvetube,hoop
from harbour import orient
from littoral import leaf

LIME='F4E7CA'
PLASTER='E6D8BA'
STONE='ABA793'
STONE_B='7D847E'
PINE='265956'
PINE_LIGHT='417970'
TIN='BDD9BD'
SCARLET='BD4932'
CRIMSON='95342D'
BRASS='CB8642'
GLAZE='F3BB61'
TEAK='975135'
CORD='703632'
EMBER='FFAD4A'
CHARCOAL='3C373A'
SLATE='314851'
BLUE='4D6C76'
BARK='623929'
FLOOR='E5BB7E'
ANG=tau/16

def ray(a):
    return V((sin(a),0,cos(a)))

def v(a,r,y=0):
    return ray(a)*r+UP*y

def band(p,a,b,small,big,y,c,lift=0.):
    points=[v(a,small,y),v(b,small,y),v(b,big,y+lift),v(a,big,y+lift)]
    p.face([p.point(q,c) for q in points],False,UP)

def join(p,centre,r,h,d,c,segments=64):
    p.tube(centre+UP*h,centre+UP*(h+d),r,r,c,segments)

def deck(p):
    # Individual plank ends meet a lacquer rim. No visible openings between boards.
    rng=Random(417)
    centre=V((0,0,0))
    for low,top,r,col in [(-.732,-.351,2.975,STONE_B),(-.352,-.291,3.13,STONE),
        (-.291,-.09,3.02,PINE),(-.18,-.144,3.088,BRASS),(-.09,-.018,3.155,TEAK),
        (-.019,-.002,3.13,'82593E')]:
        join(p,centre,r,low,top-low,col,112)
    radius=2.881
    for j in range(34):
        z0=(j-17)*radius/17+.002
        z1=z0+2*radius/34-.004
        x0=sqrt(radius**2-z0**2)
        x1=sqrt(radius**2-z1**2)
        cut=rng.uniform(-.32,.38)*min(x0,x1)
        for a,b,c,d in [(-x0,cut-.0025,cut-.0025,-x1),(cut+.0025,x0,x1,cut+.0025)]:
            shade=lit('DDAD74',rng.uniform(.863,1.149))
            ids=[p.point(x,shade) for x in [(a,0,z0),(b,0,z0),(c,0,z1),(d,0,z1)]]
            p.face(ids,False,UP)
    for i in range(96):
        a=tau*i/96
        b=a+tau/96
        for r0,r1,c in [(2.853,2.91,GLAZE),(2.91,3.09,lit(PINE,1+.04*cos(i*37))),
                (3.09,3.13,GLAZE),(2.737,2.753,'AD7042'),(2.201,2.219,'B17A4A')]:
            band(p,a,b,r0,r1,.002,c)
        t=(a+b)*.5
        if i%2==0:
            ids=[v(t,2.945,.003),v(t+.014,3.0,.003),v(t,3.056,.003),v(t-.014,3.0,.003)]
            p.face([p.point(x,GLAZE) for x in ids],False,UP)
    for i in range(16):
        a=i*ANG
        for k in range(-2,3):
            s=a+.043*k
            band(p,s-.0031,s+.0031,2.48+abs(k)*.061,2.647,.002,'BB844E')
        c=v(a,2.989,-.43)
        p.tube(c,c+UP*.41,.105,.114,STONE_B,7)

def low_roof(p,span,front,h,depth,lift,seed):
    # Small raised corners. Purlins, slate courses, drip ends and gilded finials.
    runs=round(span/.168)
    step=span/runs
    def roof(x,t):
        end=(x*2/span)**4
        return V((x,h+lift*(1.-t)**1.88+.247*end*(.49+.51*t),front-depth*(1.-t)+.113*end))
    for j in range(runs):
        a,b=-span*.5+step*j,-span*.5+step*(j+1)
        for i in range(3):
            u=i/3
            w=(i+1)/3
            corners=[roof(a,u),roof(a,w),roof(b,w),roof(b,u)]
            p.prism(corners,(0,-.052,0),lit(BLUE,.893+.146*sin(i*1.83+j*6.6+seed)))
            p.tube(roof(a,u),roof(a,w)+FRONT*.017,.029,.034,SLATE,7,False)
        p.tube(roof(a,1)-FRONT*.031,roof(a,1)+FRONT*.044,.042,.046,SLATE,9)
        p.tube(roof(a,1)+FRONT*.044,roof(a,1)+FRONT*.058,.024,.024,BRASS,8)
        for y,z,width,tone in [(-.081,0,.082,CORD),(-.133,.031,.016,GLAZE),(-.149,0,.029,PINE)]:
            delta=V((0,y,z))
            p.beam(roof(a,1)+delta,roof(b,1)+delta,width,tone)
        for y,k,c in [(.019,.054,'415B63'),(.091,.019,'769891')]:
            p.beam(roof(a,0)+UP*y,roof(b,0)+UP*y,k,c)
        if j%2==1:p.beam(roof(a,0)-UP*.115,roof(a,1)-UP*.107,.067,TEAK)
    for sign in (-1,1):
        x=sign*span*.5
        for i in range(5):
            a,b=roof(x,i/5),roof(x,(i+1)/5)
            p.beam(a,b,.099,SLATE)
            p.tube(a+UP*.057,b+UP*.057,.033,.033,PINE_LIGHT,9)
        q=roof(x,0)
        curvetube(p,[q+V((sign*.087*a,a*a*.044,.0)) for a in [0,.7,1.4,2.1,2.5]],.063,SLATE,10)
        p.bulb(q+V((sign*.22,.283,0)),(.058,.11,.057),BRASS,10,6)

def lamp(p,lights,x,y,z,s=1.,red=True):
    c=V((x,y,z))
    def at(h):return c+UP*h*s
    p.tube(at(.231),at(.452),.008*s,.008*s,CORD,5)
    for a,b,r,t,tone in [(.235,.291,.127,.035,PINE),(.211,.239,.137,.15,BRASS),
         (.176,.214,.164,.119,CRIMSON),(-.202,-.176,.116,.162,CRIMSON),
         (-.239,-.199,.15,.124,BRASS),(-.258,-.239,.058,.132,PINE),
         (-.423,-.256,.032,.015,SCARLET)]:
        p.tube(at(a),at(b),r*s,t*s,tone,14)
    glass='FF8E4B' if red else 'FFE4A2'
    for a,b,r,t in [(-.183,-.112,.147,.198),(-.112,.108,.198,.198),(.108,.183,.198,.147)]:
        lights.tube(at(a),at(b),r*s,t*s,glass,16,False)
    for j in range(8):
        d=ray(j*tau/8)*s
        curvetube(p,[at(h)+d*r for h,r in [(-.18,.152),(-.111,.201),(.111,.201),(.18,.152)]],.006*s,CORD,4)
    for h in [-.092,.092]:
        hoop(p,at(h),.198*s,.0045*s,GLAZE,16,1.,False)

def moon_wall(p,lights):
    z=-6.241
    r=1.512
    h=1.042
    wall=2.863
    def at(a,r,d):return V((r*cos(a),h+r*sin(a),z+d))
    for lo,hi,sub in [(-pi/4,0,9),(0,pi,34),(pi,pi+pi/4,9)]:
        for j in range(sub):
            a,b=lo+(hi-lo)*j/sub,lo+(hi-lo)*(j+1)/sub
            for R,thick,depth,tone in [(r,.24,.448,STONE_B),(r-.028,.045,.483,lit(BLUE,1.051)),
                    (r+.033,.116,.478,lit('B49476',.937+.132*cos(j*2.8))),
                    (r+.159,.043,.506,PINE),(r+.202,.012,.522,GLAZE)]:
                gap=.0022 if tone!=STONE_B else 0.
                p.prism([at(a+gap,R,-depth/2),at(b-gap,R,-depth/2),
                         at(b-gap,R+thick,-depth/2),at(a+gap,R+thick,-depth/2)],(0,0,depth),tone)
            q=at(a,r+.194,-.173)
            t=at(b,r+.194,-.173)
            if lo==0:shape=[q,t,(t.x,wall,t.z),(q.x,wall,q.z)]
            else:
                end=1.95 if lo<0 else -1.95
                shape=[q,t,(end,t.y,t.z),(end,q.y,q.z)]
            p.prism(shape,(0,0,.346),LIME)
    for s in [-1,1]:
        mid=4.053*s
        p.box((mid,wall*.5-.15,z),(4.731,wall+.3,.366),LIME)
        p.box((mid,.102,z),(4.652,.317,.43),STONE)
        p.box((mid,.299,z),(4.72,.063,.447),STONE_B)
        p.box((mid,-.256,z),(4.653,.41,.458),STONE_B)
        p.box((1.837*s,.661,z),(.267,1.67,.41),PLASTER)
        for i in range(10):
            p.box((s*(1.97+.458*i),.134,z+.214),(.431,.237,.018),lit('86887F',1.+.189*cos(i*7.71)))
        for x in [2.33,5.94]:
            column(p,x*s,z+.248,2.521,0,.098)
            bracket(p,x*s,2.466,z+.248,.769)
        lamp(p,lights,2.349*s,2.211,z+.824,1.,True)
        p.beam((2.349*s,2.67,z+.307),(2.349*s,2.67,z+.885),.057,TEAK)
        # Openwork screen on the lime wall with alternating key patterns.
        x=3.957*s
        p.box((x,1.539,z+.182),(1.944,1.562,.045),'406156')
        for pair in [-1,1]:
            p.box((x+pair*.963,1.539,z+.241),(.109,1.716,.096),TEAK)
            p.box((x,1.539+.799*pair,z+.241),(2.04,.103,.105),TEAK)
            p.box((x,1.539+.733*pair,z+.258),(1.886,.036,.047),GLAZE)
        for j in range(-4,5):
            dx=.203*j
            p.box((x+dx,1.539,z+.249),(.026,1.397,.052),PINE_LIGHT)
            for k in [-1,1]:
                p.box((x+dx,1.539+k*(.477+.17*(j%2)),z+.255),(.197,.023,.039),GLAZE)
            if j in (-4,-2,0,2):
                p.box((x+dx+.103,1.539,z+.224),(.149,.149,.027),GLAZE,rotation(FRONT,45))
    p.box((0,2.809,z),(12.814,.183,.631),PINE)
    p.box((0,2.921,z),(12.924,.157,.833),STONE_B)
    low_roof(p,12.981,-5.457,2.859,.834,.271,92)

def stone_lantern(p,lights,base,r=1.):
    for bottom,top,a,b,tone in [(0,.126,.236,.236,STONE_B),(.126,.194,.224,.151,STONE),(.181,.584,.109,.091,STONE_B),
            (.57,.652,.111,.236,STONE),(.652,.704,.241,.23,STONE_B),
            (.946,.994,.322,.277,SLATE),(.994,1.134,.255,.053,BLUE),(1.135,1.214,.048,.079,SLATE)]:
        p.tube(base+r*UP*bottom,base+r*UP*top,r*a,r*b,tone,8,smooth=False)
    for j in range(4):
        q=base+ray(j*pi/2+.78539)*.176*r
        p.box(q+.819*r*UP,(.034*r,.264*r,.034*r),STONE)
    lights.box(base+UP*.821*r,(.242*r,.258*r,.242*r),'FFDE86')
    p.bulb(base+UP*1.245*r,(.093*r,.123*r,.093*r),STONE,8,4)

def bridge(p,lights):
    # A short arched timber bridge links the round deck to the gate.
    def at(x,u):
        return V((x,.026+sin(pi*u)*.268,-3.-u*3.13))
    for j in range(25):
        a,b=j/25,(j+1)/25
        for s in [-1,1]:
            q,t=at(s*.799,a),at(s*.799,b)
            p.beam(q-UP*.113,t-UP*.113,.168,CRIMSON,.115)
            for h,w,tone in [(.268,.055,TEAK),(.66,.063,CRIMSON),(.705,.052,BRASS)]:
                p.beam(q+UP*h,t+UP*h,w,tone)
        p.prism([at(-.826,a),at(-.826,b),at(.826,b),at(.826,a)],(0,-.067,0),lit('C68855',.911+.14*cos(j*1.22)))
    for s in [-1,1]:
        for j in range(11):
            c=at(s*.799,j*.1)
            if j%5==0:
                p.box(c+UP*.352,(.134,.948,.134),CRIMSON)
                p.box(c+UP*.808,(.142,.067,.142),PINE)
                p.bulb(c+UP*.905,(.08,.097,.08),GLAZE,9,5)
            else:
                p.box(c+UP*.429,(.04,.427,.043),CRIMSON)
        stone_lantern(p,lights,V((s*1.376,-.34,-3.299)),1.115)

def arcade(p,lights,glass):
    # Five bays with prominent column heads. Alternating transparent panels
    # and open bays cast a layered shadow from the outer roof.
    for h,w,d,c in [(-.261,.37,2.638,STONE_B),(-.053,.09,2.638,STONE),
            (0,.049,2.719,PINE),(.029,.032,2.66,'BD915E')]:
        p.box((0,h,-6.918),(12.8,w,d),c)
    for x in [-5.752,-3.448,-1.155,1.155,3.448,5.752]:
        column(p,x,-5.937,2.503,.036,.125)
        bracket(p,x,2.475,-5.937,1.072)
        p.tube((x,.348,-5.937),(x,2.32,-5.937),.134,.113,SCARLET,16)
        lamp(p,lights,x,2.116,-5.369,1.092,abs(x)<4)
        p.box((x,1.618,-7.873),(.143,3.181,.11),TEAK)
    for y,h,d,tone in [(2.426,.239,.191,CRIMSON),(2.674,.162,.195,PINE),(2.539,.033,.202,GLAZE),
            (2.751,.029,.211,GLAZE),(2.93,.139,.218,CORD)]:
        p.box((0,y,-5.937),(12.886,h,d),tone)
    for j in range(5):
        x=(j-2)*2.296
        p.box((x,.397,-7.861),(2.197,.758,.094),PLASTER)
        if j%2==1:
            for i in range(-5,6):
                p.box((x+.201*i,1.859,-7.828),(.036,2.1,.074),TEAK)
            p.box((x,1.932,-7.879),(2.184,2.287,.066),PINE)
        else:
            glass.box((x,1.819,-7.873),(2.202,2.165,.041),'BAD8C9')
        for y in [.824,2.724]:
            p.box((x,y,-7.801),(2.248,.092,.109),CORD)
            p.box((x,y+.038,-7.743),(2.247,.015,.015),GLAZE)
        if j!=2:
            for y,width,c in [(.648,.071,SCARLET),(.418,.027,GLAZE),(.273,.039,TEAK)]:
                p.box((x,y,-5.931),(2.134,width,.08),c)
            for k in range(9):p.box((x+(k-4)*.231,.436,-5.923),(.041,.301,.042),TEAK)
        for i in range(5):
            p.box((x+.349*(i-2),2.412,-5.836),(.095,.095,.031),GLAZE,rotation(FRONT,45))
    low_roof(p,12.843,-5.161,3.077,3.158,.824,132)
    # A writing desk, tea and rolled paper.
    for s in [-1,1]:
        x=s*2.346
        p.box((x,.661,-6.881),(1.592,.096,.736),TEAK)
        p.box((x,.723,-6.863),(.606,.022,.641),IVORY)
        for k in [-1,1]:
            for l in [-1,1]:
                p.box((x+.624*k,.338,-6.887+.288*l),(.086,.651,.086),PINE)
            p.tube((x+k*.325,.764,-7.189),(x+k*.325,.764,-6.518),.048,.048,'F6EBD9',12)
        tea=V((x+.486,.811,-6.744))
        p.bulb(tea,(.113,.117,.113),PINE_LIGHT,12,6)
        p.tube(tea-SIDE*.061,tea-SIDE*.212+UP*.101,.048,.022,PINE_LIGHT,10)
        p.bulb(tea+UP*.119,(.044,.032,.044),GLAZE,8,4)

IVORY='FFECC8'
def parapet(p,lights):
    for j in range(9):
        x=(j-4)*1.466
        p.box((x,-.148,-6.218),(.216,1.934,.218),STONE)
        p.box((x,.727,-6.218),(.253,.104,.254),PLASTER)
        p.bulb((x,.86,-6.218),(.181,.186,.181),STONE,8,4)
        if j<8:
            p.box((x+.733,-.266,-6.218),(1.442,1.112,.213),PLASTER)
            p.box((x+.733,.619,-6.218),(1.446,.146,.187),STONE)
            for k in range(6):
                p.box((x+.25+k*.193,.384,-6.218),(.074,.353,.074),STONE_B,rotation(FRONT,31))
    for x in [-3.3,3.3]:
        stone_lantern(p,lights,V((x,-.32,-5.527)),1.232)

def flowering_tree(p,leaves,root,s,hue,seed):
    # Trunk and leaves are independently lit and carry separate wind weights.
    rng=Random(seed)
    spine=[(0.,0.,0.,.419),(-.122,.43,-.08,.304),(.019,1.24,.109,.254),
           (.344,2.18,.204,.16),(.219,2.78,.496,.123),(.461,3.484,.482,.064),(.62,4.01,.513,.018)]
    path=[(root+V((x,y,z))*s,r*s) for x,y,z,r in spine]
    limb(p,path,10,BARK,411)
    for j in range(6):
        a=j*tau/6.
        limb(p,[(path[1][0],.149*s),(root+s*v(a,.415,.057),.093*s),
                (root+s*v(a,.881,-.014),.018*s)],6,BARK,j)
    for j in range(11):
        a=j*2.399+seed
        d=ray(a)
        n=ray(a+pi/2.)
        r=1.69-.076*j+rng.uniform(-.21,.61)
        tip=path[2+j//3][0]
        peak=tip+(d*r+UP*rng.uniform(.754,1.372))*s
        b=tip.lerp(peak,.446)+UP*.191*s+n*.253*s
        k=b.lerp(peak,.6)-UP*.149*s
        limb(p,[(tip,.123*s),(b,.092*s),(k,.063*s),(peak,.026*s)],7,lit(BARK,.91+.23*rng.random()),j)
        for i in range(4):
            leaf_base=peak if i%2 else k
            anchor=leaf_base+ray(a+i*2.071)*s*rng.uniform(.119,.836)+UP*s*rng.uniform(.041,.571)
            p.tube(leaf_base,anchor,.048*s,.016*s,BARK,6,False)
            scale=rng.uniform(.548,.944)*s
            pigment=hue[rng.randrange(len(hue))]
            leaves.bulb(anchor,(scale,.455*scale,.864*scale),pigment,9,5,.231,i*67+j,shade=.467)
            for m in range(14):
                d1=ray(m*2.399+.5*i)
                pos=anchor+(d1*rng.uniform(.487,.988)+UP*rng.uniform(-.325,.375))*scale
                side=UP.cross(d1)
                heading=d1*.621+UP*rng.uniform(-.881,.976)
                t=rng.uniform(.109,.278)*scale
                for u in [1,-1]:
                    q=pos+side*t*.371*u
                    tone=hue[rng.randrange(len(hue))]
                    ids=[leaves.point(q,lit(tone,.768)),leaves.point(q+side*t*u,tone),
                         leaves.point(q+t*(heading+side*.733*u),lit(tone,1.29)),leaves.point(q+heading*t*.773,tone)]
                    leaves.face(ids,False,UP+d1*.516)

def bamboo(p,leaves,x,z,count,seed):
    rng=Random(seed)
    for j in range(count):
        foot=V((x+rng.uniform(-.74,.74),-.03,z+rng.uniform(-.418,.418)))
        axis=(UP+V((rng.uniform(-.266,.266),0,rng.uniform(-.186,.186)))).normalized()
        tint=rng.choice(['4C843E','669540','96AC46','306F46'])
        for i in range(rng.randrange(6,12)):
            base=foot+axis*i*.462
            w=.041-.00235*i
            p.tube(base,base+axis*.47,w,w-.003,tint,7,False)
            p.tube(base,base+axis*.027,w*1.181,w*1.143,'AEC467',7,False)
            if i<3 or rng.random()>.635:continue
            t=ray(rng.random()*tau)
            tip=base+(t*.818+UP*.481)*rng.uniform(.621,1.116)
            p.tube(base,tip,.017,.006,tint,5,False)
            for q in range(7):
                at=base.lerp(tip,.25+.125*q)
                direction=(t*.281+UP*rng.uniform(-.33,.47)+t.cross(UP)*(1.-q%2*2)*.249)
                leaf(leaves,at,direction,.053,.321,rng.choice(['73AA40','99BD4A','538D4C','C0CF54']))

def lotus(p,leaves,base,r,bloom,rng):
    a=rng.uniform(0,tau)
    mid=leaves.point(base,'527C3C')
    shade=rng.choice(['69B261','448962','6A994F','258770'])
    row=[]
    for i in range(18):
        rim=base+v(a+i*tau/18,r*rng.uniform(.92,1.056),r*rng.uniform(.017,.135))
        row.append(leaves.point(rim,lit(shade,.917+.193*sin(i*1.47))))
        if i>0:leaves.face([mid,row[i-1],row[i]],False,UP)
    if not bloom:return
    point=base+UP*rng.uniform(.126,.263)
    p.tube(base-UP*.08,point,.011,.007,'418150',5,False)
    leaves.bulb(point+UP*.041,(.055,.041,.055),'FFCA41',9,5)
    for j in range(14):
        direction=ray(2.399*j)
        vec=(direction*(.176-.009*j)+UP*(.052+.0087*j))
        leaf(leaves,point,vec,.059,.0,rng.choice(['FFA5B2','FFE3CE','FF7E9C']))

def grounds(p,leaves):
    rng=Random(3297)
    for i in range(142):
        a=i*2.39996
        c=v(a,rng.uniform(3.407,5.264),-.302+rng.random()*.012)
        if abs(c.x)<1.267 and c.z<0.:continue
        lotus(p,leaves,c,rng.uniform(.116,.299),i%6==1,rng)
    for i in range(39):
        a=tau*i/39
        if abs(a-pi)<.207:continue
        for j in range(3):
            k=rng.uniform(.24,.746)
            side=5.591+rng.uniform(-.306,.369)
            u=v(a+.056*j,side,-.343)
            p.bulb(u,(k,k*rng.uniform(.66,1.36),k*.91),rng.choice(['688787','889881','919688','5C7775']),9,5,.191,i*13+j,shade=.486,smooth=False)
    bamboo(p,leaves,-3.44,-5.135,9,15)
    bamboo(p,leaves,4.86,3.718,11,83)
    bamboo(p,leaves,-5.089,-1.184,8,116)
    for pos,k,shades,seed in [
        ((3.713,.026,-4.76),1.23,['FFABC0','ED8188','FFC5BD','CB617C'],10),
        ((-4.673,.026,-3.44),.911,['FFCBBA','FEBCA5','FF9E9B','E47280'],32),
        ((-5.08,.012,2.446),1.37,['E85321','FB952B','BB3921','EA6523'],24),
        ((2.689,.021,4.957),1.169,['729E30','91BF35','428450','93B337'],192),
        ((-2.939,.041,-9.783),1.796,['D7768D','FB9AA1','ED789C'],381)]:
        h=V(pos)
        p.bulb(h-UP*.406,(1.085,.583,.998),'728361',12,6,.181,seed)
        flowering_tree(p,leaves,h,k,shades,seed)

def toy():
    p=Part("Brocatelle")
    q=Part("Needlework","brass")
    # Sphere of hand stitched silk panels with ivory purl and a golden flower eye.
    r=.145
    def at(a,t,d=r):
        return v(a,d*cos(t),d*sin(t))
    for i in range(8):
        a=i*tau/8
        tone=[SCARLET,'FFD03E','127A74','F27743'][i%4]
        for j in range(9):
            for k in range(5):
                side=a+k*tau/40
                shape=[]
                for u,h in [(0,j),(1,j),(1,j+1),(0,j+1)]:
                    theta=(h/9-.5)*2.887
                    shape.append(at(side+u*tau/40+.126*sin(2.*theta),theta))
                p.face([p.point(pos,lit(tone,.786+.217*sin(pi*(k+.5)/5))) for pos in shape],True,shape[0])
        curvetube(q,[at(a+.126*sin(theta*2),theta,r+.001) for theta in [-1.447+.16*j for j in range(19)]],.0031,IVORY,6)
        u=a+pi/8
        d=ray(u)
        h=ray(u+pi/2)
        centre=d*.146
        for j in range(5):
            theta=tau*j/5
            side=h*cos(theta)+UP*sin(theta)
            q.tube(centre+side*.004,centre+side*.0245,.0035,.0069,GLAZE,6)
        q.bulb(centre,(.006,.006,.006),IVORY,8,4)
    for s in [-1.,1.]:
        p.tube(UP*(s*.139),UP*(s*.148),.035,.022,SCARLET,24)
        hoop(q,UP*(s*.1435),.027,.0034,GLAZE,20,1.,False)
        q.bulb(UP*(s*.15),(.013,.006,.013),IVORY,8,4)
    export('garden_ball',[p,q],(0,0,1.128))

def carp():
    p=Part('Carp')
    prev=[]
    for j,(z,w) in enumerate([(-.35,.011),(-.255,.023),(-.13,.061),(.054,.095),(.153,.08),(.218,.06),(.244,.019)]):
        row=[]
        for k in range(16):
            a=tau*k/16
            tone='F06426' if (cos(a)>.284 and (k+j*6)%7<4) else 'FFF2C7'
            row.append(p.point((sin(a)*w,cos(a)*w*.808,z),tone))
        if j>0:
            for k in range(16):
                p.face([prev[k-1],prev[k],row[k],row[k-1]],True,(sin(a-tau*(16-k)/16),cos(a-tau*(16-k)/16),0))
        prev=row
    for s in [-1.,1.]:
        p.bulb((s*.053,.031,.186),(.012,.012,.012),'34262C',8,4)
        p.prism([(s*.061,.0,.142),(s*.202,.017,.037),(s*.127,.0,.018),(s*.041,-.024,.019)],(0,.008,0),EMBER)
        p.prism([(0,.0,-.221),(s*.089,.014,-.417),(.0,.0,-.342)],(0,.007,0),'F38635')
    export('garden_koi',[p],(2.9,0,-.197))

def build():
    p=Part('Joinery')
    frame=Part('MapleDeck')
    lights=Part('Lanterns')
    leaves=Part('Foliage')
    glass=Part('Glazing','glazing')
    deck(frame)
    moon_wall(p,lights)
    bridge(p,lights)
    with orient(p,-pi/2),orient(lights,-pi/2),orient(glass,-pi/2):
        arcade(p,lights,glass)
    for angle in [pi,pi/2]:
        with orient(p,angle),orient(lights,angle):
            parapet(p,lights)
    grounds(p,leaves)
    export('garden_pavilion',[p,frame,lights,leaves,glass])
    toy()
    carp()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'garden.blend'),compress=True)
    (SOURCE/'garden.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

if __name__=='__main__':
    build()
