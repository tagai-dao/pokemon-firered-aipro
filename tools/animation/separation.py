"""Per-triangle minimum separating translation. Diagnostic only; never split a mesh."""
import numpy as np

def resolve(a,b,margin):
    a,b=np.asarray(a,float),np.asarray(b,float)
    if a.shape!=(3,3) or b.shape!=(3,3) or not np.isfinite([a,b]).all() or not np.isfinite(margin) or margin<=0:
        raise ValueError('invalid geometry or margin')
    x,y=[np.roll(t,-1,axis=0)-t for t in (a,b)]
    normals=np.cross([x[0],y[0]],[x[1],y[1]])
    if min(np.linalg.norm(normals,axis=1))<1e-14:raise ValueError('degenerate face')
    axes=np.vstack((normals,np.cross(x[:,None],y).reshape(-1,3),np.cross(x,normals[0]),np.cross(y,normals[1])))
    lengths=np.linalg.norm(axes,axis=1)
    valid=lengths>1e-14
    axes=axes[valid]/lengths[valid,None]
    left,right=a@axes.T,b@axes.T
    forward=left.max(0)-right.min(0)
    reverse=right.max(0)-left.min(0)
    depths=np.minimum(forward,reverse)
    k=int(depths.argmin())
    if depths[k]<0:return np.zeros(3)
    axis=axes[k] if forward[k]<=reverse[k] else -axes[k]
    return axis*(depths[k]+margin)

def screen(folder,here):
    import csv,json,hashlib
    from exact_contact import check
    from collections import defaultdict
    groups=defaultdict(list)
    with (here/'contact_pairs.csv').open(encoding='utf-8-sig') as f:
        for row in csv.reader(f):
            if row[2]=='分离后外露':groups[int(row[0])].append(row)
    report=json.loads((here/'rig_report.json').read_text())['rows']
    records=[]
    for i,rows in groups.items():
        meta=report[i-1]
        path=here.parents[1]/'project'/meta['path'][6:]
        if hashlib.sha256(path.read_bytes()).hexdigest()!=meta['sha256']:raise ValueError(path)
        with (folder/f'{i}.bin').open('rb') as f:
            from rig_contacts import load_pose
            ident,name,_,labels,faces,pose,_,_=load_pose(f)
            assert (ident,name)==(i,meta['path'])
            for label in labels:
                frames=[pose() for _ in range(7)]
                if label==labels[0]:scale=float(np.linalg.norm(np.ptp(frames[-1],axis=0)))
                for row in rows:
                    if row[3]!=label:continue
                    a,b=[frames[int(row[4])//5][faces[int(j)]].astype(float) for j in row[5:7]]
                    delta=resolve(a,b,scale*.0001)
                    valid=check(a,b,scale)
                    passed=valid and np.linalg.norm(delta)>0 and not check(a,b+delta,scale) and not resolve(a,b+delta,scale*.0001).any()
                    records.append(row[:8]+row[11:13]+[float(np.linalg.norm(delta)/scale),bool(passed)])
    if len(records)!=sum(map(len,groups.values())):raise RuntimeError('missing pair')
    with (here/'separation.csv').open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f)
        w.writerow(['编号','角色','分类','状态','步','面A','面B','方向数','表面A','表面B','相对分离距离','独立面验证通过'])
        w.writerows(records)
    print(len(groups),len(records),sum(bool(r[-1]) for r in records))

if __name__=='__main__':
    import sys
    from pathlib import Path
    here=Path(__file__).resolve().parent
    sys.path.insert(0,str(here))
    screen(Path(sys.argv[-1]),here)
