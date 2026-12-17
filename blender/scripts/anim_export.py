"""Read the authored actions back out of Blender and write Roblox files.

For every action tagged `zs_anim`:
  * assets/animations/<Name>.rbxmx  (KeyframeSequence, XML)
  * an entry in src/shared/Generated/AnimationData.luau

Transforms are measured from the evaluated pose (scene.frame_set), not taken
from the authoring tables, so edits made by hand in Blender are exported too.
"""

import math
import os
import re

import bpy
from mathutils import Matrix, Vector

import common as C
from anim_author import ANIM_TAG, action_fcurves

_BONE_RE = re.compile(r'pose\.bones\["([^"]+)"\]\.(rotation_quaternion|location|rotation_euler)')


def tagged_actions():
    return sorted((a for a in bpy.data.actions if a.get(ANIM_TAG)), key=lambda a: a.name)


def action_keys(action):
    """keyed bones, sorted key frames, and the easing of each (bone, frame)."""
    keyed = []
    frames = set()
    easing = {}
    for fc in action_fcurves(action):
        m = _BONE_RE.match(fc.data_path)
        if not m:
            continue
        bone = m.group(1)
        if bone not in keyed:
            keyed.append(bone)
        for kp in fc.keyframe_points:
            f = round(kp.co.x, 3)
            frames.add(f)
            if kp.interpolation == "LINEAR":
                e = "Linear"
            elif kp.interpolation == "CONSTANT":
                e = "Constant"
            else:
                e = "Cubic"
            # Linear wins if any channel of the bone is linear at this frame.
            if easing.get((bone, f)) != "Linear":
                easing[(bone, f)] = e
    keyed = [p for p in C.PARTS if p in keyed]
    return keyed, sorted(frames), easing


def world_aligned(arm, part):
    pb = arm.pose.bones[part]
    return pb.matrix.to_3x3().normalized() @ arm.data.bones[part].matrix_local.to_3x3().inverted()


def sample(arm, action, frame, keyed):
    """Roblox-space (rotation 3x3, position) of every keyed joint at `frame`."""
    arm.animation_data.action = action
    whole = int(frame)
    bpy.context.scene.frame_set(whole, subframe=frame - whole)
    poses = {}
    for part in keyed:
        w = world_aligned(arm, part)
        parent = C.PARENT[part]
        wp = world_aligned(arm, parent) if parent else Matrix.Identity(3)
        T = wp.inverted() @ w
        R = C.b2r_rot(T)
        pos = Vector((0, 0, 0))
        if part == "LowerTorso":
            delta = arm.pose.bones[part].head - arm.data.bones[part].head_local
            pos = C.b2r_vec(delta)
        poses[part] = (R, pos)
    return poses


def export_action(arm, action):
    keyed, frames, easing = action_keys(action)
    keyframes = []
    for f in frames:
        poses = sample(arm, action, f, keyed)
        keyframes.append((f / C.FPS, f, poses))
    return {
        "name": action.name,
        "length": float(action["length"]),
        "loop": bool(action["loop"]),
        "priority": action["priority"],
        "keyed": keyed,
        "keyframes": keyframes,
        "easing": easing,
    }


# ---------------------------------------------------------------------------
# rbxmx
# ---------------------------------------------------------------------------

def _fmt(x):
    if abs(x) < 5e-7:
        x = 0.0
    s = "%.6f" % x
    s = s.rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


class _Ref:
    def __init__(self):
        self.n = 0

    def __call__(self):
        self.n += 1
        return "RBX%08X" % self.n


def _needed(part, keyed):
    if part in keyed:
        return True
    return any(_needed(c, keyed) for c in C.CHILDREN[part])


