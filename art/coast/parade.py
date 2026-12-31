"""Attached galleries of Celadon and the five city gates.
All x coordinates are relative to the native doorway, not to the street
block's centre. Small shop exhibits are separate to allow independent LOD.
"""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from landmarks import (SOURCE,OUT,INVENTORY,Part,UP,SIDE,FRONT,V,bpy,export,rotation,random,json,
                       sin,cos,pi,tau,lit,DARK,BEAM,OAK,BIRCH,COLUMN,CYPRESS,MAROON,JADE,
                       LIME,HONEY,GOLD,STONE,SILT,BRONZE,BRICK,TEAL,IRON,TILE,GLASS,CORN,
                       MOON,SAND,LARCH,portal,orient,fixture,trim,panel,collar,sill,tile_roof,
                       awning,spar,lantern,bracket,planter,hoop,pot,curvetube,lozenge)

# id: nominal width, depth, door offset as fraction of width, frontage colours, detail
BLOCKS={
    'row_twin':(7.46,5.87,.38,'EEE1C7','774035','416958','turn'),
    'row_jade':(4.55,4.06,.26,'D6E1C9','653D2E','327D79','plants'),
    'row_wheat':(4.36,4.24,.25,'FFDC9F','794431','D47C4C','grain'),
    'row_rose':(4.92,4.81,.0,'F6DEC3','7B412D','AF5549','balcony'),
    'row_court':(5.98,6.4,.0,'E5DCC6','634033','376273','turn'),
    'row_book':(4.88,4.78,.0,'E2E5CA','534332','3B756F','screen'),
}
THEMES=['','toys','rose','lilac','tailor','oak','pixel','bread','books','tennis',
        'tea','camera','music','honey','amber','candy','orchid','pizza','loom']

def output(name,pair,x0,x1,d,half,h,where,**fields):
    export(name,pair,where)
    for ob in bpy.context.selected_objects:
        ob.name=name+' / '+ob.name
    meta=dict(opening=[-half,half,.099,h],footprint=[x0,x1,-d],
              triangles=INVENTORY[name]['triangles'],paint='joinery',**fields)
    (OUT/(name+'.json')).write_text(json.dumps(meta,indent=2)+'\n')

