"""Render a Roblox map from a part dump (tests/dump_map.luau run on a real server through tools/run_luau.py).

    blender -b --factory-startup -P blender/scripts/render_map.py -- map.json out_dir [prefix]

Rebuilds every part as a Blender primitive with its colour and material (Neon glows, Glass is clear),
adds the map's point and spot lights, a moonlit night sky and depth fog matching the Roblox Atmosphere,
and renders a few fixed views. It's an approximation of Roblox's renderer, good for judging layout,
mood and lighting, not exact pixels.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
dump_path, out_dir = argv[0], argv[1]
prefix = argv[2] if len(argv) > 2 else "map"
os.makedirs(out_dir, exist_ok=True)
with open(dump_path) as f:
    data = json.load(f)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# Roblox (x, y, z) -> Blender (x, -z, y).
M = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # Blender -> Roblox
MT = M.transposed()


def to_blender(position):
    return MT @ Vector(position)


material_cache = {}


def material_for(r, g, b, kind, transparency):
    key = (r, g, b, kind, round(transparency, 2))
    if key in material_cache:
        return material_cache[key]
    mat = bpy.data.materials.new(f"m_{len(material_cache)}")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    color = (r / 255) ** 2.2, (g / 255) ** 2.2, (b / 255) ** 2.2, 1
    bsdf.inputs["Base Color"].default_value = color
    roughness = {"Metal": 0.35, "DiamondPlate": 0.45, "SmoothPlastic": 0.5, "Glass": 0.05, "Neon": 0.5}.get(kind, 0.85)
    bsdf.inputs["Roughness"].default_value = roughness
    if kind in ("Metal", "DiamondPlate"):
        bsdf.inputs["Metallic"].default_value = 0.8
    if kind == "Neon":
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = 8.0
    alpha = 1 - transparency
    if kind == "Glass":
        alpha = min(alpha, 0.35)
    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = max(0.05, alpha)
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else None
    material_cache[key] = mat
    return mat


def make_mesh(shape):
    if shape == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.5)
    elif shape == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.5, depth=1)
        obj = bpy.context.active_object
        # Roblox cylinders run along X.
        obj.data.transform(Matrix.Rotation(math.radians(90), 4, "Y"))
    elif shape == "Wedge":
        # Roblox wedge: full height at its back (+Z), sloping down to its front (-Z). Vertices are in
        # Blender local axes, where Roblox local (x, y, z) is (x, -z, y).
        mesh = bpy.data.meshes.new("wedge")
        verts = [
            (-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, 0.5, -0.5), (-0.5, 0.5, -0.5),  # bottom
            (-0.5, -0.5, 0.5), (0.5, -0.5, 0.5),  # top edge at Roblox +Z (Blender -Y)
        ]
        faces = [(0, 3, 2, 1), (0, 1, 5, 4), (3, 4, 5, 2), (0, 4, 3), (1, 2, 5)]
        mesh.from_pydata(verts, [], faces)
        mesh.update()
        obj = bpy.data.objects.new("wedge", mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    return bpy.context.active_object


meshes = {}


def shared_mesh(shape):
    if shape not in meshes:
        obj = make_mesh(shape)
        meshes[shape] = obj.data
        bpy.data.objects.remove(obj)
    return meshes[shape]


collection = bpy.data.collections.new("Map")
scene.collection.children.link(collection)
for p in data["parts"]:
    shape, sx, sy, sz, x, y, z = p[0], p[1], p[2], p[3], p[4], p[5], p[6]
    rot = Matrix(((p[7], p[8], p[9]), (p[10], p[11], p[12]), (p[13], p[14], p[15])))
    r, g, b, kind, transparency = p[16], p[17], p[18], p[19], p[20]
    if shape == "Mesh":
        continue  # imported props (the reactor dome) are added from their FBX below
    obj = bpy.data.objects.new("part", shared_mesh(shape))
    collection.objects.link(obj)
    size = Vector((sx, sy, sz))
    if shape == "Ball":
        d = min(sx, sy, sz)
        size = Vector((d, d, d))
    elif shape == "Cylinder":
        d = min(sy, sz)
        size = Vector((sx, d, d))
    world = (MT @ rot @ M).to_4x4()
    world.translation = to_blender((x, y, z))
    # Blender local X/Y/Z correspond to Roblox local X/-Z/Y, so the Roblox size maps to (x, z, y).
    obj.matrix_world = world @ Matrix.Diagonal((size.x, size.z, size.y, 1))
    obj.data.materials.clear() if False else None
    obj.active_material = None
    slot_mat = material_for(r, g, b, kind, transparency)
    if not obj.material_slots:
        obj.data.materials.append(None) if len(obj.data.materials) == 0 else None
    obj.material_slots[0].link = "OBJECT"
    obj.material_slots[0].material = slot_mat

# The reactor dome sits on the core platform.
fbx = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "ReactorDome.fbx")
if os.path.exists(fbx):
    bpy.ops.import_scene.fbx(filepath=fbx)
    for obj in bpy.context.selected_objects:
        name = obj.name.split(".")[0]
        if name in ("Grip", "Fwd", "Up", "Pivot", "Muzzle", "Sight"):
            bpy.data.objects.remove(obj)
            continue
        obj.location.z += 1.2
        if name == "Glow" and obj.active_material:
            bsdf = next((n for n in obj.active_material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                bsdf.inputs["Emission Color"].default_value = (0.2, 0.9, 0.85, 1)
                bsdf.inputs["Emission Strength"].default_value = 10
        if name == "Dome" and obj.active_material:
            bsdf = next((n for n in obj.active_material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                bsdf.inputs["Alpha"].default_value = 0.25

# Lights.
for light in data["lights"]:
    kind, x, y, z, r, g, b, light_range, brightness, face, angle = light[:11]
    color = (r / 255, g / 255, b / 255)
    if kind == "SpotLight":
        ld = bpy.data.lights.new("spot", "SPOT")
        ld.spot_size = math.radians(max(10, min(170, angle or 90)))
        ld.energy = brightness * light_range * light_range * 6
        zcol = Vector((light[11], light[12], light[13]))
        ycol = Vector((light[14], light[15], light[16]))
        direction = {"Front": -zcol, "Back": zcol, "Top": ycol, "Bottom": -ycol}.get(face, -zcol)
    else:
        ld = bpy.data.lights.new("point", "POINT")
        ld.energy = brightness * light_range * light_range * 3
        direction = None
    ld.color = color
    ld.shadow_soft_size = 0.5
    obj = bpy.data.objects.new("light", ld)
    collection.objects.link(obj)
    obj.location = to_blender((x, y, z))
    if direction is not None:
        d = MT @ direction
        obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

# Moonlight and night sky.
moon = bpy.data.lights.new("moon", "SUN")
moon.energy = 0.35
moon.color = (0.55, 0.7, 1.0)
moon_obj = bpy.data.objects.new("moon", moon)
scene.collection.objects.link(moon_obj)
moon_obj.rotation_euler = (math.radians(55), 0, math.radians(35))
lighting = data["lighting"]
amb = lighting.get("OutdoorAmbient", [0.2, 0.25, 0.3])
world = bpy.data.worlds.new("Night")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (amb[0] * 0.08, amb[1] * 0.1, amb[2] * 0.14, 1)
bg.inputs["Strength"].default_value = float(os.environ.get("MAP_SKY", "1.0"))

# Depth fog from the Atmosphere colour, through the mist pass.
atmo = lighting.get("Atmosphere") or {"Density": 0.3, "Color": [0.3, 0.4, 0.5]}
scene.view_layers[0].use_pass_mist = True
world.mist_settings.start = 15
fog_scale = float(os.environ.get("MAP_FOG", "1"))
world.mist_settings.depth = 700 * (0.42 / max(0.05, atmo["Density"])) / max(0.05, fog_scale)
world.mist_settings.falloff = "QUADRATIC"
scene.use_nodes = True
tree = scene.node_tree
for n in list(tree.nodes):
    tree.nodes.remove(n)
rl = tree.nodes.new("CompositorNodeRLayers")
mix = tree.nodes.new("CompositorNodeMixRGB")
mix.blend_type = "MIX"
fog_color = atmo["Color"]
mix.inputs[2].default_value = (fog_color[0] * 0.25, fog_color[1] * 0.3, fog_color[2] * 0.35, 1)
glare = tree.nodes.new("CompositorNodeGlare")
glare.glare_type = "FOG_GLOW"
glare.quality = "MEDIUM"
glare.threshold = 0.8
glare.size = 7
out = tree.nodes.new("CompositorNodeComposite")
fog_amount = tree.nodes.new("CompositorNodeMath")
fog_amount.operation = "MULTIPLY"
fog_amount.inputs[1].default_value = 0.75 * min(1.0, fog_scale)
tree.links.new(rl.outputs["Mist"], fog_amount.inputs[0])
tree.links.new(fog_amount.outputs[0], mix.inputs[0])
tree.links.new(rl.outputs["Image"], mix.inputs[1])
tree.links.new(mix.outputs[0], glare.inputs[0])
tree.links.new(glare.outputs[0], out.inputs[0])

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = int(os.environ.get("MAP_SAMPLES", "32"))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast" if "AgX - Medium High Contrast" in [l.name for l in []] else scene.view_settings.look
scene.view_settings.exposure = float(os.environ.get("MAP_EXPOSURE", "1.2"))

VIEWS = json.loads(os.environ.get("MAP_VIEWS", "null")) or {
    "aerial": [[150, 140, 190], [0, 0, 0], 50],
    "spawn_to_core": [[6, 7, 52], [0, 6, 0], 70],
    "north_gate_out": [[0, 7, -40], [0, 5, -140], 70],
    "lane_to_base": [[-12, 7, -150], [0, 9, -64], 70],
}
cam_data = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
for name, (eye, target, fov) in VIEWS.items():
    cam.location = to_blender(eye)
    direction = to_blender(target) - to_blender(eye)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam_data.angle = math.radians(fov)
    cam_data.clip_end = 2000
    scene.render.filepath = os.path.join(out_dir, f"{prefix}_{name}.png")
    bpy.ops.render.render(write_still=True)
    print("rendered", scene.render.filepath)
