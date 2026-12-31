"""Original study of three places along a coastal footpath. Y is up.
Build with Blender -b --factory-startup -P art/coast/headland.py.
"""
import sys,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (bpy,SOURCE,INVENTORY,Part,V,UP,SIDE,FRONT,
                         pi,tau,cos,sin,sqrt,lit,random,export,rotation)
from architecture import (DARK,COLUMN,BEAM,CYPRESS,LARCH,PAPER,SLATE,TILE,CLAY,
                          COPPER,BRONZE,HONEY,LIME,STONE,JADE,LAKE,column,bracket,lantern,canopy,pot)
from market import curvetube
OYSTER='F9E9C9'
ASH='919B98'
JADE='17665E'
LOAM='54362B'
PINE='1C4541'
CINNABAR='A4472E'
MELON='F2AB4A'
BONE='F2D7A1'
BLUE='50BEB7'

def circle_gate():
    p=Part('Moon aperture')
    mid=1.255
    r=1.94
    wall=3.58
    def at(t,R,depth):return (R*cos(t),mid+R*sin(t),depth)
    low=-.69
    high=pi-low
    for j in range(48):
        a=low+(high-low)*j/48
        b=low+(high-low)*(j+1)/48
        for radius,thick,depth,col in [(r,.228,.68,STONE),(r-.03,.081,.746,SLATE),
                     (r+.059,.088,.725,lit(ASH,.91+.12*cos(j*5))),
                     (r+.146,.025,.684,COPPER),(r+.181,.073,.726,PINE)]:
            gap=.0017 if col!=STONE else 0.
            pts=[at(a+gap,radius,-depth/2),at(b-gap,radius,-depth/2),at(b-gap,radius+thick,-depth/2),at(a+gap,radius+thick,-depth/2)]
            p.prism(pts,(0,0,depth),col)
        u,v=at(a,r+.18,-.298),at(b,r+.18,-.298)
        if a>=0. and b<=pi:
            cap=[u,v,(v[0],wall,-.298),(u[0],wall,-.298)]
        elif b<pi/2:
            cap=[u,v,(2.38,v[1],-.298),(2.38,u[1],-.298)]
        else:
            cap=[u,v,(-2.38,v[1],-.298),(-2.38,u[1],-.298)]
        p.prism(cap,(0,0,.596),OYSTER)
    for s in [-1.,1.]:
        p.box((s*2.69,wall*.5,0),(1.218,wall,.605),OYSTER)
        p.box((s*2.2,1.37,0),(.365,.31,.597),OYSTER)
        for j in range(3):
            p.box((s*2.512,.072+j*.144,0),(1.647,.129,.7),lit(ASH,.87+.12*j))
        p.box((s*2.498,.495,0),(1.686,.082,.73),SLATE)
        for side in [-1,1]:
            lantern(p,s*2.484,2.48,side*.58,1.53)
            p.box((s*2.49,3.177,side*.561),(.163,.19,.816),BEAM)
        for x in [s*3.127,s*2.947]:
            p.box((x,1.961,0),(.083,2.79,.647),CYPRESS)
        p.box((s*3.517,1.39,0),(.21,2.916,.768),COLUMN)
    for y,size,c in [(3.496,(7.023,.212,.81),COLUMN),(3.64,(7.316,.152,.91),JADE),(3.702,(7.5,.075,1.009),CYPRESS)]:
        p.box((0,y,0),size,c)
    for side in [-1,1]:
        for x in [-2.988,-1.62,1.62,2.988]:
            bracket(p,x,3.384,side*.434,.844)
    # Two slopes around a single tiled ridge.
    canopy(p,7.66,.804,3.768,.804)
    before=len(p.vertices)
    canopy(p,7.66,.804,3.768,.804)
    p.vertices[before:]=[(-x,-y,z) for (x,y,z) in p.vertices[before:]]
    p.tube((-3.86,4.071,0),(3.86,4.071,0),.082,.082,SLATE,10)
    for side in [-1.,1.]:
        x=side*3.753
        p.bulb((x,4.112,0),(.111,.16,.113),SLATE)
        p.bulb((x,4.291,0),(.072,.073,.073),COPPER)
        pot(p,side*3.336,.006,.82,.264,JADE)
    export("moon_gate",[p],(0,0,0))

