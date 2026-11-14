"""Build FireRed AIPRO GLBs from the converted Blender trainer files."""
from math import cos, pi, sin, tau
from pathlib import Path
import argparse
import re

import bpy
from mathutils import Quaternion, Vector

SOURCE = Path(__file__).resolve().parent
DESTINATION = SOURCE.parents[1] / "project" / "assets" / "aipro_3d"
CLIPS = {"Idle": 48, "Walk": 28, "Run": 20, "Ride": 28}
ARM = ("Arm", "ForeArm")
LEG = ("Thigh", "Leg", "Foot")
BONES = ["Hips", "Spine2", "Head", *[side + limb for side in ("L", "R") for limb in ARM + LEG]]


def import_model(folder):
    sources = sorted(
        (file for file in folder.iterdir() if file.suffix.lower() in {".fbx", ".dae"}),
        key=lambda file: (file.suffix.lower() != ".fbx", "opencollad" in file.stem.lower(),
                          file.stem.endswith("_col"), file.name),
    )
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source = sources[0]
    if source.suffix.lower() == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(source))
    else:
        bpy.ops.wm.collada_import(filepath=str(source))
    textures = {file.name.lower(): file for file in folder.rglob("*") if file.is_file()}
    for image in bpy.data.images:
        candidate = textures.get(Path(image.filepath.replace("\\", "/")).name.lower())
        if candidate is not None:
            image.filepath = str(candidate)
            image.reload()
    for material in bpy.data.materials:
        if material.use_nodes:
            for node in material.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    for link in list(node.inputs["Normal"].links):
                        material.node_tree.links.remove(link)
                    node.inputs["Roughness"].default_value = .68
                    node.inputs["Alpha"].default_value = 1.0
    return source


