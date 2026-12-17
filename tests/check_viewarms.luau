-- Real-server check of the first-person arms (Shared.UI.ViewArms), which otherwise only run in a player's
-- client: builds them from a real R15 character wearing a class kit, poses them, and checks the joints,
-- sizes and kit pieces; then the stand-ins without a character.
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id <match place> --timeout 200 tests/check_viewarms.luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ViewArms = require(ReplicatedStorage.Shared.UI.ViewArms)
local AssetLoader = require(ServerScriptService.Server.Systems.AssetLoader) :: any

local failures: { string } = {}
local report: { [string]: any } = {}
local function check(ok: boolean, message: string)
	if not ok then
		table.insert(failures, message)
	end
end
local function near(a: Vector3, b: Vector3, tolerance: number?): boolean
	return (a - b).Magnitude <= (tolerance or 1e-3)
end

AssetLoader.init()
AssetLoader.waitForUploads(90)
local rig = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
rig.Parent = workspace
rig:PivotTo(CFrame.new(0, 20, 0))
task.wait(0.5)
-- The Cleric's kit once it is uploaded; the old Medic kit (still loaded until then) before.
local kitName = if AssetLoader.has("Kit_Cleric") then "Kit_Cleric" else "Kit_Medic"
check(AssetLoader.mountKit(rig, kitName) ~= nil, kitName .. " did not mount on the rig")

local folder = Instance.new("Folder")
folder.Parent = workspace
local UPPER, LOWER = 1.55, 1.45
local W, OVERLAP = ViewArms.ARM_WIDTH, ViewArms.OVERLAP
local segments = ViewArms.build(rig, folder, UPPER, LOWER, Color3.new(0.3, 0.4, 0.3))
for _, key in { "RUpper", "RLower", "RHand", "LUpper", "LLower", "LHand" } do
	check(segments[key] ~= nil, "no " .. key .. " segment")
end

-- A pose like the view model's: shoulder, elbow, wrist and palm, the hand straight on from the forearm.
local hand = ViewArms.length(segments.RHand)
local shoulder = Vector3.new(0, 10, 0)
local elbow = shoulder + Vector3.new(0.2, -0.6, -1.45).Unit * UPPER
local dir = Vector3.new(0.1, 0.3, -1.5).Unit
local wrist = elbow + dir * LOWER
local tip = wrist + dir * hand
ViewArms.place(segments.RUpper, shoulder, elbow, Vector3.xAxis)
ViewArms.place(segments.RLower, elbow, wrist, Vector3.xAxis)
ViewArms.place(segments.RHand, wrist, tip, Vector3.xAxis)
for _, entry in { { "RUpper", shoulder, elbow, UPPER }, { "RLower", elbow, wrist, LOWER } } do
	local key, top, bottom, length = entry[1], entry[2], entry[3], entry[4]
	local segment = segments[key]
	if segment then
		local cf = segment.Root.CFrame
		check(near(cf.Position, (top + bottom) / 2), key .. " is not centred between its joints")
		check(cf.UpVector:Dot((top - bottom).Unit) > 0.9999, key .. " does not run along its bone")
		check(math.abs(segment.Root.Size.Y - (length + 2 * OVERLAP)) < 1e-3, string.format("%s is %.3f long, not its bone plus the overlaps", key, segment.Root.Size.Y))
		check(math.abs(ViewArms.length(segment) - length) < 1e-3, key .. "'s bone length is off")
		check(math.abs(math.max(segment.Root.Size.X, segment.Root.Size.Z) - W) < 0.02, key .. " is not thinned to the arm width")
		check(#segment.Pieces >= 1, key .. " has no kit pieces (sleeve) on it")
		for _, piece in segment.Pieces do
			local d = (piece.Part.Position - cf.Position).Magnitude
			check(d < length, string.format("%s's kit piece %s sits %.2f studs off the arm", key, piece.Part.Name, d))
		end
		check(segment.Root.Anchored and not segment.Root.CanCollide and segment.Root:FindFirstChildWhichIsA("JointInstance", true) == nil, key .. " should be a loose, anchored copy")
		check(string.find(segment.Root.Name, "Arm") ~= nil, key .. " lost its avatar part name (the shirt needs it)")
		report[key] = string.format("%s, size %s, %d kit pieces", segment.Root.ClassName, tostring(segment.Root.Size), #segment.Pieces)
	end
end
local rhand = segments.RHand
if rhand then
	check(near(rhand.Root.CFrame.Position, (wrist + tip) / 2) and rhand.Root.CFrame.UpVector:Dot(-dir) > 0.9999, "the hand does not continue the forearm")
	check(hand > 0.05 and hand < 0.8, string.format("the hand's length %.2f is off", hand))
	check(math.abs(math.max(rhand.Root.Size.X, rhand.Root.Size.Z) - W) < 0.02, "the hand is not scaled to the arm width")
	report.hand = string.format("%s, size %s, length %.3f", rhand.Root.ClassName, tostring(rhand.Root.Size), hand)
end
check(rig:FindFirstChild("RightUpperArm") ~= nil and rig.RightUpperArm.Parent == rig, "building the arms disturbed the character")
ViewArms.clear(segments)
check(#folder:GetChildren() == 0, "clearing the arms left parts behind")

-- The shirt: a copy and an inert R15 Humanoid go beside the arm copies, and are replaced on a rebuild.
local shirt = Instance.new("Shirt")
shirt.ShirtTemplate = "rbxassetid://1"
shirt.Parent = rig
local holder = Instance.new("Model")
holder.Parent = workspace
ViewArms.dress(rig, holder)
ViewArms.dress(rig, holder)
local humanoids, shirts = 0, 0
for _, child in holder:GetChildren() do
	if child:IsA("Humanoid") then
		humanoids += 1
		check(child.RigType == Enum.HumanoidRigType.R15, "the arms' Humanoid is not R15")
	elseif child:IsA("Shirt") then
		shirts += 1
	end
end
check(humanoids == 1 and shirts == 1, string.format("dressing twice left %d humanoids and %d shirts (want 1 and 1)", humanoids, shirts))
shirt:Destroy()
ViewArms.dress(rig, holder)
check(#holder:GetChildren() == 0, "dressing without a shirt left the old shirt behind")
holder:Destroy()

-- Without a character: blocky stand-ins.
local stand = ViewArms.build(nil, folder, UPPER, LOWER, Color3.new(0.3, 0.4, 0.3))
local count = 0
for _, segment in stand do
	count += 1
	check(segment.Root:IsA("Part"), "a stand-in segment is not a plain part")
end
check(count == 6, "expected 6 stand-in segments, got " .. count)
ViewArms.clear(stand)
folder:Destroy()
rig:Destroy()

report.failures = failures
report.passed = #failures == 0
return report
