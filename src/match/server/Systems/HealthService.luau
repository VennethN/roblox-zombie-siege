-- The body (docs/DESIGN.md "The body"): main health on the Humanoid, six limbs, fractures, bleeding,
-- armour, gas and the gas mask, concussion, rot, being rooted, medical items, going down, revives and
-- death. Works the same for players and bots. Clients read everything from attributes on the character:
--   Limb_<Limb> (number), Frac_<Limb> (bool), Bleed (stacks), Downed, DownedUntil, Dead, Rooted,
--   Concussed (server time), Rot (server time), Gas (0-1 exposure), Mask (filter seconds or nil), Vest,
--   VestMax, Helmet, HelmetMax, Weakened, Lifeline, SpeedMult, CanSprint, CanJump, Using, UsingEnds.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Items = require(Shared.Config.Items)
local Remotes = require(Shared.Remotes)
local PlayerStats = require(script.Parent.PlayerStats)

local HCFG = Config.Health
local LIMBS = { "Head", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }
local MELEE_KINDS = { Claw = true, Bite = true, Lunge = true, Slam = true }
local NO_LIMB = { Scream = true, Acid = true, Gas = true, Dark = true, Fall = true, Explosion = true, Spit = true, Boss = true, Fling = true }
-- Where each kind of attack tends to land (weights).
local LIMB_WEIGHTS: { [string]: { [string]: number } } = {
	Claw = { Torso = 40, LeftArm = 20, RightArm = 20, Head = 10, LeftLeg = 5, RightLeg = 5 },
	Bite = { Torso = 45, LeftArm = 20, RightArm = 20, Head = 15 },
	Lunge = { LeftLeg = 25, RightLeg = 25, Torso = 35, LeftArm = 7, RightArm = 8 },
	Slam = { Torso = 40, LeftLeg = 15, RightLeg = 15, Head = 10, LeftArm = 10, RightArm = 10 },
}

export type Info = {
	Limb: string?,
	Kind: string?,
	Source: Model?,
	Bleed: number?,
	Concuss: number?,
	Knockback: Vector3?,
	Unblockable: boolean?,
	Position: Vector3?,
}

type State = {
	Character: Model,
	Humanoid: Humanoid,
	Owner: any,
	Limbs: { [string]: number },
	Fractured: { [string]: number }, -- limb → time it broke
	Bleed: number,
	BleedSince: number,
	Downed: boolean,
	DownedUntil: number,
	AutoRevive: number?,
	Dead: boolean,
	RootedUntil: number,
	ConcussedUntil: number,
	RotUntil: number,
	GasUntil: number,
	MaskFilter: number?,
	Vest: { Id: string, Resist: number, Durability: number, Max: number, Penalty: number }?,
	Helmet: { Resist: number, Durability: number, Max: number }?,
	HoT: { { PerSecond: number, Ends: number } },
	Weakened: boolean,
	Lifeline: boolean,
	PhoenixUsed: boolean,
	SecondWindAct: number?,
	Using: { Item: string, Ends: number, Token: number }?,
	Prompts: { ProximityPrompt },
	BotReviver: { Model: Model, Ends: number }?,
	InvulnerableUntil: number,
	LastDamage: number,
}

local HealthService = {}
HealthService.Downed = Instance.new("BindableEvent") -- (character)
HealthService.Revived = Instance.new("BindableEvent") -- (character, reviver: Model?)
HealthService.Died = Instance.new("BindableEvent") -- (character)

local states: { [Model]: State } = {}
local reviving: { [any]: Model } = {} -- reviver (Player or bot Model) → downed character
local ctx: any
local useToken = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function playerOf(character: Model): Player?
	return Players:GetPlayerFromCharacter(character)
end

local function stat(s: State, name: string): number
	return PlayerStats.get(s.Owner, name)
end

local function maxHealth(s: State): number
	local base = HCFG.Max + stat(s, "MaxHealth")
	if s.Weakened then
		base *= 1 - HCFG.RespawnWeakened
	end
	return math.max(20, math.floor(base + 0.5))
end

local function publishLimbs(s: State)
	local c = s.Character
	for _, limb in LIMBS do
		c:SetAttribute("Limb_" .. limb, math.max(0, math.floor(s.Limbs[limb] + 0.5)))
		c:SetAttribute("Frac_" .. limb, s.Fractured[limb] ~= nil)
	end
