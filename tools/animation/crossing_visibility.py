"""Estimate visibility at the longest crossing segment. Not an animation pass."""
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils import Vector

def cut(a,b):
    # Interpolate both edges that cross B's plane. Keep strict straddles only.
    n=np.cross(b[:,1]-b[:,0],b[:,2]-b[:,0])
    d=np.einsum('ijk,ik->ij',a-b[:,:1],n)
    eps=np.linalg.norm(n,axis=1)*.0005
    valid=(d.min(axis=1)<-eps)&(d.max(axis=1)>eps)
    j=np.arange(len(a))
    low=d.argmin(axis=1)
    high=d.argmax(axis=1)
    mid=np.where(low==high,0,3-low-high)
    def edge(i,k):
        diff=d[j,i]-d[j,k]
        t=np.divide(d[j,i],diff,out=np.zeros_like(diff),where=diff!=0)
        return a[j,i]+(a[j,k]-a[j,i])*t[:,None]
    return valid,edge(low,high),edge(mid,np.where(d[j,mid]<0,high,low))

def segments(a,b):
    va,p,q=cut(a,b)
    vb,r,s=cut(b,a)
    u=q-p
    length=np.linalg.norm(u,axis=1)
    u/=np.maximum(length[:,None],1e-15)
    lo,hi=np.sort([np.sum((v-p)*u,axis=1) for v in (r,s)],axis=0)
    lo=np.maximum(0,lo)
    hi=np.minimum(hi,length)
    return np.where(va&vb,np.maximum(0,hi-lo),0),p+u*((lo+hi)*.5)[:,None]

def measure(pairs,faces,poses,scale):
    i,j=np.asarray([row[:2] for row in pairs]).T
    f=np.asarray(faces)
    ii,jj=f[i],f[j]
    lengths,centers=zip(*(segments(v[ii].astype(float)/scale,v[jj].astype(float)/scale) for v in poses))
    lengths=np.array(lengths)
    # Select the strongest point within a continuous run of >=3 observations.
    valid=lengths>1e-9
    run=valid[:-2]&valid[1:-1]&valid[2:]
    mask=np.zeros_like(valid)
    for k in range(3):mask[k:k+5]|=run
    peak=np.argmax(np.where(mask,lengths,0),axis=0)
    rays=[Vector((np.sin(t),h,np.cos(t))).normalized() for h in (0,.55) for t in np.arange(8)*np.pi/4]
    for frame in np.unique(peak):
        tree=BVHTree.FromPolygons((poses[frame]/scale).tolist(),faces,all_triangles=True)
        for k in np.flatnonzero(peak==frame):
            if not mask[frame,k]:
                pairs[k].extend([-1,0,-1])
                continue
            p=Vector(centers[frame][k])
            # From outside toward the seam, first surface must be at the seam.
            seen=0
            for direction in rays:
                _,_,face,dist=tree.ray_cast(p+direction*3,-direction,3.0001)
                if face in (int(i[k]),int(j[k])) and abs(dist-3)<.0001:seen+=1
            pairs[k].extend([int(frame)*5,round(float(lengths[frame,k]),8),seen])
