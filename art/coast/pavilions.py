"""A light-filled rest pavilion and a neighbourhood apothecary.
Y up, metres. Fit against the authored PC, treatment appliance, counter
obstacles, clerk and stock triggers. Pewter uses a 1.25 horizontal module.
"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fitout import (SOURCE,bpy,INVENTORY,export,V,SIDE,UP,FRONT,Part,random,rotation,lit,
                  cos,sin,pi,tau,json,INK,BIRCH,BRASS,OAK,PINE,PINEWOOD,DEW,
                  TEA,POND,BONE,PAPER,CLAY,BEAM,COLUMN,CYPRESS,DARK,MIST,BRONZE,
                  LIME,LACQUER,STONE,HONEY,LAKE,SLATE,PORCELAIN,PEACH,RUSSET,OCHRE,
                  FIR,CERAMIC,LAMP,WHEAT,framed,page,pot,column,bracket,lantern_row,
                  sides,mat,flooring,display,pendant,window,cabinet,tray)
from curios import (GOLD,SAIL,ROSE,PLUM,NAVY,SWEET,BRICK,RED,STEEL,BREAD,EMBER,
                    LEAF,LEMON,VIOLET,JADE,CREAM,MIRROR,EDGE,disc,hoop,badge,
                    turn,bead,bloom,curvetube)
from study import drawer,spines,inkpot
from math import sqrt
RESIN='F1BC7E'
CORAL='CD5A49'
SILK='F4E8D5'
ROUGE='A73539'
SPRING='C7DC94'
WATER='74C9B6'

def finish(p,cloth,lum,x,y,z,r,angle=0.):
    # Inlaid disc and stylised four-leaf sprig.
    m=rotation(UP,angle)
    v=V((x,y,z))
    for i,(radius,dye,obj) in enumerate([(r,BRONZE,p),(.929*r,GOLD,p),(.863*r,'FFFFFF',cloth)]):
        disc(obj,v+m@FRONT*i*.019,radius,.027,dye,m@FRONT,36)
    for j in range(4):
        a=pi*.5*j
        axis=m@V((cos(a),sin(a),0))
        cross=m@V((-sin(a),cos(a),0))
        origin=v+m@FRONT*.063
        for side in [-1,1]:
            mid=origin+axis*r*.41+cross*r*.172*side
            lum.face([lum.point(q,BONE) for q in [origin+axis*.066*r,mid-axis*.072*r,mid+axis*.065*r,origin+axis*r*.758]])
    disc(p,v+m@FRONT*.063,r*.151,.019,GOLD,m@FRONT,18)

def chair(p,x,z,col,turn=0):
    m=rotation(UP,turn)
    c=V((x,0,z))
    def box(a,b,u,w,h,d,cp,tilt=0.):
        p.box(c+m@V((a,b,u)),(w,h,d),cp,m@rotation(SIDE,tilt))
    for s in [-1,1]:
        for t in [-1,1]:
            p.tube(c+m@V((s*.308,.04,t*.286)),c+m@V((s*.285,.382,t*.222)),.029,.024,BRONZE,8)
        box(s*.323,.447,0,.041,.277,.633,OAK)
        box(s*.323,.596,0,.074,.049,.653,BIRCH)
        box(s*.311,.749,-.267,.061,.511,.058,TEA,-13)
    box(0,.343,0,.67,.086,.617,COLUMN)
    box(0,.437,.011,.609,.123,.556,col)
    box(0,.719,-.267,.582,.456,.123,col,-13)
    box(0,.882,-.235,.567,.019,.018,SAIL,-13)
    for i in [-1,0,1]:box(i*.144,.713,-.197,.036,.036,.014,SAIL,-13)

def back(p,roof,x,z,height,gaps,clinic):
    a=-x
    y=1.167 if clinic else .905
    for l,r in gaps+[(x,x)]:
        if l>a:p.box(((l+a)*.5,height*.5,-z-.068),(l-a,height,.145),BONE)
        a=r
        if r-l<.001:continue
        p.box(((l+r)*.5,y*.5,-z-.065),(r-l,y,.13),SILK)
        p.box(((l+r)*.5,(height+2.977)*.5,-z-.058),(r-l,height-2.975,.117),SILK)
        window(p,l,r,y,2.979,-z+.032)
    for y,h,c in [(.118,.217,COLUMN),(.786,.044,BRASS),(1.05,.136,CYPRESS),(3.141,.147,COLUMN),(height-.191,.161,TEA)]:
        p.box((0,y,-z+.05),(x*2+.112,h,.136),c)
    count=round(x*2/.333)
    for j in range(count):
        shade=lit(CERAMIC if clinic else OAK,1+.14*sin(j*27.431))
        p.box((-x+x*(j+.5)*2/count,.563,-z+.021),(x*2/count-.014,.782,.049),shade)
    for l,r in gaps:
        for u in [l-.082,r+.082]:
            column(p,u,-z+.11,height-.158,r=.121)
            bracket(p,u,height-.571,-z+.059,.969)
    # A second band of interlocking stemwork above the wooden screens.
    for i in range(round(x*2.)):
        a=(i+.5)*2*x/round(x*2.)-x
        roof.box((a,height-.448,-z+.044),(.96,.328,.087),PINE)
        for u in [-.39,-.26,-.13,0,.13,.26,.39]:
            roof.box((a+u,height-.448,-z+.09),(.088,.088,.051),BRASS,rotation(FRONT,45))

def clinic():
    p,art,cloth,light,floor,roof=[Part(n) for n in ('Cabinetry','Illustrations','Brocade','Pendants','Boards','Rafters')]
    x,z,h=7.5,3.5,4.293
    flooring(floor,'gallery',x,z)
    back(p,roof,x,z,h,[(-6.941,-5.741),(-2.81,-1.091),(1.091,2.81),(6.55,7.313)],True)
    sides(p,roof,x,z,h)
    # Low lacquer counter with a mint fluted face. Leave the central
    # aperture wide enough for the nurse and the view of the six real slots.
    p.box((0,.31,-1.854),(6.903,.617,.362),BONE)
    p.box((0,.061,-1.856),(6.944,.12,.406),FIR)
    for i in range(69):
        col=[DEW,MIRROR,JADE][i%3]
        p.box(((i-34)*.099,.326,-1.648),(.072,.451,.054),col)
    light.box((0,.563,-1.619),(6.792,.024,.031),'FFECCA')
    p.box((0,.599,-1.872),(6.953,.058,.456),TEA)
    p.box((0,.637,-1.872),(6.986,.036,.485),SILK)
    for s in [-1,1]:
        p.box((s*3.348,.321,-2.279),(.252,.636,.603),FIR)
        p.box((s*3.348,.621,-2.26),(.288,.071,.699),SILK)
        pot(p,s*3,.655,-1.855,.165,CORAL)
    p.box((-1.491,.609,-2.333),(1.899,.079,.561),TEA)
    # Light band under the treatment console and a physical socket for it.
    for j in range(6):
        x0=-2.184+.271*j
        p.box((x0,.343,-1.601),(.193,.323,.043),FIR)
        light.box((x0,.342,-1.574),(.159,.275,.016),DEW)
    p.box((.816,.701,-1.874),(.382,.099,.208),TEA)
    p.box((.816,.839,-1.874),(.452,.277,.059),PINE,rotation(SIDE,-21))
    p.box((.816,.848,-1.84),(.405,.204,.022),DEW,rotation(SIDE,-21))
    for i in range(4):
        p.box((.692+.083*i,.852,-1.824),(.047,.048+.036*i,.029),CORAL if i>1 else PINE)
    finish(p,cloth,light,2.077,1.037,-1.833,.324)
    p.box((2.077,.776,-1.85),(.059,.231,.037),BRONZE)
    # A stepped canopy suspended above the appliance. It frames the clerk
    # without shrinking the interaction corridor.
    for s in [-1,1]:
        column(p,3.354*s,-2.39,2.234,.643,.102)
        bracket(p,s*3.354,2.867,-2.341,.958)
        p.tube((s*2.31,3.108,-1.919),(s*2.31,h-.15,-1.919),.015,.017,BRONZE,8)
        p.box((s*3.345,3.242,-2.557),(.14,.188,1.611),COLUMN)
    p.box((0,3.228,-2.438),(7.297,.183,1.77),OAK)
    p.box((0,3.319,-2.438),(7.465,.059,1.862),LACQUER)
    for i in range(37):
        p.box(((i-18)*.197,3.068,-2.411),(.071,.173,1.803),TEA)
    for j in [-1,1]:
        light.box((0,2.981,-2.303+j*.52),(6.835,.048,.059),LAMP)
        for y,w,tint in [(2.905,.115,CORAL),(2.752,.233,RUSSET),(2.622,.039,GOLD)]:
            p.box((j*2.607,y,-1.563),(2.028,w,.139),tint)
        for i in range(7):
            c=V((j*(1.769+i*.278),2.729,-1.476))
            p.box(c,(.097,.097,.021),BRASS,rotation(FRONT,45))
    display(p,cloth,light,0,2.462,-1.438,3.364,.691,.064)
    finish(p,cloth,light,0,3.42,-1.633,.4)
    # Amber bay of dispensary drawers, framed local field studies.
    cabinet(p,-4.5,-3.182,1.623,1.645,.504,4,6,OAK,labels=True)
    pot(p,-6.3,0,-3.079,.314,PINE)
    framed(p,art,-4.5,2.386,-3.383,1.261,1.1,11)
    framed(p,art,5.688,1.796,-3.379,1.287,1.557,6)
    # Reading terminal. The existing invisible Props/PC is still the
    # point of interaction, exactly in front of this physical keyboard.
    p.box((4.05,.568,-3.036),(.836,1.134,.779),PINE)
    p.box((4.05,.582,-2.664),(.761,1.045,.089),JADE)
    p.box((4.05,.964,-2.661),(.918,.087,.521),BEAM)
    p.box((4.05,1.388,-3.047),(.874,.804,.743),CREAM)
    p.box((4.05,1.422,-2.657),(.789,.614,.067),FIR)
    p.box((4.05,1.409,-2.616),(.713,.533,.034),LAKE)
    p.box((4.05,1.817,-3.037),(.881,.054,.793),CORAL)
    light.box((4.05,1.861,-2.718),(.541,.041,.125),DEW)
    for j in range(3):
        for i in range(8):
            p.box((4.05+(i-3.5)*.079,1.035,-2.634+j*.076),(.071,.05,.058),BIRCH if j==2 and i>5 else BONE)
    for j in range(3):
        p.box((4.05,.382+j*.067,-2.619),(.566,.027,.029),FIR)
    # Quiet reading corner with a glazed table and four chairs.
    for i in range(2):
        chair(p,4.05+i,-.3,JADE if i else CORAL)
        chair(p,6.95,.70+i,CORAL if i else JADE,-90)
    for s in [-1,1]:
        for t in [-1,1]:
            p.box((4.55+s*.844,.231,1.4+t*.844),(.137,.446,.137),TEA)
        p.box((4.55+s*.871,.422,1.4),(.134,.104,1.9),BIRCH)
        p.box((4.55,.422,1.4+s*.871),(1.9,.104,.134),BIRCH)
    p.box((4.55,.438,1.4),(1.643,.064,1.643),MIRROR)
    for j in range(3):
        u=4.624+.352*cos(1.89*j)
        v=1.428+.376*sin(1.89*j)
        p.box((u,.495,v),(.383,.044,.489),[PINE,TEA,OAK][j],rotation(UP,29*j))
        page(art,(u,.519,v),.323,.435,tile=3+j,ang=29*j,flat=True)
    # Terrazzo compass inlay, below the player's soles.
    for r,w,c in [(1.423,.04,BRASS),(1.297,.082,CORAL),(1.116,.017,FIR),(.619,.072,CERAMIC),(.538,.023,BRASS)]:
        floor.ring((0,.009,.9),r,w,.006,c,64,False)
    for i in range(24):
        t=tau*i/24
        d=V((cos(t),0,sin(t)))
        floor.box(d*.894+V((0,.012,.9)),(.133 if i%3 else .276,.01,.07),CORAL if i%3 else FIR,rotation(UP,-i*15.))
    for i in range(4):
        t=pi*i*.5
        floor.box((.231*cos(t),.015,.9+.231*sin(t)),(.197,.006,.197),CORAL,rotation(UP,45))
    for a in [-5.31,5.136]:
        for j in range(3):lantern_row(p,light,a+.61*cos(j*2.094),2.956+sin(j*2.06)*.25,.799+.59*sin(j*2.094),h-.266,.898)
    export('rest_pavilion',[p,art,cloth,light,floor,roof])

def supply(p,lamp,x,y,z,kind,tone,k=1.):
    # Label, stopper and turnover stripe are geometry, including on low
    # shelves where it would be tempting to use a sheet of flat rectangles.
    m=V((x,y,z)); c=[JADE,POND,CORAL,NAVY,LEMON,LEAF,VIOLET,OCHRE,ROUGE,WATER][tone%10]
    if kind==0:
        p.box(m+UP*.107*k,(.134*k,.213*k,.129*k),c)
        p.box(m+UP*.215*k,(.137*k,.026*k,.13*k),BRASS)
        p.box(m+V((0,.113,.067))*k,(.101*k,.092*k,.012*k),PORCELAIN)
        p.box(m+V((0,.116,.077))*k,(.044*k,.043*k,.016*k),c,rotation(FRONT,45))
    elif kind==1:
        turn(p,m,[(0,.074,FIR),(.017,.079,c),(.137,.078,c),(.179,.033,GOLD),
                  (.204,.031,OAK),(.226,.047,CREAM)],k=k,n=10)
        p.box(m+V((0,.091,.077))*k,(.096*k,.069*k,.019*k),BONE)
        p.box(m+V((0,.093,.088))*k,(.072*k,.019*k,.011*k),c)
    elif kind==2:
        p.tube(m,m+UP*.158*k,.082*k,.103*k,c,7)
        p.tube(m+UP*.158*k,m+UP*.2*k,.104*k,.091*k,BRASS,7)
        p.tube(m+UP*.2*k,m+UP*.23*k,.053*k,.036*k,TEA,7)
        p.box(m+V((0,.081,.091))*k,(.104*k,.079*k,.016*k),CREAM)
    else:
        p.bulb(m+UP*.097*k,(.089*k,.088*k,.091*k),c,8,4)
        p.beam(m+UP*.15*k,m+V((.046,.211,0))*k,.018*k,OAK)
        p.beam(m+UP*.164*k,m+V((-.061,.194,0))*k,.036*k,LEAF,.024*k)

def crates(p,light,x,z,row):
    rr=random.Random(358+row)
    p.box((x,1.013,z-.067),(1.643,2.047,.276),TEA)
    for t in [-1,1]:
        p.box((x+t*.804,.998,z),(.072,2.053,.462),COLUMN)
    cabinet(p,x,z,1.692,.438,.507,4,2,OAK)
    for j in range(5):
        y=.457+j*.366
        p.box((x,y,z+.006),(1.713,.056,.571),BIRCH)
        p.box((x,y+.028,z+.276),(1.707,.054,.035),PINE)
        light.box((x,y-.035,z+.184),(1.618,.027,.041),LAMP)
        if j==4:continue
        for i in range(8):
            u=x+(i-3.5)*.189
            t=rr.uniform(.803,1.228)
            supply(p,light,u,y+.029,z+.128,(j+row)%3,i//3+j*2+row*4,t)
            if i%3==1:p.box((u,y,z+.312),(.122,.059,.022),CREAM)
    for i in range(5):
        u=x+(i-2)*.312
        tint=(OAK,FIR,RUSSET)[(row+i)%3]
        p.box((u,2.101,z),(.262,.319,.362),tint)
        p.box((u,2.237,z),(.276,.074,.37),BRASS)
        p.box((u,2.084,z+.192),(.124,.099,.028),CREAM)
    p.box((x,2.349,z),(1.84,.124,.65),TEA)
    p.box((x,2.407,z),(1.919,.048,.697),BIRCH)
    p.box((x,2.384,z+.334),(1.864,.033,.038),PINE)

def island(p,cloth,light,x,z,row):
    # Original 1.76 m by 0.75 m stock island. The tall side shelves taper
    # slightly so a nearby customer remains visible over the top.
    p.box((x,.414,z),(.717,.802,1.721),OAK)
    for y in [.101,.443,.797]:
        p.box((x,y,z),(.763,.063,1.781),PINE)
        p.box((x,y+.027,z),(.794,.032,1.792),BIRCH)
    for j in [-1,1]:
        cloth.box((x,.446,z+j*.889),(.634,.566,.033),'FFFFFF')
        finish(p,cloth,light,x,.481,z+j*.917,.173,0 if j>0 else 180)
    for j in range(3):
        u=z+.539*(j-1)
        tray(p,x,.842,u,.721,.511)
        for m in range(3):
            for k in [-1,1]:
                supply(p,light,x+(m-1)*.214,.879,u+.108*k,3 if row else j,m//2+row*4+j,1.04)
        if row:
            for m in [-1,1]:supply(p,light,x+m*.101,1.01,u,3,4+j,1.)

def apothecary():
    p,art,cloth,light,floor,roof=[Part(n) for n in ('CabinetryStore','IllustrationsStore','BrocadeStore','PendantsStore','BoardsStore','RaftersStore')]
    x,z,h=5.5,3.,3.816
    flooring(floor,'store',x,z)
    back(p,roof,x,z,h,[(-4.759,-3.237),(-2.288,.587)],False)
    sides(p,roof,x,z,h,exit_x=-1.)
    # Counter staff, parcel event and the checkout line are still operated
    # by the game. The display glass leaves a full view of their faces.
    p.box((-3.75,.424,-.796),(3.106,.841,.602),TEA)
    p.box((-2.65,.411,-1.799),(.669,.81,2.272),TEA)
    p.box((-2.65,.862,-1.799),(.738,.107,2.276),BIRCH)
    for i in range(3):
        u=-3.75+.997*(i-1)
        cloth.box((u,.431,-.481),(.921,.616,.062),'FFFFFF')
        p.box((u,.436,-.446),(.856,.525,.02),BIRCH)
        cloth.box((u,.43,-.43),(.804,.469,.021),'FFFFFF')
        finish(p,cloth,light,u,.427,-.411,.171)
    for y,col,w,d in [(.069,COLUMN,.12,.713),(.784,BRASS,.062,.728),(.841,BIRCH,.082,.741),(.909,SILK,.046,.788)]:
        p.box((-3.75,y,-.809),(3.179,w,d),col)
    # Brass till with an outward-facing price display and a small scale.
    p.box((-4.783,.969,-.743),(.582,.078,.403),PINE)
    p.box((-4.783,1.129,-.764),(.517,.246,.283),JADE)
    p.box((-4.783,1.283,-.764),(.532,.065,.311),FIR)
    p.box((-4.783,1.407,-.761),(.408,.259,.069),LACQUER)
    p.box((-4.783,1.419,-.707),(.368,.196,.044),MIRROR)
    for i in range(3):
        u=-4.874+i*.098
        p.box((u,1.427,-.681),(.063,.114,.012),FIR)
        p.box((u,1.433,-.671),(.031,.078,.013),MIRROR)
    tray(p,-3.184,.937,-.764,.657,.348)
    for i in range(3):supply(p,light,-3.391+i*.22,.97,-.764,1,i+3)
    # Parcels with a pair of tied string loops.
    pot(p,-5.053,0,-2.584,.331,PINE)
    for y,k in [(.399,.766),(.982,.438)]:
        p.box((-4.972,y,-1.652),(k,k,k),OCHRE)
        p.box((-4.972,y+k*.427,-1.652),(k+.017,.061,k+.018),BIRCH)
        for u in [-1,1]:
            p.box((-4.972+u*k*.249,y,-1.652),(.034,k+.021,k+.04),WHEAT)
        p.box((-4.972,y,-1.652),(k+.049,k+.022,.039),PORCELAIN)
    framed(p,art,-2.711,1.937,-2.874,.699,1.057,8)
    display(p,cloth,light,-3.753,2.41,-1.147,2.84,.681,.14)
    for u in [-4.806,-2.678]:
        p.tube((u,3.081,-1.164),(u,h-.122,-1.164),.014,.014,BRONZE,8)
    for i in range(2):
        crates(p,light,1.8+i*2,-2.696,i)
        island(p,cloth,light,1.298+i*2.4,.4,i)
    for i in range(5):
        a=.991+i*.873
        t=lit(PINE,1.+.13*sin(i*5.31))
        p.box((a,2.682,-2.287),(.815,.457,.066),t)
        for k in [-1,1]:p.box((a+k*.346,2.691,-2.246),(.024,.399,.018),BRASS)
        p.box((a,2.687,-2.24),(.173,.173,.047),WHEAT,rotation(FRONT,45))
        p.box((a,2.69,-2.209),(.106,.106,.013),t,rotation(FRONT,45))
    for u in [-5.036,-1.147,.79,2.527,4.358]:
        lantern_row(p,light,u,2.822+.12*sin(u*3.48),.223,h-.162,.908)
    for s in [-1,1]:
        floor.box((-1.+s*.727,.008,0),(.058,.009,5.798),FIR)
        floor.box((-1.+s*.788,.008,0),(.021,.009,5.798),BRASS)
    mat(p,-3.755,.173,2.476,1.046,PINE)
    pot(p,-5.052,.927,-.942,.184,OAK)
    export('shop_pavilion',[p,art,cloth,light,floor,roof],(0,10.,0))

if __name__=='__main__':
    clinic()
    apothecary()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'pavilions.blend'),compress=True)
    (SOURCE/'pavilions.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
