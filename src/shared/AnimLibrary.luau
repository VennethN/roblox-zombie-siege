-- Resolves an animation name (docs/ASSET_CONTRACT.md) to either an uploaded Animation asset or the
-- keyframe data exported from Blender (Generated/AnimationData), and precomputes that data for playback.
local Config = require(script.Parent.Config.Game)
local AssetIds = require(script.Parent.Generated.AssetIds)
local Fallbacks = require(script.Parent.AnimFallbacks) :: { [string]: string }

local okData, AnimationData = pcall(function()
	return require(script.Parent.Generated:WaitForChild("AnimationData", 5) :: ModuleScript)
end)
if not okData then
	warn("[AnimLibrary] Generated/AnimationData is missing; fallback animations are off")
	AnimationData = {}
end

export type JointTrack = { Times: { number }, CFrames: { CFrame }, Easing: { string } }
export type Clip = {
	Name: string,
	Length: number,
	Looped: boolean,
	Priority: number,
	Joints: { [string]: JointTrack },
}

local PRIORITY = {
	Core = 0,
	Idle = 1,
	Movement = 2,
	Action = 3,
	Action2 = 4,
	Action3 = 5,
	Action4 = 6,
}

-- Roblox's own R15 animations (usable in any experience), for bot locomotion.
local BUILTIN: { [string]: number } = {
	Bot_Run = 507767714,
	Bot_Walk = 507777826,
	Bot_Idle = 507766388,
}

local AnimLibrary = {}
AnimLibrary.PriorityRank = PRIORITY

local animationCache: { [string]: Animation } = {}
local clipCache: { [string]: Clip } = {}

-- Names whose uploaded asset failed to load on this client (set by the client AnimationController).
local failed: { [string]: boolean } = {}

function AnimLibrary.getAssetId(name: string): number?
	if BUILTIN[name] then
		return BUILTIN[name]
	end
	local id = AssetIds.Animations and AssetIds.Animations[name]
	if typeof(id) == "number" and id > 0 then
		return id
	end
	return nil
end

-- Uploaded animations only play in experiences owned by the account that uploaded them.
function AnimLibrary.ownerMatches(): boolean
	if game.CreatorId == 0 then
		return true -- unpublished place in Studio: assume the Studio user is the uploader
	end
	local creatorType = if game.CreatorType == Enum.CreatorType.Group then "Group" else "User"
	return creatorType == AssetIds.CreatorType and game.CreatorId == AssetIds.CreatorId
end

function AnimLibrary.useUploaded(name: string): boolean
	if BUILTIN[name] then
		return true
	end
	if Config.ForceFallbackAnimations or failed[name] then
		return false
	end
	return AnimLibrary.getAssetId(name) ~= nil and AnimLibrary.ownerMatches()
end

function AnimLibrary.markFailed(name: string)
	failed[name] = true
end

-- The clip to play for `name`: itself when it can play here (an upload this experience may use, or
-- keyframes to fall back to), otherwise its stand-in from Shared/AnimFallbacks (the hero clips made in
-- Blender play existing ones until they are uploaded).
function AnimLibrary.resolve(name: string): string
	local current = name
	for _ = 1, 4 do
		if AnimLibrary.useUploaded(current) or AnimationData[current] ~= nil then
			return current
		end
		local nextName = Fallbacks[current]
		if typeof(nextName) ~= "string" then
			return current
		end
		current = nextName
	end
	return current
end

-- The stand-in table itself (tests, tools).
AnimLibrary.Fallbacks = Fallbacks

function AnimLibrary.getAnimation(name: string): Animation?
	local id = AnimLibrary.getAssetId(name)
	if not id then
		return nil
	end
	local cached = animationCache[name]
	if cached then
		return cached
	end
	local animation = Instance.new("Animation")
	animation.Name = name
	animation.AnimationId = "rbxassetid://" .. tostring(id)
	animationCache[name] = animation
	return animation
end

function AnimLibrary.allAnimations(): { Animation }
	local list = {}
	for name in AssetIds.Animations or {} do
		local animation = AnimLibrary.getAnimation(name)
		if animation then
			table.insert(list, animation)
		end
	end
	return list
end

function AnimLibrary.getClip(name: string): Clip?
	local cached = clipCache[name]
	if cached then
		return cached
	end
	local data = AnimationData[name]
	if not data then
		-- A hero clip without keyframes yet: its stand-in's.
		local stand = Fallbacks[name]
		if typeof(stand) == "string" and stand ~= name then
			local clip = AnimLibrary.getClip(stand)
			if clip then
				clipCache[name] = clip
			end
			return clip
		end
		return nil
	end
	local joints: { [string]: JointTrack } = {}
	local keyframes = table.clone(data.Keyframes)
	table.sort(keyframes, function(a, b)
		return a.Time < b.Time
	end)
	for _, keyframe in keyframes do
		for joint, p in keyframe.Poses do
			local track = joints[joint]
			if not track then
				track = { Times = {}, CFrames = {}, Easing = {} }
				joints[joint] = track
			end
			table.insert(track.Times, keyframe.Time)
			table.insert(track.CFrames, CFrame.new(p[1], p[2], p[3], p[4], p[5], p[6], p[7]))
			table.insert(track.Easing, keyframe.Easing or "Cubic")
		end
	end
	local clip: Clip = {
		Name = name,
		Length = data.Length,
		Looped = data.Looped,
		Priority = PRIORITY[data.Priority] or PRIORITY.Action,
		Joints = joints,
	}
	clipCache[name] = clip
	return clip
end

local function ease(style: string, a: number): number
	if style == "Linear" then
		return a
	elseif style == "Constant" then
		return 0
	end
	-- Cubic in-out, as Roblox EasingStyle.Cubic / EasingDirection.InOut.
	if a < 0.5 then
		return 4 * a * a * a
	end
	local f = -2 * a + 2
	return 1 - f * f * f / 2
end

-- Pose of one joint at time t (seconds, already wrapped for looping clips).
function AnimLibrary.sample(track: JointTrack, t: number): CFrame
	local times = track.Times
	local n = #times
	if n == 1 or t <= times[1] then
		return track.CFrames[1]
	end
	if t >= times[n] then
		return track.CFrames[n]
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if times[mid] <= t then
			lo = mid
		else
			hi = mid
		end
	end
	local span = times[hi] - times[lo]
	local a = if span > 0 then (t - times[lo]) / span else 1
	return track.CFrames[lo]:Lerp(track.CFrames[hi], ease(track.Easing[lo], a))
end

return AnimLibrary
