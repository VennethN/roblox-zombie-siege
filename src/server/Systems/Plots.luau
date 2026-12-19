--!strict
-- A diner for every player on Maple Street (docs/CONTRACT.md, "Core APIs": Plots).
--
-- When a profile loads, its player gets the lowest-numbered free diner (up to Economy.MaxPlots); when they
-- leave, it is cleared for the next owner. A player who joins a full street still walks around and gets the
-- next diner that frees up. The world builds a slot for every upgrade a diner could ever have (waiting
-- seats 5-10, the third fryer basket, the heat lamp, decor); Plots shows the ones the owner has bought and
-- hides the rest by moving their models into a folder in ServerStorage (and back to where the world put
-- them), so a hidden slot's parts and prompts are gone from the street. An empty diner shows the starting
-- diner.
--
-- Plots also writes the diner's name on its Nameplate, tells Data where the owner's character appears (the
-- diner's Home), and marks ownership with attributes the client reads: the Player's "Plot" (the diner's
-- Index) and the diner Model's "OwnerId" and "OwnerName".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Signal = require(Shared.Signal)
local Theme = require(Shared.UI.Theme)
local Types = require(Shared.Types)
local Upgrades = require(Shared.Config.Upgrades)
local Handles = require(script.Parent.Parent.World.Handles)
local World = require(script.Parent.Parent.World.World)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)

local Plots = {}

Plots.Assigned = Signal.new() -- (player: Player, diner: Handles.DinerHandles)
Plots.Released = Signal.new() -- (player: Player, diner: Handles.DinerHandles) once it's cleared for the next owner

type Diner = {
	Handles: Handles.DinerHandles,
	Owner: Player?,
	Store: Folder, -- where its hidden slot models wait
	Shown: string?, -- the set of upgrades it shows now (keyOf)
	Label: TextLabel?, -- the nameplate's text
	DefaultText: string, -- what the nameplate said before anyone owned the diner
}

local KITCHEN_MARGIN = 1 -- studs a cook may stand past the kitchen's edge
local KITCHEN_BELOW = 2 -- studs below the kitchen box still counted
local KITCHEN_ABOVE = 10 -- studs above it (a standing or jumping character's middle is well above the floor)
local NOTHING: { [string]: boolean } = {} -- the upgrades an empty diner shows

local diners: { Diner } = {}
local byPlayer: { [Player]: Diner } = {}
local homes: { [Instance]: Instance } = {} -- each upgrade slot's model -> where the world put it
local waiting: { Player } = {} -- loaded players without a diner, first come first served
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Plots] " .. message)
	end
end

-- A short key for a set of owned upgrades.
local function keyOf(owned: { [string]: boolean }): string
	local ids: { string } = {}
	for id, has in owned do
		if has == true then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- Every model Plots shows and hides in a diner: waiting seats, fryer baskets, the heat lamp and the
-- upgrade-id decor slots.
local function slotModels(handles: Handles.DinerHandles): { Instance }
	local out: { Instance } = {}
	local function add(model: Instance?)
		if model then
			table.insert(out, model)
		end
	end
	for _, seat in handles.Seats or {} do
		add(seat.Model)
	end
	local stations = handles.Stations
	local fryer = stations and stations.Fryer
	if fryer then
		for _, basket in fryer.Baskets or {} do
			add(basket.Model)
		end
	end
	local grill = stations and stations.Grill
	if grill then
		add(grill.Lamp)
	end
	for id, slot in handles.Decor or {} do
		if Upgrades.get(id) then
			add(slot.Model)
		end
	end
	return out
end

local function show(diner: Diner, model: Instance?, visible: boolean)
	if not model then
		return
	end
	local home = homes[model]
	if not home then
		return
	end
	local target: Instance = if visible then home else diner.Store
	if model.Parent ~= target then
		model.Parent = target
	end
end

-- Shows the slots `owned` has bought in the diner and hides the others.
local function apply(diner: Diner, owned: { [string]: boolean })
	local handles = diner.Handles
	local seats = Upgrades.seats(owned)
	for index, seat in handles.Seats or {} do
		show(diner, seat.Model, index <= seats)
	end
	local stations = handles.Stations
	local fryer = stations and stations.Fryer
	if fryer then
		local baskets = Upgrades.baskets(owned)
		for index, basket in fryer.Baskets or {} do
			show(diner, basket.Model, index <= baskets)
		end
	end
	local grill = stations and stations.Grill
	if grill then
		show(diner, grill.Lamp, owned.heat_lamp == true)
	end
	for id, slot in handles.Decor or {} do
		if Upgrades.get(id) then
			show(diner, slot.Model, owned[id] == true)
		end
	end
	diner.Shown = keyOf(owned)
end

