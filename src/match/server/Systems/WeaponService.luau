-- Guns and melee on the server (docs/DESIGN.md "Gunplay"). The shooter's client simulates its bullets
-- and reports what they hit; the server registers every shot, checks each reported hit (the shot exists,
-- the point lies on its path, the map doesn't block it, travel time is plausible, pierce limits) and
-- deals the damage. Melee swings are resolved here after their impact time. Bots fire through botFire.
--
-- Player attributes for the HUD and the client: Equipped (slot), Weapon_<slot> (id), Mag_<slot>,
-- Reserve_<slot>, FireMode_<slot>, Reloading (slot or nil), ReloadEnds (server time), ReloadKind.
-- Character attributes for other clients' animations: HoldAnim, WeaponId, Aiming, Sprinting, Crouching.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Weapons = require(Shared.Config.Weapons)
local Classes = require(Shared.Config.Classes)
local Remotes = require(Shared.Remotes)
local Ballistics = require(Shared.Combat.Ballistics)
local Damage = require(Shared.Combat.Damage)
local PlayerStats = require(script.Parent.PlayerStats)
local AssetLoader = require(script.Parent.AssetLoader)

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
}

local loadouts: { [any]: Loadout } = {}
local ctx: any
local reloadToken = 0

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
end

local function weaponIn(l: Loadout, slot: number): any
	local id = l.Slots[slot]
	return if id then Weapons.get(id) else nil
end

local function stat(l: Loadout, name: string): number
	return PlayerStats.get(l.Owner, name)
end

local function magSize(l: Loadout, weapon: any): number
	return math.max(1, math.floor((weapon.Mag or 1) * stat(l, "MagSize") + 0.5))
end

local function reserveSize(l: Loadout, weapon: any): number
	return math.floor((weapon.Reserve or 0) * stat(l, "ReserveAmmo") + 0.5)
end

-- Shows the equipped weapon in the character's hand for everyone else.
local function mountVisual(l: Loadout)
	local character = l.Character
	if not character or not character.Parent then
		return
	end
	AssetLoader.removeWeapons(character)
	local weapon = weaponIn(l, l.Equipped)
	if weapon then
		AssetLoader.mountWeapon(character, weapon.Model, "RightHand")
		character:SetAttribute("HoldAnim", weapon.Anims.Hold)
		character:SetAttribute("WeaponId", weapon.Id)
	else
		character:SetAttribute("HoldAnim", nil)
		character:SetAttribute("WeaponId", nil)
	end
end

---------------------------------------------------------------------------------------------------
-- Loadouts

-- Gives a squad member their class loadout. `primary` overrides the class's primary (alt primary).
function WeaponService.equipLoadout(owner: any, character: Model, classId: string, primary: string?)
	local class = Classes.get(classId)
	if not class then
		return
	end
	local old = loadouts[owner]
	local l: Loadout = {
		Owner = owner,
		Character = character,
		Slots = {},
		Mag = {},
		Reserve = {},
		Modes = {},
		Equipped = 1,
		ReadyAt = now() + 0.5,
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
	}
	l.Slots[1] = if primary and Weapons.get(primary) then primary else class.Primary
	l.Slots[2] = class.Sidearm
	l.Slots[3] = class.Melee
	-- A primary bought mid-run survives respawns.
	if old and old.Slots[1] and old.Slots[1] ~= class.Primary and Weapons.get(old.Slots[1]) then
		l.Slots[1] = old.Slots[1]
	end
	loadouts[owner] = l
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon and weapon.Kind == "Gun" then
			l.Mag[slot] = magSize(l, weapon)
			l.Reserve[slot] = reserveSize(l, weapon)
			l.Modes[slot] = (weapon.Modes or { "Semi" })[1]
		end
	end
	mountVisual(l)
	publish(l)
end

-- Replaces the primary (supply drop purchase, signature weapon), full ammo.
function WeaponService.setPrimary(owner: any, weaponId: string)
	local l = loadouts[owner]
	local weapon = Weapons.get(weaponId)
	if not l or not weapon then
		return
	end
	l.Slots[1] = weaponId
	l.Reloading = nil
	if weapon.Kind == "Gun" then
		l.Mag[1] = magSize(l, weapon)
		l.Reserve[1] = reserveSize(l, weapon)
		l.Modes[1] = (weapon.Modes or { "Semi" })[1]
	else
		l.Mag[1] = nil
		l.Reserve[1] = nil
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

-- Refills reserve ammo: share = 1 is a full reserve on every gun.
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
		end
	end
	publish(l)
