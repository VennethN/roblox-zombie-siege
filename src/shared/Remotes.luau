-- Creates (server) or finds (client) the RemoteEvents the game uses. The list is the contract in
-- docs/CODE_CONTRACT.md; arguments are listed next to each name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RELIABLE = {
	-- client → server
	"Ready", -- ready: boolean (waiting room)
	"SelectClass", -- classId
	"Equip", -- slot: number
	"Reload", -- ()
	"FireMode", -- mode: string
	"Fire", -- weaponSlot, shots: { { Id, Origin, Direction, Seed, Draw (bows, 0-1), Heavy (a charged staff bolt) } }
	"Hit", -- hits: { { Id, Part, Position, Distance } }
	"Melee", -- kind: "Light" | "Heavy", aim direction
	"Block", -- on: boolean
	"Draw", -- on: boolean (a bow's draw or a staff's charge begins / ends; the server times it)
	"Ability", -- slot: "Q" | "F", aim origin, aim direction
	"UseItem", -- itemId
	"Throw", -- itemId, origin, direction
	"Stance", -- { Sprint, Crouch, Slide, Ads }
	"Draft", -- choice index | "Burn" | "Reroll"
	"Buy", -- itemId
	"SkipSupply", -- ()
	"ReadNote", -- noteId
	"Settings", -- settings table
	"Retry", -- ()
	"SquadAction", -- lobby: action, value
	"Talent", -- lobby: action (Spend or Reset), heroId, nodeId (the hero tree, Config.Talents)
	-- server → client
	"Notify", -- text, color, duration
	"Radio", -- lines: { { Speaker, Text } }, key
	"Banner", -- title, subtitle, color
	"DraftOffer", -- offer table or nil to close
	"Results", -- results table
	"NoteText", -- note table
	"CodexUnlock", -- kind
	"Damaged", -- amount, fromPosition, limb, kind
	"Hitmarker", -- { Kill, Headshot, Damage, Position, Kind (Ranged, Spell, Melee or Heavy), Target }
	"Flinch", -- strength
	"Knockback", -- velocity
	"AmmoSync", -- slot, mag, reserve
	"Fx", -- kind, data: one-off effects (stingers, alarms, weather, toasts); reliable so on/off pairs and
	-- the instances they name always arrive
	-- both ways
	"PlayAnim", -- C→S name, speed (fallback rebroadcast) / S→C model, name, speed, stop
}

local UNRELIABLE = {
	"InfectedFx", -- S→C kind, data (telegraphs are also on the infected's attributes)
	"ShotFx", -- S→C shooter, weaponId, origin, direction, seed, extra { Speed, Hand, Heavy } (others' shots)
	"Aim", -- C→S pitch (so other clients can tilt your character's aim)
}

local Remotes = {}

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing then
		folder = existing :: Folder
	else
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in RELIABLE do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	for _, name in UNRELIABLE do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("UnreliableRemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.get(name: string): RemoteEvent
	local remote = folder:FindFirstChild(name) or folder:WaitForChild(name, 10)
	assert(remote, "Unknown remote " .. name)
	return remote :: any
end

-- Reads a table argument from a client defensively: anything else becomes an empty table.
function Remotes.table(value: any): { [any]: any }
	return if typeof(value) == "table" then value else {}
end

return Remotes