end

local function publish(s: State)
	local c = s.Character
	c:SetAttribute("Bleed", s.Bleed)
	c:SetAttribute("Downed", s.Downed)
	c:SetAttribute("DownedUntil", if s.Downed then s.DownedUntil else nil)
	c:SetAttribute("Dead", s.Dead or nil)
	c:SetAttribute("Rooted", s.RootedUntil > now() or nil)
	c:SetAttribute("Concussed", if s.ConcussedUntil > now() then s.ConcussedUntil else nil)
	c:SetAttribute("Rot", if s.RotUntil > now() then s.RotUntil else nil)
	c:SetAttribute("Mask", s.MaskFilter)
	c:SetAttribute("Vest", if s.Vest then math.floor(s.Vest.Durability) else nil)
	c:SetAttribute("VestMax", if s.Vest then s.Vest.Max else nil)
	c:SetAttribute("VestId", if s.Vest then s.Vest.Id else nil)
	c:SetAttribute("Helmet", if s.Helmet then math.floor(s.Helmet.Durability) else nil)
	c:SetAttribute("HelmetMax", if s.Helmet then s.Helmet.Max else nil)
	c:SetAttribute("Weakened", s.Weakened or nil)
	c:SetAttribute("Lifeline", s.Lifeline or nil)
	c:SetAttribute("Using", if s.Using then s.Using.Item else nil)
	c:SetAttribute("UsingEnds", if s.Using then s.Using.Ends else nil)
end

-- Movement limits from injuries, armour and buffs; the client builds its speed on top of SpeedMult.
local function publishMovement(s: State)
	local t = now()
	local injury = stat(s, "InjurySlow")
	local legs = (if s.Fractured.LeftLeg then 1 else 0) + (if s.Fractured.RightLeg then 1 else 0)
	local mult = 1 - HCFG.LegFractureSlow * legs * injury
	if s.Bleed > 0 then
		mult *= 1 - HCFG.BleedSlow * injury
	end
	if s.Vest then
		mult *= 1 - s.Vest.Penalty
	end
	mult *= stat(s, "MoveSpeed")
	local c = s.Character
	c:SetAttribute("SpeedMult", math.floor(mult * 1000 + 0.5) / 1000)
	c:SetAttribute("CanSprint", legs < 2 and s.RootedUntil <= t)
	c:SetAttribute("CanJump", legs < 2 and s.ConcussedUntil <= t and s.RootedUntil <= t)
	c:SetAttribute("ReloadMult", if s.Fractured.LeftArm or s.Fractured.RightArm then 1 - HCFG.ArmFractureReload else 1)
end

local function pickLimb(kind: string): string
	local weights = LIMB_WEIGHTS[kind]
	if not weights then
		return "Torso"
	end
	local total = 0
	for _, w in weights do
		total += w
	end
	local roll = math.random() * total
	for limb, w in weights do
		roll -= w
		if roll <= 0 then
			return limb
		end
	end
	return "Torso"
end

local function removePrompts(s: State)
	for _, prompt in s.Prompts do
		prompt:Destroy()
	end
	s.Prompts = {}
	for reviver, target in reviving do
		if target == s.Character then
			reviving[reviver] = nil
		end
	end
	s.BotReviver = nil
end

local function healthRatio(s: State): number
	return s.Humanoid.Health / math.max(1, s.Humanoid.MaxHealth)
end

---------------------------------------------------------------------------------------------------
-- Setup

