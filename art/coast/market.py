"""Street furniture, produce, a city bicycle and the lab's brass orrery.
All assets in metres / -Y in Blender is the street, exported to +Z in Godot.
"""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from architecture import (COLUMN, BEAM, CYPRESS, LARCH, PAPER, LAKE, JADE, COPPER, HONEY, BRONZE, STONE, SLATE,
                          DARK, column, bracket, lantern, pot)
from build_coast import (bpy, SOURCE, INVENTORY, Part, V, UP, SIDE, FRONT, pi, tau, cos, sin, sqrt,
                         lit, random, export, rotation, json)

STEEL = '34444C'
WHEAT = 'F5D091'
CORAL = 'BB3A27'
RED = 'D04932'
MOSS = '59893C'
ZINC = 'B7C5BF'
BIRCH = 'C28A57'
WAX = 'FFEFBE'
INDIGO = '28516A'

def curvetube(p,path,w,c,n=8):
    for a,b in zip(path,path[1:]):
        p.tube(a,b,w,w,c,n,closed=False)

def hoop(p,c,r,w,col,n=20,y_scale=1.,vertical=True):
    c=V(c)
    y=UP if vertical else FRONT
    path=[c+(cos(tau*i/n)*SIDE+y_scale*sin(tau*i/n)*y)*r for i in range(n+1)]
    curvetube(p,path,w,col,6)

def lozenge(p,c,r,h,col):
    c=V(c)
    p.prism([c+UP*h,c+SIDE*r,c-UP*h,c-SIDE*r],(0,0,.009),col)

