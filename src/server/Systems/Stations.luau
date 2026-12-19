-- Working at a station (docs/CONTRACT.md, "Stations"). The owner of a diner steps up to a station with its
-- prompt or the station tabs (the "Station" remote): the server stands their character at the station's
-- Stand, holds it still (WalkSpeed 0) and sets the player's "Station" attribute, which the client's StationUI
-- turns into the close-up camera. Leaving puts them back on the kitchen floor. Station systems check
-- Stations.isAt before accepting an action.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local StationsConfig = require(Shared.Config.Stations)
local Handles = require(ServerScriptService.Server.World.Handles)
local Notify = require(script.Parent.Notify)
local Plots = require(script.Parent.Plots)

local Stations = {}

Stations.Entered = Signal.new() -- (player: Player, station: string)
Stations.Left = Signal.new() -- (player: Player, station: string)

type Held = { Walk: number, Jump: number, UseJumpPower: boolean, JumpPower: number }

local at: { [Player]: string } = {}
local held: { [Player]: Held } = {}
local lastRequest: { [Player]: number } = {}

local VALID: { [string]: boolean } = {}
for _, id in StationsConfig.Order do
	VALID[id] = true
end

local function humanoidOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
		return humanoid, root
	end
	return nil, nil
end

-- Moves a character so its feet stand at `feet` (a floor CFrame, facing the way it should look).
local function standAt(player: Player, feet: CFrame)
	local humanoid, root = humanoidOf(player)
	if not humanoid or not root then
		return
	end
	local lift = humanoid.HipHeight + root.Size.Y / 2
	local character = player.Character :: Model
	character:PivotTo(feet + Vector3.new(0, lift, 0))
	root.AssemblyLinearVelocity = Vector3.zero
end

local function holdStill(player: Player)
	local humanoid = humanoidOf(player)
	if not humanoid or held[player] then
		return
	end
	held[player] = { Walk = humanoid.WalkSpeed, Jump = humanoid.JumpHeight, UseJumpPower = humanoid.UseJumpPower, JumpPower = humanoid.JumpPower }
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
end

local function release(player: Player)
	local saved = held[player]
	held[player] = nil
	local humanoid = humanoidOf(player)
	if humanoid and saved then
		humanoid.WalkSpeed = saved.Walk
		humanoid.JumpHeight = saved.Jump
		humanoid.JumpPower = saved.JumpPower
	end
end

-- The station the player is working at, if any.
function Stations.at(player: Player): string?
	return at[player]
end

-- Whether the player is working at `station`.
function Stations.isAt(player: Player, station: string): boolean
	return at[player] == station
end

-- The player's diner if they are working at `station` (nil otherwise): the check every station action makes.
function Stations.diner(player: Player, station: string): Handles.DinerHandles?
	if at[player] ~= station then
		return nil
	end
	return Plots.of(player)
end

-- Puts the player to work at `station` in their own diner. Returns false (and says why) if they can't.
function Stations.enter(player: Player, station: string): boolean
	if not VALID[station] then
		return false
	end
	local diner = Plots.of(player)
	if not diner then
		Notify.toast(player, "You don't have a diner on this street yet.", "bad")
		return false
	end
	local handles = (diner.Stations :: any)[station]
	if not handles then
		return false
	end
	local previous = at[player]
	if previous == station then
		return true
	end
	at[player] = station
	standAt(player, handles.Stand)
	holdStill(player)
	player:SetAttribute("Station", station)
	if previous then
		Stations.Left:Fire(player, previous)
	end
	Stations.Entered:Fire(player, station)
	return true
end

-- Stops working: frees the character on the kitchen floor.
function Stations.exit(player: Player)
	local previous = at[player]
	if not previous then
		return
	end
	at[player] = nil
	player:SetAttribute("Station", nil)
	release(player)
	local diner = Plots.of(player)
	if diner then
		standAt(player, diner.Home)
	end
	Stations.Left:Fire(player, previous)
end

local function promptFor(diner: Handles.DinerHandles, station: string)
	local handles = (diner.Stations :: any)[station]
	local model: Model? = handles and handles.Model
	local part = model and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true))
	if not part then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "StationPrompt"
	prompt.ActionText = "Work: " .. (StationsConfig.Names[station] or station)
	prompt.ObjectText = StationsConfig.Emoji[station] or ""
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt:SetAttribute("Station", station)
	prompt:SetAttribute("Diner", diner.Index)
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		local mine = Plots.of(player)
		if not mine or mine.Index ~= diner.Index then
			local owner = Plots.ownerOf(diner.Index)
			Notify.toast(player, if owner then "This is " .. owner.DisplayName .. "'s kitchen." else "This diner has no owner yet.", "info")
			return
		end
		Stations.enter(player, station)
	end)
end

function Stations.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	local world = ctx.World
	if world then
		for _, diner in world.Diners do
			for _, station in StationsConfig.Order do
				promptFor(diner, station)
			end
		end
	end
end

function Stations.start()
	Remotes.get("Station").OnServerEvent:Connect(function(player, action, data)
		local now = os.clock()
		if now - (lastRequest[player] or 0) < 0.15 then
			return
		end
		lastRequest[player] = now
		if action == "Enter" and typeof(data) == "table" and typeof(data.Station) == "string" then
			Stations.enter(player, data.Station)
		elseif action == "Exit" then
			Stations.exit(player)
		end
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			-- A new character starts free.
			if at[player] then
				local previous = at[player] :: string
				at[player] = nil
				held[player] = nil
				player:SetAttribute("Station", nil)
				Stations.Left:Fire(player, previous)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local previous = at[player]
		at[player] = nil
		held[player] = nil
		lastRequest[player] = nil
		if previous then
			Stations.Left:Fire(player, previous)
		end
	end)
end

return Stations
