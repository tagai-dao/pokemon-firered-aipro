"""The lanes of Saffron. Eight interlocking Song-style shop bays, plus
doorway signage used on the independent Tripo shops. Blender +Y up in game
coordinates. The front wall is at z=0, the centre of every plot is x=0.
"""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from architecture import (COLUMN, BEAM, CYPRESS, LARCH, PAPER, LAKE, JADE, COPPER, HONEY, BRONZE, STONE,
                          SLATE, DARK, bracket, lantern)
from build_coast import (bpy, SOURCE, INVENTORY, Part, V, UP, SIDE, FRONT, pi, tau, cos, sin, sqrt,
                         lit, random, export, rotation, json)

# Stone, joinery, end tile, long valance, window drape, number of upper stories,
# motif (0 = timber gallery, 1 = oculus, 2 = half projecting bay, 3 = modern).
BAYS = [
    ('E6DDC3','744235','3D5458','367772','8BBFC2',1,0),
    ('F2D6A4','794030','595152','BC592F','F6C573',1,1),
    ('E6E3CB','514442','324C52','345B7C','9AC3BC',2,3),
    ('E6CCAC','813F30','4E5661','CD8953','F7D897',1,2),
    ('F2E3C8','60382B','526560','8B4154','A8C7CA',2,0),
    ('DADFD3','364D4A','39535E','427E92','94C7CA',1,3),
    ('F0CFB5','733B2D','434D55','BD634F','EAB879',2,2),
    ('F4E6CF','5A4341','475665','5F6E50','B8D4CA',1,1),
]
GLASS = '549BB7'
NIGHT = '3F7290'
MOON = 'FFEAC0'

def trim(p,x,y,z,w,h,t,depth,wood):
    for d in (-1,1):
        p.box((x+d*w*.5,y,z),(t,h+t,depth),wood)
        p.box((x,y+d*h*.5,z),(w,t,depth),wood)

def lattice(p,x,y,z,w,h,wood,panes=4,grid=True):
    p.box((x,y,z),(w,h,.043),GLASS)
    trim(p,x,y,z+.018,w,h,.064,.097,wood)
    for i in range(1,panes):
        u=x+w*(i/panes-.5)
        p.box((u,y,z+.033),(.038,h,.052),wood)
    if grid:
        for side in (-1,1):
            p.box((x,y+side*h*.32,z+.039),(w,.033,.055),wood)
            for j in range(panes):
                p.box((x+w*((j+.5)/panes-.5),y+side*h*.41,z+.042),(.019,h*.18,.038),CYPRESS)

def roof(p,base,slate,wood,front=.34,back=-2.69,depth=.83,overhang=False):
    # Party walls abut, with no hip corners which would cross the adjoining house.
    def shape(x,t):
        return V((x,base+depth*(1.-t)**1.82+.123*(abs(x)/1.607)**4*(.37+.63*t),mid+(edge-mid)*t))
    for flip,edge in enumerate([front] if overhang else [front,back]):
        mid=(front+back)*.5 if not overhang else back
        for j in range(18):
            a=-1.604+j*3.208/18
            b=a+3.208/18
            for k in range(3):
                u,v=k/3.,(k+1)/3.
                n=slate
                corners=[shape(a,u),shape(a,v),shape(b,v),shape(b,u)]
                p.face([p.point(q,lit(n,.94+.15*cos(j*5+k*.7))) for q in corners],outward=UP)
                p.tube(shape(a,u),shape(a,v)+FRONT*(.009 if not flip else -.009),.022,.022,lit(n,1.34),5,False)
                if k==2:
                    p.beam(shape(a,1)-UP*.05,shape(b,1)-UP*.05,.102,wood,.098)
                    if not flip:
                        p.tube(shape(a,v)-FRONT*.045,shape(a,v)+FRONT*.048,.045,.04,slate,7)
                        p.tube(shape(a,v)+FRONT*.049,shape(a,v)+FRONT*.052,.022,.023,'909B89',6)
            if j%2==0:
                p.beam(shape(a,.58)-UP*.14,shape(a,1)-UP*.095,.068,LARCH)
        for u in [-1.59,1.59]:
            for k in range(3):
                p.beam(shape(u,k/3)-UP*.03,shape(u,(k+1)/3)-UP*.03,.098,wood,.13)
                if not overhang:
                    p.prism([shape(u,k/3.),shape(u,(k+1)/3.),V((u,base-.11,shape(u,(k+1)/3.).z)),V((u,base-.11,shape(u,k/3.).z))],SIDE*(.015 if u>0 else -.015),LARCH)
    if not overhang:
        a,b=shape(-1.59,0)+UP*.02,shape(1.59,0)+UP*.02
        p.tube(a,b,.083,.083,slate,8)
        for x in (-1.53,1.53):
            tip=shape(x,0)
            p.beam(tip,tip+UP*.185+SIDE*x*.039,.109,slate)
            p.bulb(tip+UP*.17+SIDE*x*.039,(.065,.097,.068),COPPER,7,3)
    p.box((0,base-.161,.5*(front+back)),(3.14,.099,abs(front-back)-.158),DARK)