def kiosk(key,j):
    # Song timber joinery and a pleated linen awning. One consolidated draw
    # surface per stall, including all the wicker, greens and fruit.
    p=Part('PortersArcade')
    clr=[JADE,'BD633D',INDIGO][j]
    linen=['DAECD6','FFE8B9','E2E3DE'][j]
    accent=['57958B','CD8054','497789'][j]
    rng=random.Random(729+j)
    for x in [-1.01,1.01]:
        for z in [-.418,.37]:
            column(p,x,z,2.154,0,.054)
            bracket(p,x,2.118,z,.399)
            p.box((x,.088,z),(.171,.102,.171),SLATE)
            p.tube((x,.94,z),(x,1.025,z),.064,.064,COPPER,10)
            p.beam((x,1.887,z),(x*.65,2.246,z),.056,LARCH)
        p.box((x,2.238,-.03),(.092,.122,1.42),COLUMN)
        # Bronze flower finials
        p.tube((x,2.44,0),(x,2.73,0),.032,.025,COPPER)
        p.bulb((x,2.74,0),(.051,.078,.051),HONEY)
    for z in [-.53,0,.56]:
        p.box((0,2.25 if z else 2.575,z),(2.47,.106,.088),CYPRESS)
        p.box((0,2.188 if z else 2.515,z),(2.49,.024,.091),HONEY)
    # Woven screens and open shelves on the service side
    for i in range(25):
        x=(i-12)*.079
        p.box((x,1.413,-.457),(.072,1.505,.047),lit(LARCH,.84+.20*rng.random()))
    for y in [.793,1.419,1.93]:
        p.box((0,y,-.34),(2.017,.055,.32),BEAM)
        p.box((0,y,-.171),(2.026,.021,.014),COPPER)
    colors = [JADE,'944930',PAPER,'456F7A','9C7439']
    for y in [.825,1.451]:
        for i in range(8):
            x=(i-3.5)*.224
            h=.18+rng.uniform(.02,.178)
            c=rng.choice(colors)
            for a,b,ra,rb,col in [(0,.19,.053,.075,c),(.19,.61,.075,.079,c),(.61,.77,.079,.048,c),
                (.77,.89,.048,.05,c),(.89,.94,.052,.052,HONEY),(.94,1.,.055,.054,BEAM)]:
                p.tube((x,y+a*h,-.32),(x,y+b*h,-.32),ra,rb,col,10,False)
            p.tube((x,y+h,-.32),(x,y+h+.007,-.32),.054,.051,HONEY,9)
            p.tube((x,y+h*.33,-.32),(x,y+h*.57,-.32),.0801,.081,PAPER,10,False)
    # Folded cloth roof, gently raised at the ends. The lower scallops are
    # actual curved cloth edges with small seams and a woven emblem.
    def top(x,u):
        return V((x,2.318+.339*(1.-abs(u))**1.73+.078*(x/1.27)**4,.79*u))
    stripes=11
    step=2.54/stripes
    for i in range(stripes):
        x=-1.27+i*step
        dye=linen if i%2 else clr
        for k in range(8):
            a,b=-1.+k/4.,-1.+(k+1)/4.
            pts=[top(x,a),top(x,b),top(x+step,b),top(x+step,a)]
            p.prism(pts,(0,-.012,0),dye)
            p.tube(top(x,a),top(x,b),.004,.004,accent,4,False)
        for k in range(7):
            a,b=k/7,(k+1)/7
            def bottom(u):return top(x+u*step,1)-UP*(.135+.057*sin(pi*u)**.7)+FRONT*.012
            points=[top(x+a*step,1.),bottom(a),bottom(b),top(x+b*step,1.)]
            p.prism(points,(0,0,-.008),dye)
            p.tube(bottom(a),bottom(b),.006,.006,HONEY,5,False)
        lozenge(p,top(x+step*.5,1)-UP*.082+FRONT*.016,.023,.038,clr if i%2 else WHEAT)
    p.tube((-1.31,2.314,.774),(1.31,2.314,.774),.029,.029,BRONZE,10)
    lantern(p,-.842,1.858,.578,.80)
    lantern(p,.842,1.858,.578,.80)
    p.box((0,1.999,.526),(1.08,.252,.067),BEAM)
    p.box((0,1.999,.564),(1.03,.207,.017),HONEY)
    p.box((0,1.999,.577),(1.002,.184,.017),clr)
    for x in [-.422,.422]:
        lozenge(p,(x,1.999,.59),.042,.061,WHEAT)
    for x in [-.78,.78]:
        for z in [.116,.646]:
            p.box((x,.489,z),(.068,.978,.063),BEAM)
    for i in range(13):
        x=(i-6)*.154
        p.box((x,.496,.702),(.151,.847,.053),lit(BIRCH,rng.uniform(.74,1.06)))
    p.box((0,.534,.733),(1.866,.603,.042),COLUMN)
    p.box((0,.547,.761),(1.744,.472,.025),clr)
    for x in [-.32,0,.32]:
        lozenge(p,(x,.549,.783),.189,.206,HONEY)
        lozenge(p,(x,.549,.794),.158,.171,clr)
        lozenge(p,(x,.549,.805),.068,.081,accent)
    for x in [-.68,.68]:
        for d in [-.09,.09]:
            p.box((x,.546+d,.787),(.291,.01,.007),WHEAT)
    p.box((0,.946,.412),(2.221,.089,.837),CYPRESS)
    p.box((0,.917,.405),(2.251,.022,.874),DARK)
    if j!=2:
        for i in range(3):
            x=.635*(i-1)
            tray(p,x,.986,.422,[['CB3D37','E8A435','94BF43'],['75447D','5C8E37','D1733C']][j][i],rng,j*3+i)
    else:
        for x in [-.55,0,.55]:
            p.box((x,1.019,.545),(.452,.065,.28),BRONZE)
            p.box((x,1.25,.47),(.246,.407,.043),COPPER,rotation(SIDE,-13))
    export(key,[p],(j*3.,0,0))

