-- Drives a run (docs/DESIGN.md "A run"): insertion, six acts at the map's six beacons, rounds and waves,
-- drafts, supply rounds, the dark rising and the Stalker, the act threats, the boss, the evac, results,
-- retry. Everything clients show comes from GameState attributes:
--   Phase ("Waiting", "Travel", "Wave", "Break", "Supply", "Boss", "EvacCall", "Surge", "Boarding",
--   "Results"), PhaseEndsAt, Act, ActName, Round, TotalRounds, Wave, WavesInRound, Killed, Quota, Alive,
--   Campaign, Difficulty, Modifiers, Threat, NeglectEnds, Stalker, Result, Route (site names, "|"-separated).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Run = require(Shared.Config.Run)
local Difficulties = require(Shared.Config.Difficulties)
local Classes = require(Shared.Config.Classes)
local Places = require(Shared.Config.Places)
local Campaigns = require(Shared.Config.Campaigns)
local Remotes = require(Shared.Remotes)
local GameState = require(script.Parent.GameState)
local PlayerStats = require(script.Parent.PlayerStats)
local StageLighting = require(script.Parent.StageLighting)

local RunDirector = {}

local ctx: any
local state = {
	Act = 0,
	Round = 0,
	WaveInRun = 0,
	InProgress = false,
	Threats = {} :: { [string]: boolean },
	Modifiers = {} :: { string },
	Difficulty = "Survivor",
	Campaign = "",
	Wiped = false,
	Extracted = {} :: { Model },
}
local retryVotes: { [Player]: boolean } = {}
local cleanups: { () -> () } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------------------------------------------
-- Queries other systems use (ctx.Run)

function RunDirector.act(): number
	return state.Act
end

function RunDirector.round(): number
	return state.Round
end

function RunDirector.inProgress(): boolean
	return state.InProgress
end

function RunDirector.hasModifier(id: string): boolean
	return table.find(state.Modifiers, id) ~= nil
end

function RunDirector.threatActive(name: string): boolean
	return state.Threats[name] == true
end

function RunDirector.difficulty(): any
	return (Difficulties.get(state.Difficulty))
end

---------------------------------------------------------------------------------------------------
-- Helpers

local function difficulty(): any
	return (Difficulties.get(state.Difficulty))
end

local function squadOwners(): { any }
	local out = {}
	for _, player in ctx.Squad.players() do
		table.insert(out, player)
	end
	for _, bot in ctx.Squad.bots() do
		table.insert(out, bot)
	end
	return out
end

local function costScale(): number
	return Run.squadScale(ctx.Squad.size())
end

local function banner(title: string, subtitle: string?, color: Color3?)
	Remotes.get("Banner"):FireAllClients(title, subtitle, color)
end

local function setPhase(phase: string, duration: number?)
	GameState.setPhase(phase, duration)
end

-- Tests run a squad of bots only (cloud test servers have no players).
RunDirector.AllowBotsOnly = false

-- True when nobody in the squad is standing (everyone downed or dead).
local function wiped(): boolean
	if #ctx.Squad.players() == 0 and not RunDirector.AllowBotsOnly then
		return true
	end
	return #ctx.Squad.standing() == 0
end

local wipeSince: number? = nil
local function checkWipe(): boolean
	if state.Wiped then
		return true
	end
	if wiped() then
		wipeSince = wipeSince or now()
		if now() - (wipeSince :: number) >= 1.5 then
			state.Wiped = true
		end
	else
		wipeSince = nil
	end
	return state.Wiped
end

-- Waits until `done()` is true, the timeout passes or the squad is wiped. Returns "Done", "Timeout" or
-- "Wiped".
local function waitFor(done: () -> boolean, timeout: number?): string
	local deadline = if timeout then os.clock() + timeout else math.huge
	while true do
		if checkWipe() then
			return "Wiped"
		end
		if done() then
			return "Done"
		end
		if os.clock() >= deadline then
			return "Timeout"
		end
		task.wait(0.25)
	end
end

local function aliveCap(): number
	local d = difficulty()
	local players = #ctx.Squad.players() + #ctx.Squad.bots()
	local cap = d.AliveCap + d.AliveCapPerPlayer * math.max(0, players - 1) + 2 * math.max(0, state.Act - 1)
	if RunDirector.hasModifier("Horde") then
		cap *= 1.5
	end
	if RunDirector.hasModifier("Titans") then
		cap *= 0.5
	end
	return math.max(6, math.floor(cap))
