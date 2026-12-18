-- Weapons on the server (docs/DESIGN.md "Gunplay" and "Heroes", docs/CODE_CONTRACT.md "Weapon kinds"). The
-- shooter's client simulates its bullets, arrows and bolts and reports what they hit; the server registers
-- every shot, checks each reported hit (the shot exists, the point lies on its path with its drop, the map
-- doesn't block it, travel time is plausible, pierce limits) and deals the damage.
--   Bows: the client says when the draw begins (Draw remote); the server times it, so an arrow's damage and
--   speed scale with the draw the server saw (clamped to the client's claim), one arrow per draw, from a
--   quiver (Mag) with no reloads.
--   Staffs: the server keeps each caster's mana, refills it (slower while casting) and refuses bolts it can't
--   pay for. The charged bolt (RMB held, timed like a draw) flies here as a projectile and bursts.
--   Melee: swings resolve here after their impact time and hit up to the swing's Targets (heavies cleave
--   through everything in the arc with HeavyCleave); a raised shield blocks most harm from the front and
--   parries just after it goes up; the shield bash knocks back.
-- Bots fire through botFire (arrows and bolts follow their drop) and swing through botMelee.
--
-- Player attributes for the HUD and the client: Equipped (slot), Weapon_<slot> (id), Mag_<slot> (arrows in
-- the quiver for a bow), Reserve_<slot>, FireMode_<slot>, Reloading (slot or nil), ReloadEnds (server
-- time), ReloadKind, Mana and ManaMax (while carrying a staff).
-- Character attributes for other clients' animations: HoldAnim, WeaponId, Aiming, Sprinting, Crouching,
-- Blocking, Drawing.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Weapons = require(Shared.Config.Weapons)
local Classes = require(Shared.Config.Classes)
local Remotes = require(Shared.Remotes)
local Ballistics = require(Shared.Combat.Ballistics)
local Damage = require(Shared.Combat.Damage)
local PlayerStats = require(script.Parent.PlayerStats)
local AssetLoader = require(script.Parent.AssetLoader)
local Projectiles = require(script.Parent.Projectiles)

local WeaponService = {}

type Shot = {
	Origin: Vector3,
	Direction: Vector3,
	Time: number,
	Weapon: any,
	Slot: number,
	Seed: number,
	Pellets: { Vector3 },
	Pierced: { [number]: number },
	Hit: { [Instance]: boolean },
	ColdBlood: boolean,
	Mode: string,
	Velocity: number, -- this shot's speed (an arrow's depends on its draw)
	DamageScale: number, -- an arrow's share of full damage
}

type Loadout = {
	Owner: any,
	Character: Model?,
	Slots: { [number]: string },
	Mag: { [number]: number },
	Reserve: { [number]: number },
	Modes: { [number]: string },
	Equipped: number,
	ReadyAt: number,
	Reloading: { Slot: number, Ends: number, Token: number }?,
	NextShot: number,
	ShotBudget: number,
	LastShot: number,
	Shots: { [number]: Shot },
	Block: { On: boolean, Since: number },
	MeleeReadyAt: number,
	MeleeCount: number,
	Stance: { Ads: boolean, Sprint: boolean, Crouch: boolean },
	Momentum: { Stacks: number, Ends: number },
	Draw: { Since: number, Slot: number }?, -- a bow being drawn or a staff charging
	Mana: { Value: number, Stamp: number, LastCast: number },
	PublishedMana: number?,
}

local loadouts: { [any]: Loadout } = {}
local ctx: any
local reloadToken = 0

-- What a blade's block stops, and what a raised shield stops (from the front).
local BLADE_BLOCKS = { Claw = true, Bite = true, Lunge = true }
local SHIELD_BLOCKS = { Claw = true, Bite = true, Lunge = true, Slam = true, Spit = true, Boss = true, Fling = true }
-- Hits a parry can turn back (the attacker staggers): blows, not missiles.
local PARRYABLE = { Claw = true, Bite = true, Lunge = true, Slam = true }
-- Magazine styles that keep a round chambered over a reload.
local CHAMBERED = { Mag = true, Box = true }

local mapParams = RaycastParams.new()
mapParams.FilterType = Enum.RaycastFilterType.Include
mapParams.IgnoreWater = true

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Living infected models with their root within `radius` of `position`.
local function infectedNear(position: Vector3, radius: number): { Model }
	local out = {}
	local folder = workspace:FindFirstChild("Infected")
	if not folder then
		return out
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and humanoid.Health > 0 and root and (root.Position - position).Magnitude <= radius + root.Size.Magnitude / 2 then
				table.insert(out, model)
			end
		end
	end
	return out
end
WeaponService.infectedNear = infectedNear

local function isPlayer(owner: any): boolean
	return typeof(owner) == "Instance" and owner:IsA("Player")
end

local function weaponIn(l: Loadout, slot: number): any
	local id = l.Slots[slot]
	return if id then Weapons.get(id) else nil
end

local function stat(l: Loadout, name: string): number
	return PlayerStats.get(l.Owner, name)
end

-- Rounds a magazine holds; a bow's quiver holds its arrows.
local function magSize(l: Loadout, weapon: any): number
	if weapon.Kind == "Bow" then
		return math.max(1, math.floor((weapon.Quiver or 30) * stat(l, "MagSize") * stat(l, "ReserveAmmo") + 0.5))
	end
	return math.max(1, math.floor((weapon.Mag or 1) * stat(l, "MagSize") + 0.5))
end

local function reserveSize(l: Loadout, weapon: any): number
	if weapon.Kind ~= "Gun" then
		return 0
	end
	return math.floor((weapon.Reserve or 0) * stat(l, "ReserveAmmo") + 0.5)
end

-- Weapons that hold rounds (guns, and bows with their quiver).
local function usesAmmo(weapon: any): boolean
	return weapon ~= nil and (weapon.Kind == "Gun" or weapon.Kind == "Bow")
end

local function downedSlotOf(l: Loadout): number?
	return Weapons.downedSlot(l.Slots)
end

---------------------------------------------------------------------------------------------------
-- Mana (staffs)

local function staffOf(l: Loadout): any
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon and weapon.Kind == "Staff" and weapon.Mana then
			return weapon
		end
	end
	return nil
end

local function manaMax(l: Loadout, staff: any): number
	return staff.Mana.Max + stat(l, "ManaMax")
end

-- The mana a caster has at `t`: refilled at Regen per second while casting, IdleRegen once Delay seconds
-- have passed since the last bolt (both × ManaRegen).
local function manaAt(l: Loadout, staff: any, t: number): number
	local m = l.Mana
	local cfg = staff.Mana
	local mult = stat(l, "ManaRegen")
	local value = m.Value
	local from = m.Stamp
	if t > from then
		local idleAt = m.LastCast + cfg.Delay
		if from < idleAt then
			local stop = math.min(t, idleAt)
			value += (stop - from) * cfg.Regen * mult
			from = stop
		end
		if t > from then
			value += (t - from) * cfg.IdleRegen * mult
		end
	end
	return math.clamp(value, 0, manaMax(l, staff))
end