end

-- Puts rounds back in the equipped gun's magazine (Ammo Siphon).
function WeaponService.addToMag(owner: any, rounds: number)
	local l = loadouts[owner]
	local weapon = l and weaponIn(l, l.Equipped)
	if l and weapon and weapon.Kind == "Gun" then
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

function WeaponService.remove(owner: any)
	loadouts[owner] = nil
end

---------------------------------------------------------------------------------------------------
-- Block and parry (HealthService asks)

function WeaponService.defense(character: Model, source: Model?): string?
	local owner = PlayerStats.ownerOf(character)
	local l = owner and loadouts[owner]
	if not l or not l.Block.On then
		return nil
	end
	local weapon = weaponIn(l, l.Equipped)
	if not weapon or weapon.Kind ~= "Melee" then
		return nil
	end
	if source then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local pivot = source:GetPivot().Position
		if root then
			local to = pivot - root.Position
			to = Vector3.new(to.X, 0, to.Z)
			local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			if to.Magnitude > 0.1 and look.Magnitude > 0.1 and to.Unit:Dot(look.Unit) < 0.2 then
				return nil -- hit from behind
			end
		end
	end
	local window = 0.25 * stat(l, "ParryWindow")
	if now() - l.Block.Since <= window then
		return "Parry"
	end
	return "Block"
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
	if not weapon then
		publish(l)
		return
	end
	local size = magSize(l, weapon)
	local chambered = if (l.Mag[slot] or 0) > 0 and weapon.Reload.Style ~= "Tube" then 1 else 0
	local want = size + chambered - (l.Mag[slot] or 0)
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
	-- Downed players fight on with the sidearm, so they can reload it (and nothing else).
	if not character or (character:GetAttribute("Downed") and slot ~= 2) or character:GetAttribute("Concussed") then
		return
	end
	local size = magSize(l, weapon)
	if (l.Mag[slot] or 0) >= size or (l.Reserve[slot] or 0) <= 0 then
		return
	end
	reloadToken += 1
	local token = reloadToken
	local tactical = (l.Mag[slot] or 0) > 0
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
-- Firing and hits

local function cleanupShots(l: Loadout)
	local t = now()
	for id, shot in l.Shots do
		if t - shot.Time > 3 then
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
	if character:GetAttribute("Downed") and slot ~= 2 then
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

local function onFire(player: Player, slot: any, shots: any)
	local l = loadouts[player]
	if not l or typeof(slot) ~= "number" or typeof(shots) ~= "table" then
		return
	end
	local weapon = weaponIn(l, slot)
	if not weapon or weapon.Kind ~= "Gun" or not canFire(l, slot) then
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
		if not (length >= 0.5 and length <= 1.5) or typeof(seed) ~= "number" or seed ~= seed or not shotOriginValid(character, origin) then
			continue
		end
		-- Rate limit with a little slack for network jitter: a budget refilled at the fire rate.
		l.ShotBudget = math.min(3, l.ShotBudget + (t - l.LastShot) / interval)
		if l.ShotBudget < 0.75 then
			continue
		end
		if (l.Mag[slot] or 0) <= 0 then
			break
		end
		l.ShotBudget -= 1
		local coldBlood = t - l.LastShot >= 0.8
		l.LastShot = t
		l.Mag[slot] -= 1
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
		}
		Remotes.get("ShotFx"):FireAllClients(character, weapon.Id, origin, direction.Unit, seed)
	end
	publish(l)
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

local function afterHit(l: Loadout, target: Model, dealt: number, killed: boolean, zone: string)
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
		Remotes.get("Hitmarker"):FireClient(owner, { Kill = killed, Headshot = zone == "Head" })
	end
end

local function onHit(player: Player, hits: any)
	local l = loadouts[player]
	if not l or typeof(hits) ~= "table" then
		return
	end
	local character = l.Character
	if not character then
		return
	end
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
		-- On the path?
		local along, off = Ballistics.offLine(shot.Origin, direction, position)
		local maxDrop = 0.5 * (weapon.Drop or 30) * (along / (weapon.Velocity or 2000)) ^ 2
		if along < -2 or along > (weapon.Velocity or 2000) * (t - shot.Time + 0.6) + 15 or off > 4 + maxDrop then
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
			local amount = Damage.bullet(weapon, zone, distance, pierced, PlayerStats.all(player))
			amount *= damageModifiers(l, shot, target, distance)
			local stagger = if weapon.Stagger then weapon.Stagger * stat(l, "StaggerPower") else nil
			local killed = ctx.Infected.damage(target, amount, {
				Attacker = player,
				Zone = zone,
				Kind = "Bullet",
				Stagger = stagger,
				Position = position,
			})
			afterHit(l, target, amount, killed, zone)
		elseif weapon.HealAllies then
			-- Healing rounds: a teammate hit heals (the hit may be on a piece of their kit).
			local model = part:FindFirstAncestorOfClass("Model")
			while model and not model:FindFirstChildOfClass("Humanoid") do
				model = model:FindFirstAncestorOfClass("Model")
			end
			local teammate = model and model ~= character and ctx.Squad.isAlive(model) and model or nil
			if teammate and not shot.Hit[teammate] then
				shot.Hit[teammate] = true
				ctx.Health.heal(teammate, weapon.HealAllies)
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

