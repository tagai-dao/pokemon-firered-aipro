from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).parent))
import numpy as np
from crossing_visibility import segments,measure
a=np.array([[-1,-1,0],[1,-1,0],[0,1,0]],float)
b=np.array([[0,-.5,-1],[0,-.5,1],[0,.5,0]],float)
for p,q in [(a,b),(b,a),(a[::-1],b)]:
    length,center=segments(p[None],q[None])
    assert np.allclose(length,1) and np.allclose(center,0)
for q in (a,b+[3,0,0],b*[1,1,.00001],a*0):
    assert not segments(a[None],q[None])[0].any()
v=np.vstack([a,b])
faces=[[0,1,2],[3,4,5]]
pair=[[0,1]]
measure(pair,faces,[v]*7,4.)
assert pair[0][-1]>0
pair=[[0,1]]
measure(pair,faces,[v,v,np.vstack([a,b+[3,0,0]]),v,v,np.vstack([a,b+[3,0,0]]),v],4.)
assert pair==[[0,1,-1,0,-1]]
print('PASS intersections, winding, separation, degeneracy, visibility and temporal filtering')