def build(name, folder=None, pet=False):
    if folder is None:
        bpy.ops.wm.open_mainfile(filepath=str(SOURCE / f"{name}.blend"))
    else:
        import_model(folder)
    scene = bpy.context.scene
    scene.render.fps = 24
    rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    for obj in list(scene.objects):
        if obj.type == "MESH" and (
            (name == "Pikachu" and ("hair" in obj.name.lower() or "_01_tailskin" in obj.name.lower()
                                    or "eyelid" in obj.name.lower()))
            or (name == "Agatha" and "skirtbackskin" in obj.name.lower())
            or (obj.hide_render and obj.name.endswith("_vis"))
        ):
            bpy.data.objects.remove(obj, do_unlink=True)
    if folder is not None:
        for bone in rig.pose.bones:
            bone.matrix_basis.identity()
    bpy.context.view_layer.update()
    orientation = bpy.data.objects.new(f"{name} axis", None)
    scene.collection.objects.link(orientation)
    for obj in list(scene.objects):
        if obj != orientation and obj.parent is None:
            obj.parent = orientation
    head = rig.matrix_world @ rig.data.bones["Head"].head_local
    foot = rig.matrix_world @ rig.data.bones["LFoot"].head_local
    up = head - foot
    if abs(up.y) > abs(up.z):
        orientation.rotation_euler.x = pi / 2 if up.y > 0 else -pi / 2
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    meshes = [obj.evaluated_get(graph) for obj in scene.objects if obj.type == "MESH"]
    points = [mesh.matrix_world @ vertex.co for mesh in meshes for vertex in mesh.data.vertices]
    floor = min(point.z for point in points)
    height = max(point.z for point in points) - floor
    if height <= .001 or not all(key in rig.data.bones for key in BONES) and not pet:
        raise ValueError(f"{name}: unusable geometry or missing animation joints")
    wrapper = bpy.data.objects.new(f"{name} model", None)
    scene.collection.objects.link(wrapper)
    orientation.parent = wrapper
    wrapper.scale = (1.73 / height,) * 3
    wrapper.location.z = -floor * wrapper.scale.z
    bpy.context.view_layer.update()
    if folder is not None:
        # Bake the source axes and units so skinning uses one coordinate system.
        skinned = [obj for obj in scene.objects if obj.type == "MESH"]
        for obj in [rig, *skinned]:
            world = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_world = world
        bpy.ops.object.select_all(action="DESELECT")
        for obj in [rig, *skinned]:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        for obj in skinned:
            obj.parent = rig
        bpy.context.view_layer.update()
    rest = {key: (rig.matrix_world @ rig.data.bones[key].matrix_local).to_quaternion()
            for key in BONES if key in rig.data.bones}
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        for slot in {polygon.material_index for polygon in obj.data.polygons}:
            mat = obj.data.materials[slot]
            if mat and mat.use_nodes:
                for node in mat.node_tree.nodes:
                    if node.type == "TEX_IMAGE" and node.image and not all(node.image.size):
                        raise ValueError(f"{name}: missing {node.image.filepath}")

    def orient(key, *rotations):
        basis = rest[key]
        value = Quaternion()
        for axis, angle in rotations:
            value @= Quaternion(Vector(axis), angle)
        rig.pose.bones[key].rotation_quaternion = basis.inverted() @ value @ basis

    pitch, roll, yaw = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    clips = {} if pet else CLIPS.copy()
    if name in {"Swimmer Female", "Swimmer Male"}:
        clips["Swim"] = 32
    for clip, length in clips.items():
        for key in BONES:
            rig.pose.bones[key].rotation_mode = "QUATERNION"
        for step in range(9):
            frame = 1 + round(length * step / 8)
            phase = step / 8 * tau
            gait = sin(phase)
            crouch = clip == "Ride"
            fast = clip == "Run"
            swimming = clip == "Swim"
            walking = clip in ("Walk", "Run")
            lift = (-.24 if crouch else .015 * (1 - cos(phase)))
            if walking:
                lift = .024 * (1 - cos(2 * phase))
            hips = rig.pose.bones["Hips"]
            hips.location = (rig.matrix_world @ rig.data.bones["Hips"].matrix_local).to_3x3().inverted() @ Vector((0, 0, lift * (1.0 if folder is not None else wrapper.scale.z)))
            hips.keyframe_insert("location", frame=frame)
            orient("Spine2", (pitch, -.19 if crouch else (-.13 if fast else -.025)),
                   (yaw, gait * (.07 if walking else .014)))
            orient("Head", (pitch, .12 if crouch else .03), (roll, .025 * gait))
            for side, sign in (("L", 1), ("R", -1)):
                stride = sign * gait
                knee = max(0, -stride) if walking else 0
                orient(side + "Arm", (pitch, -.75 if crouch else stride * (.46 if fast else .28) if walking else .04),
                       (roll, sign * (1.30 if crouch else 1.45)))
                if swimming:
                    orient(side + "Arm", (pitch, 1.4 * stride), (roll, sign * 1.38))
                    orient(side + "ForeArm", (yaw, -sign * (.24 + .21 * knee)))
                    orient(side + "Thigh", (pitch, .20 * stride))
                    orient(side + "Leg", (pitch, .25 * max(0, -stride)))
                    orient(side + "Foot", (pitch, -.20))
                    continue
                # In the T pose both forearms point sideways. Bend toward the front
                # before their parent shoulder rotates the arms down.
                orient(side + "ForeArm", (yaw, -sign * (.48 if crouch else .24 if fast else .11)))
                orient(side + "Thigh", (pitch, (-1.15 + .15 * stride) if crouch else stride * (.61 if fast else .38) if walking else 0),
                       (roll, sign * (-.25 if crouch else -.04)))
                orient(side + "Leg", (pitch, .93 if crouch else knee * (.77 if fast else .46)))
                orient(side + "Foot", (pitch, .17 if crouch else -knee * .23))
            for key in BONES:
                rig.pose.bones[key].keyframe_insert("rotation_quaternion", frame=frame)
        animation = rig.animation_data
        action = animation.action
        action.name = clip
        animation.action = None
        track = animation.nla_tracks.new()
        track.name = clip
        track.strips.new(clip, 1, action)
        track.mute = True
    if not pet:
        for track in rig.animation_data.nla_tracks:
            track.mute = False
    scene.frame_set(1)
    slug = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
    destination = DESTINATION / f"lets_go_{slug}.glb"
    if folder is not None:
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.file.pack_all()
        bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / f"{name}.blend"))
    bpy.ops.export_scene.gltf(filepath=str(destination), export_format="GLB",
                             export_animations=not pet, export_animation_mode="NLA_TRACKS",
                             export_frame_range=False)
    print("TRAINER_OK", name, destination.name, len(meshes), round(height, 3), flush=True)


