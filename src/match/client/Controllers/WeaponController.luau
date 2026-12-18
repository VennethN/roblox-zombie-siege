-- Your weapons on the client (docs/DESIGN.md "Gunplay" and "Heroes"): slots, firing with fire modes, shots
-- simulated here with travel time and drop (hits are reported to the server, which checks them), pierce,
-- spread, recoil, reloads, aiming down sights, the scope and holding your breath, melee light/heavy/block,
-- medical items, throwables and hero skills. The heroes' weapons:
--   Bow: hold LMB to draw (the draw grows to full in Draw.Time; the server times it too), release to loose;
--     a light draw flies slow and hits soft, a full one fast and hard; arrows drop and pierce one. Held at
--     full draw too long the aim starts to shake (Keen Eye holds it steady longer). R lets the string down.
--   Staff: LMB fires bolts while the mana lasts (predicted here, kept by the server); hold RMB to focus and
--     charge, release when charged for a heavy bolt that bursts.
--   Twin flintlocks fire hand over hand and reload by the pair; single-shot weapons (the crossbow, the
--     flintlock) reload by themselves after the shot. The Knight raises the kite shield with V.
-- The ray always comes from FPSCamera.aim() and the visual muzzle from ViewModel.muzzlePosition().
--
--   LMB fire / draw / attack / use · RMB aim / focus and charge / heavy · R reload · V fire mode / block
--   1-5 slots, wheel · G quick throw · Q F skills · H quick bandage · Shift while scoped: hold breath
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared.Config.Weapons)
local Items = require(Shared.Config.Items)
local Classes = require(Shared.Config.Classes)
local Config = require(Shared.Config.Game)
local Remotes = require(Shared.Remotes)
local Ballistics = require(Shared.Combat.Ballistics)
local Stats = require(Shared.Combat.Stats)
local ClientState = require(Shared.UI.ClientState)
local FPSCamera = require(script.Parent.FPSCamera)
local ViewModel = require(script.Parent.ViewModel)
local CombatFx = require(script.Parent.CombatFx)
local EffectsController = require(script.Parent.EffectsController)
local MovementController = require(script.Parent.MovementController)

local LocalPlayer = Players.LocalPlayer

local WeaponController = {}

type Bullet = {
	Id: number,
	Pellet: number,
	Position: Vector3,
	Velocity: Vector3,
	Drop: number,
	Traveled: number,
	MaxDistance: number,
	Pierce: number,
	Ignore: { Instance },
	Tracer: BasePart?,
	MuzzleOffset: Vector3,
	HealAllies: boolean,
	Visual: Instance?, -- an arrow, a bolt or an arcane bolt in flight (instead of a tracer)
	Kind: string?, -- the weapon's Projectile
}