local function spendMana(l: Loadout, staff: any, cost: number, t: number): boolean
	local value = manaAt(l, staff, t)
	l.Mana.Value = value
	l.Mana.Stamp = t
	if value + 1e-6 < cost then
		return false
	end
	l.Mana.Value = value - cost
	l.Mana.LastCast = t
	return true
end

local function publishMana(l: Loadout, t: number)
	local owner = l.Owner
	if not isPlayer(owner) then
		return
	end
	local staff = staffOf(l)
	if not staff then
		if l.PublishedMana then
			l.PublishedMana = nil
			owner:SetAttribute("Mana", nil)
			owner:SetAttribute("ManaMax", nil)
		end
		return
	end
	local value = math.floor(manaAt(l, staff, t) * 10 + 0.5) / 10
	if value ~= l.PublishedMana then
		l.PublishedMana = value
		owner:SetAttribute("Mana", value)
	end
	owner:SetAttribute("ManaMax", manaMax(l, staff))
end

---------------------------------------------------------------------------------------------------

local function publish(l: Loadout)
	local owner = l.Owner
	if not isPlayer(owner) then
		return
	end
	owner:SetAttribute("Equipped", l.Equipped)
	for slot = 1, 3 do
		local id = l.Slots[slot]
		owner:SetAttribute("Weapon_" .. slot, id)
		owner:SetAttribute("Mag_" .. slot, if id then l.Mag[slot] else nil)
		owner:SetAttribute("Reserve_" .. slot, if id then l.Reserve[slot] else nil)
		owner:SetAttribute("FireMode_" .. slot, if id then l.Modes[slot] else nil)
	end
	owner:SetAttribute("Reloading", if l.Reloading then l.Reloading.Slot else nil)
	owner:SetAttribute("ReloadEnds", if l.Reloading then l.Reloading.Ends else nil)
	publishMana(l, now())
end

-- Shows the equipped weapon in the character's hands for everyone else (a shield or a second pistol in the
-- left hand, the bow in the left).
local function mountVisual(l: Loadout)
	local character = l.Character
	if not character or not character.Parent then
		return
	end
	AssetLoader.removeWeapons(character)
	local weapon = weaponIn(l, l.Equipped)
	if weapon then
		AssetLoader.mountWeaponSet(character, weapon)
		character:SetAttribute("HoldAnim", weapon.Anims.Hold)
		character:SetAttribute("WeaponId", weapon.Id)
	else
		character:SetAttribute("HoldAnim", nil)
		character:SetAttribute("WeaponId", nil)
	end
	character:SetAttribute("Drawing", nil)
end

local function fillSlot(l: Loadout, slot: number, weapon: any)
	if usesAmmo(weapon) then
		l.Mag[slot] = magSize(l, weapon)
		l.Reserve[slot] = reserveSize(l, weapon)
		l.Modes[slot] = (weapon.Modes or { "Semi" })[1]
	else
		l.Mag[slot] = nil
		l.Reserve[slot] = nil
		l.Modes[slot] = if weapon.Modes then weapon.Modes[1] else nil
	end
end

---------------------------------------------------------------------------------------------------
-- Loadouts

-- Gives a squad member their hero's weapons. `primary` overrides the hero's primary (the alternative).
function WeaponService.equipLoadout(owner: any, character: Model, classId: string, primary: string?)
	local class = Classes.get(classId)
	if not class then
		return
	end
	local old = loadouts[owner]
	local t = now()
	local l: Loadout = {
		Owner = owner,
		Character = character,
		Slots = {},
		Mag = {},
		Reserve = {},
		Modes = {},
		Equipped = 1,
		ReadyAt = t + 0.5,
		Reloading = nil,
		NextShot = 0,
		ShotBudget = 0,
		LastShot = 0,
		Shots = {},
		Block = { On = false, Since = 0 },
		MeleeReadyAt = 0,
		MeleeCount = 0,
		Stance = { Ads = false, Sprint = false, Crouch = false },
		Momentum = { Stacks = 0, Ends = 0 },
		Draw = nil,
		Mana = { Value = math.huge, Stamp = t, LastCast = -math.huge },
		PublishedMana = nil,
	}
	l.Slots[1] = if primary and Weapons.get(primary) then primary else class.Primary
	l.Slots[2] = class.Sidearm
	l.Slots[3] = class.Melee
	-- A primary given mid-run (the act III signature) survives respawns.
	if old and old.Slots[1] and old.Slots[1] ~= class.Primary and Weapons.get(old.Slots[1]) and old.Slots[1] ~= l.Slots[1] then
		local kept = Weapons.get(old.Slots[1])
		if kept and (kept.Id == class.Signature or kept.Id == class.AltPrimary) then
			l.Slots[1] = old.Slots[1]
		end
	end
	loadouts[owner] = l
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon then
			fillSlot(l, slot, weapon)
		end
	end
	local staff = staffOf(l)
	if staff then
		l.Mana.Value = manaMax(l, staff)
	end
	mountVisual(l)
	publish(l)
end

-- Replaces the primary (the act III signature weapon), full ammo.
function WeaponService.setPrimary(owner: any, weaponId: string)
	local l = loadouts[owner]
	local weapon = Weapons.get(weaponId)
	if not l or not weapon then
		return
	end
	l.Slots[1] = weaponId
	l.Reloading = nil
	l.Draw = nil
	fillSlot(l, 1, weapon)
	local staff = staffOf(l)
	if staff then
		l.Mana.Value = manaMax(l, staff)
		l.Mana.Stamp = now()
	end
	l.Equipped = 1
	l.ReadyAt = now() + (weapon.Equip or 0.5)
	mountVisual(l)
	publish(l)
end

function WeaponService.primaryOf(owner: any): string?
	local l = loadouts[owner]
	return l and l.Slots[1]
end

-- Refills ammunition: share = 1 is a full reserve on every gun and a full quiver.
function WeaponService.refill(owner: any, share: number?)
	local l = loadouts[owner]
	if not l then
		return
	end
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon and weapon.Kind == "Gun" then
			local full = reserveSize(l, weapon)
			l.Reserve[slot] = math.min(full, (l.Reserve[slot] or 0) + math.ceil(full * (share or 1)))
		elseif weapon and weapon.Kind == "Bow" then
			local full = magSize(l, weapon)
			l.Mag[slot] = math.min(full, (l.Mag[slot] or 0) + math.ceil(full * (share or 1)))
		end
	end
	publish(l)
end

-- Puts rounds back in the equipped weapon (Ammo Siphon; an arrow back in the quiver).
function WeaponService.addToMag(owner: any, rounds: number)
	local l = loadouts[owner]
	local weapon = l and weaponIn(l, l.Equipped)
	if l and weapon and usesAmmo(weapon) then
		l.Mag[l.Equipped] = math.min(magSize(l, weapon), (l.Mag[l.Equipped] or 0) + rounds)
		publish(l)
	end
end

function WeaponService.addMomentum(owner: any, perStack: number, seconds: number, maxStacks: number)
	local l = loadouts[owner]
	if l then
		local t = now()
		if t > l.Momentum.Ends then
			l.Momentum.Stacks = 0
		end
		l.Momentum.Stacks = math.min(maxStacks, l.Momentum.Stacks + 1)
		l.Momentum.Ends = t + seconds
	end
