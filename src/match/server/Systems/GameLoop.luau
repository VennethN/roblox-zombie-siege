-- The match: lobby → (prep → wave) × 10 → extraction → results → lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Waves = require(Shared.Config.Waves)
local Zombies = require(Shared.Config.Zombies)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)

local GameLoop = {}

local ctx: any
local matchToken = 0
local pendingSpawns = 0
local result: { Victory: boolean, Reason: string }? = nil
local rng = Random.new()

local function now(): number
	return GameState.now()
end

local function updateRemaining()
	GameState.set("ZombiesRemaining", pendingSpawns + ctx.Zombies.count())
end

function GameLoop.onZombieDied(_entry)
	updateRemaining()
end

local function endMatch(victory: boolean, reason: string)
	if result then
		return
	end
	result = { Victory = victory, Reason = reason }
	matchToken += 1
end

function GameLoop.onCoreDestroyed()
	local phase = GameState.get("Phase")
	if phase == "Prep" or phase == "Wave" then
		endMatch(false, "The core was destroyed.")
	end
end

local function playerCount(): number
	return math.max(1, #Players:GetPlayers())
end

local function allReady(): boolean
	local players = Players:GetPlayers()
	if #players == 0 then
		return false
	end
	for _, player in players do
		if player:GetAttribute("Ready") ~= true then
			return false
		end
	end
	return true
end

local function anyReady(): boolean
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Ready") == true then
			return true
		end
	end
	return false
end

local function clearReady()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Ready", false)
	end
end

---------------------------------------------------------------------------------------------------
-- Extraction chopper

local chopper: Model?
local chopperFlight: { From: CFrame, To: CFrame, Start: number, Duration: number }? = nil
local rotorOffsets: { [BasePart]: { Offset: CFrame, Tail: boolean } } = {}
local rotorAngle = 0

local function spawnChopper(cf: CFrame)
	if chopper then
		chopper:Destroy()
	end
	local model = ctx.Assets.placeProp("Chopper", cf, workspace)
	chopper = model
	rotorOffsets = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			local key = string.gsub(part.Name, "[%._]%d+$", "")
			if string.sub(key, -9) == "TailRotor" then
				rotorOffsets[part] = { Offset = cf:ToObjectSpace(part.CFrame), Tail = true }
			elseif string.sub(key, -5) == "Rotor" then
				rotorOffsets[part] = { Offset = cf:ToObjectSpace(part.CFrame), Tail = false }
			end
		end
	end
end

local function flyChopper(to: CFrame, duration: number)
	if chopper then
		chopperFlight = { From = chopper:GetPivot(), To = to, Start = os.clock(), Duration = duration }
	end
end

local function removeChopper()
	if chopper then
		chopper:Destroy()
	end
	chopper = nil
	chopperFlight = nil
end

RunService.Heartbeat:Connect(function(dt)
	local model = chopper
	if not model then
		return
	end
	local pivot = model:GetPivot()
	local flight = chopperFlight
	if flight then
		local alpha = math.clamp((os.clock() - flight.Start) / flight.Duration, 0, 1)
		local eased = (1 - math.cos(alpha * math.pi)) / 2
		pivot = flight.From:Lerp(flight.To, eased)
		model:PivotTo(pivot)
		if alpha >= 1 then
			chopperFlight = nil
		end
	end
	rotorAngle += dt * 25
	for part, info in rotorOffsets do
		if part.Parent then
			local offset = info.Offset
			local spin = if info.Tail then CFrame.Angles(rotorAngle * 1.5, 0, 0) else CFrame.Angles(0, rotorAngle, 0)
			part.CFrame = pivot * CFrame.new(offset.Position) * spin * offset.Rotation
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Phases

local function lobby()
	matchToken += 1
	result = nil
	clearReady()
	GameState.setPhase("Lobby")
	GameState.set("Wave", 0)
	GameState.set("TotalWaves", Config.TotalWaves)
	GameState.set("ZombiesRemaining", 0)
	GameState.set("BossWave", false)
	while true do
		while not anyReady() do
			GameState.set("PhaseEndsAt", 0)
			task.wait(0.25)
		end
		local deadline = now() + Config.LobbyCountdown
		GameState.set("PhaseEndsAt", deadline)
		local cancelled = false
		while now() < deadline do
			if not anyReady() then
				cancelled = true
				break
			end
			if allReady() and deadline - now() > Config.AllReadyCountdown then
				deadline = now() + Config.AllReadyCountdown
				GameState.set("PhaseEndsAt", deadline)
			end
			task.wait(0.1)
		end
		if not cancelled then
			return
		end
	end
end

local function prep(token: number, wave: number): boolean
	clearReady()
	local duration = if wave == 1 then Config.FirstPrepTime else Config.PrepTime
	GameState.setPhase("Prep", duration)
	GameState.set("Wave", wave)
	GameState.set("BossWave", Waves[wave].Boss == true)
	local text = if Waves[wave].Boss then string.format("Boss wave %d incoming!", wave) else string.format("Wave %d incoming", wave)
	GameState.notifyAll(text .. " — hire defenders at the glowing pads (G).", Color3.fromRGB(255, 230, 150), 4)
	local deadline = now() + duration
	while now() < deadline do
		if token ~= matchToken then
			return false
		end
		if allReady() and deadline - now() > 3 then
			deadline = now() + 3
			GameState.set("PhaseEndsAt", deadline)
		end
		task.wait(0.1)
	end
	return token == matchToken
end

local function waveCounts(wave: number): { { Type: string, Count: number, Interval: number } }
	local scale = 1 + (playerCount() - 1) * Config.ExtraPlayerCountScale
	local groups = {}
	for _, group in Waves[wave].Groups do
		local count = if group.Fixed then group.Count else math.max(1, math.floor(group.Count * scale + 0.5))
		table.insert(groups, { Type = group.Type, Count = count, Interval = group.Interval })
	end
	return groups
end

local function healthMultiplier(wave: number, typeName: string): number
	local multiplier = 1 + (wave - 1) * Config.WaveHealthGrowth
	if Zombies[typeName] and Zombies[typeName].Boss then
		multiplier *= 1 + (playerCount() - 1) * Config.ExtraPlayerBossHealthScale
	end
	return multiplier
end

local laneCursor = 0
local function nextLane(): number
	laneCursor += 1
	if rng:NextNumber() < 0.35 then
		return rng:NextInteger(1, #ctx.Map.Lanes)
	end
	return (laneCursor % #ctx.Map.Lanes) + 1
end

local function runWave(token: number, wave: number): boolean
	GameState.setPhase("Wave")
	local isBoss = Waves[wave].Boss == true
	GameState.notifyAll(if isBoss then string.format("BOSS WAVE %d", wave) else string.format("WAVE %d", wave), if isBoss then Color3.fromRGB(255, 90, 70) else Color3.fromRGB(255, 255, 255), 3)
	local groups = waveCounts(wave)
	pendingSpawns = 0
	for _, group in groups do
		pendingSpawns += group.Count
	end
	updateRemaining()
	local spawnerDone = false
	task.spawn(function()
		for _, group in groups do
			for _ = 1, group.Count do
				while ctx.Zombies.count() >= Config.MaxZombiesAlive and token == matchToken do
					task.wait(0.25)
				end
				if token ~= matchToken then
					return
				end
				ctx.Zombies.spawn(group.Type, nextLane(), healthMultiplier(wave, group.Type))
				pendingSpawns -= 1
				updateRemaining()
				task.wait(group.Interval)
			end
		end
		spawnerDone = true
	end)
	while not (spawnerDone and ctx.Zombies.count() == 0) do
		if token ~= matchToken then
			return false
		end
		task.wait(0.2)
	end
	for _, player in Players:GetPlayers() do
		ctx.Players.addCoins(player, Config.WaveClearBonus)
	end
	GameState.notifyAll(string.format("Wave %d cleared! +%d coins", wave, Config.WaveClearBonus), Color3.fromRGB(140, 255, 160), 3)
	return true
end

local function extraction(token: number)
	GameState.setPhase("Extraction", Config.ExtractionDuration)
	GameState.set("ZombiesRemaining", 0)
	GameState.notifyAll("The chopper is coming! Get to the landing zone south of the base!", Color3.fromRGB(255, 220, 90), 5)
	ctx.Map.openSouthGate()
	local rest = CFrame.new(ctx.Map.ChopperRestPosition)
	spawnChopper(rest + Vector3.new(0, 140, 420))
	flyChopper(rest + Vector3.new(0, 18, 0), Config.ExtractionDuration * 0.6)
	task.delay(Config.ExtractionDuration * 0.6, function()
		if token == matchToken then
			flyChopper(rest, Config.ExtractionDuration * 0.4 - 1)
		end
	end)
	local deadline = now() + Config.ExtractionDuration
	local nextSpawn = 0
	local multiplier = 1 + (Config.TotalWaves - 1) * Config.WaveHealthGrowth
	while now() < deadline do
		if token ~= matchToken then
			return
		end
		if os.clock() >= nextSpawn and ctx.Zombies.count() < Config.MaxZombiesAlive then
			nextSpawn = os.clock() + Config.ExtractionSpawnInterval / math.sqrt(playerCount())
			local typeName = Waves.Extraction[rng:NextInteger(1, #Waves.Extraction)]
			ctx.Zombies.spawn(typeName, nextLane(), multiplier)
		end
		task.wait(0.1)
	end
	local extracted = {}
	for _, target in ctx.Players.activeTargets() do
		if Util.flat(target.Root.Position - ctx.Map.LandingZone).Magnitude <= Config.LandingZoneRadius + 2 then
			table.insert(extracted, target.Player)
		end
	end
	if #extracted == 0 then
		endMatch(false, "Nobody reached the chopper in time.")
		return
	end
	for _, player in extracted do
		ctx.Players.setVictoryPose(player)
	end
	flyChopper(rest + Vector3.new(0, 160, -500), 12)
	endMatch(true, string.format("%d of %d survivors extracted.", #extracted, #Players:GetPlayers()))
end

local function results()
	local r = result or { Victory = false, Reason = "" }
	GameState.setPhase(if r.Victory then "Victory" else "Defeat", Config.ResultsDuration)
	Remotes.get("MatchResult"):FireAllClients({
		Victory = r.Victory,
		Reason = r.Reason,
		Wave = GameState.get("Wave") or 0,
		Stats = ctx.Players.stats(),
	})
	task.wait(Config.ResultsDuration)
	ctx.Zombies.clearAll()
	ctx.Defenders.clearAll()
	ctx.Map.closeSouthGate()
	removeChopper()
	ctx.Core.reset()
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			player:LoadCharacterAsync()
		end)
	end
end

local function runMatch()
	matchToken += 1
	local token = matchToken
	result = nil
	ctx.Zombies.clearAll()
	ctx.Defenders.clearAll()
	ctx.Core.reset()
	ctx.Map.closeSouthGate()
	removeChopper()
	ctx.Players.resetForMatch()
	for wave = 1, Config.TotalWaves do
		if not prep(token, wave) then
			return
		end
		if not runWave(token, wave) then
			return
		end
	end
	if token == matchToken then
		extraction(token)
	end
end

function GameLoop.init(context)
	ctx = context
	GameState.setPhase("Loading")
end

function GameLoop.start()
	task.spawn(function()
		while true do
			lobby()
			runMatch()
			if not result then
				endMatch(false, "The match ended.")
			end
			results()
		end
	end)
end

return GameLoop