def tray(p,x,y,z,dye,rng,t):
    # Sloped wooden boxes. Fruit and citrus with stems. Woven honey jars,
    # bunches of herb leaves, aubergines, mushrooms for the second stall.
    p.box((x,y+.028,z),(.58,.044,.57),DARK)
    for side in [-1.,1.]:
        p.box((x+side*.282,y+.104,z),(.026,.149,.563),LARCH,rotation(SIDE,7))
        p.box((x,y+.102-.054*side,z+side*.278),(.58,.117,.023),BIRCH)
        p.box((x,y+.145-.054*side,z+side*.278),(.58,.024,.026),LARCH)
    for r in range(3):
        for q in range(3):
            pos=V((x+.17*(q-1)+rng.uniform(-.01,.01),y+.154-.034*r,z+(r-1)*.163))
            if t==4:
                for k in range(9):
                    vec=V((cos(k*2.4),0,sin(k*2.4)))
                    tip=pos+vec*.101+UP*rng.uniform(.114,.271)
                    mid=pos+vec*.072+UP*.105
                    edge=vec.cross(UP)*.037
                    p.prism([pos-UP*.035,mid-edge,tip,mid+edge],(0,.003,0),rng.choice(['659436','95B84C','447636','8CAB47']))
            elif t==5:
                for a,b,ra,rb,col in [(0,.145,.064,.063,'D07527'),(.04,.109,.064,.064,PAPER),(.144,.16,.057,.052,HONEY),(.16,.179,.067,.067,RED)]:
                    p.tube(pos+UP*(a-.05),pos+UP*(b-.05),ra,rb,col,10)
            else:
                fruit_at(p,pos,dye,rng,t)
    if t in [0,1,2]:
        for r in [-1.,1.]:
            for q in [-1.,1.]:
                fruit_at(p,V((x+q*.084,y+.241-r*.016,z+r*.079)),dye,rng,t)
    p.box((x,y+.10,z+.32),(.183,.106,.024),BEAM,rotation(SIDE,-11))
    p.box((x,y+.10,z+.333),(.165,.088,.006),PAPER,rotation(SIDE,-11))
    for i in [-1,0,1]:
        p.box((x+i*.034,y+.10,z+.34),(.013,.043,.006),dye)

def fruit_at(p,pos,dye,rng,t):
    radius=rng.uniform(.072,.083)
    h=radius*(1.64 if t==3 else .93)
    p.bulb(pos,(radius,h,radius),lit(dye,rng.uniform(.78,1.22)),10,6)
    stem=pos+UP*h*.878
    p.tube(stem,stem+UP*.039+SIDE*.008,.008,.005,DARK,5,False)
    d=V((cos(pos.x*9),.3,sin(pos.x*9)))
    s=d.cross(UP)*.025
    p.prism([stem,stem+d*.043+s,stem+d*.078,stem+d*.048-s],(0,.003,0),MOSS)

def bench():
    p=Part('CourtyardBench','joinery',.004)
    for s in [-1.,1.]:
        x=s*.584
        for z in [-.16,.16]:
            p.box((x,.206,z),(.105,.405,.096),BEAM)
            p.box((x,.046,z),(.133,.084,.124),BRONZE)
            p.box((x,.104,z),(.114,.021,.111),COPPER)
        p.box((x,.385,0),(.083,.079,.538),COLUMN)
        p.beam((x,.39,-.177),(x,.934,-.256),.063,BEAM)
        p.box((x,.536,.143),(.064,.229,.063),BEAM)
        p.box((x,.655,.01),(.101,.051,.535),CYPRESS)
        p.box((x,.645,.278),(.087,.032,.014),HONEY)
    p.box((0,.19,0),(1.249,.066,.07),COLUMN)
    for i in range(4):
        p.box((0,.449,(i-1.5)*.119),(1.491,.063,.109),lit(LARCH,.96+.08*cos(i)))
    for i in range(3):
        p.box((0,.581+i*.132,-.202-i*.019),(1.508,.116,.046),lit(BIRCH,.95+.09*sin(i)),rotation(SIDE,-8))
        for s in [-1.,1.]:
            p.tube((.584*s,.581+i*.132,-.196-i*.019),(.584*s,.581+i*.132,-.17-i*.019),.012,.012,HONEY,8)
    p.box((0,.931,-.254),(1.576,.053,.092),COLUMN)
    p.box((0,.949,-.254),(1.579,.02,.099),HONEY)
    export("bench",[p],(-2.25,0,0))
