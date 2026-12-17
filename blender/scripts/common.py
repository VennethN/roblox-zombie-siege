"""Shared constants and maths for the Zombie Siege Blender pipeline.

Plain bpy/mathutils only, so the same code runs headless
(`blender -b -P ...`) or pasted into Blender MCP's `execute_blender_code`.

Conventions (see docs/ASSET_CONTRACT.md):
  * 1 Blender unit = 1 Roblox stud.
  * Roblox (x, y, z) = Blender (x, z, -y). The character faces Blender +Y.
"""

import math
import os

from mathutils import Euler, Matrix, Quaternion, Vector  # noqa: F401

# Repository root: blender/scripts/common.py -> repo
SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.dirname(SCRIPTS_DIR)
REPO_DIR = os.path.dirname(BLENDER_DIR)
BUILD_DIR = os.path.join(BLENDER_DIR, "build")
ASSETS_DIR = os.path.join(REPO_DIR, "assets")
MODELS_DIR = os.path.join(ASSETS_DIR, "models")
ANIMS_DIR = os.path.join(ASSETS_DIR, "animations")
ANIMS_BUILD_DIR = os.path.join(ANIMS_DIR, "build")
PREVIEWS_DIR = os.path.join(ASSETS_DIR, "previews")
GENERATED_DIR = os.path.join(REPO_DIR, "src", "shared", "Generated")
BLEND_FILE = os.path.join(BUILD_DIR, "zombie_siege_assets.blend")

FPS = 60  # keys may sit between frames (sub-frame keys)

# Blender armature space -> Roblox space
M_B2R = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
M_R2B = M_B2R.transposed()


def r2b_vec(v):
    """Roblox (x, y, z) -> Blender Vector."""
    return M_R2B @ Vector(v)


def b2r_vec(v):
    return M_B2R @ Vector(v)


def r2b_rot(m3):
    """Rotation expressed in Roblox axes -> the same rotation in Blender axes."""
    return M_R2B @ m3 @ M_B2R


def b2r_rot(m3):
    return M_B2R @ m3 @ M_R2B


def roblox_angles(rx, ry, rz):
    """Equivalent of Roblox CFrame.Angles(rx, ry, rz) in degrees: Rx * Ry * Rz."""
    return (
        Matrix.Rotation(math.radians(rx), 3, "X")
        @ Matrix.Rotation(math.radians(ry), 3, "Y")
        @ Matrix.Rotation(math.radians(rz), 3, "Z")
    )


# ---------------------------------------------------------------------------
# R15 rig description (Roblox coordinates)
# name: (parent, joint name, pivot, child_point_for_bone_tail)
# ---------------------------------------------------------------------------
R15 = [
    ("LowerTorso", None, "Root", (0, 2.2, 0), (0, 2.4, 0)),
    ("UpperTorso", "LowerTorso", "Waist", (0, 2.4, 0), (0, 4.0, 0)),
    ("Head", "UpperTorso", "Neck", (0, 4.0, 0), (0, 5.2, 0)),
    ("RightUpperArm", "UpperTorso", "RightShoulder", (1.5, 3.75, 0), (1.5, 2.85, 0)),
    ("RightLowerArm", "RightUpperArm", "RightElbow", (1.5, 2.85, 0), (1.5, 2.05, 0)),
    ("RightHand", "RightLowerArm", "RightWrist", (1.5, 2.05, 0), (1.5, 1.75, 0)),
    ("LeftUpperArm", "UpperTorso", "LeftShoulder", (-1.5, 3.75, 0), (-1.5, 2.85, 0)),
    ("LeftLowerArm", "LeftUpperArm", "LeftElbow", (-1.5, 2.85, 0), (-1.5, 2.05, 0)),
    ("LeftHand", "LeftLowerArm", "LeftWrist", (-1.5, 2.05, 0), (-1.5, 1.75, 0)),
    ("RightUpperLeg", "LowerTorso", "RightHip", (0.5, 2.0, 0), (0.5, 1.15, 0)),
    ("RightLowerLeg", "RightUpperLeg", "RightKnee", (0.5, 1.15, 0), (0.5, 0.3, 0)),
    ("RightFoot", "RightLowerLeg", "RightAnkle", (0.5, 0.3, 0), (0.5, 0.0, 0)),
    ("LeftUpperLeg", "LowerTorso", "LeftHip", (-0.5, 2.0, 0), (-0.5, 1.15, 0)),
    ("LeftLowerLeg", "LeftUpperLeg", "LeftKnee", (-0.5, 1.15, 0), (-0.5, 0.3, 0)),
    ("LeftFoot", "LeftLowerLeg", "LeftAnkle", (-0.5, 0.3, 0), (-0.5, 0.0, 0)),
]
PARTS = [r[0] for r in R15]
PARENT = {r[0]: r[1] for r in R15}
PIVOT = {r[0]: r[3] for r in R15}
CHILDREN = {p: [r[0] for r in R15 if r[1] == p] for p in PARTS}

