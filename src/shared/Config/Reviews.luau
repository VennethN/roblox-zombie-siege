-- What customers say (docs/DESIGN.md, "Customers"), used by Systems/Service:
--   * Greetings: what a passer-by says at the register while you take their order (regulars say their own
--     Hello line from Config.Regulars).
--   * Reactions: what a passer-by says when they collect their tray, by how well you did (regulars say their
--     own Happy or Unhappy line).
--   * Critics' reviews: when a food critic is served, they write about your diner in one of the town's
--     papers. A review line is picked by the stars the visit earned (Reviews.stars of their total), and its
--     tokens are filled in: {burger} (what they ate, e.g. "medium beef burger") and {diner} (your diner's
--     name). The owner sees it in a pop-up ("Review" remote).
-- Plain text only: emoji are fine, but no other symbols beyond ordinary punctuation (docs/CONTRACT.md, "UI").
local Reviews = {}

-- The papers a critic writes for.
Reviews.Papers = {
	"The Maple Street Gazette",
	"The Daily Griddle",
	"Town & Table",
	"The Evening Bulletin",
	"Burger Beat Weekly",
}

-- Review lines by stars (index = stars, 1 to 5).
Reviews.Lines = {
	{
		"I ordered a {burger} at {diner}. What arrived was a cry for help in a bun. I wish the kitchen well, from a distance.",
		"The {burger} at {diner} was cold where it should be hot, raw where it should be done, and late where it should be early.",
		"{diner} has a lovely neon sign. I suggest reading it from across the street and eating elsewhere.",
		"I have eaten better burgers at a bus stop. The {burger} at {diner} was a collapse of every kind.",
	},
	{
		"The {burger} at {diner} was edible, which is the kindest word I have. The grill and the build board are not yet on speaking terms.",
		"Somewhere inside this {burger} there is a fine burger trying to get out. {diner} has not let it out yet.",
		"{diner} is friendly, quick to smile and slow to get the toppings straight. My {burger} leaned like a tired fence.",
		"A forgettable {burger}. I have already forgotten most of it. {diner} shows promise at the counter, not at the grill.",
	},
	{
		"A perfectly decent {burger}. Nothing wrong with it, nothing to write home about. {diner} is a safe, cheerful stop.",
		"The {burger} at {diner} was honest diner food, honestly made. I wanted a little more care at the grill.",
		"Pleasant, warm and a touch uneven: the {burger} is a fair plate. With more practice {diner} could be very good.",
		"I ate every bite of the {burger} and did not regret it. I did not dream of it either. Solid work from {diner}.",
	},
	{
		"The {burger} at {diner} is a lovely thing: juicy, neat and stacked with care. I will be back, probably on Tuesday.",
		"You can taste the attention in this {burger}. {diner} is cooking with real confidence these days.",
		"A very fine {burger}, fries done right and a drink poured to the line. The kitchen at {diner} knows its business.",
		"I came for the {burger} and stayed for a second look at the menu. {diner} is one of Maple Street's bright spots.",
	},
	{
		"Extraordinary. The {burger} at {diner} is the best thing I have eaten this year. Go now, before the line reaches the corner.",
		"I put down my pen and simply ate. The {burger} was flawless, and {diner} is the finest counter in town.",
		"Every patty turned at the right second, every slice dead centre. {diner} served me a perfect {burger}. Five stars, no question.",
		"A {burger} to remember for a lifetime. {diner} cooks the way a diner should on its very best day.",
	},
} :: { { string } }