def dx(a,r,y):
    return V((r*cos(a),y,r*sin(a)))

def summer_house():
    p=Part('Eight sided gallery')
    # Octagonal stone platform with timber inlay.
    for y,h,r,c in [(-.81,.696,3.21,'857B70'),(-.136,.133,3.4,ASH),(-.005,.074,3.23,'D3AE82'),(.069,.021,3.072,CYPRESS)]:
        p.tube((0,y,0),(0,y+h,0),r,r,c,8,True,False)
    step=pi*.25
    for j in range(8):
        a=(j+.5)*step
        b=a+step
        q=dx(a,2.324,.098)
        x,y,z=q
        column(p,x,z,2.83,.067,.107)
        bracket(p,x,2.739,z,1.22)
        for t,span,c,R in [(2.526,.136,COLUMN,2.33),(2.73,.278,CINNABAR,2.326),
                     (2.852,.079,MELON,2.347),(2.993,.196,JADE,2.34),(3.092,.082,HONEY,2.56)]:
            p.beam(dx(a,R,t),dx(b,R,t),span,c)
        for off in [-.15,.15]:
            p.beam(q+UP*2.023,dx(a+off,2.318,2.52),.086,COLUMN)
        if j%2:lantern(p,x*1.232,2.47,z*1.232,1.37)
        if j in [0,2,4,6]:
            for h,w,radius,paint in [(.46,.43,2.147,LARCH),(.89,.118,2.33,COLUMN),(.955,.032,2.33,MELON)]:
                p.beam(dx(a,radius,h),dx(b,radius,h),w,paint,.085)
            for k in range(1,8):
                v=dx(a,2.33,0).lerp(dx(b,2.33,0),k/8)
                p.box((v.x,.497,v.z),(.06,.87,.06),BEAM)
        def roof(t,v):
            edge=dx(a,3.516,0).lerp(dx(b,3.516,0),t)
            return edge*(.068+.932*v)+UP*(3.202+1.738*(1-v)**2.13+.219*(abs(t-.5)*2)**4*v**3)
        strips=15
        for r in range(5):
            first=r*.2
            last=(r+1)*.2
            for k in range(strips):
                left,right=k/strips,(k+1)/strips
                u,v=roof(left,first),roof(left,last)
                p.prism([u,v,roof(right,last),roof(right,first)],(0,-.054,0),lit(TILE,.82+.212*cos(k+j*4)))
                p.tube(u,v,.021,.033,SLATE,6,False)
                if k==0:
                    p.tube(u+UP*.062,v+UP*.062,.098,.098,PINE,10)
                    p.tube(u+UP*.143,v+UP*.144,.025,.036,COPPER,6)
                if r==4:
                    p.beam(v-UP*.109,roof(right,last)-UP*.109,.132,BEAM)
                    p.tube(v,v+(v-u).normalized()*.071,.056,.053,SLATE,8)
        p.tube(dx(a,3.526,3.352),dx(a,3.753,3.65),.088,.054,JADE,9)
        p.bulb(dx(a,3.779,3.67),(.061,.072,.061),MELON)
        p.beam(dx(a,.334,4.49),dx(a,2.39,3.079),.124,BEAM)
    for a,b,r,s,c in [(4.84,4.98,.43,.43,PINE),(4.98,5.133,.362,.146,JADE),
                     (5.12,5.156,.19,.19,BRONZE),(5.14,5.412,.154,.035,SLATE)]:
        p.tube((0,a,0),(0,b,0),r,s,c,12)
    p.bulb((0,5.42,0),(.1,.17,.1),COPPER)
    lantern(p,0,2.823,0,1.845)
    p.tube((0,3.214,0),(0,4.851,0),.029,.035,DARK,8)
    export("listening_pavilion",[p],(12,0,0))

