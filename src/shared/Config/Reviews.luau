-- What food critics write about your restaurant (docs/DESIGN.md, "Service"). When a critic is served, the
-- Restaurant system picks one of the lines below for the dish's rating (1 to 5) and one of the valley's
-- papers, fills in the dish and the restaurant, and sends the review to the owner ("Review" remote).
--
-- Tokens in a line: {dish} (the dish's name) and {restaurant} (the restaurant's name). Plain text only:
-- no symbols beyond ordinary punctuation (docs/CONTRACT.md, "UI": glyphs).
local Reviews = {}

-- The papers a critic writes for.
Reviews.Papers = {
	"The Fernhollow Gazette",
	"Valley Table Weekly",
	"The Saltspray Courier",
	"Pines & Plates",
	"The Highland Supper Club",
}

-- Review lines by rating (index = the dish's rating, 1 to 5).
Reviews.Lines = {
	{
		"I sent the {dish} back to the kitchen in my mind, many times. {restaurant} has a lovely door. I suggest using it.",
		"The {dish} at {restaurant} tasted of good intentions and very little else. The valley deserves better, and so does the cook.",
		"I have eaten trail rations with more care in them than this {dish}. A long way to go for {restaurant}.",
		"The {dish} arrived, sat there, and so did I. Neither of us enjoyed it. {restaurant} must try again.",
	},
	{
		"The {dish} at {restaurant} was edible, which is the kindest thing I can say. The ingredients deserved more patience.",
		"Somewhere inside this {dish} there is a fine plate trying to get out. {restaurant} has not found it yet.",
		"{restaurant} clearly gathers well and cooks in a hurry. The {dish} was underdone in spirit if not in fact.",
		"A forgettable {dish}. I have already forgotten most of it. {restaurant} shows promise in the dining room, not the kitchen.",
	},
	{
		"A perfectly decent {dish}. Nothing wrong with it, nothing to write home about. {restaurant} is a safe, cosy choice.",
		"The {dish} at {restaurant} was honest food, honestly cooked. I wanted a little more courage at the stove.",
		"Pleasant, warm and a touch plain: the {dish} is a fair plate. With more care {restaurant} could be very good.",
		"I ate every bite of the {dish} and did not regret it. I did not dream of it either. Solid work from {restaurant}.",
	},
	{
		"The {dish} at {restaurant} is a lovely thing: careful, generous and full of the valley. I will be back.",
		"You can taste the walk through the pines in this {dish}. {restaurant} is cooking with real confidence.",
		"A very fine {dish}. The kitchen at {restaurant} knows exactly what it is doing. Book a table.",
		"I came for the {dish} and stayed for a second look at the menu. {restaurant} is one of the valley's bright spots.",
	},
	{
		"Extraordinary. The {dish} at {restaurant} is the best thing I have eaten this year. Go now, before everyone else does.",
		"I put down my pen and simply ate. The {dish} is flawless, and {restaurant} is the finest table in Fernhollow.",
		"Every forager, fisher and hunter in the valley should be proud: {restaurant} has turned their gifts into a perfect {dish}.",
		"A {dish} to remember for a lifetime. {restaurant} cooks the way the valley tastes on its best morning. Five stars, no question.",
	},
} :: { { string } }

-- Fills a line's tokens. Plain-function replacements keep names with % signs safe.
local function fill(line: string, dish: string, restaurant: string): string
	local out = string.gsub(line, "{dish}", function()
		return dish
	end)
	out = string.gsub(out, "{restaurant}", function()
		return restaurant
	end)
	return out
end

-- A critic's review of a dish at `rating` (1-5): the text and the paper it appears in.
function Reviews.write(rng: Random, rating: number, dish: string, restaurant: string): (string, string)
	local lines = Reviews.Lines[math.clamp(math.floor(rating + 0.5), 1, #Reviews.Lines)]
	local line = lines[rng:NextInteger(1, #lines)]
	local paper = Reviews.Papers[rng:NextInteger(1, #Reviews.Papers)]
	return fill(line, dish, restaurant), paper
end

return Reviews