-- apply, but a broken handle only costs a warning (the diner is still handed out).
local function layout(diner: Diner, owned: { [string]: boolean })
	local ok, err = pcall(apply, diner, owned)
	if not ok then
		warnOnce("apply" .. diner.Handles.Index, "couldn't lay out diner " .. diner.Handles.Index .. ": " .. tostring(err))
	end
end

-- The face of `part` that looks most along `direction`.
local function facingFace(part: BasePart, direction: Vector3): Enum.NormalId
	local best, bestDot = Enum.NormalId.Front, -math.huge
	for _, face in Enum.NormalId:GetEnumItems() do
		local normal = part.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face :: Enum.NormalId))
		local dot = normal:Dot(direction)
		if dot > bestDot then
			best, bestDot = face :: Enum.NormalId, dot
		end
	end
	return best
end

-- The nameplate's text label: the world's own (SurfaceGui "NameGui", TextLabel "Text"), any text label on
-- the plate, or one made here on the face towards the street.
local function nameLabel(diner: Diner): TextLabel?
	local existing = diner.Label
	if existing and existing.Parent then
		return existing
	end
	local plate = diner.Handles.Nameplate
	if not plate then
		return nil
	end
	local named = plate:FindFirstChild("NameGui")
	local text = if named then named:FindFirstChild("Text") else nil
	if text and text:IsA("TextLabel") then
		diner.Label = text
		return text
	end
	local gui = plate:FindFirstChildWhichIsA("SurfaceGui")
	local found = if gui then gui:FindFirstChildWhichIsA("TextLabel", true) else nil
	if found then
		diner.Label = found
		return found
	end
	if not gui then
		local made = Instance.new("SurfaceGui")
		made.Name = "NameGui"
		made.Face = facingFace(plate, diner.Handles.Origin.LookVector)
		made.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		made.PixelsPerStud = 40
		made.LightInfluence = 0.3
		made.Parent = plate
		gui = made
	end
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Fonts.Title
	label.TextScaled = true
	label.TextColor3 = Theme.Colors.Cream
	label.TextStrokeColor3 = Theme.Colors.Ink
	label.TextStrokeTransparency = 0.4
	label.Text = ""
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.Parent = label
	label.Parent = gui
	diner.Label = label
	return label
end

local function writeName(diner: Diner, text: string)
	local label = nameLabel(diner)
	if label and label.Text ~= text then
		label.Text = text
	end
end

-- The lowest-numbered diner nobody owns (only the first Economy.MaxPlots are handed out).
local function freeDiner(): Diner?
	for position, diner in diners do
		if position > Economy.MaxPlots then
			break
		end
		if diner.Owner == nil then
			return diner
		end
	end
	return nil
end

local function give(player: Player, diner: Diner, profile: Types.Profile)
	diner.Owner = player
	byPlayer[player] = diner
	local handles = diner.Handles
	player:SetAttribute("Plot", handles.Index)
	handles.Model:SetAttribute("OwnerId", player.UserId)
	handles.Model:SetAttribute("OwnerName", player.DisplayName)
	writeName(diner, profile.Name)
	layout(diner, profile.Upgrades)
	Plots.Assigned:Fire(player, handles)
end

-- Hands diners that have come free to players who joined a full street.
local function offerFreeDiners()
	while #waiting > 0 do
		local diner = freeDiner()
		if not diner then
			return
		end
		local player = table.remove(waiting, 1) :: Player
		local profile = Data.get(player)
		if player.Parent and profile and not byPlayer[player] then
			give(player, diner, profile)
			Notify.toast(player, string.format("🏠 A diner on Maple Street came free: number %d is yours now! Head inside to start cooking.", diner.Handles.Index), "good")
		end
	end
end

local function assign(player: Player)
	if byPlayer[player] or not player.Parent then
		return
	end
	local profile = Data.get(player)
	if not profile then
		return
	end
	local diner = freeDiner()
	if diner then
		give(player, diner, profile)
		return
	end
	if not table.find(waiting, player) then
		table.insert(waiting, player)
	end
	Notify.toast(player, "🏘️ Every diner on Maple Street is taken right now. Look around: the next one to come free is yours.", "info")
end

local function release(player: Player)
	local queued = table.find(waiting, player)
	if queued then
		table.remove(waiting, queued)
	end
	local diner = byPlayer[player]
	if not diner then
		return
	end
	byPlayer[player] = nil
	diner.Owner = nil
	local handles = diner.Handles
	player:SetAttribute("Plot", nil)
	handles.Model:SetAttribute("OwnerId", nil)
	handles.Model:SetAttribute("OwnerName", nil)
	writeName(diner, diner.DefaultText)
	layout(diner, NOTHING)
	Plots.Released:Fire(player, handles)
	task.defer(offerFreeDiners)
end

-- After any profile change: a new name goes on the nameplate, bought upgrades appear.
local function onChanged(player: Player, profile: Types.Profile)
	local diner = byPlayer[player]
	if not diner then
		return
	end
	writeName(diner, profile.Name)
	if keyOf(profile.Upgrades) ~= diner.Shown then
		layout(diner, profile.Upgrades)
	end
