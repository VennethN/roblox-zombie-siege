-- Bullet paths shared by the shooter's client, the server (which checks hits) and other clients (which
-- draw tracers). Bullets fly in a straight line plus a little gravity drop. Spread directions come from
-- a seed, so every machine works out the same pellets for the same shot.
local Ballistics = {}

-- Position and velocity after t seconds.
function Ballistics.at(origin: Vector3, velocity: Vector3, drop: number, t: number): (Vector3, Vector3)
	local gravity = Vector3.new(0, -drop, 0)
	return origin + velocity * t + gravity * (0.5 * t * t), velocity + gravity * t
end

-- Points along the path every `step` seconds up to `maxTime` (for raycasting segment by segment).
function Ballistics.path(origin: Vector3, velocity: Vector3, drop: number, maxTime: number, step: number): { Vector3 }
	local points = { origin }
	local t = 0
	while t < maxTime do
		t = math.min(maxTime, t + step)
		local p = Ballistics.at(origin, velocity, drop, t)
		table.insert(points, p)
	end
	return points
end

-- The time a bullet takes to travel `distance` (ignoring the tiny drop).
function Ballistics.travelTime(distance: number, speed: number): number
	return distance / math.max(1, speed)
end

-- Turns `direction` by a random angle inside a cone of `degrees` (uniform over the disc).
function Ballistics.spread(direction: Vector3, degrees: number, rng: Random): Vector3
	if degrees <= 0 then
		return direction.Unit
	end
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber(0, math.pi * 2)
	return (cf * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

-- The directions of every pellet of one shot: the first follows `direction` with `spread`, the others
-- fan out by `pelletSpread` around that. Same seed → same pellets.
function Ballistics.pellets(direction: Vector3, spread: number, pellets: number, pelletSpread: number, seed: number): { Vector3 }
	local rng = Random.new(seed)
	local main = Ballistics.spread(direction, spread, rng)
	local out = { main }
	for _ = 2, pellets do
		table.insert(out, Ballistics.spread(main, pelletSpread, rng))
	end
	return out
end

-- How far a point lies from the straight line of a shot (used by the server to check a reported hit
-- against the shot it claims to come from). Returns the distance along the shot and off it.
function Ballistics.offLine(origin: Vector3, direction: Vector3, point: Vector3): (number, number)
	local d = direction.Unit
	local rel = point - origin
	local along = rel:Dot(d)
	local closest = origin + d * along
	return along, (point - closest).Magnitude
end

return Ballistics
