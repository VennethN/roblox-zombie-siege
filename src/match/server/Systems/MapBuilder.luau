-- Builds the chosen stage's battlefield out of parts at server start. The stages themselves are in
-- ServerScriptService.Server.Stages (one module per stage, shared pieces in Stages.Kit); this picks one,
-- builds it, applies its starting light and publishes its name on GameState ("Stage", "StageId").
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Stages = require(ReplicatedStorage.Shared.Config.Stages)

local GameState = require(script.Parent.GameState)
local StageLighting = require(script.Parent.StageLighting)
local StageFolder = script.Parent.Parent.Stages
local Kit = require(StageFolder.Kit)

local MapBuilder = {}

export type Pad = Kit.Pad
export type Lane = Kit.Lane
export type Map = Kit.Map

-- The stage id to build for a requested choice: a stage id as is, anything else (nil, "Random",
-- unknown) a random stage.
function MapBuilder.resolve(choice: string?): string
	local available = {}
	for _, id in Stages.Order do
		if StageFolder:FindFirstChild(id) then
			table.insert(available, id)
		end
	end
	if Stages.isStage(choice) and table.find(available, choice) then
		return choice :: string
	end
	return available[Random.new():NextInteger(1, #available)]
end

function MapBuilder.build(choice: string?): Map
	local stageId = MapBuilder.resolve(choice)
	-- stageId is one of Stages.Order, so only those modules can be loaded here.
	local module = StageFolder:FindFirstChild(stageId)
	assert(module and module:IsA("ModuleScript"), "Stage module missing: " .. stageId)
	local stage: Kit.Stage = require(module) :: any
	local map = stage.build()
	map.StageId = stage.Id
	map.DisplayName = stage.DisplayName
	map.Folder:SetAttribute("Stage", stage.Id)
	GameState.set("StageId", stage.Id)
	GameState.set("Stage", stage.DisplayName)
	StageLighting.apply(map.Lighting.Start)
	return map
end

return MapBuilder