-- Prepares a freshly spawned character (player or bot). `weakened`: respawned mid-run.
function HealthService.setup(character: Model, owner: any, weakened: boolean?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local old = states[character]
	if old then
		removePrompts(old)
	end
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	local s: State = {
		Character = character,
		Humanoid = humanoid,
		Owner = owner,
		Limbs = {},
		Fractured = {},
		Bleed = 0,
		BleedSince = 0,
		Downed = false,
		DownedUntil = 0,
		AutoRevive = nil,
		Dead = false,
		RootedUntil = 0,
		ConcussedUntil = 0,
		RotUntil = 0,
		GasUntil = 0,
		MaskFilter = nil,
		Vest = nil,
		Helmet = nil,
		HoT = {},
		Weakened = weakened == true,
		Lifeline = false,
		PhoenixUsed = false,
		SecondWindAct = nil,
		Using = nil,
		Prompts = {},
		BotReviver = nil,
		InvulnerableUntil = now() + 2,
		LastDamage = 0,
	}
	for limb, value in HCFG.Limbs do
		s.Limbs[limb] = value
	end
	states[character] = s
	local max = maxHealth(s)
	humanoid.MaxHealth = max
	humanoid.Health = max
	publishLimbs(s)
	publish(s)
	publishMovement(s)
	character.Destroying:Connect(function()
		if states[character] == s then
			removePrompts(s)
			states[character] = nil
		end
	end)
end

-- Max health follows stats (upgrades taken mid-run).
function HealthService.refreshMax(character: Model)
	local s = states[character]
	if not s or s.Dead then
		return
	end
	local ratio = healthRatio(s)
	local max = maxHealth(s)
	if max ~= s.Humanoid.MaxHealth then
		local gained = max - s.Humanoid.MaxHealth
		s.Humanoid.MaxHealth = max
		if not s.Downed then
			s.Humanoid.Health = math.clamp(if gained > 0 then s.Humanoid.Health + gained else max * ratio, 1, max)
		end
	end
	publishMovement(s)
end

function HealthService.state(character: Model): State?
	return states[character]
end

function HealthService.isDowned(character: Model): boolean
	local s = states[character]
	return s ~= nil and s.Downed
end

function HealthService.isAlive(character: Model): boolean
	local s = states[character]
	return s ~= nil and not s.Dead and s.Humanoid.Health > 0
end

---------------------------------------------------------------------------------------------------
-- Down, revive, death

local function setAnimState(character: Model, name: string?)
	character:SetAttribute("AnimState", name)
end

local function makePrompt(s: State, forUser: number?, holdTime: number): ProximityPrompt?
	local root = s.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Revive"
	prompt.ActionText = "Revive"
	prompt.ObjectText = s.Character.Name
	prompt.HoldDuration = holdTime
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("RevivePrompt", true)
	if forUser then
		prompt:SetAttribute("For", forUser)
	end
	prompt.Parent = root
	table.insert(s.Prompts, prompt)
	return prompt
end

local function reviveTimeFor(owner: any): number
	return HCFG.ReviveTime / math.max(0.25, PlayerStats.get(owner, "ReviveSpeed"))
end

function HealthService.revive(character: Model, reviver: Model?)
	local s = states[character]
	if not s or not s.Downed or s.Dead then
		return
	end
	removePrompts(s)
	s.Downed = false
	s.AutoRevive = nil
	local bonus = 0
	local reviverOwner = reviver and PlayerStats.ownerOf(reviver)
	if reviverOwner then
		bonus = PlayerStats.get(reviverOwner, "ReviveBonus")
		local guardian = PlayerStats.hook(reviverOwner, "Guardian")
		if guardian then
			PlayerStats.addBuff(reviverOwner, "Guardian", { DamageTaken = guardian[2] }, guardian[1])
			PlayerStats.addBuff(s.Owner, "Guardian", { DamageTaken = guardian[2] }, guardian[1])
		end
		if PlayerStats.hook(reviverOwner, "ReviveCleanse") then
			s.Bleed = 0
		end
	end
	s.Humanoid.Health = math.min(s.Humanoid.MaxHealth, HCFG.ReviveHealth + bonus)
	s.InvulnerableUntil = now() + 1.5
	setAnimState(character, nil)
	publish(s)
	publishMovement(s)
	HealthService.Revived:Fire(character, reviver)
end

function HealthService.kill(character: Model)
	local s = states[character]
	if not s or s.Dead then
		return
	end
	removePrompts(s)
	s.Dead = true
	s.Downed = false
	s.Using = nil
	setAnimState(character, nil)
	publish(s)
	s.Humanoid.Health = 0
	HealthService.Died:Fire(character)
end

local function goDown(s: State)
	local character = s.Character
	if ctx and ctx.Run and ctx.Run.hasModifier and ctx.Run.hasModifier("SuddenDeath") then
		HealthService.kill(character)
		return
	end
	if not s.PhoenixUsed and PlayerStats.hook(s.Owner, "Phoenix") then
		s.PhoenixUsed = true
		s.Humanoid.Health = s.Humanoid.MaxHealth
		s.Bleed = 0
		s.InvulnerableUntil = now() + 2
		if ctx and ctx.Fx then
			ctx.Fx("Phoenix", { Character = character })
		end
		publish(s)
		return
	end
	s.Downed = true
	s.Using = nil
	s.DownedUntil = now() + HCFG.DownedDuration
	s.Humanoid.Health = 1
	s.Bleed = 0
	local act = if ctx and ctx.Run and ctx.Run.act then ctx.Run.act() else 0
	if s.Lifeline then
		s.Lifeline = false
		s.AutoRevive = now() + 3
	elseif PlayerStats.hook(s.Owner, "SecondWind") and s.SecondWindAct ~= act then
		s.SecondWindAct = act
		s.AutoRevive = now() + PlayerStats.hook(s.Owner, "SecondWind")
	end
	setAnimState(character, "Downed")
	-- One revive prompt per teammate (so each gets their own hold time) plus none for the downed one.
	for _, player in Players:GetPlayers() do
		if player.Character ~= character and player:GetAttribute("InRun") then
			local prompt = makePrompt(s, player.UserId, reviveTimeFor(player))
			if prompt then
				local target = character
				prompt.PromptButtonHoldBegan:Connect(function(who)
					if who == player then
						reviving[player] = target
					end
				end)
				prompt.PromptButtonHoldEnded:Connect(function(who)
					if who == player and reviving[player] == target then
						reviving[player] = nil
					end
				end)
				prompt.Triggered:Connect(function(who)
					if who == player and states[target] == s and s.Downed then
						reviving[player] = nil
						HealthService.revive(target, player.Character)
					end
				end)
			end
		end
	end
	publish(s)
	publishMovement(s)
	HealthService.Downed:Fire(character)
end

-- A bot starts reviving `character`; it finishes unless the bot is hit or walks away.
function HealthService.startBotRevive(character: Model, bot: Model): boolean
	local s = states[character]
	if not s or not s.Downed or s.BotReviver then
		return false
	end
	s.BotReviver = { Model = bot, Ends = now() + reviveTimeFor(bot) }
	reviving[bot] = character
	return true
end

function HealthService.cancelBotRevive(bot: Model)
	local target = reviving[bot]
	if target then
		reviving[bot] = nil
		local s = states[target]
		if s and s.BotReviver and s.BotReviver.Model == bot then
			s.BotReviver = nil
		end
	end
end

-- Breaks the revive `reviver` is doing (they took damage).
local function interruptRevive(reviverOwner: any, reviverModel: Model)
	local target = reviving[reviverOwner] or reviving[reviverModel]
	if not target then
		return
	end
	reviving[reviverOwner] = nil
	reviving[reviverModel] = nil
	local s = states[target]
	if not s then
		return
	end
	if s.BotReviver and s.BotReviver.Model == reviverModel then
		s.BotReviver = nil
	end
	-- Toggling a player's prompt cancels their hold.
	if typeof(reviverOwner) == "Instance" and reviverOwner:IsA("Player") then
		for _, prompt in s.Prompts do
			if prompt:GetAttribute("For") == reviverOwner.UserId then
				prompt.Enabled = false
				task.delay(0.35, function()
					if prompt.Parent then
						prompt.Enabled = true
					end
				end)
				Remotes.get("Notify"):FireClient(reviverOwner, "Revive interrupted", Color3.fromRGB(255, 120, 90), 1.5)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Damage and healing

function HealthService.damage(character: Model, amount: number, info: Info?): string
	local s = states[character]
	-- `not (amount > 0)` also turns away NaN, which would otherwise make the character unkillable.
	if not s or s.Dead or typeof(amount) ~= "number" or not (amount > 0) then
		return "Ignored"
	end
	local i: Info = info or {}
	local kind = i.Kind or "Claw"
	local t = now()
	if s.InvulnerableUntil > t and kind ~= "Dark" then
		return "Ignored"
	end
	if s.Downed then
		local drain = if kind == "Acid" then 3 elseif kind == "Dark" then 0.4 else HCFG.DownedDrainPerHit
		s.DownedUntil -= drain
		publish(s)
		return "Hit"
	end
	local result = "Hit"
	-- A raised guard: WeaponService decides what it stops (a blade: claws, bites, lunges; a shield most
	-- blows and missiles from the front) and how much gets through.
	if not i.Unblockable and ctx and ctx.Weapons and ctx.Weapons.defense then
		local defense, letThrough = ctx.Weapons.defense(character, i.Source, kind)
		if defense == "Parry" then
			local heal = PlayerStats.hook(s.Owner, "ParryHeal")
			if heal then
				HealthService.heal(character, heal[1])
				if ctx.Weapons.restoreStamina then
					ctx.Weapons.restoreStamina(character, heal[2])
				end
			end
			-- Aegis: a parry staggers every Hollow close by.
			local stagger = PlayerStats.hook(s.Owner, "ParryStun")
			local root = character:FindFirstChild("HumanoidRootPart")
			if stagger and root and root:IsA("BasePart") and ctx.Weapons.infectedNear and ctx.Infected then
				for _, model in ctx.Weapons.infectedNear(root.Position, stagger[1]) do
					ctx.Infected.stun(model, stagger[2])
				end
			end
			if ctx.Fx then
				ctx.Fx("Parry", { Character = character })
			end
			return "Parried"
		elseif defense == "Block" then
			if typeof(letThrough) == "number" then
				amount *= letThrough -- a shield's share
			else
				-- A blade's block lets 30 % through; Iron Guard (BlockResist 0.1) lets 10 % through.
				local blockStat = stat(s, "BlockResist")
				amount *= if blockStat < 1 then blockStat else 0.3
			end
			result = "Blocked"
		end
	end
	-- Resistances
	amount *= stat(s, "DamageTaken")
	if MELEE_KINDS[kind] then
		amount *= stat(s, "MeleeResist")
	end
	if kind == "Dark" then
		amount *= stat(s, "DarkDamage")
	elseif kind == "Gas" then
		amount *= stat(s, "GasDamage")
	elseif kind == "Fall" then
		amount *= stat(s, "FallDamage")
	end
	local lastStand = PlayerStats.hook(s.Owner, "LastStand")
	if lastStand and healthRatio(s) < lastStand[1] then
		amount *= lastStand[3]
	end
	-- Limb and armour
	local limb = i.Limb
	if not limb and not NO_LIMB[kind] then
		limb = pickLimb(kind)
	end
	if limb == "Head" and s.Helmet and s.Helmet.Durability > 0 then
		local absorbed = math.min(amount * s.Helmet.Resist, s.Helmet.Durability)
		amount -= absorbed
		s.Helmet.Durability -= absorbed
		if s.Helmet.Durability <= 0 then
			s.Helmet = nil
		end
	elseif (limb == "Torso" or limb == "LeftArm" or limb == "RightArm") and s.Vest and s.Vest.Durability > 0 then
		local absorbed = math.min(amount * s.Vest.Resist, s.Vest.Durability)
		amount -= absorbed
		s.Vest.Durability -= absorbed
		if s.Vest.Durability <= 0 then
			s.Vest = nil
		end
	end
	if limb and limb ~= "Torso" and s.Limbs[limb] then
		local before = s.Limbs[limb]
		s.Limbs[limb] = math.max(0, before - amount)
		if s.Limbs[limb] <= 0 and not s.Fractured[limb] then
			if limb == "Head" and s.Helmet and before > 1 then
				s.Limbs[limb] = 1 -- a helmet stops one hit from breaking the head
			else
				s.Fractured[limb] = t
				if limb == "Head" then
					s.ConcussedUntil = math.max(s.ConcussedUntil, t + 6)
				end
				if ctx and ctx.Fx then
					ctx.Fx("Fracture", { Character = character, Limb = limb })
				end
			end
		end
		publishLimbs(s)
	end
	-- Status effects
	local bleed = i.Bleed or 0
	if MELEE_KINDS[kind] and ctx and ctx.Run and ctx.Run.hasModifier and ctx.Run.hasModifier("Bloodlust") then
		bleed = math.max(bleed, 1)
	end
	if bleed > 0 then
		s.Bleed = math.min(HCFG.BleedMaxStacks, s.Bleed + bleed)
		s.BleedSince = t
	end
	-- Unbreakable: nothing dazes or shoves you.
	local unstoppable = stat(s, "Unstoppable") > 0
	if i.Concuss and i.Concuss > 0 and not unstoppable then
		s.ConcussedUntil = math.max(s.ConcussedUntil, t + i.Concuss)
	end
	if i.Kind ~= "Dark" and ctx and ctx.Run and ctx.Run.threatActive and ctx.Run.threatActive("Rot") then
		s.RotUntil = t + HCFG.RotDuration
	end
	if i.Kind ~= "Dark" and i.Kind ~= "Gas" then
		s.LastDamage = t
	end
	-- Feedback
	local player = playerOf(character)
	if player then
		local from = i.Position or (i.Source and i.Source:GetPivot().Position) or nil
		if kind ~= "Dark" and kind ~= "Gas" then
			Remotes.get("Damaged"):FireClient(player, math.floor(amount + 0.5), from, limb, kind)
			if amount >= 10 then
				Remotes.get("Flinch"):FireClient(player, math.clamp(amount / 30, 0.2, 1))
			end
		end
		if i.Knockback and not unstoppable then
			Remotes.get("Knockback"):FireClient(player, i.Knockback)
		end
	elseif i.Knockback and not unstoppable then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity += i.Knockback
		end
	end
	-- Reviving gets interrupted by real hits.
	if amount >= HCFG.ReviveBreakDamage and kind ~= "Dark" then
		interruptRevive(s.Owner, character)
		if s.Using and kind ~= "Gas" then
			-- Big hits don't cancel medical items (they'd be useless in a fight); nothing to do.
		end
	end
	local newHealth = s.Humanoid.Health - amount
	if newHealth <= 0.5 then
		goDown(s)
	else
		s.Humanoid.Health = newHealth
		publish(s)
		publishMovement(s)
	end
	return result
