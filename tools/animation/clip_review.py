"""Audit existing embedded GLB transform keys. No engine or visual claims."""
from optimize_glb import read, root
from pathlib import Path
import json, math, struct
from collections import Counter
from functools import lru_cache


def inspect(path):
    doc, blobs = read(path.read_bytes())

    @lru_cache(maxsize=256)
    def values(i, shape):
        a = doc['accessors'][i]
        assert a['type'] == shape and a['componentType'] == 5126 and 'sparse' not in a
        codec = struct.Struct({'SCALAR':'<f','VEC3':'<3f','VEC4':'<4f'}[shape])
        view = a['bufferView']
        stride = doc['bufferViews'][view].get('byteStride', codec.size)
        off = a.get('byteOffset', 0)
        assert off >= 0 and stride >= codec.size and a['count'] > 0
        result = [codec.unpack_from(blobs[view], off+j*stride) for j in range(a['count'])]
        assert all(math.isfinite(t) for row in result for t in row)
        return result

    clips = []
    for clip in doc.get('animations', []):
        moving = Counter()
        interpolation = Counter()
        targets = set()
        errors = []
        end = 0
        for j, ch in enumerate(clip['channels']):
            try:
                n = ch['target']['node']
                kind = ch['target']['path']
                assert 0 <= n < len(doc['nodes']) and (n,kind) not in targets
                targets.add((n,kind))
                s = clip['samplers'][ch['sampler']]
                mode = s.get('interpolation','LINEAR')
                assert mode in ('STEP','LINEAR')
                interpolation[mode] += 1
                times = values(s['input'],'SCALAR')
                assert times[0][0] >= 0 and all(x < y for x,y in zip(times,times[1:]))
                end = max(end,times[-1][0])
                assert kind in ('rotation','translation','scale')
                keys = values(s['output'],'VEC4' if kind=='rotation' else 'VEC3')
                assert len(keys)==len(times)
                if kind=='rotation':
                    assert all(abs(math.hypot(*r)-1)<1e-3 for r in keys)
                    opposite = tuple(-v for v in keys[0])
                    changed = any(min(math.dist(r,keys[0]),math.dist(r,opposite))>1e-4 for r in keys[1:])
                else:
                    changed = any(math.dist(r,keys[0])>1e-5 for r in keys[1:])
                if changed:
                    moving[kind]+=1
            except (AssertionError,KeyError,IndexError,struct.error) as e:
                errors.append([j,type(e).__name__])
        clips.append(dict(name=clip['name'],seconds=end,channels=len(clip['channels']),
                          interpolation=interpolation, moving=moving, errors=errors,
                          valid_motion=bool(moving and not errors and end>0)))
    names = {c['name'] for c in clips if c['valid_motion']}
    return dict(path=str(path.relative_to(root)), clips=clips,
                locomotion={'Run','Walk'}<=names, battle={'Attack','Hurt'}<=names,
                five={'Idle','Run','Walk','Attack','Hurt'}<=names,
                visual_certification='unverified')


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Run without -O')
    rows = [inspect(root/'kanto'/f'{i}.glb') for i in range(1,152)]
    rows.extend(inspect(p) for p in sorted(root.glob('*.glb')))
    clips = [c for r in rows for c in r['clips']]
    counts = dict(models=len(rows), embedded=sum(bool(r['clips']) for r in rows),
                  clips=len(clips), channels=sum(c['channels'] for c in clips),
                  invalid_tracks=sum(len(c['errors']) for c in clips),
                  moving_clips=sum(c['valid_motion'] for c in clips),
                  moving_by_name=Counter(c['name'] for c in clips if c['valid_motion']),
                  **{k:sum(r[k] for r in rows) for k in ['locomotion','battle','five']})
    Path(__file__).with_suffix('.json').write_text(json.dumps(dict(summary=counts,models=rows),indent=1)+'\n')
    print(counts)
    print([(r['path'],c['name']) for r in rows for c in r['clips'] if not c['valid_motion']][:12])
