-- The campaigns a squad can play. The lobby lists them (plus "Random") for the squad host; the match
-- server builds the chosen campaign's map (src/match/server/Maps/<Id>.luau).
local Campaigns = {}

Campaigns.Order = { "LowTide", "ColdIron", "GreenSilence" }
Campaigns.Random = "Random"
Campaigns.Default = "Random"

Campaigns.LowTide = {
	DisplayName = "Low Tide",
	Region = "Harrowmouth",
	Weather = "Rain",
	Description = "A harbour town drowning under the Blight's tide: wardfires from the customs house down to the ferry slip.",
	Color = Color3.fromRGB(150, 176, 196),
}
Campaigns.ColdIron = {
	DisplayName = "Cold Iron",
	Region = "Stellhorn Pass",
	Weather = "Snow",
	Description = "A frozen pass of iron mines and a mountain chapel: over the gorge and up to the ridge.",
	Color = Color3.fromRGB(196, 214, 240),
}
Campaigns.GreenSilence = {
	DisplayName = "Green Silence",
	Region = "Tamarind Ridge",
	Weather = "Spores",
	Description = "A jungle mine that broke into a dragon's sleeping place: up the river to the mine mouth.",
	Color = Color3.fromRGB(150, 184, 120),
}

-- True if `id` names a campaign (not "Random").
function Campaigns.isCampaign(id: any): boolean
	return typeof(id) == "string" and table.find(Campaigns.Order, id) ~= nil
end

-- True if `value` is something the host can pick: a campaign id or "Random".
function Campaigns.isChoice(value: any): boolean
	return value == Campaigns.Random or Campaigns.isCampaign(value)
end

-- The choices shown in the lobby, in order: Random first.
function Campaigns.choices(): { string }
	local list = { Campaigns.Random }
	for _, id in Campaigns.Order do
		table.insert(list, id)
	end
	return list
end

function Campaigns.displayName(id: any): string
	if Campaigns.isCampaign(id) then
		return (Campaigns :: any)[id].DisplayName
	end
	return "Random"
end

function Campaigns.get(id: string): { DisplayName: string, Region: string, Weather: string, Description: string, Color: Color3 }?
	if Campaigns.isCampaign(id) then
		return (Campaigns :: any)[id]
	end
	return nil
end

return Campaigns