end

local function waveSpec(quotaScale: number?): { [string]: any }
	local d = difficulty()
	local size = ctx.Squad.size()
	local quota = (Run.QuotaBase + Run.QuotaPerWave * state.WaveInRun) * (1 + Run.QuotaPerExtraPlayer * (size - 1))
	if RunDirector.hasModifier("Titans") then
		quota *= 0.5
	end
	quota *= quotaScale or 1
	local pool = {}
	for kind, weight in Run.Pools[math.clamp(state.Act, 1, 6)] do
		local enemy = ctx.Enemies and ctx.Enemies[kind]
		if enemy and enemy.HardOnly and not d.HardOnly then
			continue
		end
		pool[kind] = weight
	end
	return {
		Quota = math.max(5, math.floor(quota)),
		AliveCap = aliveCap(),
		Pool = pool,
		HealthScale = d.Health * (if RunDirector.hasModifier("Titans") then 2 else 1),
		DamageScale = d.Damage,
		Act = math.clamp(state.Act, 1, 6),
		Threats = table.clone(state.Threats),
	}
end

local function publishWave()
	local killed, quota, alive = ctx.Infected.waveState()
	GameState.set("Killed", killed)
	GameState.set("Quota", quota)
	GameState.set("Alive", alive)
end

---------------------------------------------------------------------------------------------------
-- Lighting: the map's dusk look darkens towards its night look act by act; threats lay their own look
-- over the act's.

local look: any = nil -- the preset the lighting is at (or tweening to)

local function actLook(map: any, act: number): any
	local lighting = map and map.Lighting
	if not (lighting and lighting.Start and lighting.End) then
		return nil
	end
	return StageLighting.blend(lighting.Start, lighting.End, math.clamp((act - 1) / 5, 0, 1))
end

local function lightTo(target: any, seconds: number)
	if not target then
		return
	end
	if look and seconds > 0 then
		StageLighting.tween(look, target, seconds)
	else
		StageLighting.apply(target)
	end
	look = target
end

---------------------------------------------------------------------------------------------------
-- Threats

local function clearThreats()
	for _, cleanup in cleanups do
		pcall(cleanup)
	end
	cleanups = {}
	state.Threats = {}
	GameState.set("Threat", nil)
	ctx.Beacons.powerFail(false)
end

-- Lifts everything tagged Floating (moored boats) with the water plane while the tide moves.
local function rideTide(map: any, water: BasePart): () -> ()
	local riders = {}
	for _, inst in CollectionService:GetTagged("Floating") do
		if map.Folder and inst:IsDescendantOf(map.Folder) then
			if inst:IsA("Model") then
				table.insert(riders, { Inst = inst, Base = inst:GetPivot() })
			elseif inst:IsA("BasePart") then
				table.insert(riders, { Inst = inst, Base = inst.CFrame })
			end
		end
	end
	local baseY = water.Position.Y
	local lastY = baseY
	local clock = 0
	local connection = RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if clock < 0.1 then
			return
		end
		clock = 0
		local y = water.Position.Y
		if math.abs(y - lastY) < 0.01 then
			return
		end
		lastY = y
		local lift = Vector3.new(0, y - baseY, 0)
		for _, rider in riders do
			if rider.Inst.Parent then
				if rider.Inst:IsA("Model") then
					rider.Inst:PivotTo(rider.Base + lift)
				else
					rider.Inst.CFrame = rider.Base + lift
				end
			end
		end
	end)
	return function()
		connection:Disconnect()
	end
end

