"""Turn the animation tables in anim_defs.py into Blender actions.

Keys are authored in Roblox joint space: each joint value is the Euler
rotation (degrees) of Roblox `CFrame.Angles(rx, ry, rz)` that becomes the
Motor6D.Transform of that joint. `LowerTorso` may carry a position offset as a
4th..6th value (studs, Roblox axes).

Each key is a full pose: a joint missing from a key keeps its value from the
previous key (first key: identity). This matches how Roblox interpolates the
poses of a KeyframeSequence.
"""

import bpy
from mathutils import Matrix, Quaternion, Vector

import common as C

ANIM_TAG = "zs_anim"


def resolve(spec):
    """Return (keyed_joints, [(time, ease, {joint: (R3, pos)})]) in Roblox space."""
    keyset = C.KEY_SETS[spec["keys_kind"]]
    mentioned = []
    for _t, pose in spec["keys"]:
        for j in pose:
            if j.startswith("_"):
                continue
            if j not in keyset:
                raise ValueError("%s keys %s, outside %s set" % (spec["name"], j, spec["keys_kind"]))
            if j not in mentioned:
                mentioned.append(j)
    keyed = list(keyset) if spec["keys_kind"] == "Full" else [j for j in C.PARTS if j in mentioned]

    keys = list(spec["keys"])
    if spec["loop"]:
        if abs(keys[-1][0] - spec["length"]) > 1e-6:
            first = dict(keys[0][1])
            first.pop("_ease", None)
            keys.append((spec["length"], first))
    elif abs(keys[-1][0] - spec["length"]) > 1e-6:
        raise ValueError("%s: last key %.3f != length %.3f" % (spec["name"], keys[-1][0], spec["length"]))

    current = {j: ((0, 0, 0), (0, 0, 0)) for j in keyed}
    out = []
    for t, pose in keys:
        ease = pose.get("_ease", spec.get("easing", "Cubic"))
        for j, v in pose.items():
            if j.startswith("_"):
                continue
            rot = tuple(v[:3])
            pos = tuple(v[3:6]) if len(v) >= 6 else (0, 0, 0)
            if j != "LowerTorso" and len(v) > 3:
                raise ValueError("%s: only LowerTorso may translate (%s)" % (spec["name"], j))
            current[j] = (rot, pos)
        frame_pose = {}
        for j in keyed:
            rot, pos = current[j]
            frame_pose[j] = (C.roblox_angles(*rot), Vector(pos))
        out.append((t, ease, frame_pose))
    return keyed, out


def _ease_to_blender(kp, ease):
    if ease == "Linear":
        kp.interpolation = "LINEAR"
    elif ease == "Constant":
        kp.interpolation = "CONSTANT"
    else:
        kp.interpolation = "CUBIC"
        kp.easing = "EASE_IN_OUT"


def action_fcurves(action):
    """F-curves of an action, for both legacy and slotted (4.4+) actions."""
    curves = []
    layers = getattr(action, "layers", None)
    if layers:
        for layer in layers:
            for strip in layer.strips:
                for bag in getattr(strip, "channelbags", []):
                    curves.extend(bag.fcurves)
    if not curves:
        try:
            curves = list(action.fcurves)
        except AttributeError:
            curves = []
    return curves


def author(arm, spec):
    name = spec["name"]
    old = bpy.data.actions.get(name)
    if old is not None:
        bpy.data.actions.remove(old)
    keyed, keys = resolve(spec)

    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    action[ANIM_TAG] = True
    action["length"] = float(spec["length"])
    action["loop"] = bool(spec["loop"])
    action["priority"] = spec["priority"]
    action["keys_kind"] = spec["keys_kind"]
    action["impact"] = float(spec.get("impact") or -1.0)
    action["preview"] = spec.get("preview", "")
    action["preview_base"] = spec.get("preview_base") or ""

    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = action

    prev_q = {}
    ease_at = {}
    for t, ease, pose in keys:
        frame = round(t * C.FPS, 3)
        ease_at[frame] = ease
        for j in keyed:
            R, pos = pose[j]
            pb = arm.pose.bones[j]
            cr = arm.data.bones[j].matrix_local.to_3x3()
            D = C.r2b_rot(R)
            basis = cr.inverted() @ D @ cr
            q = basis.to_quaternion()
            if j in prev_q and prev_q[j].dot(q) < 0:
                q.negate()
            prev_q[j] = q.copy()
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=frame, group=j)
            if j == "LowerTorso":
                pb.location = cr.inverted() @ C.r2b_vec(pos)
                pb.keyframe_insert("location", frame=frame, group=j)

    for fc in action_fcurves(action):
        for kp in fc.keyframe_points:
            _ease_to_blender(kp, ease_at.get(round(kp.co.x, 3), "Cubic"))
        fc.update()
    action.frame_range = (0, round(spec["length"] * C.FPS))
    return action


def author_all(arm, specs):
    from rig import reset_pose
    actions = []
    for spec in specs:
        reset_pose(arm)
        actions.append(author(arm, spec))
    arm.animation_data.action = None
    reset_pose(arm)
    return actions
