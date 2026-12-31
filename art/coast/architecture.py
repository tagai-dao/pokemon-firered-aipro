"""Architectural details in metres. Blender -b --factory-startup -P art/coast/architecture.py.
The modules supplement the three individually calibrated Tripo building shells.
"""
import sys
import json
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_coast import (bpy, SOURCE, INVENTORY, Part, V, UP, SIDE, FRONT,
                         pi, tau, cos, sin, sqrt, lit, random, export, rotation)

DARK = '382A28'
COLUMN = '754232'
BEAM = '8E5238'
CYPRESS = 'BE8250'
LARCH = 'AE7249'
PAPER = 'F0DFB6'
SLATE = '354648'
TILE = '505B62'
CLAY = '8E6354'
COPPER = 'B8854C'
BRONZE = '3E4840'
HONEY = 'E3B875'
LIME = 'D8D4BE'
STONE = 'A39D8D'
JADE = '306C63'
LAKE = '73B6AB'

def column(p,x,z,h,y=0.,r=.086):
    p.box((x,y+.052,z),(r*3.7,.112,r*3.7),STONE)
    for low,high,a,b,col in [(.08,.16,1.79,1.4,'B3A997'),(.15,.20,1.48,1.56,STONE),
            (.195,.26,1.18,1.18,BRONZE),(.26,.276,1.16,1.16,COPPER),(.276,h-.18,1.07,.88,COLUMN),
            (h-.18,h-.14,1.,1.,JADE),(h-.14,h-.12,1.02,1.02,HONEY),(h-.12,h,1.,1.35,COLUMN)]:
        if low<high:p.tube((x,y+low,z),(x,y+high,z),a*r,b*r,col,12)

def bracket(p,x,y,z,w=1.0):
    # A square bearing block, crossed arms made of stepped timber, then
    # cantilevered purlin supports. The arms rise to their outer bearings.
    def box(u,v,d,l,h,t,c):
        p.box((x+u*w,y+v*w,z+d*w),(l*w,h*w,t*w),c)
    box(0,.027,0,.198,.086,.198,DARK)
    box(0,.087,0,.254,.07,.244,BEAM)
    box(0,.17,0,.47,.105,.13,COLUMN)
    box(0,.177,.085,.12,.112,.51,BEAM)
    box(0,.29,.17,.118,.10,.67,COLUMN)
    for i in (-1,1):
        for j in range(3):
            box(i*(.235+j*.039),.14+j*.036,0,.108,.048,.142,[COLUMN,BEAM,LARCH][j])
        box(i*.325,.258,0,.12,.058,.16,JADE)
        box(i*.325,.30,0,.16,.036,.176,LARCH)
        box(i*.325,.362,.078,.116,.092,.52,BEAM)
        box(i*.325,.371,.342,.076,.043,.013,HONEY)
        box(i*.325,.427,.27,.143,.055,.179,COLUMN)
        box(i*.325,.462,.27,.17,.035,.188,JADE)
    box(0,.35,.38,.164,.06,.183,LARCH)
    box(0,.413,.38,.49,.084,.129,BEAM)
    box(0,.30,.512,.066,.047,.017,HONEY)

def lantern(p,x,y,z,k=1):
    def at(a,b=0,c=0):return V((x+b*k,y+a*k,z+c*k))
    p.tube(at(.17),at(.438),.009*k,.009*k,BRONZE,6)
    for lo,hi,r,s,c in [(-.255,-.222,.047,.114,BRONZE),(-.223,-.19,.128,.128,COPPER),
            (-.19,-.11,.114,.144,PAPER),(-.11,.12,.144,.144,'FFE2AB'),(.12,.20,.144,.106,PAPER),
            (.19,.22,.12,.12,COPPER),(.22,.242,.123,.07,DARK)]:
        p.tube(at(lo),at(hi),r*k,s*k,c,12,smooth=False)
    for j in range(6):
        a=tau*j/6.
        p.tube(at(-.184,cos(a)*.142,sin(a)*.142),at(.197,cos(a)*.142,sin(a)*.142),.005*k,.005*k,COLUMN,4)
    p.tube(at(-.36),at(-.244),.021*k,.009*k,'BF543C',6)

