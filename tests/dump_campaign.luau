-- Dumps a built campaign map (parts, lights, lighting, a terrain height field, sites and spawns) as
-- JSON for an offline render in Blender (a copy of blender/scripts/render_map.py that also draws the
-- terrain). Builds through MapBuilder only. CAMPAIGN picks the map; substitute the line to dump another:
--   sed 's/^local CAMPAIGN = .*/local CAMPAIGN = "ColdIron"/' tests/dump_campaign.luau > /tmp/dump.luau
-- PART picks what to return ("parts" or "terrain"), so each answer stays small.
local CAMPAIGN = "LowTide"
local PART = "parts"
local STEP = 4

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local MapBuilder = require(game.ServerScriptService.Server.Systems.MapBuilder)

local map = MapBuilder.build(CAMPAIGN)
task.wait(0.5)

local function r(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

local out: { [string]: any } = { campaign = CAMPAIGN }
if PART == "parts" then
	local parts = {}
	local lights = {}
	for _, inst in map.Folder:GetDescendants() do
		if inst:IsA("BasePart") and inst.Transparency < 0.98 and inst.Name ~= "Boundary" then
			local cf = inst.CFrame
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			local shape = "Block"
			if inst:IsA("Part") then
				shape = inst.Shape.Name
			elseif inst:IsA("WedgePart") then
				shape = "Wedge"
			elseif inst:IsA("MeshPart") then
				shape = "Mesh"
			end
			local c = inst.Color
			table.insert(parts, { shape, r(inst.Size.X), r(inst.Size.Y), r(inst.Size.Z), r(x), r(y), r(z), r(r00), r(r01), r(r02), r(r10), r(r11), r(r12), r(r20), r(r21), r(r22), math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255), inst.Material.Name, r(inst.Transparency) })
			for _, light in inst:GetChildren() do
				if light:IsA("Light") and light.Enabled then
					local lc = light.Color
					local face = if light:IsA("SpotLight") or light:IsA("SurfaceLight") then (light :: any).Face.Name else ""
					local angle = if light:IsA("SpotLight") or light:IsA("SurfaceLight") then (light :: any).Angle else 0
					table.insert(lights, { light.ClassName, r(x), r(y), r(z), math.floor(lc.R * 255), math.floor(lc.G * 255), math.floor(lc.B * 255), r((light :: any).Range), r(light.Brightness), face, angle, r(r02), r(r12), r(r22), r(r01), r(r11), r(r21) })
				end
			end
		end
	end
	out.parts = parts
	out.lights = lights
	out.count = #parts
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	out.lighting = {
		ClockTime = Lighting.ClockTime,
		Brightness = Lighting.Brightness,
		Ambient = { Lighting.Ambient.R, Lighting.Ambient.G, Lighting.Ambient.B },
		OutdoorAmbient = { Lighting.OutdoorAmbient.R, Lighting.OutdoorAmbient.G, Lighting.OutdoorAmbient.B },
		Atmosphere = atmosphere and { Density = atmosphere.Density, Color = { atmosphere.Color.R, atmosphere.Color.G, atmosphere.Color.B }, Decay = { atmosphere.Decay.R, atmosphere.Decay.G, atmosphere.Decay.B }, Haze = atmosphere.Haze, Glare = atmosphere.Glare } or nil,
	}
	local sites = {}
	for _, site in map.Sites do
		local p = site.Beacon.Position
		local spawns = {}
		for _, s in site.Spawns do
			table.insert(spawns, { r(s.X), r(s.Y), r(s.Z) })
		end
		local pustules = {}
		for _, s in site.Pustules or {} do
			table.insert(pustules, { r(s.X), r(s.Y), r(s.Z) })
		end
		table.insert(sites, { id = site.Id, x = r(p.X), y = r(p.Y), z = r(p.Z), radius = site.Radius, spawns = spawns, pustules = pustules })
	end
	out.sites = sites
	local function points(list: { any }): { any }
		local result = {}
		for _, item in list do
			local p = if typeof(item) == "CFrame" then item.Position else item
			table.insert(result, { r(p.X), r(p.Y), r(p.Z) })
		end
		return result
	end
	out.playerSpawns = points(map.PlayerSpawns)
	out.supply = points(map.SupplySites)
	out.roam = points(map.RoamSpawns)
	local notes = {}
	for _, n in map.Notes do
		table.insert(notes, n.CFrame.Position)
	end
	out.notes = points(notes)
	out.evac = { lz = points({ map.Evac.LandingZone })[1], radius = map.Evac.Radius, radio = points({ map.Evac.Radio })[1], approach = points(map.Evac.Approach) }
	out.bounds = { points({ map.Bounds.Min })[1], points({ map.Bounds.Max })[1] }
else
	-- Terrain heights and materials on a grid (STEP studs), from the top down, terrain only.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = false
	local min, max = map.Bounds.Min - Vector3.new(160, 0, 160), map.Bounds.Max + Vector3.new(160, 0, 160)
	local nx = math.floor((max.X - min.X) / STEP) + 1
	local nz = math.floor((max.Z - min.Z) / STEP) + 1
	local heights = table.create(nx * nz)
	local mats = table.create(nx * nz)
	local palette: { string } = {}
	local index: { [string]: number } = {}
	for k = 0, nz - 1 do
		for i = 0, nx - 1 do
			local x, z = min.X + i * STEP, min.Z + k * STEP
			local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -700, 0), params)
			if hit then
				table.insert(heights, math.floor(hit.Position.Y * 10 + 0.5) / 10)
				local name = hit.Material.Name
				if not index[name] then
					table.insert(palette, name)
					index[name] = #palette
				end
				table.insert(mats, index[name])
			else
				table.insert(heights, -60)
				table.insert(mats, 0)
			end
		end
	end
	local colors = {}
	for _, name in palette do
		local ok, color = pcall(function()
			return workspace.Terrain:GetMaterialColor((Enum.Material :: any)[name])
		end)
		if ok then
			colors[name] = { math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255) }
		end
	end
	out.terrain = { x0 = min.X, z0 = min.Z, step = STEP, nx = nx, nz = nz, heights = heights, materials = mats, palette = palette, colors = colors }
	out.water = {
		color = { workspace.Terrain.WaterColor.R, workspace.Terrain.WaterColor.G, workspace.Terrain.WaterColor.B },
	}
end
return HttpService:JSONEncode(out)
