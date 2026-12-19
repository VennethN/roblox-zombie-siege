--!strict
-- Goals (docs/CONTRACT.md, "Core APIs": Goals; the list is Config.Goals). A goal is done when its stat
-- counter reaches its Need: it is marked in the profile, its coin reward is paid once and a toast says so.
-- Checked whenever a stat changes (Progression.Bumped) and when a profile loads (to catch up on goals added
-- since the last visit). Nothing here for other systems to call: they count stats with Progression.bump.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GoalsConfig = require(Shared.Config.Goals)
local Types = require(Shared.Types)
local Util = require(Shared.Util)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)
local Wallet = require(script.Parent.Wallet)
local Progression = require(script.Parent.Progression)

local Goals = {}

local function complete(player: Player, profile: Types.Profile, goal: GoalsConfig.Goal)
	profile.Goals[goal.Id] = true
	Data.changed(player)
	Wallet.add(player, goal.Reward, "Goal", true)
	Notify.toast(player, string.format("🎯 Goal done: %s · +%s 🪙", goal.Text, Util.commas(goal.Reward)), "good")
end

-- Completes every unfinished goal on `stat` (or on any stat when nil) whose target the player has reached.
local function check(player: Player, stat: string?)
	local profile = Data.get(player)
	if not profile then
		return
	end
	for _, goal in GoalsConfig.List do
		if (stat == nil or goal.Stat == stat) and not profile.Goals[goal.Id] and (profile.Stats[goal.Stat] or 0) >= goal.Need then
			complete(player, profile, goal)
		end
	end
end

function Goals.init(_ctx: any)
	Progression.Bumped:Connect(function(player: Player, stat: string)
		check(player, stat)
	end)
	Data.Loaded:Connect(function(player: Player)
		check(player, nil)
	end)
end

return Goals