def canopy(p,span,depth,base,front):
    # Concave roof section with raised eaves. Each pan and roll tile has a
    # different profile. A projecting ridge ends in a glazed round drip tile.
    n=round(span/.151)
    step=span/n
    def roof(x,t):
        return V((x, base+.31*(1.-t)**1.92+.135*(abs(x)*2/span)**4*(.55+.45*t),front-depth*(1.-t)))
    for j in range(n):
        x=-span*.5+(j+.5)*step
        a,b=x-step*.5,x+step*.5
        for i in range(4):
            u,v=i/4,(i+1)/4
            pts=[roof(a,u),roof(a,v),roof(b,v),roof(b,u)]
            p.prism(pts,(0,-.055,0),lit(TILE,.88+.13*sin(j+5*i)))
            p.tube(roof(a,u),roof(a,v)+FRONT*.012,.023,.026,lit(SLATE,1.21),7,closed=False)
            if i==3:
                p.tube(roof(a,v)-FRONT*.02,roof(a,v)+FRONT*.033,.034,.037,SLATE,9)
                p.tube(roof(a,v)+FRONT*.033,roof(a,v)+FRONT*.039,.021,.021,'67827F',9)
            if j%2==0:
                p.beam(roof(x,u)-UP*.082,roof(x,v)-UP*.082,.07,BEAM,.06)
        p.beam(roof(a,1)-UP*.092,roof(b,1)-UP*.092,.085,COLUMN,.075)
        p.beam(roof(a,1)-UP*.126+FRONT*.037,roof(b,1)-UP*.126+FRONT*.037,.014,COPPER)
    for sign in (-1,1):
        for i in range(6):
            a,b=roof(sign*span*.5,i/6),roof(sign*span*.5,(i+1)/6)
            p.beam(a,b,.088,SLATE,.066)
            p.tube(a+UP*.045,b+UP*.045,.033,.033,'778682',7)

def pot(p,x,y,z,r=.12,col=JADE):
    at=V((x,y,z))
    for lo,hi,r1,r2,c in [(0,.17,.52,.57,DARK),(.15,1.11,.6,1.,col),(1.1,1.18,1.045,1.04,lit(col,1.45)),(1.18,1.2,.89,.89,'503932')]:
        p.tube(at+UP*r*lo,at+UP*r*hi,r*r1,r*r2,c,12)
    for j in range(18):
        a=j*2.39996
        d=V((cos(a),0,sin(a)))
        side=V((-d.z,0,d.x))
        root=at+UP*r*1.18+d*.1*r
        h=r*(2.15-.08*j)
        mid=root+UP*h*.71+d*r*(.11+.043*j)
        tip=root+UP*h+d*r*(.49+.078*j)
        size=.2*r*(1.+.4*sin(j))
        pts=[root,mid+side*size,tip,mid-side*size]
        p.prism(pts,(0,.002,0),['5D8841','386E55','658F3C','48825A'][j%4])

def lobby():
    p=Part('TeaRoom')
    # Warm-lit genkan with slatted dividers, a view through to the study and a
    # sunken pale stone sill. All geometry is hidden behind the moving doors.
    p.box((0,-.12,-1.27),(3.25,.20,2.72),BEAM)
    for j in range(15):
        p.box((0,-.016,.048-.185*j),(3.18,.035,.181),lit(LARCH, .87+.11*sin(2*j)))
    p.box((0,1.28,-2.61),(3.25,2.7,.09),'DBCDAC')
    p.box((0,2.51,-1.3),(3.21,.07,2.65),BEAM)
    for side in (-1,1):
        x=side*1.58
        p.box((x,1.3,-1.345),(.065,2.64,2.64),'E8D5AE')
        for j in range(5):
            p.box((x*.97,1.26,-.17-j*.57),(.1,2.53,.1),COLUMN)
    for j in range(9):
        p.box((0,2.43,-.19-.29*j),(3.15,.095,.066),DARK)
    for j in range(19):
        x=-1.5+j*.167
        p.box((x,1.22,-2.447),(.028,2.4,.038),COLUMN)
    for j in range(9):
        p.box((0,.17+.266*j,-2.44),(3.05,.022,.038),LARCH)
    p.box((-.38,.27,-1.9),(1.84,.54,.5),BEAM)
    for j in range(5):
        p.box((-1.12+.367*j,.29,-1.63),(.347,.42,.045),LARCH)
        p.bulb((-1.12+.367*j,.33,-1.593),(.022,.022,.018),BRONZE)
    p.box((-.38,.562,-1.90),(1.91,.055,.55),DARK)
    pot(p,.07,.595,-1.855,.233)
    pot(p,1.01,.008,-1.15,.39)
    lantern(p,-.38,1.90,-.97,1.23)
    p.box((-.61,1.471,-2.31),(.576,1.445,.05),JADE)
    p.box((-.61,1.471,-2.273),(.514,1.33,.042),LIME)
    p.tube((-.61,1.68,-2.244),(-.61,1.68,-2.238),.163,.163,'C96543',28)
    for j in range(4):
        p.beam((-.85,.93+j*.16,-2.224),(-.352,1.05+j*.126,-2.224),.042,JADE,.015)
    export('vestibule',[p],(-9,-2,0))