def block(key,index):
    w,d,offset,wall,wood,flag,kind=BLOCKS[key]
    cx=-offset*w
    x0,x1=cx-w*.5,cx+w*.5
    p=Part("Court")
    h=2.159
    half=.632 if offset else .719
    moving=portal(p,half,h,wood)
    screen=[]
    # Side and rear party walls stay inside the plot. No roof penetrates an
    # adjacent home even on the east or west ends of the long shared row.
    with orient(p,0,cx,0,0.):
        p.box((0,-.067,-d*.5),(w,.147,d),SILT)
        p.box((0,2.901,-d*.5),(w-.029,.218,d),wood)
        for s in [-1,1]:
            p.box((s*(w*.5-.094),1.422,-d*.5),(.174,2.844,d),wall)
        p.box((0,1.461,-d+.083),(w,2.887,.134),wall)
        p.box((0,2.921,.129),(w,.11,.319),BIRCH)
        p.box((0,2.787,.021),(w,.073,.131),HONEY)
    p.box((0,(h+2.856)*.5,-.07),(2*half+.114,2.856-h,.122),wall)
    for s,edge in ((-1,x0),(1,x1)):
        span=abs(edge)-half
        u=s*(half+span*.5)
        p.box((u,1.402,-.077),(span,2.801,.133),wall)
        p.box((u,.146,-.052),(span,.293,.199),SILT)
        if span<.747:continue
        lo=half+.314
        hi=abs(edge)-.221
        bays=2 if hi-lo>3.08 else 1
        for j in range(bays):
            size=(hi-lo)/bays
            centre=s*(lo+size*(j+.5))
            shelf=size-.205
            panel(p,centre,1.428,.023,shelf,1.886,wood,GLASS,3 if size<1.514 else 4)
            p.box((centre,.412,.142),(shelf+.13,.105,.371),wood)
            p.box((centre,.49,.187),(shelf+.071,.038,.244),BIRCH)
            p.box((centre,.516,.287),(shelf+.084,.017,.046),HONEY)
            screen.append((centre,shelf))
            awning(p,centre,2.711,size-.091,flag,kind in ('grain','balcony'))
            if j==1:
                planter(p,centre,.564,.241,shelf-.069,index)
                for f in (-1,1):
                    fixture(p,centre+f*size*.458,1.539,.082,.512,wood)
        if span>1.75:
            collar(p,(s*(abs(edge)-.143),0.,.052),.084,2.839,wood)
            spar(p,(s*(abs(edge)-.143),2.511,.072),.82,wood)
    if not offset:
        for s in [-1,1]:
            fixture(p,s*.918,1.686,.148,.54,BRONZE)
    else:
        fixture(p,-.884,1.712,.126,.58,BRONZE)
    # Offset bay has a visual break so an entrance never appears on the
    # wrong half of a double lot.
    if key=='row_twin':
        p.box((x0+w*.417,4.506,.023),(.139,8.91,.177),wood)
    n=4 if w>7 else 3
    with orient(p,0,cx,0,0):
        for floor in range(2):
            y=3.047+floor*2.308
            p.box((0,y+1.135,-d*.5),(w-.053,2.299,d-.012),wall)
            p.box((0,y-.042,.081),(w-.024,.156,.198),wood)
            p.box((0,y+2.094,.04),(w-.032,.096,.157),wood)
            balcony=kind in ('balcony','turn') or floor==0
            if balcony:
                p.box((0,y,.19),(w-.073,.126,.677),wood)
                p.box((0,y+.05,.513),(w-.063,.068,.049),HONEY)
                sill(p,0,y+.069,.473,w-.228,wood,.598)
            for i in range(n):
                x=w*((i+.5)/n-.5)
                ww=.648*w/n
                if kind=='turn' and i==n-1:
                    p.tube((x,y+1.181,.048),(x,y+1.181,.117),ww*.488,ww*.488,GLASS,24)
                    hoop(p,(x,y+1.181,.134),ww*.493,.047,wood,24)
                    for j in [-1,0,1]:
                        p.box((x+j*.176,y+1.181,.141),(.024,ww*(.945 if j==0 else .808),.032),BIRCH)
                else:
                    panel(p,x,y+1.114,.032,ww,1.418,wood,GLASS,4,kind=='screen' and floor>0)
                    for s in [-1,1]:
                        p.box((x+s*(ww*.56),y+1.127,.059),(.044,1.605,.074),CYPRESS)
                    p.box((x,y+.336,.071),(ww+.21,.056,.169),wood)
                if (i+floor+index)%3 or kind=='plants':
                    planter(p,x,y+(.519 if balcony else .344),.532 if balcony else .155,ww*.611,index*2+i)
            for j in range(n+1):
                x=(w-.196)*(j/n-.5)
                p.box((x,y+1.144,.036),(.119,2.322,.139),wood)
                spar(p,(x,y+1.902,.046),.919,wood)
                if not floor and j%2==1:
                    lantern(p,x,y-.549,.35,.691)
            # End-wall windows are recessed in the shared envelope.
            for s in (-1,1):
                with orient(p,s*pi*.5,s*(w*.5-.066),y,-d*.5):
                    for j in [-1,0,1]:
                        panel(p,j*d*.292,1.124,.043,d*.179,1.347,wood,GLASS,3)
        p.box((0,7.754,-d*.5),(w-.033,.219,d+.156),wood)
        # A very shallow pitch at the party walls; curved verge on the street.
        tile_roof(p,-d*.5,w-.037,d+1.57,7.841,1.118,.243,wood,TILE,None,.259,False)
    u,width=screen[0]
    output(key,[p]+moving,x0,x1,d,half,h,(index%3*10,index//3*10,0.),display=[u,.543,.193,min(width,2.31)])

def exhibit(n):
    # Objects sit on a 1.1 m sample window sill. A separate glass front and
    # timber surrounds already exist on the block. Real depth, no flat cards.
    rr=random.Random(271+n)
    p=Part('Exhibit')
    key=THEMES[n]
    x0=(-.328,0,.328)
    shade=['CA6744','3C7869','D5A24D','985075','50617C','E8B19B']
    p.box((0,.011,0),(1.061,.021,.231),OAK)
    p.box((0,.024,0),(.973,.009,.207),shade[n%6])
    if key in ('rose','lilac','orchid','oak'):
        for k,x in enumerate(x0):
            r=rr.uniform(.073,.109)
            pot(p,x,.027,0,r,[JADE,SILT,HONEY][k])
            if key=='oak':
                p.tube((x,.148,0),(x,.41,0),.019,.011,OAK,7)
                p.bulb((x,.423,0),(.104,.137,.09),['5D7E33','8DA343','497944'][k],6,4,.171,k)
            else:
                bloom={'orchid':'D889BA','rose':'C5484A','lilac':'9B72C3'}[key]
                for j in range(4):
                    t=tau*j/4+.8
                    f=V((x+.07*cos(t),.31+rr.random()*.22,.057*sin(t)))
                    p.tube((x,.134,.0),f,.009,.005,JADE,4,False)
                    for i in range(6):
                        a=tau*i/6.
                        p.bulb(f+V((.037*cos(a),.044*sin(a),.0)),(.029,.033,.027),lit(bloom,.81+.51*rr.random()),5,3)
                    p.bulb(f+FRONT*.023,(.023,.023,.017),HONEY,6,3)
    elif key=='bread':
        for k in range(2):
            for j in range(4):
                x=.247*(j-1.5)
                y=.104+.14*k
                p.bulb((x,y,0),(.119,.08,.082),'C57B35' if k else 'DFA248',9,6)
                for m in [-1,0,1]:p.box((x+m*.051,y+.048,.06),(.021,.054,.015),CORN,rotation(FRONT,-16))
        for i in range(5):
            x=(i-2)*.151
            p.bulb((x,.356,0),(.093,.059,.06),'FFA657',8,5)
    elif key in ('amber','candy','honey','tea'):
        for j,x in enumerate(x0):
            h=.247+abs(sin(j*.86+n))*.131
            paint=GOLD if key=='honey' else TEAL if key=='tea' else shade[(n+j)%6]
            for a,b,u,v,c in [(.025,.061,.095,.102,BRONZE),(.061,h-.042,.103,.107,paint),(h-.042,h,.106,.069,paint),
                              (h,h+.031,.079,.082,HONEY),(h+.031,h+.044,.049,.025,OAK)]:
                p.tube((x,a,.0),(x,b,.0),u,v,c,12)
            p.box((x,h*.5+.03,.108),(.127,.124,.019),'EEE1CA')
            lozenge(p,(x,h*.5+.03,.119),.043,.042,paint)
            if key=='honey':
                p.box((x,h*.5+.03,.13),(.09,.016,.007),DARK)
            if key=='tea':
                p.beam((x+.083,h*.63,0.),(x+.169,h*.89,.0),.041,JADE)
                hoop(p,(x-.104,h*.583,.0),.059,.015,JADE,10)
        if key=='candy':
            for j in range(11):
                x=rr.uniform(-.47,.47)
                p.bulb((x,.068,.132),(.036,.036,.036),shade[j%6],6,4)
        elif key=='amber':
            for j in range(6):p.bulb(((j-2.5)*.16,.104,.149),(.071,.085,.043),'D39338',5,3,.28,j,.331,False)
    elif key=='pixel':
        for j,x in enumerate([-.264,.264]):
            p.box((x,.294,.028),(.42,.474,.196),shade[(n+j)%6])
            p.box((x,.343,.141),(.378,.289,.044),IRON)
            p.box((x,.343,.172),(.31,.221,.015),GLASS)
            p.box((x,.166,.179),(.375,.049,.161),BRONZE)
            for dx in [-.114,.104]:
                p.tube((x+dx,.197,.228),(x+dx,.22,.228),.027,.026,'D94836',7)
    elif key=='camera':
        for i,x in enumerate([-.241,.241]):
            p.box((x,.222,0),(.409,.298,.196),IRON)
            p.box((x,.386,0),(.381,.057,.218),STONE)
            p.box((x-.07,.439,.0),(.169,.08,.136),IRON)
            for r,z,c in [(.137,.12,DARK),(.126,.162,HONEY),(.112,.183,IRON),(.092,.205,TEAL)]:
                p.tube((x,.226,z-.046),(x,.226,z),r,r,c,18)
            p.bulb((x-.03,.266,.209),(.026,.021,.009),'C9E2DF',7,3)
    elif key=='tennis':
        for i,x in enumerate(x0):
            p.tube((x,.023,0),(x,.296,0),.023,.012,shade[i],8)
            hoop(p,(x,.394,0),.105,.019,shade[i],16,1.37)
            for j in range(-2,3):p.box((x+j*.032,.394,.0),(.008,.214,.009),STONE)
            p.bulb((x+.092,.089,.048),(.064,.064,.064),'DABB54',9,5)
    elif key=='music':
        for j,x in enumerate(x0):
            for y,r in [(.138,.126),(.298,.092)]:p.bulb((x,y,0),(r,r*.971,.063),shade[j+1],10,6)
            p.tube((x,.193,.035),(x,.193,.077),.046,.046,DARK,10)
            p.box((x,.464,.041),(.055,.393,.026),OAK)
            p.box((x,.664,.041),(.071,.101,.031),LARCH)
            for v in [-1.,0.,1.]:p.box((x+v*.016,.386,.077),(.004,.563,.004),CORN)
    elif key=='pizza':
        for j,x in enumerate([-.254,.254]):
            p.tube((x,.256,.0),(x,.256,.034),.221,.218,'D67D38',21)
            p.tube((x,.256,.032),(x,.256,.048),.186,.186,'F6C770',22)
            for k in range(8):
                u=x+.117*cos(k*pi*.25)
                v=.256+.117*sin(k*pi*.25)
                p.tube((u,v,.049),(u,v,.063),.034,.032,'BE4737',8)
            lozenge(p,(x,.256,.067),.051,.069,'5F902B')
    elif key in ('books','loom','tailor'):
        if key=='books':
            for j in range(13):
                h=.222+rr.random()*.221
                x=(j-6)*.078
                p.box((x,.032+h*.5,0),(.069,h,.175),rr.choice(shade))
                for y in (.071,h-.027):p.box((x,y,.09),(.062,.023,.008),GOLD)
        elif key=='tailor':
            for i,x in enumerate(x0):
                p.tube((x,.026,0),(x,.546,0),.023,.023,OAK)
                p.tube((x,.124,0),(x,.354,0),.147,.074,shade[i+2],9)
                p.bulb((x,.417,0),(.121,.106,.077),shade[i+2],9,5)
                p.box((x,.354,.0),(.184,.034,.12),GOLD)
                p.bulb((x,.572,.0),(.044,.044,.044),CORN)
        else:
            for j in range(6):
                x=(j-2.5)*.167
                p.tube((x,.028,.0),(x,.416,.0),.046,.046,BIRCH,9)
                p.tube((x,.067,.0),(x,.374,.0),.078,.078,shade[j],10)
                for y in [.117,.154,.312]:p.tube((x,y,.0),(x,y+.017,.0),.083,.082,CORN,10)
    else:
        # Turned wooden sailboats.
        for i,x in enumerate([-.25,.25]):
            p.bulb((x,.123,.0),(.231,.084,.091),shade[i+3],8,4)
            p.tube((x,.174,0),(x,.618,.0),.019,.013,BIRCH,6)
            for s in [-1,1]:
                p.prism([(x+s*.026,.236,.039),(x+s*.195,.236,.039),(x+s*.026,.419+.126*(s>0),.039)],
                        (0.,0.,.019),shade[(i+1)%6] if s>0 else LIME)
    export('exhibit_%02d'%n,[p],((n-1)%6*1.56,-7.-(n-1)//6*1.1,0))
    for ob in bpy.context.selected_objects:ob.name='Showcase '+key

def gate():
    # Both faces read alike from the street. The rear passage is fitted with
    # working doors in Fuchsia only. Single-exit gates keep a solid far wall.
    w,d,h,half=6.33,6.17,2.68,1.125
    p=Part('Court')
    doors=portal(p,half,h,'70412E')
    for end in [0,1]:
        with orient(p,pi*end,0.,0.,-d*end):
            p.box((0,3.201,-.074),(w,1.018,.155),LIME)
            p.box((0,3.296,.021),(w+.113,.208,.214),MAROON)
            p.box((0,3.202,.157),(w+.126,.038,.09),GOLD)
            for s in [-1,1]:
                span=w*.5-half
                p.box((s*(w*.5-span*.5),1.362,-.113),(span,2.726,.23),SAND)
                p.box((s*(w*.5-span*.5),.287,-.144),(span,.58,.419),SILT)
                p.box((s*(w*.5-span*.5),.596,-.037),(span,.123,.357),LIME)
                panel(p,s*2.168,1.725,.043,.918,1.434,OAK,GLASS,6,True)
                p.box((s*2.168,.942,.109),(1.229,.137,.371),BRICK)
                for x in (1.427,2.956):
                    collar(p,(s*x,0,.181),.154,3.272,MAROON)
                    bracket(p,s*x,3.294,.187,1.155)
                    fixture(p,s*x,1.88,.355,.824,BRONZE)
                lantern(p,s*1.849,2.641,.528,1.)
                p.beam((s*1.849,3.073,.624),(s*1.849,3.073,.0),.057,COLUMN)
                if end:
                    p.box((s*(half+.012),1.367,.035),(.133,2.727,.123),COLUMN)
            if end:p.box((0,h+.074,.063),(2.365,.149,.144),COLUMN)
    for s in [-1,1]:
        with orient(p,pi*.5*s,w*.5*s,0.,-d*.5):
            p.box((0,1.79,-.092),(d,3.584,.185),LIME)
            p.box((0,.343,-.01),(d,.686,.133),SILT)
            p.box((0,3.284,.014),(d,.174,.181),MAROON)
            for x in (-2.73,-.917,.917,2.73):
                p.box((x,1.961,.022),(.134,2.67,.123),SIENNA_GATE)
                spar(p,(x,3.352,.09),1.1,COLUMN)
            for x in (-1.833,.0,1.833):panel(p,x,1.888,.057,1.18,1.772,COLUMN,GLASS,5)
    p.box((0,3.615,-d*.5),(w,.284,d),COLUMN)
    tile_roof(p,-d*.5,w+1.837,d+1.92,3.731,.922,.347,MAROON,TILE,(w-1.218,d-1.584),.231,True,True)
    # Upper observatory, timber balustrade and a ridge with copper crest.
    rw,rd=w-.826,d-1.518
    y=4.526
    p.box((0,y,-d*.5),(rw+.711,.196,rd+.756),BEAM)
    p.box((0,y+1.055,-d*.5),(rw,2.009,rd),LIME)
    for k in range(4):
        width=rw if k%2==0 else rd
        depth=rd if k%2==0 else rw
        with orient(p,k*pi*.5,0,y,-d*.5):
            z=depth*.5
            sill(p,.0,.121,z+.316,width+.622,COLUMN,.629)
            p.box((0,1.785,z+.064),(width+.11,.167,.154),MAROON)
            for x in [-.341*width,0,.341*width]:
                panel(p,x,1.058,z+.022,width*.217,1.133,COLUMN)
            for x in [-.483*width,-.162*width,.162*width,.483*width]:
                p.box((x,1.013,z+.07),(.101,1.821,.115),MAROON)
                spar(p,(x,1.782,z+.103),.915,COLUMN)
    tile_roof(p,-d*.5,rw+1.939,rd+1.831,6.6,1.505,.391,COLUMN,TILE,None,.238,True,True)
    output('watchgate',[p]+doors,-w*.5,w*.5,d,half,h,(30.,2.,0.),gate=True)

SIENNA_GATE='864339'
def build():
    for i,name in enumerate(BLOCKS):
        block(name,i)
    for n in range(1,len(THEMES)):
        exhibit(n)
    gate()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'parade.blend'),compress=True)
    (SOURCE/'parade.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
if __name__=='__main__':build()
