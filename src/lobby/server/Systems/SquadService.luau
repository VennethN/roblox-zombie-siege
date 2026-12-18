-- Squads: stand on a squad pad to join (up to Config.Game.MaxPlayers). The first player in is the host
-- and picks the campaign, difficulty and modifiers, decides whether empty slots are filled with bots, and
-- can start early. A countdown starts with the first player (shorter when the squad is full); at zero the squad is
-- teleported to a fresh reserved match server with MatchLaunch teleport data.
--
-- Quick Deploy puts a player into the first squad that has players and room, or else an empty one (as
-- its host, with their preferred campaign and difficulty); a host alone with bots on starts at once.
--
-- Replicated state, for the client UI:
--   ReplicatedStorage.Squads.Squad<N> attributes: Name, Members ("userId,userId"), Host (userId or 0),
--     FillBots, Campaign, Difficulty, Modifiers ("A,B"), CountdownEndsAt (server time, 0 = not counting),
--     Status, MaxPlayers
--   Player attributes: "Squad" (the squad id the player is in, 0 = none), "PreferredCampaign" and
--     "PreferredDifficulty" (what they picked before joining a squad)
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Difficulties = require(Shared.Config.Difficulties)
local Classes = require(Shared.Config.Classes)
local Campaigns = require(Shared.Config.Campaigns)
local MatchLaunch = require(Shared.MatchLaunch)
local Places = require(Shared.Config.Places)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)

local SquadService = {}

local COUNTDOWN = 20
local FULL_COUNTDOWN = 5
local TICK = 0.25
local LAUNCH_TIMEOUT = 30

-- Pad ring: dim lamp-white when open, warm amber while counting down, signal red when launching.
local GLOW_IDLE = Color3.fromRGB(215, 205, 180)
local GLOW_COUNTING = Color3.fromRGB(240, 175, 70)
local GLOW_LAUNCHING = Color3.fromRGB(225, 90, 55)

type Squad = {
	Id: number,
	Pad: any,
	Folder: Folder,
	Members: { Player },
	Host: Player?,
	FillBots: boolean,
	Campaign: string,
	Difficulty: string,
	Modifiers: { string },
	CountdownEnds: number,
	Paused: boolean,
	Launching: boolean,
	LaunchToken: number,
}

