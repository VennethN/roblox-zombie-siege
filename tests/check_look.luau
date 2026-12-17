-- Look check: how the maps, the lobby, the models and the NPCs are dressed and lit.
--
-- On a real server (Open Cloud Luau execution; the match place builds each campaign, the lobby place
-- builds the lobby the way its Main script does):
--   python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 300 tests/check_look.luau
--   python3 tools/run_luau.py --universe-id <universe> --place-id <lobby place> --timeout 120 tests/check_look.luau
-- Offline with Lune, on the built place files (game scripts can't read MaterialService.Use2022Materials,
-- so the 2022 material set is checked in the files):
--   rojo build match.project.json -o build/places/match.rbxl && rojo build lobby.project.json -o build/places/lobby.rbxl
--   lune run tests/check_look.luau build/places/match.rbxl build/places/lobby.rbxl
--
-- For every map it reports the share of the visible part surface by material (and how much is still
-- SmoothPlastic or Plastic, which looks like a toy under Future lighting), how varied the colours of the
-- big materials are, the lights, the terrain decoration and water, and the Lighting, Atmosphere, sky and
-- post effects of each preset the run uses (dusk, act III, night, the act II weather look, the blackout).
-- For the models it reports the same material shares by group (weapons, props, class kits, infected
-- gear), and the materials of an NPC rig. It fails if a map has more than MAX_MAP_PLASTIC of its surface
-- in SmoothPlastic or Plastic (only real plastics may be), if the models have more than MAX_MODEL_SMOOTH in
-- SmoothPlastic (their polymer parts are Plastic, which reads well with the 2022 materials), if a preset's
-- environment light is far from 1 or if its bloom glares.
local CAMPAIGNS: { string }? = nil
local MAX_MAP_PLASTIC = 0.01 -- of a map's visible surface (the harbour's fish boxes and life ring are real plastic)
local MAX_MODEL_SMOOTH = 0.01 -- of the models' visible surface

if game == nil then
	-- Lune: check the place files.
	local fs = (require :: any)("@lune/fs")
	local process = (require :: any)("@lune/process")
	local roblox = (require :: any)("@lune/roblox")
	local paths = process.args
	if #paths == 0 then
		paths = { "build/places/match.rbxl", "build/places/lobby.rbxl" }
	end
	local bad = 0
	for _, path in paths do
		local place = roblox.deserializePlace(fs.readFile(path))
		local materials = place:GetService("MaterialService")
		-- The property is saved as Use2022MaterialsXml (Rojo writes Use2022Materials under that name).
		local okXml, on = pcall(function()
			return materials.Use2022MaterialsXml
		end)
		if not okXml then
			on = nil
		end
		local lighting = place:GetService("Lighting")
		print(string.format("%s: MaterialService.Use2022Materials = %s; Lighting.Technology = %s, GlobalShadows = %s, EnvironmentDiffuseScale = %s, EnvironmentSpecularScale = %s", path, tostring(on), tostring(lighting.Technology), tostring(lighting.GlobalShadows), tostring(lighting.EnvironmentDiffuseScale), tostring(lighting.EnvironmentSpecularScale)))
		if on ~= true then
			bad += 1
			print("FAIL " .. path .. " doesn't use the 2022 materials")
		end
	end
	if bad > 0 then
		process.exit(1)
	end
	return
end

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local lines: { string } = {}
local failures: { string } = {}
local function say(text: string)
	table.insert(lines, text)
end
local function fail(text: string)
	table.insert(failures, text)
	table.insert(lines, "  FAIL " .. text)
end

local function rgb(c: Color3): string
	return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end
local function num(n: number): string
	return string.format("%.2f", n)
end

-- Visible surface of a part (studs²), a rough figure for meshes.
local function partArea(p: BasePart): number
	local s = p.Size
	if p:IsA("Part") then
		if p.Shape == Enum.PartType.Cylinder then
			local r = math.min(s.Y, s.Z) / 2
			return 2 * math.pi * r * r + 2 * math.pi * r * s.X
		elseif p.Shape == Enum.PartType.Ball then
			local r = math.min(s.X, s.Y, s.Z) / 2
			return 4 * math.pi * r * r
		end
	elseif p:IsA("WedgePart") then
		return s.X * s.Z + s.X * s.Y + s.X * math.sqrt(s.Y * s.Y + s.Z * s.Z) + s.Y * s.Z
	elseif p:IsA("MeshPart") then
		return 2 * (s.X * s.Y + s.Y * s.Z + s.X * s.Z) * 0.55
	end
	return 2 * (s.X * s.Y + s.Y * s.Z + s.X * s.Z)