ARM_JOINTS = [
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
]
UPPER_JOINTS = ["UpperTorso", "Head"] + ARM_JOINTS
FULL_JOINTS = list(PARTS)
# "Legs": LowerTorso and the legs (docs/ASSETS.md "Legs + LowerTorso", the crouch), so the upper body keeps
# whatever hold is playing.
LEG_JOINTS = ["LowerTorso", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]
KEY_SETS = {"Arms": ARM_JOINTS, "Upper": UPPER_JOINTS, "Full": FULL_JOINTS, "Legs": LEG_JOINTS}

# Blocky preview mesh boxes (Roblox coords): part -> (center, size)
PART_BOXES = {
    "LowerTorso": ((0, 2.2, 0), (2.0, 0.4, 1.0)),
    "UpperTorso": ((0, 3.2, 0), (2.0, 1.6, 1.0)),
    "Head": ((0, 4.6, 0), (1.2, 1.2, 1.2)),
    "RightUpperArm": ((1.5, 3.425, 0), (1.0, 1.15, 1.0)),
    "RightLowerArm": ((1.5, 2.45, 0), (1.0, 0.8, 1.0)),
    "RightHand": ((1.5, 1.9, 0), (1.0, 0.3, 1.0)),
    "LeftUpperArm": ((-1.5, 3.425, 0), (1.0, 1.15, 1.0)),
    "LeftLowerArm": ((-1.5, 2.45, 0), (1.0, 0.8, 1.0)),
    "LeftHand": ((-1.5, 1.9, 0), (1.0, 0.3, 1.0)),
    "RightUpperLeg": ((0.5, 1.575, 0), (1.0, 0.85, 1.0)),
    "RightLowerLeg": ((0.5, 0.725, 0), (1.0, 0.85, 1.0)),
    "RightFoot": ((0.5, 0.15, 0), (1.0, 0.3, 1.0)),
    "LeftUpperLeg": ((-0.5, 1.575, 0), (1.0, 0.85, 1.0)),
    "LeftLowerLeg": ((-0.5, 0.725, 0), (1.0, 0.85, 1.0)),
    "LeftFoot": ((-0.5, 0.15, 0), (1.0, 0.3, 1.0)),
}

# Grip point in hand space (Roblox coords relative to the wrist pivot):
# centre of the hand block.
HAND_GRIP_OFFSET = (0, -0.15, 0)

PRIORITY_TOKENS = {
    "Idle": 0, "Movement": 1, "Action": 2, "Action2": 3, "Action3": 4, "Action4": 5, "Core": 1000,
}
EASING_STYLE_TOKENS = {"Linear": 0, "Constant": 1, "Elastic": 2, "Cubic": 3, "Bounce": 4, "CubicV2": 5}
EASING_DIRECTION_TOKENS = {"In": 0, "Out": 1, "InOut": 2}


def ensure_dirs():
    for d in (BUILD_DIR, MODELS_DIR, ANIMS_DIR, ANIMS_BUILD_DIR, PREVIEWS_DIR, GENERATED_DIR):
        os.makedirs(d, exist_ok=True)


def script_args():
    import sys
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []
