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
check(AssetLoader.mountKit(rig, "Kit_Medic") ~= nil, "the Medic kit did not mount on the rig")

local folder = Instance.new("Folder")
folder.Parent = workspace
local UPPER, LOWER = 1.6, 1.55
local segments = ViewArms.build(rig, folder, UPPER, LOWER, Color3.new(0.3, 0.4, 0.3))
for _, key in { "RUpper", "RLower", "RHand", "LUpper", "LLower", "LHand" } do
	check(segments[key] ~= nil, "no " .. key .. " segment")
end

-- A pose: shoulder, elbow, wrist and grip in a line-ish arm reaching forward.
local shoulder = Vector3.new(0, 10, 0)
local elbow = shoulder + Vector3.new(0.2, -0.6, -1.45)
local wrist = elbow + (Vector3.new(0.1, 0.3, -1.5)).Unit * LOWER
local hand = ViewArms.length(segments.RHand)
local grip = wrist + Vector3.new(0, 0, -1) * hand
ViewArms.place(segments.RUpper, shoulder, elbow, Vector3.xAxis)
ViewArms.place(segments.RLower, elbow, wrist, Vector3.xAxis)
ViewArms.place(segments.RHand, wrist, grip, Vector3.xAxis)
for _, entry in { { "RUpper", shoulder, elbow, UPPER }, { "RLower", elbow, wrist, LOWER } } do
	local key, top, bottom, length = entry[1], entry[2], entry[3], entry[4]
	local segment = segments[key]
	if segment then
		local cf = segment.Root.CFrame
		check(near(cf * segment.Top, top), key .. "'s top joint is not on its point")
		check(near(cf * segment.Bottom, bottom, 0.02 + math.abs((bottom - top).Magnitude - length)), key .. "'s bottom joint is not on its point")
		check(math.abs((segment.Top - segment.Bottom).Magnitude - length) < 1e-3, key .. " is not stretched to its bone length")
		check(math.abs(segment.Root.Size.X - ViewArms.ARM_WIDTH) < 0.06, key .. " is not thinned to the arm width")
		check(#segment.Pieces >= 1, key .. " has no kit pieces (sleeve) on it")
		for _, piece in segment.Pieces do
			local d = (piece.Part.Position - cf.Position).Magnitude
			check(d < length, string.format("%s's kit piece %s sits %.2f studs off the arm", key, piece.Part.Name, d))
		end
		check(segment.Root.Anchored and not segment.Root.CanCollide and segment.Root:FindFirstChildWhichIsA("JointInstance", true) == nil, key .. " should be a loose, anchored copy")
		report[key] = string.format("%s, size %s, %d kit pieces", segment.Root.ClassName, tostring(segment.Root.Size), #segment.Pieces)
	end
end
local rhand = segments.RHand
if rhand then
	check(near(rhand.Root.CFrame * rhand.Top, wrist) and near(rhand.Root.CFrame * rhand.Bottom, grip, 0.01), "the hand is not between the wrist and the grip")
	check(hand > 0.05 and hand < 0.4, string.format("the hand's length %.2f is off", hand))
	report.hand = string.format("%s, size %s, length %.3f", rhand.Root.ClassName, tostring(rhand.Root.Size), hand)
end
check(rig:FindFirstChild("RightUpperArm") ~= nil and rig.RightUpperArm.Parent == rig, "building the arms disturbed the character")
ViewArms.clear(segments)
check(#folder:GetChildren() == 0, "clearing the arms left parts behind")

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
