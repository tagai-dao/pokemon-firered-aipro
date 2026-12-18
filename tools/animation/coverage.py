"""Read-only GLB animation readiness inventory, including nested variants."""
import csv, json, struct
from pathlib import Path

base = Path(__file__).resolve().parents[2] / 'project/assets/aipro_3d'

def inspect(path):
    with path.open('rb') as stream:
        magic, version, size, n, kind = struct.unpack('<4sIII4s', stream.read(20))
        if (magic, version, size, kind) != (b'glTF', 2, path.stat().st_size, b'JSON'):
            raise ValueError(path)
        doc = json.loads(stream.read(n))
    nodes = doc['nodes']
    joints = {j for skin in doc.get('skins', []) for j in skin['joints']}
    animated = set()
    clips = []
    for clip in doc.get('animations', []):
        clips.append(clip.get('name', 'unnamed'))
        for channel in clip['channels']:
            target = channel['target'].get('node')
            if target is not None:
                if not 0 <= target < len(nodes):
                    raise ValueError(path)
                animated.add(target)
    missing = sorted({'idle','walk','run','attack','hurt'} - {c.lower() for c in clips})
    return (path.relative_to(base),len(joints),len(animated & joints),len(animated - joints),
            '|'.join(clips),'|'.join(missing))

if __name__ == '__main__':
    rows = [inspect(p) for p in sorted(base.rglob('*.glb'))]
    with Path(__file__).with_name('coverage.csv').open('w',newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['path','joints','targeted_joints','targeted_other_nodes','clips','missing_exact_names'])
        writer.writerows(rows)
    print(len(rows),'files,',sum(bool(r[4]) for r in rows),'with clips,',sum(not r[5] for r in rows),'all five names')
