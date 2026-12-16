-- The stages a squad can be sent to. The lobby lists them (plus "Random") for the squad host; the match
-- server builds the chosen one (src/match/server/Stages/<Id>.luau).
local Stages = {}

Stages.Order = { "Outpost", "Dockyard", "RelayStation" }
Stages.Random = "Random"
Stages.Default = "Random"

Stages.Outpost = {
	DisplayName = "Outpost",
	Description = "A walled jungle outpost. Three gates, three open lanes.",
	Color = Color3.fromRGB(60, 225, 235),
}
Stages.Dockyard = {
	DisplayName = "Dockyard",
	Description = "A rainy cargo port. A long open road, a container maze and the waterfront.",
	Color = Color3.fromRGB(255, 160, 60),
}
Stages.RelayStation = {
	DisplayName = "Relay Station",
	Description = "A snowy mountain relay on a plateau. A canyon, a bridge and a switchback climb.",
	Color = Color3.fromRGB(150, 205, 255),
}

-- True if `id` names a stage (not "Random").
function Stages.isStage(id: any): boolean
	return typeof(id) == "string" and table.find(Stages.Order, id) ~= nil
end

-- True if `id` is something the host can pick: a stage or "Random".
function Stages.isChoice(id: any): boolean
	return id == Stages.Random or Stages.isStage(id)
end

-- The choices shown in the lobby, in order: Random first.
function Stages.choices(): { string }
	local list = { Stages.Random }
	for _, id in Stages.Order do
		table.insert(list, id)
	end
	return list
end

function Stages.displayName(id: string): string
	if Stages.isStage(id) then
		return (Stages :: any)[id].DisplayName
	end
	return "Random"
end

return Stages