def ledger():
    p=Part('Seal box')
    for y,w,d,h,c in [(.052,.721,.573,.112,STONE),(.167,.646,.532,.119,ASH),(.595,.503,.394,.783,JADE),(.95,.618,.462,.079,COPPER),
                      (1.014,.693,.518,.088,BEAM),(1.084,.736,.55,.101,LARCH)]:
        p.box((0,y,0),(w,h,d),c)
    for s in [-1.,1.]:
        for z in [-.182,.182]:
            p.box((s*.231,.629,z),(.071,.868,.071),COLUMN)
        for i in range(4):
            p.tube((s*.208,.29+i*.175,.21),(s*.208,.29+i*.175,.235),.012,.012,COPPER,6)
    for y,r,c in [(1.143,.204,BRONZE),(1.168,.184,CINNABAR),(1.191,.089,DARK)]:
        p.tube((0,y-.014,0),(0,y+.021,0),r,r,c,24)
    p.tube((0,1.197,0),(0,1.314,0),.049,.071,LOAM,14)
    p.bulb((0,1.356,0),(.086,.086,.086),COPPER,13)
    p.ring((0,.653,.22),.144,.026,.016,MELON,32)
    p.box((0,.648,.23),(.132,.132,.017),MELON,rotation('Z',45.))
    p.box((0,.648,.244),(.064,.064,.018),JADE,rotation('Z',45.))
    export("seal_station",[p],(18,0,0))

def naturalist():
    for j,colour in enumerate(['F3B537','66C5DD','F5866D']):
        p=Part('Forewing')
        pts=[(.002,.002,.012),(.046,.009,.042),(.073,.013,.046),(.059,.006,.008),(.038,.005,-.004),(.047,.01,-.019),(.037,.007,-.042),(.013,.002,-.035),(.004,.002,-.017)]
        p.face([p.point(co,LOAM) for co in pts])
        for i in range(len(pts)):
            b=V((.021,.004,.0))
            tri=[b,b.lerp(V(pts[i-1]),.845),b.lerp(V(pts[i]),.845)]
            p.face([p.point(v+UP*.0013,lit(colour,1.125 if i%2 else .876)) for v in tri])
            p.face([p.point(v-UP*.0013,lit(colour,.784)) for v in tri])
        for k in range(3):
            p.bulb((.042+k*.008,.0104+.0018*k,.032),(.003,.003,.003),PAPER,5,3)
        p.tube((0,0,-.022),(0,0,.022),.002,.0038,LOAM,6)
        export('butterfly_'+str(j),[p],(20+j,0,0))
    p=Part('Swallow')
    p.bulb((0,0,0),(.054,.061,.145),'FAF6E1',8,4)
    p.bulb((0,.018,.101),(.042,.043,.061),PINE,7,4)
    p.tube((0,.01,.157),(0,-.001,.197),.023,.003,'935929',5)
    for s in [-1.,1.]:
        p.tube((s*.022,0,-.087),(s*.088,.013,-.235),.035,.007,PINE,5)
    export('skylark',[p],(24,0,0))
    p=Part('Feathers')
    for a,b,c,d,col in [((0,0,.089),(.195,.074,.04),(.188,.054,-.087),(.013,0,-.078),PINE),((.195,.074,.04),(.36,.032,-.07),(.227,.054,-.101),(.188,.054,-.087),'37494B')]:
        p.prism([a,b,c,d],(0,-.014,0),col)
    export('flight_feathers',[p],(25,0,0))

if __name__=='__main__':
    circle_gate()
    summer_house()
    ledger()
    naturalist()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'headland.blend'),compress=True)
    (SOURCE/'headland.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
