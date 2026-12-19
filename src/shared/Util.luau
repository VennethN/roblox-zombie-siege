-- Small helpers used on both sides: weighted picks, number formatting, copying tables.
local Util = {}

-- Picks one entry from `entries` by its weight (`weightOf(entry)`), or nil if all weights are 0.
function Util.weighted<T>(rng: Random, entries: { T }, weightOf: (T) -> number): T?
	local total = 0
	for _, entry in entries do
		total += math.max(0, weightOf(entry))
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, entry in entries do
		roll -= math.max(0, weightOf(entry))
		if roll <= 0 then
			return entry
		end
	end
	return entries[#entries]
end

function Util.pick<T>(rng: Random, list: { T }): T?
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

-- A whole number between min and max (inclusive) from a { min, max } pair.
function Util.roll(rng: Random, range: { number }): number
	return rng:NextInteger(range[1], range[2] or range[1])
end

-- "1,234"
function Util.commas(n: number): string
	local text = tostring(math.floor(n + 0.5))
	local sign, digits = string.match(text, "^(-?)(%d+)$")
	if not digits then
		return text
	end
	local out = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return (sign or "") .. out
end

-- "1,234 coins" style amounts for the UI.
function Util.coins(n: number): string
	return Util.commas(n)
end

-- "1:05" from seconds.
function Util.clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- "3 min" / "45 s" from seconds.
function Util.duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds + 0.5))
	if seconds >= 120 then
		return string.format("%d min", math.floor(seconds / 60 + 0.5))
	end
	return string.format("%d s", seconds)
end

function Util.deepCopy<T>(value: T): T
	if typeof(value) ~= "table" then
		return value
	end
	local out = {}
	for key, child in value :: any do
		out[key] = Util.deepCopy(child)
	end
	return out :: any
end

-- ★★☆☆☆ (use only with Gotham-family fonts: other fonts may lack the glyphs).
function Util.stars(n: number, max: number?): string
	local total = max or 5
	n = math.clamp(math.floor(n + 0.5), 0, total)
	return string.rep("★", n) .. string.rep("☆", total - n)
end

return Util
