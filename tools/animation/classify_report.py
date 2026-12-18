"""Join persistent intersections with visibility probes, preserving every row."""
from pathlib import Path
from collections import Counter
from bisect import bisect_right
import csv, json, hashlib,sys

here=Path(__file__).resolve().parent
folder=Path(sys.argv[1])
roster=json.loads((here/'rig_report.json').read_text())['rows']
result=[]
details=[]
reasons={'distant':'原先分离','uncertain':'关系待核','contact_zone':'既有接触区','baseline':'基准已接触','seam':'共点接缝'}
for row in roster:
    n=row['id']
    data=json.loads((folder/f'{n}.visible').read_text())
    src=here.parents[1]/'project'/row['path'][6:]
    if data['id']!=n or data['path']!=row['path'] or hashlib.sha256(src.read_bytes()).hexdigest()!=row['sha256']:
        raise ValueError(n)
    precision={(k,i,j):(bits,ok,length) for k,i,j,bits,ok,length in json.loads((folder/f'{n}.precise').read_text())}
    surfaces=data['surfaces']
    ends=[s[-1] for s in surfaces]
    def where(i):
        k=bisect_right(ends,i)
        return '%s#%d:%d'%(surfaces[k][0],surfaces[k][1],i-(ends[k-1] if k else 0))
    candidates=[]
    for state,stats in row['states'].items():
        d=data['states'][state]
        pairs=d['pairs']
        if len(pairs)!=stats['crossings'] or len(set((p[0],p[1]) for p in pairs))!=len(pairs):
            raise ValueError((n,state))
        for a,b,kind,gap,frame,length,views in pairs:
            if not (0<=a<b<ends[-1] and -1<=views<=16):raise ValueError((n,a,b))
            bits=[]
            if views<0:
                bits,ok,minimum=precision.pop((state,a,b))
                if minimum>1e-9:raise ValueError((n,state,a,b))
                task='微小交线' if ok else '不满足持续条件'
            elif not views:task='未见外露'
            elif kind=='distant':task='分离后外露'
            elif kind=='uncertain':task='外露待核'
            elif kind=='contact_zone':task='接触区外露'
            else:task='原有接触或接缝外露'
            item=[task,state,frame,a,b,views,length,reasons[kind],gap,where(a),where(b),"".join("Y" if x else "N" for x in bits)]
            candidates.append(item)
    if precision:raise ValueError(n)
    if not candidates:continue
    candidates.sort(key=lambda p:(p[0]=='分离后外露',p[5]>0,p[6],p[5]),reverse=True)
    counts=Counter(p[0] for p in candidates)
    result.append(dict(id=n,name=row['name'],preview=row['preview'],route=row['route'],counts=counts,
        exposed=sum(p[5]>0 for p in candidates),total=len(candidates),top=candidates[0],
        states={k:dict(Counter(p[0] for p in candidates if p[1]==k)) for k in row['states']}))
    details.extend([n,row['name'],*p] for p in candidates)
if len(result)!=sum(r['cross_pairs']>0 for r in roster):raise ValueError('missing models')
counts=Counter(p[2] for p in details)
print(len(result),len(details),counts)
print('visible',sum(bool(r['exposed']) for r in result),'separated',sum(bool(r['counts']['分离后外露']) for r in result))
with (here/'contact_pairs.csv').open('w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f)
    w.writerow(['序号','名称','分类','状态','采样步','面A','面B','可见方向数','相对交线长度','基准关系','基准包围盒间距比','网格A#表面:局部面','网格B#表面:局部面','边界复算七次结果'])
    w.writerows(details)
(here/'contact_summary.json').write_text(json.dumps(dict(counts=counts,rows=result),ensure_ascii=False,indent=1))
