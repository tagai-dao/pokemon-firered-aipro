"""Run in Blender: blender -b --python art/build_characters.py."""
import sys
from math import pi, sin
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[1]
M = {}
def material(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color,1)
    bsdf.inputs["Roughness"].default_value = .68
    M[name] = m

def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M.clear()
    for name, color in {
        "skin":(.83,.49,.30),"ruby":(.72,.028,.038),"ivory":(.93,.93,.87),
        "hair":(.072,.039,.024),"dark":(.032,.041,.061),"denim":(.084,.17,.32),
        "bag":(.40,.28,.092),"strap":(.105,.074,.040),
        "red":(.82,.036,.037),"teal":(.11,.58,.36),"spot":(.044,.29,.14),
        "bulb":(.21,.47,.058),"leaf":(.35,.63,.098),"mouth":(.30,.028,.062),
        "plume":(.58,.29,.105),"cream":(.92,.75,.49),"quill":(.30,.15,.078),
        "beak":(.81,.54,.26)
    }.items(): material(name,color)
    bpy.context.scene.render.fps = 24

def pivot(name, loc=(0,0,0), parent=None):
    o = bpy.data.objects.new(name,None)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = loc
    return o

def shape(name,loc,size,color,parent,rotation=(0,0,0),cube=False):
    if cube:
        bpy.ops.mesh.primitive_cube_add(size=2)
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12)
    o=bpy.context.object
    o.name=name
    o.parent=parent
    o.location=loc
    o.scale=size
    o.rotation_euler=rotation
    o.data.materials.append(M[color])
    if cube:
        bevel=o.modifiers.new("Soft edges","BEVEL")
        bevel.width=.14
        bevel.segments=3
        o.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
    for f in o.data.polygons: f.use_smooth = not cube
    return o

def trainer(root):
    hips=pivot("Torso",(0,0,.75),root)
    shape("Jacket",(0,0,.23),(.31,.19,.31),"ruby",hips)
    shape("Collar",(0,-.11,.43),(.23,.105,.09),"ivory",hips)
    shape("Shirt stripe",(0,-.174,.2),(.055,.022,.22),"ivory",hips)
    shape("Belt",(0,0,.015),(.29,.18,.065),"dark",hips)
    shape("Backpack",(0,.203,.24),(.248,.10,.25),"bag",hips,cube=True)
    shape("Backpack flap",(0,.278,.32),(.22,.05,.085),"strap",hips,cube=True)
    for side in (-1,1):
        shape("Strap",(side*.18,-.165,.27),(.024,.022,.18),"strap",hips,rotation=(0,side*.11,0))
    head=pivot("Head",(0,0,1.42),root)
    shape("Hair",(0,.028,.02),(.307,.24,.293),"hair",head)
    shape("Face",(0,-.086,-.018),(.274,.205,.239),"skin",head)
    shape("Cap crown",(0,.024,.153),(.327,.252,.164),"ruby",head)
    shape("Cap front",(0,-.178,.154),(.236,.092,.135),"ivory",head)
    shape("Visor",(0,-.265,.082),(.278,.175,.038),"ruby",head)
    shape("Badge",(0,-.263,.17),(.049,.016,.043),"ruby",head)
    for side in (-1,1):
        shape("Ear",(side*.268,-.057,-.027),(.047,.039,.065),"skin",head)
        shape("Eye white",(side*.098,-.272,-.018),(.055,.02,.069),"ivory",head)
        shape("Eye",(side*.095,-.289,-.012),(.034,.014,.054),"dark",head)
        shape("Eye glint",(side*.085,-.3,.008),(.012,.007,.013),"ivory",head)
    shape("Nose",(0,-.287,-.077),(.049,.046,.042),"skin",head)
    shape("Smile",(0,-.268,-.126),(.048,.018,.014),"hair",head)
    arms,legs=[],[]
    for side in (-1,1):
        a=pivot("ArmL" if side<0 else "ArmR",(side*.305,0,.37),hips)
        arms.append(a)
        shape("Sleeve",(side*.048,0,-.08),(.115,.105,.144),"ivory",a)
        shape("Forearm",(side*.072,0,-.236),(.071,.069,.136),"skin",a)
        shape("Glove",(side*.073,-.011,-.32),(.077,.078,.082),"dark",a)
        l=pivot("LegL" if side<0 else "LegR",(side*.153,0,.73),root)
        legs.append(l)
        shape("Jeans",(0,0,-.263),(.125,.113,.31),"denim",l)
        shape("Sneaker",(0,-.06,-.60),(.135,.201,.103),"ruby",l)
        shape("Sole",(0,-.063,-.666),(.14,.205,.044),"ivory",l)
    return hips,head,arms,legs,None

