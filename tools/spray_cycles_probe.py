"""Build a standalone Colab job from the project's procedural spray. No asset uploads."""
from pathlib import Path
import sys

geometry = Path(__file__).with_name("refine_spray.py").read_text()
geometry = geometry[geometry.index("import bpy\n"):geometry.index("bpy.context.view_layer.objects.active = obj")]
scene = "import math\n" + geometry + '''
prefs = bpy.context.preferences.addons['cycles'].preferences
for backend in ['OPTIX','CUDA']:
    try:
        prefs.compute_device_type = backend
        prefs.refresh_devices()
    except (TypeError, ValueError):
        continue
    for dev in prefs.devices:
        dev.use = dev.type == backend
    if any(d.use for d in prefs.devices):
        break
else:
    raise RuntimeError("No GPU for Cycles")
print("DEVICE",bpy.app.version_string,backend,[d.name for d in prefs.devices if d.use],flush=True)
scene.render.engine='CYCLES'
scene.cycles.device='GPU'
scene.cycles.samples=32
scene.cycles.seed=17
scene.cycles.use_denoising=True
scene.render.resolution_x=640
scene.render.resolution_y=720
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.12,.16,.23)
def point(o, loc):
    o.location=loc
    o.rotation_euler=(-Vector(loc)).to_track_quat('-Z','Y').to_euler()
cam=bpy.data.cameras.new('Camera')
cam.type='ORTHO'
cam.ortho_scale=1.76
scene.camera=bpy.data.objects.new('Camera',cam)
scene.collection.objects.link(scene.camera)
point(scene.camera,(2,-4,1))
for loc,power,size,color in [((-2,-3,3),260,2.5,(1,.9,.8)),((3,-2,1),110,2,(.7,.84,1)),((1,2,2),210,1.7,(.78,.9,1))]:
    light=bpy.data.lights.new('Softbox','AREA')
    light.energy=power
    light.size=size
    light.color=color
    lamp=bpy.data.objects.new('Light',light)
    scene.collection.objects.link(lamp)
    point(lamp,loc)
bpy.ops.mesh.primitive_plane_add(size=80,location=(0,0,-.718))
floor=bpy.data.materials.new('Floor')
floor.diffuse_color=(.055,.09,.16,1)
bpy.context.object.data.materials.append(floor)
for version in range(2):
    for i,m in enumerate(materials):
        bs=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        if i==body:
            bs.inputs['Coat Weight'].default_value=(.32,.17)[version]
            bs.inputs['Coat Roughness'].default_value=(.25,.34)[version]
        if version:
            bs.inputs['Roughness'].default_value=[.4,.44,.69,.25,.28,.36][i]
            if i==steel:
                bs.inputs['Metallic'].default_value=.72
    scene.render.filepath=f"/tmp/spray{version}.png"
    bpy.ops.render.render(write_still=True)
'''
deep = '--deep' in sys.argv
if deep:
    from spray_detail import detail
    scene=detail(scene.split('for version in range(2):')[0], True)+'''
scene.cycles.samples=256
scene.cycles.use_adaptive_sampling=True
scene.cycles.adaptive_threshold=.006
scene.render.use_persistent_data=True
paint=next(n for n in materials[body].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
paint.inputs['Coat Weight'].default_value=.32
paint.inputs['Coat Roughness'].default_value=.25
for i in range(8):
    angle=.26+i*math.pi/4
    point(scene.camera,(4*math.sin(angle),-4*math.cos(angle),.74))
    scene.render.resolution_x=scene.render.resolution_y=2048 if i==0 else 768
    scene.render.filepath=f"/tmp/spray{i}.png"
    bpy.ops.render.render(write_still=True)
'''
elif '--detail' in sys.argv:
    from spray_detail import detail
    scene=detail(scene).replace('if version:', 'if False:').replace('(.32,.17)', '(.32,.32)').replace('(.25,.34)', '(.25,.25)')
    scene=scene.replace('    scene.render.filepath=', '    point(scene.camera,(2,-4,1) if version==0 else (4,-2,1))\n    scene.render.filepath=')
job = '''import sys,subprocess,base64,hashlib,pathlib
subprocess.run([sys.executable,"-m","pip","install","--quiet","--only-binary=:all:","bpy>=5.0,<5.4"],check=True,timeout=180)
result=subprocess.run([sys.executable,"-c",SCENE],check=True,timeout=240,stdout=subprocess.PIPE,text=True)
for line in result.stdout.splitlines():
    if line.startswith("DEVICE"):print(line,flush=True)
for i in range(2):
    raw=pathlib.Path(f"/tmp/spray{i}.png").read_bytes()
    print('RESULT',i,0,0,len(raw),hashlib.sha256(raw).hexdigest())
    data=base64.b64encode(raw).decode()
    for k in range(0,len(data),2048):print('PNG',i,k,data[k:k+2048])
'''.replace('SCENE',repr(scene))
if deep:
    job=job.replace('timeout=240','timeout=540').replace('for i in range(2):','''from PIL import Image
sheet=Image.new("RGB",(2048,1024))
for k in range(8):
    with Image.open(f"/tmp/spray{k}.png") as src:
        assert src.width==src.height==(2048 if k==0 else 768)
        sheet.paste(src.convert("RGB").resize((512,512),Image.Resampling.LANCZOS),(512*(k%4),512*(k//4)))
sheet.save("/tmp/spray1.png")
for i in range(2):''')
compile(scene,'scene','exec')
compile(job,'job','exec')
assert len(job.encode())<100000
Path(sys.argv[1]).write_text(job)