local rng = Random.new()
local shotCounter = rng:NextInteger(1, 1e6)
local bullets: { Bullet } = {}
local pendingShots: { any } = {}
local pendingHits: { any } = {}
local triggerHeld = false
local triggerReleased = true
local burstLeft = 0
local nextShotAt = 0
local equipReadyAt = 0
local unacked: { [number]: number } = { 0, 0, 0 }
local lastMag: { [number]: number } = {}
local adsHeld = false
local bloom = 0
local meleeReadyAt = 0
local meleeCount = 0
local medIndex = 1
local throwIndex = 1
local breathLeft = 4
local breathCooldown = 0
local reloadingAnim = false
-- A reload request waits for the server's Reloading attribute; if it never comes (the server refused:
-- downed on a primary, wrong slot, full mag), the watchdog gives the gun back.
local reloadRequest = 0
local reloadAcked = false
local lastLocalEquip = 0
local lastStance = ""
-- The bow: when the draw began (nil: not drawing), when the next arrow is on the string, how long it has
-- been held at full draw.
local drawStart: number? = nil
local nockReadyAt = 0
local fullDrawSince: number? = nil
-- The staff: the mana as this client predicts it (the server's Mana attribute corrects it), when it last
-- cast, and when RMB began charging a heavy bolt (nil: not charging).
local mana: number? = nil
local lastCast = -math.huge
local chargeStart: number? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

local function now(): number
	return os.clock()
end

local function stat(name: string): number
	local value = LocalPlayer:GetAttribute("Stat_" .. name)
	return if typeof(value) == "number" then value else Stats.get(nil, name)
end

local function character(): Model?
	return LocalPlayer.Character
end

local function alive(): boolean
	local c = character()
	local humanoid = c and c:FindFirstChildOfClass("Humanoid")
	return c ~= nil and humanoid ~= nil and humanoid.Health > 0 and not c:GetAttribute("Dead")
end

local function downed(): boolean
	local c = character()
	return c ~= nil and c:GetAttribute("Downed") == true
end

local function weaponIn(slot: number): any
	local id = LocalPlayer:GetAttribute("Weapon_" .. slot)
	return if typeof(id) == "string" then Weapons.get(id) else nil
end

local function current(): any
	return weaponIn(ClientState.Slot)
end

-- The slot you fight from while downed (the sidearm, or the crossbow or pistols you carry).
local function downedSlot(): number
	return Weapons.downedSlot({ LocalPlayer:GetAttribute("Weapon_1"), LocalPlayer:GetAttribute("Weapon_2"), LocalPlayer:GetAttribute("Weapon_3") }) or 2
end

local function drawTime(weapon: any): number
	return weapon.Draw.Time / math.max(0.2, stat("DrawSpeed"))
end

-- The bow's draw now, 0-1.
local function drawShare(weapon: any): number
	if not drawStart or not weapon or not weapon.Draw then
		return 0
	end
	return math.clamp((now() - drawStart) / drawTime(weapon), 0, 1)
end

local function manaMax(weapon: any): number
	return weapon.Mana.Max + stat("ManaMax")
end

local function serverMag(slot: number): number
	return LocalPlayer:GetAttribute("Mag_" .. slot) or 0
end

-- Rounds in the magazine as this client sees it (server value minus shots it hasn't confirmed yet).
function WeaponController.mag(slot: number): number
	return math.max(0, serverMag(slot) - (unacked[slot] or 0))
end

function WeaponController.reserve(slot: number): number
	return LocalPlayer:GetAttribute("Reserve_" .. slot) or 0
end

local function canAct(): boolean
	return alive() and not ClientState.MenuOpen
end

local function sendStance()
	local key = string.format("%s%s%s", tostring(ClientState.ADS), tostring(ClientState.Sprinting), tostring(ClientState.Crouching))
	if key ~= lastStance then
		lastStance = key
		Remotes.get("Stance"):FireServer({ Ads = ClientState.ADS, Sprint = ClientState.Sprinting, Crouch = ClientState.Crouching })
	end
end

local function setAds(on: boolean)
	local weapon = current()
	if on and not (weapon and Weapons.isRanged(weapon) and canAct()) then
		on = false
	end
	if on and (ClientState.Reloading or ClientState.Sprinting) then
		if ClientState.Sprinting then
			MovementController.stopSprint()
		else
			on = false
		end
	end
	if ClientState.ADS ~= on then
		ClientState.ADS = on
		if on then
			EffectsController.playSound("ADS_In", nil, 1)
		end
		sendStance()
	end
end

---------------------------------------------------------------------------------------------------
-- Equipping

local function equip(slot: number)
	if not canAct() then
		return
	end
	if downed() and slot ~= downedSlot() then
		return
	end
	if slot == ClientState.Slot and slot <= 3 then
		return
	end
	-- Switching lets the string down and drops a charge.
	if drawStart or chargeStart then
		drawStart, chargeStart, fullDrawSince = nil, nil, nil
		Remotes.get("Draw"):FireServer(false)
	end
	if slot == 4 then
		-- Medical: pressing 4 again cycles through what you carry.
		local owned = {}
		for _, id in Items.MedicalOrder do
			if (LocalPlayer:GetAttribute("Item_" .. id) or 0) > 0 then
				table.insert(owned, id)
			end
		end
		if #owned == 0 then
			EffectsController.notify("No medical items", Color3.fromRGB(230, 140, 110))
			return
		end
		if ClientState.Slot == 4 then
			medIndex = medIndex % #owned + 1
		else
			medIndex = math.clamp(medIndex, 1, #owned)
		end
		LocalPlayer:SetAttribute("SelectedMed", owned[medIndex])
	elseif slot == 5 then
		local owned = {}
		for _, id in Items.ThrowableOrder do
			if (LocalPlayer:GetAttribute("Item_" .. id) or 0) > 0 then
				table.insert(owned, id)
			end
		end
		if #owned == 0 then
			EffectsController.notify("No throwables", Color3.fromRGB(230, 140, 110))
			return
		end
		if ClientState.Slot == 5 then
			throwIndex = throwIndex % #owned + 1
		else
			throwIndex = math.clamp(throwIndex, 1, #owned)
		end
		LocalPlayer:SetAttribute("SelectedThrow", owned[throwIndex])
	elseif not weaponIn(slot) then
		return
	end
	if ClientState.Slot == 4 and character() and character():GetAttribute("Using") then
		Remotes.get("UseItem"):FireServer("Cancel")
		ViewModel.stopAction()
	end
	setAds(false)
	ClientState.Slot = slot
	ClientState.Blocking = false
	Remotes.get("Block"):FireServer(false)
	ViewModel.stopAction()
	reloadingAnim = false
	if slot <= 3 then
		local weapon = weaponIn(slot)
		lastLocalEquip = now()
		Remotes.get("Equip"):FireServer(slot)
		ViewModel.setWeapon(weapon and weapon.Id)
		ViewModel.equip()
		equipReadyAt = now() + (weapon and weapon.Equip or 0.4) / math.max(0.2, stat("EquipSpeed"))
		EffectsController.playSound(if weapon and weapon.Kind == "Melee" then "Equip_Melee" elseif weapon and (weapon.Type == "Pistol" or weapon.Type == "Twin" or weapon.Type == "Crossbow") then "Equip_Pistol" else "Equip_Gun", nil, 1)
	else
		ViewModel.setWeapon(nil)
		ViewModel.equip()
		equipReadyAt = now() + 0.25
	end
	LocalPlayer:SetAttribute("ClientSlot", slot)
end
WeaponController.equip = equip

local function cycle(direction: number)
	local slots = {}
	for slot = 1, 3 do
		if weaponIn(slot) then
			table.insert(slots, slot)
		end
	end
	local index = table.find(slots, ClientState.Slot) or 1
	local nextIndex = ((index - 1 + direction) % #slots) + 1
	equip(slots[nextIndex])
end

---------------------------------------------------------------------------------------------------
-- Reloading

local function reloadDuration(weapon: any, tactical: boolean): number
	local c = character()
	local armMult = if c then (c:GetAttribute("ReloadMult") or 1) else 1
	local speed = stat("ReloadSpeed") * armMult
	if tactical then
		speed *= stat("TacticalReload")
	end
	return (if tactical then weapon.Reload.Tactical else weapon.Reload.Empty) / math.max(0.2, speed)
end

local function reload()
	local weapon = current()
	local slot = ClientState.Slot
	if weapon and weapon.Kind == "Bow" and drawStart then
		-- R lets the string down.
		drawStart, fullDrawSince = nil, nil
		Remotes.get("Draw"):FireServer(false)
		return
	end
	if not weapon or weapon.Kind ~= "Gun" or not canAct() or ClientState.Reloading then
		return
	end
	local c = character()
	if c and c:GetAttribute("Concussed") then
		EffectsController.notify("Concussed: you can't reload", Color3.fromRGB(230, 140, 110))
		return
	end
	if downed() and slot ~= downedSlot() then
		return
	end
	local mag = WeaponController.mag(slot)
	local size = math.floor((weapon.Mag or 1) * stat("MagSize") + 0.5)
	if mag >= size or WeaponController.reserve(slot) <= 0 then
		return
	end
	setAds(false)
	ClientState.Reloading = true
	reloadingAnim = true
	reloadRequest += 1
	local request = reloadRequest
	reloadAcked = false
	Remotes.get("Reload"):FireServer()
	task.delay(1, function()
		if request == reloadRequest and not reloadAcked and ClientState.Reloading and not LocalPlayer:GetAttribute("Reloading") then
			ClientState.Reloading = false
			reloadingAnim = false
			ViewModel.stopAction()
		end
	end)
	local style = weapon.Reload.Style
	if style == "Tube" then
		local shells = math.min(size - mag, WeaponController.reserve(slot))
		local per = (weapon.Reload.PerRound or 0.5) / math.max(0.2, stat("ReloadSpeed"))
		ViewModel.play("ReloadShell", weapon.Reload.Tactical + per * shells, { PerRound = per, Opening = weapon.Reload.Tactical })
		EffectsController.playSound("Shell_Insert", nil, 1)
	else
		local tactical = mag > 0
		local duration = reloadDuration(weapon, tactical)
		local kind = if style == "Box" then "ReloadBox" elseif style == "Bolt" then "ReloadBolt" elseif style == "Crossbow" then "ReloadCrossbow" elseif style == "Powder" then "ReloadPowder" elseif style == "Pair" then "ReloadPair" else "ReloadMag"
		ViewModel.play(kind, duration, { Empty = not tactical })
		EffectsController.reloadSounds(style, duration, not tactical)
	end
end
WeaponController.reload = reload

---------------------------------------------------------------------------------------------------
-- Firing

-- What bullets pass through: yourself, effects and props, and (unless they are healing rounds) your
-- squad, players and bots alike.
local function excludeList(hitsSquad: boolean?): { Instance }
	local list: { Instance } = {}
	local c = character()
	if c then
		table.insert(list, c)
	end
	if not hitsSquad then
		for _, player in Players:GetPlayers() do
			if player.Character and player ~= LocalPlayer then
				table.insert(list, player.Character)
			end
		end
		local bots = workspace:FindFirstChild("Bots")
		if bots then
			table.insert(list, bots)
		end
	end
	for _, name in { "ClientEffects", "Deployables", "Projectiles", "Beacons", "Notes", "Supply", "Evac", "SporeClouds" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	table.insert(list, workspace.CurrentCamera)
	return list
end

local function infectedOf(part: Instance): Model?
	local folder = workspace:FindFirstChild("Infected")
	if not folder then
		return nil
	end
	local node: Instance? = part
	while node and node.Parent ~= folder do
		node = node.Parent
	end
	if node and node:IsA("Model") then
		return node
	end
	return nil
end

local function spread(weapon: any): number
	local c = character()
	local humanoid = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local moving = 0
	if root then
		local v = root.AssemblyLinearVelocity
		moving = math.clamp(Vector3.new(v.X, 0, v.Z).Magnitude / 14, 0, 1.5)
	end
	local airborne = humanoid and humanoid.FloorMaterial == Enum.Material.Air
	local a = ClientState.AdsAlpha
	local hip = (weapon.HipSpread or 2) * stat("HipSpread") + (weapon.MoveSpread or 1) * moving + bloom
	local ads = (weapon.AdsSpread or 0.2) + (weapon.MoveSpread or 1) * moving * 0.25
	local value = hip + (ads - hip) * a
	if weapon.Kind == "Bow" then
		-- A light draw wanders; held at full draw too long, the aim starts to shake.
		local share = drawShare(weapon)
		value *= 1.6 - 0.6 * share
		local overhold = weapon.Draw.Overhold * stat("DrawSteady")
		if fullDrawSince and now() - fullDrawSince > overhold then
			value += math.min(4, (now() - fullDrawSince - overhold) * 1.5)
		end
	end
	if airborne then
		value += 2.5
	end
	if ClientState.Crouching then
		value *= 0.8
	end
	if downed() then
		value += 3
	end
	return math.max(0, value)
end

local function makeTracer(): BasePart
	local part = Instance.new("Part")
	part.Name = "Tracer"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 214, 150)
	part.Size = Vector3.new(0.06, 0.06, 3)
	part.Transparency = 0.2
	part.Parent = workspace:FindFirstChild("ClientEffects") or workspace
	return part
end

-- What flies for the heroes' weapons: the arrow itself, a crossbow bolt, an arcane bolt, a lead ball.
local function makeProjectile(weapon: any): Instance?
	local folder = workspace:FindFirstChild("ClientEffects") or workspace
	local kind = weapon.Projectile
	if kind == "Arrow" and weapon.Arrow then
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local template = assets and assets:FindFirstChild(weapon.Arrow)
		if template then
			local arrow = (template :: Model):Clone()
			for _, part in arrow:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.CastShadow = false
				end
			end
			arrow.Parent = folder
			return arrow
		end
	end
	local part = Instance.new("Part")
	part.Name = "Projectile"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	if kind == "Arcane" then
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(0.4, 0.4, 0.4)
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(120, 214, 255)
		local light = Instance.new("PointLight")
		light.Color = part.Color
		light.Range = 10
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = part
	elseif kind == "Bolt" or kind == "Arrow" then
		part.Size = Vector3.new(0.06, 0.06, 1.1)
		part.Material = Enum.Material.Wood
		part.Color = Color3.fromRGB(184, 150, 102)
	else
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(0.14, 0.14, 0.14)
		part.Material = Enum.Material.Metal
		part.Color = Color3.fromRGB(60, 60, 64)
	end
	part.Parent = folder
	return part
end

-- Places a projectile's visual with its tip at `tip`, flying along `direction`.
local function placeProjectile(visual: Instance, tip: Vector3, direction: Vector3)
	local dir = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.zAxis
	if visual:IsA("Model") then
		-- An arrow model: the nock is its pivot, its forward the template's -Y.
		local nock = tip - dir * 2.4
		visual:PivotTo(CFrame.lookAt(nock, nock + dir) * CFrame.Angles(math.pi / 2, 0, 0))
	elseif visual:IsA("BasePart") then
		visual.CFrame = CFrame.lookAt(tip - dir * (visual.Size.Z / 2), tip)
	end
end

local function fireShot(weapon: any, extra: { [string]: any }?)
	local slot = ClientState.Slot
	-- The pair fires hand over hand: the right pistol with both loaded, then the left.
	if weapon.Type == "Twin" then
		ViewModel.setNextHand(if WeaponController.mag(slot) % 2 == 0 then "Right" else "Left")
	end
	local origin, look = FPSCamera.aim()
	local spreadDeg = spread(weapon)
	local direction = Ballistics.spread(look, spreadDeg, rng)
	shotCounter += 1
	local id = shotCounter
	local seed = rng:NextInteger(1, 2 ^ 30)
	local pelletCount = (weapon.Pellets or 1) + math.floor(stat("Pellets"))
	local pellets = Ballistics.pellets(direction, 0, pelletCount, weapon.PelletSpread or 0, seed)
	local muzzle = ViewModel.muzzlePosition() or origin
	local speed = (weapon.Velocity or 2000) * ((extra and extra.SpeedShare) or 1)
	for i, dir in pellets do
		table.insert(bullets, {
			Id = id,
			Pellet = i,
			Position = origin,
			Velocity = dir * speed,
			Drop = weapon.Drop or 30,
			Traveled = 0,
			MaxDistance = math.max(300, (weapon.FalloffEnd or 400) * 1.6),
			Pierce = weapon.Pierce or 0,
			Ignore = {},
			Tracer = if weapon.Projectile then nil elseif i <= 3 then makeTracer() else nil,
			MuzzleOffset = muzzle - origin,
			HealAllies = weapon.HealAllies ~= nil,
			Visual = if weapon.Projectile and i == 1 then makeProjectile(weapon) else nil,
			Kind = weapon.Projectile,
		})
	end
	local shot: { [string]: any } = { Id = id, Origin = origin, Direction = direction, Seed = seed }
	if extra and extra.Draw then
		shot.Draw = extra.Draw
	end
	table.insert(pendingShots, shot)
	if weapon.Kind ~= "Staff" then
		unacked[slot] = (unacked[slot] or 0) + 1
	end
	-- Recoil
	local recoil = weapon.Recoil or {}
	local scale = stat("Recoil") * (if ClientState.ADS then (recoil.AdsScale or 0.75) else 1) * (if ClientState.Crouching then (recoil.CrouchScale or 0.85) else 1)
	local up = (recoil.Up or 1) + rng:NextNumber(-1, 1) * (recoil.UpRandom or 0)
	local side = rng:NextNumber(-1, 1) * (recoil.Side or 0.3) + (recoil.Drift or 0)
	FPSCamera.kick(up * scale, side * scale, recoil.Recover)
	ViewModel.fire(recoil, if ClientState.ADS then 0.6 else 1)
	bloom = math.min(3, bloom + 0.35 * (1 - ClientState.AdsAlpha))
	EffectsController.playSound(weapon.Sound or "Shot_Rifle", nil, 1)
	if WeaponController.mag(slot) <= 0 and weapon.Type == "Pistol" and not weapon.AutoReload then
		ViewModel.setSlideLocked(true)
	end
	MovementController.onFired()
	if weapon.Type == "Twin" then
		ViewModel.setNextHand(if WeaponController.mag(slot) % 2 == 0 then "Right" else "Left")
	end
	-- Single-shot weapons (the crossbow, the flintlocks) reload by themselves.
	if weapon.AutoReload and WeaponController.mag(slot) <= 0 and WeaponController.reserve(slot) > 0 then
		task.delay(0.15, function()
			if current() == weapon and ClientState.Slot == slot and WeaponController.mag(slot) <= 0 and not ClientState.Reloading then
				WeaponController.reload()
			end
		end)
	end
end

-- Lets the bow's arrow fly at the current draw (a release before the lightest draw lets the string down).
local function looseArrow()
	local weapon = current()
	if not weapon or weapon.Kind ~= "Bow" or not drawStart then
		return
	end
	local share = drawShare(weapon)
	drawStart, fullDrawSince = nil, nil
	if share < weapon.Draw.Min or not canAct() or WeaponController.mag(ClientState.Slot) <= 0 then
		Remotes.get("Draw"):FireServer(false)
		return
	end
	local _, speedShare = Weapons.drawScale(weapon, share)
	fireShot(weapon, { Draw = share, SpeedShare = speedShare })
	nockReadyAt = now() + (weapon.Draw.Nock or 0.3)
	ViewModel.play("Nock", weapon.Draw.Nock or 0.3)
end

-- The staff's heavy bolt (RMB held to a full charge): the server flies it and bursts it.
local function fireHeavyBolt(weapon: any)
	local origin, look = FPSCamera.aim()
	shotCounter += 1
	table.insert(pendingShots, { Id = shotCounter, Origin = origin, Direction = look, Seed = 0, Heavy = true })
	mana = math.max(0, (mana or 0) - weapon.Charge.Cost)
	lastCast = now()
	ViewModel.play("StaffHeavy", 0.45)
	FPSCamera.kick(1.6, 0, 0.6)
	local sound = EffectsController.playSound("Staff_Bolt", nil, 1.2)
	if sound then
		sound.PlaybackSpeed *= 0.8 -- the charged bolt, deeper
	end
	MovementController.onFired()
end

local function tryFire(dt: number)
	local weapon = current()
	if not weapon or not canAct() then
		return
	end
	local t = now()
	if ClientState.Sprinting then
		MovementController.stopSprint()
		nextShotAt = math.max(nextShotAt, t + 0.12)
		return
	end
	if t < equipReadyAt then
		return
	end
	local c = character()
	if c and c:GetAttribute("Using") then
		return
	end
	if weapon.Kind ~= "Gun" and weapon.Kind ~= "Staff" then
		return
	end
	local slot = ClientState.Slot
	local mode = LocalPlayer:GetAttribute("FireMode_" .. slot) or (weapon.Modes and weapon.Modes[1]) or "Semi"
	if weapon.Kind == "Staff" then
		-- Bolts from the well: none without the mana for one.
		if t < nextShotAt then
			return
		end
		if (mana or 0) < weapon.Mana.Cost then
			if triggerReleased then
				EffectsController.playSound("Dry_Fire", nil, 0.5)
				triggerReleased = false
			end
			return
		end
		local interval = 60 / ((weapon.RPM or 60) * stat("FireRate"))
		nextShotAt = math.max(t, nextShotAt) + interval
		if nextShotAt < t then
			nextShotAt = t + interval
		end
		triggerReleased = false
		mana = (mana or 0) - weapon.Mana.Cost
		lastCast = t
		fireShot(weapon)
		-- A bolt fired while charging starts the charge over.
		if chargeStart then
			chargeStart = t
			Remotes.get("Draw"):FireServer(true)
		end
		return
	end
	if mode == "Semi" and not triggerReleased then
		return
	end
	if mode == "Burst" and burstLeft <= 0 and not triggerReleased then
		return
	end
	if t < nextShotAt then
		return
	end
	if ClientState.Reloading then
		if weapon.Reload and weapon.Reload.Style == "Tube" and WeaponController.mag(slot) > 0 then
			-- Firing interrupts a shell-by-shell reload.
			ClientState.Reloading = false
			reloadingAnim = false
			ViewModel.stopAction()
		else
			return
		end
	end
	if WeaponController.mag(slot) <= 0 then
		if triggerReleased then
			EffectsController.playSound("Dry_Fire", nil, 1)
			triggerReleased = false
			if WeaponController.reserve(slot) > 0 then
				reload()
			end
		end
		return
	end
	local interval = 60 / ((weapon.RPM or 60) * stat("FireRate"))
	if weapon.Cycle then
		interval = math.max(interval, weapon.Cycle)
	end
	nextShotAt = math.max(t, nextShotAt) + interval
	if nextShotAt < t then
		nextShotAt = t + interval
	end
	if mode == "Burst" then
		if triggerReleased then
			burstLeft = 3
		end
		burstLeft -= 1
		if burstLeft <= 0 then
			nextShotAt = t + interval * 3.5
		end
	end
	triggerReleased = false
	fireShot(weapon)
end

local function stepBullets(dt: number)
	if #bullets == 0 then
		return
	end
	local base = excludeList()
	local healBase: { Instance }? = nil
	local c = character()
	for i = #bullets, 1, -1 do
		local b = bullets[i]
		local ignoreBase = base
		if b.HealAllies then
			healBase = healBase or excludeList(true)
			ignoreBase = healBase :: { Instance }
		end
		local stepVel = b.Velocity + Vector3.new(0, -b.Drop, 0) * dt
		local delta = (b.Velocity + stepVel) * 0.5 * dt
		local from = b.Position
		local done = false
		local remaining = delta
		local guard = 0
		while guard < 4 do
			guard += 1
			local list = table.clone(ignoreBase)
			for _, inst in b.Ignore do
				table.insert(list, inst)
			end
			params.FilterDescendantsInstances = list
			local result = workspace:Raycast(from, remaining, params)
			if not result then
				from += remaining
				break
			end
			local hitPart = result.Instance
			local infected = infectedOf(hitPart)
			if infected then
				table.insert(pendingHits, { Id = b.Id, Pellet = b.Pellet, Part = hitPart, Position = result.Position })
				if b.Kind == "Arcane" then
					EffectsController.spellImpact(result.Position)
				else
					EffectsController.impact(result.Position, result.Normal, "Flesh")
				end
				if b.Pierce > 0 then
					b.Pierce -= 1
					table.insert(b.Ignore, infected)
					local used = (result.Position - from).Magnitude
					local left = remaining.Magnitude - used
					from = result.Position + remaining.Unit * 0.05
					if left <= 0.05 then
						break
					end
					remaining = remaining.Unit * left
				else
					from = result.Position
					done = true
					break
				end
			else
				-- Healing rounds on a teammate (perhaps on a piece of their kit), otherwise the world.
				local model = hitPart:FindFirstAncestorOfClass("Model")
				while model and not model:FindFirstChildOfClass("Humanoid") do
					model = model:FindFirstAncestorOfClass("Model")
				end
				if b.HealAllies and model and model ~= c then
					table.insert(pendingHits, { Id = b.Id, Pellet = b.Pellet, Part = hitPart, Position = result.Position })
				elseif b.Kind == "Arcane" then
					EffectsController.spellImpact(result.Position)
				else
					EffectsController.impact(result.Position, result.Normal, result.Material.Name)
				end
				from = result.Position
				done = true
				break
			end
		end
		b.Traveled += (from - b.Position).Magnitude
		b.Position = from
		b.Velocity = stepVel
		if b.Tracer then
			local converge = math.max(0, 1 - b.Traveled / 40)
			local visual = b.Position + b.MuzzleOffset * converge
			local dir = if b.Velocity.Magnitude > 0 then b.Velocity.Unit else Vector3.zAxis
			local length = math.min(6, math.max(1, b.Traveled))
			b.Tracer.Size = Vector3.new(0.05, 0.05, length)
			b.Tracer.CFrame = CFrame.lookAt(visual - dir * length / 2, visual)
		end
		if b.Visual then
			local converge = math.max(0, 1 - b.Traveled / 25)
			placeProjectile(b.Visual, b.Position + b.MuzzleOffset * converge, b.Velocity)
		end
		if done or b.Traveled >= b.MaxDistance then
			if b.Tracer then
				b.Tracer:Destroy()
			end
			if b.Visual then
				if done and (b.Kind == "Arrow" or b.Kind == "Bolt") then
					-- Arrows and bolts stay stuck where they hit for a moment.
					Debris:AddItem(b.Visual, 3)
				else
					b.Visual:Destroy()
				end
			end
			table.remove(bullets, i)
		end
	end
end

local function flush()
	if #pendingShots > 0 then
		Remotes.get("Fire"):FireServer(ClientState.Slot, pendingShots)
		pendingShots = {}
	end
	if #pendingHits > 0 then
		Remotes.get("Hit"):FireServer(pendingHits)
		pendingHits = {}
	end
end

---------------------------------------------------------------------------------------------------
-- Melee, items, throws, abilities

local function melee(kind: string)
	local weapon = current()
	if not weapon or weapon.Kind ~= "Melee" or not canAct() or downed() then
		return
	end
	local t = now()
	if t < meleeReadyAt or t < equipReadyAt then
		return
	end
	local attack = if kind == "Heavy" then weapon.Heavy else weapon.Light
	if not attack then
		return
	end
	local cost = if kind == "Heavy" then Config.Stamina.HeavyMelee else Config.Stamina.LightMelee
	if not MovementController.spendStamina(cost) then
		return
	end
	meleeReadyAt = t + attack.Time
	meleeCount += 1
	local _, look = FPSCamera.aim()
	Remotes.get("Melee"):FireServer(kind, look)
	CombatFx.meleeSwing(attack, kind == "Heavy", kind == "Heavy" and weapon.Shield ~= nil)
	local anim = if kind == "Heavy" then "MeleeHeavy" elseif meleeCount % 2 == 0 then "MeleeLight2" else "MeleeLight"
	ViewModel.play(anim, attack.Time, { Impact = attack.Impact / attack.Time })
	task.delay(attack.Impact * 0.7, function()
		EffectsController.playSound(if kind == "Heavy" then "Swing_Heavy" else "Swing_Light", nil, 1)
	end)
	MovementController.slowFor(attack.Time * 0.8)
end

local function useSelectedMed()
	local c = character()
	if not c or c:GetAttribute("Using") or downed() then
		return
	end
	local id = LocalPlayer:GetAttribute("SelectedMed")
	local item = typeof(id) == "string" and Items.get(id)
	if not item or (LocalPlayer:GetAttribute("Item_" .. id) or 0) <= 0 then
		equip(4)
		return
	end
	Remotes.get("UseItem"):FireServer(id)
	local duration = (item.UseTime or 2) / math.max(0.25, stat("MedSpeed"))
	ViewModel.play("UseItem", duration, { Item = id })
	EffectsController.playSound(item.Sound or "Bandage", nil, 1)
end

function WeaponController.quickHeal()
	for _, id in { "Bandage", "TraumaPad" } do
		if (LocalPlayer:GetAttribute("Item_" .. id) or 0) > 0 then
			LocalPlayer:SetAttribute("SelectedMed", id)
			if ClientState.Slot ~= 4 then
				equip(4)
				LocalPlayer:SetAttribute("SelectedMed", id)
			end
			useSelectedMed()
			return
		end
	end
	EffectsController.notify("No bandages", Color3.fromRGB(230, 140, 110))
end

local previousSlot = 1
local function throwItem(id: string?)
	if not id or not canAct() or downed() then
		return
	end
	if (LocalPlayer:GetAttribute("Item_" .. id) or 0) <= 0 then
		return
	end
	local origin, look = FPSCamera.aim()
	Remotes.get("Throw"):FireServer(id, origin, look)
	local item = Items.get(id)
	ViewModel.play("Throw", 0.65, { Item = item and item.Model or id })
end

function WeaponController.quickThrow()
	for _, id in Items.ThrowableOrder do
		if (LocalPlayer:GetAttribute("Item_" .. id) or 0) > 0 then
			throwItem(id)
			return
		end
	end
	EffectsController.notify("No throwables", Color3.fromRGB(230, 140, 110))
end

local function ability(slot: string)
	if not canAct() or downed() then
		return
	end
	local ready = LocalPlayer:GetAttribute("CD_" .. slot) or 0
	if workspace:GetServerTimeNow() < ready then
		EffectsController.playSound("UI_Error", nil, 1)
		return
	end
	local classId = LocalPlayer:GetAttribute("Class")
	local class = Classes.get(classId)
	local info = class and (class.Abilities :: any)[slot]
	local origin, look = FPSCamera.aim()
	Remotes.get("Ability"):FireServer(slot, origin, look)
	if info then
		local weapon = current()
		if info.Kind == "Throw" or info.Kind == "ThrowHeal" or info.Kind == "ThrowMark" then
			local item = info.Item and Items.get(info.Item)
			ViewModel.play("Throw", 0.65, { Item = (item and item.Model) or info.Prop or "Frag" })
		elseif info.Kind == "Bolt" or info.Kind == "Nova" then
			-- Spells: a thrust of the staff (anyone else throws).
			if weapon and weapon.Kind == "Staff" then
				ViewModel.play("Cast", 0.5)
			else
				ViewModel.play("Throw", 0.65, { Item = info.Prop or "Fireball" })
			end
		elseif info.Kind == "Barrage" and weapon and weapon.Kind == "Bow" then
			ViewModel.play("Nock", 0.5)
		elseif info.Kind == "Cone" and weapon and weapon.Kind == "Melee" then
			-- Earthsplitter: the blade comes down overhead.
			local impact = info.Params and info.Params.Impact or 0.45
			ViewModel.play("MeleeHeavy", impact + 0.4, { Impact = impact / (impact + 0.4) })
		elseif info.Kind == "SelfBuff" and info.Params and info.Params.HealOverTime then
			ViewModel.play("UseItem", 0.8, { Item = "Adrenaline" })
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Input

local function primaryDown()
	if ClientState.MenuOpen then
		return
	end
	local slot = ClientState.Slot
	if slot == 4 then
		useSelectedMed()
		return
	elseif slot == 5 then
		throwItem(LocalPlayer:GetAttribute("SelectedThrow"))
		task.delay(0.7, function()
			if ClientState.Slot == 5 then
				equip(previousSlot)
			end
		end)
		return
	end
	local weapon = current()
	if weapon and weapon.Kind == "Melee" then
		melee("Light")
		return
	end
	if weapon and weapon.Kind == "Bow" then
		-- Draw: the next arrow first (if the last one just flew), then the string comes back.
		if not canAct() or downed() or now() < equipReadyAt or drawStart then
			return
		end
		if WeaponController.mag(ClientState.Slot) <= 0 then
			EffectsController.playSound("Dry_Fire", nil, 0.5)
			EffectsController.notify("Quiver empty", Color3.fromRGB(230, 140, 110))
			return
		end
		if ClientState.Sprinting then
			MovementController.stopSprint()
		end
		local started = math.max(now(), nockReadyAt)
		drawStart = started
		fullDrawSince = nil
		Remotes.get("Draw"):FireServer(true)
		-- The creak starts with the draw itself (after the nock if the last arrow just flew).
		task.delay(math.max(0, started - now()), function()
			if drawStart == started then
				EffectsController.playSound("Bow_Draw", nil, 1)
			end
		end)
		return
	end
	triggerHeld = true
end

local function primaryUp()
	triggerHeld = false
	triggerReleased = true
	burstLeft = 0
	if drawStart then
		looseArrow()
	end
end

local function secondary(pressed: boolean)
	local weapon = current()
	if weapon and weapon.Kind == "Melee" then
		if pressed then
			melee("Heavy")
		end
		return
	end
	if weapon and weapon.Kind == "Staff" then
		-- Focus and charge; let go at a full charge for the heavy bolt.
		adsHeld = pressed
		setAds(pressed)
		if pressed and canAct() and not downed() then
			chargeStart = now()
			Remotes.get("Draw"):FireServer(true)
		elseif not pressed and chargeStart then
			local held = now() - chargeStart
			chargeStart = nil
			if held >= weapon.Charge.Time and (mana or 0) >= weapon.Charge.Cost and canAct() and not downed() then
				fireHeavyBolt(weapon)
			else
				Remotes.get("Draw"):FireServer(false)
			end
		end
		return
	end
	adsHeld = pressed
	setAds(pressed)
end

local function bind(name: string, handler: (Enum.UserInputState) -> (), ...: Enum.KeyCode | Enum.UserInputType)
	ContextActionService:BindAction(name, function(_, state)
		handler(state)
		return Enum.ContextActionResult.Sink
	end, false, ...)
end

function WeaponController.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			primaryDown()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			secondary(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			primaryUp()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			secondary(false)
		end
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			cycle(if input.Position.Z > 0 then -1 else 1)
		end
	end)
	bind("SiegeFire", function(state)
		if state == Enum.UserInputState.Begin then
			primaryDown()
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			primaryUp()
		end
	end, Enum.KeyCode.ButtonR2)
	local l2Held = false
	bind("SiegeAim", function(state)
		local held = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
		if held ~= l2Held then
			l2Held = held
			secondary(held)
		end
	end, Enum.KeyCode.ButtonL2)
	bind("SiegeReload", function(state)
		if state == Enum.UserInputState.Begin then
			reload()
		end
	end, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
	bind("SiegeMode", function(state)
		local weapon = current()
		if not weapon then
			return
		end
		if weapon.Kind == "Melee" then
			local on = state == Enum.UserInputState.Begin
			if state == Enum.UserInputState.Begin or state == Enum.UserInputState.End then
				ClientState.Blocking = on and canAct()
				Remotes.get("Block"):FireServer(ClientState.Blocking)
			end
		elseif state == Enum.UserInputState.Begin and weapon.Modes and #weapon.Modes > 1 then
			local currentMode = LocalPlayer:GetAttribute("FireMode_" .. ClientState.Slot) or weapon.Modes[1]
			local index = table.find(weapon.Modes, currentMode) or 1
			local mode = weapon.Modes[index % #weapon.Modes + 1]
			Remotes.get("FireMode"):FireServer(mode)
			EffectsController.playSound("Fire_Select", nil, 1)
			EffectsController.notify(mode, Color3.fromRGB(220, 220, 200))
		end
	end, Enum.KeyCode.V, Enum.KeyCode.DPadLeft)
	local slotKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }
	for slot, key in slotKeys do
		bind("SiegeSlot" .. slot, function(state)
			if state == Enum.UserInputState.Begin then
				if slot <= 3 then
					previousSlot = slot
				end
				equip(slot)
			end
		end, key)
	end
	bind("SiegeCycle", function(state)
		if state == Enum.UserInputState.Begin then
			cycle(1)
		end
	end, Enum.KeyCode.ButtonY)
	bind("SiegeThrow", function(state)
		if state == Enum.UserInputState.Begin then
			WeaponController.quickThrow()
		end
	end, Enum.KeyCode.G, Enum.KeyCode.DPadRight)
	bind("SiegeHeal", function(state)
		if state == Enum.UserInputState.Begin then
			WeaponController.quickHeal()
		end
	end, Enum.KeyCode.H, Enum.KeyCode.DPadDown)
	bind("SiegeTorch", function(state)
		if state == Enum.UserInputState.Begin then
			ViewModel.toggleTorch()
			EffectsController.playSound("UI_Click", nil, 0.6)
		end
	end, Enum.KeyCode.L, Enum.KeyCode.DPadUp)
	bind("SiegeAbilityQ", function(state)
		if state == Enum.UserInputState.Begin then
			ability("Q")
		end
	end, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
	bind("SiegeAbilityF", function(state)
		if state == Enum.UserInputState.Begin then
			ability("F")
		end
	end, Enum.KeyCode.F, Enum.KeyCode.ButtonR1)

	-- Server state that changes what you hold.
	for slot = 1, 3 do
		LocalPlayer:GetAttributeChangedSignal("Weapon_" .. slot):Connect(function()
			unacked[slot] = 0
			if ClientState.Slot == slot then
				local weapon = weaponIn(slot)
				ViewModel.setWeapon(weapon and weapon.Id)
				ViewModel.equip()
				equipReadyAt = now() + (weapon and weapon.Equip or 0.4)
			end
		end)
		LocalPlayer:GetAttributeChangedSignal("Mag_" .. slot):Connect(function()
			local value = serverMag(slot)
			local before = lastMag[slot] or value
			lastMag[slot] = value
			if value < before then
				unacked[slot] = math.max(0, (unacked[slot] or 0) - (before - value))
			else
				unacked[slot] = 0
				if slot == ClientState.Slot and value > before then
					ViewModel.setSlideLocked(false)
				end
			end
		end)
	end
	-- The server's mana corrects this client's guess (while casting, a lagging value can't refill it).
	LocalPlayer:GetAttributeChangedSignal("Mana"):Connect(function()
		local value = LocalPlayer:GetAttribute("Mana")
		if typeof(value) ~= "number" then
			mana = nil
		elseif mana and now() - lastCast < 0.35 then
			mana = math.min(mana, value)
		else
			mana = value
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("Reloading"):Connect(function()
		if LocalPlayer:GetAttribute("Reloading") then
			reloadAcked = true
		else
			ClientState.Reloading = false
			if reloadingAnim then
				reloadingAnim = false
			end
		end
	end)
	-- The server can change what you hold (the act III signature weapon, a primary bought at the supply
	-- cache): follow it, unless this is the echo of a switch you just made.
	LocalPlayer:GetAttributeChangedSignal("Equipped"):Connect(function()
		local slot = LocalPlayer:GetAttribute("Equipped")
		if typeof(slot) ~= "number" or slot == ClientState.Slot or now() - lastLocalEquip < 0.6 then
			return
		end
		local weapon = weaponIn(slot)
		if not weapon then
			return
		end
		setAds(false)
		ClientState.Slot = slot
		ClientState.Reloading = false
		ClientState.Blocking = false
		reloadingAnim = false
		ViewModel.stopAction()
		ViewModel.setWeapon(weapon.Id)
		ViewModel.equip()
		equipReadyAt = now() + (weapon.Equip or 0.4) / math.max(0.2, stat("EquipSpeed"))
		LocalPlayer:SetAttribute("ClientSlot", slot)
	end)
	LocalPlayer.CharacterAdded:Connect(function(char)
		ClientState.Slot = 1
		ClientState.ADS = false
		ClientState.AdsAlpha = 0
		ClientState.Reloading = false
		ClientState.Blocking = false
		triggerHeld = false
		unacked = { 0, 0, 0 }
		lastMag = {}
		drawStart, chargeStart, fullDrawSince = nil, nil, nil
		nockReadyAt = 0
		mana = LocalPlayer:GetAttribute("Mana")
		for _, b in bullets do
			if b.Tracer then
				b.Tracer:Destroy()
			end
			if b.Visual then
				b.Visual:Destroy()
			end
		end
		bullets = {}
		task.defer(function()
			local weapon = weaponIn(1)
			ViewModel.setWeapon(weapon and weapon.Id)
			ViewModel.equip()
			equipReadyAt = now() + 0.6
		end)
		char:GetAttributeChangedSignal("Downed"):Connect(function()
			if char:GetAttribute("Downed") then
				setAds(false)
				-- Fight on from the downed slot (the sidearm, or the crossbow or pistols).
				local slot = downedSlot()
				if weaponIn(slot) and ClientState.Slot ~= slot then
					equip(slot)
				end
			elseif ClientState.Slot ~= 1 and downedSlot() ~= 1 and weaponIn(1) then
				equip(1)
			end
		end)
	end)
	Remotes.get("Hitmarker").OnClientEvent:Connect(function(info)
		ClientState.HitMarker:Fire(info)
	end)

	RunService.RenderStepped:Connect(function(dt)
		local weapon = current()
		ClientState.Scope = weapon ~= nil and weapon.Scope == true
		-- Aiming
		if adsHeld and not ClientState.ADS and weapon and Weapons.isRanged(weapon) and not ClientState.Reloading and canAct() then
			setAds(true)
		end
		if ClientState.ADS and (not canAct() or ClientState.Reloading or not weapon or not Weapons.isRanged(weapon)) then
			setAds(false)
		end
		-- The heroes' weapons: the bow's draw, the staff's charge and mana, the pair's next pistol, what is
		-- loaded; the HUD reads them from ClientState.
		local t = now()
		local slot = ClientState.Slot
		local share = 0
		if weapon and weapon.Kind == "Bow" then
			share = drawShare(weapon)
			if share >= 1 then
				fullDrawSince = fullDrawSince or t
			else
				fullDrawSince = nil
			end
			if drawStart and (not canAct() or downed()) then
				drawStart, fullDrawSince = nil, nil
				Remotes.get("Draw"):FireServer(false)
			end
		end
		ClientState.Draw = share
		ViewModel.setDraw(share, weapon ~= nil and weapon.Kind == "Bow" and WeaponController.mag(slot) > 0 and t >= nockReadyAt - 0.12)
		local staff: any = nil
		for s = 1, 3 do
			local w = weaponIn(s)
			if w and w.Kind == "Staff" then
				staff = w
			end
		end
		if staff then
			local max = manaMax(staff)
			if mana == nil then
				mana = LocalPlayer:GetAttribute("Mana") or max
			end
			local rate = (if t - lastCast < staff.Mana.Delay then staff.Mana.Regen else staff.Mana.IdleRegen) * stat("ManaRegen")
			mana = math.min(max, (mana :: number) + rate * dt)
			ClientState.Mana = mana
			ClientState.ManaMax = max
		else
			ClientState.Mana = nil
			ClientState.ManaMax = nil
		end
		local charge = if chargeStart and weapon and weapon.Kind == "Staff" then math.clamp((t - chargeStart) / weapon.Charge.Time, 0, 1) else 0
		if charge >= 1 and ClientState.Charge < 1 then
			EffectsController.playSound("ADS_In", nil, 0.8)
		end
		ClientState.Charge = charge
		ViewModel.setCharge(charge)
		ViewModel.setRounds(if weapon and weapon.Kind == "Gun" then WeaponController.mag(slot) else 1)
		-- A guard you can't hold up any more drops (the shield costs stamina; Aegis makes it free).
		if ClientState.Blocking and ClientState.Stamina <= 0.5 and stat("BlockCost") > 0 then
			ClientState.Blocking = false
			Remotes.get("Block"):FireServer(false)
			EffectsController.notify("Guard broken", Color3.fromRGB(230, 140, 110))
		end
		local adsTime = (weapon and weapon.AdsTime or 0.25) / math.max(0.2, stat("AdsSpeed"))
		local target = if ClientState.ADS then 1 else 0
		local stepSize = dt / math.max(0.05, adsTime)
		ClientState.AdsAlpha = if target > ClientState.AdsAlpha then math.min(1, ClientState.AdsAlpha + stepSize) else math.max(0, ClientState.AdsAlpha - stepSize * 1.3)
		local a = ClientState.AdsAlpha
		local fovMult = if weapon and weapon.AdsFov then 1 + (weapon.AdsFov - 1) * a else 1
		FPSCamera.setFovMultiplier(fovMult)
		local adsSens = LocalPlayer:GetAttribute("Settings_AdsSens") or 0.85
		FPSCamera.setSensitivityScale(1 + (adsSens * fovMult - 1) * a)
		-- Holding your breath behind a scope.
		local scoped = weapon and weapon.Scope and a > 0.9
		if scoped and UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and breathLeft > 0 and now() > breathCooldown then
			ClientState.HoldBreath = true
			breathLeft -= dt
			if breathLeft <= 0 then
				breathCooldown = now() + 3
			end
		else
			ClientState.HoldBreath = false
			breathLeft = math.min(4 * stat("BreathHold"), breathLeft + dt * 0.8)
		end
		bloom = math.max(0, bloom - dt * 4)
		if triggerHeld then
			tryFire(dt)
		end
		stepBullets(dt)
		flush()
		sendStance()
	end)
end

return WeaponController