end

-- Heals and returns the amount healed. `fromItem`: medical items scale with MedHealing.
function HealthService.heal(character: Model, amount: number, fromItem: boolean?): number
	local s = states[character]
	if not s or s.Dead or s.Downed or amount <= 0 then
		return 0
	end
	if fromItem then
		amount *= stat(s, "MedHealing")
	end
	amount *= stat(s, "HealingReceived")
	if s.RotUntil > now() then
		amount *= 1 - HCFG.RotHealingCut
	end
	local before = s.Humanoid.Health
	s.Humanoid.Health = math.min(s.Humanoid.MaxHealth, before + amount)
	return s.Humanoid.Health - before
end

function HealthService.healOverTime(character: Model, amount: number, seconds: number)
	local s = states[character]
	if not s or s.Dead or seconds <= 0 then
		return
	end
	table.insert(s.HoT, { PerSecond = amount / seconds, Ends = now() + seconds })
end

function HealthService.stopBleeding(character: Model)
	local s = states[character]
	if s and s.Bleed > 0 then
		s.Bleed = 0
		publish(s)
		publishMovement(s)
	end
end

local function worstFracture(s: State): string?
	local worst, when = nil, math.huge
	for limb, t in s.Fractured do
		if t < when then
			worst, when = limb, t
		end
	end
	return worst