local function onMelee(player: Player, kind: any, look: any)
	local l = loadouts[player]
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
		if loadouts[player] ~= l or not character.Parent or character:GetAttribute("Downed") then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local limit = if heavy and attack.Cleave then 6 elseif heavy then 3 else 2
		local targets = meleeTargets(root.Position, flatLook, attack.Range, attack.Arc, limit)
		for _, target in targets do
			local head = target:FindFirstChild("Head") :: BasePart?
			local zone: Damage.Zone = "Torso"
			if head and not heavy and math.random() < 0.15 then
				zone = "Head"
			end
			local amount = Damage.melee(weapon, heavy, zone, PlayerStats.all(player))
			amount *= damageModifiers(l, nil, target, 3)
			local stagger = if heavy then (attack :: any).Stagger * stat(l, "StaggerPower") else 0.25
			local killed = ctx.Infected.damage(target, amount, {
				Attacker = player,
				Zone = zone,
				Kind = "Melee",
				Stagger = stagger,
				Position = root.Position + flatLook * 3,
			})
			local knock = PlayerStats.hook(player, "MeleeKnockback")
			if knock and not killed then
				local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
				if troot then
					troot.AssemblyLinearVelocity += flatLook * knock + Vector3.new(0, 10, 0)
				end
			end
			local hitHeal = PlayerStats.hook(player, "MeleeHitHeal")
			if hitHeal then
				ctx.Health.heal(character, hitHeal)
			end
			if killed then
				local heal = stat(l, "MeleeKillHeal")
				if heal > 0 then
					ctx.Health.heal(character, heal)
				end
				local momentum = PlayerStats.hook(player, "Momentum")
				if momentum then
					WeaponService.addMomentum(player, momentum[1], momentum[2], momentum[3])
				end
			end
			afterHit(l, target, amount, killed, zone)
		end
		if #targets > 0 then
			ctx.Fx("MeleeHit", { Position = root.Position + flatLook * 3, Heavy = heavy })
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Bots

-- A bot fires its equipped gun at a point. The bullet is resolved at once (with its travel delay).
function WeaponService.botFire(bot: Model, aimPoint: Vector3): boolean
	local l = loadouts[bot]
	if not l then
		return false
	end
	local weapon = weaponIn(l, l.Equipped)
	if not weapon or weapon.Kind ~= "Gun" then
		return false
	end
	local t = now()
	local interval = 60 / (weapon.RPM or 60)
	if weapon.Cycle then
		interval = math.max(interval, weapon.Cycle)
	end
	if t < l.NextShot or l.Reloading then
		return false
	end
	if (l.Mag[l.Equipped] or 0) <= 0 then
		if (l.Reserve[l.Equipped] or 0) > 0 then
			WeaponService.reload(bot)
		elseif l.Equipped == 1 then
			l.Equipped = 2
			mountVisual(l)
		end
		return false
	end
	l.NextShot = t + interval
	l.Mag[l.Equipped] -= 1
	local head = bot:FindFirstChild("Head") :: BasePart?
	if not head then
		return false
	end
	local origin = head.Position + Vector3.new(0, -0.2, 0)
	local seed = math.random(1, 2 ^ 30)
	local rng = Random.new(seed)
	local spread = (weapon.HipSpread or 2) * 0.6
	local direction = Ballistics.spread((aimPoint - origin).Unit, spread, rng)
	local pellets = Ballistics.pellets(direction, 0, weapon.Pellets or 1, weapon.PelletSpread or 0, seed)
	Remotes.get("ShotFx"):FireAllClients(bot, weapon.Id, origin, direction, seed)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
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
	params.FilterDescendantsInstances = exclude
	local range = weapon.FalloffEnd and weapon.FalloffEnd * 1.5 or 400
	for _, dir in pellets do
		local result = workspace:Raycast(origin, dir * range, params)
		if result then
			local target = ctx.Infected.isInfected(result.Instance)
			if target then
				local zone = Damage.zoneOfPart(result.Instance)
				local amount = Damage.bullet(weapon, zone, result.Distance, 0, PlayerStats.all(bot)) * 0.85
				local delay = Ballistics.travelTime(result.Distance, weapon.Velocity or 2000)
				task.delay(delay, function()
					if target.Parent then
						ctx.Infected.damage(target, amount, { Zone = zone, Kind = "Bullet", Stagger = weapon.Stagger, Position = result.Position })
					end
				end)
			end
		end
	end
	return true
