-- Starts every match-server system. Main calls this; tests call it too (with StartLoop = false) to get
-- the same set-up on a server where scripts don't run on their own.
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Run = require(Shared.Config.Run)
local Difficulties = require(Shared.Config.Difficulties)
local MatchLaunch = require(Shared.MatchLaunch)
local Remotes = require(Shared.Remotes)

local Systems = script.Parent
local AbilityService = require(Systems.AbilityService)
local AssetLoader = require(Systems.AssetLoader)
local BeaconService = require(Systems.BeaconService)
local BotService = require(Systems.BotService)
local DataService = require(Systems.DataService)
local EvacService = require(Systems.EvacService)
local GameState = require(Systems.GameState)
local HealthService = require(Systems.HealthService)
local Inventory = require(Systems.Inventory)
local MapBuilder = require(Systems.MapBuilder)
local PerkService = require(Systems.PerkService)
local PlayerService = require(Systems.PlayerService)
local PlayerStats = require(Systems.PlayerStats)
local RunDirector = require(Systems.RunDirector)
local ScripService = require(Systems.ScripService)
local Squad = require(Systems.Squad)
local StoryService = require(Systems.StoryService)
local SupplyService = require(Systems.SupplyService)
local WeaponService = require(Systems.WeaponService)
local InfectedService = require(Systems.InfectedService)
local BossService = require(Systems.BossService)
local Enemies = require(Shared.Config.Enemies)
local Campaigns = require(Shared.Config.Campaigns)

local Bootstrap = {}

local started: any = nil

-- Campaign: build this campaign (an id or "Random") without waiting for launch data.
-- StartLoop = false: set everything up but don't run (tests).
export type Options = { StartLoop: boolean?, Campaign: string?, Difficulty: string? }

local LAUNCH_WAIT = 20

local function readLaunch(options: Options?): MatchLaunch.Launch?
	local wait = not options or options.StartLoop ~= false
	local deadline = os.clock() + (if wait then LAUNCH_WAIT else 0)
	while #Players:GetPlayers() == 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	for _, player in Players:GetPlayers() do
		local ok, joinData = pcall(function()
			return player:GetJoinData()
		end)
		local launch = if ok and typeof(joinData) == "table" then MatchLaunch.decode(joinData.TeleportData) else nil
		if launch then
			return launch
		end
	end
	return nil
end

local function collisionGroups()
	local groups = { "Characters", "Infected", "Barriers", "Deployables" }
	for _, group in groups do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	-- Squad and infected pass through each other and themselves (no shoving or flinging; the infected
	-- spread out by separation steering in InfectedService); the map stops everyone.
	for _, a in { "Characters", "Infected" } do
		for _, b in { "Characters", "Infected" } do
			PhysicsService:CollisionGroupSetCollidable(a, b, false)
		end
	end
	-- Sandbag walls stop only the infected.
	PhysicsService:CollisionGroupSetCollidable("Barriers", "Characters", false)
	PhysicsService:CollisionGroupSetCollidable("Barriers", "Infected", true)
	for _, group in groups do
		PhysicsService:CollisionGroupSetCollidable("Deployables", group, false)
	end
end

-- Waits for the squad (everyone in the launch data, or a ready player when started directly).
local function waitForSquad(launch: MatchLaunch.Launch?)
	GameState.setPhase("Waiting", Config.WaitingTimeout)
	local deadline = os.clock() + Config.WaitingTimeout
	local ready: { [Player]: boolean } = {}
	local connection = Remotes.get("Ready").OnServerEvent:Connect(function(player, value)
		ready[player] = value == true
	end)
	while true do
		local present = #Players:GetPlayers()
		if launch then
			local all = true
			for _, userId in launch.Members do
				if not Players:GetPlayerByUserId(userId) then
					all = false
				end
			end
			if (all and present > 0) or (os.clock() >= deadline and present > 0) then
				break
			end
		else
			local anyReady = false
			for player, value in ready do
				if value and player.Parent then
					anyReady = true
				end
			end
			GameState.set("WaitingHost", true)
			if anyReady then
				break
			end
		end
		task.wait(0.25)
	end
	connection:Disconnect()
	GameState.set("WaitingHost", false)
end

