"""Five original buildings for the eastern towns. Blender 5, metres, Y up, +Z is street.
The dimensions are tied to the existing portal aperture, not to a thumbnail.
One visible court and two pivoted screens per plot. The lounge kit, signs,
collision and interactive door areas are supplied by the live map.
"""
import sys
from pathlib import Path
from math import degrees,atan2,floor
from contextlib import contextmanager
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (OUT, SOURCE, Part, INVENTORY, UP, SIDE, FRONT, V, bpy,
                         cos,sin,sqrt,pi,tau,lit,export,rotation,random,json)
from architecture import (DARK,COLUMN,BEAM,CYPRESS,LARCH,PAPER,COPPER,BRONZE,HONEY,
                          STONE,SLATE,JADE,bracket,lantern,pot)
from harbour import orient
from market import curvetube,hoop,lozenge
from arcade import trim,lattice,planter,GLASS,MOON
from mathutils import Matrix

LIME='EDE2CB'
MINT='C4DACE'
SIENNA='894633'
MAROON='873932'
RED='B94F37'
WALNUT='5B3827'
GOLD='DCA656'
CORN='F3CA87'
SILT='998E7A'
BRICK='AB7150'
TILE='364852'
IRON='32434B'
TEAL='2A5758'
SAND='E2CEAB'
BIRCH='A77747'
OAK='814A33'

def collar(p,position,r,y,wood=BEAM,stone=True):
    x,h,z=position
    layers=[(0.,.12,1.29,1.27,STONE),(.12,.21,1.33,1.06,SILT),(.21,.27,1.,1.,BRONZE),
            (.27,.287,1.02,1.02,GOLD),(.287,y-.145,1.,.945,wood),(y-.145,y-.085,1.,1.01,TEAL),
            (y-.085,y-.061,1.,1.04,HONEY),(y-.061,y,1.1,1.17,wood)]
    for i,(a,b,u,v,c) in enumerate(layers):
        if not stone and i<3: c=wood
        p.tube((x,h+a,z),(x,h+b,z),u*r,v*r,c,12,closed=False)
    if stone:p.box((x,h+.032,z),(r*3.2,.071,r*3.2),SILT)

def beam_2d(p,x1,y1,x2,y2,z,r,c):
    p.beam((x1,y1,z),(x2,y2,z),r,c,r*.77)

def fixture(p,x,y,z,h,c):
    p.box((x,y,z),(.092,h+.15,.088),BRONZE)
    for f in (-1,1):
        p.box((x,y+f*h*.5,z+.055),(.128,.054,.135),c)
        p.box((x,y+f*(h*.5-.028),z+.054),(.102,.016,.109),GOLD)
    p.box((x,y,z+.064),(.088,h-.052,.074),MOON)
    for f in (-1,1):
        p.box((x+.044*f,y,z+.103),(.011,h,.012),BRONZE)

def panel(p,x,y,z,w,h,wood,glass=GLASS,bars=4,screen=False):
    p.box((x,y,z),(w,h,.05),glass)
    trim(p,x,y,z+.022,w,h,.064,.087,wood)
    for j in range(1,bars):
        u=x+w*(j/bars-.5)
        p.box((u,y,z+.047),(.025 if screen else .044,h,.035),BIRCH if screen else wood)
    for sign in [-1,1]:
        p.box((x,y+sign*h*.314,z+.046),(w,.048,.053),wood)
    if screen:
        for j in range(8):
            p.box((x,y+h*(j-3.5)/12,z+.053),(w,.018,.021),wood)
    else:
        for q in range(bars):
            p.box((x+w*((q+.5)/bars-.5),y+h*.408,z+.05),(.015,h*.187,.019),HONEY)

