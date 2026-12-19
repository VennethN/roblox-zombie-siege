-- The stalls round Fernhollow's plaza. The world builder puts a counter for each (World handles Shops[id]);
-- walking up to one and pressing its prompt opens that shop's page in the shop window.
local Shops = {}

export type Shop = { Id: string, Name: string, Keeper: string, Emoji: string, Sells: string, Color: Color3 }

Shops.List = {
	{ Id = "Market", Name = "Fernhollow Market", Keeper = "Marta", Emoji = "🧺", Sells = "Staples to buy; your ingredients to sell", Color = Color3.fromRGB(110, 140, 70) },
	{ Id = "Outfitter", Name = "The Outfitter", Keeper = "Rowan", Emoji = "🎣", Sells = "Rods, bows, snares and a truffle hound", Color = Color3.fromRGB(70, 110, 140) },
	{ Id = "Builder", Name = "Builder's Yard", Keeper = "Holt", Emoji = "🔨", Sells = "Tables, stations, pantry, beds, decor and staff", Color = Color3.fromRGB(170, 110, 60) },
	{ Id = "Library", Name = "The Recipe Library", Keeper = "Agnes", Emoji = "📖", Sells = "Recipe cards, unlocked by your reputation", Color = Color3.fromRGB(140, 80, 110) },
} :: { Shop }

function Shops.get(id: string?): Shop?
	for _, shop in Shops.List do
		if shop.Id == id then
			return shop
		end
	end
	return nil
end

return Shops
