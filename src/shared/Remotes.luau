-- Every remote event the game uses, made on the server (in ReplicatedStorage.Remotes) and found on the
-- client. Payloads are in docs/CONTRACT.md, "Remotes". Only names listed here exist.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

Remotes.Names = {
	-- server -> client
	"Profile", -- (profile: Types.Profile) the whole profile, after it loads and after changes
	"Notify", -- (text: string, kind: string?) a toast: "info", "good", "bad", "money", "rank"
	"Tickets", -- (tickets: { Types.Ticket }) your diner's open tickets, after any change
	"Day", -- (day: Types.DayState) your diner's day, after any change
	"Rated", -- (rated: Types.Rated) a customer was served
	"Summary", -- (summary: Types.Summary) the day is over
	"Review", -- ({ Name: string, Paper: string, Total: number, Text: string }) a critic's review
	"StationFx", -- (station: string, event: string, data: table?) station feedback: chimes, beeps, perfect pops
	"OpenShop", -- () open the upgrade shop
	-- client -> server
	"Station", -- (action: "Enter" | "Exit", data: { Station: string }?) work at a station
	"Register", -- (action: string, data: table?) "Take": take the next customer's order
	"Grill", -- (action: string, data: table) see the Grill station in the contract
	"Fryer", -- (action: string, data: table)
	"Build", -- (action: string, data: table)
	"Drinks", -- (action: string, data: table)
	"Service", -- (action: string, data: table?) "Open", "Serve" { Ticket }, "Rename" { Name }, "GoHome"
	"Shop", -- (action: string, data: table) "Buy" { Id }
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