local function weatherThreat(map: any)
	local campaign = Campaigns.get(map.CampaignId)
	local weather = map.Weather or (campaign and campaign.Weather) or "Rain"
	GameState.set("Threat", weather)
	ctx.Story.radio("Weather", nil, true)
	-- The storm look and heavier rain, snow or spores for the act.
	local calm = actLook(map, state.Act) or look
	if calm then
		lightTo(StageLighting.storm(calm, weather), 12)
	end
	StageLighting.setWeather(2.5)
	table.insert(cleanups, function()
		StageLighting.setWeather(1)
		lightTo(actLook(map, state.Act), 15)
	end)
	if weather == "Rain" and map.Water and map.Water.Part then
		-- Rising tide: the flood plane climbs over the act and drains afterwards; moored boats ride it.
		local part = map.Water.Part :: BasePart
		local low = part.CFrame
		local high = low + Vector3.new(0, (map.Water.HighY or low.Y + 3) - (map.Water.LowY or low.Y), 0)
		local stopRiding = rideTide(map, part)
		TweenService:Create(part, TweenInfo.new(60, Enum.EasingStyle.Sine), { CFrame = high }):Play()
		table.insert(cleanups, function()
			TweenService:Create(part, TweenInfo.new(20, Enum.EasingStyle.Sine), { CFrame = low }):Play()
			task.delay(21, stopRiding)
		end)
	elseif weather == "Snow" then
		-- Whiteout: the storm look thickens the air; clients add the snow blind.
		ctx.Fx("Whiteout", { On = true })
		table.insert(cleanups, function()
			ctx.Fx("Whiteout", { On = false })
		end)
	else
		-- Spore drift: slow clouds wander through the circle; breathing them is like gas.
		local site = ctx.Beacons.activeSite()
		if site then
			local clouds = {}
			local folder = Instance.new("Folder")
			folder.Name = "SporeClouds"
			folder.Parent = workspace
			for i = 1, 3 do
				local cloud = Instance.new("Part")
				cloud.Name = "SporeCloud"
				cloud.Shape = Enum.PartType.Ball
				cloud.Size = Vector3.new(18, 18, 18)
				cloud.Anchored = true
				cloud.CanCollide = false
				cloud.CanQuery = false
				cloud.CanTouch = false
				cloud.Transparency = 0.86
				cloud.Material = Enum.Material.ForceField
				cloud.Color = Color3.fromRGB(170, 200, 90)
				local angle = i * 2.1
				cloud.Position = site.Beacon.Position + Vector3.new(math.cos(angle) * 30, 4, math.sin(angle) * 30)
				cloud.Parent = folder
				table.insert(clouds, { Part = cloud, Angle = angle, Speed = 0.12 + i * 0.03 })
			end
			local running = true
			task.spawn(function()
				while running do
					for _, c in clouds do
						c.Angle += c.Speed * 0.25
						local r = site.Radius * (0.35 + 0.3 * math.sin(c.Angle * 1.7))
						c.Part.Position = site.Beacon.Position + Vector3.new(math.cos(c.Angle) * r, 4, math.sin(c.Angle) * r)
						for _, member in ctx.Squad.targets() do
							local root = member:FindFirstChild("HumanoidRootPart") :: BasePart?
							if root and (root.Position - c.Part.Position).Magnitude < 9 then
								ctx.Health.addGas(member, 0.6)
							end
						end
					end
					task.wait(0.25)
				end
			end)
			table.insert(cleanups, function()
				running = false
				folder:Destroy()
			end)
		end
	end
end

local function startThreat(map: any)
	local threat = Run.Acts[state.Act] and Run.Acts[state.Act].Threat
	if not threat then
		return
	end
	if threat == "Weather" then
		weatherThreat(map)
	elseif threat == "PowerFail" then
		GameState.set("Threat", "PowerFail")
		task.delay(25, function()
			if state.Act == 3 and state.InProgress then
				ctx.Beacons.powerFail(true)
				ctx.Story.radio("PowerFail", nil, true)
				local lit = actLook(map, 3) or look
				if lit then
					lightTo(StageLighting.blackout(lit), 4)
				end
				table.insert(cleanups, function()
					lightTo(actLook(map, state.Act), 8)
				end)
			end
		end)
	else
		state.Threats[threat] = true
		GameState.set("Threat", threat)
	end
end

---------------------------------------------------------------------------------------------------
-- Steps

local function respawnDead(map: any, site: any)
	if not difficulty().Respawns then
		return
	end
	for _, player in ctx.Squad.players() do
		local character = player.Character
		if not character or not ctx.Health.isAlive(character) then
			local cf = site and (site.Beacon * CFrame.new(math.random(-6, 6), 0, math.random(4, 10))) or map.PlayerSpawns[1]
			task.spawn(ctx.Players.spawn, player, cf, false, true)
		end
	end
	ctx.Bots.respawnDead(site and site.Beacon.Position or map.PlayerSpawns[1].Position)
end