def sunroom():
    p=Part('UnderEaves')
    # Original glasshouse remains visible above a timber portico.
    p.box((0,2.382,.073),(2.16,.124,.186),DARK)
    for s in (-1,1):
        p.box((s*.988,1.359,.033),(.19,2.022,.301),COLUMN)
        p.box((s*.916,1.359,.187),(.047,2.024,.035),LARCH)
        p.box((s*1.066,1.359,.187),(.028,2.024,.032),DARK)
        column(p,s*1.288,.814,2.22,.29,.097)
        bracket(p,s*1.288,2.492,.814,.795)
        lantern(p,s*1.62,2.356,1.135,.79)
        p.box((s*1.288,2.532,.51),(.141,.095,1.051),COLUMN)
    p.box((0,2.746,1.093),(3.93,.146,.141),BEAM)
    p.box((0,2.667,1.097),(3.96,.023,.144),JADE)
    p.box((0,2.87,1.135),(3.864,.10,.15),DARK)
    p.box((0,2.558,1.182),(1.59,.404,.07),COPPER)
    p.box((0,2.558,1.229),(1.53,.35,.042),'244947')
    for j in [-.711,.711]:
        for y in [2.42,2.694]:
            p.bulb((j,y,1.256),(.023,.023,.015),HONEY)
    canopy(p,4.04,1.447,3.006,1.344)
    # Threshold and two steps drop to the promenade.
    for j in range(3):
        h=.122*(3-j)
        p.box((0,h*.5,.424+j*.226),(3.126,h,.89),STONE)
        p.box((0,h+.013,.424+j*.226),(3.18,.029,.923),'C0B59F')
    for j in range(-8,9):
        p.box((j*.18,.398,.447),(.175,.036,.857),lit(LARCH,.89+.11*cos(j)))
    pot(p,-1.31,.148,1.219,.165)
    pot(p,1.31,.148,1.219,.165)
    export('observatory_porch',[p],(2,-2,0))

def homes():
    for i,tag in enumerate(['qing','song']):
        p=Part(tag.title()+'Engawa')
        l,r=([.735,3.665] if i==0 else [1.106,3.514])
        if i==1:
            for s in [-1,1]:
                p.box((.753*s,1.145,.028),(.109,1.96,.222),BEAM)
        for j in range(4):
            y=.155 if j<3 else .059
            p.box(((l+r)*.5,y,.176+j*.172),(r-l,.092,.167),lit(BEAM,.86+.11*cos(j)))
        for x in [l+.06,r-.06]:
            p.box((x,.075,.363),(.115,.157,.621),DARK)
            pot(p,x,.206,.305,.143 if i else .182)
        for j in range(2):
            width=(1.49 if i==0 else 2.156)+.083*j
            p.box((0,.111-.06*j,.313+.166*j),(width,.194-.095*j,.617+.005*j),'BEB7A2')
            p.box((0,.224-.117*j,.338+.166*j),(width+.032,.035,.618),lit(LARCH,1.1))
        if i==1:
            lantern(p,-1.235,1.838,.42,.966)
        export(tag+'_porch',[p],(2+5*i,-6,0))

