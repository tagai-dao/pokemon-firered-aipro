"""Offline evaluation of existing Godot bone matrices. Run inside Blender."""
from pathlib import Path
import json,sys
import numpy as np
from mathutils.bvhtree import BVHTree

def array(f,n,dtype='<f4'):
    return np.frombuffer(f.read(n*4),dtype=dtype,count=n)

def load_pose(f):
    ident,path,mode,labels=json.loads(f.readline())
    parts=[]
    surfaces=[]
    count=0
    faces=[]
    while True:
        meta=json.loads(f.readline())
        if not meta:break
        name,s,n,k,b,w=meta
        points=array(f,n*3).reshape(n,3)
        idx=array(f,k,'<i4').reshape(-1,3)
        assert idx.min()>=0 and idx.max()<n
        faces.extend((idx+count).tolist())
        surfaces.append([name,s,len(faces)])
        count+=n
        joints=weights=None
        if b:
            joints=array(f,n*w,'<i4').reshape(n,w)
            weights=array(f,n*w).reshape(n,w)
            assert joints.max()<b and joints.min()>=0
        parts.append((np.column_stack((points,np.ones(n,dtype='f'))),b,joints,weights))
    def pose():
        vertices=[]
        for v,b,j,w in parts:
            m=array(f,max(1,b)*12).reshape(-1,4,3)
            if b:
                t=np.einsum('ij,ijkl->ikl',w,m[j])
                vertices.append(np.einsum('ij,ijk->ik',v,t))
            else:vertices.append(v@m[0])
        out=np.concatenate(vertices)
        assert np.isfinite(out).all()
        return out
    return ident,path,mode,labels,faces,pose,surfaces,count

