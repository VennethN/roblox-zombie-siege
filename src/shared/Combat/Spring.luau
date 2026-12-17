-- A damped spring for camera and view-model motion (recoil, sway, bob). Works on numbers and
-- Vector3s. `impulse` adds velocity; `step` moves the value towards `target`.
local Spring = {}
Spring.__index = Spring

export type Spring<T> = {
	Value: T,
	Velocity: T,
	Target: T,
	Stiffness: number, -- higher = snappier
	Damping: number, -- 1 = critically damped, lower = bouncier
}

function Spring.new<T>(initial: T, stiffness: number, damping: number): Spring<T>
	local zero: any = if typeof(initial) == "Vector3" then Vector3.zero else 0
	return setmetatable({
		Value = initial,
		Velocity = zero,
		Target = initial,
		Stiffness = stiffness,
		Damping = damping,
	}, Spring) :: any
end

function Spring.impulse<T>(self: Spring<T>, velocity: T)
	local s: any = self
	s.Velocity += velocity
end

-- Advances by dt seconds (sub-stepped so large frame times stay stable). Returns the new value.
function Spring.step<T>(self: Spring<T>, dt: number): T
	local s: any = self
	local remaining = math.min(dt, 0.1)
	local omega = math.sqrt(s.Stiffness)
	while remaining > 0 do
		local h = math.min(remaining, 1 / 240)
		local force = (s.Target - s.Value) * s.Stiffness - s.Velocity * (2 * s.Damping * omega)
		s.Velocity += force * h
		s.Value += s.Velocity * h
		remaining -= h
	end
	return s.Value
end

function Spring.reset<T>(self: Spring<T>, value: T)
	local s: any = self
	local zero: any = if typeof(value) == "Vector3" then Vector3.zero else 0
	s.Value = value
	s.Target = value
	s.Velocity = zero
end

return Spring