end

type Tally = {
	Total: number,
	Count: number,
	ByMaterial: { [string]: number },
	Neon: number,
	NeonCount: number,
	Colors: { [string]: { [string]: number } },
	Plastic: { { Name: string, Area: number, Material: string } },
	Excluded: number,
}

local function newTally(): Tally
	return { Total = 0, Count = 0, ByMaterial = {}, Neon = 0, NeonCount = 0, Colors = {}, Plastic = {}, Excluded = 0 }
end

-- Adds the visible parts under `root` (invisible ones, the boundary walls and the harbour's water plane
-- are left out; the water plane is reported on its own).
local function tallyInto(t: Tally, root: Instance, skipWater: boolean?)
	for _, inst in root:GetDescendants() do
		if not inst:IsA("BasePart") then
			continue
		end
		local p = inst :: BasePart
		if p.Transparency >= 0.98 or p.Name == "Boundary" or p.Name == "HumanoidRootPart" then
			continue
		end
		local area = partArea(p) * (1 - p.Transparency)
		if skipWater and p.Name == "Water" then
			t.Excluded += area
			continue
		end
		local material = p.Material.Name
		t.Total += area
		t.Count += 1
		t.ByMaterial[material] = (t.ByMaterial[material] or 0) + area
		if p.Material == Enum.Material.Neon then
			t.Neon += area
			t.NeonCount += 1
		end
		if p.Material == Enum.Material.SmoothPlastic or p.Material == Enum.Material.Plastic then
			table.insert(t.Plastic, { Name = p:GetFullName():gsub("^Workspace%.", ""), Area = area, Material = material })
		end
		local colors = t.Colors[material]
		if not colors then
			colors = {}
			t.Colors[material] = colors
		end
		local key = rgb(p.Color)
		colors[key] = (colors[key] or 0) + area
	end
end

local function share(t: Tally, material: string): number
	return if t.Total > 0 then (t.ByMaterial[material] or 0) / t.Total else 0
end

local function plasticShare(t: Tally): number
	return share(t, "SmoothPlastic") + share(t, "Plastic")
end

-- Area-weighted spread (standard deviation, 0-255) of the brightness of a material's colours.
local function spread(colors: { [string]: number }): (number, number)
	local sum, sumW, n = 0, 0, 0
	local values = {}
	for key, w in colors do
		local r, g, b = string.match(key, "(%d+),(%d+),(%d+)")
		local v = (tonumber(r) :: number) * 0.2126 + (tonumber(g) :: number) * 0.7152 + (tonumber(b) :: number) * 0.0722
		table.insert(values, { v, w })
		sum += v * w
		sumW += w
		n += 1
	end
	if sumW <= 0 then
		return 0, 0
	end
	local mean = sum / sumW
	local var = 0
	for _, pair in values do
		var += pair[2] * (pair[1] - mean) ^ 2
	end
	return math.sqrt(var / sumW), n
end