def bicycle():
    p=Part("SuPostRoad","copper")
    def bar(a,b,w,c=RED):p.tube(a,b,w,w,c,10)
    def rod(a,b,w,c=RED,z=.004):bar((*a,z),(*b,z),w,c)
    for x in [-.555,.555]:
        c=V((x,.33,0))
        hoop(p,c,.309,.023,'322F28',38)
        hoop(p,c,.284,.009,ZINC,36)
        for k in range(20):
            a=tau*k/20.
            bar(c+(UP*cos(a)+SIDE*sin(a))*.279,c+FRONT*(.033*(-1)**k),.0024,'B7B1A1')
        bar(c-FRONT*.061,c+FRONT*.061,.024,STEEL)
        for f in [-1.,1.]:
            bar(c+FRONT*.061*f,c+FRONT*.073*f,.015,HONEY)
            top=V((-.196,.807,0)) if x<0 else V((.383,.738,0))
            bar(c+FRONT*.047*f,top+FRONT*.028*f,.015)
            if x<0:bar(c+FRONT*.047*f,(-.122,.314,.035*f),.013)
        curvetube(p,[c+V((cos(i*.135+.36)*.348,sin(i*.135+.36)*.348,0)) for i in range(20)],.022,CORAL)
    for a,b in [((-.225,.885),(-.116,.316)),((-.116,.316),(.395,.688)),((-.187,.767),(.337,.826)),((.404,.679),(.334,.865))]:
        rod(a,b,.022)
    rod((.341,.816),(.307,.947),.015,ZINC)
    rod((-.233,.914),(-.191,.792),.017,ZINC)
    p.bulb((-.266,.912,.006),(.146,.041,.082),DARK,12,5)
    p.bulb((-.158,.91,.005),(.09,.024,.044),'59382D')
    # Drivetrain, pedals, rack
    hoop(p,(-.12,.319,.046),.116,.012,STEEL)
    rod((-.549,.358),(-.135,.437),.007,BRONZE,.053)
    rod((-.56,.282),(-.14,.201),.007,BRONZE,.053)
    rod((-.544,.15),(-.555,.333),.008,STEEL)
    rod((-.55,.334),(-.57,.712),.01,ZINC)
    p.box((-.54,.719,0),(.384,.022,.164),BEAM)
    for f in [-1,1]:
        end=V((-.12+.066*f,.319+.113*f,.086*f))
        bar((-.12,.319,.053*f),end,.012,STEEL)
        p.box(end+FRONT*.047*f,(.081,.018,.099),SLATE)
    # Woven cane handlebar basket
    bar((.299,.935,-.118),(.299,.935,.118),.015,ZINC)
    for f in [-1,1]:
        curvetube(p,[(.299,.935,f*.108),(.26,.968,f*.167),(.213,1.002,f*.193)],.014,ZINC)
        bar((.213,1.002,f*.193),(.110,1.012,f*.235),.018,BEAM)
    p.bulb((.235,1.021,.19),(.033,.038,.032),HONEY)
    for i in range(9):
        w=.104+i*.0034
        p.box((.525,.755+i*.019,0),(2*w,.019,.26+i*.006),lit(BIRCH,.8+.08*(i%3)))
    for j in range(6):
        bar((.43+j*.038,.747,.131),(.406+j*.048,.919,.157),.005,WHEAT)
    for f in [-1,1]:
        bar((.525+f*.103,.752,0),(.525+f*.132,.921,0),.009,LARCH)
    for i in range(7):
        tip=V((.504+.063*cos(i*2.4),.937+.024*(i%3),sin(i*2.4)*.101))
        p.bulb(tip,(.052,.055,.048),['CC5745','EDA842','87A756'][i%3])
        bar(tip,tip+V((.011,.059,-.019)),.006,MOSS)
    bar((-.25,.311,.046),(-.31,.009,.153),.009,STEEL)
    export("courier",[p],(0,-2,0))

