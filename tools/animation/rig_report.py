"""Join existing animation checks. Never award a visual pass from numeric evidence."""
from pathlib import Path
from collections import Counter
import csv, json, sys, hashlib

here=Path(__file__).resolve().parent
source=here.parents[1]/'project/assets/aipro_3d'
folder=Path(sys.argv[1])
clips=json.loads((here/'clip_review.json').read_text())['models']
names=list(csv.reader((here/'roster-review.csv').open(encoding='utf-8-sig')))[1:]
if len(names)!=len(clips) or len(names)!=258:
    raise ValueError('Unexpected roster; regenerate and reconcile before running')
rows=[]
for i,(clip,meta) in enumerate(zip(clips,names),1):
    entry=json.loads((folder/f'{i}.json').read_text())
    key=clip['path']
    if entry['id']!=i or entry['path']!='res://assets/aipro_3d/'+key or meta[1]!='models/'+Path(key).name:
        raise ValueError((i,key))
    entry['name']=meta[2]
    entry['sha256']=hashlib.sha256((source/key).read_bytes()).hexdigest()
    entry['preview']=meta[1]
    entry['embedded']=len(clip['clips'])
    entry['visual']='未认证'
    states=entry['states']
    shape=json.loads((folder/f'{i}.shape').read_text())
    cross=json.loads((folder/f'{i}.cross').read_text())
    for field in ('id','vertices','triangles','path','route'):
        if cross[field]!=entry[field]:raise ValueError((i,field))
    entry['cross_baseline']=cross['baseline']
    entry['rigid']=[k for k,r in shape.items() if r<0.0001]
    for state,item in states.items():
        result=cross['states'][state]
        if result['max_displacement']!=item['max_displacement']:raise ValueError((i,state))
        item['crossings']=result['sustained']
        item['cross_examples']=result['examples']
        item['internal_motion']=shape[state]
        if len(item['new_pairs'])!=7 or item['max_displacement']<0:
            raise ValueError((i,state))
    entry['still']=[k for k,v in states.items() if v['max_displacement']<0.0001]
    entry['peak']=max(states,key=lambda k:states[k]['sustained'])
    entry['pairs']=states[entry['peak']]['sustained']
    entry['cross_peak']=max(states,key=lambda k:states[k]['crossings'])
    entry['cross_pairs']=states[entry['cross_peak']]['crossings']
    rows.append(entry)
counts=dict(models=len(rows),routes=dict(Counter(r['route'] for r in rows)),
            states=dict(Counter(k for r in rows for k in r['states'])),
            frames=sum(7*len(r['states']) for r in rows),
            cross_flagged=sum(r["cross_pairs"]>0 for r in rows),flagged=sum(r['pairs']>0 for r in rows),rigid_states=sum(len(r['rigid']) for r in rows),low_motion=sum(bool(r['still']) for r in rows))
print(counts)
(here/'rig_report.json').write_text(json.dumps(dict(summary=counts,rows=rows),ensure_ascii=False,indent=1)+'\n')
with (here/'rig_review.csv').open('w',encoding='utf-8-sig',newline='') as f:
    writer=csv.writer(f)
    writer.writerow(['编号','角色','模型','路径类型','内置片段数','顶点数','三角面数','已采样','极低位移','内部变化极低','持续重叠最多的状态','持续候选对数','跨面峰值状态','持续跨面对数','视觉认证'])
    for r in rows:
        writer.writerow([r['id'],r['name'],r['path'],r['route'],r['embedded'],r['vertices'],r['triangles'],'|'.join(r['states']),'|'.join(r['still']),'|'.join(r['rigid']),r['peak'] if r['pairs'] else '',r['pairs'],r['cross_peak'] if r['cross_pairs'] else '',r['cross_pairs'],r['visual']])
