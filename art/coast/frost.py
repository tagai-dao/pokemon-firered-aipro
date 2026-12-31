"""Serving pieces for the seasonal drinks. Called by harbour.juice().
Model at real scale, with named pivots for the fruit, the liquid, the tray and
the objects that float on it. One game unit is one metre.
"""
from build_coast import Part, V, UP, FRONT, SIDE, rotation, random, pi, tau, cos, sin, sqrt, lit
from market import hoop, curvetube

O = V((-.11,1.072,.089))
SEAT = V((.059,.946,.38))
JADE, CRUST, IVORY, GOLD = '174F4B','8F4932','FFF2CF','F3C560'
EDGE = ['FF8D0A','79A72D','E94B5C']
MEAT = ['FFBC33','D3E761','FFC5A0']
DARK = ['205663','1D5E4A','8B2E41']
NAMES = ['Honey','Pomelo','Peach']

def plate(p):
    # Low turned lacquered stand on the outer board. The glass comes to rest
    # on the inlaid ring at y=1.058, not suspended above the counter.
    for y,h,r,t,colour in [(0,.011,.082,.089,JADE),(.011,.012,.089,.084,CRUST),
             (.023,.004,.084,.084,GOLD),(.027,.014,.084,.068,JADE),
             (.041,.019,.068,.064,JADE),(.060,.025,.064,.099,'386D5A'),
             (.085,.007,.099,.112,CRUST),(.092,.005,.113,.114,GOLD),
             (.097,.012,.114,.112,JADE),(.109,.003,.111,.101,'DA9C56')]:
        p.tube(SEAT+UP*y,SEAT+UP*(y+h),r,t,colour,48)
    hoop(p,SEAT+UP*.112,.102,.0018,GOLD,44,1.,False)
    hoop(p,SEAT+UP*.112,.092,.0011,CRUST,44,1.,False)
    for j in range(20):
        a=tau*j/20
        v=V((sin(a),0,cos(a)))
        p.bulb(SEAT+UP*.053+v*.066,(.0028,.0051,.0028),GOLD,5,3)
        p.bulb(SEAT+UP*.112+v*.082,(.0038,.0011,.0038),IVORY,5,3)
    for i in range(7):
        c=V((-.748+i*.233,1.263,-.342))
        for y,r,dye in [(0,.0999,'D99847'),(.019,.1,'E5B258'),(-.052,.0953,'FACE74')]:
            hoop(p,c+UP*y,r,.0021,dye,24,1.,False)
        for j in range(7):
            a=(j-3)*.257
            p.bulb(c+V((sin(a)*.0955,-.105+.007*sin(j*2.4),cos(a)*.0955)),(.0039,.0039,.0039),IVORY,5,3)

def mint(p,q,a,l,w,col):
    # Folded blades with serrated edges, a lighter midrib and a shaded back.
    d=V((cos(a),sin(a),-.117))
    n=V((-sin(a),cos(a),.16))
    spine=[]
    for i in range(12):
        u=i/11
        shape=sin(pi*u)
        b=q+l*u*d+FRONT*.125*l*shape
        span=w*(.037+shape**.66)*(.925+.075*(-1)**i)
        spine.append([p.point(b+n*span-FRONT*.22*span,lit(col,.74+.23*u)),
                      p.point(b,lit(col,1.416+.22*u)),
                      p.point(b-n*span-FRONT*.34*span,lit(col,.87+.42*u))])
    for j,row in enumerate(spine[1:]):
        for k in [0,1]:
            p.face([spine[j][k],row[k],row[k+1],spine[j][k+1]],True,FRONT)
    curvetube(p,[q+l*u*d+FRONT*(.125*l*sin(pi*u)+.0002) for u in (0,.18,.38,.56,.83)],.00067,'D2E570',5)

def flower(p,c,r,col):
    for j in range(5):
        a=j*tau/5+.308
        d=V((cos(a),sin(a),.134))
        n=V((-sin(a),cos(a),0))
        ring=[c+d*factor*r+n*s*r for factor,s in [(0,.01),(.64,.31),(.9,.29),(1.,.117),(.877,0),(.99,-.127),(.92,-.31),(.61,-.35)]]
        p.prism(ring,(0,0,-.0012),lit(col,.89+.072*(j%3)))
    p.bulb(c+FRONT*r*.115,(r*.269,r*.269,r*.157),'F3BB36',10,5)

def speck(p,q,w,c):
    p.bulb(q,(w,w*1.32,w*.741),c,6,4)