-- What a passer-by says while you take their order, by kind (Config.Customers ids); "default" for any other.
Reviews.Greetings = {
	default = { "Hi there! I'm starving.", "Afternoon! Smells great in here.", "Hello! What's good today?", "Hi! I'll take a burger, please." },
	walkin = { "Hi there! I'm starving.", "Afternoon! Smells great in here.", "Hello! One of your burgers, please.", "Hi! Heard good things about this place." },
	kid = { "Can I have a burger? Please please?", "My mom said I can order myself!", "Burger! And fries! Please!", "Hi! I counted my coins already." },
	rusher = { "Quick, I'm on my lunch break!", "Ten minutes, can you do it?", "In a hurry, sorry! Here's my order.", "Fast as you can, please!" },
	picky = { "Exactly as I say it, please.", "Neatly, if you don't mind.", "I'll know if it's crooked.", "Centre everything, please. Everything." },
	hungry = { "Make it a big one!", "I could eat a horse. A burger will do.", "Stack it high, chef!", "Large everything, please!" },
	grill_fan = { "Mind the doneness, chef.", "Get the grill right and we're friends.", "I can taste a minute too long.", "Just the way I said, on the grill." },
	healthy = { "Something fresh, please!", "Lots of greens, light on the rest.", "Just back from a run. Fuel me!", "Keep it light, please." },
	critic = { "Hm. Let's see what you can do.", "I'll be taking notes.", "Surprise me. Pleasantly, ideally.", "Don't mind the notebook." },
	celebrity = { "No photos, please. Just the burger.", "My assistant said this place is the real deal.", "Keep it quiet that I'm here, okay?", "Hello, darling. Make it memorable." },
} :: { [string]: { string } }

-- What a passer-by says when they collect their tray, by the total they gave (bands from the top).
Reviews.Reactions = {
	{ Min = 95, Lines = { "Wow. Perfect. Just perfect!", "That's the best burger I've ever had!", "I'm telling everyone about this place!" } },
	{ Min = 85, Lines = { "Delicious! Thank you!", "That really hit the spot.", "Now that's a proper burger!" } },
	{ Min = 70, Lines = { "Pretty good, thanks!", "Nice one. I'll be back.", "Tasty! Not bad at all." } },
	{ Min = 50, Lines = { "It's okay, I guess.", "Hm. Could be better.", "Not quite what I asked for." } },
	{ Min = 0, Lines = { "Is this even what I ordered?", "I waited all that time for this?", "Never again." } },
} :: { { Min: number, Lines: { string } } }

-- What a customer says when they give up waiting and walk out.
Reviews.Walkouts = { "Forget it. I'm leaving!", "I've waited long enough!", "That's it, I'm going somewhere else.", "Too slow. Bye!" }

local function pick(rng: Random, list: { string }): string
	return list[rng:NextInteger(1, #list)]
end

-- Fills a line's tokens. Function replacements keep names with % signs safe.
local function fill(line: string, burger: string, diner: string): string
	local out = string.gsub(line, "{burger}", function()
		return burger
	end)
	out = string.gsub(out, "{diner}", function()
		return diner
	end)
	return out
end

-- The stars a critic gives for a total score (0-100): 1 to 5.
function Reviews.stars(total: number): number
	return if total >= 90 then 5 elseif total >= 75 then 4 elseif total >= 60 then 3 elseif total >= 40 then 2 else 1
end

-- A critic's review at `stars` (1-5) of the `burger` they ate at `diner`: the text and the paper it's in.
function Reviews.write(rng: Random, stars: number, burger: string, diner: string): (string, string)
	local lines = Reviews.Lines[math.clamp(math.floor(stars + 0.5), 1, #Reviews.Lines)]
	return fill(pick(rng, lines), burger, diner), pick(rng, Reviews.Papers)
end

-- A passer-by's greeting at the register.
function Reviews.greeting(rng: Random, kindId: string): string
	return pick(rng, Reviews.Greetings[kindId] or Reviews.Greetings.default)
end

-- What a passer-by says about their tray at `total`.
function Reviews.reaction(rng: Random, total: number): string
	for _, band in Reviews.Reactions do
		if total >= band.Min then
			return pick(rng, band.Lines)
		end
	end
	return pick(rng, Reviews.Reactions[#Reviews.Reactions].Lines)
end

-- What someone says as they walk out.
function Reviews.walkout(rng: Random): string
	return pick(rng, Reviews.Walkouts)
end

return Reviews