-- Arms the next beacon and waits until it is powered, with the dark rising if the squad dawdles.
local function waitForBeacon(map: any, siteIndex: number, cost: number, neglect: number): string
	local site = map.Sites[siteIndex]
	local powered = false
	ctx.Beacons.arm(site.Id, cost, function()
		powered = true
	end)
	ctx.Infected.setSite(nil)
	ctx.Infected.setTrickle(Run.TrickleBetweenActs * (if state.Act >= 3 then 1.5 else 1))
	setPhase("Travel", neglect)
	GameState.set("NeglectEnds", now() + neglect)
	local warned = false
	local stalker = false
	while not powered do
		if checkWipe() then
			return "Wiped"
		end
		local left = (GameState.get("NeglectEnds") or 0) - now()
		if not warned and left <= Run.NeglectWarning then
			warned = true
			banner("THE DARK IS RISING", "Kindle the wardfire at " .. site.Name, Color3.fromRGB(220, 90, 70))
			ctx.Story.radio("DarkRising", nil, false)
			ctx.Fx("DarkWarning", {})
		end
		if not stalker and left <= 0 then
			stalker = true
			GameState.set("Stalker", true)
			ctx.Beacons.setCost(cost * Run.StalkerCostMultiplier)
			local targets = ctx.Squad.standing()
			local near = if #targets > 0 then (targets[1]:GetPivot().Position) else site.Beacon.Position
			ctx.Infected.spawnStalker(near)
			ctx.Story.radio("Stalker", nil, false)
			banner("THE PALE KNIGHT", "It hunts you until the wardfire burns", Color3.fromRGB(200, 40, 40))
		end
		task.wait(0.25)
	end
	ctx.Infected.setTrickle(0)
	if stalker then
		ctx.Infected.removeStalker()
		GameState.set("Stalker", false)
	end
	GameState.set("NeglectEnds", nil)
	return "Done"
end

local function supplyRound(map: any): string
	ctx.Infected.stopWave()
	ctx.Infected.setTrickle(0)
	-- The cache can land outside the light: no infected come during a supply round, so neither does the
	-- Dark (it returns with the next wave).
	ctx.Beacons.setDark(false)
	local skipped = false
	ctx.Supply.open(map, Run.SupplyTime, function()
		skipped = true
	end)
	ctx.Story.radio("Supply", nil, true)
	banner("WAYFARER'S CACHE", "A cache has landed. Restock before the next push.", Color3.fromRGB(230, 200, 130))
	setPhase("Supply", Run.SupplyTime)
	local result = waitFor(function()
		return skipped
	end, Run.SupplyTime)
	ctx.Supply.close()
	ctx.Beacons.setDark(true)
	if result == "Wiped" then
		return "Wiped"
	end
	return "Done"
end

local function playWave(waveInRound: number, wavesInRound: number): string
	state.WaveInRun += 1
	GameState.set("Wave", waveInRound)
	GameState.set("WavesInRound", wavesInRound)
	local spec = waveSpec()
	ctx.Infected.startWave(spec)
	setPhase("Wave")
	ctx.Fx("WaveStart", { Act = state.Act })
	local result = waitFor(function()
		publishWave()
		local killed, quota = ctx.Infected.waveState()
		return killed >= quota
	end)
	publishWave()
	ctx.Infected.stopWave()
	return result
end

local function bossAct(map: any, site: any): string
	local defeated = false
	local shrouded = false
	local shroudPending = false -- a shroud rose and its wave has not started yet
	setPhase("Boss")
	ctx.Story.radio("BossIntro", nil, true)
	ctx.Boss.start(state.Campaign, site, {
		OnDefeated = function()
			defeated = true
		end,
		OnShroud = function()
			shrouded = true
			shroudPending = true
			ctx.Story.radio("BossShroud", nil, false)
		end,
		OnShroudBroken = function()
			shrouded = false
		end,
	})
	-- Waves keep coming while the boss lives (lighter than a normal act). Each shroud brings a heavier
	-- wave of its own; clearing that wave drops the shroud, as does destroying its three pustules.
	while not defeated do
		if checkWipe() then
			return "Wiped"
		end
		state.WaveInRun += 1
		local shroudWave = shroudPending
		shroudPending = false
		ctx.Infected.startWave(waveSpec(if shroudWave then 0.8 else 0.6))
		local result = waitFor(function()
			publishWave()
			local killed, quota = ctx.Infected.waveState()
			return defeated or shroudPending or killed >= quota
		end)
		if result == "Wiped" then
			return "Wiped"
		end
		if defeated or shroudPending then
			continue
		end
		if shroudWave and shrouded then
			ctx.Boss.dropShroud()
		end
		setPhase("Boss", 8)
		if waitFor(function()
			return defeated or shroudPending
		end, 8) == "Wiped" then
			return "Wiped"
		end
		setPhase("Boss")
	end
	ctx.Infected.stopWave()
	ctx.Story.radio("BossDefeated", nil, true)
	banner("IT FALLS", "Get to the speaking stone and call the escape", Color3.fromRGB(240, 220, 150))
	return "Done"
