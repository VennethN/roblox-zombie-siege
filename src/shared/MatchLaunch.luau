-- The hand-off from the lobby to the match place: the squad, their classes, whether empty slots are
-- filled with bots, and the campaign, difficulty and modifiers the host picked. The lobby server sends it
-- as teleport data; the match server reads it from the first arriving player's join data. It passes
-- through the client, so the match treats it as a request and checks every field.
local Config = require(script.Parent.Config.Game)
local Difficulties = require(script.Parent.Config.Difficulties)
local Classes = require(script.Parent.Config.Classes)

local MatchLaunch = {}

MatchLaunch.KIND = "ZombieSiegeRun"
MatchLaunch.VERSION = 2

export type Launch = {
	SquadId: string,
	HostUserId: number,
	Members: { number },
	Classes: { [string]: string },
	FillBots: boolean,
	Campaign: string?, -- a campaign id from Config.Campaigns or "Random"; nil means Random
	Difficulty: string?,
	Modifiers: { string },
}

local function campaigns(): any
	local ok, module = pcall(function()
		return require(script.Parent.Config:FindFirstChild("Campaigns") :: any)
	end)
	return if ok then module else nil
end

local function isCampaign(value: any): boolean
	local list = campaigns()
	if list and list.isChoice then
		return list.isChoice(value)
	end
	return typeof(value) == "string" and (value == "Random" or value == "LowTide" or value == "ColdIron" or value == "GreenSilence")
end

function MatchLaunch.encode(launch: Launch): { [string]: any }
	return {
		Kind = MatchLaunch.KIND,
		Version = MatchLaunch.VERSION,
		SquadId = launch.SquadId,
		HostUserId = launch.HostUserId,
		Members = launch.Members,
		Classes = launch.Classes,
		FillBots = launch.FillBots,
		Campaign = launch.Campaign,
		Difficulty = launch.Difficulty,
		Modifiers = launch.Modifiers,
	}
end

function MatchLaunch.decode(data: any): Launch?
	if typeof(data) ~= "table" or data.Kind ~= MatchLaunch.KIND or data.Version ~= MatchLaunch.VERSION then
		return nil
	end
	local members: { number } = {}
	if typeof(data.Members) == "table" then
		for _, userId in data.Members do
			if typeof(userId) == "number" and userId == math.floor(userId) and #members < Config.MaxPlayers then
				table.insert(members, userId)
			end
		end
	end
	if #members == 0 then
		return nil
	end
	local classes: { [string]: string } = {}
	if typeof(data.Classes) == "table" then
		for _, userId in members do
			-- Old class ids (an old lobby server) arrive as the heroes that replaced them.
			local hero = Classes.resolve(data.Classes[tostring(userId)])
			if hero then
				classes[tostring(userId)] = hero
			end
		end
	end
	local host = if typeof(data.HostUserId) == "number" and table.find(members, data.HostUserId) then data.HostUserId else members[1]
	return {
		SquadId = if typeof(data.SquadId) == "string" then string.sub(data.SquadId, 1, 64) else "",
		HostUserId = host,
		Members = members,
		Classes = classes,
		FillBots = data.FillBots == true,
		Campaign = if isCampaign(data.Campaign) then data.Campaign else nil,
		Difficulty = if typeof(data.Difficulty) == "string" and table.find(Difficulties.Order, data.Difficulty) then data.Difficulty else nil,
		Modifiers = Difficulties.cleanModifiers(data.Modifiers),
	}
end

-- How many bots a squad of `humans` players gets.
function MatchLaunch.botCount(fillBots: boolean, humans: number): number
	if not fillBots then
		return 0
	end
	return math.max(0, Config.MaxPlayers - humans)
end

return MatchLaunch
