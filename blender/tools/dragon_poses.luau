-- Dumps DragonRig's procedural poses as JSON for the Blender review renders (blender/scripts/render_hollow.py),
-- so the sheets show the dragon exactly as the game poses it:
--   lune run blender/tools/dragon_poses.luau > blender/build/dragon_poses.json
-- Each entry: pose name, time, and per segment the local Transform (a 3x4 matrix, Roblox axes, row-major
-- rotation then position) plus the joints of the rest pose.
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")

local root = process.cwd
local src = fs.readFile(root .. "/src/match/client/Controllers/DragonRig.luau")
local env = setmetatable({ Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum, Color3 = roblox.Color3 }, { __index = _G })
local Rig = luau.load(src, { debugName = "DragonRig", environment = env })()

-- (pose, time, look direction in the root's space or nil): flaps are caught mid-downstroke and at the top.
local SHOTS = {
	{ "Ground", 0.0 },
	{ "Fly", 0.26 }, -- downstroke
	{ "Fly", 0.79 }, -- upstroke
	{ "Hover", 0.18 },
	{ "Breath", 0.2, { -0.35, -0.75, -0.55 } },
	{ "Dive", 0.0 },
	{ "Roar", 0.0 },
	{ "Bite", 0.0 },
	{ "Reel", 0.0 },
	{ "Dead", 0.0 },
}

local out = { Joints = {}, Parents = {}, Shots = {} }
for _, seg in Rig.Segments do
	out.Joints[seg.Name] = { seg.Joint.X, seg.Joint.Y, seg.Joint.Z }
	out.Parents[seg.Name] = seg.Parent
end
for _, shot in SHOTS do
	local look = if shot[3] then roblox.Vector3.new(shot[3][1], shot[3][2], shot[3][3]) else nil
	local tf = Rig.transforms({ Pose = shot[1], Since = 10, Time = shot[2], Look = look })
	local segs = {}
	for name, cf in tf do
		local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		segs[name] = { r00, r01, r02, r10, r11, r12, r20, r21, r22, x, y, z }
	end
	table.insert(out.Shots, { Pose = shot[1], Time = shot[2], Transforms = segs })
end
print(serde.encode("json", out, true))