def portal(p,half,opening,timber,y0=.099):
    # Bronze runners, separate handles and a fanlight over the clear opening.
    h=opening-y0
    trim(p,0,(y0+opening)*.5,-.008,half*2+.161,h+.14,.142,.21,timber)
    p.box((0,y0*.46,.023),(half*2+.117,y0*.91,.379),STONE)
    p.box((0,y0+.009,.027),(half*2,.019,.13),GOLD)
    for s in [-1,1]:
        x=s*(half+.097)
        p.box((x,(y0+opening)*.5,.098),(.071,h+.147,.028),lit(timber,1.18))
        for y in (.25,opening-.103):
            p.box((x,y,.109),(.135,.086,.026),BRONZE)
            lozenge(p,(x,y,.125),.026,.027,GOLD)
    p.box((0,opening+.159,-.041),(half*2+.434,.28,.213),timber)
    for j in range(10):
        p.box(((j-4.5)*half/5,opening+.158,.073),(.044,.208,.026),BIRCH)
    parts=[]
    for s in [-1,1]:
        leaf=Part('ScreenWest' if s<0 else 'ScreenEast')
        x=s*half*.502
        y=y0+h*.5
        leaf.box((x,y,-.032),(half-.015,h-.011,.042),GLASS)
        trim(leaf,x,y,.004,half-.064,h-.079,.069,.093,timber)
        for k in [0.,1.]:
            dy=y0+(.23 if not k else h-.181)
            leaf.box((x,dy,.046),(half-.068,.32 if not k else .241,.029),timber)
            trim(leaf,x,dy,.068,half-.161,.228 if not k else .157,.015,.014,COPPER)
            if not k:lozenge(leaf,(x,dy,.077),.054,.072,GOLD)
        for u in (-.29,.29):
            leaf.box((x+half*u,y,.018),(.018,h-.327,.024),COPPER)
        leaf.box((x,opening-.631,.026),(half-.096,.032,.034),timber)
        for u in [-1,0,1]:
            leaf.box((x+half*.187*u,opening-.465,.036),(.015,.314,.016),BIRCH)
        grip=s*.116
        for dy in [.889,1.242]:
            leaf.tube((grip,dy,.036),(grip,dy,.123),.041,.021,BRONZE,10)
        leaf.tube((grip,.843,.108),(grip,1.287,.108),.02,.02,GOLD)
        parts.append(leaf)
    return parts

def sill(p,x,y,z,w,wood,height=.589,mini=False):
    count=max(3,round(w/(.52 if mini else .241)))
    for dy,b,t,c in [(.092,.05,.062,wood),(height-.122,.038,.056,wood),
                     (height,.059,.082,wood),(height+.035,.017,.073,CYPRESS)]:
        p.box((x,y+dy,z),(w,b,t),c)
    for j in range(count+1):
        u=x+w*(j/count-.5)
        capital=not j%max(2,count//3) or j==count
        v=.068 if capital else .032
        p.box((u,y+height*.5,z),(v,height+.123 if capital else height,v),wood)
        if capital:
            p.box((u,y+height+.075,z),(.093,.067,.093),COPPER if j%2==0 else wood)
        elif j%2:
            p.box((u,y+height*.5,z),(.124,.124,.029),LARCH,rotation(FRONT,45))

def spar(p,at,scale,wood):
    x,y,z=at
    for w,h,d,u,c in [(.26,.116,.19,.0,wood),(.461,.081,.155,.014,BIRCH),
                      (.104,.104,.55,.112,wood),(.661,.096,.12,.213,wood)]:
        p.box((x,y,z+u*scale),(w*scale,h*scale,d*scale),c)
        y+=h*scale*.78
    for side in [-1,1]:
        p.box((x+side*.222*scale,y,z+.192*scale),(.102*scale,.101*scale,.322*scale),BIRCH)

def tile_roof(p,centre,w,d,y,fall,lift,wood,slate=TILE,throat=None,spacing=.227,
              detailed=False,bells=False):
    """One rectangular hip or a deep open eave around a higher storey.
    top and bottom quads share the corner curve. The corner rises gradually,
    the main ridge remains horizontal and the front has a solid timber soffit.
    """
    h_x,h_z=w*.5,d*.5
    if throat:
        x0,z0=throat[0]*.5,throat[1]*.5
    else:
        x0,z0=max(.057,h_x-h_z+.267),.052
    for side in range(4):
        rx,rz,u,v=(h_x,h_z,x0,z0) if side%2==0 else (h_z,h_x,z0,x0)
        count=max(7,round(rx*2/spacing))
        steps=5 if detailed else 3
        with orient(p,side*pi*.5,0,0,centre):
            def at(a,t):
                # Corner height is controlled by the distance along the ridge.
                h=y+fall*(1.-t)**1.73+lift*abs(a)**3.3*(t*t*.948+.052)
                return V((a*(u+t*(rx-u)),h,v+t*(rz-v)))
            for i in range(count):
                a,b=2*i/count-1,2*(i+1)/count-1
                tone=lit(slate,1.+.19*cos(i*15.31+side))
                for m in range(steps):
                    t,f=m/steps,(m+1)/steps
                    quad=[at(a,t),at(a,f),at(b,f),at(b,t)]
                    col=lit(tone,1.+.044*sin(m*2.42+i))
                    p.face([p.point(pt,col) for pt in quad],outward=(0,1,0))
                    if f>.3 or throat:
                        p.face([p.point(pt-UP*.089,lit(wood,.72)) for pt in quad],outward=(0,-1,0))
                    if i and (detailed or m>0):
                        p.tube(at(a,t),at(a,f),.014+.013*t,.014+.013*f,
                               lit(slate,1.65),6 if detailed else 4,False)
                    if m==steps-1 and i%2:
                        p.beam(at(a,t)-UP*.102,at(a,f)-UP*.108,.067,wood,.058)
                left,right=at(a,1.),at(b,1.)
                p.beam(left-UP*.064,right-UP*.064,.115,wood,.101)
                p.beam(left-UP*.124+FRONT*.032,right-UP*.124+FRONT*.032,.021,GOLD,.042)
                if i%2==0 or detailed:
                    p.tube(left-FRONT*.027,left+FRONT*.061,.052,.043,lit(slate,1.34),8 if detailed else 5,True,False)
                    if detailed:
                        p.tube(left+FRONT*.061,left+FRONT*.069,.024,.023,COPPER,6)
            ridge=[at(1.,k/7)+UP*(.047+.111*(k/7)**6) for k in range(8)]
            curvetube(p,ridge,.084,lit(slate,1.23),7)
            curvetube(p,[t+UP*.066 for t in ridge],.021,COPPER,5)
            tip=ridge[-1]
            p.tube(tip-UP*.028,tip+UP*.133,.065,.027,lit(slate,1.49),7)
            p.bulb(tip+UP*.145,(.04,.055,.04),GOLD,7,3)
            if bells:
                q=tip-UP*.391-FRONT*.146-SIDE*.146
                p.tube(q,q+UP*.278,.009,.009,IRON,5)
                p.tube(q,q-UP*.114,.041,.092,COPPER,7)
                p.tube(q-UP*.114,q-UP*.124,.093,.093,HONEY,7)
                p.tube(q-UP*.124,q-UP*.278,.012,.012,RED,5)
                p.bulb(q-UP*.221,(.035,.041,.035),RED,5,3)
    if not throat:
        p.box((0,y+fall-.006,centre),(x0*2+.281,.151,.224),lit(slate,1.44))
        p.box((0,y+fall+.076,centre),(x0*2+.336,.039,.194),slate)
        for s in (-1,1):
            a=V((s*(x0+.087),y+fall+.078,centre))
            p.tube(a,a+UP*.142+SIDE*.077*s,.094,.04,lit(slate,1.49),8)
            p.bulb(a+UP*.18+SIDE*.083*s,(.043,.049,.043),COPPER,6,3)

def spire(p,centre,y,mult=1.):
    def q(h):return (0,y+h*mult,centre)
    for a,b,r,s,c in [(0,.16,.32,.218,TILE),(.16,.24,.235,.232,COPPER),(.24,.41,.185,.137,GOLD),
                      (.41,1.157,.08,.043,BRONZE),(1.13,1.423,.076,.009,COPPER)]:
        p.tube(q(a),q(b),r*mult,s*mult,c,12)
    for j in range(6):
        r=(.188-.017*j)*mult
        p.tube(q(.412+j*.127),q(.471+j*.127),r,r*.66,GOLD,12)
    p.bulb(q(1.456),(.055*mult,.066*mult,.055*mult),CORN)

def face_context(p,side,y,w,d,offset=0):
    away=V((0.,y,-d*.5))+V((sin(pi*.5*side),0.,cos(pi*.5*side)))*((d if side%2==0 else w)*.5+offset)
    return orient(p,side*pi*.5,*away)

def output(name,p,leaves,half,h,w,d,location):
    export(name,[p]+leaves,location)
    # Leave the readable per-asset names in GLB. Prefix them in the library.
    for ob in bpy.context.selected_objects:
        ob.name=name+' / '+ob.name
    meta=dict(opening=[-half,half,.099,h],footprint=[-w/2,w/2,-d],
              triangles=INVENTORY[name]['triangles'],paint='joinery')
    (OUT/(name+'.json')).write_text(json.dumps(meta,indent=2)+'\n')

def solid(p,w,d,y,high,half,h,wall):
    for s in [-1,1]:
        p.box((s*(w*.25+half*.5),y+high*.5,-.089),(w*.5-half,high,.163),wall)
        p.box((s*(w*.5-.077),y+high*.5,-d*.5),(.153,high,d),wall)
        p.box((s*(w*.25+half*.5),y+.11,-.099),(w*.5-half,.22,.276),SILT)
        p.box((s*w*.5,y+.103,-d*.5),(.137,.206,d),SILT)
    p.box((0,y+high*.5,-d+.076),(w,high,.154),wall)
    p.box((0,y+(h+high)*.5,-.073),(2*half,high-h,.14),wall)
    p.box((0,y+high-.052,-d*.5),(w,.11,d),wood_base(w))
    p.box((0,y-.069,-d*.5),(w+.21,.152,d+.127),SILT)

def wood_base(w):
    return OAK if w<6 else WALNUT

def pagoda():
    # Five storeys, shrinking terraces and a finial. Open timber railings,
    # white lime walls, vermilion columns and bronze wind bells.
    p=Part('Court')
    w,d=5.92,5.49
    zc=-d*.5
    hw,h=.811,2.281
    solid(p,w,d,0,3.322,hw,h,'E7DAC1')
    doors=portal(p,hw,h,COLUMN)
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,0,w,d):
            p.box((0,2.919,.005),(span+.167,.183,.194),MAROON)
            p.box((0,2.815,.015),(span+.149,.044,.156),COPPER)
            for j,x in enumerate([-.472*span,-.2*span,.2*span,.472*span]):
                if not a%2 or j in (1,2):
                    collar(p,(x,0,.067),.122,2.934,SIENNA)
                if a==0:bracket(p,x,2.958,.037,1.04)
                else:spar(p,(x,2.973,.087),1.07,SIENNA)
            for x in (-.334*span,.334*span):
                panel(p,x,1.557,.027,span*.166,1.631,WALNUT,GLASS,7,True)
                trim(p,x,1.557,.067,span*.182,1.784,.048,.061,BIRCH)
                p.box((x,.643,.076),(span*.195,.083,.196),STONE)
            if a:
                panel(p,0,1.54,.057,span*.211,1.722,COLUMN,GLASS,7,True)
            else:
                for s in [-1,1]:
                    fixture(p,1.159*s,1.884,.21,.68,TEAL)
    tile_roof(p,zc,w+1.518,d+1.518,3.317,.815,.371,MAROON,TILE,(4.216,3.906),.221,True,True)
    last=0
    for level in range(5):
        rw=w-1.462-level*.51
        rd=d-1.39-level*.462
        y=3.989+level*2.362
        span_y=1.945
        p.box((0,y+span_y*.5,zc),(rw,span_y,rd),LIME)
        p.box((0,y-.021,zc),(rw+.812,.165,rd+.812),SIENNA)
        p.box((0,y+.048,zc),(rw+.829,.039,rd+.829),CYPRESS)
        for a in range(4):
            span=rw if not a%2 else rd
            z=(rd if not a%2 else rw)*.5
            with orient(p,pi*.5*a,0,y,zc):
                panel(p,0,.946,z+.028,span*.476,1.424,COLUMN,GLASS,4 if level<3 else 3)
                for q in (-1,1):
                    p.box((q*span*.251,.96,z+.041),(.101,1.774,.122),MAROON)
                    if not a%2:
                        collar(p,(q*(span*.5-.013),.041,z),.099,1.563,SIENNA,False)
                    spar(p,(q*(span*.5-.061),1.571,z),1.16,SIENNA)
                p.box((0,1.524,z+.041),(span+.2,.151,.169),MAROON)
                p.box((0,1.641,z+.075),(span+.24,.037,.168),COPPER)
                sill(p,0,.096,z+.317,span+.61,SIENNA,.549,True)
        cap=level==4
        tile_roof(p,zc,rw+1.954,rd+1.954,y+1.943,1.093 if cap else .562,
                  .386 if cap else .282,MAROON,TILE,None if cap else (rw-.72,rd-.689),
                  .286 if cap else .363,False,cap or level==1)
        last=y+1.943+1.093
    spire(p,zc,last,1.13)
    output("pagoda",p,doors,hw,h,w,d,(0.,0.,0.))

