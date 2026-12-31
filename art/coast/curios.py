"""Eighteen hand-built table miniatures. Metres, +Z toward the view.
The workshop view uses the same scene and pivot as the street-level room.
Blender --background --factory-startup -P art/coast/curios.py.
"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fitout import (SOURCE,bpy,INVENTORY,export,V,SIDE,UP,FRONT,Part,random,rotation,lit,
                  cos,sin,pi,tau,json,INK,BIRCH,BRASS,OAK,PINE,PINEWOOD,DEW,
                  TEA,POND,BONE,PAPER,CLAY,COLUMN,CYPRESS,DARK,MIST,BRONZE,
                  LIME,LACQUER,STONE,HONEY,LAKE,SLATE,PORCELAIN,PEACH,RUSSET,OCHRE,
                  FIR,CERAMIC,LAMP,WHEAT,framed,page,pot)
from market import curvetube,hoop,lozenge
from math import sqrt
JADE='5DA79C'
SAIL='FFEBC3'
DENIM='34587B'
NAVY='203C57'
GOLD='EAB654'
BRICK='CA4B37'
RED='CA323B'
ROSE='C5576C'
SWEET='FC9E97'
VIOLET='9463BD'
PLUM='684261'
LEAF='678D45'
EDGE='2B614E'
LEMON='EDD26C'
BREAD='DF9242'
CRUST='A34925'
STEEL='375158'
MIRROR='BCD5D3'
CREAM='FFEECE'
GLASS='719EB8'
EMBER='F6763C'
SWATCH=[DENIM,JADE,PEACH,LEMON,ROSE,BRICK,SWEET,LEAF,SAIL,VIOLET]
def disc(p,c,r,t,color,axis=UP,n=28):
    c=V(c);p.tube(c-axis*t*.5,c+axis*t*.5,r,r,color,n)

def turn(p,c,profile,axis=UP,k=1.,n=28):
    c=V(c)
    for (y,r,col),(v,s,_) in zip(profile,profile[1:]):
        p.tube(c+axis*y*k,c+axis*v*k,r*k,s*k,col,n)

def bead(p,c,r,col,n=10):
    p.bulb(c,(r,r,r),col,n,max(4,n//2))

def badge(p,at,r,face,ink):
    c=V(at)
    disc(p,c,r,.014,GOLD,FRONT,20)
    disc(p,c+FRONT*.009,r*.849,.009,face,FRONT,20)
    lozenge(p,c+FRONT*.014,r*.44,r*.679,ink)
    lozenge(p,c+FRONT*.024,r*.64,r*.277,ink)

def hull(p):
    # Thirteen curled ribs. Strakes link each station to the next.
    def rib(u,t):
        return V((.425*u,.095+.077*abs(u)**2.4+.168*abs(t)**1.68,
                  t*.145*(1.-.91*abs(u)**2.21)))
    shades=[FIR,POND,BONE,BRICK,GOLD,TEA]
    for j in range(16):
        u=j/8-1
        a=rib(u,1);b=rib(u+.125,1)
        for s in [-1,1]:
            for i in range(6):
                ring=[rib(u+du*.125,s*(i+dt)/6.) for du,dt in [(0,0),(1,0),(1,1),(0,1)]]
                p.face([p.point(v,shades[i]) for v in ring],outward=V((0,-.14,s)))
            p.beam(rib(u,s)+UP*.018,rib(u+.125,s)+UP*.018,.016,OAK)
            if j%2==1:
                p.tube(rib(u,s),rib(u,s)+UP*.061,.005,.006,BRASS,6)
        p.face([p.point(rib(u+dx,s),BIRCH) for dx,s in [(0,-1),(.125,-1),(.125,1),(0,1)]],outward=UP)
    for t in [-1,1]:
        curvetube(p,[rib(j/8-1,t)+UP*.061 for j in range(17)],.004,BRASS,6)
    for i in range(7):
        u=(i-3)*.224
        a=rib(u,.81)+FRONT*.008
        disc(p,a,.022,.023,BRONZE,FRONT,12)
        disc(p,a+FRONT*.012,.014,.009,INK,FRONT,12)
    p.box((0,.041,0),(.628,.074,.267),LACQUER)
    p.box((0,.074,0),(.64,.014,.281),GOLD)
    for s in [-1,1]:
        p.box((s*.232,.117,0),(.057,.106,.069),BRASS)
    for x,y,w,h,side in [(-.091,.351,.267,.431,1),(.191,.389,.143,.284,1),(-.091,.373,.204,.329,-1)]:
        # Sewn cloth billows between four battens.
        if side>0:
            p.tube((x,.242,0),(x,y+h+.052,0),.017,.008,TEA,10)
            bead(p,(x,y+h+.052,0),.017,GOLD)
            p.prism([(x,y+h+.048,0),(x-.165,y+h+.039,-.011),(x,y+h-.018,0)],(0,0,.007),BRICK)
        def f(u,v):
            return V((x+side*(.011+u*w*(1.-v*(.49 if side>0 else .936))),y+h*v+.018*u*u,
                      .018+.068*sin(pi*u)*(.73+.27*sin(v*pi))))
        for i in range(6):
            for j in range(8):
                col=(DENIM if side<0 else BRICK) if j in [1,6] else SAIL
                p.face([p.point(f((i+du)/6,(j+dv)/8),col) for du,dv in [(0,0),(1,0),(1,1),(0,1)]],outward=FRONT)
        for j in [0,.5,1]:
            curvetube(p,[f(i/7,j)+FRONT*.002 for i in range(8)],.004,BIRCH,5)
    badge(p,(.023,.558,.088),.053,FIR,GOLD)
    for a,b in [((-.097,.8,0),(-.427,.372,0)),((.195,.681,0),(.418,.39,0)),((-.091,.8,0),(.191,.683,0))]:
        p.tube(a,b,.003,.004,DARK,5)

def bloom(p,c,r,col,stem=0):
    a=V(c)
    if stem:p.tube(a-UP*stem,a,.008,.006,LEAF,6)
    for j in range(7):
        t=tau*j/7
        u=a+V((cos(t),sin(t),0))*r*.58
        p.bulb(u,(.417*r,.41*r,.241*r),lit(col,.87+.22*abs(sin(t*1.6))),8,4)
    bead(p,a+FRONT*r*.18,r*.32,GOLD)

def flowers(p,orchid=False):
    turn(p,(0,0,0),[(0,.118,COLUMN),(.046,.118,GOLD),(.061,.109,JADE),(.208,.192,CERAMIC),
        (.258,.193,JADE),(.321,.108,FIR),(.358,.112,GOLD),(.371,.127,INK)],n=28)
    badge(p,(0,.211,.186),.072,BONE,ROSE if orchid else VIOLET)
    for j in range(8):
        a=tau*j/8
        b=V((.092*cos(a),.364,.09*sin(a)))
        c=V((.194*cos(a),.536+sin(5*j)*.04,.199*sin(a)))
        end=V((.37*cos(a),.411+sin(5*j)*.04,.303*sin(a)))
        u=V((-sin(a),0,cos(a)))*.074
        p.face([p.point(q,LEAF if j%2 else EDGE) for q in (b,c-u,end,c+u)])
        p.tube(b,c,.005,.004,LEAF,5)
        p.tube(c,end,.005,.003,LEAF,5)
    for i in range(5):
        x=(i-2)*.138
        b=V((x*.104,.345,0))
        c=V((x*.72,.652-.023*abs(i-2),-.049*sin(i)))
        d=V((x,.865-.117*abs(i-2),.03*sin(i)))
        curvetube(p,[b,c,d],.008,EDGE)
        if orchid:
            bloom(p,d,.104,'D56699' if i%2 else 'EFE5D8')
            bloom(p,c,.073,ROSE)
        else:
            for j in range(13):
                t=j*2.399
                bloom(p,d+V((cos(t)*(.077-j*.003),.012*j-.106,sin(t)*.055)),.037,'B482DD' if j%3 else VIOLET)

def tea(p):
    # Side-handled celadon teapot, bamboo arch, fitted lid, double-walled
    # handle and twin cups. The glaze changes along the throwing profile.
    v=V((-.057,0,-.056))
    profile=[(0,.19,FIR),(.043,.192,GOLD),(.055,.189,EDGE),(.133,.275,CERAMIC),
        (.227,.334,JADE),(.313,.339,JADE),(.417,.28,POND),(.453,.229,GOLD),
        (.482,.221,FIR),(.491,.245,JADE),(.526,.182,CERAMIC),(.553,.073,GOLD),
        (.574,.042,TEA),(.626,.059,LACQUER),(.649,.047,BIRCH),(.658,.021,INK)]
    turn(p,v,profile,n=40)
    for y,r in [(.136,.281),(.413,.286),(.476,.23),(.539,.14)]:
        hoop(p,v+UP*y,r,.006,GOLD,32,vertical=False)
    for j in range(12):
        a=j*tau/12
        c=v+V((.336*cos(a),.286,.336*sin(a)))
        m=rotation(UP,90-j*30)
        p.box(c,(.086,.086,.012),PORCELAIN,m@rotation(FRONT,45))
        p.box(c+m@FRONT*.009,(.053,.053,.014),FIR,m@rotation(FRONT,45))
    for t in [-1,1]:
        c=v+SIDE*.211*t+UP*.473
        p.bulb(c,(.035,.071,.049),TEA,12,6)
    arc=[v+V((cos(i*pi/20)*.221,.517+sin(i*pi/20)*.327,0)) for i in range(21)]
    for j,(u,w) in enumerate(zip(arc,arc[1:])):
        p.tube(u,w,.026,.028,LACQUER if j<4 or j>15 else BIRCH,10)
        if 3<j<16:p.tube(u,u.lerp(w,.248),.03,.03,WHEAT,10)
    point=v+V((.293,.231,0))
    for x,y,r,s in [(.407,.327,.087,.067),(.429,.426,.067,.046),(.522,.528,.046,.061)]:
        b=v+V((x,y,0))
        p.tube(point,b,r,s,JADE,16)
        point=b
    up=V((.68,.74,0))
    disc(p,point,.066,.025,GOLD,up)
    disc(p,point+up*.013,.048,.008,INK,up)
    for i in [-1,1]:
        c=V((i*.242,0,.262))
        disc(p,c+UP*.018,.15,.021,PORCELAIN)
        turn(p,c,[(.028,.064,FIR),(.059,.06,DEW),(.117,.114,CREAM),(.172,.134,GOLD),(.179,.135,OAK)],n=24)
        disc(p,c+UP*.178,.123,.008,'AB5422',n=24)
        hoop(p,c+UP*.181,.112,.003,PEACH,24,vertical=False)

def coffee(p):
    disc(p,(0,.021,0),.433,.042,ROSE)
    disc(p,(0,.042,0),.415,.019,PORCELAIN)
    hoop(p,(0,.057,0),.37,.013,GOLD,32,vertical=False)
    v=V((-.059,0,0))
    turn(p,v,[(.05,.139,ROSE),(.108,.183,CREAM),(.143,.232,SWEET),
        (.252,.304,ROSE),(.426,.337,GOLD),(.45,.343,ROSE)],n=40)
    hoop(p,v+V((.342,.304,0)),.116,.034,GOLD,22)
    disc(p,v+UP*.453,.317,.012,'81442D',n=36)
    hoop(p,v+UP*.459,.282,.013,'E2A775',36,vertical=False)
    for i in range(5):
        for s in [-1,1]:
            p.bulb(v+V((s*(.084-i*.012),.469,i*.062-.094)),(.092-i*.012,.01,.044),CREAM,14,5)
    disc(p,v+UP*.47-FRONT*.176,.049,.013,CREAM)
    curvetube(p,[v+V((-.011,.484,-.221)),v+V((0,.48,.178))],.007,CREAM)
    bloom(p,v+V((0,.269,.321)),.122,SWEET)
    for i in [-1,1]:
        bloom(p,v+V((.171*i,.295,.269)),.055,BONE)

def grinder(p):
    p.box((0,.217,0),(.526,.396,.503),OAK)
    for y in [.047,.424]:
        p.box((0,y,0),(.596,.057,.556),LACQUER)
        p.box((0,y+.034,0),(.588,.017,.55),GOLD)
    p.box((0,.231,.263),(.438,.227,.044),BIRCH)
    disc(p,(0,.224,.306),.044,.082,BRASS,FRONT)
    p.bulb((0,.223,.344),(.073,.054,.033),LACQUER,12,6)
    for i in [-1,1]:
        for j in [-1,1]:
            bead(p,(i*.185,.23+j*.078,.291),.014,BRASS)
    turn(p,(0,0,0),[(.461,.168,GOLD),(.521,.142,BRONZE),(.559,.148,FIR),
         (.69,.229,CERAMIC),(.721,.255,GOLD),(.755,.253,BRONZE),(.826,.074,GOLD),(.886,.024,TEA)])
    p.beam((0,.872,0),(.347,.889,0),.034,BRASS)
    p.tube((.347,.863,0),(.347,.979,0),.019,.017,BRONZE)
    p.bulb((.347,.971,0),(.052,.084,.052),TEA,12,7)
    for j in range(11):
        x=.132*cos(j*2.47); z=.118*sin(j*2.47)
        q=V((x,.78+sin(j)*.015,z))
        p.bulb(q,(.042,.027,.031),DARK,10,4)
        p.tube(q+V((-.028,.026,0)),q+V((.028,.026,0)),.003,.003,OAK,4)

def tailor(p):
    turn(p,(0,0,0),[(0,.232,TEA),(.044,.249,GOLD),(.055,.185,BRONZE),(.076,.044,OAK),
        (.845,.023,TEA),(.903,.068,GOLD),(.944,.039,COLUMN)])
    turn(p,(0,0,0),[(.217,.323,FIR),(.234,.331,CREAM),(.264,.33,POND),
        (.539,.151,JADE),(.56,.144,PEACH),(.598,.147,DENIM),(.722,.194,CERAMIC),
        (.783,.159,MIST),(.832,.069,GOLD)],n=16)
    for i in range(16):
        d=V((cos(tau*i/16),0,sin(tau*i/16)))
        p.beam(d*.319+UP*.265,d*.158+UP*.539,.014,CERAMIC)
        bead(p,d*.286+UP*.337,.023,SAIL)
    for s in [-1,1]:
        a=V((s*.18,.754,0));b=V((s*.282,.636,0))
        p.tube(a,b,.078,.088,POND,12)
        p.tube(b,b-UP*.032,.093,.095,PORCELAIN,12)
        p.beam((s*.115,.817,.049),(0,.659,.196),.026,BONE)
        p.bulb((s*.057,.59,.177),(.054,.043,.023),GOLD,10,5)
    bead(p,(0,.59,.194),.03,RED)

def arcade(p):
    # Compact tabletop coin-op. The star design belongs to this scene.
    p.box((0,.163,.018),(.571,.318,.46),NAVY)
    p.box((0,.227,.229),(.535,.234,.046),DENIM)
    for u in [-.079,.079]:
        p.box((u,.218,.259),(.118,.124,.023),INK)
        p.box((u,.231,.275),(.029,.081,.012),GOLD)
    p.box((0,.39,.16),(.551,.17,.317),JADE)
    p.box((0,.49,.193),(.597,.068,.306),MIRROR,rotation(SIDE,7))
    p.tube((-.132,.498,.23),(-.132,.597,.196),.022,.022,NAVY,10)
    bead(p,(-.132,.617,.19),.052,BRICK)
    for i in range(2):
        disc(p,(.079+i*.103,.533,.198-.054*i),.051,.039,[GOLD,RED][i],n=14)
    p.box((0,.657,-.077),(.581,.528,.316),NAVY)
    p.box((0,.683,.079),(.503,.311,.032),STEEL,rotation(SIDE,-5))
    p.box((0,.686,.103),(.464,.284,.026),INK,rotation(SIDE,-5))
    for j,row in enumerate(['100010001','010111010','111111111','011111110','001101100','010000010']):
        for i,c in enumerate(row):
            if c=='1':
                p.box(((i-4)*.041,.786-.039*j,.141),(.038,.035,.011),[GOLD,PEACH,SWEET,JADE,DEW,PAPER][j])
    p.box((0,.91,-.028),(.622,.121,.416),POND)
    p.box((0,.91,.183),(.552,.086,.022),BRICK)
    for j in range(5):lozenge(p,((j-2)*.101,.91,.197),.032,.036,GOLD)
    for s in [-1,1]:
        p.box((s*.291,.658,-.035),(.042,.505,.331),BRICK)
        p.box((s*.289,.293,.021),(.05,.415,.443),GOLD)
        disc(p,(s*.317,.511,-.026),.123,.017,BONE,SIDE,18)
        disc(p,(s*.33,.511,-.026),.08,.024,JADE,SIDE,18)

def pastries(p):
    # Twill reed basket and braided handle.
    turn(p,(0,0,0),[(0,.264,TEA),(.066,.292,OAK),(.281,.388,OCHRE),(.31,.381,TEA)])
    for j in range(31):
        t=tau*j/31;u=V((cos(t),0,sin(t)))
        p.beam(u*.263,u*.381+UP*.283,.02,BIRCH)
    for j in range(7):
        hoop(p,(0,.047+j*.041,0),.298+j*.017,.014,WHEAT if j%2 else BIRCH,32,vertical=False)
    hoop(p,(0,.299,0),.388,.025,TEA,32,vertical=False)
    for s in [-1,1]:
        curvetube(p,[(.37*cos(i*pi/24),.287+.54*sin(i*pi/24),s*.014) for i in range(25)],.019,OAK)
    for i in range(5):
        a=i*2.399
        c=V((.184*cos(a),.329+i*.052,.186*sin(a)))
        p.bulb(c,(.172,.112,.136),lit(BREAD,1.+.147*sin(a*3)),16,9)
        for j in [-1,0,1]:
            p.box(c+V((.086*j,.081-.015*abs(j),.035)),(.027,.035,.09),WHEAT,rotation(FRONT,-27))
    for i in [-1,1]:
        p.bulb((i*.088,.554,-.183),(.091,.224,.088),BREAD,14,8)
        for j in range(4):
            p.box((i*.088,.509+j*.052,-.103),(.096,.018,.018),WHEAT,rotation(FRONT,23))
    badge(p,(0,.193,.359),.09,FIR,WHEAT)

def books(p,art):
    for i in range(3):
        angle=[-7,6,-4][i]
        t=rotation(UP,angle)
        c=V((0,.062+.116*i,0))
        p.box(c,(.597,.093,.457),WHEAT,t)
        for s in [-1,1]:
            p.box(c+UP*.049*s,(.634,.018,.481),[DENIM,OAK,FIR][i],t)
            p.box(c+FRONT*.156*s+SIDE*.304,(.019,.112,.037),GOLD,t)
        p.box(c+SIDE*.308,(.029,.107,.455),[DENIM,OAK,FIR][i],t)
    for s in [-1,1]:
        a=s*13
        c=V((s*.181,.415,-.007))
        p.box(c,(.391,.063,.488),PAPER,rotation(FRONT,a))
        for j in range(7):
            p.box(c+V((s*.025,.042,(j-3)*.047)),(.253-.016*(j%3),.006,.009),TEA,rotation(FRONT,a))
    p.box((.043,.465,.149),(.061,.018,.476),BRICK,rotation(FRONT,14))
    turn(p,(-.224,.454,-.127),[(0,.088,GOLD),(.014,.088,INK),(.106,.078,FIR),(.147,.039,GOLD),(.17,.046,INK)],n=12)
    p.tube((-.232,.582,-.127),(.04,.967,-.127),.009,.004,OAK,8)
    for i in range(14):
        c=V((-.182+i*.016,.649+i*.022,-.126))
        v=sin(i*pi/14)*.091
        p.beam(c,c+V((v,v*.21,0)),.018,JADE)
        p.beam(c,c+V((-.007,v*.945,.0)),.019,PORCELAIN)
    framed(p,art,.167,.703,-.205,.256,.312,3)
    p.beam((.168,.445,-.236),(.168,.694,-.232),.044,TEA)

def sports(p):
    # Two laminated wooden racquets and a pair of flocked rubber balls.
    for s in [-1,1]:
        m=rotation(FRONT,-32*s)
        c=V((s*.214,.67,s*.064))
        def f(x,y,z=0):return c+m@V((x,y,z))
        for h,k in [(0.,DENIM if s<0 else BRICK),(.017,GOLD)]:
            curvetube(p,[f(.174*cos(i*pi/18),.242*sin(i*pi/18),h) for i in range(37)],.017 if h==0 else .007,k)
        for i in range(-5,6):
            t=i*.1667;u=sqrt(1.-t*t)
            p.tube(f(.17*t,-.235*u),f(.17*t,.235*u),.003,.003,BONE,5)
            p.tube(f(-.17*u,.235*t),f(.17*u,.235*t),.003,.003,BONE,5)
        for q in [-1,1]:p.beam(f(.072*q,-.228),f(0,-.42),.026,BIRCH)
        p.tube(f(0,-.391),f(0,-.702),.031,.037,TEA,12)
        for j in range(8):disc(p,f(0,-.41-j*.039),.038,.01,WHEAT,m@UP,12)
    disc(p,(0,.045,0),.33,.086,FIR)
    disc(p,(0,.087,0),.318,.019,GOLD)
    p.tube((0,.091,0),(0,.337,0),.018,.016,BRASS)
    for s in [-1,1]:
        a=V((s*.216,.141,.213))
        bead(p,a,.137,'B4BE32',16)
        hoop(p,a,.136,.008,BONE,22)


def camera(p):
    # A folding bellows camera. Cover the lens with a raised sun hood.
    p.box((0,.33,-.093),(.735,.562,.269),TEA)
    p.box((0,.328,-.114),(.691,.477,.307),FIR)
    for s in [-1,1]:
        p.box((s*.337,.328,-.091),(.068,.522,.306),BIRCH)
        for y in [.075,.592]:
            p.box((s*.325,y,-.088),(.111,.098,.317),BRASS)
            bead(p,(s*.323,y,.072),.019,TEA)
        p.box((0,.331+s*.233,-.058),(.667,.04,.255),GOLD)
    for j in range(10):
        w=.458-.015*j
        p.box((0,.328,.052+.0216*j),(w,w*.903,.029),INK if j%2 else '3E3031')
    p.box((0,.33,.251),(.385,.349,.056),OAK)
    for s in [-1,1]:
        for t in [-1,1]:disc(p,(s*.154,.33+.14*t,.284),.016,.018,BRASS,FRONT,10)
    turn(p,(0,.329,.277),[(0,.152,BRASS),(.041,.146,LACQUER),(.08,.124,BRASS),
        (.104,.127,INK),(.119,.139,GOLD),(.128,.123,NAVY)],FRONT,n=32)
    disc(p,(0,.329,.41),.107,.012,INK,FRONT)
    disc(p,(0,.329,.419),.073,.011,DENIM,FRONT)
    disc(p,(-.031,.354,.427),.027,.009,DEW,FRONT,12)
    p.box((-.203,.671,-.119),(.147,.139,.211),COLUMN)
    p.box((-.203,.672,.011),(.122,.084,.074),NAVY)
    p.box((-.203,.672,.051),(.087,.051,.017),MIRROR)
    disc(p,(.21,.629,-.118),.081,.059,GOLD)
    disc(p,(.21,.671,-.118),.042,.048,BRICK)
    p.box((0,.043,-.015),(.704,.081,.549),DARK)
    for s in [-1,1]:disc(p,(s*.367,.109,.174),.054,.063,GOLD,SIDE,18)

def horn(p):
    # Walnut player, black disc, spindle, pickup, crank and scalloped horn.
    p.box((0,.162,0),(.581,.269,.48),TEA)
    for y in [.033,.297]:
        p.box((0,y,0),(.631,.066,.522),COLUMN)
        p.box((0,y+.013,0),(.634,.018,.528),GOLD)
    for i in [-1,1]:p.tube((.257*i,.048,.223),(.257*i,.275,.223),.039,.029,BRASS,10)
    badge(p,(0,.156,.237),.096,FIR,GOLD)
    g=V((-.057,.354,.047))
    disc(p,g,.236,.048,BRASS,n=40)
    disc(p,g+UP*.026,.229,.018,INK,n=48)
    for r in [.115,.161,.206]:hoop(p,g+UP*.036,r,.003,NAVY,32,vertical=False)
    disc(p,g+UP*.04,.079,.014,ROSE);disc(p,g+UP*.051,.021,.025,GOLD)
    curvetube(p,[(.256,.33,-.127),(.243,.505,-.128),(.144,.515,.152),(.113,.423,.144)],.017,BRASS)
    disc(p,(.115,.429,.151),.031,.061,FIR)
    curvetube(p,[(.208,.235,-.208),(.217,.534,-.243),(.181,.66,-.209),(.094,.712,-.177)],.041,BRASS)
    axis=V((-.461,.427,.772)).normalized()
    f=axis.cross(UP).normalized()
    g=axis.cross(f)
    c=V((.094,.711,-.177))
    profile=[(0,.041),(.115,.065),(.224,.155),(.274,.243),(.31,.31)]
    for i in range(36):
        def point(j,a):
            y,r=profile[a]
            phi=tau*j/36.
            return c+axis*y+(cos(phi)*f+sin(phi)*g)*r*(1+.041*cos(12*phi))
        for q in range(4):
            p.face([p.point(point(i+j,q+k),lit(BRASS if i%3 else BIRCH,.54+q*.162)) for j,k in [(0,0),(1,0),(1,1),(0,1)]])
        p.beam(point(i,4),point(i+1,4),.024,GOLD)
    p.tube((.271,.197,0),(.399,.197,0),.026,.026,BRASS,8)
    p.tube((.397,.191,0),(.397,.074,0),.019,.021,GOLD,8)
    p.tube((.38,.073,0),(.469,.073,0),.032,.034,FIR,8)

def sweets(p):
    turn(p,(0,0,0),[(0,.235,TEA),(.053,.184,GOLD),(.098,.062,JADE),(.174,.066,PORCELAIN),
        (.226,.391,GOLD),(.242,.397,CREAM)],n=36)
    disc(p,(0,.251,0),.389,.015,PORCELAIN)
    for j,r in enumerate([.28,.212,.134]):
        y=.262+j*.182
        turn(p,(0,y,0),[(0,r,BREAD),(.047,r,CREAM),(.084,r,BREAD),(.131,r,GOLD),
            (.143,r+.018,BONE),(.182,r+.019,CREAM)],n=32)
        disc(p,(0,y+.186,0),r,.019,'DF8B23')
        for i in range(14):
            a=i*tau/14
            v=V((cos(a),0,sin(a)))
            d=v*(r+.011)+UP*(y+.14)
            p.bulb(d,(.04,.069 if i%3 else .093,.04),CREAM,9,5)
            if i%2==0:bead(p,v*(r+.061)+UP*(y+.05),.043,ROSE)
    for i in range(3):
        v=V((.091*cos(i*2.094),.877,.083*sin(i*2.094)))
        p.bulb(v,(.063,.073,.063),BRICK,14,7)
        for j in range(4):
            t=j*pi*.5
            p.beam(v+UP*.084,v+UP*.048+V((.051*cos(t),0,.051*sin(t))),.019,LEAF)

def gem(p):
    # Marquetry stand and a faceted golden flower suspended in an armillary.
    turn(p,(0,0,0),[(0,.281,FIR),(.054,.31,GOLD),(.067,.268,TEA),(.142,.164,FIR),
        (.176,.143,BRONZE),(.207,.115,PORCELAIN)])
    for t in [0,63,118]:
        m=rotation(UP,t)
        c=UP*.544
        curvetube(p,[c+m@V((.366*cos(j*tau/36),.366*sin(j*tau/36),0)) for j in range(37)],.014,GOLD)
    for h in [.185,.906]:bead(p,(0,h,0),.045,BRASS)
    for i in range(10):
        a=i*tau/10
        u=V((cos(a),0,sin(a)))
        v=V((cos(a+.62832),0,sin(a+.62832)))
        r=UP*.557
        for sign in [-1,1]:
            col=[BREAD,PEACH,GOLD,'D47D24','CD571C'][(i*3+sign)%5]
            p.face([p.point(q,col) for q in [r+u*.222,r+v*.222,r+v*.131+UP*.187*sign,r+u*.131+UP*.187*sign]])
            p.face([p.point(q,lit(col,.78)) for q in [r+v*.131+UP*.187*sign,r+u*.131+UP*.187*sign,r+UP*.321*sign]])
    badge(p,(0,.557,.219),.084,PEACH,SAIL)
    for i in range(7):
        u=V((cos(i*tau/7),0,sin(i*tau/7)))
        p.bulb(UP*.118+u*.238,(.025,.047,.031),JADE,6,3,.124,i,.28,False)

def candy(p):
    # Clockwork sweet dispenser. Rib cage around the open globe keeps the
    # sugar drops individually legible without glass sorting artefacts.
    turn(p,(0,0,0),[(0,.291,FIR),(.051,.312,GOLD),(.068,.286,RED),(.283,.209,
        BRICK),(.332,.26,GOLD),(.351,.25,CREAM)],n=32)
    p.box((0,.174,.251),(.223,.202,.092),BRONZE)
    disc(p,(0,.21,.309),.064,.035,GOLD,FRONT)
    p.box((0,.214,.336),(.117,.027,.037),FIR,rotation(FRONT,16))
    p.box((0,.121,.303),(.14,.058,.04),INK)
    for a in range(9):
        f=V((cos(a*tau/9),0,sin(a*tau/9)))
        curvetube(p,[UP*(.593+.314*sin(t))+.318*f*cos(t) for t in [-.861+i*.137 for i in range(15)]],.007,BRASS)
    rr=random.Random(113)
    for j in range(5):
        y=.403+j*.084
        for i in range(10):
            r=.242 if j in [1,2,3] else .201
            a=i*tau/10+j*.32
            bead(p,(r*cos(a),y+rr.random()*.022,r*sin(a)),.071,rr.choice(SWATCH),11)
        for i in range(5):
            a=i*tau/5+j*.372
            bead(p,(.114*cos(a),y+.017,.114*sin(a)),.071,rr.choice(SWATCH))
    turn(p,(0,.817,0),[(0,.235,GOLD),(.041,.233,BRICK),(.113,.076,GOLD),(.162,.026,CREAM)])
    bead(p,(0,.971,0),.042,FIR)

def orchid(p): flowers(p,True)

def pizza(p):
    disc(p,(0,.043,0),.454,.086,BIRCH,n=48)
    disc(p,(0,.086,0),.443,.021,TEA,n=48)
    # A single slice held in the air by a brass spatula.
    for j in range(8):
        h=.119+.307*(j==2);a=(j-2.5)*pi*.25
        def point(r,u,y=0):return V((r*cos(a+u*pi*.25),h+y,r*sin(a+u*pi*.25)))
        rim=[point(.412,i/6) for i in range(7)]
        p.prism([point(.041,.5)]+rim,(0,.039,0),BREAD)
        p.prism([point(.043,.5,.041)]+[point(.386,i/6,.041) for i in range(7)],(0,.019,0),BRICK)
        p.prism([point(.061,.5,.063)]+[point(.365,i/6,.063) for i in range(7)],(0,.018,0),LEMON)
        curvetube(p,[q+UP*.057 for q in rim],.042,BREAD,10)
        for t,u in [(.183,.473),(.298,.32),(.297,.778)]:
            c=point(t,u,.088)
            disc(p,c,.047,.016,RED,n=12)
            for k in range(3):bead(p,c+V((.027*cos(k*2.09),.01,.027*sin(k*2.09))),.007,PEACH,6)
        for u in [.21,.74]:p.bulb(point(.233,u,.086),(.024,.011,.039),LEAF,8,4)
        if j==2:
            p.beam(point(.143,.5,-.026),point(.414,.5,-.026),.047,MIRROR)
            p.tube((.388,.086,0),(.388,.401,0),.021,.019,BRASS,10)
            for i in range(6):
                q=point(.071+.052*i,.047,.059)
                p.tube(q,q-UP*(.103+i*.025),.011,.007,CREAM,6)
    for i in [-1,1]:
        p.bulb((-.232,.257,i*.156),(.09,.073,.086),BRICK,12,7)
        bead(p,(-.232,.336,i*.156),.028,LEAF)

def loom(p):
    # A miniature frame loom with individual warp and weft strands.
    for s in [-1,1]:
        p.box((s*.311,.459,0),(.058,.913,.063),OAK)
        p.box((s*.311,.04,0),(.087,.078,.453),TEA)
        p.beam((s*.311,.087,-.188),(s*.311,.283,0),.038,BIRCH)
        p.beam((s*.311,.085,.186),(s*.311,.282,0),.038,BIRCH)
        for y in [.224,.835]:disc(p,(s*.37,y,0),.07,.078,BRASS,SIDE,12)
    for y in [.221,.84]:
        disc(p,(0,y,0),.044,.766,BIRCH,SIDE,14)
    for j in range(23):
        a=V(((j-11)*.023,.218,.046))
        p.tube(a,a+UP*.641,.006,.006,BONE,6)
    for j in range(22):
        col=[POND,POND,JADE,FIR,CREAM,GOLD,PORCELAIN,BRICK,RUSSET,BRICK,GOLD][j%11]
        a=V((-.253,.219+.018*j,.054))
        p.tube(a,a+SIDE*.511,.011,.011,col,6)
        for k in range(-10,11,2):
            if (j+k)%3==0:bead(p,((k+.5)*.022,a.y,.061),.011,BONE,6)
    p.beam((-.31,.628,.076),(.331,.699,.094),.021,TEA)
    for i in range(4):
        u=(i-1.5)*.142
        turn(p,(u,.0,.179),[(0,.052,OAK),(.043,.044,SWATCH[i]),(.146,.048,GOLD),(.163,.053,TEA)],n=12)

MAKERS=[hull,coffee,flowers,tailor,grinder,arcade,pastries,books,sports,tea,camera,horn,sweets,gem,candy,orchid,pizza,loom]

def build():
    for n,make in enumerate(MAKERS,1):
        if not make: continue
        p=Part('Souvenir%02d'%n)
        art=Part('Illustrations%02d'%n)
        make(p,art) if make in (books,) else make(p)
        export('curio_%02d'%n,[p,art],(((n-1)%6-2.5)*1.37,-((n-1)//6)*1.2,0))
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'curios.blend'),compress=True)
    (SOURCE/'curios.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

if __name__=='__main__': build()
