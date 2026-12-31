"""Three removable embroidered pads, measured in the mount's local metres.

Run saddle_fit.py on the isolated portrait fixture to check contact points.
Each exported piece has the mount's pivot and forward +Z, not its own centre.
No edits are made to the supplied skinned characters.
"""
from math import sin,cos,tau,pi,sqrt
import json
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import Part,bpy,INVENTORY,SOURCE,V,SIDE,UP,FRONT,export,rotation,lit

GOLD='E5B360'
EDGE='FCE4A4'
LEATHER='793C31'
TEA='BB5437'
BLUE='126270'
JADE='459587'
SATIN='E9D6AA'
INK='243948'
TAN='D78E51'
RED='A63032'


def piping(p,curve,r,col,segments=7):
    # Parallel transport avoids twisting along the curved rim.
    rings=[]
    prior=None
    for j,v in enumerate(curve):
        d=(curve[min(j+1,len(curve)-1)]-curve[max(j-1,0)]).normalized()
        a=(prior-d*prior.dot(d)).normalized() if prior is not None else d.cross(UP if abs(d.y)<.86 else FRONT).normalized()
        prior=a
        b=d.cross(a)
        rings.append([p.point(v+(a*cos(k*tau/segments)+b*sin(k*tau/segments))*r,col) for k in range(segments)])
    for a,b in zip(rings,rings[1:]):
        for j in range(segments):p.face([a[j-1],a[j],b[j],b[j-1]],True)
    p.face(rings[0][::-1])
    p.face(rings[-1])


def pad(p,centre,w,length,curve,thick,tone):
    # Squared-off corners with a curved pommel and a padded cantle.
    count=40
    rings=[]
    def v(t,s,h):
        x=sin(t);z=cos(t)
        x=(abs(x)**.57)*(1 if x>0 else -1)
        z=(abs(z)**.57)*(1 if z>0 else -1)
        rise=-curve*(x*s)**2+.040*(z*s)**4
        return centre+V((x*w*s*(1.-.06*z),rise+h,z*length*s))
    for s,h,c in [(1.,-thick,LEATHER),(1.008,-thick*.41,tone),(1.,-.009,tone),
                  (.986,-.002,GOLD),(.95,.0,EDGE),(.899,.006,INK),(.842,.007,tone),
                  (.808,.01,GOLD),(.79,.011,tone),(.64,.012,tone),(.46,.01,tone),(.22,.011,tone),(.001,.012,tone)]:
        rings.append([p.point(v(tau*i/count,s,h),c)for i in range(count)])
    for a,b in zip(rings,rings[1:]):
        for j in range(count):p.face([a[j-1],a[j],b[j],b[j-1]],True)
    p.face(rings[0][::-1])
    p.face(rings[-1])
    for j in range(18):
        a=tau*j/18.
        path=[v(a+u*.021,.889,.014) for u in (-1.,0.,1.)]
        piping(p,path,.004,EDGE,5)


def hoop(p,c,rx,ry,color):
    path=[c+FRONT*rx*cos(tau*j/24)+UP*ry*sin(tau*j/24) for j in range(25)]
    piping(p,path,.009,color)


def tie(p,c,s,tone):
    p.tube(c-SIDE*.003,c+SIDE*.012*s,.053,.053,LEATHER,14)
    p.tube(c+SIDE*.012*s,c+SIDE*.021*s,.044,.044,GOLD,12)
    p.tube(c+SIDE*.021*s,c+SIDE*.025*s,.032,.029,tone,10)
    p.bulb(c+SIDE*.027*s,(.009,.016,.016),SATIN)
    q=c-UP*.096
    p.tube(c-UP*.045,q,.006,.008,RED,7)
    p.bulb(q,(.017,.016,.018),GOLD)
    for j in range(5):
        n=V((s*.007*j,-.058,-.012*j))
        p.tube(q,q+n,.008,.009,TEA if j%2 else RED,6)


def handles(p,base,gap,bar_height,reach,tone):
    # A slim lacquered cross-grip passes just through the curled fingers.
    bar=V((0,bar_height,reach))
    p.tube(bar-SIDE*(gap+.048),bar+SIDE*(gap+.048),.0155,.0155,GOLD,10)
    p.bulb(bar,(.024,.024,.024),tone)
    for s in [-1,1]:
        a=base+SIDE*.096*s
        b=bar+SIDE*.102*s
        path=[a.lerp(b,i/11)+FRONT*(sin(i*pi/11)*.038)for i in range(12)]
        piping(p,path,.017,LEATHER)
        for q in [a,b]:p.bulb(q,(.023,.024,.023),GOLD)
        grip=bar+SIDE*gap*s
        p.tube(grip-SIDE*.049,grip+SIDE*.049,.023,.023,INK,10)
        for u in [-1,1]:
            end=grip+SIDE*.052*u
            p.tube(end-SIDE*.006,end+SIDE*.006,.024,.024,TAN,10)
        p.bulb(grip+SIDE*s*.065,(.018,.022,.022),GOLD,10,6)


def saddle(key,centre,width,length,dip,handle,foot,cloth,trim):
    p=Part('Saddle')
    home=V(centre)
    pad(p,home-UP*.019,width,length,dip,.084,cloth)
    pad(p,home+UP*.012,.239,min(.226,length*.94),.052,.063,trim)
    ridge=home-FRONT*length*.803+UP*.052
    p.bulb(ridge,(.204,.055,.065),LEATHER,16,8)
    piping(p,[ridge+V((.205*cos(j*pi/16),.054*sin(j*pi/16),.001)) for j in range(17)],.008,TAN)
    for s in [-1,1]:
        fastener=home+V((s*width*.973,-dip*.886,-length*.52))
        tie(p,fastener,s,trim)
        x,y,z=foot
        corner=V((s*x,y,z))
        aa=home+V((s*width*.741,-dip*.53-.018,.038))
        for u in [-1,1]:
            start=aa+FRONT*(.045*u)
            end=corner+FRONT*.045*u
            p.beam(start,end,.023,LEATHER,.014)
            p.bulb(start,(.02,.016,.021),GOLD)
        hoop(p,corner,.068,.062,GOLD)
        p.beam(corner-SIDE*.055-UP*.049,corner+SIDE*.055-UP*.049,.028,INK,.088)
    gap,y,z=handle
    handles(p,home+FRONT*(length*.88),gap,y,z,trim)
    export('saddle_'+key,[p],((len(INVENTORY)%3)*1.71,0.,0.))


def build():
    saddle('sea',(0,1.622,-.147),.555,.267,.206,(.181,1.798,.118),(.521,1.489,-.183),BLUE,TEA)
    saddle('sky',(0,1.412,-.257),.368,.236,.177,(.148,1.579,.129),(.459,1.156,-.281),TEA,BLUE)
    saddle('land',(0,1.024,.316),.35,.169,.261,(.205,1.459,.582),(.326,.734,.368),BLUE,TAN)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'saddles.blend'),compress=True)
    (SOURCE/'saddles.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')


if __name__=='__main__':
    build()
