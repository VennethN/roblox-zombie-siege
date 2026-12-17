-- Starts every match-server system. Main calls this; tests call it too (with StartLoop = false) to get
-- the same set-up on a server where scripts don't run on their own.
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchLaunch = require(ReplicatedStorage.Shared.MatchLaunch)

local Systems = script.Parent
local AssetLoader = require(Systems.AssetLoader)
local BotService = require(Systems.BotService)
local CardService = require(Systems.CardService)
local CombatService = require(Systems.CombatService)
local CoreService = require(Systems.CoreService)
local DefenderService = require(Systems.DefenderService)
local Deployables = require(Systems.Deployables)
local DeployService = require(Systems.DeployService)
local GameLoop = require(Systems.GameLoop)
local GameState = require(Systems.GameState)
local MapBuilder = require(Systems.MapBuilder)
local PlayerService = require(Systems.PlayerService)
local Resupply = require(Systems.Resupply)
local StatsService = require(Systems.StatsService)
local ZombieService = require(Systems.ZombieService)

local Bootstrap = {}

local started: any = nil

-- Stage: build this stage (an id from Config.Stages, or "Random") without waiting for launch data.
-- StartLoop = false: set everything up but don't run the match (tests).
export type Options = { StartLoop: boolean?, Stage: string? }

-- How long a fresh match server waits for the squad's first player, whose join data says which stage
-- the host picked, before building a random stage.
local LAUNCH_WAIT = 20

-- The stage to build and the launch data it came from. Tests (StartLoop = false) and explicit stages
-- don't wait; the production path waits up to LAUNCH_WAIT seconds for the first player.
local function chooseStage(options: Options?): (string?, MatchLaunch.Launch?)
	if options and options.Stage then
		return options.Stage, nil
	end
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
			return launch.Stage, launch
		end
	end
	return nil, nil
end

function Bootstrap.start(options: Options?): any
	if started then
		return started
	end
	-- Players, zombies, bots and defenders pass through each other; all of them collide with the map.
	local groups = { "Characters", "Zombies", "Defenders" }
	for _, group in groups do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	for _, a in groups do
		for _, b in groups do
			PhysicsService:CollisionGroupSetCollidable(a, b, false)
		end
	end
	-- Barrier walls stop zombies only: heroes, bots and defenders walk through them.
	if not PhysicsService:IsCollisionGroupRegistered("Barriers") then
		PhysicsService:RegisterCollisionGroup("Barriers")
	end
	for _, group in { "Characters", "Defenders", "Barriers" } do
		PhysicsService:CollisionGroupSetCollidable("Barriers", group, false)
	end
	PhysicsService:CollisionGroupSetCollidable("Barriers", "Zombies", true)

	GameState.setPhase("Loading")
	local stage, launch = chooseStage(options)
	local ctx = {
		Map = MapBuilder.build(stage),
		Launch = launch,
		Assets = AssetLoader,
		Core = CoreService,
		Players = PlayerService,
		Combat = CombatService,
		Zombies = ZombieService,
		Defenders = DefenderService,
		Deployables = Deployables,
		Deploy = DeployService,
		Bots = BotService,
		Stats = StatsService,
		Cards = CardService,
		Loop = GameLoop,
	}
	started = ctx

	AssetLoader.init()
	CoreService.init(ctx)
	StatsService.init(ctx)
	CardService.init(ctx)
	CombatService.init(ctx)
	BotService.init(ctx)
	PlayerService.init(ctx)
	DeployService.init(ctx)
	ZombieService.init(ctx)
	DefenderService.init(ctx)
	Deployables.init(ctx)
	GameLoop.init(ctx)

	AssetLoader.waitForUploads(15)
	CoreService.placeModel()
	Resupply.build(ctx)
	DefenderService.buildTemplates()
	BotService.buildTemplates()
	ZombieService.buildTemplates()

	if not options or options.StartLoop ~= false then
		GameLoop.start()
	end
	return ctx
end

return Bootstrap