end

-- The player's diner, or nil (no diner yet, not loaded, or not a player).
function Plots.of(player: Player): Handles.DinerHandles?
	local diner = byPlayer[player]
	return if diner then diner.Handles else nil
end

-- Who owns the diner with this Index, or nil.
function Plots.ownerOf(index: number): Player?
	for _, diner in diners do
		if diner.Handles.Index == index then
			return diner.Owner
		end
	end
	return nil
end

-- Shows the upgrade slots the player owns in their diner and hides the rest. Call after a purchase.
function Plots.refresh(player: Player)
	local diner = byPlayer[player]
	local profile = Data.get(player)
	if diner and profile then
		layout(diner, profile.Upgrades)
	end
end

-- Waiting seats in the player's diner (Seats[1..n]): Upgrades.seats of what they own (0 if not loaded).
function Plots.seats(player: Player): number
	local profile = Data.get(player)
	if not profile then
		return 0
	end
	local count = Upgrades.seats(profile.Upgrades)
	local diner = byPlayer[player]
	return if diner then math.min(count, #(diner.Handles.Seats or {})) else count
end

-- Patty spots on the player's grill (Grill.Slots[1..n]): 4, 6 or 8 (0 if not loaded).
function Plots.grillSlots(player: Player): number
	local profile = Data.get(player)
	if not profile then
		return 0
	end
	local count = Upgrades.grillSlots(profile.Upgrades)
	local diner = byPlayer[player]
	local grill = if diner then diner.Handles.Stations.Grill else nil
	return if grill and grill.Slots then math.min(count, #grill.Slots) else count
end

-- Fryer baskets in the player's kitchen (Fryer.Baskets[1..n]): 2 or 3 (0 if not loaded).
function Plots.baskets(player: Player): number
	local profile = Data.get(player)
	if not profile then
		return 0
	end
	local count = Upgrades.baskets(profile.Upgrades)
	local diner = byPlayer[player]
	local fryer = if diner then diner.Handles.Stations.Fryer else nil
	return if fryer and fryer.Baskets then math.min(count, #fryer.Baskets) else count
end

-- The comfort points of the player's diner (lobby and decor upgrades; 0 if not loaded). Shared.Scoring's
-- comfortPatience and comfortTip turn them into longer patience and bigger tips.
function Plots.comfort(player: Player): number
	local profile = Data.get(player)
	return if profile then Upgrades.comfort(profile.Upgrades) else 0
end

-- Whether the player's character stands in their own diner's kitchen.
function Plots.inKitchen(player: Player): boolean
	local diner = byPlayer[player]
	local character = if diner then player.Character else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not diner or not root or not root:IsA("BasePart") then
		return false
	end
	local box = diner.Handles.Kitchen
	if not box then
		return false
	end
	local point = box.CFrame:PointToObjectSpace(root.Position)
	local half = box.Size / 2
	return math.abs(point.X) <= half.X + KITCHEN_MARGIN
		and math.abs(point.Z) <= half.Z + KITCHEN_MARGIN
		and point.Y >= -half.Y - KITCHEN_BELOW
		and point.Y <= half.Y + KITCHEN_ABOVE
end

function Plots.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	Data.setSpawnPoint(function(player: Player): CFrame?
		local diner = byPlayer[player]
		return if diner then diner.Handles.Home else nil
	end)
	Data.Loaded:Connect(assign)
	Data.Changed:Connect(onChanged)

	local world = ctx.World
	if not world then
		local ok, built = pcall(World.get)
		world = if ok then built else nil
	end
	if not world or not world.Diners then
		warn("[Plots] no world: there are no diners to hand out")
		return
	end
	local root = Instance.new("Folder")
	root.Name = "HiddenDinerSlots"
	root.Parent = ServerStorage
	for _, handles in world.Diners do
		local store = Instance.new("Folder")
		store.Name = "Diner" .. handles.Index
		store.Parent = root
		local ok, models = pcall(slotModels, handles)
		if ok then
			for _, model in models do
				if model.Parent then
					homes[model] = model.Parent
				end
			end
		else
			warn("[Plots] diner " .. tostring(handles.Index) .. " has broken upgrade slots: " .. tostring(models))
		end
		table.insert(diners, {
			Handles = handles,
			Owner = nil,
			Store = store,
			Shown = nil,
			Label = nil,
			DefaultText = "",
		})
	end
	table.sort(diners, function(a: Diner, b: Diner): boolean
		return a.Handles.Index < b.Handles.Index
	end)
	for _, diner in diners do
		local label = nameLabel(diner)
		diner.DefaultText = if label then label.Text else ""
		layout(diner, NOTHING)
	end
end

function Plots.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		-- One step later, so other systems' leave handlers can still find the player's diner.
		task.defer(release, player)
	end)
end

return Plots
