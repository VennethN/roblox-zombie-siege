-- The squad: players in the match and bots. Other systems ask it for living characters (targets for the
-- infected, members inside the beacon's light, who is downed).
local Players = game:GetService("Players")

local Squad = {}

local bots: { Model } = {}

function Squad.addBot(model: Model)
	if not table.find(bots, model) then
		table.insert(bots, model)
	end
end

function Squad.removeBot(model: Model)
	local i = table.find(bots, model)
	if i then
		table.remove(bots, i)
	end
end

function Squad.bots(): { Model }
	local out = {}
	for _, model in bots do
		if model.Parent then
			table.insert(out, model)
		end
	end
	return out
end

local function alive(model: Model?): boolean
	if not model or not model.Parent then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not model:GetAttribute("Dead")
end

-- Every living character of a player or bot (downed ones included).
function Squad.targets(): { Model }
	local out = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and alive(character) and character:GetAttribute("InRun") then
			table.insert(out, character)
		end
	end
	for _, model in Squad.bots() do
		if alive(model) then
			table.insert(out, model)
		end
	end
	return out
end

-- Living members who are not downed.
function Squad.standing(): { Model }
	local out = {}
	for _, model in Squad.targets() do
		if not model:GetAttribute("Downed") then
			table.insert(out, model)
		end
	end
	return out
end

function Squad.isDowned(model: Model): boolean
	return model:GetAttribute("Downed") == true
end

function Squad.isAlive(model: Model?): boolean
	return alive(model)
end

-- Players taking part in the run (characters or not).
function Squad.players(): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InRun") then
			table.insert(out, player)
		end
	end
	return out
end

-- Number of squad members (players in the run plus bots), for scaling.
function Squad.size(): number
	return math.max(1, #Squad.players() + #Squad.bots())
end

function Squad.root(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

return Squad