def straw(p):
    a,b=O+V((.016,.069,-.025)),O+V((.073,.251,-.032))
    d=(b-a).normalized()
    up=d.cross(FRONT).normalized()
    side=up.cross(d)
    p.tube(a,b,.0058,.0056,IVORY,20)
    p.tube(b,b+d*.0005,.00417,.00417,JADE,18)
    # Jade spiral printed on a reusable ivory straw.
    strips=[]
    for j in range(124):
        t=j/123
        q=a.lerp(b,t)
        radial=up*cos(t*tau*8)+side*sin(t*tau*8)
        at=q+radial*(.00605-t*.00016)
        strips.append([p.point(at,JADE),p.point(at+d*.0057*min(1,(1.-t)*30),JADE)])
    for a,b in zip(strips,strips[1:]):p.face([a[0],a[1],b[1],b[0]],True)
    p.tube(O+V((.068,.237,-.031)),O+V((.0695,.242,-.032)),.0066,.00661,GOLD,18)

def citrus(p,g,r,index):
    edge=EDGE[index]
    p.tube(g-FRONT*.005,g+FRONT*.0014,r,r,edge,42)
    p.tube(g+FRONT*.0013,g+FRONT*.0029,r*.928,r*.906,IVORY,40)
    rng=random.Random(794+index)
    span=tau/(10-index)
    for j in range(10-index):
        a=span*j+.366
        def at(t,s):
            return g+V((cos(t)*r*s,sin(t)*r*s,.003))
        arc=[at(a+.068,.088),at(a+.026,.773),at(a+.101,.842),
             at(a+span*.44,.872),at(a+span-.114,.852),at(a+span-.023,.78),
             at(a+span-.073,.099)]
        p.prism(arc,(0,0,.0009),lit(MEAT[index],.736+j%4*.096))
        for k in range(4):
            t=a+span*rng.uniform(.215,.796)
            s=rng.uniform(.204,.731)
            p.tube(at(t,s)+FRONT*.0009,at(t,s+.104)+FRONT*.0009,.00051,.00026,IVORY,5)
    speck(p,g+FRONT*.0037,.003,IVORY)
    for j in range(14):
        t=j*tau/14
        speck(p,g+V((cos(t)*r*.955,sin(t)*r*.955,.0016)),.00084,'FFE5A2')

def peach(p,g,r):
    # Hand-shaped crescent cut through the stone, rosy skin and a cream centre.
    front,back=[],[]
    for j in range(25):
        t=pi*(.111+.776*j/24)
        rd=V((-sin(t),cos(t),.062))*r
        root=g+UP*(.031*r*sin(3*t))
        speckle=1.+.082*cos(2.*t)
        rows=[root+rd*v for v in [.24+.42*abs(cos(t)),.74,.87,.998,1.02]]
        for row,d in [(front,.0046),(back,-.0062)]:
            row.append([p.point(u+FRONT*d,lit(c,speckle)) for u,c in
                        zip(rows,['CC5052','FFD2B0','FFD8A8','FF7059','CB3354'])])
    for j in range(24):
        for rows in (front,back):
            for k in range(4):
                p.face([rows[j][k],rows[j+1][k],rows[j+1][k+1],rows[j][k+1]],True,FRONT if rows is front else -FRONT)
        for k in (0,4):
            p.face([front[j][k],front[j+1][k],back[j+1][k],back[j][k]],True)
    for j in [0,-1]:
        p.face(front[j]+list(reversed(back[j])))
    for i in range(15):
        a=pi*(.181+.654*i/15)
        point=g+V((-sin(a),cos(a),.062))*r*(.609+.13*sin(i*4.9))
        speck(p,point+FRONT*.0047,.0006,'FFECD3')

def enamel(p,k):
    # Curved badge and fluted foot. Local +Z is the street side of the glass.
    mid=O+UP*.069
    def disk(y,z,r):
        x=sqrt(max(.0,r*r-y*y))
        return mid+V((y,z,x+.0013))
    for y,r,w,c in [(-.011,.066,.0013,GOLD),(.003,.066,.0009,IVORY),(.149,.082,.0012,GOLD)]:
        hoop(p,O+UP*y,r,w,c,42,1.,False)
    c=mid+FRONT*.076
    for r,z1,z2,dye in [(.0324,-.009,.0,'B67535'),(.0317,-.003,.0014,GOLD),(.0296,.0013,.0023,DARK[k])]:
        p.tube(c+FRONT*z1,c+FRONT*z2,r,r,dye,40)
    hoop(p,c+FRONT*.00255,.0269,.00075,GOLD,32)
    # A petal, two buds, or a citrus rosette for each enamel seal.
    if k==0:
        for j in range(8):
            theta=tau*j/8
            d=V((cos(theta),sin(theta),0))
            p.tube(c+FRONT*.003+d*.004,c+FRONT*.003+d*.018,.0015,.0056,'FFD268',9)
        speck(p,c+FRONT*.0033,.0038,IVORY)
    elif k==1:
        for theta in (1.05,2.472):
            mint(p,c-SIDE*.0014-UP*.014+FRONT*.003,theta,.034,.009,'C5E669')
        speck(p,c+UP*.011-SIDE*.013+FRONT*.003,.003,'FFE970')
    else:
        flower(p,c+FRONT*.004,.021,'FFCEC4')
    for j in [-1,1]:
        for i in range(3):
            pt=disk(j*(.039+i*.006),-.004*(i-1),.0735)
            p.bulb(pt,(.0013,.0025,.0014),GOLD,6,4)