def tailored(name, parent, color, rings, segments=20):
    """Build a continuous garment from elliptical cross sections."""
    from math import cos, tau
    vertices = [(cx + rx * cos(tau*j/segments), cy + ry * sin(tau*j/segments), z)
                for z,cx,cy,rx,ry in rings for j in range(segments)]
    faces = [tuple(reversed(range(segments)))]
    for i in range(len(rings)-1):
        for j in range(segments):
            k = (j+1) % segments
            faces.append((i*segments+j, i*segments+k, (i+1)*segments+k, (i+1)*segments+j))
    faces.append(tuple(range(len(vertices)-segments, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    mesh.materials.append(M[color])
    for polygon in mesh.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    return obj


def hero(root, girl=False):
    material("iris", (.055,.20,.23) if girl else (.21,.072,.038))
    material("accent", (.94,.32,.17) if girl else (.88,.086,.048))
    material("lining", (.048,.105,.15))
    material("canvas", (.58,.28,.095) if girl else (.22,.28,.33))
    material("zip", (.54,.60,.62))
    material("fringe", (.19,.074,.037) if girl else (.106,.063,.046))
    material("jacket", (.038,.41,.43) if girl else (.60,.025,.032))

    torso = pivot("Torso", (0,0,.72), root)
    tailored("Fitted jacket", torso, "jacket", [
        (.02,0,0,.208,.138), (.11,0,0,.224,.145),
        (.31,0,0,.26,.155), (.43,0,.01,.235,.126), (.47,0,.01,.142,.106)])
    tailored("Ribbed hem", torso, "lining", [
        (.015,0,0,.206,.14), (.048,0,0,.218,.149), (.072,0,0,.222,.15)])
    shape("Collar", (0,-.012,.455), (.145,.116,.054), "ivory", torso)
    shape("Zip track", (0,-.145,.24), (.014,.018,.193), "lining", torso)
    shape("Zip pull", (0,-.171,.39), (.023,.013,.029), "zip", torso, cube=True)
    shape("Chest patch", (.133,-.137,.34), (.045,.016,.038), "ivory", torso)
    shape("Patch inset", (.133,-.153,.342), (.027,.008,.020), "accent", torso)
    shape("Canvas backpack", (0,.17,.23), (.207,.118,.233), "canvas", torso, cube=True)
    shape("Backpack pocket", (0,.266,.174), (.15,.040,.097), "lining", torso, cube=True)
    shape("Backpack pocket zipper", (0,.304,.214), (.11,.009,.012), "zip", torso, cube=True)
    shape("Backpack grab loop", (0,.169,.467), (.069,.035,.020), "lining", torso)
    for side in (-1,1):
        shape("Shoulder strap", (side*.157,-.133,.262), (.026,.03,.181), "canvas", torso,
              rotation=(0,side*.18,0))
        shape("Strap buckle", (side*.141,-.16,.172), (.027,.013,.025), "zip", torso, cube=True)

    head = pivot("Head", (0,0,1.381), root)
    shape("Neck", (0,0,-.218), (.095,.091,.074), "skin", head)
    tailored("Face", head, "skin", [
        (-.229,0,-.072,.10,.102),(-.186,0,-.064,.182,.142),
        (-.095,0,-.051,.237,.178),(.025,0,-.026,.249,.185),
        (.137,0,.006,.222,.184),(.20,0,.025,.155,.139),(.226,0,.027,.035,.032)])
    shape("Hair silhouette", (0,.075,.025), (.267,.218,.244), "hair", head)
    shape("Cap crown", (0,.023,.169), (.278,.232,.167), "ivory" if girl else "ruby", head)
    shape("Front panel", (0,-.124,.191), (.214,.106,.119), "accent" if girl else "ivory", head)
    shape("Visor underside", (0,-.236,.104), (.251,.153,.025), "lining", head)
    shape("Visor", (0,-.244,.116), (.254,.156,.029), "accent", head)
    shape("Cap pin", (0,-.228,.197), (.046,.011,.034), "lining", head)
    shape("Cap pin inlay", (0,-.238,.197), (.029,.006,.022), "ivory", head)
    shape("Swept fringe", (-.104,-.159,.081), (.126,.060,.053), "fringe", head,
          rotation=(0,-.29,0))
    for side in (-1,1):
        shape("Ear", (side*.232,-.011,-.053), (.043,.039,.057), "skin", head)
        shape("Sideburn", (side*.217,-.054,.005), (.041,.051,.085), "hair", head,
              rotation=(0,-side*.22,0))
        if girl:
            shape("Side lock", (side*.221,.046,-.153), (.075,.094,.21), "hair", head,
                  rotation=(0,-side*.26,0))
            shape("Hair tip", (side*.285,.070,-.286), (.041,.060,.084), "fringe", head,
                  rotation=(0,-side*.30,0))
        face_turn = side*.24
        shape("Eye white", (side*.095,-.204,-.041), (.062,.021,.074), "ivory", head,
              rotation=(0,side*.10,face_turn))
        shape("Iris", (side*.093,-.223,-.046), (.037,.012,.055), "iris", head)
        shape("Pupil", (side*.093,-.233,-.047), (.023,.008,.039), "dark", head)
        shape("Eye catchlight", (side*.093-.012,-.240,-.026), (.012,.006,.015), "ivory", head)
        shape("Eyebrow", (side*.102,-.194,.047), (.063,.014,.013), "hair", head,
              rotation=(0,side*.14,face_turn))
    shape("Nose", (0,-.218,-.089), (.029,.035,.024), "skin", head)
    shape("Smile", (0,-.197,-.143), (.039,.009,.013), "mouth", head)

    arms, legs = [], []
    for side in (-1,1):
        arm = pivot("ArmL" if side < 0 else "ArmR", (side*.237,0,.375), torso)
        arms.append(arm)
        tailored("Jacket sleeve", arm, "jacket", [
            (-.198,side*.068,0,.071,.079),(-.135,side*.06,0,.093,.093),
            (-.024,side*.03,0,.102,.101),(.046,side*.012,0,.063,.071)])
        shape("Sleeve band", (side*.066,0,-.183), (.077,.082,.034), "ivory", arm)
        shape("Forearm", (side*.071,0,-.27), (.059,.057,.108), "skin", arm)
        shape("Glove", (side*.071,-.006,-.348), (.067,.063,.059), "lining", arm)
        shape("Thumb", (side*.032,-.03,-.344), (.035,.033,.032), "skin", arm)
        leg = pivot("LegL" if side < 0 else "LegR", (side*.114,0,.73), root)
        legs.append(leg)
        tailored("Tapered trousers", leg, "denim", [
            (-.574,0,0,.079,.076),(-.471,0,.006,.083,.077),
            (-.316,0,-.008,.096,.085),(-.155,0,0,.115,.105),(-.01,0,0,.114,.113)])
        shape("Shoe upper", (0,-.045,-.625), (.109,.159,.083), "lining", leg)
        shape("Toe cap", (0,-.147,-.639), (.108,.072,.049), "accent", leg)
        shape("Sole", (0,-.064,-.703), (.115,.155,.027), "ivory", leg, cube=True)
        for lace in range(3):
            shape("Lace", (0,-.076-.023*lace,-.556-.009*lace), (.065,.009,.009), "ivory", leg)
    return torso,head,arms,legs,None


def story_character(root, kind):
    parts = hero(root, girl=kind in ("misty", "joy"))
    torso, head, arms, legs, _ = parts
    remove = ("Cap ", "Front panel", "Visor", "Canvas backpack", "Backpack ",
              "Shoulder strap", "Strap buckle", "Chest patch", "Patch inset", "Zip ")
    for obj in list(bpy.context.scene.objects):
        if obj.name.startswith(remove):
            bpy.data.objects.remove(obj, do_unlink=True)
    palette = {
        "oak": ((.82,.86,.83),(.30,.32,.33),(.31,.34,.38)),
        "blue": ((.10,.17,.39),(.37,.17,.047),(.18,.16,.27)),
        "brock": ((.29,.42,.13),(.105,.054,.035),(.32,.19,.10)),
        "misty": ((.88,.53,.047),(.72,.20,.043),(.046,.32,.49)),
        "joy": ((.88,.33,.47),(.59,.13,.24),(.37,.13,.24)),
    }
    jacket, hair, trousers = palette[kind]
    for key, color in [("jacket", jacket), ("hair", hair), ("fringe", hair), ("denim", trousers)]:
        M[key].diffuse_color = (*color,1)
        M[key].node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*color,1)
    if kind == "oak":
        tailored("Lab coat tails", torso, "jacket", [
            (-.28,0,.04,.23,.15),(-.10,0,.01,.23,.144),(.08,0,0,.21,.14)])
        for side in (-1,1):
            shape("Lapel", (side*.079,-.153,.327), (.041,.018,.12), "ivory", torso,
                  rotation=(0,side*.33,0))
            shape("Coat pocket", (side*.129,-.14,.08), (.061,.023,.055), "ivory", torso, cube=True)
        shape("Shirt placket", (0,-.154,.254), (.048,.015,.132), "lining", torso)
        shape("Combed hair", (.03,.07,.209), (.22,.157,.113), "hair", head,
              rotation=(0,-.34,0))
    elif kind == "blue":
        for i in range(3):
            shape("Swept hair tuft", (-.151+i*.116,-.013,.199+i*.016), (.105,.185,.136),
                  "hair", head, rotation=(0,-.57,0))
        shape("Collar band", (0,-.11,.424), (.188,.066,.038), "accent", torso)
    elif kind == "brock":
        for obj in list(head.children):
            if obj.name.startswith(("Eye white", "Iris", "Pupil", "Eye catchlight")):
                bpy.data.objects.remove(obj, do_unlink=True)
        for side in (-1,1):
            shape("Closed eye", (side*.095,-.219,-.046), (.061,.012,.011), "dark", head,
                  rotation=(0,side*.11,side*.26))
        for i in range(5):
            shape("Spiked hair", ((i-2)*.094,.025,.194), (.09,.151,.124), "hair", head,
                  rotation=(0,-.53+i*.18,0))
        for side in (-1,1):
            shape("Vest pocket", (side*.124,-.133,.124), (.069,.022,.06), "lining", torso, cube=True)
    elif kind == "misty":
        shape("Side ponytail", (.251,.061,.07), (.113,.109,.214), "hair", head,
              rotation=(0,.61,0))
        shape("Hair tie", (.21,.091,.121), (.063,.058,.056), "teal", head)
        for side in (-1,1):
            shape("Suspender", (side*.127,-.147,.211), (.025,.018,.204), "accent", torso)
    elif kind == "joy":
        tailored("Uniform skirt", torso, "jacket", [
            (-.263,0,0,.249,.175),(-.213,0,0,.251,.178),(.052,0,0,.21,.14)])
        shape("Apron", (0,-.151,-.011), (.174,.041,.217), "ivory", torso)
        shape("Nurse cap", (0,.009,.252), (.177,.122,.062), "ivory", head)
        shape("Cap cross vertical", (0,-.11,.257), (.013,.01,.033), "accent", head, cube=True)
        shape("Cap cross horizontal", (0,-.112,.257), (.033,.01,.013), "accent", head, cube=True)
        for side in (-1,1):
            shape("Hair loop", (side*.257,.073,-.05), (.082,.10,.116), "hair", head)
    return parts


def npc(outfit, hair, coat=False, cap=False, trousers=None, long_hair=False, uniform_mark=None, nurse=False):
    def build_npc(root):
        parts = trainer(root)
        torso, head, arms, legs, _ = parts
        for material_id, color in [("ruby", outfit), ("hair", hair)]:
            M[material_id].node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*color, 1)
        if trousers:
            M["denim"].node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*trousers, 1)
        for obj in list(bpy.context.scene.objects):
            if obj.name.startswith(("Backpack", "Strap", "Shirt stripe", "Glove")) or (
                not cap and obj.name.startswith(("Cap", "Visor", "Badge"))
            ):
                bpy.data.objects.remove(obj, do_unlink=True)
        if not cap:
            shape("Hair crown",(0,.034,.16),(.29,.234,.16),"hair",head)
            for side in (-1,1):
                shape("Sideburn",(side*.23,.015,.043),(.075,.127,.15),"hair",head)
        if long_hair:
            shape("Long hair",(0,.145,-.12),(.28,.147,.37),"hair",head)
        if uniform_mark:
            M["ruby"].node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = .82
            shape("Uniform patch",(0,-.194,.217),(.085,.024,.092),uniform_mark,torso,cube=True)
        if nurse:
            shape("Nurse hat",(0,-.024,.264),(.197,.105,.054),"ivory",head)
            shape("Badge cross upright",(0,-.121,.271),(.018,.016,.032),"ruby",head,cube=True)
            shape("Badge cross bar",(0,-.122,.271),(.038,.015,.014),"ruby",head,cube=True)
        if coat:
            shape("Coat hem",(0,0,-.07),(.33,.211,.14),"ivory",torso)
            for side in (-1,1):
                shape("Coat lapel",(side*.077,-.19,.28),(.037,.021,.18),"ivory",torso,rotation=(0,side*.20,0))
                shape("Coat pocket",(side*.21,-.169,.11),(.068,.024,.052),"ivory",torso,cube=True)
        for arm in arms:
            shape("Hand",(0,-.018,-.319),(.064,.068,.075),"skin",arm)
        return parts
    return build_npc


