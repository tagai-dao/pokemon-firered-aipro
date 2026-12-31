"""Song-inspired timber and glass stations fitted to the measured route plots.
All coordinates use metres, Y up and +Z towards the street. Door centre is X=0.
The four forestry huts have 2.0 m asymmetric frontages and a side lobby.
"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (Part,OUT,SOURCE,INVENTORY,bpy,json,V,UP,SIDE,FRONT,
                         tau,pi,sin,cos,lit,export,rotation)
from landmarks import (panel,fixture,sill,spar,trim,collar,portal,tile_roof,awning,face_context,
                       MAROON,RED,BIRCH,GOLD,LIME,SILT,WALNUT,TILE,OAK,IRON,TEAL,LARCH,
                       BRONZE,COPPER,STONE,HONEY,GLASS,MOON,SIENNA)
from harbour import orient,octagon,parasol,polar
from arcade import planter
from architecture import pot,bracket,lantern
from market import lozenge
from random import Random
SEA='4C877D'
RICE='FFF1D5'
CANE='B17843'
CREAM='E7CAA1'
BARK='4A372E'
BAMBOO='6C873F'
BLOOM='DD6250'
OBSIDIAN='334452'
ENAMEL='277D84'
CLOUD='BCCFD1'


def tower(name,p,leaves,hw,h,w,d,offset,location,extra=None):
    export(name,[p]+leaves,location)
    for ob in bpy.context.selected_objects:ob.name=name+' / '+ob.name
    meta=dict(opening=[-hw,hw,.099,h],footprint=[offset-w*.5,offset+w*.5,-d],
              triangles=INVENTORY[name]['triangles'],paint='joinery')
    if extra:meta.update(extra)
    (OUT/(name+'.json')).write_text(json.dumps(meta,indent=2)+'\n')


def shell(p,w,d,height,hw,h,wood,plaster,off=.0):
    """The structural opening stays empty while the leaf is moving."""
    for side in [-1,1]:
        end=off+side*w*.5
        dx=(end+side*hw)*.5
        span=abs(end-side*hw)
        p.box((dx,height*.5,-.074),(span,height,.14),plaster)
        p.box((dx,.15,-.077),(span,.3,.197),SILT)
        p.box((end-side*.067,height*.5,-d*.5),(.12,height,d),plaster)
        p.box((end-side*.04,.125,-d*.5),(.164,.248,d+.04),STONE)
    p.box((off,height*.5,-d+.082),(w,height,.149),plaster)
    p.box((0,(h+height)*.5,-.07),(2*hw,height-h,.14),plaster)
    p.box((off,height,-d*.5),(w+.156,.14,d+.16),wood)
    p.box((off,-.071,-d*.5),(w+.22,.145,d+.194),SILT)
    with orient(p,0,off):
        for a in range(4):
            span=d if a%2 else w
            with face_context(p,a,0,w,d):
                p.box((0,height-.21,.061),(span+.114,.198,.182),wood)
                p.box((0,height-.296,.128),(span+.193,.024,.102),HONEY)
                for i in [-1,1]:
                    if a%2==0:
                        collar(p,(i*(span*.5-.093),.0,.049),.087,height-.106,wood)
                    spar(p,(i*(span*.5-.093),height-.156,.047),.831,wood)
                for i in range(-1,2):
                    spar(p,(i*span*.248,height-.176,.027),.724,wood)
                if a==0:continue
                for j in [-1,1]:
                    panel(p,j*span*.215,1.475,.014,span*.337,1.654,wood,GLASS,5,True)
                    p.box((j*span*.215,.608,.095),(span*.349,.086,.193),SILT)
                if not a%2:
                    p.box((0,1.37,.028),(.151,2.74,.16),wood)
    return portal(p,hw,h,wood)


def oculus(p,x,y,z,r,c,mask=False):
    p.tube((x,y,z-.041),(x,y,z),r,r,GLASS,44)
    p.ring((x,y,z),r,.09*r,.103,c,44)
    p.ring((x,y,z+.049),r*.936,.026*r,.028,COPPER,44)
    for s in [-1,1]:
        if mask:
            for j in range(1,5):
                t=.173*j
                p.box((x+s*r*t,y,z+.022),(.018,2*r*(1.-t*t)**.5,.035),c)
        else:
            p.box((x+s*r*.53,y,z+.038),(.043,1.615*r,.042),c)
        p.box((x,y+s*r*.502,z+.061),(1.642*r,.042,.037),c)
    p.ring((x,y,z+.059),r*.306,.035,.054,BRONZE,28)
    lozenge(p,(x,y,z+.09),.102,.145,HONEY)


def shade(p,rise,w,d,off,wood,slate,ht=.796,lip=.244,throat=None):
    with orient(p,0,off):tile_roof(p,-d*.5,w+1.17,d+1.16,rise,ht,lip,wood,slate,throat,.193,True,True)


def lodge():
    # Garden post. Its rattan gallery shelters a bench and first-aid cupboard.
    name='ranger'
    w,d,off,hw,h=5.632,5.83,2.,.593,2.162
    p=Part("Court")
    leaves=shell(p,w,d,2.986,hw,h,OAK,'EDDEC6',off)
    for x in [1.033,3.01,4.57]:
        collar(p,(x,0,.426),.092,2.812,TEAL)
        bracket(p,x,2.614,.236,.751)
        p.box((x,2.704,.274),(.14,.186,1.026),BIRCH)
    p.box((2.81,2.732,.543),(4.19,.149,.18),OAK)
    for j in range(16):
        p.box((.94+.237*j,2.86,.406),(.136,.055,.956),BIRCH)
    panel(p,1.968,1.652,.015,1.699,1.366,BARK,GLASS,7)
    oculus(p,3.803,1.637,.043,.571,TEAL,True)
    for x in [1.401,2.403]:
        p.box((x,.224,.249),(.125,.451,.418),OAK)
    for j in range(4):
        p.box((1.91,.476,.16+.116*j),(1.503,.075,.104),LARCH)
    for j in [0,1]:lantern(p,1.02+j*3.542,2.44,.675,.726)
    planter(p,3.784,.105,.401,1.13,800)
    shade(p,3.006,w,d,off,OAK,'39584C',.943,.286,(3.093,2.92))
    with orient(p,0,off):
        p.box((0,4.192,-d*.5),(3.17,1.52,3.015),BIRCH)
        for a in range(4):
            with face_context(p,a,3.928,3.17,3.015):
                panel(p,0,.405,.047,2.873,.786,TEAL,GLASS,8)
                p.box((0,.026,.04),(3.218,.14,.23),BRONZE)
        tile_roof(p,-d*.5,4.26,4.116,4.909,.851,.272,OAK,'38554E',spacing=.196,detailed=True,bells=True)
    for x in [2.886,4.399]:
        cord=V((x,2.796,.691))
        p.tube(cord,cord-UP*.513,.008,.011,BARK,5)
        pot(p,x,2.128,.69,.122,TEAL)
    tower(name,p,leaves,hw,h,w,d,off,(0,0,0))


def sea_house():
    # Optical workshop on the cape. Rear, south-facing crescent observatory
    # with a brass sight, a cantilevered deck and a translucent lantern roof.
    name='skywatch'
    w,d,off,hw,h=6.,5.852,.4,.755,2.256
    p=Part('Court')
    leaves=shell(p,w,d,3.117,hw,h,TEAL,RICE,off)
    shade(p,3.104,w,d,off,TEAL,'375865',.676,.212,(4.524,3.937))
    oculus(p,-1.69,1.498,.039,.664,BARK)
    panel(p,2.068,1.396,.048,1.817,1.872,OAK,GLASS,6)
    for x in [-1.,1.]:
        collar(p,(x,0,.162),.115,2.979,SIENNA)
        bracket(p,x,2.825,.143,.935)
        lantern(p,x,2.552,.478,.869)
    planter(p,-1.788,.135,.176,1.224,175)
    planter(p,2.134,.135,.178,1.899,86)
    with orient(p,0,off,3.626,-d*.5):
        p.box((0,.127,.293),(4.659,.204,4.685),OAK)
        p.box((0,.199,.298),(4.671,.071,4.686),BRONZE)
        for x in [-1.,1.]:
            sill(p,x*1.677,.223,2.62,1.102,TEAL,.75)
            with orient(p,pi*.5*x,x*2.245,.2,.457):sill(p,0,0,0,4.178,TEAL,.766)
        sill(p,0,.224,2.62,2.216,TEAL,.752)
        octagon(p,.12,.341,2.127,2.127,TEAL)
        octagon(p,.432,1.442,2.033,2.026,GLASS)
        for j in range(8):
            with orient(p,pi*.25*j):
                collar(p,(.771,.283,1.866),.061,1.692,OAK,False)
                p.box((0,.685,1.875),(1.572,.043,.072),GOLD)
                p.box((0,1.665,1.875),(1.528,.053,.079),TEAL)
                for x in [-.419,.419]:
                    p.box((x,1.247,1.887),(.031,1.164,.041),BRONZE)
        octagon(p,1.864,.176,2.24,2.27,SIENNA)
        octagon(p,2.024,.091,2.324,2.335,COPPER)
        parasol(p,2.132,2.521,.655,.722,.26)
        for a in range(4):
            y=2.758+.179*a
            octagon(p,y,.191,.66-a*.159,.507-a*.155,GLASS)
            octagon(p,y,.041,.687-a*.158,.687-a*.158,GOLD)
        p.tube((0,3.414,0),(0,3.963,0),.076,.023,BRONZE)
        p.bulb((0,3.864,0),(.102,.102,.102),HONEY,10)
        # A tilted optical telescope, counterweight, twin fork and controls.
        with orient(p,-.844,-.733,.211,2.366):
            p.tube((0,0,0),(0,.925,0),.137,.087,TEAL)
            for side in [-.131,.131]:
                p.tube((side,.759,0),(side,1.16,0),.047,.027,HONEY)
                p.tube((side,1.166,0),(0,1.166,0),.056,.048,BRONZE)
            axis=V((0.,.327,.945))
            for a,b,r,c in [(-.707,-.45,.058,IRON),(-.49,-.42,.091,GOLD),(-.448,.463,.126,TEAL),
                            (.43,.676,.16,IRON),(.666,.741,.183,GOLD),(.741,.758,.14,GLASS)]:
                p.tube(UP*1.166+axis*a,UP*1.166+axis*b,r,r,c,20)
    tower(name,p,leaves,hw,h,w,d,off,(9.,0,0))


def passage():
    # A glass-and-brass light well set in a low masonry plinth.
    name='underpass'
    w,d,hw,h=4.,3.16,.716,2.171
    p=Part('Court')
    leaves=shell(p,w,d,2.799,hw,h,TEAL,LIME)
    shade(p,2.845,w,d,0,TEAL,TILE,.437,.227,(3.284,2.395))
    for s in [-1,1]:
        panel(p,s*1.353,1.368,.042,.811,1.751,BARK,GLASS,4)
        fixture(p,1.775*s,1.844,.132,.771,GOLD)
        p.box((s*.913,1.56,.118),(.114,2.37,.174),TEAL)
        for j in [0,1,2]:
            p.box((s*.911,.596+j*.091,.212),(.125,.043,.044),GOLD)
        p.box((1.365*s,.478,.109),(.913,.124,.204),STONE)
    with orient(p,0,0,3.235,-d*.5):
        for s in [-1.,1.]:
            for j in range(7):
                z=(j-3)*.355
                p.beam((s*1.622,.018,z),(s*.025,.582,z),.357,GLASS,.093)
            for j in range(8):
                z=(j-3.5)*.355
                p.beam((s*1.642,.073,z),(0,.671,z),.059,BRONZE,.064)
            p.box((s*1.632,.024,0),(.131,.16,2.586),TEAL)
            p.box((0,.032,s*1.228),(3.357,.116,.125),TEAL)
            p.face([p.point((x,y,1.216*s),GLASS) for x,y in [(-1.582,.04),(1.582,.04),(0,.622)]],False,(0.,0.,s))
            p.box((0,.308,s*1.252),(.061,.562,.057),TEAL)
        p.box((0,.636,0),(.171,.118,2.641),GOLD)
        for j in range(4):
            p.box((0,.155-j*.227,-.723+j*.399),(1.36,.086,.268),WALNUT)
    tower(name,p,leaves,hw,h,w,d,0,(18.,0.,0.))


def stall(idx):
    # Narrow market plots by the League. Two bays flank each clear central door.
    p=Part("Court")
    hw,h=.676,2.182
    ids=['dawnmarket','twilightmarket','herbmarket']
    dye,decor,plaster,wood,slate=[('934138',HONEY,'F7E2BA',SIENNA,'4B5462'),
        ('397281','B5DFD9','EBDACB',BARK,'32495A'),
        ('658355','F1CCA1','E3DBC3',OAK,'495850')][idx]
    w,d=4.70,3.082
    leaves=shell(p,w,d,2.942,hw,h,wood,plaster)
    shade(p,2.967,w,d,0,wood,slate,.746,.263)
    for s in [-1.,1.]:
        x=1.535*s
        if idx==1:oculus(p,x,1.501,.039,.543,wood)
        else:panel(p,x,1.481,.012,1.104,1.557,wood,GLASS,6,idx==2)
        p.box((x,.679,.204),(1.329,.097,.429),wood)
        p.box((x,.723,.218),(1.352,.032,.421),GOLD)
        for q in [-1,1]:p.box((x+q*.533,.517,.154),(.104,.287,.224),wood)
        for j in [-1.,0.,1.]:
            u=x+j*.357
            if idx==0:
                p.tube((u,.752,.25),(u,.824,.25),.125,.134,BRONZE)
                p.bulb((u,.94,.25),(.122,.135,.121),dye if s*j>0 else decor,10,6)
                p.ring((u,.939,.25),.123,.018,.025,GOLD,16,False)
            elif idx==2:
                pot(p,u,.756,.192,.128,dye if j!=0 else decor)
            else:
                p.box((u,.859,.229),(.248,.243,.221),TEAL)
                p.box((u,.954,.226),(.266,.029,.245),BRONZE)
                lozenge(p,(u,.854,.355),.095,.112,decor)
        collar(p,(.865*s,.0,.137),.087,2.799,wood)
        lantern(p,2.176*s,2.512,.448,.672)
        awning(p,x,2.548,1.224,dye,idx==0)
        if idx!=1:
            p.box((x,2.105,.392),(1.183,.144,.028),dye)
            for j in range(7):p.box((x+(j-3)*.157,2.059,.412),(.066,.019,.014),decor)
    tower(ids[idx],p,leaves,hw,h,w,d,0,(26.+idx*7.,0.,0.))


def wayside_hut():
    p=Part('Court')
    w,d,hw,h=3.89,3.34,.606,2.19
    doors=shell(p,w,d,2.89,hw,h,OAK,LIME)
    shade(p,2.916,w,d,0,TEAL,'405E62',.846,.288)
    for s in [-1,1]:
        panel(p,1.31*s,1.494,.047,.778,1.297,OAK,GLASS,4,True)
        p.box((1.31*s,.794,.111),(.872,.091,.186),SILT)
        planter(p,1.311*s,.128,.28,.834,450+s)
        lantern(p,s*.83,2.531,.314,.711)
    tower('posthouse',p,doors,hw,h,w,d,0,(47.,0,0.))


def build():
    lodge()
    sea_house()
    passage()
    for j in range(3):stall(j)
    wayside_hut()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'wayside.blend'),compress=True)
    (SOURCE/'wayside.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')


if __name__=='__main__':build()
