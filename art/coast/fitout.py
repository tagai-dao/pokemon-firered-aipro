"""Shared carcasses for Celadon's residential storefronts and park entrance.
Y up, +Z south, metres. Collision, stair and door nodes owned by the TSCNs.
The pine, lacquer and brass layers are separated to tint them in Godot.
"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from study import (SOURCE,bpy,INVENTORY,export,V,SIDE,UP,FRONT,Part,random,rotation,lit,
                   cos,sin,pi,tau,json,cabinet,framed,page,window,mat,flooring,pendant,
                   pot,bracket,column,lantern,INK,BIRCH,BRASS,OAK,PINE,PINEWOOD,DEW,
                   BEAM,TEA,POND,BONE,PAPER,CLAY,COLUMN,CYPRESS,DARK,MIST,BRONZE,
                   LIME,LACQUER,STONE,HONEY,LAKE,SLATE)
PORCELAIN='FFF8E7'
PEACH='F1A461'
RUSSET='B34D32'
OCHRE='BD7442'
FIR='174849'
CERAMIC='3D9890'
LAMP='FFDA9C'
WHEAT='EDD5A0'

def tray(p,x,y,z,w,d):
    p.box((x,y+.014,z),(w,.032,d),LACQUER)
    for i in [-1,1]:
        p.box((x+i*(w*.5-.017),y+.046,z),(.025,.06,d),OAK)
        p.box((x,y+.047,z+i*(d*.5-.017)),(w,.056,.022),OAK)

def sides(p,roof,x,z,h,exit_x=0.):
    # Two long views through the side windows, clerestory over a cutaway
    # open entrance. Exclude that edge from high occlusion near spawn.
    for s in [-1,1]:
        p.box((s*(x+.065),.39,0),(.13,.79,z*2+.24),OAK)
        p.box((s*(x+.065),(2.93+h)*.5,0),(.13,h-2.93,z*2+.28),BONE)
        for height in [.117,.73,3.32]:
            p.box((s*(x-.03),height,0),(.143,.13,z*2+.2),COLUMN)
        n=4 if z>4 else 3
        for j in range(n):
            t=2*z/n
            u=(j-n*.5)*t
            window(p,s*(x-.01),s*(x-.01)+t,.789,2.94,s*u,-s*90)
            a=-z+t*j
            column(p,s*(x-.108),a,h-.225,r=.128)
            bracket(p,s*(x-.108),h-.52,a,.91)
        p.box((s*(x-.12),h-.089,0),(.269,.209,2*z+.31),CYPRESS)
        start=.87+s*exit_x
        w=x-start
        p.box((s*(start+w*.5),.306,z+.081),(w,.617,.195),COLUMN)
        p.box((s*(start+w*.5),.631,z+.081),(w,.049,.222),BIRCH)
        p.box((s*(start+w*.5),.174,z+.081),(w,.048,.222),PINE)
        p.box((s*start,.357,z+.024),(.188,.741,.223),BEAM)
        p.box((s*start,.715,z+.024),(.224,.095,.251),BRASS)
        for i in range(13):
            q=start+(i+.5)*w/13
            p.box((s*q,.389,z-.031),(w/13-.025,.325,.065),lit(OAK,.83+.25*abs(sin(i*94.))))
    # Narrow soldered brass and glass strips between coffered oak panels.
    for j in range(7):
        width=x*2./7
        a=(j-3)*width
        roof.box((a,h+.104,0),(width-.157,.11,z*2+.34),BONE)
        roof.box((a+width*.5,h-.06,0),(.127,.183,z*2+.42),BEAM)
        roof.box((a+width*.5,h-.157,0),(.046,.019,z*2+.43),OAK)
    for u in [-z,-z*.55,0,z*.55,z]:
        roof.box((0,h-.214,u),(2*x+.3,.191,.193),COLUMN)
        for i in range(-3,4):
            t=i*(x*2./7)
            roof.box((t,h-.167,u),(2*x/7-.12,.185,.262),TEA)
            for s in (-1,1):
                roof.box((t+s*.546,h-.32,u),(.12,.041,.217),BRASS)
    # The threshold and the short walk to the real south warp.
    p.box((exit_x,-.071,z+1.025),(1.805,.14,2.074),STONE)
    for s in (-1,1):
        p.box((exit_x+s*.839,.003,z+1.05),(.054,.02,2.086),PINE)
    mat(p,exit_x,z-.19,1.649,1.129,RUSSET)

def lantern_row(p,lamp,x,y,z,h,k=1.):
    a=V((x,y,z))
    p.tube(a,a+UP*(h-y),.012,.017,BRONZE,7)
    for u,v,r,t,c in [(-.37,-.29,.041,.017,RUSSET),(-.291,-.24,.108,.126,BRONZE),
            (-.25,-.19,.184,.184,COLUMN),(-.19,-.12,.178,.26,LAMP),(-.12,.097,.26,.26,LAMP),
            (.097,.204,.26,.165,LAMP),(.199,.263,.172,.164,TEA),(.263,.3,.136,.058,BRASS)]:
        q=lamp if c==LAMP else p
        q.tube(a+UP*(u*k),a+UP*(v*k),r*k,t*k,c,12,smooth=False)
    for i in range(12):
        t=tau*i/12.
        d=V((cos(t),0,sin(t)))
        for (u,r),(v,s) in zip([(-.198,.18),(-.12,.26),(.097,.26)],[(-.12,.26),(.097,.26),(.211,.166)]):
            p.tube(a+k*(UP*u+d*r),a+k*(UP*v+d*s),.007*k,.007*k,COLUMN,4,False)

def couch(p,cloth,x,z,turn=0):
    m=rotation(UP,turn)
    def box(a,b,c,w,h,d,col,lean=0):
        q=cloth if col=='FFFFFF' else p
        q.box(V((x,0,z))+m@V((a,b,c)),(w,h,d),col,m@rotation(SIDE,lean))
    for s in [-1,1]:
        for v in [-1,1]:
            box(s*1.216,.105,v*.321,.068,.204,.071,TEA)
        box(s*1.293,.389,0,.109,.462,.856,BEAM)
        box(s*1.292,.617,0,.14,.063,.918,OAK)
    box(0,.233,0,2.57,.143,.879,COLUMN)
    box(0,.61,-.376,2.57,.758,.108,COLUMN,-9)
    for j in [-1,0,1]:
        box(j*.808,.395,.024,.797,.186,.757,'FFFFFF')
        box(j*.808,.72,-.235,.802,.523,.174,'FFFFFF',-9)
        box(j*.808,.423,.403,.789,.019,.012,WHEAT)
        if j!=0:
            box(j*.895,.653,-.012,.365,.375,.149,WHEAT,-13)
            box(j*.895,.668,.062,.208,.198,.019,RUSSET,-13)

def display(p,cloth,lamp,x,y,z,w,h,d):
    # The sign is clear of the up-stair opening and the concierge's head.
    p.box((x,y+h*.5,z-.044),(w,h,.096),CYPRESS)
    cloth.box((x,y+h*.5,z+.014),(w-.098,h-.097,.061),'FFFFFF')
    for s in [-1,1]:
        p.box((x+s*(w*.5-.097),y+h*.5,z+.052),(.017,h-.163,.02),BRASS)
        p.box((x,y+h*.5+s*(h*.5-.09),z+.052),(w-.18,.018,.02),BRASS)
        for v in [-1,1]:
            p.box((x+s*(w*.5-.133),y+h*.5+v*(h*.5-.119),z+.066),(.064,.064,.014),BRASS,rotation(FRONT,45))
    lamp.box((x,y-.007,z),(w*.91,.023,d),BONE)

def counter(p,cloth,lamp):
    x=-3.625
    p.box((x,.39,-2.),(4.96,.768,.747),DARK)
    p.box((x,.819,-2.),(5.097,.103,.838),LACQUER)
    p.box((x,.869,-2.),(5.157,.048,.883),BIRCH)
    lamp.box((x,.734,-1.619),(4.954,.029,.014),LAMP)
    for i in range(6):
        u=x+(i-2.5)*.82
        p.box((u,.373,-1.625),(.768,.55,.038),OAK)
        cloth.box((u,.389,-1.587),(.689,.451,.051),'FFFFFF')
        for s in [-1,1]:
            p.box((u+s*.319,.389,-1.55),(.016,.409,.019),HONEY)
            p.box((u,.389+s*.194,-1.55),(.652,.018,.02),HONEY)
        p.ring((u,.39,-1.536),.108,.017,.019,BRASS,14)
        p.box((u,.389,-1.525),(.084,.084,.029),WHEAT,rotation(FRONT,45))
    for i in range(7):
        u=x+(i-3)*.82
        p.box((u,.366,-1.594),(.061,.679,.046),BEAM)
        for y in [.045,.678]:
            p.box((u,y,-1.586),(.092,.091,.049),BIRCH)
    # Register and folded receipts.
    x=-4.507
    p.box((x,.934,-2.),(.45,.081,.305),INK)
    p.tube((x,.933,-2.),(x,1.21,-2.),.06,.081,BRONZE)
    p.box((x,1.214,-2.),(.57,.367,.082),PINE,rotation(SIDE,-7))
    p.box((x,1.215,-1.952),(.497,.322,.009),DEW,rotation(SIDE,-7))
    for i in range(4):
        p.box((x-.104+.163*(i%2),1.158+.126*(i//2),-1.926),(.137,.083,.016),
               (TEA,WHEAT,CERAMIC,PEACH)[i],rotation(SIDE,-7))
    for i in range(6):
        p.box((-2.898,.901+i*.012,-2.012),(.317,.015,.226),PAPER if i%2 else WHEAT,rotation(UP,i*5-11))
    pot(p,-5.941,.893,-2.,.166,PINE)
    pot(p,-.125,0,-3.125,.279,TEA)
    # Keys, guest ledger and tiered shelves under the back wall.
    for x in [-5.118,-2.187]:
        cabinet(p,x,-4.132,1.435,.762,.446,3,3,OAK,labels=True)
        p.box((x,1.016,-4.346),(1.445,.977,.063),TEA)
        for s in [-1,1]:
            p.box((x+s*.694,1.666,-4.132),(.059,1.821,.428),BEAM)
        for y in [1.491,2.168,2.592]:
            p.box((x,y,-4.116),(1.432,.052,.467),OAK)
            lamp.box((x,y-.028,-3.96),(1.377,.013,.048),LAMP)
        for i in range(5):
            u=x+(i-2)*.252
            p.box((u,1.136,-4.282),(.216,.563,.047),OAK)
            p.tube((u,1.232,-4.254),(u,1.232,-4.17),.023,.024,BRASS,7)
            p.ring((u,1.181,-4.185),.065,.012,.015,BRASS,10)
            p.box((u,1.058,-4.185),(.061,.161,.016),PAPER)
            p.box((u,1.041,-4.176),(.034,.046,.005),RUSSET)
            if x< -3.0:
                for k in [0,1]:
                    h=.152+.126*abs(sin(19*i+.4*k))
                    a=u+k*.115-.054
                    shade=[PINE,BIRCH,RUSSET,OCHRE,COLUMN,FIR][(i+k)%6]
                    p.box((a,2.196+h*.5,-4.066),(.109,h,.223),shade)
                    p.box((a,2.239,-3.946),(.085,.023,.021),PORCELAIN)
                continue
            v=.171+.147*abs(cos(i*26.))
            p.tube((u,2.192,-4.108),(u,2.192+v,-4.108),.097,.123,(PINE,TEA,CERAMIC,WHEAT,RUSSET)[i],10)
            p.tube((u,2.192+v,-4.108),(u,2.23+v,-4.108),.125,.113,BRASS,10)

def stair(p,cloth,lamp):
    for j in range(12):
        v=-1.375-(j+.5)*.25
        h=(j+1)*.15
        p.box((6.2,h*.5,v),(1.154,h,.25),OAK)
        p.box((6.2,h-.015,v+.018),(1.174,.036,.274),BIRCH)
        p.box((6.2,h-.028,v+.151),(1.137,.022,.023),BRASS)
    for i in range(8):
        u=-1.436-i*.401; h=(-u-1.375)*.6
        p.box((5.621,h+.453,u),(.068,.887,.073),BEAM)
        p.box((5.621,h+.806,u),(.082,.082,.084),BRASS)
    p.beam((5.621,.882,-1.349),(5.621,2.704,-4.381),.078,LACQUER)
    for l,r in [(-4.375,-1.45),(-.05,4.375)]:
        center=(l+r)*.5
        p.box((3.775,.543,center),(.21,1.076,r-l),COLUMN)
        for h in [.12,1.026]:
            p.box((3.775,h,center),(.259,.119,r-l+.05),BIRCH)
        m=round((r-l)/.418)
        for i in range(m):
            u=l+(i+.5)*(r-l)/m
            cloth.box((3.775,.564,u),(.236,.687,(r-l)/m-.034),'FFFFFF')
        for u in [l+.066,r-.066]:
            column(p,3.775,u,3.336,r=.105)
            bracket(p,3.775,2.942,u,.782)
        # Slender fretwork on the upper section leaves the staircase visible.
        if l<-.5:
            for i in range(9):
                u=l+.182+i*.318
                p.box((3.769,2.018,u),(.063,1.849,.064),TEA)
    p.box((3.775,3.249,0),(.234,.266,8.75),BEAM)
    p.box((3.775,2.971,0),(.17,.106,8.75),PINE)
    pot(p,5.625,0,3.575,.306,CERAMIC)
    mat(p,4.604,-.757,1.513,1.18,PINE)
    display(p,cloth,lamp,4.78,1.286,-4.245,1.41,1.115,.111)

def storefront():
    p,art,cloth,light,floor,roof=[Part(n) for n in ('Cabinetry','Illustrations','Brocade','Pendants','Boards','Rafters')]
    x,z,h=6.875,4.375,3.628
    flooring(floor,'shop',x,z)
    sides(p,roof,x,z,h)
    # Double-height timber shop front with a large garden aperture.
    for l,r in [(-x,-4.304),(-2.981,x)]:
        p.box(((l+r)*.5,h*.5,-z-.06),(r-l,h,.12),BONE)
    window(p,-4.305,-2.976,.963,2.659,-z+.05)
    p.box((-3.64,.483,-z-.057),(1.454,.966,.12),BONE)
    p.box((-3.64,3.159,-z-.058),(1.455,1.006,.126),BONE)
    for height,w,c in [(.072,.144,COLUMN),(.851,.084,TEA),(2.842,.152,COLUMN),(3.34,.219,BEAM)]:
        p.box((0,height,-z+.029),(2*x,w,.122),c)
    for u in [-6.58,-1.287,.286,3.141,5.525]:
        column(p,u,-4.211,3.303,r=.105)
        bracket(p,u,2.91,-4.188,.918)
    # A shallow round screen in the wall, with a shelf for the hero product.
    for i in range(19):
        u=1.731+(i-9)*.138
        p.box((u,1.674,-4.288),(.055,2.37,.086),OAK)
    center=V((1.731,1.676,-4.146))
    cloth.tube(center-FRONT*.068,center,1.062,1.06,'FFFFFF',52)
    for r,c in [(1.096,LACQUER),(1.041,BRASS),(.969,BRASS)]:
        p.ring(center+FRONT*.037,r,.075 if r>1.08 else .021,.078,c,48)
    # Sunrise motif over the stepped silhouette; the product sits in front.
    p.tube((2.068,2.127,-4.142),(2.068,2.127,-4.102),.213,.215,BRASS,32)
    for j in range(10):
        a=(j-4.5)*.147
        h=.176+.272*abs(sin(.72*j))+.124*sin(.36*j)
        p.box((1.731+a,1.324+h*.5,-4.117),(.133,h,.012),FIR)
        for n in range(2):
            p.box((1.731+a,1.322+h-(n+.5)*.071,-4.103),(.082,.013,.018),BIRCH)
    # Shallow lacquer cabinet against the wall; open floor all the way to it.
    cabinet(p,1.731,-4.238,2.64,.761,.279,5,2,OAK)
    p.box((1.731,.864,-4.014),(2.421,.098,.388),BIRCH)
    display(p,cloth,light,-3.649,2.652,-3.718,3.377,.686,.104)
    for a in [-5.031,-2.28]:
        p.tube((a,3.281,-3.719),(a,3.499,-3.719),.018,.018,BRONZE,6)
    framed(p,art,-.519,1.918,-4.312,1.023,1.152,9)
    counter(p,cloth,light)
    stair(p,cloth,light)
    # Lounge, a real low motorised turntable. The pivot is in the second
    # GLB, so the piece can be operated while the original blockers stay put.
    u,v=-3.125,1.875
    mat(cloth,-3.162,1.868,4.503,3.434,'FFFFFF')
    for s in [-1,1]:
        for t in [-1,1]:
            p.box((u+s*.731,.356,v+t*.474),(.113,.681,.113),TEA)
            p.box((u+s*.731,.094,v+t*.474),(.141,.067,.141),BRASS)
    for y,w,d,b,c in [(.192,1.63,1.11,.074,PINEWOOD),(.562,1.65,1.15,.158,TEA),(.667,1.82,1.345,.078,BEAM),(.725,1.84,1.361,.057,BIRCH)]:
        p.box((u,y,v),(w,b,d),c)
    for i in range(3):
        p.box((u-.421,.246+i*.057,v+.148),(.407,.052,.403),[FIR,BONE,TEA][i],rotation(UP,-15+7*i))
    p.tube((u,.752,v),(u,.842,v),.577,.553,LACQUER,40)
    p.tube((u,.819,v),(u,.839,v),.562,.562,BRASS,40)
    couch(p,cloth,-6.188,1.875,90)
    couch(p,cloth,-3.125,3.688,180)
    pot(p,-1.125,0,3.75,.293,PINE)
    for i,u in enumerate([-5.912,-4.559,-1.291,.716,3.153,5.104]):
        lantern_row(p,light,u,2.848 if i%2 else 2.706,-1.398,3.561,.81)
    for u in [-3.125,1.234,4.84]:
        pendant(p,light,u,2.749,1.86,3.609,1.26)
    # A narrow brass path marks the gap to the stairs, flush to the floor.
    p.box((0,.007,1.758),(.051,.004,4.891),BRASS)
    for s in [-1,1]:
        p.box((s*.598,.009,1.811),(.034,.01,4.457),PINE)
        p.box((2.665,.008,-.735+s*.577),(5.325,.008,.033),TEA)
    for a in [0,1.901,3.775]:
        floor.ring((a,.018,-.735),.226,.027,.009,BRASS,24,False)
        floor.box((a,.013,-.735),(.171,.012,.17),PINE,rotation(UP,45))
    export('shop_hall',[p,art,cloth,light,floor,roof])

def dais():
    p=Part('Rotary')
    p.tube((0,0,0),(0,.051,0),.525,.551,OAK,40)
    p.tube((0,.051,0),(0,.063,0),.551,.537,FIR,40)
    for r in [.477,.512]:
        p.ring((0,.066,0),r,.008,.006,BRASS,36,False)
    for j in range(18):
        a=tau*j/18
        p.box((.491*cos(a),.071,.491*sin(a)),(.032,.008,.032),BRASS,rotation(UP,45-j*20))
    # Raised stamp on the outer lip. At angle zero the mark faces the viewer.
    p.box((0.,.034,.549),(.137,.082,.027),BRASS)
    p.box((0.,.034,.567),(.119,.068,.012),RUSSET)
    for i in [-1,0,1]:
        p.box((i*.033,.034,.578),(.024,.024,.009),BONE,rotation(FRONT,45))
    p.box((0.,.075,.513),(.078,.008,.078),RUSSET,rotation(UP,45))
    p.box((0.,.082,.513),(.034,.009,.034),BONE,rotation(UP,45))
    export('shop_dais',[p],(9,0,0))

def park():
    p,art,cloth,light,floor,roof=[Part(n) for n in ('CabinetryPark','IllustrationsPark','BrocadePark','PendantsPark','BoardsPark','RaftersPark')]
    x,z,h=5.625,3.75,3.768
    flooring(floor,'gallery',x,z)
    sides(p,roof,x,z,h)
    for s in [-1,1]:
        a=s*2.664
        p.box((a,.408,-3.818),(3.504,.826,.139),OAK)
        p.box((a,3.347,-3.818),(3.504,.862,.139),BONE)
        window(p,a-1.785,a+1.785,.822,2.963,-3.71)
        # The service rooms behind the counters retain their solid lower
        # walls. Their upper sashes continue the forest view into the hall.
        for j in range(7):
            p.box((s*4.573,.632,-3.225+1.08*j),(.39,1.27,1.064),BIRCH if j%2 else PINEWOOD)
        p.box((s*4.435,1.292,0),(.246,.08,7.532),COLUMN)
        for j in range(3):
            u=-3.597+j*2.412
            column(p,s*4.419,u,h-.311,r=.119)
            bracket(p,s*4.419,h-.612,u,.857)
        p.box((s*3.125,.708,-3.148),(2.487,1.417,1.258),PINE)
        p.box((s*3.125,1.428,-3.114),(2.558,.083,1.329),BIRCH)
        for i in range(3):
            framed(p,art,s*(2.421+i*.706),2.054,-2.697,.537,.855,[0,2,6,9,8,13][i+3*(s>0)])
            p.box((s*(2.421+i*.706),2.619,-2.694),(.026,.172,.013),BRONZE)
        for u in [-2.495,3.589]:
            column(p,s*1.987,u,3.417,r=.119)
            bracket(p,s*1.987,3.034,u,.998)
        p.box((s*1.956,3.298,.616),(.208,.221,6.274),COLUMN)
        # A continuous barrier exactly within the old counter obstacle.
        p.box((s*2.275,.414,.625),(.798,.829,6.244),FIR)
        p.box((s*2.275,.852,.625),(.884,.086,6.276),OAK)
        p.box((s*2.275,.903,.625),(.913,.045,6.342),BIRCH)
        p.box((s*1.858,.784,.624),(.033,.034,6.169),BRASS)
        for j in range(8):
            u=-2.097+.778*j
            p.box((s*1.877,.403,u),(.058,.694,.742),TEA)
            p.box((s*1.843,.419,u),(.042,.547,.663),PINE)
            p.box((s*1.79,.439,u),(.047,.22,.22),BIRCH,rotation(SIDE,45))
            p.box((s*1.757,.439,u),(.026,.133,.133),BRASS,rotation(SIDE,45))
        for j in range(3):
            u=(j-1)*2.02+.277
            lantern_row(p,light,s*2.226,2.613,u,3.59,.94)
        u=-s*1.875
        # Leave the attendant visible above the card reader.
        p.box((s*2.282,.95,u),(.304,.053,.367),LACQUER)
        p.box((s*2.282,1.059,u),(.234,.186,.304),FIR,rotation(FRONT,s*17))
        light.box((s*2.177,1.089,u),(.031,.135,.237),DEW,rotation(FRONT,s*17))
        for j in range(6):
            p.box((s*2.239,.936+j*.013,u+.626),(.253,.013,.332),BONE if j%2 else WHEAT,rotation(UP,j*3))
        pot(p,s*2.271,.93,2.911,.19,TEA)
        pot(p,s*1.282,0,-3.251,.311,PINE)
        column(p,s*.951,-3.621,3.361,r=.109)
        p.box((s*1.032,1.301,-3.968),(.185,2.624,.849),BRONZE)
        p.box((s*1.077,1.367,-3.512),(.171,2.508,.064),OAK)
        p.box((s*1.274,.02,-.042),(.068,.027,6.966),FIR)
        p.box((s*1.365,.02,-.042),(.027,.026,6.966),BRASS)
    display(p,cloth,light,0,2.547,-3.156,3.41,.727,.096)
    p.box((0,3.374,-3.185),(4.072,.255,.257),COLUMN)
    for i in range(3):
        a=-2.085+i*2.121
        floor.ring((0,.012,a),.394,.032,.015,BRASS,28,False)
        floor.ring((0,.013,a),.318,.021,.015,FIR,28,False)
        for s in [-1,1]:
            floor.beam((s*.161,.018,a+.101),(0,.018,a-.127),.07,PINE,.007)
    p.box((0,-.09,-4.748),(1.859,.172,2.214),STONE)
    mat(p,0,-3.585,1.731,.87,PINE)
    for s in [-1,1]:p.box((s*.874,.005,-4.631),(.064,.012,1.987),PINE)
    export('park_hall',[p,art,cloth,light,floor,roof],(0,12,0))

def build():
    storefront()
    park()
    dais()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'fitout.blend'),compress=True)
    (SOURCE/'fitout.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

if __name__=='__main__': build()