def guildhall():
    p=Part('Court')
    # A plaster tearoom with an open circular reveal and two portholes.
    w,d=4.53,3.897
    hw,h=.773,2.105
    solid(p,w,d,0,3.02,hw,h,MINT)
    doors=portal(p,hw,h,'714433')
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,0,w,d):
            p.box((0,2.68,.061),(span+.125,.183,.196),COLUMN)
            p.box((0,2.556,.053),(span-.047,.033,.119),GOLD)
            for x in (-span*.471,-span*.239,span*.239,span*.471):
                if a<2:bracket(p,x,2.683,.052,.872)
                else:spar(p,(x,2.733,.048),.893,COLUMN)
            if not a%2:
                for s in [-1,1]:
                    collar(p,(s*span*.478,0,.031),.086,2.66,COLUMN)
            if not a:
                # The lower arc is deliberately open under both door leaves.
                # Pull the circle forward of its frame and cut the sill flush.
                for radius,dye,depth,z in [(1.375,COLUMN,.075,.096),(1.307,BIRCH,.031,.145),(1.429,TEAL,.019,.125)]:
                    path=[V((cos((i/40*1.446-.223)*pi)*radius,1.115+sin((i/40*1.446-.223)*pi)*radius,z)) for i in range(41)]
                    curvetube(p,path,depth,dye,9)
                for s in [-1,1]:
                    x=1.744*s
                    centre=V((x,1.484,.039))
                    p.tube(centre,centre+FRONT*.023,.305,.304,GLASS,24)
                    hoop(p,centre+FRONT*.053,.325,.041,COLUMN,24)
                    hoop(p,centre+FRONT*.057,.256,.013,HONEY,22)
                    for j in range(6):
                        angle=tau*j/6
                        p.tube(centre+FRONT*.068,centre+FRONT*.068+.309*(sin(angle)*SIDE+cos(angle)*UP),.012,.015,COPPER,6)
                    p.bulb(centre+FRONT*.069,(.059,.059,.026),GOLD)
                    lantern(p,s*1.123,1.983,.372,.713)
                    p.beam((s*1.123,2.296,.41),(s*1.123,2.296,-.037),.044,BEAM)
            else:
                for s in [-1,1]:
                    panel(p,s*span*.213,1.46,.044,span*.261,1.66,WALNUT,GLASS,4,False)
                p.box((0,.528,.044),(span,.074,.184),COLUMN)
    tile_roof(p,-d*.5,w+1.22,d+1.22,2.959,1.572,.355,COLUMN,'2B5250',None,.162,True,True)
    spire(p,-d*.5,4.56,.478)
    output('guildhall',p,doors,hw,h,w,d,(9.,0.,0.))