end

function HealthService.mendFracture(character: Model, limb: string?)
	local s = states[character]
	if not s then
		return
	end
	local which = limb or worstFracture(s)
	if which and s.Fractured[which] then
		s.Fractured[which] = nil
		s.Limbs[which] = math.max(s.Limbs[which], HCFG.Limbs[which] * 0.5)
		if which == "Head" then
			s.ConcussedUntil = 0
		end
		publishLimbs(s)
		publish(s)
		publishMovement(s)
	end
end

function HealthService.mendAll(character: Model)
	local s = states[character]
	if not s then
		return
	end
	for limb, value in HCFG.Limbs do
		s.Limbs[limb] = value
	end
	s.Fractured = {}
	s.ConcussedUntil = 0
	if s.Weakened then
		s.Weakened = false
		s.Humanoid.MaxHealth = maxHealth(s)
	end
	publishLimbs(s)
	publish(s)
	publishMovement(s)
end

local function healWorstLimb(s: State, amount: number)
	local worst, ratio = nil, 2
	for _, limb in LIMBS do
		local r = s.Limbs[limb] / HCFG.Limbs[limb]
		if r < ratio and not s.Fractured[limb] then
			worst, ratio = limb, r
		end
	end
	if worst then
		s.Limbs[worst] = math.min(HCFG.Limbs[worst], s.Limbs[worst] + amount)
		publishLimbs(s)
	end