local function reportTally(label: string, t: Tally, limit: number?, smoothLimit: number?)
	local order = {}
	for material, area in t.ByMaterial do
		table.insert(order, { material, area })
	end
	table.sort(order, function(a, b)
		return a[2] > b[2]
	end)
	local top = {}
	for i = 1, math.min(10, #order) do
		table.insert(top, string.format("%s %.1f%%", order[i][1], order[i][2] / t.Total * 100))
	end
	say(string.format("  %s: %d parts, %.0f studs² visible; SmoothPlastic %.2f%%, Plastic %.2f%%, Neon %.2f%% (%d parts)", label, t.Count, t.Total, share(t, "SmoothPlastic") * 100, share(t, "Plastic") * 100, share(t, "Neon") * 100, t.NeonCount))
	say("    by surface: " .. table.concat(top, ", "))
	local spreads = {}
	for _, material in { "Brick", "Concrete", "Plaster", "Limestone", "Metal", "CorrodedMetal", "WoodPlanks", "Wood", "Fabric", "Slate", "RoofShingles", "ClayRoofTiles" } do
		local colors = t.Colors[material]
		if colors and (t.ByMaterial[material] or 0) / t.Total > 0.01 then
			local sd, n = spread(colors)
			table.insert(spreads, string.format("%s %d colours sd %.1f", material, n, sd))
		end
	end
	if #spreads > 0 then
		say("    colour variety: " .. table.concat(spreads, "; "))
	end
	if #t.Plastic > 0 then
		table.sort(t.Plastic, function(a, b)
			return a.Area > b.Area
		end)
		local names = {}
		for i = 1, math.min(6, #t.Plastic) do
			table.insert(names, string.format("%s (%s, %.0f)", t.Plastic[i].Name, t.Plastic[i].Material, t.Plastic[i].Area))
		end
		say(string.format("    plastic parts (%d), largest: %s", #t.Plastic, table.concat(names, "; ")))
	end
	if limit and plasticShare(t) > limit then
		fail(string.format("%s: %.1f%% of the surface is SmoothPlastic/Plastic (limit %.0f%%)", label, plasticShare(t) * 100, limit * 100))
	end
	if smoothLimit and share(t, "SmoothPlastic") > smoothLimit then
		fail(string.format("%s: %.1f%% of the surface is SmoothPlastic (limit %.0f%%)", label, share(t, "SmoothPlastic") * 100, smoothLimit * 100))
	end
end

local function lightsReport(label: string, root: Instance)
	type Stat = { Count: number, Shadows: number, RangeMin: number, RangeMax: number, RangeSum: number, BrightMin: number, BrightMax: number, BrightSum: number, Colors: { [string]: number } }
	local stats: { [string]: Stat } = {}
	for _, inst in root:GetDescendants() do
		if inst:IsA("Light") then
			local s = stats[inst.ClassName]
			if not s then
				s = { Count = 0, Shadows = 0, RangeMin = math.huge, RangeMax = 0, RangeSum = 0, BrightMin = math.huge, BrightMax = 0, BrightSum = 0, Colors = {} }
				stats[inst.ClassName] = s
			end
			local range = (inst :: any).Range or 0
			s.Count += 1
			s.Shadows += if inst.Shadows then 1 else 0
			s.RangeMin = math.min(s.RangeMin, range)
			s.RangeMax = math.max(s.RangeMax, range)
			s.RangeSum += range
			s.BrightMin = math.min(s.BrightMin, inst.Brightness)
			s.BrightMax = math.max(s.BrightMax, inst.Brightness)
			s.BrightSum += inst.Brightness
			local key = rgb(inst.Color)
			s.Colors[key] = (s.Colors[key] or 0) + 1
		end
	end
	for class, s in stats do
		local colors = {}
		for key, n in s.Colors do
			table.insert(colors, { key, n })
		end
		table.sort(colors, function(a, b)
			return a[2] > b[2]
		end)
		local top = {}
		for i = 1, math.min(4, #colors) do
			table.insert(top, colors[i][1] .. " x" .. colors[i][2])
		end
		say(string.format("  %s %s: %d (%d with shadows), range %.0f-%.0f (avg %.0f), brightness %.1f-%.1f (avg %.2f); colours %s", label, class, s.Count, s.Shadows, s.RangeMin, s.RangeMax, s.RangeSum / s.Count, s.BrightMin, s.BrightMax, s.BrightSum / s.Count, table.concat(top, ", ")))
	end
end

local function lightingSnapshot(label: string)
	local L = Lighting :: any
	local style = "?"
	pcall(function()
		style = L.LightingStyle.Name .. (if L.PrioritizeLightingQuality then "/quality" else "")
	end)
	say(string.format(
		"  [%s] clock %.2f, brightness %s, exposure %s, ambient %s, outdoor %s, env diffuse %s, env specular %s, shadow softness %s, style %s",
		label,
		L.ClockTime,
		num(L.Brightness),
		num(L.ExposureCompensation),
		rgb(L.Ambient),
		rgb(L.OutdoorAmbient),
		num(L.EnvironmentDiffuseScale),
		num(L.EnvironmentSpecularScale),
		num(L.ShadowSoftness),
		style
	))
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		say(string.format("    atmosphere density %s offset %s haze %s glare %s colour %s decay %s", num(atmosphere.Density), num(atmosphere.Offset), num(atmosphere.Haze), num(atmosphere.Glare), rgb(atmosphere.Color), rgb(atmosphere.Decay)))
	else
		say("    no Atmosphere")
	end
	local parts = {}
	for _, child in Lighting:GetChildren() do
		if child:IsA("ColorCorrectionEffect") then
			table.insert(parts, string.format("colour tint %s contrast %s saturation %s brightness %s", rgb(child.TintColor), num(child.Contrast), num(child.Saturation), num(child.Brightness)))
		elseif child:IsA("BloomEffect") then
			table.insert(parts, string.format("bloom %s/%s/threshold %s", num(child.Intensity), num(child.Size), num(child.Threshold)))
		elseif child:IsA("SunRaysEffect") then
			table.insert(parts, string.format("sun rays %s spread %s", num(child.Intensity), num(child.Spread)))
		elseif child:IsA("DepthOfFieldEffect") then
			table.insert(parts, string.format("depth of field far %s focus %s radius %s near %s", num(child.FarIntensity), num(child.FocusDistance), num(child.InFocusRadius), num(child.NearIntensity)))
		elseif child:IsA("Sky") then
			table.insert(parts, string.format("sky stars %d, sun/moon shown %s, moon %s°", child.StarCount, tostring(child.CelestialBodiesShown), num(child.MoonAngularSize)))
		end
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		table.insert(parts, string.format("clouds cover %s density %s colour %s", num(clouds.Cover), num(clouds.Density), rgb(clouds.Color)))
	end
	say("    " .. table.concat(parts, "; "))
	-- The checks: PBR materials need the environment's light and reflections; bloom must not glare.
	if L.EnvironmentDiffuseScale < 0.75 or L.EnvironmentSpecularScale < 0.75 then
		fail(string.format("%s: environment diffuse/specular %s/%s (want near 1)", label, num(L.EnvironmentDiffuseScale), num(L.EnvironmentSpecularScale)))
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom and (bloom.Intensity > 0.75 or bloom.Threshold < 1) then
		fail(string.format("%s: bloom %s above threshold %s glares", label, num(bloom.Intensity), num(bloom.Threshold)))
	end
end

local function terrainReport()
	local t = workspace.Terrain
	say(string.format("  terrain decoration %s (grass length %s), water colour %s transparency %s reflectance %s waves %s/%s", tostring(t.Decoration), num(t.GrassLength), rgb(t.WaterColor), num(t.WaterTransparency), num(t.WaterReflectance), num(t.WaterWaveSize), num(t.WaterWaveSpeed)))
end

say("MaterialService.Use2022Materials: " .. select(2, pcall(function()
	return tostring((game:GetService("MaterialService") :: any).Use2022Materials)
end)) .. " (game scripts can't read it; the Lune run checks the place files)")

local systems = ServerScriptService:FindFirstChild("Server") and ServerScriptService.Server:FindFirstChild("Systems")
local isMatch = systems and systems:FindFirstChild("MapBuilder") ~= nil
local isLobby = systems and systems:FindFirstChild("LobbyMap") ~= nil

if isMatch then
	local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns) :: any
	local MapBuilder = require(systems.MapBuilder) :: any
	local StageLighting = require(systems.StageLighting) :: any
	local totals = newTally()
	for _, campaignId in CAMPAIGNS or Campaigns.Order do
		local ok, err = pcall(function()
			local map = MapBuilder.build(campaignId)
			task.wait(0.3)
			say(campaignId .. ":")
			local t = newTally()
			tallyInto(t, map.Folder, true)
			tallyInto(totals, map.Folder, true)
			reportTally("parts", t, MAX_MAP_PLASTIC)
			if map.Water and map.Water.Part then
				local w = map.Water.Part
				say(string.format("  water plane %s %s, transparency %s, reflectance %s", w.Material.Name, rgb(w.Color), num(w.Transparency), num(w.Reflectance)))
			end
			lightsReport("lights", map.Folder)
			terrainReport()
			lightingSnapshot("dusk (act I)")
			local presets = map.Lighting
			StageLighting.apply(StageLighting.blend(presets.Start, presets.End, 0.4))
			lightingSnapshot("act III")
			StageLighting.apply(presets.End)
			lightingSnapshot("night (act VI)")
			local campaign = Campaigns.get(campaignId)
			local weather = (campaign and campaign.Weather) or "Rain"
			StageLighting.apply(StageLighting.storm(StageLighting.blend(presets.Start, presets.End, 0.2), weather))
			lightingSnapshot("act II " .. weather)
			StageLighting.apply(StageLighting.blackout(StageLighting.blend(presets.Start, presets.End, 0.4)))
			lightingSnapshot("act III blackout")
			map.Folder:Destroy()
			workspace.Terrain:Clear()
		end)
		if not ok then
			fail(campaignId .. " errored: " .. tostring(err))
		end
	end
	say("All three maps:")
	reportTally("parts", totals)

	-- Models: weapons, props, kits and infected gear as the game colours them.
	local okAssets, errAssets = pcall(function()
		local AssetLoader = require(systems.AssetLoader) :: any
		AssetLoader.init()
		AssetLoader.waitForUploads(120)
		local groups = { Weapons = newTally(), Props = newTally(), Kits = newTally(), Gear = newTally() }
		local all = newTally()
		local uploaded, fallback = 0, 0
		local props = { Beacon = true, SupplyCache = true, RadioSet = true, JournalNote = true, Pustule = true, TraumaStation = true, MedPack = true, Tripwire = true, Flare = true, AmmoCrate = true, SandbagWall = true, EvacBoat = true, Chopper = true, Frag = true, PipeBomb = true, Flashbang = true, Molotov = true }
		for _, model in (ReplicatedStorage:FindFirstChild("Assets") :: Instance):GetChildren() do
			local name = model.Name
			local group = if string.match(name, "^Kit_") then "Kits" elseif string.match(name, "^Inf_") or string.match(name, "^Boss_") then "Gear" elseif props[name] then "Props" else "Weapons"
			tallyInto(groups[group], model)
			tallyInto(all, model)
			if model:GetAttribute("Source") == "uploaded" then
				uploaded += 1
			else
				fallback += 1
			end
		end
		say(string.format("Models (%d uploaded, %d stand-ins):", uploaded, fallback))
		for _, group in { "Weapons", "Props", "Kits", "Gear" } do
			if groups[group].Count > 0 then
				reportTally(group, groups[group])
			end
		end
		reportTally("all models", all, nil, MAX_MODEL_SMOOTH)
	end)
	if not okAssets then
		fail("models errored: " .. tostring(errAssets))
	end

	-- An NPC rig as NpcFactory builds it.
	local okNpc, errNpc = pcall(function()
		local NpcFactory = require(systems.NpcFactory) :: any
		local rig = NpcFactory.create("LookProbe", { Skin = Color3.fromRGB(120, 130, 110), Shirt = Color3.fromRGB(70, 66, 60), Pants = Color3.fromRGB(50, 52, 58) }, { CollisionGroup = "Default", ZombieEyes = Color3.fromRGB(255, 200, 120) })
		local byPart = {}
		for _, p in rig:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
				table.insert(byPart, p.Name .. " " .. p.Material.Name)
			end
		end
		table.sort(byPart)
		say("NPC rig: " .. table.concat(byPart, ", "))
		rig:Destroy()
	end)
	if not okNpc then
		fail("NPC errored: " .. tostring(errNpc))
	end
elseif isLobby then
	-- Luau Execution servers don't run the place's scripts: build the lobby the way Main does.
	local lobby = workspace:FindFirstChild("Lobby")
	if not lobby then
		local LobbyMap = require(systems.LobbyMap) :: any
		lobby = LobbyMap.build().Folder
	end
	if lobby then
		task.wait(1)
		say("Lobby:")
		local t = newTally()
		tallyInto(t, lobby)
		reportTally("parts", t, MAX_MAP_PLASTIC)
		lightsReport("lights", lobby)
		terrainReport()
		lightingSnapshot("lobby night")
	else
		fail("the lobby wasn't built")
	end
else
	fail("neither the match nor the lobby place")
end

for _, line in lines do
	print(line)
end
if #failures > 0 then
	return "FAILED (" .. #failures .. "):\n" .. table.concat(failures, "\n")
end
return "ok"
