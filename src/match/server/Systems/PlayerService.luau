-- Players: hero choice, readiness, coins, health, being downed and revived.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local Flashlight = require(script.Parent.Flashlight)
local Shields = require(script.Parent.Shields)

local PlayerService = {}

type State = {
	Kills: number,
	DownedToken: number,
	Damage: number,
}

local ctx: any
local states: { [Player]: State } = {}

local function now(): number
	return GameState.now()
end

function PlayerService.state(player: Player): State?
	return states[player]
end

local function setCollisionGroup(character: Model)
	local function apply(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Characters"
		end
	end
	for _, part in character:GetDescendants() do
		apply(part)
	end
	character.DescendantAdded:Connect(apply)
end

local function setLeaderstat(player: Player, name: string, value: number)
	local stats = player:FindFirstChild("leaderstats")
	local stat = stats and stats:FindFirstChild(name)
	if stat and stat:IsA("IntValue") then
		stat.Value = value
	end
end

function PlayerService.getCoins(player: Player): number
	return player:GetAttribute("Coins") or 0
end

function PlayerService.addCoins(player: Player, amount: number)
	local coins = PlayerService.getCoins(player) + amount
	player:SetAttribute("Coins", coins)
	setLeaderstat(player, "Coins", coins)
end

function PlayerService.spendCoins(player: Player, amount: number): boolean
	local coins = PlayerService.getCoins(player)
	if coins < amount then
		return false
	end
	player:SetAttribute("Coins", coins - amount)
	setLeaderstat(player, "Coins", coins - amount)
	return true
end

function PlayerService.addKill(player: Player)
	local state = states[player]
	if state then
		state.Kills += 1
		setLeaderstat(player, "Kills", state.Kills)
	end
end

function PlayerService.addDamageDealt(player: Player, amount: number)
	local state = states[player]
	if state then
		state.Damage += amount
	end
end

function PlayerService.isDowned(player: Player): boolean
	return player:GetAttribute("Downed") == true
end

-- A player who can fight and be targeted: alive, spawned and not downed.
function PlayerService.isActive(player: Player): boolean
	local character = player.Character
	return character ~= nil and Util.isAlive(character) and not PlayerService.isDowned(player)
end

export type Target = { Player: Player, Character: Model, Root: BasePart, Humanoid: Humanoid }

function PlayerService.activeTargets(): { Target }
	local list = {}
	for _, player in Players:GetPlayers() do
		if PlayerService.isActive(player) then
			local character = player.Character :: Model
			local root = Util.getRoot(character)
			local humanoid = Util.getHumanoid(character)
			if root and humanoid then
				table.insert(list, { Player = player, Character = character, Root = root, Humanoid = humanoid })
			end
		end
	end
	return list
end

function PlayerService.heroOf(player: Player): any
	local name = player:GetAttribute("Hero")
	return if name and name ~= "" then Heroes[name] else nil
end

---------------------------------------------------------------------------------------------------
-- Hero setup

local function applyHero(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	ctx.Assets.removeWeapons(character)
	ctx.Assets.removeArmor(character)
	local heroName = player:GetAttribute("Hero")
	local hero = PlayerService.heroOf(player)
	if not hero then
		character:SetAttribute("Hero", nil)
		character:SetAttribute("HoldAnim", nil)
		return
	end
	humanoid.MaxHealth = math.floor(hero.MaxHealth * ctx.Stats.get(player, "MaxHealth"))
	humanoid.Health = humanoid.MaxHealth
	Util.setWalkSpeed(humanoid, hero.WalkSpeed + ctx.Stats.get(player, "MoveSpeed"))
	-- Heavy, grounded movement: no jumping in the match (Space dodges and sprints instead).
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	Shields.setup(player, player, hero.MaxShield)
	ctx.Assets.mountArmor(character, heroName)
	Flashlight.attach(character)
	character:SetAttribute("Hero", heroName)
	character:SetAttribute("HoldAnim", hero.HoldAnim)
	for _, weapon in hero.Weapons do
		ctx.Assets.mountWeapon(character, weapon.Model, weapon.Hand)
	end
	ctx.Combat.resetPlayer(player)
end

local function clearAnimState(character: Model?, name: string)
	if character and character:GetAttribute("AnimState") == name then
		character:SetAttribute("AnimState", nil)
	end
end

-- Ends the downed state without reviving: on death, and when players are sent back to
-- the deploy screen. Removes the revive prompt so nobody can revive a corpse.
function PlayerService.clearDowned(player: Player, character: Model?)
	local state = states[player]
	if state then
		state.DownedToken += 1
	end
	player:SetAttribute("Downed", false)
	player:SetAttribute("DownedUntil", nil)
	if character then
		character:SetAttribute("Downed", nil)
		clearAnimState(character, "Downed")
		local prompt = character:FindFirstChild("RevivePrompt", true)
		if prompt then
			prompt:Destroy()
		end
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local state = states[player]
	if state then
		state.DownedToken += 1
	end
	player:SetAttribute("Downed", false)
	player:SetAttribute("DownedUntil", nil)
	setCollisionGroup(character)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.BreakJointsOnDeath = false
	humanoid.Died:Connect(function()
		if player.Character == character then
			PlayerService.clearDowned(player, character)
		end
	end)
	-- Wait for the avatar to finish loading: packages replace the hands that weapons are welded to.
	if not player:HasAppearanceLoaded() then
		local loaded = false
		local connection = player.CharacterAppearanceLoaded:Connect(function()
			loaded = true
		end)
		local deadline = os.clock() + 6
		while not loaded and os.clock() < deadline and character.Parent do
			task.wait(0.1)
		end
		connection:Disconnect()
	end
	if character.Parent and player.Character == character then
		applyHero(player, character)
	end
end

function PlayerService.selectHero(player: Player, heroName: string)
	if not Heroes[heroName] then
		return
	end
	-- Picking the hero you already are changes nothing (re-applying would refill health,
	-- ammo and cooldowns for free).
	if player:GetAttribute("Hero") == heroName then
		return
	end
	player:SetAttribute("Hero", heroName)
	local character = player.Character
	if character and Util.isAlive(character) and not PlayerService.isDowned(player) then
		applyHero(player, character)
	end
end

---------------------------------------------------------------------------------------------------
-- Damage, downed and revive

function PlayerService.knockback(player: Player, velocity: Vector3)
	Remotes.get("Knockback"):FireClient(player, velocity)
end

function PlayerService.heal(player: Player, amount: number)
	local character = player.Character
	local humanoid = Util.getHumanoid(character)
	if humanoid and humanoid.Health > 0 and not PlayerService.isDowned(player) then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	end
end

-- Re-applies card stats (max health, speed, magazine) to the current character.
function PlayerService.refreshStats(player: Player)
	local hero = PlayerService.heroOf(player)
	local humanoid = Util.getHumanoid(player.Character)
	if not (hero and humanoid) or humanoid.Health <= 0 then
		return
	end
	local fraction = humanoid.Health / math.max(1, humanoid.MaxHealth)
	humanoid.MaxHealth = math.floor(hero.MaxHealth * ctx.Stats.get(player, "MaxHealth"))
	if not PlayerService.isDowned(player) then
		humanoid.Health = math.max(1, humanoid.MaxHealth * fraction)
		Util.setWalkSpeed(humanoid, hero.WalkSpeed + ctx.Stats.get(player, "MoveSpeed"))
	end
	local size = ctx.Combat.magazineSize(ctx.Combat.actorForPlayer(player))
	if size then
		player:SetAttribute("MaxAmmo", size)
	end
end

-- `reviverName` names a bot that did the revive; `reviver` is a player who did.
function PlayerService.revive(player: Player, reviver: Player?, reviverName: string?)
	local state = states[player]
	local character = player.Character
	local humanoid = Util.getHumanoid(character)
	if not (state and character and humanoid) or not PlayerService.isDowned(player) or humanoid.Health <= 0 then
		return
	end
	state.DownedToken += 1
	player:SetAttribute("Downed", false)
	player:SetAttribute("DownedUntil", nil)
	character:SetAttribute("Downed", nil)
	clearAnimState(character, "Downed")
	local prompt = character:FindFirstChild("RevivePrompt", true)
	if prompt then
		prompt:Destroy()
	end
	local hero = PlayerService.heroOf(player)
	Util.setWalkSpeed(humanoid, (if hero then hero.WalkSpeed else 16) + ctx.Stats.get(player, "MoveSpeed"))
	humanoid.Health = humanoid.MaxHealth * Config.ReviveHealthFraction
	ctx.Combat.setInvulnerable(player, 1.5)
	if reviver then
		GameState.notifyAll(string.format("%s revived %s", reviver.DisplayName, player.DisplayName), Color3.fromRGB(120, 255, 140), 2.5)
		PlayerService.addCoins(reviver, 15)
	elseif reviverName then
		GameState.notifyAll(string.format("%s revived %s", reviverName, player.DisplayName), Color3.fromRGB(120, 255, 140), 2.5)
	end
end

local function enterDowned(player: Player, character: Model, humanoid: Humanoid)
	local state = states[player]
	if not state then
		return
	end
	state.DownedToken += 1
	local token = state.DownedToken
	humanoid.Health = 1
	Util.setWalkSpeed(humanoid, Config.DownedCrawlSpeed)
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	player:SetAttribute("Downed", true)
	player:SetAttribute("DownedUntil", now() + Config.DownedDuration)
	character:SetAttribute("Downed", true)
	character:SetAttribute("AnimState", "Downed")
	ctx.Combat.cancel(player)
	GameState.notifyAll(player.DisplayName .. " is down! Hold G next to them to revive.", Color3.fromRGB(255, 120, 90), 3)

	local root = Util.getRoot(character)
	if root then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RevivePrompt"
		prompt.ActionText = "Revive"
		prompt.ObjectText = player.DisplayName
		prompt.HoldDuration = Config.ReviveHoldDuration
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("RevivePlayer", player.UserId)
		-- Everyone holding the prompt plays the revive animation; all of them stop when the
		-- prompt goes away (revived by someone else, bled out, or the body was removed).
		local holders: { [Player]: boolean } = {}
		prompt.PromptButtonHoldBegan:Connect(function(reviver)
			if reviver ~= player and PlayerService.isActive(reviver) and reviver.Character then
				holders[reviver] = true
				reviver.Character:SetAttribute("AnimState", "Revive")
			end
		end)
		prompt.PromptButtonHoldEnded:Connect(function(reviver)
			holders[reviver] = nil
			clearAnimState(reviver.Character, "Revive")
		end)
		prompt.Destroying:Connect(function()
			for reviver in holders do
				clearAnimState(reviver.Character, "Revive")
			end
			table.clear(holders)
		end)
		prompt.Triggered:Connect(function(reviver)
			if reviver ~= player and PlayerService.isActive(reviver) then
				PlayerService.revive(player, reviver)
			end
		end)
		prompt.Parent = root
	end

	task.delay(Config.DownedDuration, function()
		if state.DownedToken == token and PlayerService.isDowned(player) and humanoid.Parent then
			humanoid.Health = 0
		end
	end)

	-- Second Wind card: get back up on your own.
	if ctx.Stats.useSelfRevive(player) then
		task.delay(2.5, function()
			if state.DownedToken == token and PlayerService.isDowned(player) then
				PlayerService.revive(player, nil, "Second Wind")
			end
		end)
	end
end

-- Damage from zombies. Returns the damage actually taken.
function PlayerService.damage(player: Player, amount: number): number
	local state = states[player]
	local character = player.Character
	local humanoid = Util.getHumanoid(character)
	if not (state and character and humanoid) or humanoid.Health <= 0 or PlayerService.isDowned(player) then
		return 0
	end
	if character:FindFirstChildOfClass("ForceField") then
		return 0
	end
	local multiplier = ctx.Combat.incomingMultiplier(player)
	if multiplier <= 0 then
		return 0
	end
	amount *= multiplier
	-- The shield takes the hit first.
	local total = amount
	amount = Shields.absorb(player, amount)
	local root = Util.getRoot(character)
	if amount <= 0 then
		if root then
			GameState.fx("ShieldHit", { Position = root.Position })
		end
		return total
	end
	amount = math.max(1, math.floor(amount + 0.5))
	if humanoid.Health - amount <= 0 then
		enterDowned(player, character, humanoid)
	else
		humanoid.Health -= amount
		if amount >= Config.Movement.FlinchThreshold then
			Remotes.get("Flinch"):FireClient(player)
		end
	end
	if root then
		GameState.fx("PlayerHit", { Position = root.Position, Amount = amount })
	end
	return total
end

---------------------------------------------------------------------------------------------------

-- `heroes` (user id string → hero name) comes from the lobby; players without one keep their pick.
function PlayerService.resetForMatch(heroes: { [string]: string }?)
	for _, player in Players:GetPlayers() do
		local fromLobby = heroes and heroes[tostring(player.UserId)]
		if fromLobby and Heroes[fromLobby] and not PlayerService.heroOf(player) then
			player:SetAttribute("Hero", fromLobby)
		end
		local state = states[player]
		if state then
			state.Kills = 0
			state.Damage = 0
		end
		player:SetAttribute("Coins", Config.StartingCoins)
		setLeaderstat(player, "Coins", Config.StartingCoins)
		setLeaderstat(player, "Kills", 0)
		player:SetAttribute("Ready", false)
		if not PlayerService.heroOf(player) then
			player:SetAttribute("Hero", Heroes.Order[1])
		end
		-- Deployed players start the match fresh; the rest are still on the deploy screen.
		if Util.isAlive(player.Character) then
			task.spawn(function()
				player:LoadCharacterAsync()
			end)
		end
	end
end

function PlayerService.setVictoryPose(player: Player)
	local character = player.Character
	if character and Util.isAlive(character) then
		character:SetAttribute("AnimState", "Victory")
	end
end

function PlayerService.stats(): { { Name: string, Kills: number, Damage: number } }
	local list = {}
	for player, state in states do
		table.insert(list, { Name = player.DisplayName, Kills = state.Kills, Damage = math.floor(state.Damage) })
	end
	table.sort(list, function(a, b)
		return a.Kills > b.Kills
	end)
	return list
end

function PlayerService.init(context)
	ctx = context

	local function onPlayerAdded(player: Player)
		states[player] = { Kills = 0, DownedToken = 0, Damage = 0 }
		player:SetAttribute("Hero", "")
		player:SetAttribute("Ready", false)
		player:SetAttribute("Coins", if GameState.get("Phase") == "Waiting" then 0 else Config.StartingCoins)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		for _, name in { "Kills", "Coins" } do
			local value = Instance.new("IntValue")
			value.Name = name
			value.Parent = stats
		end
		stats.Parent = player
		setLeaderstat(player, "Coins", player:GetAttribute("Coins"))
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		if player.Character then
			task.spawn(onCharacterAdded, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	Remotes.get("SelectHero").OnServerEvent:Connect(function(player, heroName)
		if typeof(heroName) ~= "string" or not Heroes[heroName] then
			return
		end
		local phase = GameState.get("Phase")
		local current = player:GetAttribute("Hero")
		local character = player.Character
		local canSwap = phase == "Waiting" or phase == "Prep" or current == "" or not Util.isAlive(character)
		if canSwap and not PlayerService.isDowned(player) then
			PlayerService.selectHero(player, heroName)
		end
	end)

	Remotes.get("SetReady").OnServerEvent:Connect(function(player, ready)
		if typeof(ready) ~= "boolean" then
			return
		end
		if ready and not PlayerService.heroOf(player) then
			PlayerService.selectHero(player, Heroes.Order[1])
		end
		player:SetAttribute("Ready", ready)
	end)
end

return PlayerService
