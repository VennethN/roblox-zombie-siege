--!strict
-- The world: Maple Street and its diners, built from parts when the server starts (docs/CONTRACT.md, "World";
-- the handles it returns are described in World/Handles). Server/Main calls World.build() once, before any
-- system starts; systems get the handles in ctx.World (or from World.get()).
--
-- Order of work: workspace.World, the ground and the SpawnLocation first (so characters can spawn at once),
-- then the light, the street and town, then the diners side by side (each built off-screen and parented when
-- it is finished, which keeps the build quick).
local Workspace = game:GetService("Workspace")

local Handles = require(script.Parent.Handles)
local Parts = require(script.Parent.Parts)
local Layout = require(script.Parent.Layout)
local Style = require(script.Parent.Style)
local Street = require(script.Parent.Street)
local Diner = require(script.Parent.Diner)
local Sky = require(script.Parent.Sky)

local World = {}

local built: Handles.WorldHandles? = nil

-- Builds the whole world (once; later calls return the same handles).
function World.build(): Handles.WorldHandles
	local done = built
	if done then
		return done
	end
	local started = os.clock()
	local old = Workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "World"
	root.Parent = Workspace

	local ground = Street.ground(root)
	Sky.apply()

	local xs: { number } = {}
	for index = 1, Layout.Count do
		table.insert(xs, Layout.origin(index).Position.X)
	end
	local street = Street.build(root, xs)

	local folder = Parts.folder(root, "Diners")
	local diners: { Handles.DinerHandles } = {}
	for index = 1, Layout.Count do
		local accent = Style.Accents[(index - 1) % #Style.Accents + 1]
		table.insert(diners, Diner.build(folder, index, Layout.origin(index), accent))
	end

	local handles: Handles.WorldHandles = {
		Root = root,
		Spawn = ground.Spawn,
		GuestSpawns = street.GuestSpawns,
		Diners = diners,
		ShopCounter = street.ShopCounter,
	}
	built = handles
	print(string.format("[World] Maple Street built: %d diners, %d parts in %.2f s", #diners, Parts.count(), os.clock() - started))
	return handles
end

-- The handles World.build made (nil before it has run).
function World.get(): Handles.WorldHandles
	return built :: Handles.WorldHandles
end

-- Whether `point` lies inside `box` (a CFrame and a Size, like DinerHandles.Kitchen).
function World.inBox(box: Handles.Box, point: Vector3): boolean
	local localPoint = box.CFrame:PointToObjectSpace(point)
	local half = box.Size / 2
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z
end

return World