def botanicals(p,k):
    # Fruit at left. The straw and leaves are clear of the edge of the press.
    g=O+V((-.071,.168,.019))
    mint(p,g+V((-.002,.003,-.003)),.892,.059,.014,'61AD39')
    mint(p,g+V((-.006,.004,-.004)),1.865,.052,.013,'298653')
    if k==2:
        peach(p,g+V((.005,.014,0)),.047)
        flower(p,g+V((-.004,.015,.011)),.019,'FFABC1')
        flower(p,g+V((.014,-.003,.01)),.012,'FFF4DF')
    else:
        citrus(p,g,.037 if k==0 else .039,k)
        if k==0:
            flower(p,g+V((.025,.021,.007)),.013,'FFF1C2')
            flower(p,g+V((.012,.033,.006)),.009,'FFFDF1')
        else:
            mint(p,g+V((-.014,.019,.009)),.245,.056,.013,'6DB445')
            mint(p,g+V((-.014,.02,.009)),.966,.044,.011,'87BF48')
    for j in range(5):
        t=j*2.399+.891
        droplet=O+V((.052*cos(t),.151+.0036*sin(t),.049*sin(t)))
        dye=[MEAT[k],EDGE[k]][j%2]
        p.bulb(droplet,(.008,.0065,.008),dye,7,4,.209,j)

def waterline(liquid):
    # Extra loops at the top let pressure waves displace the surface in game.
    rings=[]
    for y,r in [(0.,.0609),(.033,.0648),(.075,.0696),(.121,.0747),(.143,.0773),(.146,.0776),
                (.145,.073),(.145,.065),(.145,.056),(.145,.047),(.145,.038),(.145,.029),(.145,.02),(.145,.011),(.145,.004)]:
        rings.append([liquid.point(O+V((r*sin(tau*j/48),y,r*cos(tau*j/48))),'FCDCA2') for j in range(48)])
    for a,b in zip(rings,rings[1:]):
        for j in range(48):
            liquid.face([a[j-1],a[j],b[j],b[j-1]],True)
    liquid.face(rings[-1],False,UP)
    liquid.face(rings[0],False,-UP)

def ice_and_foam():
    # Floes, trapped air and hand-piped foam are independent of the glass.
    ice=Part('Crystal','glazing',.004)
    foam=Part('Froth')
    rng=random.Random(337)
    for j in range(5):
        t=j*tau/5+.32
        c=O+V((.046*cos(t),.145,.047*sin(t)))
        d=.029+.006*cos(3*t)
        ice.box(c,(d,d*.92,d*1.22),'D1F6FA',rotation(UP,j*139)@rotation(FRONT,j*10-13)@rotation(SIDE,14+j*2))
    for i in range(54):
        a=i*2.399
        c=O+V((sin(a),0,cos(a)))*rng.uniform(.058,.074)
        c.y+=.145+rng.uniform(-.00054,.00139)
        r=rng.uniform(.0019,.00514)
        foam.bulb(c,(r,r*.733,r),lit('FFF1C7',rng.uniform(.81,1.13)),6,4,.11,i)
    for i in range(34):
        t=i*tau/34
        c=O+V((sin(t)*.071,.1449,cos(t)*.071))
        foam.bulb(c,(.007,.0028,.007),'FFEDC1',7,4)
    return ice,foam

def serving(p,juice,stalk):
    plate(p)
    straw(stalk)
    waterline(juice)
    extras=list(ice_and_foam())
    for i,key in enumerate(NAMES):
        badge=Part('Porcelain'+str(i),'brass')
        topping=Part('Blossom'+str(i))
        enamel(badge,i)
        botanicals(topping,i)
        extras.extend([badge,topping])
    # A separate fruit under the ram. Its deformation tracks the real hinge.
    half=Part('Half')
    for low,h,a,b,tone in [(1.454,.006,.122,.122,'FFE7A5'),(1.46,.015,.122,.116,'FFDE9D')]:
        half.tube((-.11,low,.089),(-.11,low+h,.089),a,b,tone,34)
    half.bulb((-.11,1.458,.089),(.111,.058,.111),'FFEBB3',28,10)
    return extras+[half]
