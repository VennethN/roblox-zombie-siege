-- A stand-in for Roblox's Random under Lune (which doesn't have one): a small deterministic generator with
-- the same NextNumber / NextInteger interface.
local Random = {}
Random.__index = Random

function Random.new(seed: number?)
	return setmetatable({ state = math.floor(seed or 1) % 2147483647 + 1 }, Random)
end

function Random:NextNumber(min: number?, max: number?): number
	-- Park-Miller minimal standard generator
	self.state = (self.state * 48271) % 2147483647
	local u = self.state / 2147483647
	if min and max then
		return min + (max - min) * u
	end
	return u
end

function Random:NextInteger(min: number, max: number): number
	return min + math.floor(self:NextNumber() * (max - min + 1))
end

return Random