def animation(root, parts, name, length, bird, rest):
    body, head, arms, legs, tail = parts
    nodes=[root,body,head,*arms,*legs]+([tail] if tail else [])
    offsets={
        "Idle": [(0,0),(0,.018),(0,0),(0,-.012),(0,0)],
        "Walk": [(0,0),(1,.04),(0,0),(-1,.04),(0,0)],
        "Run": [(0,0),(1,.085),(0,0),(-1,.085),(0,0)],
        "Attack": [(0,0),(-.45,-.05),(1,.11),(.38,.035),(0,0)],
        "Hurt": [(0,0),(-1,.08),(.24,.01),(-.12,0),(0,0)],
        "Ride": [(0,0),(0,.018),(0,0),(0,-.012),(0,0)],
        "Swim": [(0,0),(1,.025),(0,0),(-1,.025),(0,0)],
        "Fly": [(0,0),(1,.062),(0,.02),(-1,-.035),(0,0)],
    }[name]
    for index,(sway,bob) in enumerate(offsets):
        frame=1+round(length*index/4)
        for o in nodes:
            o.location=rest[o.name]
            o.rotation_euler=(0,0,0)
        root.location.z+=bob
        if name in ("Walk","Run"):
            amount=.55 if name=="Walk" else .83
            for i,o in enumerate(legs): o.rotation_euler.x=(-1 if i==0 else 1)*amount*sway
            for i,o in enumerate(arms): o.rotation_euler.x=(1 if i==0 else -1)*amount*sway
            head.rotation_euler.z=sway*.07
            body.rotation_euler.x=-.10 if name=="Run" else -.035
        elif name in ("Attack","Hurt"):
            root.location.y-=sway*(.36 if name=="Attack" else .19)
            body.rotation_euler.x=.34*sway
            head.rotation_euler.x=.30*sway
            for o in arms: o.rotation_euler.x=-.46*sway
        elif name == "Swim":
            head.rotation_euler.x = .70
            body.rotation_euler.z = sway * .08
            for side, leg, arm in zip((-1,1), legs, arms):
                leg.rotation_euler.x = side * sway * .22
                arm.rotation_euler.x = -1.72 + side * sway * .68
                arm.rotation_euler.y = side * .19
        elif name == "Ride":
            root.location.z -= .53
            body.rotation_euler.x = -.12 + bob * 1.4
            for side, leg, arm in zip((-1,1), legs, arms):
                leg.rotation_euler.x = -.86 + bob * 2.5
                leg.rotation_euler.y = -side*(.43 + bob)
                arm.rotation_euler.x = -.68 + bob * 1.8
        else:
            head.rotation_euler.z=bob*4
        if bird:
            for side,wing in zip((-1,1), arms):
                wing.rotation_euler.x = -.18 if name in ("Fly","Attack") else 0
                wing.rotation_euler.y = side * (.45+sway*.9 if name in ("Fly","Attack") else sway*.10)
                wing.rotation_euler.z = side * (.32 if name in ("Fly","Attack") else 0)
        if tail: tail.rotation_euler.z=sway*.15+bob*2
        for o in nodes:
            o.keyframe_insert("location",frame=frame)
            o.keyframe_insert("rotation_euler",frame=frame)
    for o in nodes:
        track=o.animation_data.nla_tracks.new()
        track.name=name
        action=o.animation_data.action
        action.name=f"{o.name} {name}"
        track.strips.new(name,1,action)
        o.animation_data.action=None