end

function HealthService.setRooted(character: Model, untilTime: number?)
	local s = states[character]
	if not s then
		return
	end
	s.RootedUntil = untilTime or 0
	publish(s)
	publishMovement(s)
end

function HealthService.concuss(character: Model, seconds: number)
	local s = states[character]
	if s then
		s.ConcussedUntil = math.max(s.ConcussedUntil, now() + seconds)
		publish(s)
		publishMovement(s)
	end
end

-- Gas exposure: call repeatedly while the character stands in gas; `amount` = seconds of exposure.
function HealthService.addGas(character: Model, amount: number)
	local s = states[character]
	if s and not s.Dead then
		s.GasUntil = math.max(s.GasUntil, now() + math.max(0.3, amount))
	end
end

function HealthService.equipArmor(character: Model, itemId: string): boolean
	local s = states[character]
	local item = Items.get(itemId)
	if not s or not item or item.Kind ~= "Armor" then
		return false
	end
	if item.Slot == "Helmet" then
		s.Helmet = { Resist = item.Resist or 0.5, Durability = item.Durability or 100, Max = item.Durability or 100 }
	else
		s.Vest = {
			Id = itemId,
			Resist = item.Resist or 0.2,
			Durability = item.Durability or 100,
			Max = item.Durability or 100,
			Penalty = item.SpeedPenalty or 0,
		}
	end
	publish(s)
	publishMovement(s)
	return true
