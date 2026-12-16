-- Dumps the built match map (parts, lights, lighting) for an offline render with
-- blender/scripts/render_map.py. STAGE picks the stage (an id from Config.Stages); to dump another
-- stage, change it or substitute the line, e.g.
--   sed 's/^local STAGE = .*/local STAGE = "Dockyard"/' tests/dump_map.luau > /tmp/dump.luau
local STAGE = "Outpost"
local ctx = require(game.ServerScriptService.Server.Systems.Bootstrap).start({ StartLoop = false, Stage = STAGE })
local Lighting = game:GetService("Lighting")
local function r(n) return math.floor(n * 100 + 0.5) / 100 end
local parts = {}
local lights = {}
for _, inst in workspace:GetDescendants() do
	if inst:IsA("BasePart") and not inst:IsA("Terrain") and inst.Transparency < 0.98 and inst.Name ~= "Boundary" then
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
				local kind = light.ClassName
				local face = if light:IsA("SpotLight") or light:IsA("SurfaceLight") then (light :: any).Face.Name else ""
				local angle = if light:IsA("SpotLight") or light:IsA("SurfaceLight") then (light :: any).Angle else 0
				table.insert(lights, { kind, r(x), r(y), r(z), math.floor(lc.R * 255), math.floor(lc.G * 255), math.floor(lc.B * 255), r((light :: any).Range), r(light.Brightness), face, angle, r(r02), r(r12), r(r22), r(r01), r(r11), r(r21) })
			end
		end
	end
end
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
local lighting = {
	ClockTime = Lighting.ClockTime,
	Brightness = Lighting.Brightness,
	Ambient = { Lighting.Ambient.R, Lighting.Ambient.G, Lighting.Ambient.B },
	OutdoorAmbient = { Lighting.OutdoorAmbient.R, Lighting.OutdoorAmbient.G, Lighting.OutdoorAmbient.B },
	Atmosphere = atmosphere and { Density = atmosphere.Density, Color = { atmosphere.Color.R, atmosphere.Color.G, atmosphere.Color.B }, Decay = { atmosphere.Decay.R, atmosphere.Decay.G, atmosphere.Decay.B }, Haze = atmosphere.Haze, Glare = atmosphere.Glare } or nil,
}
local http = game:GetService("HttpService")
local lanes = {}
for _, lane in ctx.Map.Lanes do
	local points = {}
	for _, point in lane.Points do
		table.insert(points, { r(point.X), r(point.Y), r(point.Z) })
	end
	table.insert(lanes, { name = lane.Name, points = points })
end
return http:JSONEncode({ stage = ctx.Map.StageId, parts = parts, lights = lights, lighting = lighting, lanes = lanes, count = #parts })
