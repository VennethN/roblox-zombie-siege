-- Diner upgrades, bought in the Upgrades shop between shifts (docs/DESIGN.md, "Upgrades"). Equipment changes
-- how the stations play; Lobby upgrades add waiting seats and comfort; Decor adds comfort (comfort stretches
-- patience and raises tips: Config.Customers). Each diner has a slot for every one of these from the start
-- (the world builds them hidden), so buying one reveals it.
local Upgrades = {}

export type Upgrade = {
	Id: string,
	Name: string,
	Emoji: string,
	Group: "Grill" | "Fryer" | "Build" | "Drinks" | "Lobby" | "Decor",
	Price: number,
	Rank: number,
	Comfort: number?, -- comfort points (lobby and decor)
	Requires: string?, -- another upgrade that must be owned first
	Blurb: string,
}

Upgrades.List = {
	-- Grill
	{ Id = "grill_six", Name = "Wider Grill", Emoji = "🔥", Group = "Grill", Price = 350, Rank = 2, Blurb = "Six patties on the grill at once." },
	{ Id = "grill_eight", Name = "Double Flat-Top", Emoji = "🔥", Group = "Grill", Price = 1200, Rank = 7, Requires = "grill_six", Blurb = "Eight patties at once." },
	{ Id = "grill_chime", Name = "Doneness Chime", Emoji = "🔔", Group = "Grill", Price = 400, Rank = 3, Blurb = "A soft ding when a side reaches the order's doneness." },
	{ Id = "hot_plate", Name = "Hot Plate", Emoji = "♨️", Group = "Grill", Price = 900, Rank = 6, Blurb = "Cooks 20% faster. Mind the burn." },
	{ Id = "heat_lamp", Name = "Heat Lamp", Emoji = "💡", Group = "Grill", Price = 600, Rank = 4, Blurb = "Patties on the warming tray never cool." },
	-- Fryer
	{ Id = "fryer_third", Name = "Third Basket", Emoji = "🍟", Group = "Fryer", Price = 700, Rank = 5, Blurb = "Fry three batches at once." },
	{ Id = "fryer_timer", Name = "Fryer Timer", Emoji = "⏲️", Group = "Fryer", Price = 350, Rank = 2, Blurb = "A beep when a basket turns golden." },
	-- Build
	{ Id = "build_guide", Name = "Order Guide", Emoji = "📋", Group = "Build", Price = 250, Rank = 1, Blurb = "Lights up the bin of the next ingredient." },
	{ Id = "steady_arm", Name = "Steady Arm", Emoji = "🦾", Group = "Build", Price = 1000, Rank = 8, Blurb = "The drop arm swings slower." },
	-- Drinks
	{ Id = "fill_glow", Name = "Fill-Line Glow", Emoji = "✨", Group = "Drinks", Price = 300, Rank = 3, Blurb = "The fill line glows as the drink nears it." },
	{ Id = "foam_guard", Name = "Foam Guard Nozzles", Emoji = "🥤", Group = "Drinks", Price = 800, Rank = 9, Blurb = "Half the foam: easier to stop on the line." },
	-- Lobby
	{ Id = "seats_6", Name = "More Stools", Emoji = "🪑", Group = "Lobby", Price = 200, Rank = 1, Comfort = 4, Blurb = "Six waiting seats instead of four." },
	{ Id = "seats_8", Name = "Corner Booth", Emoji = "🛋️", Group = "Lobby", Price = 600, Rank = 4, Comfort = 6, Requires = "seats_6", Blurb = "Eight waiting seats." },
	{ Id = "seats_10", Name = "Window Booths", Emoji = "🛋️", Group = "Lobby", Price = 1500, Rank = 8, Comfort = 8, Requires = "seats_8", Blurb = "Ten waiting seats." },
	-- Decor
	{ Id = "plants", Name = "Potted Plants", Emoji = "🪴", Group = "Decor", Price = 180, Rank = 1, Comfort = 4, Blurb = "A little green by the window." },
	{ Id = "posters", Name = "Retro Posters", Emoji = "🖼️", Group = "Decor", Price = 250, Rank = 2, Comfort = 4, Blurb = "Old ads for sodas that never existed." },
	{ Id = "neon_sign", Name = "Neon Sign", Emoji = "🌟", Group = "Decor", Price = 450, Rank = 3, Comfort = 6, Blurb = "Your diner's name in pink neon." },
	{ Id = "checker_floor", Name = "Checkered Floor", Emoji = "🏁", Group = "Decor", Price = 600, Rank = 5, Comfort = 7, Blurb = "Black and white, polished to a shine." },
	{ Id = "jukebox", Name = "Jukebox", Emoji = "🎵", Group = "Decor", Price = 1100, Rank = 6, Comfort = 10, Blurb = "Bubbling lights and golden oldies." },
	{ Id = "chrome_trim", Name = "Chrome Trim", Emoji = "✨", Group = "Decor", Price = 1600, Rank = 9, Comfort = 10, Blurb = "Shiny chrome edges on every counter." },
	{ Id = "fish_tank", Name = "Fish Tank", Emoji = "🐠", Group = "Decor", Price = 2500, Rank = 11, Comfort = 12, Blurb = "A calm tank of bright little fish." },
	{ Id = "milkshake_bar", Name = "Milkshake Bar Look", Emoji = "🥛", Group = "Decor", Price = 4000, Rank = 14, Comfort = 15, Blurb = "Pastel stools and a shake-bar counter front." },
} :: { Upgrade }

local byId: { [string]: Upgrade } = {}
for _, upgrade in Upgrades.List do
	byId[upgrade.Id] = upgrade
end
Upgrades.ById = byId

Upgrades.Groups = { "Grill", "Fryer", "Build", "Drinks", "Lobby", "Decor" }
Upgrades.BaseSeats = 4

function Upgrades.get(id: string?): Upgrade?
	return if id then byId[id] else nil
end

-- Comfort points from a set of owned upgrade ids.
function Upgrades.comfort(owned: { [string]: boolean }): number
	local total = 0
	for id, has in owned do
		local upgrade = byId[id]
		if has and upgrade and upgrade.Comfort then
			total += upgrade.Comfort
		end
	end
	return total
end

-- Waiting seats for a set of owned upgrade ids.
function Upgrades.seats(owned: { [string]: boolean }): number
	if owned.seats_10 then
		return 10
	elseif owned.seats_8 then
		return 8
	elseif owned.seats_6 then
		return 6
	end
	return Upgrades.BaseSeats
end

-- Grill slots and fryer baskets for a set of owned upgrade ids.
function Upgrades.grillSlots(owned: { [string]: boolean }): number
	return if owned.grill_eight then 8 elseif owned.grill_six then 6 else 4
end

function Upgrades.baskets(owned: { [string]: boolean }): number
	return if owned.fryer_third then 3 else 2
end

return Upgrades