def _pose_xml(part, poses, keyed, ease_of, ref, depth):
    ind = "\t" * depth
    if part in keyed:
        R, pos = poses[part]
        weight = 1
        style = ease_of(part)
    else:
        R, pos = Matrix.Identity(3), Vector((0, 0, 0))
        weight = 0
        style = "Linear"
    lines = [
        '%s<Item class="Pose" referent="%s">' % (ind, ref()),
        "%s\t<Properties>" % ind,
        '%s\t\t<CoordinateFrame name="CFrame">' % ind,
        "%s\t\t\t<X>%s</X>" % (ind, _fmt(pos.x)),
        "%s\t\t\t<Y>%s</Y>" % (ind, _fmt(pos.y)),
        "%s\t\t\t<Z>%s</Z>" % (ind, _fmt(pos.z)),
    ]
    for i in range(3):
        for k in range(3):
            lines.append("%s\t\t\t<R%d%d>%s</R%d%d>" % (ind, i, k, _fmt(R[i][k]), i, k))
    lines += [
        "%s\t\t</CoordinateFrame>" % ind,
        '%s\t\t<token name="EasingDirection">%d</token>' % (ind, C.EASING_DIRECTION_TOKENS["InOut"]),
        '%s\t\t<token name="EasingStyle">%d</token>' % (ind, C.EASING_STYLE_TOKENS[style]),
        '%s\t\t<float name="MaskWeight">0</float>' % ind,
        '%s\t\t<string name="Name">%s</string>' % (ind, part),
        '%s\t\t<float name="Weight">%d</float>' % (ind, weight),
        "%s\t</Properties>" % ind,
    ]
    for child in C.CHILDREN[part]:
        if _needed(child, keyed):
            lines += _pose_xml(child, poses, keyed, ease_of, ref, depth + 1)
    lines.append("%s</Item>" % ind)
    return lines


def to_rbxmx(data):
    ref = _Ref()
    out = [
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        '\t<Item class="KeyframeSequence" referent="%s">' % ref(),
        "\t\t<Properties>",
        '\t\t\t<float name="AuthoredHipHeight">2</float>',
        '\t\t\t<bool name="Loop">%s</bool>' % ("true" if data["loop"] else "false"),
        '\t\t\t<string name="Name">%s</string>' % data["name"],
        '\t\t\t<token name="Priority">%d</token>' % C.PRIORITY_TOKENS[data["priority"]],
        "\t\t</Properties>",
    ]
    for t, f, poses in data["keyframes"]:
        out += [
            '\t\t<Item class="Keyframe" referent="%s">' % ref(),
            "\t\t\t<Properties>",
            '\t\t\t\t<string name="Name">Keyframe</string>',
            '\t\t\t\t<float name="Time">%s</float>' % _fmt(round(t, 4)),
            "\t\t\t</Properties>",
        ]
        # HumanoidRootPart is a container pose (Weight 0) holding LowerTorso.
        ind = "\t\t\t"
        out += [
            '%s<Item class="Pose" referent="%s">' % (ind, ref()),
            "%s\t<Properties>" % ind,
            '%s\t\t<CoordinateFrame name="CFrame"><X>0</X><Y>0</Y><Z>0</Z>'
            "<R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12>"
            "<R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>" % ind,
            '%s\t\t<token name="EasingDirection">%d</token>' % (ind, C.EASING_DIRECTION_TOKENS["InOut"]),
            '%s\t\t<token name="EasingStyle">0</token>' % ind,
            '%s\t\t<float name="MaskWeight">0</float>' % ind,
            '%s\t\t<string name="Name">HumanoidRootPart</string>' % ind,
            '%s\t\t<float name="Weight">0</float>' % ind,
            "%s\t</Properties>" % ind,
        ]

        def ease_of(part, f=f):
            return data["easing"].get((part, f), "Cubic")

        out += _pose_xml("LowerTorso", poses, data["keyed"], ease_of, ref, 4)
        out.append("%s</Item>" % ind)
        out.append("\t\t</Item>")
    out += ["\t</Item>", "</roblox>", ""]
    return "\n".join(out)


# ---------------------------------------------------------------------------
# Luau data
# ---------------------------------------------------------------------------

def _n(x):
    x = round(x, 4)
    if x == 0:
        return "0"
    s = ("%.4f" % x).rstrip("0").rstrip(".")
    return s