def awning(p,x,y,span,cloth,scallop=False):
    stripes=11 if scallop else 5
    for i in range(stripes):
        dye=cloth if not scallop or not i%2 else 'F4DFB9'
        width=span/stripes
        u=x+span*((i+.5)/stripes-.5)
        track=[(y,.086),(y-.034,.264),(y-.166,.478),(y-.329,.66)]
        for (a,z),(b,w) in zip(track,track[1:]):
            p.beam((u,a,z),(u,b,w),width,dye,.024)
        p.box((u,y-.411,.662),(width,.169,.028),dye)
        if scallop:
            p.bulb((u,y-.486,.662),(.49*width,.038,.013),dye,6,4)
        else:
            p.box((u,y-.478,.682),(width,.027,.014),GOLD)
    for s in [-1,1]:
        a=x+s*span*.44
        p.tube((a,y-.694,.051),(a,y-.352,.625),.016,.016,BRONZE,6)

def vine(p,x,y,z,drop,seed):
    rng=random.Random(seed)
    prev=V((x,y,z))
    for j in range(8):
        q=V((x+.058*sin(1.74*j),y-(j+1)*drop/8,z+.02*cos(j)))
        p.tube(prev,q,.011,.008,'466439',5,False)
        a=-1 if j%2 else 1
        point=q+SIDE*a*.065+FRONT*.03
        p.bulb(point,(.079,.052,.023),rng.choice(['4F702D','648739','87A74F']),6,3,.08,j,.31)
        if rng.random()<.36:
            p.bulb(point+FRONT*.03,(.032,.039,.019),rng.choice(['FBA282','E9747C','FFEAB2']),5,3)
        prev=q