end

-- A caster's mana now (nil without a staff) and its maximum.
function WeaponService.manaOf(owner: any): (number?, number?)
	local l = loadouts[owner]
	local staff = l and staffOf(l)
	if not l or not staff then
		return nil, nil
	end
	return manaAt(l, staff, now()), manaMax(l, staff)
end

function WeaponService.remove(owner: any)
	loadouts[owner] = nil
end

---------------------------------------------------------------------------------------------------
-- Block, parry and the shield (HealthService asks)

-- How a raised guard meets a hit of `kind` from `source`: "Parry" (nothing gets through and the attacker
-- staggers), "Block" with the share that gets through (nil: HealthService's blade rule), or nil (no guard:
-- not blocking, not a melee weapon, a hit this guard can't stop, or from behind).
function WeaponService.defense(character: Model, source: Model?, kind: string?): (string?, number?)
	local owner = PlayerStats.ownerOf(character)
	local l = owner and loadouts[owner]
	if not l or not l.Block.On then
		return nil, nil
	end
	local weapon = weaponIn(l, l.Equipped)
	if not weapon or weapon.Kind ~= "Melee" then
		return nil, nil
	end
	local shield = weapon.Shield
	local stops = if shield then SHIELD_BLOCKS else BLADE_BLOCKS
	if kind and not stops[kind] then
		return nil, nil
	end
	if source then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local pivot = source:GetPivot().Position
		if root then
			local to = pivot - root.Position
			to = Vector3.new(to.X, 0, to.Z)
			local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			-- A blade guards a wide front (as before); a shield the arc it covers.
			local cosLimit = if shield then math.cos(math.rad(shield.Arc / 2)) else 0.2
			if to.Magnitude > 0.1 and look.Magnitude > 0.1 and to.Unit:Dot(look.Unit) < cosLimit then
				return nil, nil -- from the side or behind
			end
		end
	end
	local window = (if shield then shield.Parry else 0.25) * stat(l, "ParryWindow")
	if now() - l.Block.Since <= window and (kind == nil or PARRYABLE[kind]) then
		return "Parry", 0
	end
	if shield then
		-- The blow lands on the shield (everyone close by hears it).
		local root = character:FindFirstChild("HumanoidRootPart")
		if ctx and ctx.Fx and root and root:IsA("BasePart") then
			ctx.Fx("ShieldBlock", { Position = root.Position + root.CFrame.LookVector * 1.5 })
		end
		return "Block", math.clamp(shield.Resist * stat(l, "ShieldResist"), 0, 1)
	end
	return "Block", nil
end

function WeaponService.restoreStamina(character: Model, amount: number)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		Remotes.get("Fx"):FireClient(player, "Stamina", { Amount = amount })
	end
end

---------------------------------------------------------------------------------------------------
-- Reloading

local function finishReload(l: Loadout, slot: number, token: number)
	if not l.Reloading or l.Reloading.Token ~= token then
		return
	end
	local weapon = weaponIn(l, slot)
	l.Reloading = nil
	if not weapon or weapon.Kind ~= "Gun" then
		publish(l)
		return
	end
	local size = magSize(l, weapon)
	-- Magazine guns keep a round chambered; flintlocks, crossbows and the pair just fill up.
	local chambered = if (l.Mag[slot] or 0) > 0 and CHAMBERED[weapon.Reload.Style] then 1 else 0
	local want = math.max(0, size + chambered - (l.Mag[slot] or 0))
	local moved = math.min(want, l.Reserve[slot] or 0)
	l.Mag[slot] = (l.Mag[slot] or 0) + moved
	l.Reserve[slot] = (l.Reserve[slot] or 0) - moved
	publish(l)
end

local function reloadTime(l: Loadout, weapon: any, tactical: boolean): number
	local character = l.Character
	local armMult = if character then (character:GetAttribute("ReloadMult") or 1) else 1
	local speed = stat(l, "ReloadSpeed") * armMult
	if tactical then
		speed *= stat(l, "TacticalReload")
	end
	local base = if tactical then weapon.Reload.Tactical else weapon.Reload.Empty
	return base / math.max(0.2, speed)
end

function WeaponService.reload(owner: any)
	local l = loadouts[owner]
	if not l or l.Reloading then
		return
	end
	local slot = l.Equipped
	local weapon = weaponIn(l, slot)
	if not weapon or weapon.Kind ~= "Gun" or not weapon.Reload then
		return
	end
	local character = l.Character
	-- Downed squad members fight on with their downed weapon, so they can reload it (and nothing else).
	if not character or (character:GetAttribute("Downed") and slot ~= downedSlotOf(l)) or character:GetAttribute("Concussed") then
		return
	end
	local size = magSize(l, weapon)
	if (l.Mag[slot] or 0) >= size or (l.Reserve[slot] or 0) <= 0 then
		return
	end
	reloadToken += 1
	local token = reloadToken
	local tactical = (l.Mag[slot] or 0) > 0
	if weapon.Anims and weapon.Anims.Reload then
		Remotes.get("PlayAnim"):FireAllClients(character, weapon.Anims.Reload, 1)
	end
	if weapon.Reload.Style == "Tube" then
		-- Shell by shell: an opening, one PerRound per shell, firing interrupts.
		local perRound = (weapon.Reload.PerRound or 0.5) / math.max(0.2, stat(l, "ReloadSpeed"))
		local shells = math.min(size - (l.Mag[slot] or 0), l.Reserve[slot] or 0)
		local total = weapon.Reload.Tactical + perRound * shells
		l.Reloading = { Slot = slot, Ends = now() + total, Token = token }
		publish(l)
		task.spawn(function()
			task.wait(weapon.Reload.Tactical)
			for _ = 1, shells do
				task.wait(perRound)
				if not l.Reloading or l.Reloading.Token ~= token or loadouts[owner] ~= l then
					return
				end
				if (l.Reserve[slot] or 0) > 0 and (l.Mag[slot] or 0) < size then
					l.Mag[slot] += 1
					l.Reserve[slot] -= 1
					publish(l)
				end
			end
			if l.Reloading and l.Reloading.Token == token then
				l.Reloading = nil
				publish(l)
			end
		end)
		return
	end
	local duration = reloadTime(l, weapon, tactical)
	l.Reloading = { Slot = slot, Ends = now() + duration, Token = token }
	if isPlayer(owner) then
		owner:SetAttribute("ReloadKind", if tactical then "Tactical" else "Empty")
	end
	publish(l)
	task.delay(duration, function()
		if loadouts[owner] == l then
			finishReload(l, slot, token)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Drawing a bow, charging a staff

local function drawTime(l: Loadout, weapon: any): number
	return weapon.Draw.Time / math.max(0.2, stat(l, "DrawSpeed"))
end

-- How far the current draw has come (0-1) by the server's clock, with a little slack for the network.
local function drawnShare(l: Loadout, weapon: any, slot: number, t: number): number
	local d = l.Draw
	if not d or d.Slot ~= slot or not weapon.Draw then
		return 0
	end
	return math.clamp((t - d.Since + 0.08) / drawTime(l, weapon), 0, 1)
end

local function onDraw(owner: any, on: any)
	local l = loadouts[owner]
	if not l then
		return
	end
	local weapon = weaponIn(l, l.Equipped)
	local character = l.Character
	local t = now()
	l.Draw = nil
	if on == true and weapon and (weapon.Kind == "Bow" or weapon.Kind == "Staff") and character and not character:GetAttribute("Downed") then
		if weapon.Kind == "Bow" then
			if (l.Mag[l.Equipped] or 0) > 0 then
				-- The next arrow is nocked first: a draw starts no sooner than that.
				l.Draw = { Since = math.max(t, l.LastShot + (weapon.Draw.Nock or 0.3) - 0.1), Slot = l.Equipped }
				if ctx.Fx then
					ctx.Fx("BowDraw", { Character = character }) -- the creak, for everyone else
				end
			end
		else
			l.Draw = { Since = t, Slot = l.Equipped }
		end
	end
	if character then
		character:SetAttribute("Drawing", if l.Draw and weapon and weapon.Kind == "Bow" then true else nil)
	end
end

---------------------------------------------------------------------------------------------------
-- Firing and hits

local function cleanupShots(l: Loadout)
	local t = now()
	for id, shot in l.Shots do
		if t - shot.Time > 4 then
			l.Shots[id] = nil
		end
	end
end

local function canFire(l: Loadout, slot: number): boolean
	local character = l.Character
	if not character or not character.Parent or character:GetAttribute("Dead") then
		return false
	end
	if character:GetAttribute("Using") then
		return false
	end
	if character:GetAttribute("Downed") and slot ~= downedSlotOf(l) then
		return false
	end
	return slot == l.Equipped and now() >= l.ReadyAt - 0.15
end

local function shotOriginValid(character: Model, origin: Vector3): boolean
	local head = character:FindFirstChild("Head") :: BasePart?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local anchor = (head and head.Position) or (root and root.Position)
	return anchor ~= nil and (origin - anchor).Magnitude <= 7
end

local function healthRatio(model: Model): number
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return 1
	end
	return humanoid.Health / math.max(1, humanoid.MaxHealth)
end

local function damageModifiers(l: Loadout, shot: Shot?, target: Model, distance: number): number
	local owner = l.Owner
	local mult = 1
	local character = l.Character
	if shot and shot.ColdBlood then
		local cold = PlayerStats.hook(owner, "ColdBlood")
		if cold then
			mult *= cold[2]
		end
	end
	if shot and shot.Mode == "Semi" then
		local semi = PlayerStats.hook(owner, "SemiBonus")
		if semi then
			mult *= semi
		end
	end
	local close = PlayerStats.hook(owner, "CloseQuarters")
	if close and distance <= close[1] then
		mult *= close[2]
	end
	local exe = PlayerStats.hook(owner, "Executioner")
	if exe and healthRatio(target) < exe[1] then
		mult *= exe[2]
	end
	local lastStand = PlayerStats.hook(owner, "LastStand")
	if lastStand and character and healthRatio(character) < lastStand[1] then
		mult *= lastStand[2]
	end
	local crouched = PlayerStats.hook(owner, "Crouched")
	if crouched and l.Stance.Crouch then
		mult *= crouched[1]
	end
	if l.Momentum.Stacks > 0 and now() <= l.Momentum.Ends then
		local momentum = PlayerStats.hook(owner, "Momentum")
		if momentum then
			mult *= 1 + momentum[1] * l.Momentum.Stacks
		end
	end
	return mult
end

-- After a hit lands: the card effects that follow hits and kills, and the confirm the shooter's screen
-- turns into a hit marker, a damage number, a flash on the target and, for a kill, its burst. `position`:
-- where it struck; `kind`: "Ranged", "Spell", "Melee" or "Heavy".
local function afterHit(l: Loadout, target: Model, dealt: number, killed: boolean, zone: string, position: Vector3?, kind: string?)
	local owner = l.Owner
	local lifesteal = PlayerStats.hook(owner, "Lifesteal")
	if lifesteal and l.Character then
		ctx.Health.heal(l.Character, dealt * lifesteal)
	end
	local suppress = PlayerStats.hook(owner, "Suppress")
	if suppress and not killed and ctx.Infected.slow then
		ctx.Infected.slow(target, suppress[1], suppress[2])
	end
	if killed and zone == "Head" then
		local refund = PlayerStats.hook(owner, "HeadshotKillAmmo")
		if refund then
			WeaponService.addToMag(owner, refund)
		end
		local mark = PlayerStats.hook(owner, "HeadshotMark")
		if mark then
			local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				for _, other in infectedNear(root.Position, mark[1]) do
					ctx.Infected.mark(other, mark[2])
				end
			end
		end
	end
	if isPlayer(owner) then
		local at = position
		if not at then
			local part = target:FindFirstChild(if zone == "Head" then "Head" else "UpperTorso") or target:FindFirstChild("HumanoidRootPart")
			at = if part and part:IsA("BasePart") then part.Position else nil
		end
		Remotes.get("Hitmarker"):FireClient(owner, {
			Kill = killed,
			Headshot = zone == "Head",
			Damage = math.floor(dealt + 0.5),
			Position = at,
			Kind = kind or "Ranged",
			Target = target,
		})
	end
end

-- Everything a shot or bolt flies through: the squad, effects, projectiles and deployables.
local function passThrough(): { Instance }
	local exclude: { Instance } = {}
	for _, member in ctx.Squad.targets() do
		table.insert(exclude, member)
	end
	for _, name in { "ClientEffects", "Projectiles", "Deployables" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	return exclude
end

-- The burst of a charged bolt: the Hollow within `radius` take `damage`, less towards the edge.
local function arcaneBurst(l: Loadout, position: Vector3, damage: number, radius: number)
	local owner = l.Owner
	local attacker = if isPlayer(owner) then owner else nil
	for _, model in infectedNear(position, radius) do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local amount = Damage.explosion(damage, radius, (root.Position - position).Magnitude) * stat(l, "GunDamage")
			if amount > 0 then
				ctx.Infected.damage(model, amount, { Attacker = attacker, Zone = "Torso", Kind = "Explosion", Stagger = 0.5, Position = position })
			end
		end
	end
	if ctx.Fx then
		ctx.Fx("ArcaneBurst", { Position = position, Radius = radius })
	end
end

-- A staff's charged bolt: timed like a draw (RMB held Charge.Time), paid in mana, flown here as a
-- projectile that hits what it meets and bursts.
local function fireCharged(l: Loadout, weapon: any, slot: number, origin: Vector3, direction: Vector3, t: number): boolean
	local charge = weapon.Charge
	local d = l.Draw
	l.Draw = nil
	if not charge or not d or d.Slot ~= slot or t - d.Since < charge.Time - 0.15 then
		return false
	end
	if not spendMana(l, weapon, charge.Cost, t) then
		return false
	end
	l.LastShot = t
	local character = l.Character :: Model
	local owner = l.Owner
	local attacker = if isPlayer(owner) then owner else nil
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = passThrough()
	local orb = Instance.new("Model")
	orb.Name = "ChargedBolt"
	local core = Instance.new("Part")
	core.Name = "Glow"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(0.8, 0.8, 0.8)
	core.Material = Enum.Material.Neon
	core.Color = Color3.fromRGB(120, 214, 255)
	core.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = core.Color
	light.Range = 12
	light.Brightness = 2
	light.Parent = core
	core.Parent = orb
	orb.PrimaryPart = core
	Projectiles.launch({
		Origin = origin,
		Velocity = direction * charge.Speed,
		Gravity = 0,
		Radius = 0.4,
		MaxTime = 2.5,
		Visual = orb,
		Params = params,
		OnEnd = function(position, hit)
			local target = hit and ctx.Infected.isInfected(hit.Instance)
			if target then
				local zone = Damage.zoneOfPart(hit.Instance)
				local amount = charge.Damage * (if zone == "Head" then 1.5 else 1) * stat(l, "GunDamage")
				amount *= damageModifiers(l, nil, target, (position - origin).Magnitude)
				local killed = ctx.Infected.damage(target, amount, { Attacker = attacker, Zone = zone, Kind = "Bullet", Stagger = charge.Stagger, Position = position })
				afterHit(l, target, amount, killed, zone, position, "Spell")
			end
			arcaneBurst(l, position, charge.Blast, charge.Radius)
		end,
	})
	Remotes.get("ShotFx"):FireAllClients(character, weapon.Id, origin, direction, 0, { Speed = charge.Speed, Heavy = true })
	if weapon.Anims.Heavy then
		Remotes.get("PlayAnim"):FireAllClients(character, weapon.Anims.Heavy, 1)
	end
	return true
end

local function onFire(owner: any, slot: any, shots: any)
	local l = loadouts[owner]
	if not l or typeof(slot) ~= "number" or typeof(shots) ~= "table" then
		return
	end
	local weapon = weaponIn(l, slot)
	if not weapon or not Weapons.isRanged(weapon) or not canFire(l, slot) then
		return
	end
	local character = l.Character :: Model
	local t = now()
	local interval = 60 / ((weapon.RPM or 60) * stat(l, "FireRate"))
	if weapon.Cycle then
		interval = math.max(interval, weapon.Cycle)
	end
	cleanupShots(l)
	local count = 0
	for _, raw in shots do
		count += 1
		if count > 6 then
			break
		end
		if typeof(raw) ~= "table" then
			continue
		end
		local id, origin, direction, seed = raw.Id, raw.Origin, raw.Direction, raw.Seed
		if typeof(id) ~= "number" or typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or typeof(seed) ~= "number" then
			continue
		end
		local length = direction.Magnitude
		if not (length >= 0.5 and length <= 1.5) or seed ~= seed or not shotOriginValid(character, origin) then
			continue
		end
		local velocity = weapon.Velocity or 2000
		local damageScale = 1
		if weapon.Kind == "Bow" then
			-- One arrow per draw, as far drawn as the server saw it (never further than claimed).
			if (l.Mag[slot] or 0) <= 0 then
				break
			end
			local claimed = if typeof(raw.Draw) == "number" and raw.Draw == raw.Draw then math.clamp(raw.Draw, 0, 1) else 0
			local draw = math.min(claimed, drawnShare(l, weapon, slot, t))
			l.Draw = nil
			character:SetAttribute("Drawing", nil)
			if draw < weapon.Draw.Min then
				break
			end
			local damageShare, speedShare = Weapons.drawScale(weapon, draw)
			damageScale = damageShare
			velocity *= speedShare
		elseif weapon.Kind == "Staff" then
			if raw.Heavy == true then
				fireCharged(l, weapon, slot, origin, direction.Unit, t)
				break
			end
			l.ShotBudget = math.min(3, l.ShotBudget + (t - l.LastShot) / interval)
			if l.ShotBudget < 0.75 then
				continue
			end
			-- No mana, no bolt.
			if not spendMana(l, weapon, weapon.Mana.Cost, t) then
				break
			end
			l.ShotBudget -= 1
		else
			-- Rate limit with a little slack for network jitter: a budget refilled at the fire rate.
			l.ShotBudget = math.min(3, l.ShotBudget + (t - l.LastShot) / interval)
			if l.ShotBudget < 0.75 then
				continue
			end
			if (l.Mag[slot] or 0) <= 0 then
				break
			end
			l.ShotBudget -= 1
		end
		local coldBlood = t - l.LastShot >= 0.8
		-- The pair fires hand over hand: the right pistol with both loaded, then the left.
		local hand = if weapon.Type == "Twin" then (if (l.Mag[slot] or 0) % 2 == 0 then "Right" else "Left") else nil
		l.LastShot = t
		if usesAmmo(weapon) then
			l.Mag[slot] -= 1
		end
		if l.Reloading and weapon.Reload and weapon.Reload.Style == "Tube" then
			l.Reloading = nil
		end
		local pellets = Ballistics.pellets(direction.Unit, 0, (weapon.Pellets or 1) + math.floor(stat(l, "Pellets")), weapon.PelletSpread or 0, seed)
		l.Shots[id] = {
			Origin = origin,
			Direction = direction.Unit,
			Time = t,
			Weapon = weapon,
			Slot = slot,
			Seed = seed,
			Pellets = pellets,
			Pierced = {},
			Hit = {},
			ColdBlood = coldBlood,
			Mode = l.Modes[slot] or "Auto",
			Velocity = velocity,
			DamageScale = damageScale,
		}
		Remotes.get("ShotFx"):FireAllClients(character, weapon.Id, origin, direction.Unit, seed, { Speed = velocity, Hand = hand })
	end
	publish(l)
end

local function onHit(owner: any, hits: any)
	local l = loadouts[owner]
	if not l or typeof(hits) ~= "table" then
		return
	end
	local character = l.Character
	if not character then
		return
	end
	local attacker = if isPlayer(owner) then owner else nil
	local mapFolder = ctx.Map and ctx.Map.Folder
	mapParams.FilterDescendantsInstances = if mapFolder then { mapFolder, workspace.Terrain } else { workspace.Terrain }
	local t = now()
	local processed = 0
	for _, raw in hits do
		processed += 1
		if processed > 40 then
			break
		end
		if typeof(raw) ~= "table" then
			continue
		end
		local shot = l.Shots[raw.Id]
		local part = raw.Part
		local position = raw.Position
		local pellet = raw.Pellet
		if not shot or typeof(part) ~= "Instance" or not part:IsA("BasePart") or typeof(position) ~= "Vector3" then
			continue
		end
		-- NaN or huge coordinates would slip through every distance check below.
		local reach = (position - shot.Origin).Magnitude
		if not (reach < 5000) then
			continue
		end
		if typeof(pellet) ~= "number" or pellet < 1 or pellet > #shot.Pellets then
			pellet = 1
		end
		local weapon = shot.Weapon
		local direction = shot.Pellets[pellet]
		local speed = shot.Velocity
		-- On the path (an arrow or a bolt drops below its line as it flies)?
		local along, off = Ballistics.offLine(shot.Origin, direction, position)
		local maxDrop = 0.5 * (weapon.Drop or 30) * (along / math.max(1, speed)) ^ 2
		if along < -2 or along > speed * (t - shot.Time + 0.6) + 15 or off > 4 + maxDrop then
			continue
		end
		-- Close to the part it claims to hit (targets move during the bullet's flight and the lag).
		if (part.Position - position).Magnitude > math.max(part.Size.Magnitude, 4) + 8 then
			continue
		end
		-- Not through the map.
		local toHit = position - shot.Origin
		if toHit.Magnitude > 1 then
			local blocked = workspace:Raycast(shot.Origin, toHit.Unit * math.max(0, toHit.Magnitude - 1.5), mapParams)
			if blocked then
				continue
			end
		end
		local target = ctx.Infected.isInfected(part)
		if target then
			if shot.Hit[target] then
				continue
			end
			local pierced = shot.Pierced[pellet] or 0
			if pierced > (weapon.Pierce or 0) then
				continue
			end
			shot.Hit[target] = true
			shot.Pierced[pellet] = pierced + 1
			local zone = Damage.zoneOfPart(part)
			local distance = (position - shot.Origin).Magnitude
			local amount = Damage.bullet(weapon, zone, distance, pierced, PlayerStats.all(owner)) * shot.DamageScale
			amount *= damageModifiers(l, shot, target, distance)
			local stagger = if weapon.Stagger then weapon.Stagger * stat(l, "StaggerPower") * shot.DamageScale else nil
			local killed = ctx.Infected.damage(target, amount, {
				Attacker = attacker,
				Zone = zone,
				Kind = "Bullet",
				Stagger = stagger,
				Position = position,
			})
			afterHit(l, target, amount, killed, zone, position, if weapon.Kind == "Staff" then "Spell" else "Ranged")
		elseif weapon.HealAllies then
			-- Healing bolts: a teammate hit heals (the hit may be on a piece of their kit).
			local model = part:FindFirstAncestorOfClass("Model")
			while model and not model:FindFirstChildOfClass("Humanoid") do
				model = model:FindFirstAncestorOfClass("Model")
			end
			local teammate = model and model ~= character and ctx.Squad.isAlive(model) and model or nil
			if teammate and not shot.Hit[teammate] then
				shot.Hit[teammate] = true
				ctx.Health.heal(teammate, weapon.HealAllies * stat(l, "AbilityHealing"))
				if PlayerStats.hook(owner, "HealCleanse") then
					ctx.Health.stopBleeding(teammate)
				end
				if ctx.Fx then
					ctx.Fx("HealBurst", { Position = position, Radius = 2.5 })
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Melee

local function meleeTargets(origin: Vector3, look: Vector3, range: number, arc: number, limit: number): { Model }
	local found: { { Model: Model, Distance: number } } = {}
	local seen: { [Model]: boolean } = {}
	local cosLimit = math.cos(math.rad(arc / 2))
	for _, model in infectedNear(origin, range + 2) do
		if not seen[model] then
			seen[model] = true
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local to = root.Position - origin
				local flat = Vector3.new(to.X, 0, to.Z)
				local distance = flat.Magnitude
				local within = distance <= range + root.Size.X
				if within and (distance < 2 or flat.Unit:Dot(look) >= cosLimit) and math.abs(to.Y) < 9 then
					table.insert(found, { Model = model, Distance = distance })
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	local out = {}
	for i = 1, math.min(limit, #found) do
		table.insert(out, found[i].Model)
	end
	return out
end
WeaponService.meleeTargets = meleeTargets

-- How many infected one swing may hit: the attack's Targets (2 light, 3 heavy by default); a heavy that
-- cleaves (the weapon's, or the Breaker's Brawn) goes through everything in its arc.
local function targetLimit(l: Loadout, attack: any, heavy: boolean): number
	local limit = attack.Targets or (if heavy then 3 else 2)
	if heavy and (attack.Cleave or stat(l, "HeavyCleave") > 0) then
		limit = math.max(limit, 8)
	end
	return limit
end

-- One swing's hits, after its impact time.
local function resolveSwing(l: Loadout, weapon: any, attack: any, heavy: boolean, flatLook: Vector3, damageShare: number): { Model }
	local owner = l.Owner
	local character = l.Character
	if not character then
		return {}
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return {}
	end
	local attacker = if isPlayer(owner) then owner else nil
	local targets = meleeTargets(root.Position, flatLook, attack.Range, attack.Arc, targetLimit(l, attack, heavy))
	for _, target in targets do
		local head = target:FindFirstChild("Head") :: BasePart?
		local zone: Damage.Zone = "Torso"
		if head and not heavy and math.random() < 0.15 then
			zone = "Head"
		end
		local amount = Damage.melee(weapon, heavy, zone, PlayerStats.all(owner)) * damageShare
		amount *= damageModifiers(l, nil, target, 3)
		local stagger = if heavy then (attack :: any).Stagger * stat(l, "StaggerPower") else 0.25
		local killed = ctx.Infected.damage(target, amount, {
			Attacker = attacker,
			Zone = zone,
			Kind = "Melee",
			Stagger = stagger,
			Position = root.Position + flatLook * 3,
		})
		-- The shield bash, and Bash and Hack: thrown back.
		local knock = (if heavy then attack.Knockback else nil) or PlayerStats.hook(owner, "MeleeKnockback")
		if knock and not killed then
			local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
			if troot then
				local away = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
				local push = if away.Magnitude > 0.1 then away.Unit else flatLook
				troot.AssemblyLinearVelocity += push * knock + Vector3.new(0, 10, 0)
			end
		end
		local hitHeal = PlayerStats.hook(owner, "MeleeHitHeal")
		if hitHeal then
			ctx.Health.heal(character, hitHeal)
		end
		if killed then
			local heal = stat(l, "MeleeKillHeal")
			if heal > 0 then
				ctx.Health.heal(character, heal)
			end
			local momentum = PlayerStats.hook(owner, "Momentum")
			if momentum then
				WeaponService.addMomentum(owner, momentum[1], momentum[2], momentum[3])
			end
		end
		afterHit(l, target, amount, killed, zone, nil, if heavy then "Heavy" else "Melee")
	end
	if #targets > 0 and ctx.Fx then
		ctx.Fx("MeleeHit", { Position = root.Position + flatLook * 3, Heavy = heavy, Shield = heavy and weapon.Shield ~= nil, Attacker = character })
	end
	return targets
end

local function onMelee(owner: any, kind: any, look: any)
	local l = loadouts[owner]
	if not l or (kind ~= "Light" and kind ~= "Heavy") or typeof(look) ~= "Vector3" then
		return
	end
	local weapon = weaponIn(l, l.Equipped)
	local character = l.Character
	if not weapon or weapon.Kind ~= "Melee" or not character or character:GetAttribute("Downed") then
		return
	end
	local heavy = kind == "Heavy"
	local attack = if heavy then weapon.Heavy else weapon.Light
	if not attack then
		return
	end
	local t = now()
	if t < l.MeleeReadyAt - 0.1 or t < l.ReadyAt - 0.15 then
		return
	end
	l.MeleeReadyAt = t + attack.Time
	l.MeleeCount += 1
	local anims = weapon.Anims
	local animName = if heavy then anims.Heavy else (anims.Light and anims.Light[(l.MeleeCount % #anims.Light) + 1])
	if animName then
		Remotes.get("PlayAnim"):FireAllClients(character, animName, 1)
	end
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.1 then
		return
	end
	flatLook = flatLook.Unit
	task.delay(attack.Impact, function()
		if loadouts[owner] ~= l or not character.Parent or character:GetAttribute("Downed") then
			return
		end
		resolveSwing(l, weapon, attack, heavy, flatLook, 1)
	end)
end

---------------------------------------------------------------------------------------------------
-- Bots

-- The infected a shot from `origin` meets along its path (straight for fast bullets, falling for arrows
-- and bolts), passing through up to `pierce` of them; stops at the map. Each hit: { Model, Part,
-- Position, Distance, Time }.
local function tracePath(origin: Vector3, direction: Vector3, speed: number, drop: number, range: number, pierce: number, params: RaycastParams): { any }
	local hits = {}
	local velocity = direction * speed
	local maxTime = range / math.max(1, speed)
	local step = if drop > 0 and speed < 1500 then 0.04 else maxTime
	local from = origin
	local elapsed = 0
	local ignore = table.clone(params.FilterDescendantsInstances)
	local localParams = RaycastParams.new()
	localParams.FilterType = Enum.RaycastFilterType.Exclude
	localParams.IgnoreWater = true
	localParams.FilterDescendantsInstances = ignore
	local traveled = 0
	while elapsed < maxTime do
		local nextTime = math.min(maxTime, elapsed + step)
		local to = Ballistics.at(origin, velocity, drop, nextTime)
		local segment = to - from
		local guard = 0
		local stopped = false
		while guard < 6 and segment.Magnitude > 0.01 do
			guard += 1
			local result = workspace:Raycast(from, segment, localParams)
			if not result then
				traveled += segment.Magnitude
				from = to
				break
			end
			local target = ctx.Infected.isInfected(result.Instance)
			local used = (result.Position - from).Magnitude
			traveled += used
			if not target then
				stopped = true
				break
			end
			table.insert(hits, { Model = target, Part = result.Instance, Position = result.Position, Distance = traveled, Time = elapsed + used / math.max(1, speed) })
			if #hits > pierce then
				stopped = true
				break
			end
			table.insert(ignore, target)
			localParams.FilterDescendantsInstances = ignore
			from = result.Position + segment.Unit * 0.05
			segment = to - from
		end
		if stopped then
			break
		end
		elapsed = nextTime
	end
	return hits
end
WeaponService.tracePath = tracePath

-- A bot fires its equipped weapon at a point (a bow at full draw, a staff from its mana). The shot is
-- resolved at once along its path, each hit landing after its travel time. `ally`: a squadmate to heal
-- with a healing bolt instead (the Cleric), hit if nothing is in the way.
function WeaponService.botFire(bot: Model, aimPoint: Vector3, ally: Model?): boolean
	local l = loadouts[bot]
	if not l then
		return false
	end
	local slot = l.Equipped
	local weapon = weaponIn(l, slot)
	if not weapon or not Weapons.isRanged(weapon) then
		return false
	end
	local t = now()
	local interval = 60 / ((weapon.RPM or 60) * stat(l, "FireRate"))
	if weapon.Kind == "Bow" then
		interval = drawTime(l, weapon) + (weapon.Draw.Nock or 0.3)
	end
	if weapon.Cycle then
		interval = math.max(interval, weapon.Cycle)
	end
	if t < l.NextShot or l.Reloading then
		return false
	end
	if weapon.Kind == "Staff" then
		if not spendMana(l, weapon, weapon.Mana.Cost, t) then
			return false
		end
	elseif (l.Mag[slot] or 0) <= 0 then
		if weapon.Kind == "Gun" and (l.Reserve[slot] or 0) > 0 then
			WeaponService.reload(bot)
		elseif slot == 1 and l.Slots[2] then
			l.Equipped = 2
			mountVisual(l)
		end
		return false
	end
	local hand = if weapon.Type == "Twin" then (if (l.Mag[slot] or 0) % 2 == 0 then "Right" else "Left") else nil
	l.NextShot = t + interval
	l.LastShot = t
	if usesAmmo(weapon) then
		l.Mag[slot] -= 1
	end
	local head = bot:FindFirstChild("Head") :: BasePart?
	if not head then
		return false
	end
	local origin = head.Position + Vector3.new(0, -0.2, 0)
	local seed = math.random(1, 2 ^ 30)
	local rng = Random.new(seed)
	local speed = weapon.Velocity or 2000
	local drop = weapon.Drop or 0
	-- Arrows and bolts fall: aim a little above the point so they drop onto it.
	local aim = aimPoint
	if drop > 0 and speed < 1500 then
		local flight = (aimPoint - origin).Magnitude / speed
		aim += Vector3.new(0, 0.5 * drop * flight * flight, 0)
	end
	local spread = (weapon.HipSpread or 2) * 0.6
	local direction = Ballistics.spread((aim - origin).Unit, spread, rng)
	local pellets = Ballistics.pellets(direction, 0, weapon.Pellets or 1, weapon.PelletSpread or 0, seed)
	Remotes.get("ShotFx"):FireAllClients(bot, weapon.Id, origin, direction, seed, { Speed = speed, Hand = hand })
	if ally and weapon.HealAllies then
		-- A healing bolt: lands if the line to the ally is clear of the map.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { bot }
		local result = workspace:Raycast(origin, (aim - origin) * 1.05, params)
		local hitModel = result and result.Instance:FindFirstAncestorOfClass("Model")
		while hitModel and hitModel ~= ally and not hitModel:FindFirstChildOfClass("Humanoid") do
			hitModel = hitModel:FindFirstAncestorOfClass("Model")
		end
		if hitModel == ally then
			local delay = Ballistics.travelTime(result.Distance, speed)
			task.delay(delay, function()
				if ally.Parent and ctx.Squad.isAlive(ally) then
					ctx.Health.heal(ally, weapon.HealAllies * stat(l, "AbilityHealing"))
				end
			end)
		end
	else
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = passThrough()
		local range = if weapon.FalloffEnd then weapon.FalloffEnd * 1.5 else 400
		for _, dir in pellets do
			for index, hit in tracePath(origin, dir, speed, if speed < 1500 then drop else 0, range, weapon.Pierce or 0, params) do
				local target = hit.Model
				local zone = Damage.zoneOfPart(hit.Part)
				local amount = Damage.bullet(weapon, zone, hit.Distance, index - 1, PlayerStats.all(bot)) * 0.85
				task.delay(hit.Time, function()
					if target.Parent then
						ctx.Infected.damage(target, amount, { Zone = zone, Kind = "Bullet", Stagger = weapon.Stagger, Position = hit.Position })
					end
				end)
			end
		end
	end
	-- Single-shot weapons reload by themselves.
	if weapon.AutoReload and (l.Mag[slot] or 0) <= 0 and (l.Reserve[slot] or 0) > 0 then
		task.defer(WeaponService.reload, bot)
	end
	return true
end

function WeaponService.botEquip(bot: Model, slot: number)
	local l = loadouts[bot]
	if l and l.Slots[slot] and l.Equipped ~= slot then
		l.Equipped = slot
		l.Reloading = nil
		l.Draw = nil
		mountVisual(l)
	end
end

function WeaponService.botAmmo(bot: Model): (number, number)
	local l = loadouts[bot]
	if not l then
		return 0, 0
	end
	return l.Mag[l.Equipped] or 0, l.Reserve[l.Equipped] or 0
end

-- What a bot carries, for its AI (BotService; a copy): the equipped slot, the weapon id in each slot, the
-- rounds in each magazine (arrows in a quiver) and reserve and their full sizes, the slot being reloaded
-- (or nil), and a staff's mana.
function WeaponService.botLoadout(bot: Model): any
	local l = loadouts[bot]
	if not l then
		return nil
	end
	local magSizes, reserveSizes = {}, {}
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon and usesAmmo(weapon) then
			magSizes[slot] = magSize(l, weapon)
			reserveSizes[slot] = reserveSize(l, weapon)
		end
	end
	local staff = staffOf(l)
	return {
		Equipped = l.Equipped,
		Slots = table.clone(l.Slots),
		Mag = table.clone(l.Mag),
		Reserve = table.clone(l.Reserve),
		MagSize = magSizes,
		ReserveSize = reserveSizes,
		Reloading = if l.Reloading then l.Reloading.Slot else nil,
		Mana = if staff then manaAt(l, staff, now()) else nil,
		ManaMax = if staff then manaMax(l, staff) else nil,
	}
end

-- A bot swings its melee weapon (`heavy`: the heavy attack). Bots deal 85 %.
function WeaponService.botMelee(bot: Model, look: Vector3, heavy: boolean?): boolean
	local l = loadouts[bot]
	if not l then
		return false
	end
	local weapon = weaponIn(l, l.Equipped)
	local attack = weapon and (if heavy then weapon.Heavy else weapon.Light)
	if not weapon or weapon.Kind ~= "Melee" or not attack then
		return false
	end
	local t = now()
	if t < l.MeleeReadyAt then
		return false
	end
	l.MeleeReadyAt = t + attack.Time
	l.MeleeCount += 1
	local anims = weapon.Anims
	local animName = if heavy then anims.Heavy else (anims.Light and anims.Light[(l.MeleeCount % #anims.Light) + 1])
	if animName then
		Remotes.get("PlayAnim"):FireAllClients(bot, animName, 1)
	end
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		return true
	end
	flat = flat.Unit
	task.delay(attack.Impact, function()
		if loadouts[bot] ~= l or not bot.Parent or bot:GetAttribute("Downed") then
			return
		end
		resolveSwing(l, weapon, attack, heavy == true, flat, 0.85)
	end)
	return true
end

---------------------------------------------------------------------------------------------------

local function onEquip(owner: any, slot: any)
	local l = loadouts[owner]
	if not l or typeof(slot) ~= "number" or not l.Slots[slot] or slot == l.Equipped then
		return
	end
	local character = l.Character
	if character and character:GetAttribute("Downed") and slot ~= downedSlotOf(l) then
		return
	end
	local weapon = weaponIn(l, slot)
	l.Equipped = slot
	l.Reloading = nil
	l.Draw = nil
	l.Block.On = false
	if character then
		character:SetAttribute("Blocking", nil)
	end
	l.ReadyAt = now() + (weapon and weapon.Equip or 0.4) / math.max(0.2, stat(l, "EquipSpeed"))
	if character then
		ctx.Health.cancelUse(character)
	end
	mountVisual(l)
	publish(l)
end

local function onBlock(owner: any, on: any)
	local l = loadouts[owner]
	if l then
		local want = on == true
		if want and not l.Block.On then
			l.Block.Since = now()
		end
		l.Block.On = want
		if l.Character then
			l.Character:SetAttribute("Blocking", want or nil)
		end
	end
end

-- For the tests (tests/check_heroes.luau): the remote handlers take a bot model as the owner too.
WeaponService.Internal = {
	loadout = function(owner: any): any
		return loadouts[owner]
	end,
	fire = onFire,
	hit = onHit,
	melee = onMelee,
	draw = onDraw,
	block = onBlock,
	equip = onEquip,
	manaAt = function(owner: any, t: number?): number?
		local l = loadouts[owner]
		local staff = l and staffOf(l)
		return if l and staff then manaAt(l, staff, t or now()) else nil
	end,
}

function WeaponService.init(context: any)
	ctx = context
	Remotes.get("Fire").OnServerEvent:Connect(onFire)
	Remotes.get("Hit").OnServerEvent:Connect(onHit)
	Remotes.get("Melee").OnServerEvent:Connect(onMelee)
	Remotes.get("Draw").OnServerEvent:Connect(onDraw)
	Remotes.get("Reload").OnServerEvent:Connect(function(player)
		WeaponService.reload(player)
	end)
	Remotes.get("Equip").OnServerEvent:Connect(onEquip)
	Remotes.get("FireMode").OnServerEvent:Connect(function(player, mode)
		local l = loadouts[player]
		local weapon = l and weaponIn(l, l.Equipped)
		if l and weapon and weapon.Modes and typeof(mode) == "string" and table.find(weapon.Modes, mode) then
			l.Modes[l.Equipped] = mode
			publish(l)
		end
	end)
	Remotes.get("Block").OnServerEvent:Connect(onBlock)
	Remotes.get("Stance").OnServerEvent:Connect(function(player, state)
		local l = loadouts[player]
		if not l or typeof(state) ~= "table" then
			return
		end
		l.Stance.Ads = state.Ads == true
		l.Stance.Sprint = state.Sprint == true
		l.Stance.Crouch = state.Crouch == true
		local character = l.Character
		if character then
			character:SetAttribute("Aiming", l.Stance.Ads or nil)
			character:SetAttribute("Sprinting", l.Stance.Sprint or nil)
			character:SetAttribute("Crouching", l.Stance.Crouch or nil)
			-- A fall the client measured: the legs take it (half when rolled).
			local fall = state.Fall
			if typeof(fall) == "number" and fall > 18 and fall < 400 then
				local Movement = require(Shared.Config.Game).Movement
				local amount = (fall - Movement.FallDamageHeight) * Movement.FallDamagePerStud
				if state.Roll == true then
					amount *= 0.5
				end
				ctx.Health.damage(character, amount * 0.5, { Kind = "Fall", Limb = "LeftLeg", Unblockable = true })
				ctx.Health.damage(character, amount * 0.5, { Kind = "Fall", Limb = "RightLeg", Unblockable = true })
			end
		end
	end)
	Remotes.get("Aim").OnServerEvent:Connect(function(player, pitch)
		local character = player.Character
		if character and typeof(pitch) == "number" and pitch == pitch then
			character:SetAttribute("AimPitch", math.clamp(math.floor(pitch * 100) / 100, -1.4, 1.4))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		loadouts[player] = nil
	end)
	-- Mana refilling, for the HUD.
	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if clock < 0.1 then
			return
		end
		clock = 0
		local t = now()
		for owner, l in loadouts do
			if isPlayer(owner) then
				publishMana(l, t)
			end
		end
	end)
end

return WeaponService