def planter(p,x,y,z,width,seed):
    rr=random.Random(seed*31)
    p.box((x,y,z),(width,.159,.173),LARCH)
    p.box((x,y+.066,z),(width+.041,.046,.216),BEAM)
    for d in (-1,1):
        p.box((x+width*d*.39,y-.058,z),(.047,.229,.194),DARK)
    for i in range(round(width*7)):
        ratio=(i+.5)/round(width*7)-.5
        u=x+width*ratio
        p.bulb((u,y+.139+rr.random()*.1,z),(.168,.106,.135),rr.choice(['618842','83AB52','375E42']),6,3,.24,i)
        p.bulb((u+.033,y+.22+rr.random()*.1,z+.055),(.066,.056,.06),rr.choice(['E98B7D','F3BC55','F2E3C8']),6,3,.18,i)

def sign(p,wood,flag):
    p.box((0,2.264,.208),(1.84,.389,.104),DARK)
    p.box((0,2.264,.27),(1.81,.36,.031),wood)
    p.box((0,2.264,.293),(1.728,.31,.028),flag)
    trim(p,0.,2.264,.309,1.694,.287,.014,.021,HONEY)
    for u in (-.864,.864):
        p.box((u,2.264,.312),(.096,.096,.028),COPPER,rotation(FRONT,45))
        p.bulb((u,2.264,.324),(.028,.028,.018),HONEY,6,3)

def balcony(p,y,wood):
    p.box((0,y,.116),(3.16,.103,.552),wood)
    for j in range(15):
        x=-1.48+j*2.96/14
        p.box((x,y+.299,.327),(.042,.54,.042),wood if j%2==0 else LARCH)
        if j%7==0:
            p.box((x,y+.362,.327),(.073,.618,.073),wood)
            p.bulb((x,y+.682,.327),(.059,.065,.059),HONEY,6,3)
    for k in (.125,.421,.548):
        p.box((0,y+k,.327),(3.064,.055,.079),wood if k<.54 else LARCH)

def upper(p,b,kind,wood,slate,flag,seed):
    glass_x=0.
    if kind==1:
        c=V((0,b+.858,.011))
        p.tube(c,c+FRONT*.055,.631,.631,GLASS,28)
        p.ring(c+FRONT*.073,.609,.066,.062,wood,28)
        p.ring(c+FRONT*.113,.577,.011,.014,COPPER,28)
        p.ring(c+FRONT*.086,.371,.022,.044,wood,24)
        for s in (-1,1):
            p.box((.483*s,b+.858,.1),(.04,.632,.04),wood)
            p.box((0,b+.858+.481*s,.1),(.63,.04,.04),wood)
            lattice(p,1.145*s,b+.876,.026,.503,1.176,wood,2)
        planter(p,0,b+.205,.141,1.586,seed)
    elif kind==2:
        for u in (-1.198,1.198):
            lattice(p,u,b+.827,.038,.389,1.141,wood,2,False)
        p.box((0,b+.824,.088),(1.927,1.532,.265),wood)
        p.box((0,b+.242,.24),(1.954,.406,.184),flag)
        p.box((0,b+.473,.23),(2.051,.115,.311),CYPRESS)
        lattice(p,0,b+1.017,.228,1.824,.975,wood,6)
        for x in [-.78,-.26,.26,.78]:
            p.box((x,b+.265,.339),(.137,.137,.027),LARCH,rotation(FRONT,45))
        planter(p,-.072,b+.392,.438,1.745,seed)
    else:
        lattice(p,glass_x,b+.891,.016,2.81,1.325,wood,6 if not kind else 4,kind==0)
        if kind==0:
            balcony(p,b+.062,wood)
            planter(p,.74,b+.466,.42,1.203,seed)
        else:
            p.box((0,b+.176,.095),(2.887,.106,.216),COPPER)
            for j in range(6):
                p.box((-1.362+(seed%2)*2.068+j*.119,b+.851,.119),(.047,1.486,.19),LARCH)
            planter(p,.641 if seed%2==0 else -.641,b+.132,.231,1.224,seed)