def build(name,builder):
    setup()
    root=pivot(name)
    parts=builder(root)
    clips = [("Walk",24),("Run",16),("Attack",18),("Hurt",13)]
    if name in ("trainer", "trainer_green", "field_biker", "field_cyclist_m", "field_cyclist_f"):
        clips.append(("Ride",32))
    if name.startswith("field_swimmer"):
        clips.append(("Swim",32))
    clips.append(("Idle",48))
    body, head, arms, legs, tail = parts
    nodes = [root, body, head, *arms, *legs] + ([tail] if tail else [])
    rest = {node.name: node.location.copy() for node in nodes}
    for clip, length in clips:
        animation(root, parts, clip, length, name == "pidgey", rest)
    bpy.context.scene.frame_set(1)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"art"/f"{name}.blend"))
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"project"/"assets"/"aipro_3d"/f"{name}.glb"),export_format="GLB",
                             export_animation_mode="NLA_TRACKS",export_yup=True,export_frame_range=False,
                             export_optimize_animation_size=False)

requested = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else set()
for name,builder in (
    ("trainer",hero),("trainer_green",lambda root: hero(root, girl=True)),
    ("field_kid",npc((.30,.49,.71),(.17,.085,.045),cap=True)),
    ("field_camper",npc((.58,.32,.12),(.20,.104,.061),cap=True)),
    ("field_clerk",npc((.27,.47,.69),(.12,.081,.049),cap=True)),
    ("field_aide",npc((.90,.89,.81),(.21,.12,.076),coat=True)),
    ("field_oak",lambda root: story_character(root, "oak")),
    ("field_elder",npc((.43,.33,.51),(.65,.62,.57))),
    ("field_blue",lambda root: story_character(root, "blue")),
    ("field_resident",npc((.67,.35,.39),(.28,.13,.071))),
    ("field_bug_catcher",npc((.39,.51,.23),(.22,.12,.05),cap=True,trousers=(.64,.49,.28))),
    ("field_rocket",npc((.095,.083,.12),(.07,.052,.05),cap=True,trousers=(.095,.083,.12),uniform_mark="ivory")),
    ("field_rocket_f",npc((.11,.09,.15),(.31,.08,.12),cap=True,trousers=(.12,.10,.16),long_hair=True,uniform_mark="ivory")),
    ("field_nurse",lambda root: story_character(root, "joy")),
    ("field_worker",npc((.78,.43,.10),(.20,.12,.07),cap=True,trousers=(.28,.35,.39))),
    ("field_channeler",npc((.47,.27,.53),(.09,.065,.12),long_hair=True,trousers=(.38,.23,.46))),
    ("field_bill",npc((.36,.55,.39),(.29,.15,.07),trousers=(.32,.28,.40))),
    ("field_biker",npc((.12,.14,.18),(.18,.11,.07),cap=True,trousers=(.24,.31,.40))),
    ("field_cyclist_m",npc((.65,.37,.09),(.20,.13,.07),cap=True,trousers=(.20,.27,.38))),
    ("field_cyclist_f",npc((.56,.18,.30),(.38,.17,.09),cap=True,trousers=(.24,.31,.41),long_hair=True)),
    ("field_swimmer_m",npc((.49,.27,.17),(.22,.15,.07),trousers=(.11,.42,.63))),
    ("field_swimmer_f",npc((.12,.48,.60),(.38,.19,.085),trousers=(.11,.40,.54),long_hair=True)),
    ("field_brock",lambda root: story_character(root, "brock")),
    ("field_misty",lambda root: story_character(root, "misty")),
    ("field_surge",npc((.29,.43,.20),(.74,.54,.24),trousers=(.33,.36,.23))),
    ("field_erika",npc((.81,.45,.62),(.085,.065,.069),trousers=(.38,.58,.31),long_hair=True)),
    ("field_koga",npc((.23,.21,.38),(.12,.093,.16),trousers=(.15,.12,.22))),
    ("field_sabrina",npc((.69,.19,.34),(.09,.14,.15),trousers=(.28,.18,.29),long_hair=True)),
    ("field_blaine",npc((.81,.77,.64),(.66,.65,.58),coat=True,trousers=(.48,.24,.16))),
    ("field_giovanni_gym",npc((.20,.22,.26),(.082,.072,.06),trousers=(.16,.17,.20))),
):
    if not requested or name in requested:
        build(name,builder)