def loggia():
    p=Part('Court')
    w,d=4.85,3.91
    hw,h=.732,2.067
    solid(p,w,d,0,3.019,hw,h,'EDCFA9')
    doors=portal(p,hw,h,BEAM)
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,0,w,d):
            for x in [-.47*span,-.179*span,.179*span,.47*span]:
                if not a%2 or abs(x)<.2*span: collar(p,(x,0,.035),.091,2.79,COLUMN)
            if a:panel(p,0,1.404,.023,span*.232,1.543,OAK)
            for s in (-1,1):
                x=s*.322*span
                panel(p,x,1.339,.029,span*.222,1.813,WALNUT,GLASS,4)
                p.box((x,.352,.09),(span*.246,.08,.176),LARCH)
                if not a:
                    awning(p,x,2.575,1.289,'DE8B6A',True)
                    fixture(p,s*span*.467,1.783,.179,.506,BRONZE)
                    p.box((x,1.213,.086),(span*.215,.023,.022),GOLD)
            p.box((0,2.814,.07),(span+.036,.192,.219),COLUMN)
            p.box((0,2.731,.091),(span,.031,.178),BIRCH)
    # Balcony underside, three individually detailed shuttered bays, flowers
    # and vines below the rail. Leave the centre above the door clear.
    p.box((0,2.877,.339),(w+.35,.154,.894),OAK)
    p.box((0,2.983,.339),(w+.32,.064,.866),LARCH)
    p.box((0,2.932,.784),(w+.39,.047,.052),CYPRESS)
    for i in range(17):
        x=(i-8)*w/16
        p.box((x,2.774,.374),(.074,.106,.872),COLUMN)
        p.box((x,2.774,.809),(.053,.063,.024),GOLD)
    sill(p,0,3.024,.729,w+.178,BEAM,.711)
    for s in [-1,1]:
        x=s*w*.513
        with orient(p,s*pi/2,x,0,.351): sill(p,0,3.024,0.,.719,BEAM,.711)
        p.beam((s*w*.464,2.316,.145),(s*w*.464,2.78,.69),.071,COLUMN)
        lantern(p,s*w*.174,2.211,.561,.79)
    p.box((0,4.113,-d*.5),(w,2.284,d),LIME)
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,3.033,w,d):
            for i in range(3):
                x=span*(i-1)*.306
                panel(p,x,.974,.036,span*.201,1.71,OAK,GLASS,3)
                for s in (-1,1):
                    u=x+span*s*.121
                    p.box((u,1.029,.112),(.081,1.967,.141),BEAM)
                    if not a:
                        for k in [-1,0,1]:
                            p.box((u+.042*k,1.041,.193),(.019,1.643,.038),BIRCH)
                if not a:
                    planter(p,x,.602,.794,.68,i+5)
                    for s in [-1,1]:
                        vine(p,x+s*.156,.682,.891,.378+.397*abs(sin(1.5*i+s*.541)),201+i+s)
            if not a%2:
                for s in (-1,1):
                    p.box((s*span*.485,1.081,.033),(.167,2.183,.196),COLUMN)
            p.box((0,2.008,.042),(span+.186,.167,.208),OAK)
            for x in (-.453*span,-.158*span,.158*span,.453*span):
                if a==0:bracket(p,x,2.059,.119,.94)
                else:spar(p,(x,2.046,.027),.975,COLUMN)
    tile_roof(p,-d*.5,w+1.26,d+1.552,5.427,1.119,.217,COLUMN,'3E4E5A',None,.198,True)
    output('loggia',p,doors,hw,h,w,d,(16.5,0.,0.))

def corner(p,x,z,theta,r,h0,h1,dye,rim=0):
    # One quarter of the curved curtain wall. Shared normals keep the
    # clouds continuous across the radius even at a very oblique angle.
    strip=[]
    for i in range(7):
        t=theta+i*pi/12
        a=x+r*sin(t)
        b=z+r*cos(t)
        strip.append([p.point((a,h,b),dye) for h in (h0,h1)])
        if i:
            p.face([strip[-2][0],strip[-1][0],strip[-1][1],strip[-2][1]],
                   smooth=True,outward=(sin(t),0,cos(t)))
    if rim:
        for i in range(6):
            t,u=theta+i*pi/12,theta+(i+1)*pi/12
            p.prism([V((x+sin(s)*k,h1,z+cos(s)*k))
                     for k,s in [(r,t),(r,u),(r-rim,u),(r-rim,t)]],(0,h0-h1,0),dye)