end

function HealthService.equipMask(character: Model)
	local s = states[character]
	if s then
		s.MaskFilter = HCFG.GasMaskFilter
		publish(s)
	end
end

function HealthService.giveLifeline(character: Model): boolean
	local s = states[character]
	if not s or s.Lifeline then
		return false
	end
	s.Lifeline = true
	publish(s)
	return true
end

---------------------------------------------------------------------------------------------------
-- Medical items

local function applyItem(s: State, item: any)
	local character = s.Character
	if item.Heal and item.Heal >= 999 then
		HealthService.heal(character, s.Humanoid.MaxHealth, true)
	elseif item.Heal then
		HealthService.heal(character, item.Heal, true)
	end
	if item.HealOverTime then
		HealthService.healOverTime(character, item.HealOverTime * stat(s, "MedHealing"), item.HealTime or 10)
	end
	if item.StopsBleeding then
		HealthService.stopBleeding(character)
	end
	if item.LimbHeal then
		healWorstLimb(s, item.LimbHeal)
	end
	if item.MendsAll then
		HealthService.mendAll(character)
	elseif item.MendsFracture then
		HealthService.mendFracture(character)
	end
	if item.Speed then
		PlayerStats.addBuff(s.Owner, "Item_" .. item.Id, { MoveSpeed = item.Speed }, item.SpeedTime or 8)
		s.ConcussedUntil = 0
	end
	publish(s)
	publishMovement(s)
end

-- Starts using a medical item; it takes effect after its use time unless cancelled.
function HealthService.beginUse(character: Model, itemId: string): boolean
	local s = states[character]
	local item = Items.get(itemId)
	if not s or s.Dead or s.Downed or s.Using or not item or item.Kind ~= "Medical" then
		return false
	end
	if not ctx or not ctx.Inventory or ctx.Inventory.count(s.Owner, itemId) <= 0 then
		return false
	end
	useToken += 1
	local token = useToken
	local duration = (item.UseTime or 2) / math.max(0.25, stat(s, "MedSpeed"))
	s.Using = { Item = itemId, Ends = now() + duration, Token = token }
	publish(s)
	task.delay(duration, function()
		if states[character] ~= s or not s.Using or s.Using.Token ~= token then
			return
		end
		s.Using = nil
		if s.Dead or s.Downed then
			publish(s)
			return
		end
		if ctx.Inventory.take(s.Owner, itemId) then
			applyItem(s, item)
		end
		publish(s)
	end)
	return true
