-- Gathering tools, sold at the Outfitter. Everyone starts with the Willow Rod, the Hunting Bow and two snares
-- (Config.Economy.Start). A better rod casts further, gets bites sooner, can land rarer fish and lands bigger
-- ones; a better bow draws faster, shoots further and flatter.
local Tools = {}

export type Rod = {
	Id: string,
	Name: string,
	Tier: number,
	Price: number,
	Stars: number, -- reputation needed to buy it
	Range: number, -- longest cast (studs)
	Bite: number, -- multiplier on the wait for a bite (lower is sooner)
	SizeBonus: number, -- added to the size roll (0..1) before clamping: bigger fish
}

export type Bow = {
	Id: string,
	Name: string,
	Tier: number,
	Price: number,
	Stars: number,
	Range: number, -- the server ignores arrows past this distance
	Draw: number, -- seconds to full draw
	Speed: number, -- arrow speed at full draw (studs/s)
	Gravity: number, -- arrow drop (studs/s^2)
}

Tools.Rods = {
	{ Id = "rod_willow", Name = "Willow Rod", Tier = 1, Price = 0, Stars = 0, Range = 40, Bite = 1.0, SizeBonus = 0 },
	{ Id = "rod_carbon", Name = "Carbon Rod", Tier = 2, Price = 450, Stars = 1, Range = 55, Bite = 0.85, SizeBonus = 0.08 },
	{ Id = "rod_master", Name = "Master's Rod", Tier = 3, Price = 2500, Stars = 2, Range = 70, Bite = 0.7, SizeBonus = 0.15 },
	{ Id = "rod_tidecaller", Name = "Tidecaller", Tier = 4, Price = 9000, Stars = 4, Range = 85, Bite = 0.55, SizeBonus = 0.25 },
} :: { Rod }

Tools.Bows = {
	{ Id = "bow_hunting", Name = "Hunting Bow", Tier = 1, Price = 0, Stars = 0, Range = 90, Draw = 0.9, Speed = 140, Gravity = 35 },
	{ Id = "bow_recurve", Name = "Recurve Bow", Tier = 2, Price = 1800, Stars = 1, Range = 120, Draw = 0.7, Speed = 175, Gravity = 30 },
	{ Id = "bow_longbow", Name = "Yew Longbow", Tier = 3, Price = 7000, Stars = 3, Range = 160, Draw = 0.75, Speed = 215, Gravity = 25 },
} :: { Bow }

-- Snares: you own Start; each extra one costs Price * (owned - Start + 1), up to Max.
Tools.Snares = { Start = 2, Max = 6, Price = 250 }

-- The truffle hound: shows and digs up truffles in Whispering Pines (Zones.ForageNodes.truffle.Requires).
Tools.Hound = { Id = "hound", Name = "Truffle Hound", Price = 3000, Stars = 3 }

local function find<T>(list: { T }, id: string?): T?
	for _, entry in list do
		if (entry :: any).Id == id then
			return entry
		end
	end
	return nil
end

function Tools.rod(id: string?): Rod
	return find(Tools.Rods, id) or Tools.Rods[1]
end

function Tools.bow(id: string?): Bow
	return find(Tools.Bows, id) or Tools.Bows[1]
end

-- What the next snare costs a player who owns `owned` (nil: already at the most).
function Tools.snarePrice(owned: number): number?
	if owned >= Tools.Snares.Max then
		return nil
	end
	return Tools.Snares.Price * math.max(1, owned - Tools.Snares.Start + 1)
end

return Tools