def astrolabe():
    p=Part("Skylight","brass")
    # Structural bronze hoops set over the high glazed face. The carved
    # emblem stays legible even at distance by leaving large negative spaces.
    c=V((-.163,5.21,.31))
    for r,w,z,col in [(.805,.064,0,BRONZE),(.81,.027,.052,HONEY),(.715,.016,.017,COPPER)]:
        hoop(p,c+FRONT*z,r,w,col,48)
    for i in range(12):
        a=i*pi/6.
        v=cos(a)*SIDE+sin(a)*UP
        p.tube(c+v*.719+FRONT*.053,c+v*.783+FRONT*.055,.018,.013,WHEAT,7)
    # A three-leaved sprout and a specimen lens, cast enamel.
    p.tube(c-UP*.707,c-UP*.043,.032,.029,HONEY,10)
    for i,a in enumerate([-56,0,56]):
        v=rotation(FRONT,a)@UP
        w=v.cross(FRONT)
        base=c-UP*.25
        if i==1:base=c-UP*.077
        for z,g,col in [(0,1.,WHEAT),(.035,.854,JADE)]:
            def at(t,d):return base+v*t+w*(d*g)+FRONT*z
            points=[at(.012,.0),at(.204,.139),at(.361,.181),at(.531,.127),at(.68,.011),
                    at(.574,-.096),at(.418,-.17),at(.28,-.159),at(.129,-.088)]
            p.prism(points,(0,0,.023),col)
        p.tube(base+v*.098+FRONT*.058,base+v*.555+FRONT*.058,.013,.004,HONEY,6)
    p.bulb(c-UP*.287+FRONT*.096,(.137,.137,.056),WHEAT,18,7)
    p.bulb(c-UP*.287+FRONT*.13,(.092,.092,.05),LAKE,18,7)
    # Clamp the medallion to the steel ribs behind it
    for s in [-1,1]:
        p.tube(c+SIDE*s*.788-FRONT*.43,c+SIDE*s*.788,.048,.036,COPPER,12)
    # Stand-proud highlights follow the arched roof and its base rail.
    p.box((-.175,3.54,.129),(6.575,.081,.142),BRONZE)
    p.box((-.175,3.573,.205),(6.571,.019,.026),COPPER)
    for z in [.202,-4.469]:
        arch=[V((-.171+3.24*cos(pi*k/54.),3.86+3.253*sin(pi*k/54.),z)) for k in range(55)]
        curvetube(p,arch,.081,BRONZE)
        curvetube(p,[a+FRONT*.071 for a in arch],.025,COPPER)
        for i in range(0,55,3):
            p.bulb(arch[i]+FRONT*.094,(.033,.033,.02),HONEY)
    export("meridian",[p],(0,-4,0))

def stock():
    p=Part('PlumBarrel','joinery')
    rings=[(0,.317),(.043,.34),(.218,.368),(.443,.385),(.662,.37),(.855,.337),(.88,.327)]
    for j in range(20):
        a,b=tau*j/20.,tau*(j+.979)/20.
        for (y,r),(h,q) in zip(rings,rings[1:]):
            pts=[(r*cos(a),y,r*sin(a)),(q*cos(a),h,q*sin(a)),(q*cos(b),h,q*sin(b)),(r*cos(b),y,r*sin(b))]
            p.prism(pts,(-.031*cos(a),0,-.031*sin(a)),lit(LARCH,.96+.11*cos(j*1.612)))
    p.tube((0,.829,0),(0,.855,0),.326,.319,BIRCH,20)
    for y,r in [(.087,.353),(.24,.38),(.672,.379),(.79,.36)]:
        p.tube((0,y-.025,0),(0,y+.025,0),r,r,BRONZE,24,False)
        for j in range(6):
            p.bulb((cos(j*tau/6)*r,y,sin(j*tau/6)*r),(.015,.015,.015),COPPER,7,4)
    p.tube((.186,.85,0),(.186,.878,0),.034,.034,BEAM,10)
    export('wine_cask',[p],(-7,0,0))
    p=Part('Crates','joinery',.0027)
    for j in range(2):
        w=rotation(UP,j*9-5)
        y=.025+j*.422
        def box(c,s,col):p.box(w@V(c)+UP*y,s,col,w)
        for i in range(8):
            box((0,.015,(i-3.5)*.084),(.931,.034,.077),CYPRESS)
        for i in [-1,1]:
            for k in [-1,1]:box((i*.392,.197,k*.298),(.063,.411,.066),BEAM)
            for k in range(3):
                box((0,.068+.129*k,i*.33),(.913,.107,.032),lit(LARCH,.88+.14*k))
                box((.436*i,.068+.129*k,0),(.035,.107,.663),lit(CYPRESS,.94+.07*sin(i)))
    rng=random.Random(46)
    for i in range(5):
        for j in range(4):
            fruit_at(p,V(((i-2)*.157,.831+.015*sin(j*3),(j-1.5)*.139)),rng.choice(['E98C2C','DE792A','92BA44']),rng,0)
    export("tangerines",[p],(-5,0,0))

def build():
    stock()
    astrolabe()
    bicycle()
    bench()
    for i,name in enumerate(['orchard','grocer','guild']):
        kiosk(name,i)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'market.blend'),compress=True)
    (SOURCE/'market.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

if __name__=='__main__':build()
