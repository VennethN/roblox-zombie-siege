-- Builds the chosen campaign's map at server start. The maps are in ServerScriptService.Server.Maps (one
-- module per campaign, shared pieces in Maps.Kit); this picks one, clears what a previous build left
-- (the map folder and the terrain), builds it and applies its dusk lighting. The map folder carries the
-- attributes Campaign and DisplayName.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)

local StageLighting = require(script.Parent.StageLighting)
local MapsFolder = script.Parent.Parent.Maps
local Kit = require(MapsFolder.Kit)

local MapBuilder = {}

export type Map = Kit.Map
export type Site = Kit.Site

-- The campaign id to build for a requested choice: a campaign id as is; anything else (nil, "Random",
-- unknown) a random campaign.
function MapBuilder.resolve(choice: string?): string
	local available = {}
	for _, id in Campaigns.Order do
		if MapsFolder:FindFirstChild(id) then
			table.insert(available, id)
		end
	end
	assert(#available > 0, "No campaign maps found in Server.Maps")
	if Campaigns.isCampaign(choice) and table.find(available, choice) then
		return choice :: string
	end
	return available[Random.new():NextInteger(1, #available)]
end

function MapBuilder.build(campaignId: string?): Map
	local id = MapBuilder.resolve(campaignId)
	-- id is one of Campaigns.Order, so only those modules can be loaded here.
	local module = MapsFolder:FindFirstChild(id)
	assert(module and module:IsA("ModuleScript"), "Campaign map missing: " .. id)
	local campaign: Kit.Campaign = require(module) :: any
	local old = workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	workspace.Terrain:Clear()
	local map = campaign.build()
	map.CampaignId = campaign.Id
	map.DisplayName = campaign.DisplayName
	map.Folder:SetAttribute("Campaign", campaign.Id)
	map.Folder:SetAttribute("DisplayName", campaign.DisplayName)
	StageLighting.apply(map.Lighting.Start)
	return map
end

return MapBuilder