end

function WeaponService.botEquip(bot: Model, slot: number)
	local l = loadouts[bot]
	if l and l.Slots[slot] and l.Equipped ~= slot then
		l.Equipped = slot
		l.Reloading = nil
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
-- rounds in each magazine and reserve and their full sizes, and the slot being reloaded (or nil).
function WeaponService.botLoadout(bot: Model): any
	local l = loadouts[bot]
	if not l then
		return nil
	end
	local magSizes, reserveSizes = {}, {}
	for slot = 1, 3 do
		local weapon = weaponIn(l, slot)
		if weapon and weapon.Kind == "Gun" then
			magSizes[slot] = magSize(l, weapon)
			reserveSizes[slot] = reserveSize(l, weapon)
		end
	end
	return {
		Equipped = l.Equipped,
		Slots = table.clone(l.Slots),
		Mag = table.clone(l.Mag),
		Reserve = table.clone(l.Reserve),
		MagSize = magSizes,
		ReserveSize = reserveSizes,
		Reloading = if l.Reloading then l.Reloading.Slot else nil,
	}
end

function WeaponService.botMelee(bot: Model, look: Vector3): boolean
	local l = loadouts[bot]
	if not l then
		return false
	end
	local weapon = weaponIn(l, l.Equipped)
	if not weapon or weapon.Kind ~= "Melee" or not weapon.Light then
		return false
	end
	local t = now()
	if t < l.MeleeReadyAt then
		return false
	end
	l.MeleeReadyAt = t + weapon.Light.Time
	l.MeleeCount += 1
	local anims = weapon.Anims.Light
	if anims then
		Remotes.get("PlayAnim"):FireAllClients(bot, anims[(l.MeleeCount % #anims) + 1], 1)
	end
	task.delay(weapon.Light.Impact, function()
		local root = bot:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not bot.Parent then
			return
		end
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.1 then
			return
		end
		for _, target in meleeTargets(root.Position, flat.Unit, weapon.Light.Range, weapon.Light.Arc, 2) do
			ctx.Infected.damage(target, weapon.Light.Damage * 0.85, { Zone = "Torso", Kind = "Melee", Stagger = 0.25 })
		end
	end)
	return true
end

---------------------------------------------------------------------------------------------------

function WeaponService.init(context: any)
	ctx = context
	Remotes.get("Fire").OnServerEvent:Connect(onFire)
	Remotes.get("Hit").OnServerEvent:Connect(onHit)
	Remotes.get("Melee").OnServerEvent:Connect(onMelee)
	Remotes.get("Reload").OnServerEvent:Connect(function(player)
		WeaponService.reload(player)
	end)
	Remotes.get("Equip").OnServerEvent:Connect(function(player, slot)
		local l = loadouts[player]
		if not l or typeof(slot) ~= "number" or not l.Slots[slot] or slot == l.Equipped then
			return
		end
		local character = l.Character
		if character and character:GetAttribute("Downed") and slot ~= 2 then
			return
		end
		local weapon = weaponIn(l, slot)
		l.Equipped = slot
		l.Reloading = nil
		l.Block.On = false
		l.ReadyAt = now() + (weapon and weapon.Equip or 0.4) / math.max(0.2, stat(l, "EquipSpeed"))
		if character then
			ctx.Health.cancelUse(character)
		end
		mountVisual(l)
		publish(l)
	end)
	Remotes.get("FireMode").OnServerEvent:Connect(function(player, mode)
		local l = loadouts[player]
		local weapon = l and weaponIn(l, l.Equipped)
		if l and weapon and weapon.Modes and typeof(mode) == "string" and table.find(weapon.Modes, mode) then
			l.Modes[l.Equipped] = mode
			publish(l)
		end
	end)
	Remotes.get("Block").OnServerEvent:Connect(function(player, on)
		local l = loadouts[player]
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
	end)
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
end

return WeaponService