def display(p,kind,wood,shade,seed):
    # Door and two shop windows. Create recessed glass, illuminated shelf tops
    # and real goods to provide parallax within each small display case.
    p.box((0,1.07,.014),(1.045,2.14,.088),DARK)
    for side in (-1,1):
        x=.241*side
        lattice(p,x,1.235,.089,.464,1.466,wood,2 if kind!=3 else 1,kind!=3)
        p.box((x,.319,.091),(.441,.352,.078),wood)
        trim(p,x,.325,.132,.369,.246,.029,.022,CYPRESS)
        p.tube((side*.074,.891,.155),(side*.074,1.145,.155),.017,.017,HONEY,6)
        x=1.021*side
        lattice(p,x,1.241,.057,.855,1.391,wood,2 if kind!=3 else 1,False)
        p.box((x,.393,.065),(.843,.25,.073),wood)
        p.box((x,.517,.104),(.917,.078,.277),LARCH)
        p.box((x,1.125,.104),(.834,.047,.186),CYPRESS)
        p.box((x,1.17,.077),(.754,.033,.11),MOON)
        p.box((x,1.879,.11),(.784,.115,.088),shade)
        codes=['B86B44','E2AA5D','7D423A','A3B98B','488071','E0CEA9','AB5654','AE8465']
        rng=random.Random(71+side*5+seed*13)
        for j in range(4):
            u=x+(j-1.5)*.164
            for k,h in enumerate([.571,1.167]):
                c=rng.choice(codes)
                ht=rng.uniform(.12,.315)
                if (seed+k)%4==0:
                    p.bulb((u,h+.13,.169),(.083,.122,.081),c,7,4)
                    p.tube((u,h+.189,.169),(u,h+.27,.169),.039,.055,c,6)
                elif (seed+k)%4==1:
                    for i in range(2):
                        p.bulb((u,h+.072+i*.096,.166),(.076,.058,.074),c,7,3)
                else:
                    p.box((u,h+.5*ht,.151),(.136,ht,.122),c)
                    p.box((u,h+.67*ht,.159),(.14,.04,.124),lit(c,1.59))
    p.box((0,.041,.153),(1.2,.08,.342),STONE)
    p.box((0,.098,.086),(1.137,.049,.21),HONEY)

def bay(index,params):
    stone,wood,slate,flag,shade,floors,motif=params
    p=Part('Bay%02d'%index)
    h=2.618+1.81*floors
    p.box((0,h*.5,-1.2),(3.193,h+.011,2.383),stone)
    p.box((0,.119,-1.2),(3.226,.244,2.442),'918C82')
    p.box((0,.222,-1.198),(3.244,.063,2.465),'BCB198')
    p.box((0,2.229,.012),(3.01,.513,.123),wood)
    for x in (-1.531,1.531):
        p.box((x,h*.5,.014),(.126,h,.149),wood)
        p.box((x,1.099,-2.36),(.122,2.139,.149),wood)
        p.box((x,.159,.062),(.197,.326,.234),STONE)
        for z in (-.51,-1.263,-2.019):
            p.box((x*1.043,h*.595,z),(.058,h*.78,.081),wood)
        for z in (-1.69,-.843):
            p.box((x*1.05,1.266,z),(.062,1.257,.629),NIGHT)
            p.box((x*1.066,1.266,z),(.029,1.313,.041),wood)
            for k in (-1,1):
                p.box((x*1.064,1.266+k*.626,z),(.069,.054,.761),wood)
    for j in range(floors+1):
        level=2.62+1.81*j
        p.box((0,level-.027,-1.202),(3.225,.178,2.512),wood)
        p.box((0,level-.011,-1.201),(3.234,.042,2.559),LARCH)
        if j<floors:
            upper(p,level,motif if j==0 else (motif+2)%4,wood,slate,flag,index)
            for x in (-.69,.69):
                p.box((x,level+.864,-2.397),(1.171,1.176,.037),NIGHT)
                for k in (-1,0,1):
                    p.box((x+k*.543,level+.864,-2.417),(.059,1.237,.065),wood)
                    p.box((x,level+.864+k*.594,-2.417),(1.174,.044,.065),wood)
            p.box((0,level+.397,-2.451),(3.091,.043,.078),wood)
    display(p,motif,wood,shade,index)
    sign(p,DARK,lit(flag,.62))
    for x in (-1.293,1.293):
        bracket(p,x,2.17,.133,.592)
        bracket(p,x,h-.297,.098,.594)
        if motif in (0,1):
            lantern(p,x,2.045,.429,.733)
    roof(p,h+.151,slate,wood,depth=.552 if motif==3 else .828)
    if motif in (0,1):
        roof(p,2.562,slate,wood,front=.617,back=-.043,depth=.236,overhang=True)
    else:
        for j in range(15):
            x=(j-7)*.209
            c=lit(flag,.97+.07*sin(j)) if j%3!=2 else 'EDDBB2'
            p.beam((x,2.806,-.031),(x,2.555,.639),.209,c,.041)
            p.box((x,2.488,.625),(.209,.162,.045),c)
            p.box((x,2.439,.651),(.197,.019,.014),HONEY)
        for u in (-1.407,1.407):
            p.tube((u,2.129,.023),(u,2.529,.603),.022,.022,BRONZE,6)
    export('lane_'+str(index),[p],(index%4*4,index//4*0.,index//4*-5.))

def build():
    for i,style in enumerate(BAYS):
        bay(i,style)
    for i,(key,c) in enumerate([('jade','205452'),('red','842D2B'),('indigo','2B4564'),('plum','684356')]):
        p=Part('Lintel')
        sign(p,DARK,c)
        for x in (-.68,.68):
            p.beam((x,2.164,-.113),(x,2.206,.221),.071,COPPER)
            p.beam((x,2.361,-.113),(x,2.306,.221),.071,COPPER)
        export('lintel_'+key,[p],(i*4.,0.,-9.))
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'arcade.blend'),compress=True)
    (SOURCE/'arcade.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
if __name__=='__main__':build()