end

function HealthService.cancelUse(character: Model)
	local s = states[character]
	if s and s.Using then
		s.Using = nil
		publish(s)
	end
end

---------------------------------------------------------------------------------------------------

local accumulator = 0
local function tick(dt: number)
	local t = now()
	for character, s in states do
		if s.Dead then
			continue
		end
		if s.Downed then
			for _, prompt in s.Prompts do
				local userId = prompt:GetAttribute("For")
				local reviver = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
				if reviver then
					local hold = reviveTimeFor(reviver)
					if math.abs(prompt.HoldDuration - hold) > 0.05 then
						prompt.HoldDuration = hold
					end
				end
			end
			if s.AutoRevive and t >= s.AutoRevive then
				HealthService.revive(character, nil)
			elseif s.BotReviver and t >= s.BotReviver.Ends then
				local bot = s.BotReviver.Model
				reviving[bot] = nil
				HealthService.revive(character, bot)
			elseif t >= s.DownedUntil then
				HealthService.kill(character)
			end
			continue
		end
		local changed = false
		-- Bleeding
		if s.Bleed > 0 then
			local tourniquet = PlayerStats.hook(s.Owner, "Tourniquet")
			if tourniquet and t - s.BleedSince >= tourniquet then
				s.Bleed = 0
				changed = true
			else
				local loss = s.Bleed * HCFG.BleedPerStack * dt
				local newHealth = s.Humanoid.Health - loss
				if newHealth <= 0.5 then
					goDown(s)
					continue
				end
				s.Humanoid.Health = newHealth
			end
		end
		-- Heal over time and regeneration
		for i = #s.HoT, 1, -1 do
			local hot = s.HoT[i]
			local step = math.min(dt, math.max(0, hot.Ends - (t - dt)))
			HealthService.heal(character, hot.PerSecond * step)
			if t >= hot.Ends then
				table.remove(s.HoT, i)
			end
		end
		local regen = stat(s, "Regen")
		if regen > 0 then
			HealthService.heal(character, regen * dt)
		end
		-- Gas
		local gasActive = s.GasUntil > t
		character:SetAttribute("Gas", if gasActive then 1 else nil)
		if gasActive then
			if s.MaskFilter and s.MaskFilter > 0 then
				s.MaskFilter = math.max(0, s.MaskFilter - dt * stat(s, "GasDamage"))
				changed = true
			else
				local loss = HCFG.GasDamagePerSecond * stat(s, "GasDamage") * dt
				local newHealth = s.Humanoid.Health - loss
				if newHealth <= 0.5 then
					goDown(s)
					continue
				end
				s.Humanoid.Health = newHealth
			end
		end
		-- Fractures heal by themselves after a while.
		for limb, since in s.Fractured do
			if t - since >= HCFG.FractureHealTime then
				s.Fractured[limb] = nil
				s.Limbs[limb] = HCFG.Limbs[limb] * 0.4
				publishLimbs(s)
				changed = true
			end
		end
		-- Expiring timers
		local rooted = character:GetAttribute("Rooted") == true
		if rooted ~= (s.RootedUntil > t) then
			changed = true
		end
		local concussed = character:GetAttribute("Concussed")
		if concussed and s.ConcussedUntil <= t then
			changed = true
		end
		if character:GetAttribute("Rot") and s.RotUntil <= t then
			changed = true
		end
		if changed then
			publish(s)
		end
		publishMovement(s)
	end
end

function HealthService.init(context: any)
	ctx = context
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			local step = accumulator
			accumulator = 0
			tick(step)
		end
	end)
	PlayerStats.Changed.Event:Connect(function(owner)
		local character = if typeof(owner) == "Instance" and owner:IsA("Player") then owner.Character else owner
		if character and states[character] then
			HealthService.refreshMax(character)
		end
	end)
	Remotes.get("UseItem").OnServerEvent:Connect(function(player, itemId)
		local character = player.Character
		if not character then
			return
		end
		if itemId == "Cancel" then
			HealthService.cancelUse(character)
		elseif typeof(itemId) == "string" then
			HealthService.beginUse(character, itemId)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		reviving[player] = nil
	end)
end

return HealthService
