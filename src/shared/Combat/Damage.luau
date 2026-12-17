-- Damage numbers shared by client (hit markers, predicted kills) and server (the real damage).
local Damage = {}

export type Zone = "Head" | "Torso" | "Limb"

local LIMB_OF_PART: { [string]: string } = {
	Head = "Head",
	UpperTorso = "Torso",
	LowerTorso = "Torso",
	HumanoidRootPart = "Torso",
	Torso = "Torso",
	LeftUpperArm = "LeftArm",
	LeftLowerArm = "LeftArm",
	LeftHand = "LeftArm",
	RightUpperArm = "RightArm",
	RightLowerArm = "RightArm",
	RightHand = "RightArm",
	LeftUpperLeg = "LeftLeg",
	LeftLowerLeg = "LeftLeg",
	LeftFoot = "LeftLeg",
	RightUpperLeg = "RightLeg",
	RightLowerLeg = "RightLeg",
	RightFoot = "RightLeg",
}

-- The body limb a part belongs to ("Head", "Torso", "LeftArm", ...), or nil for accessories.
function Damage.limbOf(partName: string): string?
	return LIMB_OF_PART[partName]
end

-- The damage zone of a hit part. Parts that aren't body parts (accessories, armour) count as torso.
function Damage.zoneOf(partName: string): Zone
	local limb = LIMB_OF_PART[partName]
	if limb == "Head" then
		return "Head"
	elseif limb == nil or limb == "Torso" then
		return "Torso"
	end
	return "Limb"
end

-- The zone of a part that was hit. Gear mounted on the infected (Head_Jaw, LeftHand_Claw, ...) carries
-- a Zone attribute naming the body zone it sits on; plain body parts go by their name.
function Damage.zoneOfPart(part: Instance): Zone
	local attribute = part:GetAttribute("Zone")
	if attribute == "Head" or attribute == "Torso" or attribute == "Limb" then
		return attribute
	end
	return Damage.zoneOf(part.Name)
end

-- Distance falloff: 1 up to FalloffStart, MinDamage from FalloffEnd, linear between.
function Damage.falloff(weapon: any, distance: number): number
	local start = weapon.FalloffStart or math.huge
	local finish = weapon.FalloffEnd or math.huge
	local minimum = weapon.MinDamage or 1
	if distance <= start then
		return 1
	elseif distance >= finish then
		return minimum
	end
	local a = (distance - start) / math.max(1, finish - start)
	return 1 + (minimum - 1) * a
end

-- One bullet (or pellet). `stats` is the shooter's stat table (PlayerStats); `pierced` how many infected
-- the bullet already passed through.
function Damage.bullet(weapon: any, zone: Zone, distance: number, pierced: number, stats: { [string]: number }?): number
	local s = stats or {}
	local amount = weapon.Damage or 0
	if zone == "Head" then
		amount *= (weapon.HeadMultiplier or 2.5) * (s.HeadshotDamage or 1)
	elseif zone == "Limb" then
		amount *= weapon.LimbMultiplier or 0.75
	end
	amount *= Damage.falloff(weapon, distance)
	if pierced > 0 then
		amount *= (weapon.PierceFalloff or 0.5) ^ pierced
	end
	amount *= s.GunDamage or 1
	return amount
end

-- A melee swing. `heavy` picks the heavy attack.
function Damage.melee(weapon: any, heavy: boolean, zone: Zone, stats: { [string]: number }?): number
	local s = stats or {}
	local attack = if heavy then weapon.Heavy else weapon.Light
	if not attack then
		return 0
	end
	local amount = attack.Damage
	if zone == "Head" then
		amount *= 1.5
	end
	return amount * (s.MeleeDamage or 1)
end

-- An explosion: full damage within 30 % of the radius, falling to 25 % at the edge, 0 outside.
function Damage.explosion(damage: number, radius: number, distance: number): number
	if distance > radius then
		return 0
	end
	local inner = radius * 0.3
	if distance <= inner then
		return damage
	end
	local a = (distance - inner) / math.max(0.01, radius - inner)
	return damage * (1 - 0.75 * a)
end

return Damage
