-- Server entry point: builds the map, loads assets and starts the match loop.
local PhysicsService = game:GetService("PhysicsService")

local Systems = script.Parent.Systems
local AssetLoader = require(Systems.AssetLoader)
local CombatService = require(Systems.CombatService)
local CoreService = require(Systems.CoreService)
local DefenderService = require(Systems.DefenderService)
local GameLoop = require(Systems.GameLoop)
local GameState = require(Systems.GameState)
local MapBuilder = require(Systems.MapBuilder)
local PlayerService = require(Systems.PlayerService)
local ZombieService = require(Systems.ZombieService)

-- Players, zombies and defenders pass through each other; all of them collide with the map.
local GROUPS = { "Characters", "Zombies", "Defenders" }
for _, group in GROUPS do
	PhysicsService:RegisterCollisionGroup(group)
end
for _, a in GROUPS do
	for _, b in GROUPS do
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
	Loop = GameLoop,
}

AssetLoader.init()
CoreService.init(ctx)
CombatService.init(ctx)
PlayerService.init(ctx)
ZombieService.init(ctx)
DefenderService.init(ctx)
GameLoop.init(ctx)

AssetLoader.waitForUploads(15)
CoreService.placeModel()
DefenderService.buildTemplates()
ZombieService.buildTemplates()

GameLoop.start()