def street():
    # Recessed vertical LED channels, horn-shaped rain cap, bronze shoe.
    p=Part('LanternPost','joinery',.005)
    for y,w,h,c in [(.055,.33,.156,STONE),(.175,.257,.097,SLATE),(.297,.201,.148,BRONZE),
                    (.381,.193,.027,COPPER),(1.175,.119,1.6,DARK),(1.886,.197,.081,JADE),
                    (1.955,.291,.068,LARCH),(2.005,.39,.04,COLUMN),(2.04,.342,.033,COPPER),
                    (2.277,.307,.456,'FFE7B4'),(2.529,.396,.046,BEAM),(2.578,.509,.054,SLATE)]:
        p.box((0,y,0),(w,h,w),c)
    for side in (-1,1):
        for axis in (-1,1):
            p.box((side*.046,1.14,axis*.053),(.015,1.417,.016),LARCH)
            p.box((side*.155,2.281,axis*.155),(.031,.459,.031),DARK)
        for u in [-.097,0,.097]:
            p.box((u,2.28,side*.158),(.013,.446,.014),BEAM)
            p.box((side*.158,2.28,u),(.014,.446,.013),BEAM)
        for y in [2.137,2.426]:
            p.box((0,y,side*.16),(.323,.021,.014),BEAM)
            p.box((side*.16,y,0),(.014,.021,.323),BEAM)
    for j in range(4):
        p.box((0,2.616+j*.026,0),(.434-.077*j,.027,.434-.077*j),lit(SLATE,1.+j*.08))
    p.box((0,2.716,0),(.133,.036,.133),COPPER)
    export('andone',[p],(-13,0,0))
    # A 1.55 m section with separate corner post to avoid duplicate geometry.
    p=Part('Balustrade','joinery',.004)
    for j in range(4):
        p.box((-.58125+.3875*j,.065,0),(.384,.147,.211),lit(STONE,1.-.08*sin(4*j)))
    p.box((0,.162,0),(1.548,.047,.224),'C4BDAC')
    p.box((0,.208,0),(1.55,.058,.099),DARK)
    p.box((0,.542,0),(1.55,.057,.087),COLUMN)
    p.box((0,.596,0),(1.552,.061,.142),LARCH)
    for j in range(11):
        x=-.632+.1264*j
        p.box((x,.378,0),(.051,.294,.053),BEAM if j%2==1 else COLUMN)
        if j%2==0:
            p.box((x,.48,0),(.056,.041,.059),JADE)
    export('rail',[p],(-12,0,0))
    p=Part('Pier','joinery',.006)
    for y,w,h,c in [(.082,.223,.2,STONE),(.407,.129,.459,COLUMN),(.612,.134,.034,JADE),
                    (.64,.154,.029,COPPER),(.685,.19,.056,SLATE),(.728,.119,.034,TILE)]:
        p.box((0,y,0),(w,h,w),c)
    export('pier',[p],(-12.8,0,0))
    p=Part('Postbox','joinery',.007)
    for y,s,c in [(.069,(.239,.157,.239),STONE),(.429,(.089,.625,.09),DARK),
              (.726,(.411,.056,.267),BRONZE),(.888,(.377,.303,.236),'AE3D31'),
              (1.037,(.406,.04,.252),COPPER),(1.071,(.46,.039,.314),JADE)]:
        p.box((0,y,0),s,c)
    for x in (-.173,.173):
        p.box((x,.887,.117),(.014,.253,.012),COPPER)
    p.box((0,.907,.121),(.331,.226,.016),'82372D')
    p.box((0,.904,.131),(.318,.212,.011),'C34737')
    p.box((0,.952,.139),(.263,.046,.009),DARK)
    p.box((0,.978,.16),(.285,.012,.059),HONEY,rotation(SIDE,14))
    p.box((0,.855,.144),(.098,.063,.011),PAPER)
    for x in (-.043,.043):
        p.beam((x,.88,.155),(0,.851,.155),.005,CLAY)
    p.bulb((.118,.834,.151),(.016,.016,.013),COPPER)
    export('letterbox',[p],(-10.45,0,0))
    p=Part('EnamelDirectory','joinery',.009)
    for side in (-1,1):
        x=side*.846
        column(p,x,0.,1.462,.0,.068)
        bracket(p,x,1.447,0.,.463)
    p.box((0,1.12,0.),(1.711,.721,.108),COLUMN)
    p.box((0,1.12,.062),(1.539,.648,.028),COPPER)
    p.box((0,1.12,.084),(1.502,.611,.024),'264B47')
    p.box((0,1.526,0.),(1.924,.097,.147),BEAM)
    p.box((0,1.621,0.),(1.96,.074,.188),DARK)
    for x in [-.681,.681]:
        for y in [.88,1.36]:
            p.bulb((x,y,.099),(.024,.024,.013),HONEY)
    canopy(p,2.332,.621,1.742,.314)
    export('town_board',[p],(-8.55,0,0))
    p=Part('BotanySign','joinery',.006)
    for x in [-.305,.305]:
        p.box((x,.391,0),(.066,.795,.066),BRONZE)
        p.box((x,.123,0),(.103,.24,.105),STONE)
    p.box((0,.79,0),(.813,.501,.083),BEAM)
    p.box((0,.79,.052),(.762,.452,.032),COPPER)
    p.box((0,.79,.074),(.739,.429,.015),'284B46')
    # A botanical line drawing in brass. The text itself is localized in game.
    p.beam((-.27,.64,.088),(-.182,.914,.088),.011,HONEY)
    for j in range(4):
        x,y=-.266+j*.018,.68+j*.058
        s=-1 if j%2==0 else 1
        p.prism([(x,y,.086),(x+s*.066,y+.013,.086),(x+s*.093,y+.063,.086),
                 (x+s*.022,y+.043,.086)],(0,0,.004),LAKE)
    p.box((0,1.053,0),(.887,.048,.2),SLATE)
    export('lab_board',[p],(-6.52,0,0))

def build():
    lobby()
    homes()
    sunroom()
    street()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'architecture.blend'),compress=True)
    (SOURCE/'architecture.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
if __name__=='__main__':
    build()
