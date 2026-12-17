-- Checks on a real Roblox server that the uploaded audio loads and is long enough for
-- every region the game plays. Run with tools/run_luau.py against the match place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:FindFirstChild("Shared")
local AssetIds = Shared and require(Shared.Generated.AssetIds) :: any
local AudioRegions = Shared and Shared.Generated:FindFirstChild("AudioRegions") and require(Shared.Generated.AudioRegions) :: any

local ids = AssetIds and AssetIds.Audio or {}
local lastRegionEnd: { [string]: number } = {}
if next(ids) == nil then
	error("this place has no uploaded audio ids (AssetIds.Audio is empty)")
end
if AudioRegions then
	for file, info in AudioRegions do
		local latest = 0
		for _, range in info.Regions do
			latest = math.max(latest, range[2])
		end
		lastRegionEnd[file] = latest
	end
end

local failures = {}
for file in lastRegionEnd do
	if not ids[file] then
		table.insert(failures, file .. " has regions but no uploaded id")
	end
end
for file, id in ids do
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. tostring(id)
	sound.Parent = SoundService
	local deadline = os.clock() + 20
	while not sound.IsLoaded and os.clock() < deadline do
		task.wait(0.2)
	end
	local length = sound.TimeLength
	print(string.format("%s %d loaded=%s length=%.2f needs=%.2f", file, id, tostring(sound.IsLoaded), length, lastRegionEnd[file] or 0))
	if not sound.IsLoaded then
		table.insert(failures, file .. " did not load")
	elseif length + 0.05 < (lastRegionEnd[file] or 0) then
		table.insert(failures, string.format("%s is %.2f s, shorter than its last region", file, length))
	end
	sound:Destroy()
end
if #failures > 0 then
	error("audio check failed: " .. table.concat(failures, "; "))
end
return "audio ok"