def curtain(p,w,d,r,base,floors,storey,sash,bronze,shop):
    # Full-height window bays with a ceramic belt course at every storey.
    glass='49889F' if shop else '4087A2'
    length=floors*storey
    for a in range(4):
        side=(w if not a%2 else d)-r*2
        n=max(5,round(side/(.747 if shop else .586)))
        with face_context(p,a,base,w,d):
            p.box((0,length*.5,-.04),(side,length,.061),glass)
            for i in range(n+1):
                u=side*(i/n-.5)
                k=(i%3==0 or i in [0,n])
                p.box((u,length*.5,.017),(.059 if k else .028,length+.07,.089 if k else .064),sash if k else BRONZE)
                if k:p.box((u,length*.5,.071),(.028,length,.016),bronze)
            for j in range(floors+1):
                yy=j*storey
                p.box((0,yy-.068,-.029),(side,.226,.137),STONE if not shop else IRON)
                p.box((0,yy,.029),(side,.087,.204),LIME if not shop else BIRCH)
                p.box((0,yy+.046,.079),(side,.026,.116),bronze)
                if j<floors:
                    p.box((0,yy+storey*.714,.019),(side,.028,.078),sash)
                    if shop:
                        p.box((0,yy+.021,.162),(side+.224,.079,.448),TIMBER_EDGE)
                        p.box((0,yy+.059,.351),(side+.251,.018,.128),GOLD)
                        if a==0:
                            for u in [-side*.363,0.,side*.363]:
                                p.box((u,yy+.198,.079),(.111,storey*.669,.081),OAK)
                                p.box((u,yy+.417,.213),(.044,.111,.285),BIRCH)
                                if j%2==1:planter(p,u,yy+.178,.255,.611,j+64)
    for k in range(4):
        x=(w*.5-r)*[1,1,-1,-1][k]
        z=-d*.5+(d*.5-r)*[1,-1,-1,1][k]
        theta=k*pi*.5
        corner(p,x,z,theta,r,base,base+length,glass)
        for j in range(floors+1):
            y=base+j*storey
            corner(p,x,z,theta,r+.042,y-.146,y+.013,sash)
            corner(p,x,z,theta,r+.13,y-.035,y+.039,LIME if not shop else HONEY)
            if shop:corner(p,x,z,theta,r+.4,y+.007,y+.066,BIRCH,.29)
        for t in [theta+pi/6,theta+pi/3]:
            p.box((x+(r+.031)*sin(t),base+length*.5,z+(r+.031)*cos(t)),
                  (.042,length,.056),bronze,rotation(UP,degrees(t)))

TIMBER_EDGE='664231'
def pavilion(p,w,d,y,h,col,slate):
    # A planted, recessed top floor behind an open timber colonnade.
    p.box((0,y+h*.438,-d*.5),(w-1.123,h*.987,d-1.224),GLASS)
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,y,w,d):
            p.box((0,h-.48,-.071),(span+.231,.205,.23),col)
            p.box((0,h-.572,.025),(span+.206,.039,.097),HONEY)
            sill(p,0,.042,.019,span,col,.554,True)
            n=max(4,round(span/1.643))
            for k in range(n+1):
                x=(k/n-.5)*(span-.198)
                if not a%2 or (k>0 and k<n):
                    collar(p,(x,.033,-.079),.079,h-.431,col,False)
                if not a:bracket(p,x,h-.437,-.038,.903)
                else:spar(p,(x,h-.476,-.059),.976,col)
                if k<n and (k%2==0 or a==0):
                    planter(p,x+span*.5/n,.519,.017,.811,k+a*65)
        if a%2==0:
            for s in [-1,1]:
                x=s*(w-.238)*.5
                z=-.089 if a==0 else -d+.089
                p.box((x,y+h-.362,z),(.323,.227,.317),BIRCH)
    tile_roof(p,-d*.5,w+1.739,d+1.739,y+h,1.677,.425,col,slate,None,.25,True,True)

def crane():
    p=Part('Court')
    w,d=7.287,6.216
    hw,h=.957,2.582
    doors=portal(p,hw,h,WALNUT)
    base=4.209
    solid(p,w,d,0,base,hw,h,'D7C8A7')
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,0,w,d):
            p.box((0,base-.172,.049),(span+.167,.214,.209),LIME)
            for i in [-1,1]:
                x=i*span*.451
                p.box((x,(base-.127)*.5,.028),(.398,base-.127,.371),LIME)
                trim(p,x,1.92,.227,.266,3.446,.023,.029,SILT)
                u=i*span*.294
                panel(p,u,2.035,.052,span*.188,3.621,BRONZE,'4886A4',3)
                if a==0:
                    p.box((u,.206,.254),(1.187,.325,.417),LIME)
                    planter(p,u,.403,.227,1.073,int(u))
                else:
                    p.box((i*span*.159,2.024,.082),(.254,3.892,.205),LIME)
            if a:panel(p,0,2.036,.063,span*.235,3.671,BRONZE,'508496',4)
            else:
                for s in [-1,1]:
                    x=s*1.231
                    collar(p,(x,0,.249),.118,3.083,COLUMN)
                    bracket(p,x,3.016,.212,.944)
                    fixture(p,x,1.582,.371,.856,BRONZE)
                p.box((0,3.036,.126),(2.601,.187,.267),WALNUT)
    with orient(p,0,0,0,.327):
        tile_roof(p,0.,3.793,1.363,3.451,.673,.172,COLUMN,'464F58',None,.124,True)
    curtain(p,w,d,.558,base,7,1.839,IRON,'D5A96A',False)
    pavilion(p,w,d,base+7*1.839,2.739,'795237','354555')
    output('crane',p,doors,hw,h,w,d,(27.,0.,0.))

