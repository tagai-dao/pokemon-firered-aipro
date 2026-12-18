"""Blender: sample evaluated, triangulated meshes in world space."""
import bpy, json, itertools
from pathlib import Path
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parent

def intersections():
    deps = bpy.context.evaluated_depsgraph_get()
    objects = []
    for ob in sorted(bpy.context.scene.objects, key=lambda o:o.name):
        if ob.type != 'MESH' or ob.hide_render:
            continue
        obj = ob.evaluated_get(deps)
        mesh = obj.to_mesh()
        try:
            mesh.calc_loop_triangles()
            vertices = [obj.matrix_world @ v.co for v in mesh.vertices]
            faces = [tuple(t.vertices) for t in mesh.loop_triangles]
            if faces:
                tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
                objects.append((ob.name, tree, faces))
        finally:
            obj.to_mesh_clear()
    hits = set()
    for (a, first, faces), (b, second, _) in itertools.combinations_with_replacement(objects,2):
        for i,j in first.overlap(second):
            if a == b and (i >= j or not set(faces[i]).isdisjoint(faces[j])):
                continue
            hits.add((a,b,i,j))
    return hits

def scan(path):
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    scene.frame_set(scene.frame_start)
    base = intersections()
    counts, streak, longest = {}, {}, {}
    for frame in range(scene.frame_start+1, scene.frame_end+1):
        scene.frame_set(frame)
        added = intersections() - base
        counts[frame] = len(added)
        streak = {pair:streak.get(pair,0)+1 for pair in added}
        for pair,n in streak.items():
            longest[pair] = max(longest.get(pair,0),n)
    return dict(baseline=len(base),new_pairs_per_frame=counts,
                persistent_pairs=sum(v>=3 for v in longest.values()),
                top=[[*p,n] for p,n in sorted(longest.items(),key=lambda t:(-t[1],t[0]))[:10]])

def self_test():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    def surface(name, points, faces):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        return obj
    surface('floor',[(-1,-1,0),(1,-1,0),(1,1,0),(-1,1,0)],[(0,1,2),(0,2,3)])
    tip = surface('tip',[(0,-0.6,-1),(0,-0.4,1),(0.3,-0.4,1)],[(0,1,2)])
    tip.location.z = 2
    assert not intersections(), 'adjacent or separated faces flagged'
    tip.location.z = 0
    assert intersections() == {('floor','tip',0,0)}, 'crossing missed'
    print('PASS adjacent, separated and crossing triangles')

if '--self-test' in __import__('sys').argv:
    self_test()
else:
    report = {}
    for path in sorted((root/'out').glob('*.blend')):
        report[path.stem] = scan(path)
        print(path.stem,report[path.stem]['persistent_pairs'],flush=True)
    if not report:
        raise ValueError("Missing .blend inputs")
    (root/'mesh_contacts.json').write_text(json.dumps(report,indent=2)+'\n')
