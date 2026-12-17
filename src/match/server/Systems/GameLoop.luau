-- The match: lobby → (prep → wave) × 10 → extraction → results → lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Cards = require(Shared.Config.Cards)
local Config = require(Shared.Config.Game)
local Difficulties = require(Shared.Config.Difficulties)
local Heroes = require(Shared.Config.Heroes)
local MatchLaunch = require(Shared.MatchLaunch)
local Places = require(Shared.Config.Places)
local Waves = require(Shared.Config.Waves)
local Zombies = require(Shared.Config.Zombies)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local StageLighting = require(script.Parent.StageLighting)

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

-- Squad size for difficulty scaling: players plus bots.
local function playerCount(): number
	return math.max(1, #Players:GetPlayers() + #ctx.Bots.all())
end

-- The squad sent from the lobby (nil when the match place was joined directly, e.g. in Studio).
local launch: MatchLaunch.Launch? = nil
local fillBots = true
local difficulty = Difficulties.get(nil)

local function setDifficulty(name: string?)
	local key
	difficulty, key = Difficulties.get(name)
	GameState.set("Difficulty", key)
	ctx.Zombies.DamageMultiplier = difficulty.ZombieDamage
	ctx.Zombies.CoinMultiplier = difficulty.CoinReward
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

local function humanHeroes(): { string }
	local list = {}
	for _, player in Players:GetPlayers() do
		local hero = ctx.Players.heroOf(player)
		if hero then
			table.insert(list, player:GetAttribute("Hero"))
		end
	end
	return list
end

-- Keeps the squad at full size with bots while "fill with bots" is on.
local function adjustBots()
	local wanted = MatchLaunch.botCount(fillBots, #Players:GetPlayers())
	local current = ctx.Bots.all()
	if #current > wanted then
		for i = #current, wanted + 1, -1 do
			ctx.Bots.remove(current[i])
		end
	elseif #current < wanted then
		local taken = humanHeroes()
		for _, bot in current do
			table.insert(taken, bot.HeroName)
		end
		for _, heroName in ctx.Bots.pickHeroes(wanted - #current, taken) do
			ctx.Bots.add(heroName)
		end
	end
	GameState.set("Bots", #ctx.Bots.all())
end

-- Waiting: squad members from the lobby arrive (up to WaitingTimeout), or, when the place was joined
-- directly, the first player (the host) chooses bots and starts.
local function waiting()
	matchToken += 1
	result = nil
	clearReady()
	GameState.setPhase("Waiting")
	GameState.set("Wave", 0)
	GameState.set("TotalWaves", Config.TotalWaves)
	GameState.set("ZombiesRemaining", 0)
	GameState.set("BossWave", false)
	while #Players:GetPlayers() == 0 do
		task.wait(0.25)
	end
	local first = Players:GetPlayers()[1]
	launch = MatchLaunch.decode(first:GetJoinData().TeleportData)
	if launch then
		local squad = launch :: MatchLaunch.Launch
		-- Players who joined before the launch data was read get their lobby hero now.
		for _, player in Players:GetPlayers() do
			local heroName = squad.Heroes[tostring(player.UserId)]
			if heroName and Heroes[heroName] and not ctx.Players.heroOf(player) then
				ctx.Players.selectHero(player, heroName)
			end
		end
		fillBots = squad.FillBots
		setDifficulty((squad :: any).Difficulty)
		GameState.set("Standalone", false)
		GameState.set("HostUserId", squad.HostUserId)
		GameState.set("FillBots", fillBots)
		GameState.set("ExpectedPlayers", #squad.Members)
		local deadline = now() + Config.WaitingTimeout
		GameState.set("PhaseEndsAt", deadline)
		while now() < deadline do
			local arrived = 0
			for _, userId in squad.Members do
				if Players:GetPlayerByUserId(userId) then
					arrived += 1
				end
			end
			if arrived >= #squad.Members then
				break
			end
			task.wait(0.25)
		end
		return
	end
	GameState.set("Standalone", true)
	GameState.set("FillBots", fillBots)
	setDifficulty(GameState.get("Difficulty"))
	GameState.set("ExpectedPlayers", 0)
	GameState.set("PhaseEndsAt", 0)
	local started = false
	local connection = Remotes.get("SquadAction").OnServerEvent:Connect(function(player, action)
		if GameState.get("Phase") ~= "Waiting" or player.UserId ~= GameState.get("HostUserId") then
			return
		end
		if action == "ToggleBots" then
			fillBots = not fillBots
			GameState.set("FillBots", fillBots)
		elseif action == "CycleDifficulty" then
			local index = table.find(Difficulties.Order, GameState.get("Difficulty")) or 0
			setDifficulty(Difficulties.Order[index % #Difficulties.Order + 1])
		elseif action == "Start" then
			started = true
		end
	end)
	while not started do
		local players = Players:GetPlayers()
		local host = GameState.get("HostUserId")
		if #players > 0 and not (host and Players:GetPlayerByUserId(host)) then
			GameState.set("HostUserId", players[1].UserId)
		end
		if #players > 0 and allReady() then
			started = true
		end
		task.wait(0.2)
	end
	connection:Disconnect()
end

-- Dusk at wave 1, deep night by the last wave: lighting for a point in the siege (0..1).
local currentLight: StageLighting.Preset? = nil
local function lightingAt(progress: number): StageLighting.Preset
	return StageLighting.blend(ctx.Map.Lighting.Start, ctx.Map.Lighting.End, math.clamp(progress, 0, 1))
end
local function moveLighting(progress: number, seconds: number)
	local target = lightingAt(progress)
	StageLighting.tween(currentLight or target, target, seconds)
	currentLight = target
end

local function prep(token: number, wave: number): boolean
	clearReady()
	moveLighting((wave - 1) / math.max(1, Config.TotalWaves - 1), 12)
	local duration = if wave == 1 then Config.FirstPrepTime else Config.PrepTime
	local cards = ctx.Cards.isCardWave(wave - 1)
	if cards then
		duration = math.max(duration, Cards.PickTime + 2)
		ctx.Cards.offerAll(wave - 1)
		GameState.notifyAll("Upgrade time! Pick a card.", Color3.fromRGB(200, 140, 255), 3)
	end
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
		if allReady() and not ctx.Cards.anyPending() and deadline - now() > 3 then
			deadline = now() + 3
			GameState.set("PhaseEndsAt", deadline)
		end
		task.wait(0.1)
	end
	ctx.Cards.autoPickAll()
	return token == matchToken
end

local function waveCounts(wave: number): { { Type: string, Count: number, Interval: number } }
	local scale = (1 + (playerCount() - 1) * Config.ExtraPlayerCountScale) * difficulty.ZombieCount
	local groups = {}
	local swarm = Waves[wave].Modifier == "Swarm"
	for _, group in Waves[wave].Groups do
		local runners = if swarm and group.Type == "Runner" then 2 else 1
		local count = if group.Fixed then group.Count else math.max(1, math.floor(group.Count * scale * runners + 0.5))
		table.insert(groups, { Type = group.Type, Count = count, Interval = group.Interval })
	end
	return groups
end

local function healthMultiplier(wave: number, typeName: string): number
	local multiplier = (1 + (wave - 1) * Config.WaveHealthGrowth) * difficulty.ZombieHealth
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

-- Special waves: lighting and power changes for the duration of a wave.
local mapLightsOff: { Light } = {}
local function startModifier(modifier: string?)
	GameState.set("WaveModifier", modifier)
	if not currentLight or not modifier then
		return
	end
	if modifier == "Fog" then
		StageLighting.tween(currentLight, StageLighting.foggy(currentLight), 6)
		GameState.notifyAll("A thick fog rolls in...", Color3.fromRGB(170, 200, 210), 3)
	elseif modifier == "Blackout" then
		StageLighting.tween(currentLight, StageLighting.blackout(currentLight), 2)
		for _, inst in ctx.Map.Folder:GetDescendants() do
			if inst:IsA("Light") and inst.Enabled then
				inst.Enabled = false
				table.insert(mapLightsOff, inst)
			end
		end
		GameState.fx("Alarm", {})
		GameState.notifyAll("POWER FAILURE — use your flashlights!", Color3.fromRGB(255, 80, 60), 4)
	elseif modifier == "Swarm" then
		GameState.notifyAll("Swarm incoming: runners everywhere!", Color3.fromRGB(255, 170, 60), 3)
	end
end

local function endModifier(modifier: string?)
	GameState.set("WaveModifier", nil)
	for _, light in mapLightsOff do
		if light.Parent then
			light.Enabled = true
		end
	end
	table.clear(mapLightsOff)
	if currentLight and (modifier == "Fog" or modifier == "Blackout") then
		local from = if modifier == "Fog" then StageLighting.foggy(currentLight) else StageLighting.blackout(currentLight)
		StageLighting.tween(from, currentLight, 4)
		if modifier == "Blackout" then
			GameState.notifyAll("Power restored.", Color3.fromRGB(140, 255, 160), 2.5)
		end
	end
end

local function runWave(token: number, wave: number): boolean
	GameState.setPhase("Wave")
	startModifier(Waves[wave].Modifier)
	ctx.Stats.resetWave()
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
			endModifier(Waves[wave].Modifier)
			return false
		end
		task.wait(0.2)
	end
	endModifier(Waves[wave].Modifier)
	for _, player in Players:GetPlayers() do
		ctx.Players.addCoins(player, Config.WaveClearBonus)
		ctx.Combat.refillReserve(ctx.Combat.actorForPlayer(player))
	end
	GameState.notifyAll(string.format("Wave %d cleared! +%d coins", wave, Config.WaveClearBonus), Color3.fromRGB(140, 255, 160), 3)
	return true
end

local function extraction(token: number)
	moveLighting(1.1, 8)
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
	-- Extraction zombies follow the difficulty too: tougher and more frequent on harder levels.
	local multiplier = (1 + (Config.TotalWaves - 1) * Config.WaveHealthGrowth) * difficulty.ZombieHealth
	while now() < deadline do
		if token ~= matchToken then
			return
		end
		if os.clock() >= nextSpawn and ctx.Zombies.count() < Config.MaxZombiesAlive then
			nextSpawn = os.clock() + Config.ExtractionSpawnInterval / (math.sqrt(playerCount()) * difficulty.ZombieCount)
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
	ctx.Bots.setVictoryPoses(ctx.Map.LandingZone, Config.LandingZoneRadius + 2)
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
	ctx.Cards.clear()
	ctx.Zombies.clearAll()
	ctx.Defenders.clearAll()
	ctx.Deployables.clearAll()
	ctx.Bots.clearAll()
	ctx.Map.closeSouthGate()
	removeChopper()
	ctx.Core.reset()
	if Places.LobbyPlaceId ~= 0 and not RunService:IsStudio() then
		local players = Players:GetPlayers()
		if #players > 0 then
			local ok, err = pcall(function()
				TeleportService:TeleportAsync(Places.LobbyPlaceId, players)
			end)
			if ok then
				return
			end
			warn("[GameLoop] Teleport back to the lobby failed: " .. tostring(err))
		end
	end
	-- No lobby to go back to: play again here, starting from the deploy screen.
	ctx.Stats.resetAll()
	ctx.Deploy.undeployAll()
end

local function runMatch()
	matchToken += 1
	local token = matchToken
	result = nil
	ctx.Zombies.clearAll()
	ctx.Defenders.clearAll()
	ctx.Deployables.clearAll()
	ctx.Core.reset()
	ctx.Map.closeSouthGate()
	removeChopper()
	currentLight = lightingAt(0)
	StageLighting.apply(currentLight)
	ctx.Stats.resetAll()
	ctx.Bots.clearAll()
	ctx.Players.resetForMatch(if launch then (launch :: MatchLaunch.Launch).Heroes else nil)
	adjustBots()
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
	-- Keep the squad full with bots when someone leaves or rejoins mid-match.
	local function onSquadChange()
		local phase = GameState.get("Phase")
		if phase == "Prep" or phase == "Wave" or phase == "Extraction" then
			task.defer(adjustBots)
		end
	end
	Players.PlayerAdded:Connect(function(player)
		local squad = launch
		local heroName = squad and squad.Heroes[tostring(player.UserId)]
		if heroName and Heroes[heroName] then
			ctx.Players.selectHero(player, heroName)
		end
		onSquadChange()
	end)
	Players.PlayerRemoving:Connect(onSquadChange)
end

function GameLoop.start()
	task.spawn(function()
		while true do
			waiting()
			runMatch()
			if not result then
				endMatch(false, "The match ended.")
			end
			results()
		end
	end)
end

return GameLoop