def emporium():
    # Layered glazed galleries, flower boxes, pine-green awnings and a gable
    # on the top floor. The cornices are outside the original collision.
    p=Part('Court')
    w,d=8.878,6.71
    hw,h=1.126,2.764
    doors=portal(p,hw,h,WALNUT)
    y0=3.942
    solid(p,w,d,0,y0,hw,h,SAND)
    for a in range(4):
        span=w if not a%2 else d
        with face_context(p,a,0,w,d):
            for x in (-span*.482,-span*.18,span*.18,span*.482):
                if not a%2 or abs(x)<.25*span:collar(p,(x,0,.101),.159,3.336,SIENNA)
                if a==0:bracket(p,x,3.308,.142,1.05)
                else:spar(p,(x,3.306,.117),1.111,COLUMN)
                fixture(p,x,1.903,.272,.664,BRONZE)
            for x in [-.331*span,.331*span]:
                for s in [-1,1]:
                    u=x+s*.064*span
                    ww=.102*span
                    panel(p,u,1.49,.027,ww,2.41,WALNUT,GLASS,2)
                    panel(p,u,3.056,.057,ww,.444,TEAL,GLASS,3)
                    p.box((u,.244,.097),(ww+.064,.107,.233),STONE)
                    if not a:
                        awning(p,u,2.752,.117*span,'326F5D')
                        p.box((u,.69,.108),(ww*.819,.089,.098),BRONZE)
                        for j in [-1,0,1]:
                            u2=u+ww*.236*j
                            p.tube((u2,.713,.096),(u2,.923+.087*(j==1),.096),.072,.081,
                                   [MOON,'4C8782','E5964E'][j+1],8)
            if a:
                panel(p,0,1.87,.045,span*.276,2.972,COLUMN,GLASS,4)
            else:
                p.box((0,3.305,.085),(3.26,.245,.26),MAROON)
                for s in [-1,1]:
                    bracket(p,s*1.327,3.261,.423,.809)
                    lantern(p,s*1.298,2.424,.453,1.048)
            p.box((0,3.721,.027),(span+.314,.172,.317),LIME)
            p.box((0,3.873,.112),(span+.51,.144,.321),COLUMN)
            p.box((0,3.972,.231),(span+.564,.052,.187),HONEY)
            sill(p,0,3.995,.258,span+.453,SIENNA,.632)
            if not a:
                for x in [-3.3,-1.21,1.21,3.3]:
                    planter(p,x,4.32,.296,.88,floor(x*4.1))
    floor_h=1.849
    with orient(p,0,0,0,-.289):
        curtain(p,w-.525,d-.578,.31,y0,4,floor_h,BEAM,GOLD,True)
        y=y0+floor_h*4
        pavilion(p,w-.525,d-.578,y,2.417,COLUMN,'364955')
        p.box((0,y+.873,.041),(2.568,2.389,.149),MAROON)
        panel(p,0,y+1.07,.143,2.195,1.829,COLUMN,GLASS,6)
        for s in [-1,1]:
            collar(p,(s*1.294,y,.36),.097,2.2,MAROON)
            bracket(p,s*1.287,y+2.11,.345,.851)
            beam_2d(p,0,y+3.591,s*1.647,y+2.33,.347,.173,COLUMN)
            beam_2d(p,0,y+3.373,s*1.181,y+2.428,.41,.069,HONEY)
            # Shingled gable, with a concave silhouette on either side.
            def point(t,z):return V((s*1.657*t,y+2.379+1.28*(1.-t)**1.278,z))
            for j in range(7):
                a,b=j/7.,(j+1)/7.
                p.prism([point(a,.766),point(b,.766),point(b,-1.819),point(a,-1.819)],(0,-.099,0),TILE)
                p.beam(point(a,.787)-UP*.069,point(b,.787)-UP*.069,.114,COLUMN)
                for m in range(12):
                    z=.762-m*.195
                    p.tube(point(a,z),point(b,z),.027,.027,'596977',6,False)
        p.prism([(-1.53,y+2.306,.177),(0,y+3.547,.177),(1.53,y+2.306,.177)],(0,0,-.129),SIENNA)
        hoop(p,(0,y+2.701,.242),.287,.044,HONEY,20)
        lozenge(p,(0,y+2.701,.249),.18,.212,CORN)
    output('emporium',p,doors,hw,h,w,d,(40.,0.,0.))

def build():
    for build_one in (pagoda,guildhall,loggia,crane,emporium):
        build_one()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'landmarks.blend'),compress=True)
    (SOURCE/'landmarks.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
if __name__=='__main__':build()