def audit(f):
    ident,path,mode,labels,faces,pose,surfaces,count=load_pose(f)
    if MODE=='exact':
        from exact_contact import check,repeated
        report=json.loads((Path(folder)/f'{ident}.visible').read_text())
        results=[]
        for label in labels:
            poses=[pose() for _ in range(7)]
            if label==labels[0]:scale=float(np.linalg.norm(np.ptp(poses[-1],axis=0)))
            for i,j,*rest in report['states'][label]['pairs']:
                if rest[-1]!=-1:continue
                bits=[check(v[faces[i]],v[faces[j]],scale) for v in poses]
                from crossing_visibility import segments
                lengths=[float(segments(v[faces[i]][None].astype(float)/scale,v[faces[j]][None].astype(float)/scale)[0][0]) for v in poses]
                results.append([label,i,j,bits,repeated(bits),max(min(lengths[k:k+3]) for k in range(5))])
        return results
    if MODE=='visibility':
        from crossing_visibility import measure
        report=json.loads((Path(folder)/f'{ident}.classified').read_text())
        for label in labels:
            poses=[pose() for _ in range(7)]
            if label==labels[0]: scale=float(np.linalg.norm(np.ptp(poses[-1],axis=0)))
            state=report['states'][label]
            if state['pairs']:measure(state['pairs'],faces,poses,scale)
        assert not f.read(1)
        return report
    # Fit a whole-body affine transform to remove translation, rotation and
    # uniform or anisotropic squash. Residuals indicate internal deformation.
    if MODE=='shape':
        shape={}
        stride=max(1,count//1024)
        for label in labels:
            poses=[pose()[::stride].astype(float) for _ in range(7)]
            if not shape:scale=float(np.linalg.norm(np.ptp(poses[-1],axis=0)))
            x=np.column_stack((poses[0],np.ones(len(poses[0]))))
            inv=np.linalg.pinv(x)
            residuals=[np.linalg.norm(v-x@(inv@v),axis=1) for v in poses[1:]]
            shape[label]=round(float(np.max(residuals))/scale,7)
        assert not f.read(1)
        return shape
    face_sets=list(map(set,faces))
    indices=np.asarray(faces,dtype=np.int32)
    def straddles(a,b):
        normal=np.cross(b[:,1]-b[:,0],b[:,2]-b[:,0])
        distance=np.einsum("ijk,ik->ij",a-b[:,:1],normal)
        epsilon=np.linalg.norm(normal,axis=1)*scale*0.0005
        return (distance.min(axis=1)<-epsilon)&(distance.max(axis=1)>epsilon)
    def hits(v):
        tree=BVHTree.FromPolygons(v.tolist(),faces,all_triangles=True)
        pairs=[(i,j) for i,j in tree.overlap(tree) if i<j and face_sets[i].isdisjoint(face_sets[j])]
        if MODE=='classify' and baseline:
            raw.update(pairs)
        if MODE not in ('crossing','classify') or not pairs:return set(pairs)
        a,b=np.asarray(pairs,dtype=np.int32).T
        va,vb=v[indices[a]],v[indices[b]]
        keep=straddles(va,vb)&straddles(vb,va)
        return {pairs[i] for i in np.flatnonzero(keep)}
    raw=set()
    summary={}
    def classify(pairs):
        # Test against the original reference pose, not the current thresholds.
        records=[]
        for i,j in sorted(pairs):
            a,b=indices[i],indices[j]
            gap=np.maximum(0,np.maximum(ref[a].min(0)-ref[b].max(0),ref[b].min(0)-ref[a].max(0)))
            distance=float(np.linalg.norm(gap))/scale
            if (i,j) in raw:
                reason='baseline'
            elif set(weld[a])&set(weld[b]):
                reason='seam'
            elif distance>0.02:
                reason='distant'
            elif i in touched and j in touched:
                reason='contact_zone'
            else:
                reason='uncertain'
            records.append([i,j,reason,round(distance,7)])
        return records
    for label in labels:
        poses=[pose() for _ in range(7)]
        if not summary:
            scale=float(np.linalg.norm(np.ptp(poses[-1],axis=0)))
            assert scale>0
            baseline=True
            base=hits(poses[-1])
            baseline=False
            if MODE=='classify':
                ref=poses[-1]
                # Weld only for analysis. Do not alter mesh topology or UVs.
                weld=np.unique(np.rint(ref/(scale*1e-5)).astype(np.int64),axis=0,return_inverse=True)[1].reshape(-1)
                touched={i for pair in raw for i in pair}
        counts=[]
        history=[]
        persistent=set()
        for v in poses:
            added=hits(v)-base
            counts.append(len(added))
            history.append(added)
            if len(history)>=3:persistent.update(set.intersection(*history[-3:]))
        travel=max(float(np.linalg.norm(v-poses[0],axis=1).max()) for v in poses)/scale
        summary[label]=dict(max_displacement=round(travel,7),new_pairs=counts,
            sustained=len(persistent),examples=sorted(persistent)[:3])
        if MODE=='classify':
            summary[label]['pairs']=classify(persistent)
    assert not f.read(1)
    return dict(surfaces=surfaces,id=ident,path=path,route=mode,vertices=count,triangles=len(faces),baseline=len(base),states=summary)

if __name__=='__main__':
    folder,worker,total,*options=sys.argv[sys.argv.index('--')+1:]
    sys.path.insert(0,str(Path(__file__).parent))
    MODE=options[0] if options else 'contacts'
    for i in sorted(range(1+int(worker),259,int(total)),key=lambda i:-(Path(folder)/f"{i}.bin").stat().st_size):
        out=Path(folder)/(f'{i}.shape' if MODE=='shape' else f'{i}.cross' if MODE=='crossing' else f'{i}.classified' if MODE=='classify' else f'{i}.json')
        if MODE=='visibility':out=Path(folder)/f'{i}.visible'
        if MODE=='exact':
            out=Path(folder)/f'{i}.precise'
            if not any(p[6]<0 for s in json.loads(out.with_suffix('.visible').read_text())['states'].values() for p in s['pairs']):
                out.write_text('[]')
        if out.exists():continue
        if MODE=='visibility':
            import time
            for _ in range(900):
                if out.with_suffix('.classified').exists():break
                time.sleep(1)
            time.sleep(.03)
        with out.with_suffix('.bin').open('rb') as f:
            row=audit(f)
        out.write_text(json.dumps(row))
        print('checked',i,flush=True)
