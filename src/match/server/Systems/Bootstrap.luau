-- Starts every match-server system. Main calls this; tests call it too (with StartLoop = false) to get
-- the same set-up on a server where scripts don't run on their own.
local PhysicsService = game:GetService("PhysicsService")

local Systems = script.Parent
local AssetLoader = require(Systems.AssetLoader)
local BotService = require(Systems.BotService)
local CardService = require(Systems.CardService)
local CombatService = require(Systems.CombatService)
local CoreService = require(Systems.CoreService)
local DefenderService = require(Systems.DefenderService)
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

export type Options = { StartLoop: boolean? }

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

	GameState.setPhase("Loading")
	local ctx = {
		Map = MapBuilder.build(),
		Assets = AssetLoader,
		Core = CoreService,
		Players = PlayerService,
		Combat = CombatService,
		Zombies = ZombieService,
		Defenders = DefenderService,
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