local squads: { Squad } = {}
local squadOf: { [Player]: Squad } = {}
local fullNotified: { [Player]: boolean } = {}
local lastAction: { [Player]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	Remotes.get("Notify"):FireClient(player, text, color, duration)
end

local function notifySquad(squad: Squad, text: string, color: Color3?, duration: number?)
	for _, member in squad.Members do
		notify(member, text, color, duration)
	end
end

local function classOf(player: Player): string
	return Classes.resolve(player:GetAttribute("Class")) or Classes.Order[1]
end

local function isDifficulty(value: any): boolean
	return typeof(value) == "string" and table.find(Difficulties.Order, value) ~= nil
end

local function preferredCampaign(player: Player): string
	local value = player:GetAttribute("PreferredCampaign")
	return if Campaigns.isChoice(value) then value else Campaigns.Default
end

local function preferredDifficulty(player: Player): string
	local value = player:GetAttribute("PreferredDifficulty")
	return if isDifficulty(value) then value else Difficulties.Default
end

local function status(squad: Squad): string
	if squad.Launching then
		return "Deploying"
	elseif #squad.Members == 0 then
		return "Open"
	elseif squad.Paused then
		return "WaitingForHost"
	elseif squad.CountdownEnds > 0 then
		return "Counting"
	end
	return "Open"
end

local function refresh(squad: Squad)
	local ids = {}
	for _, member in squad.Members do
		table.insert(ids, tostring(member.UserId))
	end
	local folder = squad.Folder
	folder:SetAttribute("Members", table.concat(ids, ","))
	folder:SetAttribute("Host", if squad.Host then squad.Host.UserId else 0)
	folder:SetAttribute("FillBots", squad.FillBots)
	folder:SetAttribute("Campaign", squad.Campaign)
	folder:SetAttribute("Difficulty", squad.Difficulty)
	folder:SetAttribute("Modifiers", table.concat(squad.Modifiers, ","))
	folder:SetAttribute("CountdownEndsAt", squad.CountdownEnds)
	folder:SetAttribute("Status", status(squad))

	local pad = squad.Pad
	local count = #squad.Members
	local bots = if squad.FillBots then "Bots ON" else "Bots OFF"
	local state = status(squad)
	if state == "Open" then
		pad.Sub.Text = string.format("Step on to join · %d/%d", count, Config.MaxPlayers)
	elseif state == "Deploying" then
		pad.Sub.Text = "Setting out…"
	elseif state == "WaitingForHost" then
		pad.Sub.Text = string.format("%d/%d · %s · waiting for host", count, Config.MaxPlayers, bots)
	else
		pad.Sub.Text = string.format("%d/%d · %s · %s", count, Config.MaxPlayers, bots, Util.formatTime(squad.CountdownEnds - now()))
	end
	pad.Ring.Color = if state == "Deploying" then GLOW_LAUNCHING elseif state == "Counting" then GLOW_COUNTING else GLOW_IDLE
	if pad.Info then
		local difficulty = Difficulties.get(squad.Difficulty)
		pad.Info.Text = if count == 0
			then "Host picks the campaign and difficulty"
			else string.format("%s · %s", string.upper(Campaigns.displayName(squad.Campaign)), string.upper(difficulty.DisplayName))
		pad.Info.TextColor3 = if count == 0 then Color3.fromRGB(170, 180, 190) else difficulty.Color
	end
end

local function resetSquad(squad: Squad)
	squad.CountdownEnds = 0
	squad.Paused = false
	squad.Launching = false
	squad.LaunchToken += 1
	squad.Host = nil
	squad.FillBots = true
	squad.Campaign = Campaigns.Default
	squad.Difficulty = Difficulties.Default
	squad.Modifiers = {}
end

local function moveOffPad(player: Player, squad: Squad)
	local character = player.Character
	if character and Util.isAlive(character) then
		character:PivotTo(CFrame.new(squad.Pad.Exit) * CFrame.Angles(0, math.rad(180), 0))
	end
end

local function leave(player: Player, moveOff: boolean)
	local squad = squadOf[player]
	if not squad then
		return
	end
	squadOf[player] = nil
	player:SetAttribute("Squad", 0)
	local index = table.find(squad.Members, player)
	if index then
		table.remove(squad.Members, index)
	end
	if squad.Host == player then
		squad.Host = squad.Members[1]
		if squad.Host then
			notify(squad.Host, "You're the squad host now.", GLOW_IDLE, 3)
		end
	end
	if #squad.Members == 0 then
		resetSquad(squad)
	end
	if moveOff then
		moveOffPad(player, squad)
	end
	refresh(squad)
end

local function join(player: Player, squad: Squad)
	if squad.Launching or #squad.Members >= Config.MaxPlayers then
		return
	end
	table.insert(squad.Members, player)
	squadOf[player] = squad
	player:SetAttribute("Squad", squad.Id)
	if not squad.Host then
		squad.Host = player
		squad.FillBots = true
		squad.Campaign = preferredCampaign(player)
		squad.Difficulty = preferredDifficulty(player)
		squad.Modifiers = {}
	end
	if not squad.Paused then
		if squad.CountdownEnds == 0 then
			squad.CountdownEnds = now() + COUNTDOWN
		end
		if #squad.Members >= Config.MaxPlayers then
			squad.CountdownEnds = math.min(squad.CountdownEnds, now() + FULL_COUNTDOWN)
		end
	end
	local hostText = if squad.Host == player then " You're the host: pick the campaign, difficulty, modifiers and bots, or start now." else ""
	notify(player, "Joined " .. squad.Pad.Name .. "." .. hostText, GLOW_COUNTING, 3)
	refresh(squad)
end

local beforeTeleport: (({ Player }) -> ())? = nil

local function launch(squad: Squad)
	if squad.Launching or #squad.Members == 0 then
		return
	end
	if Places.MatchPlaceId == 0 or RunService:IsStudio() then
		squad.CountdownEnds = 0
		squad.Paused = true
		notifySquad(
			squad,
			"Teleports only work in the published experience. Set MatchPlaceId in src/shared/Config/Places.luau (tools/publish_places.py does this).",
			GLOW_LAUNCHING,
			6
		)
		refresh(squad)
		return
	end

	local members: { Player } = {}
	local userIds: { number } = {}
	local classes: { [string]: string } = {}
	for _, member in squad.Members do
		if member.Parent == Players then
			table.insert(members, member)
			table.insert(userIds, member.UserId)
			classes[tostring(member.UserId)] = classOf(member)
		end
	end
	if #members == 0 then
		return
	end
	local host = squad.Host or members[1]
	squad.Launching = true
	squad.LaunchToken += 1
	local token = squad.LaunchToken
	refresh(squad)
	notifySquad(squad, "Heading out into the dark…", GLOW_COUNTING, 4)

	local launchData = MatchLaunch.encode({
		SquadId = HttpService:GenerateGUID(false),
		HostUserId = host.UserId,
		Members = userIds,
		Classes = classes,
		FillBots = squad.FillBots,
		Campaign = squad.Campaign,
		Difficulty = squad.Difficulty,
		Modifiers = squad.Modifiers,
	})

	task.spawn(function()
		if beforeTeleport then
			pcall(beforeTeleport, members)
		end
		local ok, err = false, nil
		for attempt = 1, 3 do
			local options = Instance.new("TeleportOptions")
			options.ShouldReserveServer = true
			options:SetTeleportData(launchData)
			local present = {}
			for _, member in members do
				if member.Parent == Players then
					table.insert(present, member)
				end
			end
			if #present == 0 then
				return
			end
			ok, err = pcall(function()
				return TeleportService:TeleportAsync(Places.MatchPlaceId, present, options)
			end)
			if ok or squad.LaunchToken ~= token then
				break
			end
			warn(string.format("[Squads] Teleport attempt %d for %s failed: %s", attempt, squad.Pad.Name, tostring(err)))
			task.wait(2 ^ attempt)
		end
		if squad.LaunchToken ~= token then
			return
		end
		if not ok then
			squad.Launching = false
			squad.Paused = false
			squad.CountdownEnds = now() + COUNTDOWN
			notifySquad(squad, "Couldn't start the match. Trying again in " .. COUNTDOWN .. " s.", Color3.fromRGB(255, 120, 100), 4)
			refresh(squad)
			return
		end
		-- Teleported players leave this server shortly. Anyone still here after the timeout stays in the lobby.
		task.delay(LAUNCH_TIMEOUT, function()
			if squad.LaunchToken ~= token then
				return
			end
			for _, member in table.clone(squad.Members) do
				leave(member, true)
				notify(member, "The teleport didn't go through. Join a squad to try again.", Color3.fromRGB(255, 120, 100), 4)
			end
			resetSquad(squad)
			refresh(squad)
		end)
	end)
end

-- Which squad pad a player is standing on, if any.
local function padUnder(player: Player): Squad?
	local root = Util.getRoot(player.Character)
	if not root or not Util.isAlive(player.Character) then
		return nil
	end
	for _, squad in squads do
		local pad = squad.Pad
		local offset = root.Position - pad.Position
		if Vector3.new(offset.X, 0, offset.Z).Magnitude <= pad.Radius and offset.Y > -1 and offset.Y < 10 then
			return squad
		end
	end
	return nil
end

local function tick()
	for _, player in Players:GetPlayers() do
		local current = squadOf[player]
		local standing = padUnder(player)
		if current and not current.Launching and standing ~= current then
			leave(player, false)
			current = nil
		end
		if not current and standing then
			if standing.Launching then
				continue
			elseif #standing.Members >= Config.MaxPlayers then
				if not fullNotified[player] then
					fullNotified[player] = true
					notify(player, standing.Pad.Name .. " is full. Try another pad.", GLOW_LAUNCHING, 2.5)
				end
			else
				join(player, standing)
			end
		elseif not standing then
			fullNotified[player] = nil
		end
	end
	for _, squad in squads do
		if not squad.Launching and #squad.Members > 0 and squad.CountdownEnds > 0 and now() >= squad.CountdownEnds then
			launch(squad)
		end
		refresh(squad)
	end
end

-- The first squad with players and room, else the first empty one.
local function openSquad(): Squad?
	for _, squad in squads do
		if not squad.Launching and #squad.Members > 0 and #squad.Members < Config.MaxPlayers then
			return squad
		end
	end
	for _, squad in squads do
		if not squad.Launching and #squad.Members == 0 then
			return squad
		end
	end
	return nil
end

local function quickDeploy(player: Player)
	local current = squadOf[player]
	if current then
		if current.Launching then
			return
		elseif current.Host == player then
			current.Paused = false
			launch(current)
		else
			notify(player, "You're in a squad: it sets out when the countdown ends.", GLOW_IDLE, 2.5)
		end
		return
	end
	local character = player.Character
	if not (character and Util.isAlive(character)) then
		return
	end
	local squad = openSquad()
	if not squad then
		notify(player, "Every squad is setting out. Try again in a moment.", GLOW_LAUNCHING, 3)
		return
	end
	-- Stand them on the pad, so the stand-on-a-pad membership keeps them in.
	local angle = math.random() * math.pi * 2
	local spot = squad.Pad.Position + Vector3.new(math.cos(angle) * 3, 3, math.sin(angle) * 3)
	character:PivotTo(CFrame.new(spot) * CFrame.Angles(0, math.rad(180), 0))
	join(player, squad)
	if #squad.Members == 1 and squad.Host == player and squad.FillBots then
		launch(squad)
	end
end

-- Campaign and difficulty: the host sets the squad's; a player outside a squad sets their preference,
-- which a squad they start takes on.
local function setChoice(player: Player, squad: Squad?, key: string, value: any)
	if key == "Campaign" and not Campaigns.isChoice(value) then
		return
	elseif key == "Difficulty" and not isDifficulty(value) then
		return
	end
	player:SetAttribute("Preferred" .. key, value)
	if squad and squad.Host == player and not squad.Launching then
		if key == "Campaign" then
			squad.Campaign = value
		else
			squad.Difficulty = value
		end
		refresh(squad)
	end
end

local function onAction(player: Player, action: any, value: any)
	local t = os.clock()
	if t - (lastAction[player] or 0) < 0.2 then
		return
	end
	lastAction[player] = t
	if typeof(action) ~= "string" then
		return
	end
	local squad = squadOf[player]
	if action == "QuickDeploy" then
		quickDeploy(player)
		return
	elseif action == "SetCampaign" then
		setChoice(player, squad, "Campaign", value)
		return
	elseif action == "SetDifficulty" then
		setChoice(player, squad, "Difficulty", value)
		return
	end
	if not squad then
		return
	end
	if action == "Leave" then
		if not squad.Launching then
			leave(player, true)
		end
		return
	end
	if squad.Host ~= player or squad.Launching then
		return
	end
	if action == "ToggleBots" then
		squad.FillBots = if typeof(value) == "boolean" then value else not squad.FillBots
		notifySquad(squad, if squad.FillBots then "Empty slots will be filled with bots." else "Empty slots stay empty.", GLOW_IDLE, 2.5)
		refresh(squad)
	elseif action == "ToggleModifier" then
		if typeof(value) == "string" and Difficulties.Modifiers[value] and table.find(Difficulties.Modifiers.Order, value) then
			local index = table.find(squad.Modifiers, value)
			if index then
				table.remove(squad.Modifiers, index)
			else
				table.insert(squad.Modifiers, value)
			end
			refresh(squad)
		end
	elseif action == "Start" then
		squad.Paused = false
		launch(squad)
	end
end

-- Called (and waited for, up to a few seconds) just before a squad is teleported: the lobby saves their
-- progress there.
function SquadService.setBeforeTeleport(callback: ({ Player }) -> ())
	beforeTeleport = callback
end

function SquadService.init(map: any)
	local folder = Instance.new("Folder")
	folder.Name = "Squads"
	for _, pad in map.Pads do
		local squadFolder = Instance.new("Folder")
		squadFolder.Name = "Squad" .. pad.Id
		squadFolder:SetAttribute("Name", pad.Name)
		squadFolder:SetAttribute("MaxPlayers", Config.MaxPlayers)
		squadFolder.Parent = folder
		local squad: Squad = {
			Id = pad.Id,
			Pad = pad,
			Folder = squadFolder,
			Members = {},
			Host = nil,
			FillBots = true,
			Campaign = Campaigns.Default,
			Difficulty = Difficulties.Default,
			Modifiers = {},
			CountdownEnds = 0,
			Paused = false,
			Launching = false,
			LaunchToken = 0,
		}
		table.insert(squads, squad)
		refresh(squad)
	end
	folder.Parent = ReplicatedStorage

	local function onPlayerAdded(player: Player)
		player:SetAttribute("Squad", 0)
		player:SetAttribute("PreferredCampaign", Campaigns.Default)
		player:SetAttribute("PreferredDifficulty", Difficulties.Default)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		leave(player, false)
		fullNotified[player] = nil
		lastAction[player] = nil
	end)

	Remotes.get("SquadAction").OnServerEvent:Connect(onAction)

	TeleportService.TeleportInitFailed:Connect(function(player, _result, message)
		local squad = squadOf[player]
		notify(player, "Teleport failed: " .. tostring(message), Color3.fromRGB(255, 120, 100), 4)
		if squad then
			leave(player, true)
			if #squad.Members == 0 then
				resetSquad(squad)
				refresh(squad)
			end
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= TICK then
			accumulator = 0
			tick()
		end
	end)
end

return SquadService
