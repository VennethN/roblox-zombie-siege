"""Render what the first-person view model shows, for checking guns, sights and hands without Roblox.

    blender -b --factory-startup -P tools/viewmodel_preview.py -- out_dir R7 C5 P9 ...

Reproduces src/match/client/Controllers/ViewModel.luau's steady-state maths around each exported weapon
(assets/models/<Name>.fbx): the hip pose, the aimed pose that puts the weapon's Sight marker at
(0, 0, -eye relief) in front of the camera, and the part-built arms solved with the same two-bone IK.
Renders a 16:9 frame with Roblox's vertical field of view (72°, times the weapon's AdsFov when aimed) and
a centre dot, so you can see whether the sights line up and where the hands land. The numbers below
must match ViewModel.luau and src/shared/Config/Weapons.luau.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/viewmodel"
NAMES = argv[1:] or ["P9", "Vesper", "R7", "C5", "Warden12", "L308", "D10", "Anvil"]
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(OUT, exist_ok=True)

# From ViewModel.luau / Weapons.luau
TYPE = {"P9": "Pistol", "Vesper": "SMG", "R7": "Rifle", "C5": "Rifle", "Warden12": "Shotgun", "L308": "Bolt", "D10": "DMR", "Anvil": "LMG"}
HIP = {
    "Pistol": (0.38, -0.55, -1.55), "SMG": (0.45, -0.62, -1.5), "Rifle": (0.48, -0.64, -1.5), "Shotgun": (0.48, -0.66, -1.45),
    "Bolt": (0.48, -0.66, -1.45), "DMR": (0.48, -0.66, -1.45), "LMG": (0.52, -0.74, -1.4),
}
WEAPON_HIP = {"P9": (0.38, -0.55, -1.55), "Vesper": (0.45, -0.62, -1.5)}
RELIEF = {"Pistol": 1.55, "SMG": 1.25, "Rifle": 1.35, "Shotgun": 1.3, "Bolt": 0.45, "DMR": 0.45, "LMG": 1.3}
WEAPON_RELIEF = {"P9": 1.55, "Vesper": 1.25}
ADS_FOV = {"P9": 0.88, "Vesper": 0.85, "R7": 0.8, "C5": 0.75, "Warden12": 0.88, "L308": 0.32, "D10": 0.4, "Anvil": 0.85}
FOV = 72.0
UPPER, FORE = 1.6, 1.55
SHOULDER_R = Vector((0.8, -1.35, 0.25))
SHOULDER_L = Vector((-0.75, -1.35, 0.25))


def roblox_angles(x, y, z):
    """CFrame.Angles(x, y, z) = Rx * Ry * Rz (radians) as a 3x3 matrix in Roblox axes."""
    return Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(z, 3, "Z")


def to_blender(v):
    """Roblox (x, y, z) -> Blender (x, -z, y)."""
    return Vector((v.x, -v.z, v.y))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_weapon(name):
    path = os.path.join(REPO, "assets", "models", name + ".fbx")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    bpy.ops.object.select_all(action="DESELECT")
    return objs


def marker(objs, key):
    for o in objs:
        base = o.name.split(".")[0]
        if base == key or base.endswith("__" + key):
            return o
    return None


def world_center(o):
    """Centre of a marker cube in world space."""
    verts = [o.matrix_world @ v.co for v in o.data.vertices] if o.type == "MESH" else [o.matrix_world.translation]
    return sum(verts, Vector()) / len(verts)


def weapon_frame(objs):
    grip, fwd, up = (marker(objs, k) for k in ("Grip", "Fwd", "Up"))
    if not (grip and fwd and up):
        raise SystemExit("markers missing")
    o = world_center(grip)
    f = world_center(fwd) - o
    scale = f.length
    f.normalize()
    u = world_center(up) - o
    u = (u - f * u.dot(f)).normalized()
    s = f.cross(u)
    # world -> (s, f, u) in studs
    rot = Matrix((s, f, u))
    return o, rot, scale


def to_sfu(point, frame):
    o, rot, scale = frame
    return rot @ (point - o) / scale


def ik_elbow(shoulder, target, pole):
    to = target - shoulder
    d = min(max(to.length, 0.05), UPPER + FORE - 0.01)
    direction = to.normalized()
    cos_a = (UPPER * UPPER + d * d - FORE * FORE) / (2 * UPPER * d)
    a = math.acos(max(-1.0, min(1.0, cos_a)))
    pole_dir = pole - direction * pole.dot(direction)
    pole_dir = pole_dir.normalized() if pole_dir.length > 1e-3 else Vector((0, -1, 0))
    return shoulder + (direction * math.cos(a) + pole_dir * math.sin(a)) * UPPER


ARM_WIDTH = 0.5  # ViewModel.luau: first-person arm thickness
HAND_LENGTH = 0.15  # an R15 hand (1 x 0.3 x 1) at the arm's scale


def segment(top, bottom, width, color, name, right=Vector((1, 0, 0))):
    """An R15 arm segment as in ViewModel.luau: a square block from `top` to `bottom`, rolled by `right`."""
    bone = top - bottom
    length = bone.length
    y = bone.normalized()
    x = right - y * right.dot(y)
    x = x.normalized() if x.length > 1e-3 else Vector((1, 0, 0))
    z = x.cross(y)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(top + bottom) / 2)
    obj = bpy.context.active_object
    obj.name = name
    obj.matrix_world = Matrix((
        (x.x * width, y.x * length, z.x * width, (top.x + bottom.x) / 2),
        (x.y * width, y.y * length, z.y * width, (top.y + bottom.y) / 2),
        (x.z * width, y.z * length, z.z * width, (top.z + bottom.z) / 2),
        (0, 0, 0, 1),
    ))
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*color, 1)
    obj.data.materials.append(mat)
    return obj


def arm(shoulder, grip, pole, side):
    """The view model's arm: the wrist a hand's length back towards the shoulder, IK to the elbow."""
    wrist = grip + (shoulder - grip).normalized() * HAND_LENGTH
    elbow = ik_elbow(shoulder, wrist, pole)
    sleeve, skin = (0.33, 0.36, 0.28), (0.92, 0.72, 0.57)
    segment(shoulder, elbow, ARM_WIDTH, sleeve, side + "Upper")
    segment(elbow, wrist, ARM_WIDTH, tuple(c * 0.92 for c in sleeve), side + "Lower")
    segment(wrist, grip, ARM_WIDTH, skin, side + "Hand")
    return wrist


def cylinder(a, b, radius, color, name):
    mid = (a + b) / 2
    length = (b - a).length
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=length, location=mid)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference((b - a).normalized())
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*color, 1)
    obj.data.materials.append(mat)
    return obj


def render(name, mode):
    clear()
    objs = import_weapon(name)
    frame = weapon_frame(objs)
    sight = to_sfu(world_center(marker(objs, "Sight")), frame) if marker(objs, "Sight") else Vector((0, -0.5, 0.5))
    support = marker(objs, "Support")
    support_sfu = to_sfu(world_center(support), frame) if support else None
    for o in objs:
        base = o.name.split(".")[0]
        if base in ("Grip", "Fwd", "Up", "Muzzle", "Sight", "Support", "Eject", "Spin", "Pivot") or "__" in base and base.split("__")[-1] in ("Grip", "Fwd", "Up", "Muzzle", "Sight", "Support", "Eject"):
            o.hide_render = True
    wtype = TYPE[name]
    # Roblox camera space: x right, y up, -z forward. Gun point (s, f, u) -> camera-aligned (s, u, -f).
    def cam_point(sfu, pos, rot):
        return pos + rot @ Vector((sfu.x, sfu.z, -sfu.y))

    if mode == "hip":
        pos = Vector(WEAPON_HIP.get(name, HIP[wtype]))
        rot = roblox_angles(0, math.radians(2.5), math.radians(-2))
        fov = FOV
    else:
        relief = WEAPON_RELIEF.get(name, RELIEF[wtype])
        pos = Vector((0, 0, -relief)) - Vector((sight.x, sight.z, -sight.y))
        rot = Matrix.Identity(3)
        fov = FOV * ADS_FOV[name]
    # Move every weapon object: world vertex -> (s,f,u) -> camera space -> Blender.
    for o in objs:
        if o.type != "MESH":
            continue
        mw = o.matrix_world.copy()
        for v in o.data.vertices:
            p = to_sfu(mw @ v.co, frame)
            v.co = to_blender(cam_point(p, pos, rot))
        o.matrix_world = Matrix.Identity(4)
        mat = bpy.data.materials.new("gun")
        mat.diffuse_color = (0.2, 0.21, 0.22, 1)
        if not o.data.materials:
            o.data.materials.append(mat)
    # Arms (same IK as ViewModel.luau)
    grip_cam = cam_point(Vector((0.02, -0.08, -0.12)), pos, rot)
    right = to_blender(grip_cam)
    down_r = to_blender(Vector((0.35, -1, 0.3)))
    down_l = to_blender(Vector((-0.5, -1, 0.3)))
    sr, sl = to_blender(SHOULDER_R), to_blender(SHOULDER_L)
    arm(sr, right, down_r, "R")
    if support_sfu is not None:
        left = to_blender(cam_point(support_sfu + Vector((0, 0, -0.12)), pos, rot))
    else:
        left = to_blender(cam_point(Vector((-0.12, -0.1, -0.18)), pos, rot))
    wrist_l = arm(sl, left, down_l, "L")
    reach_l = (wrist_l - sl).length
    # Camera at the origin looking along Roblox -Z = Blender +Y.
    cam_data = bpy.data.cameras.new("cam")
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle_y = math.radians(fov)
    cam_data.clip_start = 0.05
    cam = bpy.data.objects.new("cam", cam_data)
    cam.rotation_euler = (math.radians(90), 0, 0)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    # Centre dot far away (where bullets go).
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.004 * fov / 72, location=(0, 1.0, 0))
    dot = bpy.context.active_object
    m = bpy.data.materials.new("dot")
    m.use_nodes = True
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1, 0.1, 0.1, 1)
    em.inputs["Strength"].default_value = 8
    m.node_tree.links.new(em.outputs[0], m.node_tree.nodes["Material Output"].inputs[0])
    dot.data.materials.append(m)
    light = bpy.data.objects.new("light", bpy.data.lights.new("light", "SUN"))
    light.rotation_euler = (math.radians(50), math.radians(20), math.radians(30))
    light.data.energy = 4
    bpy.context.scene.collection.objects.link(light)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.34, 0.36, 1)
    bpy.context.scene.world = world
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 640
    scene.render.resolution_y = 360
    scene.render.filepath = os.path.join(OUT, f"{name}_{mode}.png")
    bpy.ops.render.render(write_still=True)
    print(f"VIEW {name} {mode}: sight(s,f,u)=({sight.x:.3f},{sight.y:.3f},{sight.z:.3f}) left-hand reach {reach_l:.2f} of {UPPER + FORE:.2f}")


for weapon in NAMES:
    if not os.path.exists(os.path.join(REPO, "assets", "models", weapon + ".fbx")):
        print("VIEW skip", weapon, "(no FBX)")
        continue
    for mode in ("hip", "ads"):
        try:
            render(weapon, mode)
        except SystemExit as error:
            print("VIEW", weapon, mode, "failed:", error)
print("VIEW_DONE")