function Bootstrap.start(options: Options?): any
	if started then
		return started
	end
	collisionGroups()
	GameState.setPhase("Loading")
	local launch = if options and options.Campaign then nil else readLaunch(options)
	local campaign = (options and options.Campaign) or (launch and launch.Campaign) or "Random"
	-- The map. If the chosen campaign's map fails to build, say why on everyone's screen (GameState
	-- MatchNotice) and build another campaign rather than leave the squad in the void.
	local map
	local built, buildError = pcall(function()
		map = MapBuilder.build(campaign)
	end)
	if not built or not map then
		local message = "Building the map failed: " .. tostring(buildError)
		warn("[Match] " .. message)
		GameState.set("MatchNotice", string.sub(message, 1, 300))
		for _, other in Campaigns.Order do
			if other ~= campaign then
				local ok = pcall(function()
					map = MapBuilder.build(other)
				end)
				if ok and map then
					break
				end
			end
		end
		assert(map, "no campaign map could be built")
	end
	local ctx = {
		Map = map,
		Launch = launch,
		Squad = Squad,
		Stats = PlayerStats,
		Health = HealthService,
		Inventory = Inventory,
		Weapons = WeaponService,
		Abilities = AbilityService,
		Infected = InfectedService,
		Boss = BossService,
		Enemies = Enemies,
		Scrip = ScripService,
		Perks = PerkService,
		Beacons = BeaconService,
		Supply = SupplyService,
		Story = StoryService,
		Evac = EvacService,
		Run = RunDirector,
		RunConfig = Run,
		Players = PlayerService,
		Bots = BotService,
		Data = DataService,
		Assets = AssetLoader,
		Fx = function(kind: string, data: { [string]: any })
			GameState.fx(kind, data)
		end,
	}
	started = ctx

	AssetLoader.init()
	DataService.init()
	Inventory.init(ctx)
	HealthService.init(ctx)
	WeaponService.init(ctx)
	AbilityService.init(ctx)
	InfectedService.init(ctx)
	BossService.init(ctx)
	ScripService.init(ctx)
	PerkService.init(ctx)
	BeaconService.init(ctx)
	SupplyService.init(ctx)
	StoryService.init(ctx)
	EvacService.init(ctx)
	PlayerService.init(ctx)
	BotService.init(ctx)
	RunDirector.init(ctx)

	AssetLoader.waitForUploads(15)
	BeaconService.setup(map)
	StoryService.load(map.CampaignId)
	local difficulty = (options and options.Difficulty) or (launch and launch.Difficulty) or Difficulties.Default
	RunDirector.configure(map.CampaignId, difficulty, if launch then launch.Modifiers else {})
	GameState.set("CampaignName", map.DisplayName)

	if launch then
		for _, userId in launch.Members do
			local classId = launch.Classes[tostring(userId)]
			local player = Players:GetPlayerByUserId(userId)
			if player and classId then
				PlayerService.setClass(player, classId)
			end
		end
		Players.PlayerAdded:Connect(function(player)
			local classId = launch.Classes[tostring(player.UserId)]
			if classId then
				PlayerService.setClass(player, classId)
			end
		end)
	end

	if not options or options.StartLoop ~= false then
		task.spawn(function()
			waitForSquad(launch)
			local humans = 0
			for _, player in Players:GetPlayers() do
				player:SetAttribute("InRun", true)
				humans += 1
			end
			BotService.setDesired(MatchLaunch.botCount(if launch then launch.FillBots else (GameState.get("FillBots") ~= false), humans))
			RunDirector.start(map)
		end)
		-- Late joiners join the run (spawning at the next act) and take a bot's slot; a leaver's slot
		-- goes to a bot if the squad fills with bots.
		local fillBots = if launch then launch.FillBots else true
		Players.PlayerAdded:Connect(function(player)
			if RunDirector.inProgress() then
				player:SetAttribute("InRun", true)
				if #Squad.bots() > 0 then
					BotService.removeOne()
				end
			end
		end)
		Players.PlayerRemoving:Connect(function(player)
			local character = player.Character
			if RunDirector.inProgress() and fillBots and character then
				local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					BotService.replacePlayer(root.Position)
				end
			end
		end)
	end
	return ctx
end

return Bootstrap
