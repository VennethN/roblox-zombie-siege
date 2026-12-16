-- The hand-off from the lobby to the match place: the squad, their heroes and whether empty slots are
-- filled with bots. The lobby server sends it as teleport data; the match server reads it from the
-- first arriving player's join data. It passes through the client, so the match treats it as a
-- request and checks every field.
local Config = require(script.Parent.Config.Game)
local Heroes = require(script.Parent.Config.Heroes)

local MatchLaunch = {}

MatchLaunch.KIND = "ZombieSiegeMatch"
MatchLaunch.VERSION = 1

export type Launch = {
	SquadId: string,
	HostUserId: number,
	Members: { number },
	Heroes: { [string]: string },
	FillBots: boolean,
}

-- Lobby side: the table to pass to TeleportOptions:SetTeleportData.
function MatchLaunch.encode(launch: Launch): { [string]: any }
	return {
		Kind = MatchLaunch.KIND,
		Version = MatchLaunch.VERSION,
		SquadId = launch.SquadId,
		HostUserId = launch.HostUserId,
		Members = launch.Members,
		Heroes = launch.Heroes,
		FillBots = launch.FillBots,
	}
end

-- Match side: returns a checked Launch, or nil if `data` isn't one.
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
	local heroes: { [string]: string } = {}
	if typeof(data.Heroes) == "table" then
		for _, userId in members do
			local heroName = data.Heroes[tostring(userId)]
			if typeof(heroName) == "string" and Heroes[heroName] and table.find(Heroes.Order, heroName) then
				heroes[tostring(userId)] = heroName
			end
		end
	end
	local host = if typeof(data.HostUserId) == "number" and table.find(members, data.HostUserId) then data.HostUserId else members[1]
	return {
		SquadId = if typeof(data.SquadId) == "string" then string.sub(data.SquadId, 1, 64) else "",
		HostUserId = host,
		Members = members,
		Heroes = heroes,
		FillBots = data.FillBots == true,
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