UPLOADS = {
    "Agatha": "Agatha", "Archer": "Archer", "Bill": "Bill", "Blaine": "Blaine", "Blue": "Blue",
    "Brock": "Brock", "Bruno": "Bruno", "Erika": "Erika", "Giovanni": "Giovanni",
    "Green": "Green", "Gym Guide": "Gym Guide", "James": "James", "Jessie": "Jessie",
    "Koga": "Koga", "Lance": "Lance", "Lorelei": "Lorelei", "Lt Surge": "Lt. Surge",
    "Mina": "Mina", "Misty": "Misty", "Mr Fuji": "Mr Fuji", "Nurse Joy": "Nurse Joy",
    "Officer Jenny": "Officer Jenny", "Pikachu": "Pikachu",
    "Partner Eevee": "Partner Eevee/Partner Eevee 1",
    "Mother": "Player's Mother", "Clerk Female": "Poke Mart Clerk (Female)",
    "Clerk Male": "Poke Mart Clerk (Male) Go Park Staff", "Oak": "Professor Oak",
    "Captain": "S.S. Anne Captain", "Warden": "Safari Zone Warden",
    "President": "Silph Co. President", "Trace": "Trace", "Sabrina": "Sabrina",
    **{name: f"Miscellaneous NPCs/{name}" for name in ("Cook", "Fat", "Guard", "Muscle", "Scientist")},
}


TRAINER_CLASSES = {
    "Ace Trainer Female": "Ace Trainer (Female)",
    "Ace Trainer Male": "Ace Trainer (Male)",
    "Beauty": "Beauty",
    "Bird Keeper": "Bird Keeper",
    "Black Belt": "Black Belt",
    "Bug Catcher": "Bug Catcher",
    "Burglar": "Burglar",
    "Camper": "Camper",
    "Channeler": "Channeler",
    "Engineer": "Engineer",
    "Fisherman": "Fisherman",
    "Gamer": "Gamer",
    "Gentleman": "Gentleman",
    "Hiker": "Hiker",
    "Juggler": "Juggler",
    "Lass": "Lass",
    "Picnicker": "Picnicker",
    "Poke Maniac": "Poké Manic",
    "Psychic": "Psychic",
    "Punk Guy": "Punk Guy",
    "Rocker": "Rocker",
    "Roughneck": "Roughneck",
    "Sailor": "Sailor",
    "Scientist Trainer": "Scientist",
    "Super Nerd": "Super Nerd",
    "Swimmer Female": "Swimmer (Female)",
    "Swimmer Male": "Swimmer (Male)",
    "Tamer": "Tamer",
    "Team Rocket Grunt Female": "Team Rocket Grunt (Female)",
    "Team Rocket Grunt Male": "Team Rocket Grunt (Male)",
    "Youngster": "Youngster",
}


if __name__ == "__main__":
    import sys
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path)
    parser.add_argument("--trainer-classes", action="store_true")
    parser.add_argument("names", nargs="*")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    uploads = TRAINER_CLASSES if args.trainer_classes else UPLOADS
    names = args.names or (list(uploads) if args.source else ["Red", "Elaine", "Chase"])
    failures = []
    for character in names:
        try:
            build(character, args.source / uploads[character] if args.source else None,
                  character in {"Pikachu", "Partner Eevee"})
        except Exception as error:
            failures.append(character)
            print(f"TRAINER_FAIL {character}: {error}", flush=True)
    if failures:
        raise SystemExit(1)