end

local function evac(map: any): string
	local called = false
	ctx.Evac.armRadio(map, Run.EvacCost * costScale(), function()
		called = true
	end)
	setPhase("EvacCall", Run.NeglectTime)
	GameState.set("NeglectEnds", now() + Run.NeglectTime)
	local stalker = false
	local result = waitFor(function()
		if not stalker and now() >= (GameState.get("NeglectEnds") or math.huge) then
			stalker = true
			GameState.set("Stalker", true)
			local targets = ctx.Squad.standing()
			ctx.Infected.spawnStalker(if #targets > 0 then targets[1]:GetPivot().Position else map.Evac.LandingZone)
			ctx.Story.radio("Stalker", nil, false)
		end
		return called
	end)
	GameState.set("NeglectEnds", nil)
	if result == "Wiped" then
		return "Wiped"
	end
	ctx.Story.radio("EvacCalled", nil, true)
	-- The final surge round the landing zone.
	local evacSite = {
		Id = "Evac",
		Name = "The Landing",
		Act = 6,
		Beacon = CFrame.new(map.Evac.LandingZone),
		Radius = (map.Evac.Radius or 20) * 2.5,
		Spawns = {},
	}
	local spawns = {}
	for _, point in map.RoamSpawns or {} do
		table.insert(spawns, point)
	end
	table.sort(spawns, function(a, b)
		return (a - map.Evac.LandingZone).Magnitude < (b - map.Evac.LandingZone).Magnitude
	end)
	for i = 1, math.min(14, #spawns) do
		table.insert(evacSite.Spawns, spawns[i])
	end
	if #evacSite.Spawns == 0 then
		evacSite.Spawns = map.Sites[6].Spawns
	end
	ctx.Infected.setSite(evacSite)
	local spec = waveSpec(20)
	spec.AliveCap = math.floor(spec.AliveCap * 1.5)
	ctx.Infected.startWave(spec)
	setPhase("Surge", Run.FinalSurgeTime + Run.EvacArriveTime)
	ctx.Fx("Alarm", { On = true })
	banner("HOLD ON", "The ship is coming. Survive.", Color3.fromRGB(240, 170, 80))
	local surgeEnd = os.clock() + Run.FinalSurgeTime
	result = waitFor(function()
		publishWave()
		return os.clock() >= surgeEnd
	end)
	if result == "Wiped" then
		return "Wiped"
	end
	ctx.Evac.arrive(map, Run.EvacArriveTime)
	ctx.Story.radio("EvacArrived", nil, true)
	setPhase("Boarding", Run.EvacBoardTime)
	banner("ALL ABOARD", "Stand in the landing circle", Color3.fromRGB(120, 220, 140))
	result = waitFor(function()
		return false
	end, Run.EvacBoardTime)
	if result == "Wiped" then
		return "Wiped"
	end
	state.Extracted = ctx.Evac.aboard(map)
	ctx.Evac.depart()
	ctx.Fx("Alarm", { On = false })
	ctx.Infected.stopWave()
	return if #state.Extracted > 0 then "Done" else "Wiped"
end

---------------------------------------------------------------------------------------------------
-- A whole run

local function runOnce(map: any): boolean
	state.Act = 0
	state.Round = 0
	state.WaveInRun = 0
	state.Wiped = false
	state.Extracted = {}
	state.InProgress = true
	wipeSince = nil
	GameState.set("Act", 0)
	GameState.set("Round", 0)
	GameState.set("TotalRounds", Run.roundsBefore(6))
	GameState.set("Result", nil)
	if RunDirector.hasModifier("DarkHours") then
		ctx.Beacons.allLampsOff()
	end
	look = nil
	StageLighting.setWeather(1)
	lightTo(actLook(map, 1), 0)
	-- Insertion
	for i, player in ctx.Squad.players() do
		local spawnCf = map.PlayerSpawns[((i - 1) % #map.PlayerSpawns) + 1]
		task.spawn(ctx.Players.spawn, player, spawnCf, true, false)
	end
	ctx.Bots.spawnAll(map.PlayerSpawns)
	task.wait(2)
	ctx.Story.radio("Intro", nil, true)
	ctx.Story.placeNotes(map, 1)
	local ok = waitForBeacon(map, 1, 0, Run.NeglectTime + 60)
	if ok == "Wiped" then
		return false
	end
	for act = 1, 6 do
		state.Act = act
		local site = map.Sites[act]
		GameState.set("Act", act)
		GameState.set("ActName", Run.ActNames[act])
		ctx.Story.setAct(act)
		ctx.Story.placeNotes(map, act)
		ctx.Story.radio("ActStart", act, true)
		local actTitle = GameState.get("ActTitle")
		banner("ACT " .. Run.ActNames[act], (actTitle or site.Name) :: string, Color3.fromRGB(240, 225, 190))
		ctx.Fx("ActStart", { Act = act })
		ctx.Infected.setSite(site)
		ctx.Beacons.setDark(true)
		respawnDead(map, site)
		-- The act's darker look, unless its threat (the Act II storm) brings a look of its own.
		local lookBefore = look
		startThreat(map)
		if look == lookBefore then
			lightTo(actLook(map, act), 25)
		end
		if act == 3 then
			for _, owner in squadOwners() do
				local classId = PlayerStats.classOf(owner)
				local class = classId and Classes.get(classId)
				if class then
					ctx.Weapons.setPrimary(owner, class.Signature)
				end
			end
			banner("SIGNATURE WEAPONS", "Your hero's weapon was upgraded", Color3.fromRGB(235, 190, 80))
		elseif act == 5 then
			for _, owner in squadOwners() do
				ctx.Perks.giveSignature(owner)
			end
		end
		for _, owner in squadOwners() do
			ctx.Perks.refresh(owner)
		end
		task.wait(Run.FirstWaveDelay)
		if act < 6 then
			local spec = Run.Acts[act]
			for roundInAct = 1, spec.Rounds do
				state.Round += 1
				GameState.set("Round", state.Round)
				if state.Round > 1 then
					ctx.Perks.openDraft(squadOwners(), if act >= 3 then 2 else 1)
				end
				for wave = 1, spec.Waves do
					if playWave(wave, spec.Waves) == "Wiped" then
						return false
					end
					if not (roundInAct == spec.Rounds and wave == spec.Waves) then
						setPhase("Break", Run.WaveBreak)
						if waitFor(function()
							return false
						end, Run.WaveBreak) == "Wiped" then
							return false
						end
					end
				end
				for _, owner in squadOwners() do
					-- Bots don't earn kill scrip, so they get a double round bonus to chip in at beacons.
					local isPlayer = typeof(owner) == "Instance" and owner:IsA("Player")
					ctx.Scrip.add(owner, Run.ScripPerRound * (if isPlayer then 1 else 2), "Round cleared")
				end
				if Run.SupplyAfterRounds[state.Round] then
					if supplyRound(map) == "Wiped" then
						return false
					end
				end
			end
			-- Act clear
			clearThreats()
			ctx.Beacons.dim()
			ctx.Story.radio("ActClear", act, true)
			banner("ACT " .. Run.ActNames[act] .. " CLEAR", "Next: " .. map.Sites[act + 1].Name, Color3.fromRGB(200, 220, 170))
			ctx.Fx("ActClear", { Act = act })
			local cost = Run.BeaconCost[act + 1] * costScale()
			if waitForBeacon(map, act + 1, cost, Run.NeglectTime) == "Wiped" then
				return false
			end
		else
			if bossAct(map, site) == "Wiped" then
				return false
			end
			clearThreats()
			ctx.Beacons.dim()
		end
	end
	return evac(map) == "Done"
end

local function awardAndReport(map: any, victory: boolean)
	local extracted: { [Player]: boolean } = {}
	for _, model in state.Extracted do
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			extracted[player] = true
		end
	end
	local d = difficulty()
	local modXP = 0
	for _, id in state.Modifiers do
		modXP += Difficulties.Modifiers[id].XP
	end
	local epilogue = ctx.Story.epilogue(victory)
	for _, player in ctx.Squad.players() do
		local classId = ctx.Players.classOf(player)
		local kills = ctx.Players.kills(player)
		local xp = kills * 5 + state.Round * 40 + state.Act * 100 + (if extracted[player] then 600 else 0)
		xp = math.floor(xp * d.XP * (1 + modXP))
		local level, up = 1, false
		if ctx.Data then
			level, up = ctx.Data.addXP(player, classId, xp)
			ctx.Data.recordRun(player, kills)
			if extracted[player] then
				ctx.Data.recordClear(player, state.Campaign, state.Difficulty)
			end
			task.spawn(ctx.Data.save, player)
		end
		Remotes.get("Results"):FireClient(player, {
			Victory = victory,
			Extracted = extracted[player] == true,
			Campaign = state.Campaign,
			Title = ctx.Story.story().Title,
			Difficulty = state.Difficulty,
			Act = state.Act,
			Round = state.Round,
			Kills = kills,
			XP = xp,
			Class = classId,
			Level = level,
			LevelUp = up,
			Epilogue = epilogue,
			Duration = Config.ResultsDuration,
		})
	end
end

local function resetRun(map: any)
	ctx.Fx("Alarm", { On = false })
	clearThreats()
	ctx.Infected.stopWave()
	ctx.Infected.clearAll()
	ctx.Infected.setTrickle(0)
	ctx.Boss.stop()
	ctx.Beacons.reset()
	ctx.Supply.close()
	ctx.Evac.reset()
	ctx.Abilities.clearDeployables()
	ctx.Perks.closeAll()
	ctx.Story.clearNotes()
	ctx.Players.resetKills()
	for _, owner in squadOwners() do
		PlayerStats.reset(owner)
		ctx.Scrip.reset(owner)
	end
	for _, player in Players:GetPlayers() do
		ctx.Players.despawn(player)
	end
	ctx.Bots.despawnAll()
	GameState.set("Stalker", false)
	GameState.set("NeglectEnds", nil)
end

local function waitForRetry(): boolean
	retryVotes = {}
	setPhase("Results", Config.ResultsDuration)
	local deadline = os.clock() + Config.ResultsDuration
	while os.clock() < deadline do
		local total, yes = 0, 0
		for _, player in Players:GetPlayers() do
			total += 1
			if retryVotes[player] then
				yes += 1
			end
		end
		GameState.set("RetryVotes", yes)
		if total > 0 and yes >= total then
			return true
		end
		if total == 0 then
			return false
		end
		task.wait(0.25)
	end
	return false
end

local function backToLobby()
	if Places.LobbyPlaceId == 0 then
		return false
	end
	local players = Players:GetPlayers()
	if #players == 0 then
		return true
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Places.LobbyPlaceId, players)
	end)
	if not ok then
		warn("[RunDirector] teleport to the lobby failed: " .. tostring(err))
	end
	return ok
end

function RunDirector.configure(campaign: string, difficultyId: string, modifiers: { string })
	state.Campaign = campaign
	state.Difficulty = difficultyId
	state.Modifiers = modifiers
	GameState.set("Campaign", campaign)
	GameState.set("Difficulty", difficultyId)
	GameState.set("Modifiers", table.concat(modifiers, ","))
end

-- Runs runs until the squad stops retrying.
function RunDirector.start(map: any)
	-- The six sites in order, for the briefing and the objective panel.
	local names = {}
	for _, site in map.Sites or {} do
		table.insert(names, site.Name)
	end
	GameState.set("Route", table.concat(names, "|"))
	task.spawn(function()
		while true do
			local victory = runOnce(map)
			state.InProgress = false
			if checkWipe() or not victory then
				ctx.Story.radio("Wipe", nil, false)
			end
			GameState.set("Result", if victory then "Victory" else "Defeat")
			ctx.Infected.stopWave()
			ctx.Perks.closeAll()
			ctx.Fx(if victory then "Victory" else "Defeat", {})
			awardAndReport(map, victory)
			local retry = waitForRetry()
			resetRun(map)
			if not retry and backToLobby() then
				break
			end
			task.wait(2)
		end
	end)
end

function RunDirector.init(context: any)
	ctx = context
	-- The radio reacts the first time someone in the squad goes down in a run.
	ctx.Health.Downed.Event:Connect(function()
		if state.InProgress then
			ctx.Story.radio("FirstDowned", nil, true)
		end
	end)
	Remotes.get("Retry").OnServerEvent:Connect(function(player)
		if GameState.get("Phase") == "Results" then
			retryVotes[player] = true
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		retryVotes[player] = nil
	end)
end

return RunDirector
