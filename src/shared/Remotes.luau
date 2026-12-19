-- Every remote event the game uses, made on the server (in ReplicatedStorage.Remotes) and found on the
-- client. Payloads are in docs/CONTRACT.md, "Remotes". Only names listed here exist.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

Remotes.Names = {
	-- server -> client
	"Profile", -- (profile: Types.Profile) the whole saved profile, after it loads and after changes
	"Notify", -- (text: string, kind: string?) a toast: "info", "good", "bad", "money", "rep"
	"Catch", -- (payload: Types.CatchPayload) an ingredient arrived
	"Orders", -- (orders: { Types.Order }) your restaurant's current orders
	"Review", -- ({ Name: string, Dish: string, Rating: number, Text: string }) a critic's review
	"FishingState", -- (state: string, data: table) see Fishing in the contract
	"KitchenState", -- (state: string, data: table) see Kitchen in the contract
	"BowFx", -- (shooter: Player, origin: Vector3, velocity: Vector3) another player's arrow, to draw it
	"OpenShop", -- (shopId: string) open a shop page (the server sends it when a counter's prompt is used)
	-- client -> server
	"Gear", -- (toolId: string?) the gathering tool in your hands ("Rod", "Bow", "Snare", "Can" or nil), for others to see
	"Fishing", -- (action: string, data: table?) Cast, Hook, Reel, Cancel
	"Bow", -- (action: string, data: table) Shoot
	"Snare", -- (action: string, data: table) Place, Collect, Remove
	"Garden", -- (action: string, data: table) Plant, Water, Harvest
	"Shop", -- (action: string, data: table) Buy, Sell, Learn, Upgrade
	"Restaurant", -- (action: string, data: table?) Open, Close, SetMenu, Rename, GoHome
	"Kitchen", -- (action: string, data: table?) Start, Step, Cancel, Drop, PassPut, PassTake
}

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in Remotes.Names do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local known: { [string]: boolean } = {}
for _, name in Remotes.Names do
	known[name] = true
end

-- The remote event `name` (errors for a name not in Remotes.Names).
function Remotes.get(name: string): RemoteEvent
	assert(known[name], "unknown remote " .. tostring(name))
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