def to_luau_entry(data):
    lines = [
        '\t["%s"] = {' % data["name"],
        "\t\tLength = %s," % _n(data["length"]),
        "\t\tLooped = %s," % ("true" if data["loop"] else "false"),
        '\t\tPriority = "%s",' % data["priority"],
        "\t\tKeyframes = {",
    ]
    for t, f, poses in data["keyframes"]:
        eases = {data["easing"].get((p, f), "Cubic") for p in data["keyed"]}
        ease = "Linear" if "Linear" in eases else ("Constant" if "Constant" in eases else "Cubic")
        parts = []
        for p in data["keyed"]:
            R, pos = poses[p]
            q = R.to_quaternion()
            if q.w < 0:
                q.negate()
            vals = [pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w]
            parts.append("%s = { %s }" % (p, ", ".join(_n(v) for v in vals)))
        lines.append('\t\t\t{ Time = %s, Easing = "%s", Poses = { %s } },' % (_n(t), ease, ", ".join(parts)))
    lines += ["\t\t},", "\t},"]
    return "\n".join(lines)


HEADER = """--!strict
-- GENERATED by blender/scripts/anim_export.py from the Blender actions.
-- Do not edit by hand: change the animation in Blender (or blender/scripts/anim_defs.py)
-- and run blender/build_all.sh.
--
-- Each pose is { x, y, z, qx, qy, qz, qw } for CFrame.new(x, y, z, qx, qy, qz, qw):
-- the Motor6D.Transform of the joint that drives that R15 part.

export type Pose = { number }
export type Keyframe = { Time: number, Easing: string, Poses: { [string]: Pose } }
export type Animation = { Length: number, Looped: boolean, Priority: string, Keyframes: { Keyframe } }

local AnimationData: { [string]: Animation } = {
"""


_NUMBER = re.compile(r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?")


def same_text(a, b, tol=1e-5):
    """True when two generated texts differ only in numbers, each by at most tol."""
    if a == b:
        return True
    if _NUMBER.sub("#", a) != _NUMBER.sub("#", b):
        return False
    na, nb = _NUMBER.findall(a), _NUMBER.findall(b)
    return len(na) == len(nb) and all(abs(float(x) - float(y)) <= tol for x, y in zip(na, nb))


def write_all(arm):
    """Write every tagged action. A .rbxmx that matches the committed file within 1e-5 is left as it is, so
    its binary build and upload hash don't change."""
    C.ensure_dirs()
    entries = []
    results = []
    for action in tagged_actions():
        data = export_action(arm, action)
        path = os.path.join(C.ANIMS_DIR, action.name + ".rbxmx")
        text = to_rbxmx(data)
        old = None
        if os.path.exists(path):
            with open(path, encoding="utf-8") as fh:
                old = fh.read()
        if old is not None and same_text(text, old):
            data["file_status"] = "unchanged"
        else:
            data["file_status"] = "written" if old is None else "updated"
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(text)
        entries.append(to_luau_entry(data))
        results.append(data)
    with open(os.path.join(C.GENERATED_DIR, "AnimationData.luau"), "w", encoding="utf-8") as fh:
        fh.write(HEADER + "\n".join(entries) + "\n}\n\nreturn AnimationData\n")
    arm.animation_data.action = None
    return results


def angle_between(Ra, Rb):
    d = Ra.transposed() @ Rb
    c = max(-1.0, min(1.0, (d[0][0] + d[1][1] + d[2][2] - 1) / 2))
    return math.degrees(math.acos(c))


def round_trip_error(results, specs):
    """Compare exported transforms with the authored tables."""
    from anim_author import resolve

    by_name = {s["name"]: s for s in specs}
    worst_rot, worst_pos, worst_at = 0.0, 0.0, ""
    for data in results:
        spec = by_name[data["name"]]
        keyed, keys = resolve(spec)
        assert keyed == data["keyed"], (data["name"], keyed, data["keyed"])
        assert len(keys) == len(data["keyframes"]), (data["name"], len(keys), len(data["keyframes"]))
        for (t, _e, pose), (te, _f, poses) in zip(keys, data["keyframes"]):
            assert abs(t - te) < 0.5 / C.FPS, (data["name"], t, te)
            for j in keyed:
                a = angle_between(pose[j][0], poses[j][0])
                p = (pose[j][1] - poses[j][1]).length
                if a > worst_rot:
                    worst_rot, worst_at = a, "%s %s t=%.3f" % (data["name"], j, t)
                worst_pos = max(worst_pos, p)
    return worst_rot, worst_pos, worst_at
