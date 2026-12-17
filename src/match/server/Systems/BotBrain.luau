-- Decisions of the bot squadmates (docs/DESIGN.md "Bots"). Pure: a snapshot of the world goes in, intents
-- come out. No services, no raycasts and no waiting here: what needs the engine (line of sight, the ground
-- under a point) comes in as callbacks in the snapshot, so tests can build any situation and check what a
-- bot would do. BotService builds the snapshot, walks the humanoids to the goals and pulls the triggers.
--
-- Each think has two steps:
--   plan(world, bots, previous)  the squad: a post for every bot (spread over the threatened side of the
--     light, a slot behind and beside the player it follows, a spot at the supply cache or in the landing
--     zone) and who revives whom. Posts keep clear of every teammate and of hazards; the defence layout
--     changes only when the threat has moved enough to be worth it, so bots don't dither.
--   decide(world, bot, plan, claims)  one bot: where to go (revives, hazards, backing off, strafing,
--     spacing from the goals already claimed this think), what to shoot (scored by kind, distance and who
--     it is attacking), reloads, weapon swaps, melee, meds and class abilities.
--
-- Shapes (BotService builds them from the game; tests build them by hand):
--   world = { Time, Phase, Site = Circle?, Armed = Circle?, Route = { Vector3 }?, Supply = Vector3?,
--     SupplyKey = any?, Evac = { Center, Radius }?, Dark = boolean?, Members = { Member },
--     Enemies = { Enemy }, Hazards = { Hazard }, Crates = { Vector3 }?, Stations = { Vector3 }?,
--     Ground = ((Vector3) -> Vector3?)? }      (Circle = { Center, Radius, Spawns? })
--   Member = { Key, Name, Position, Velocity, Look, IsBot, IsPlayer, Downed, DownedUntil, Health,
--     MaxHealth, Bleed, Reviver, Index }
--   Enemy = { Key, Kind, Position, Aim, Head, Velocity, Look, Health, MaxHealth, Boss, Pustule, Shroud,
--     Telegraph, TelegraphEnds, TelegraphRadius, Tether, Linked, Marked }
--   Hazard = { Kind, Shape ("Circle" | "Cone" | "Line" | "Ring"), Position, Radius, Height?, Direction?,
--     Angle? (half angle, radians), Width?, Ends?, Speed?, Started?, Static? }
--   bot = { Key, Index, Class, Member, Memory (kept between thinks), Weapon, Slots = { [1..3]: Weapon },
--     Items = { [id]: count }, Abilities = { Q, F = { Kind, Item?, Prop?, Ready, Params } }, Using,
--     Rooted, Concussed, Mask, Fractured = { Leg, Arm }, CanSee: ((Enemy) -> boolean)? }
--     Weapon = { Slot, Id, Kind ("Gun" | "Melee"), Type, Auto, Mag, MagSize, Reserve, ReserveFull,
--       Reloading, Range, Velocity, Pellets, MeleeRange, HealAllies }   (a bow is a "Gun" whose Mag is its
--       quiver and Reserve 0; a staff a "Gun" whose Mag is the bolts its mana pays for and Reserve its refill)
--   Intent = { Mode, Goal: Vector3?, Arrive, Speed ("Still" | "Walk" | "Sprint" | "Crawl"), Face: Vector3?,
--     Target: Enemy?, Aim: Vector3?, Fire, Burst, Blocked, Reload, Equip: number?, Melee, Heavy,
--     Revive: Member?, UseItem: string?, Ability: { Slot, Point?, Direction? }?, Restock, Jump,
--     HealShot: Member? (the Cleric's healing bolt at a hurt squadmate) }
local BotBrain = {}

local TAU = math.pi * 2

-- Squad members' goals stay this far apart (no two squad members within about 4 studs).
BotBrain.Spacing = 4.5
-- How close a bot stands to revive someone (flat, root to root).
BotBrain.ReviveReach = 3.6
-- Seconds between defence layouts. A new layout replaces the old one only if it covers the threat clearly
-- better, or the old one broke (a post in a hazard, a player standing on it).
BotBrain.Replan = 1.0

-- How much each kind is worth shooting first, and how hard it pulls the defence its way.
BotBrain.Threat = {
	Shambler = 1,
	Runner = 1.5,
	Bloater = 1.8,
	Howler = 2.2,
	Spitter = 2,
	Binder = 2.2,
	Ripper = 3,
	Brute = 2.4,
	Leech = 3.5,
	Stalker = 0.15,
	Pustule = 1,
}
local BOSS_THREAT = 2

-- Danger of standing in each hazard (0: not avoided by moving). Gas is light behind a mask.
BotBrain.HazardWeight = {
	Acid = 3,
	Gas = 2,
	Geyser = 4,
	Trap = 2,
	TrapBurst = 4,
	Slam = 5,
	Cone = 4,
	Scream = 1.5,
	Lunge = 2,
	Grab = 2,
	Bloater = 1,
	BossReach = 2,
	Stomp = 0,
}

-- Kinds that hurt at arm's length: gun bots step back from them while shooting.
local MELEE_KINDS = {
	Shambler = true,
	Runner = true,
	Bloater = true,
	Howler = true,
	Binder = true,
	Ripper = true,
	Brute = true,
	Leech = true,
	Stalker = true,
}
-- Never hit with a blade: it bursts into acid on whoever killed it.
local NO_MELEE = { Bloater = true }
-- Melee heroes (the Breaker's buster sword, the Knight's sword) take the flintlock to these rather than
-- walking up to them.
local PISTOL_FOR = { Bloater = true, Spitter = true, Howler = true, Leech = true }
-- Worth a grenade or a flare on their own.
local ELITE = { Ripper = true, Brute = true, Leech = true, Binder = true }

-- Chance of going for the head, by hero (the rest aim at the chest).
local HEAD_CHANCE = { Ranger = 0.6, Gunslinger = 0.4, Cleric = 0.3, Arcanist = 0.2, Knight = 0.25, Breaker = 0.25 }

-- Throws: launch speed and lift of each ability kind (AbilityService), gravity of thrown things.
local THROW = { Throw = { 80, 18 }, ThrowHeal = { 60, 16 }, ThrowMark = { 75, 15 } }
local THROW_GRAVITY = 120

local MELEE_LEASH = 10 -- a melee hero walks up to infected this close to it, no further
local SECTORS = 36 -- the circle round a site, in 10 degree sectors, for the defence layout

---------------------------------------------------------------------------------------------------
-- Small helpers

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function unitFlat(v: Vector3, fallback: Vector3?): Vector3
	local x, z = v.X, v.Z
	local m = math.sqrt(x * x + z * z)
	if m < 1e-4 then
		return fallback or Vector3.new(0, 0, -1)
	end
	return Vector3.new(x / m, 0, z / m)
end

local function dirOf(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

local function angleOf(v: Vector3): number
	return math.atan2(v.Z, v.X)
end

-- Signed difference a - b, in (-pi, pi].
local function angleDiff(a: number, b: number): number
	local d = (a - b) % TAU
	if d > math.pi then
		d -= TAU
	end
	return d
end

-- To the right of a flat heading (Roblox: LookVector (0, 0, -1) has its right at (1, 0, 0)).
local function rightOf(heading: Vector3): Vector3
	return Vector3.new(-heading.Z, 0, heading.X)
end

local function rotate(v: Vector3, angle: number): Vector3
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

local function sectorAngle(k: number): number
	return (k - 1) / SECTORS * TAU
end

-- A per-bot random stream kept in its memory (Park-Miller), so tests can seed it.
local function random(memory: any): number
	local seed = memory.Seed or 7919
	seed = (seed * 16807) % 2147483647
	if seed <= 0 then
		seed += 2147483646
	end
	memory.Seed = seed
	return seed / 2147483647
end

local function healthShare(member: any): number
	return (member.Health or 100) / math.max(1, member.MaxHealth or 100)
end

local function insideCircle(circle: any, point: Vector3, margin: number): boolean
	return flatDist(point, circle.Center) <= circle.Radius - margin
end

local function clampToCircle(circle: any, point: Vector3, margin: number): Vector3
	local offset = flat(point - circle.Center)
	local limit = math.max(1, circle.Radius - margin)
	if offset.Magnitude > limit then
		offset = offset.Unit * limit
	end
	return Vector3.new(circle.Center.X + offset.X, point.Y, circle.Center.Z + offset.Z)
end

local function spacedFrom(point: Vector3, others: { Vector3 }, minimum: number): boolean
	for _, other in others do
		if flatDist(point, other) < minimum then
			return false
		end
	end
	return true
end

-- The ground under a point (nil: nowhere to stand). Without a Ground callback every point is ground.
local function groundAt(world: any, point: Vector3): Vector3?
	if world.Ground then
		return world.Ground(point)
	end
	return point
end

local function distanceToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return ap.Magnitude
	end
	local s = math.clamp(ap:Dot(ab) / len2, 0, 1)
	return (ap - ab * s).Magnitude
end

local function hasAmmo(weapon: any): boolean
	return weapon ~= nil and weapon.Kind == "Gun" and ((weapon.Mag or 0) + (weapon.Reserve or 0)) > 0
end

local function loaded(weapon: any): boolean
	return weapon ~= nil and weapon.Kind == "Gun" and (weapon.Mag or 0) > 0 and not weapon.Reloading
end

local function standing(member: any): boolean
	return not member.Downed
end

local function anyShroud(world: any): boolean
	for _, enemy in world.Enemies do
		if enemy.Boss and enemy.Shroud then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Hazards

local function insideHazard(hazard: any, point: Vector3, margin: number): boolean
	local shape = hazard.Shape or "Circle"
	if shape == "Cone" then
		local offset = flat(point - hazard.Position)
		local distance = offset.Magnitude
		if distance > hazard.Radius + margin then
			return false
		end
		if distance < 2.5 + margin then
			return true
		end
		-- A sidestep of `margin` studs off the cone's edge counts as out.
		local spread = (hazard.Angle or math.rad(30)) + math.atan2(margin, math.max(distance, 1)) + math.rad(6)
		return offset.Unit:Dot(hazard.Direction) >= math.cos(math.min(spread, math.pi))
	elseif shape == "Line" then
		local tip = hazard.Position + hazard.Direction * hazard.Radius
		return distanceToSegment(point, hazard.Position, tip) < (hazard.Width or 2.5) + margin
	elseif shape == "Ring" then
		return false -- a ring sweeping out from its centre is jumped, not avoided
	end
	if math.abs(point.Y - hazard.Position.Y) > (hazard.Height or 8) + 5 then
		return false
	end
	return flatDist(point, hazard.Position) < hazard.Radius + margin
end

-- How dangerous it is to stand at `point` (0: safe). `bot` (optional) brings its gas mask.
-- `staticOnly`: only hazards that stay put (acid, gas, geysers, traps), for laying out posts.
function BotBrain.danger(point: Vector3, hazards: { any }?, t: number, margin: number?, bot: any?, staticOnly: boolean?): number
	local total = 0
	local m = margin or 1.5
	for _, hazard in hazards or {} do
		if hazard.Ends and hazard.Ends <= t then
			continue
		end
		if staticOnly and not hazard.Static then
			continue
		end
		local weight = BotBrain.HazardWeight[hazard.Kind] or 1
		if hazard.Kind == "Gas" and bot and bot.Mask then
			weight = 0.3
		end
		if weight > 0 and insideHazard(hazard, point, m) then
			total += weight
		end
	end
	return total
end

-- True when a boss stomp ring will sweep past `position` within `window` seconds: jump now.
function BotBrain.ringJump(position: Vector3, hazards: { any }?, t: number, window: number?): boolean
	for _, hazard in hazards or {} do
		if hazard.Shape == "Ring" and hazard.Speed and hazard.Started and (not hazard.Ends or hazard.Ends > t) then
			local radius = (t - hazard.Started) * hazard.Speed
			local gap = flatDist(position, hazard.Position) - radius
			if gap >= -1 and gap <= hazard.Speed * (window or 0.22) and math.abs(position.Y - hazard.Position.Y) < 12 then
				return true
			end
		end
	end
	return false
end

local RINGS = { 2.5, 4, 6, 8, 11, 14, 18, 23 }

-- The nearest point to `desired` that is out of every hazard, inside `options.Circle` (if given), on the
-- ground and `options.Spacing` studs from every point in `options.Others`. Shorter walks from `from` win
-- ties. Returns the point and whether it passed every test.
function BotBrain.safeSpot(world: any, desired: Vector3, from: Vector3, options: any?): (Vector3, boolean)
	options = options or {}
	local circle = options.Circle
	local margin = options.CircleMargin or 2.5
	local others = options.Others or {}
	local spacing = if options.Spacing ~= nil then options.Spacing else BotBrain.Spacing
	local hazardMargin = options.HazardMargin or 1.5
	local bot = options.Bot
	local t = world.Time
	local function fits(point: Vector3, space: number): boolean
		if circle and not insideCircle(circle, point, margin - 0.01) then
			return false
		end
		if space > 0 and not spacedFrom(point, others, space) then
			return false
		end
		return BotBrain.danger(point, world.Hazards, t, hazardMargin, bot) <= 0
	end
	local start = desired
	if circle and not insideCircle(circle, start, margin) then
		start = clampToCircle(circle, start, margin)
	end
	-- The wanted point itself, if there is ground to stand on there (not inside a wall, not a drop).
	local footing = groundAt(world, start)
	if footing and fits(footing, spacing) then
		return footing, true
	end
	-- Rings of candidates round the wanted point; the first ring with a fit wins (tight spacing first,
	-- then without spacing so a crowded spot still finds a way out of a hazard).
	for _, space in { spacing, 0 } do
		for _, ring in RINGS do
			local best, bestScore = nil, math.huge
			for i = 0, 15 do
				local candidate = start + dirOf(i / 16 * TAU) * ring
				if circle and not insideCircle(circle, candidate, margin) then
					continue
				end
				local ground = groundAt(world, candidate)
				if ground and fits(ground, space) then
					local score = flatDist(ground, start) + 0.35 * flatDist(ground, from)
					if score < bestScore then
						best, bestScore = ground, score
					end
				end
			end
			if best then
				return best, space == spacing
			end
		end
	end
	return start, false
end

---------------------------------------------------------------------------------------------------
-- Defence layout: posts spread over the side the infected come from

-- Threat sources for a circle: the infected (weighted by kind, more when close) and the site's spawn
-- points (a little each, so an empty wave still faces where they will come from).
function BotBrain.threatSources(world: any, circle: any, spawns: { Vector3 }?): { any }
	local sources = {}
	for _, enemy in world.Enemies do
		local weight
		if enemy.Pustule then
			weight = 0
		elseif enemy.Boss then
			weight = if enemy.Shroud then 1 else 3
		elseif enemy.Kind == "Stalker" then
			weight = 0.5
		else
			weight = BotBrain.Threat[enemy.Kind] or 1
		end
		local d = flatDist(enemy.Position, circle.Center)
		if weight > 0 and d > 3 then
			local near = if d <= circle.Radius then 2 elseif d <= circle.Radius * 2 then 1.3 else 0.7
			table.insert(sources, { Position = enemy.Position, Weight = weight * near })
		end
	end
	for _, point in spawns or {} do
		table.insert(sources, { Position = point, Weight = 0.25 })
	end
	return sources
end

local SIGMA = math.rad(30)

local function sectorWeights(circle: any, sources: { any }): { number }
	local weights = table.create(SECTORS, 0.05)
	for _, source in sources do
		local a = angleOf(source.Position - circle.Center)
		for k = 1, SECTORS do
			local d = angleDiff(sectorAngle(k), a) / SIGMA
			weights[k] += source.Weight * math.exp(-d * d)
		end
	end
	return weights
end

-- How well a set of posts covers the threat (each sector counts by its nearest post).
local function coverage(weights: { number }, posts: { any }): number
	local total = 0
	for k = 1, SECTORS do
		local best = 0
		for _, post in posts do
			if post.Angle then
				local d = angleDiff(sectorAngle(k), post.Angle) / math.rad(34)
				best = math.max(best, math.exp(-d * d))
			end
		end
		total += weights[k] * best
	end
	return total
end

local SHIFTS = { 0, 8, -8, 16, -16, 26, -26, 40, -40 }
local RADIUS_STEPS = { 0, 0.12, -0.12, 0.18, -0.2 }

local function clearOfAvoid(point: Vector3, avoid: { any }?): boolean
	for _, zone in avoid or {} do
		if flatDist(point, zone.Position) < zone.Radius then
			return false
		end
	end
	return true
end

-- One post on the circle near `angle`, clear of `others`, static hazards and `avoid` zones.
local function placePost(world: any, circle: any, angle: number, others: { Vector3 }, options: any): any
	local inner, outer, base = options.Inner or 0.35, options.Outer or 0.7, options.Base or 0.55
	local kind = options.Kind or "Defend"
	local fallback = nil
	for _, shift in SHIFTS do
		for _, step in RADIUS_STEPS do
			local a = angle + math.rad(shift)
			local factor = math.clamp(base + step, inner, outer)
			local point = circle.Center + dirOf(a) * (circle.Radius * factor)
			local ground = groundAt(world, point)
			if ground then
				local post = { Kind = kind, Position = ground, Angle = a, Face = dirOf(a), Factor = factor }
				fallback = fallback or post
				if
					spacedFrom(ground, others, BotBrain.Spacing + 0.5)
					and BotBrain.danger(ground, world.Hazards, world.Time, 1.5, nil, true) <= 0
					and clearOfAvoid(ground, options.Avoid)
				then
					return post
				end
			end
		end
	end
	return fallback
		or { Kind = kind, Position = circle.Center + dirOf(angle) * (circle.Radius * base), Angle = angle, Face = dirOf(angle), Factor = base }
end

-- `count` posts inside `circle` (between options.Inner and options.Outer of its radius), on the sides the
-- threat sources pull, spread apart and clear of options.Humans (players' positions, which also cover
-- the side they stand on), options.Fixed (downed teammates), static hazards and options.Avoid zones.
-- Returns the posts and the sector weights (for coverage).
function BotBrain.defendPosts(world: any, circle: any, count: number, options: any?): ({ any }, { number })
	options = options or {}
	local weights = sectorWeights(circle, options.Sources or {})
	for _, human in options.Humans or {} do
		local offset = flat(human - circle.Center)
		if offset.Magnitude > circle.Radius * 0.25 then
			local a = angleOf(offset)
			for k = 1, SECTORS do
				local d = angleDiff(sectorAngle(k), a) / math.rad(25)
				weights[k] *= 1 - 0.45 * math.exp(-d * d)
			end
		end
	end
	local work = table.clone(weights)
	local others: { Vector3 } = {}
	for _, p in options.Humans or {} do
		table.insert(others, p)
	end
	for _, p in options.Fixed or {} do
		table.insert(others, p)
	end
	local posts = {}
	for _ = 1, count do
		local bestK, bestW = 1, -math.huge
		for k = 1, SECTORS do
			if work[k] > bestW then
				bestK, bestW = k, work[k]
			end
		end
		-- The weighted middle of the strongest sector and its neighbours.
		local sum = Vector3.zero
		for j = -2, 2 do
			local k = ((bestK - 1 + j) % SECTORS) + 1
			sum += dirOf(sectorAngle(k)) * work[k]
		end
		local angle = if sum.Magnitude > 1e-6 then angleOf(sum) else sectorAngle(bestK)
		-- Covered now: the next post goes to the next strongest side.
		for k = 1, SECTORS do
			local d = angleDiff(sectorAngle(k), angle) / math.rad(32)
			work[k] *= 1 - 0.9 * math.exp(-d * d)
		end
		local post = placePost(world, circle, angle, others, options)
		table.insert(posts, post)
		table.insert(others, post.Position)
	end
	return posts, weights
end

-- All orders of 1..n (n is at most 4 here: 24 orders).
local function permutations(n: number): { { number } }
	local out = {}
	local current = {}
	local used = {}
	local function walk(depth: number)
		if depth > n then
			table.insert(out, table.clone(current))
			return
		end
		for i = 1, n do
			if not used[i] then
				used[i] = true
				current[depth] = i
				walk(depth + 1)
				used[i] = false
			end
		end
	end
	walk(1)
	return out
end

-- Gives each bot a post, keeping the walks short (squared, so nobody crosses the whole circle).
function BotBrain.assign(bots: { any }, posts: { any }): { [any]: any }
	local result = {}
	local n = math.min(#bots, #posts)
	if n == 0 then
		return result
	end
	if n > 5 then
		for i = 1, n do
			result[bots[i].Key] = posts[i]
		end
		return result
	end
	local bestOrder, bestCost = nil, math.huge
	for _, order in permutations(n) do
		local cost = 0
		for i = 1, n do
			local d = flatDist(bots[i].Member.Position, posts[order[i]].Position)
			cost += d * d
		end
		if cost < bestCost then
			bestOrder, bestCost = order, cost
		end
	end
	for i = 1, n do
		result[bots[i].Key] = posts[(bestOrder :: any)[i]]
	end
	return result
end

local function humanPositions(world: any): { Vector3 }
	local out = {}
	for _, member in world.Members do
		if not member.IsBot then
			table.insert(out, member.Position)
		end
	end
	return out
end

local function downedPositions(world: any): { Vector3 }
	local out = {}
	for _, member in world.Members do
		if member.IsBot and member.Downed then
			table.insert(out, member.Position)
		end
	end
	return out
end

-- An old layout still holds if no post sits in a hazard or under a player.
local function layoutValid(world: any, layout: any): boolean
	local people = humanPositions(world)
	for _, post in layout.Posts do
		if BotBrain.danger(post.Position, world.Hazards, world.Time, 1, nil, true) > 0 then
			return false
		end
		if not spacedFrom(post.Position, people, BotBrain.Spacing) then
			return false
		end
		if not clearOfAvoid(post.Position, layout.Avoid) then
			return false
		end
	end
	return true
end

local function botKeysMatch(layout: any, bots: { any }): boolean
	for _, bot in bots do
		if layout.Assign[bot.Key] == nil then
			return false
		end
	end
	return true
end

-- The defence of `circle` for `bots`, reusing `previous` while it still covers the threat well enough.
local function defence(world: any, circle: any, key: any, bots: { any }, previous: any, options: any): any
	local old = previous and previous.Layout
	local same = old ~= nil and old.Key == key and old.Count == #bots and botKeysMatch(old, bots)
	if same then
		old.Avoid = options.Avoid -- the boss moves
	end
	if same and world.Time - old.At < BotBrain.Replan and layoutValid(world, old) then
		return old
	end
	local posts, weights = BotBrain.defendPosts(world, circle, #bots, options)
	if same and layoutValid(world, old) then
		local before, after = coverage(weights, old.Posts), coverage(weights, posts)
		if after < before * 1.2 + 0.1 then
			old.At = world.Time
			return old
		end
	end
	return {
		Key = key,
		Count = #bots,
		At = world.Time,
		Posts = posts,
		Assign = BotBrain.assign(bots, posts),
		Avoid = options.Avoid,
	}
end

---------------------------------------------------------------------------------------------------
-- Travel: formation behind a player, or leading along the route

-- Slots as (right, back) studs from the leader. Idle slots spread wider and face outwards.
local SLOTS = { { -4.5, 6 }, { 4.5, 6 }, { 0, 10.5 }, { -8.5, 10.5 }, { 8.5, 10.5 } }
local IDLE_SLOTS = { { -7, 4 }, { 7, 4 }, { 0, 10.5 }, { -10, 10 }, { 10, 10 } }

-- The leader's heading: where they walk; standing still, where they have been looking for a while (a
-- first-person player looks round all the time and the formation shouldn't swing with every glance).
local TURN_RATE = math.rad(110) -- the formation swings round at most this fast (per second)

-- Turns `from` towards `to` by at most `limit` radians.
local function turnToward(from: Vector3, to: Vector3, limit: number): Vector3
	local angle = angleDiff(angleOf(to), angleOf(from))
	if math.abs(angle) <= limit then
		return to
	end
	return unitFlat(rotate(from, if angle > 0 then limit else -limit), to)
end

local function leaderHeading(plan: any, previous: any, leader: any, t: number): (Vector3, boolean)
	local store = previous and previous.Headings and previous.Headings[leader.Key]
	local heading = if store then store.Dir else unitFlat(leader.Look or Vector3.new(0, 0, -1))
	local entry = { Dir = heading, T = t, StillSince = store and store.StillSince, LookDir = store and store.LookDir, LookSince = store and store.LookSince }
	-- Turning gradually: slots that jump round the leader send bots across each other's paths.
	local limit = TURN_RATE * math.clamp(t - (if store then store.T else t), 0.05, 0.5)
	local velocity = flat(leader.Velocity or Vector3.zero)
	if velocity.Magnitude > 2.5 then
		entry.Dir = turnToward(heading, velocity.Unit, limit)
		entry.StillSince = nil
		entry.LookDir = nil
	else
		entry.StillSince = entry.StillSince or t
		local look = unitFlat(leader.Look or heading)
		if store and store.Turning then
			-- Still swinging round to where they settled on looking.
			entry.Dir = turnToward(heading, store.Turning, limit)
			if entry.Dir:Dot(store.Turning) < 0.999 then
				entry.Turning = store.Turning
			end
		elseif look:Dot(entry.Dir) < 0.5 then
			if entry.LookDir and entry.LookDir:Dot(look) > 0.85 then
				if t - (entry.LookSince or t) > 2 then
					entry.Turning = look
					entry.Dir = turnToward(heading, look, limit)
					entry.LookDir = nil
				end
			else
				entry.LookDir = look
				entry.LookSince = t
			end
		else
			entry.LookDir = nil
		end
	end
	plan.Headings[leader.Key] = entry
	local idle = entry.StillSince ~= nil and t - entry.StillSince > 2.5
	return entry.Dir, idle
end

-- Formation posts for `followers` round `leader` (a member) heading `heading`. Each bot takes the slot
-- nearest to it (so bots don't cross paths when the leader turns), and keeps its slot until another
-- share-out is clearly shorter (so they don't swap back and forth).
local function formation(world: any, plan: any, previous: any, leader: any, heading: Vector3, idle: boolean, followers: { any }, taken: { Vector3 })
	local right = rightOf(heading)
	local slots = if idle then IDLE_SLOTS else SLOTS
	local posts = {}
	for i = 1, #followers do
		local slot = slots[math.min(i, #slots)]
		local tries = {
			{ slot[1], slot[2] },
			{ -slot[1], slot[2] },
			{ slot[1] * 0.7, slot[2] * 0.75 },
			{ slot[1] * 1.3, slot[2] * 1.25 },
			{ slot[1] + 3, slot[2] + 4 },
			{ slot[1] - 3, slot[2] + 4 },
			{ 0, slot[2] + 6 },
		}
		local chosen = nil
		for _, try in tries do
			local offset = right * try[1] - heading * try[2]
			local point = groundAt(world, leader.Position + offset)
			if point and spacedFrom(point, taken, BotBrain.Spacing + 0.5) and BotBrain.danger(point, world.Hazards, world.Time, 1.5) <= 0 then
				chosen = { Kind = "Follow", Position = point, Leader = leader.Key, Face = unitFlat(offset, heading), Heading = heading, Idle = idle }
				break
			end
		end
		if not chosen then
			local wanted = leader.Position + right * slot[1] - heading * slot[2]
			local point = BotBrain.safeSpot(world, wanted, wanted, { Others = taken })
			chosen = { Kind = "Follow", Position = point, Leader = leader.Key, Face = unitFlat(point - leader.Position, heading), Heading = heading, Idle = idle }
		end
		chosen.Slot = i
		table.insert(posts, chosen)
		table.insert(taken, chosen.Position)
	end
	local share = BotBrain.assign(followers, posts)
	local before = previous and previous.Formations and previous.Formations[leader.Key]
	if before then
		local kept, keptCost, newCost = {}, 0, 0
		for _, bot in followers do
			local slot = before[bot.Key]
			local post = slot and posts[slot]
			if not post then
				kept = nil
				break
			end
			kept[bot.Key] = post
			keptCost += flatDist(bot.Member.Position, post.Position) ^ 2
			newCost += flatDist(bot.Member.Position, share[bot.Key].Position) ^ 2
		end
		if kept and newCost > keptCost * 0.7 - 1 then
			share = kept
		end
	end
	local order = {}
	for _, bot in followers do
		local post = share[bot.Key]
		plan.Posts[bot.Key] = post
		order[bot.Key] = post.Slot
	end
	plan.Formations[leader.Key] = order
end

-- The point `ahead` studs further along a polyline than the point of it nearest `position`, with the
-- direction of travel there and how far along the route `position` is.
function BotBrain.routeAhead(route: { Vector3 }, position: Vector3, ahead: number): (Vector3, Vector3, number)
	local bestDistance, bestAlong = math.huge, 0
	local along = 0
	for i = 1, #route - 1 do
		local a, b = route[i], route[i + 1]
		local ab = flat(b - a)
		local length = ab.Magnitude
		if length > 1e-3 then
			local s = math.clamp(flat(position - a):Dot(ab) / (length * length), 0, 1)
			local d = flatDist(position, a + (b - a) * s)
			if d < bestDistance then
				bestDistance, bestAlong = d, along + length * s
			end
		end
		along += length
	end
	local wanted = math.min(bestAlong + ahead, along)
	local walked = 0
	for i = 1, #route - 1 do
		local a, b = route[i], route[i + 1]
		local length = flat(b - a).Magnitude
		if walked + length >= wanted and length > 1e-3 then
			local s = (wanted - walked) / length
			return a + (b - a) * s, unitFlat(b - a), bestAlong
		end
		walked += length
	end
	local last = route[#route]
	local before = route[math.max(1, #route - 1)]
	return last, unitFlat(last - before), bestAlong
end

---------------------------------------------------------------------------------------------------
-- The plan

local function sortedBots(bots: { any }): { any }
	local list = {}
	for _, bot in bots do
		if standing(bot.Member) then
			table.insert(list, bot)
		end
	end
	table.sort(list, function(a, b)
		return (a.Index or 0) < (b.Index or 0)
	end)
	return list
end

local function members(world: any, filter: (any) -> boolean): { any }
	local out = {}
	for _, member in world.Members do
		if filter(member) then
			table.insert(out, member)
		end
	end
	return out
end

-- True when the squad holds the lit site: the act's waves and breaks, the boss, and the few seconds
-- between a beacon lighting and its first wave (the phase still says Travel, the Dark is already on).
local function holdingSite(world: any): boolean
	local phase = world.Phase
	return world.Site ~= nil and (phase == "Wave" or phase == "Break" or phase == "Boss" or phase == "Travel")
end

-- The circle the squad must stay inside in this phase (nil: none).
function BotBrain.holdCircle(world: any): any
	local phase = world.Phase
	if world.Site and world.Dark ~= false and (holdingSite(world) or phase == "Supply") then
		return world.Site
	end
	if world.Evac and (phase == "Surge" or phase == "Boarding") then
		return world.Evac
	end
	return nil
end

local function applyLayout(plan: any, layout: any)
	plan.Layout = layout
	for key, post in layout.Assign do
		plan.Posts[key] = post
	end
end

local function defendPlan(world: any, plan: any, previous: any, bots: { any }, circle: any, key: any, options: any)
	options.Sources = options.Sources or BotBrain.threatSources(world, circle, circle.Spawns)
	options.Humans = options.Humans or humanPositions(world)
	options.Fixed = options.Fixed or downedPositions(world)
	applyLayout(plan, defence(world, circle, key, bots, previous, options))
end

-- Act VI: while the boss is shrouded, bots go for its pustules (nearest first, one each if they can).
local function huntPlan(world: any, plan: any, bots: { any }, circle: any): boolean
	local pustules = {}
	for _, enemy in world.Enemies do
		if enemy.Pustule then
			table.insert(pustules, enemy)
		end
	end
	if #pustules == 0 or not anyShroud(world) then
		return false
	end
	local claimed: { [any]: number } = {}
	local taken = humanPositions(world)
	for _, bot in bots do
		local best, bestCost = nil, math.huge
		for _, pustule in pustules do
			local cost = flatDist(bot.Member.Position, pustule.Position) + (claimed[pustule.Key] or 0) * 40
			if cost < bestCost then
				best, bestCost = pustule, cost
			end
		end
		if best then
			claimed[best.Key] = (claimed[best.Key] or 0) + 1
			local melee = bot.Slots and bot.Slots[1] and bot.Slots[1].Kind == "Melee"
			local standoff = if melee then 3 else 11
			local toward = unitFlat(circle.Center - best.Position, unitFlat(bot.Member.Position - best.Position))
			local side = unitFlat(bot.Member.Position - best.Position, toward)
			local wanted = best.Position + unitFlat(toward + side, toward) * standoff
			local point = BotBrain.safeSpot(world, wanted, bot.Member.Position, { Circle = circle, Others = taken })
			plan.Posts[bot.Key] = { Kind = "Hunt", Position = point, Target = best.Key, Face = unitFlat(best.Position - point) }
			table.insert(taken, point)
		end
	end
	return true
end

local function supplyPlan(world: any, plan: any, bots: { any })
	local cache = world.Supply
	local circle = BotBrain.holdCircle(world)
	local taken = humanPositions(world)
	local n = #bots
	if circle and not insideCircle(circle, cache, 4) then
		-- The cache came down in the dark: wait at the edge of the light nearest to it.
		local out = unitFlat(cache - circle.Center)
		local anchor = circle.Center + out * (circle.Radius - 6)
		local tangent = rightOf(out)
		for i, bot in bots do
			local wanted = anchor + tangent * ((i - (n + 1) / 2) * 6)
			local point = BotBrain.safeSpot(world, wanted, bot.Member.Position, { Circle = circle, Others = taken })
			plan.Posts[bot.Key] = { Kind = "Ring", Position = point, Face = out }
			table.insert(taken, point)
		end
		return
	end
	-- A ring round the cache, opening towards where the squad is.
	local centroid = Vector3.zero
	for _, bot in bots do
		centroid += bot.Member.Position
	end
	local base = if n > 0 then angleOf((centroid / n) - cache) else 0
	for i, bot in bots do
		local angle = base + math.rad((i - (n + 1) / 2) * 55)
		local wanted = cache + dirOf(angle) * 8
		local point = BotBrain.safeSpot(world, wanted, bot.Member.Position, { Circle = circle, Others = taken })
		plan.Posts[bot.Key] = { Kind = "Ring", Position = point, Face = dirOf(angle), Angle = angle }
		table.insert(taken, point)
	end
end

local function travelPlan(world: any, plan: any, previous: any, bots: { any })
	local leaders = members(world, function(m)
		return m.IsPlayer and not m.Downed
	end)
	-- Every player down: the bots stay with them (one revives, the rest guard round them), they don't
	-- go on along the route without them.
	local guarding = false
	if #leaders == 0 then
		leaders = members(world, function(m)
			return m.IsPlayer == true
		end)
		guarding = #leaders > 0
	end
	table.sort(leaders, function(a, b)
		return tostring(a.Name) < tostring(b.Name)
	end)
	local taken: { Vector3 } = {}
	for _, member in world.Members do
		if not member.IsBot or member.Downed then
			table.insert(taken, member.Position)
		end
	end
	if #leaders > 0 then
		-- Bots share out among the players, in formation behind and beside each.
		local groups: { [any]: { any } } = {}
		local order = {}
		for i, bot in bots do
			local leader = leaders[((i - 1) % #leaders) + 1]
			if not groups[leader] then
				groups[leader] = {}
				table.insert(order, leader)
			end
			table.insert(groups[leader], bot)
		end
		for _, leader in order do
			local heading, idle = leaderHeading(plan, previous, leader, world.Time)
			formation(world, plan, previous, leader, heading, idle or guarding, groups[leader], taken)
		end
		return
	end
	-- No player alive: the first bot leads along the route to the armed beacon, the others follow it.
	local lead = bots[1]
	if not lead then
		return
	end
	local armed = world.Armed
	local route = world.Route
	local destination = if armed then armed.Center elseif route and #route > 0 then route[#route] else nil
	if not destination then
		-- Nowhere to go: hold where they are, spread out.
		for _, bot in bots do
			local point = BotBrain.safeSpot(world, bot.Member.Position, bot.Member.Position, { Others = taken })
			plan.Posts[bot.Key] = { Kind = "Hold", Position = point, Face = unitFlat(bot.Member.Look or Vector3.new(0, 0, -1)) }
			table.insert(taken, point)
		end
		return
	end
	local leadPosition = lead.Member.Position
	local arriveRadius = if armed then armed.Radius * 0.55 else 10
	if flatDist(leadPosition, destination) <= arriveRadius then
		-- There: hold round the beacon until a player powers it.
		local circle = { Center = destination, Radius = if armed then armed.Radius else 20, Spawns = armed and armed.Spawns }
		defendPlan(world, plan, previous, bots, circle, "Armed:" .. tostring(destination), {})
		return
	end
	local point, heading
	if route and #route >= 2 then
		point, heading = BotBrain.routeAhead(route, leadPosition, 22)
		if flatDist(point, leadPosition) < 4 then
			point, heading = destination, unitFlat(destination - leadPosition)
		end
	else
		point, heading = destination, unitFlat(destination - leadPosition)
	end
	-- Nobody goes on alone into the dark: wait for whoever is behind.
	local straggling = false
	for _, bot in bots do
		if bot ~= lead and flatDist(bot.Member.Position, leadPosition) > 24 then
			straggling = true
		end
	end
	plan.Posts[lead.Key] = {
		Kind = "Lead",
		Position = if straggling then leadPosition else point,
		Face = heading,
		Heading = heading,
		Waiting = straggling,
	}
	table.insert(taken, leadPosition)
	local followers = {}
	for i = 2, #bots do
		table.insert(followers, bots[i])
	end
	formation(world, plan, previous, lead.Member, heading, straggling, followers, taken)
end

-- Who revives whom: players first, then whoever bleeds out soonest; the cheapest standing bot each
-- (the one already on it keeps it; medics count as closer, they revive twice as fast).
local function reviveAssignments(world: any, plan: any, bots: { any })
	local circle = BotBrain.holdCircle(world)
	local downed = members(world, function(m)
		return m.Downed == true
	end)
	table.sort(downed, function(a, b)
		if (a.IsPlayer == true) ~= (b.IsPlayer == true) then
			return a.IsPlayer == true
		end
		return (a.DownedUntil or math.huge) < (b.DownedUntil or math.huge)
	end)
	local free = {}
	for _, bot in bots do
		if standing(bot.Member) and not bot.Rooted then
			table.insert(free, bot)
		end
	end
	local reach = if circle then math.huge else 90
	for _, member in downed do
		if circle and not insideCircle(circle, member.Position, 1.5) then
			continue -- out in the dark during an act: they crawl back in
		end
		-- A player standing over them is most likely reviving them already.
		local tended = false
		for _, other in world.Members do
			if other.IsPlayer and not other.Downed and other.Key ~= member.Key and flatDist(other.Position, member.Position) < 3.5 then
				tended = true
			end
		end
		if tended then
			continue
		end
		local best, bestCost, bestIndex = nil, math.huge, 0
		for i, bot in free do
			if bot.Key ~= member.Key then
				local d = flatDist(bot.Member.Position, member.Position)
				local cost = d - (if bot.Class == "Cleric" then 8 else 0) - (if member.Reviver == bot.Key then 100 else 0)
				if d <= reach and cost < bestCost then
					best, bestCost, bestIndex = bot, cost, i
				end
			end
		end
		if best then
			plan.Revives[best.Key] = member
			table.remove(free, bestIndex)
		end
	end
end

-- The squad's plan for this think. `bots` are every bot (downed ones too); `previous` is the last plan.
function BotBrain.plan(world: any, bots: { any }, previous: any?): any
	local plan = {
		Time = world.Time,
		Phase = world.Phase,
		Posts = {},
		Revives = {},
		Headings = {},
		Formations = {},
		Layout = nil,
	}
	local active = sortedBots(bots)
	local phase = world.Phase
	if phase == "Results" then
		for _, bot in bots do
			plan.Posts[bot.Key] = { Kind = "Idle", Position = bot.Member.Position }
		end
		return plan
	end
	local site = world.Site
	if holdingSite(world) then
		local hunting = phase == "Boss" and huntPlan(world, plan, active, site)
		if not hunting then
			local avoid = {}
			for _, enemy in world.Enemies do
				if enemy.Boss then
					-- Out of the boss's reach, and not on top of its next stomp.
					table.insert(avoid, { Position = enemy.Position, Radius = 17 })
				end
			end
			defendPlan(world, plan, previous, active, site, "Site:" .. tostring(site.Id or site.Center), { Avoid = avoid })
		end
	elseif phase == "Supply" and world.Supply then
		supplyPlan(world, plan, active)
	elseif (phase == "EvacCall" or phase == "Surge" or phase == "Boarding") and world.Evac then
		local lz = world.Evac
		local inner = if phase == "Boarding" then 0.2 else 0.3
		defendPlan(world, plan, previous, active, lz, "Evac:" .. phase, { Kind = "Evac", Inner = inner, Outer = 0.72, Base = 0.5 })
	else
		travelPlan(world, plan, previous, active)
	end
	reviveAssignments(world, plan, active)
	return plan
end

---------------------------------------------------------------------------------------------------
-- One bot

-- What is close to a bot (sight not needed: an infected round the corner is still close).
local function survey(world: any, bot: any): any
	local position = bot.Member.Position
	local view = { Nearest = nil, NearestDistance = math.huge, Within10 = 0, Close = {}, Bloater = nil, BloaterDistance = math.huge }
	for _, enemy in world.Enemies do
		if enemy.Pustule then
			continue
		end
		local d = flatDist(position, enemy.Position)
		if d < view.NearestDistance then
			view.Nearest, view.NearestDistance = enemy, d
		end
		if d < 10 then
			view.Within10 += 1
		end
		if d < 4.8 and MELEE_KINDS[enemy.Kind] and not enemy.Boss then
			table.insert(view.Close, enemy)
		end
		if enemy.Kind == "Bloater" and d < view.BloaterDistance then
			view.Bloater, view.BloaterDistance = enemy, d
		end
	end
	return view
end

-- How many infected (weighted) are near a point: the danger of reviving someone lying there.
local function pressureAt(world: any, point: Vector3, radius: number): number
	local total = 0
	for _, enemy in world.Enemies do
		if not enemy.Pustule and flatDist(point, enemy.Position) < radius then
			total += if enemy.Boss then 4 elseif ELITE[enemy.Kind] then 3 elseif enemy.Kind == "Bloater" then 2 else 1
		end
	end
	return total
end

-- The weapon a bot would use on `enemy` at `distance`.
local function weaponFor(bot: any, enemy: any?, distance: number): any
	local slots = bot.Slots or {}
	local primary, sidearm, melee = slots[1], slots[2], slots[3]
	if primary and primary.Kind == "Melee" then
		-- A melee hero: the blade for what comes close, the flintlock for what must die at a distance.
		if enemy and (PISTOL_FOR[enemy.Kind] or enemy.Tether or enemy.Boss or (enemy.Kind == "Stalker" and distance > 6)) and hasAmmo(sidearm) then
			return sidearm
		end
		return primary
	end
	if hasAmmo(primary) then
		return primary
	end
	if hasAmmo(sidearm) then
		return sidearm
	end
	return melee or primary or bot.Weapon
end

local function rangeOf(weapon: any): number
	if not weapon then
		return 0
	end
	if weapon.Kind == "Melee" then
		return MELEE_LEASH
	end
	return weapon.Range or 120
end

-- How much `enemy` is worth shooting for `bot` (nil: not a target). Sight is checked separately.
function BotBrain.scoreTarget(world: any, bot: any, enemy: any): number?
	local me = bot.Member
	local distance = flatDist(me.Position, enemy.Position)
	local weapon = weaponFor(bot, enemy, distance)
	if distance > rangeOf(weapon) then
		return nil
	end
	local base
	if enemy.Boss then
		if enemy.Shroud then
			return nil -- it ignores damage: break its pustules instead
		end
		base = BOSS_THREAT
	elseif enemy.Pustule then
		base = if anyShroud(world) then 4 else 1
	else
		base = BotBrain.Threat[enemy.Kind] or 1
	end
	if enemy.Kind == "Bloater" then
		-- Popped this close it bursts on the shooter: step back first (others can shoot it).
		if distance < 8 then
			return nil
		end
		-- Its burst leaves acid that finishes a downed teammate: never pop it on one.
		for _, member in world.Members do
			if member.Downed and flatDist(member.Position, enemy.Position) < 9.5 then
				return nil
			end
		end
		-- Nor with a blade.
		if weapon and weapon.Kind == "Melee" then
			return nil
		end
	end
	if enemy.Kind == "Stalker" then
		-- Unkillable: only worth staggering when it is on someone.
		local onSomeone = false
		for _, member in world.Members do
			if flatDist(member.Position, enemy.Position) < 18 then
				onSomeone = true
			end
		end
		if not onSomeone then
			return nil
		end
		base = 1
	end
	local urgency = 1 + 2.5 * math.clamp(1 - distance / 40, 0, 1)
	local score = base * urgency
	local telegraph = enemy.Telegraph
	if telegraph == "Lunge" then
		score += 6 -- shot during the wind-up, the lunge is cancelled
	elseif telegraph == "Grab" or telegraph == "Tether" then
		score += 4
	elseif telegraph == "Scream" then
		score += 2
	elseif telegraph == "Slam" then
		score += 1.5
	end
	if enemy.Tether then
		score += 12 -- someone is tethered: shooting it snaps the tether
	end
	for _, member in world.Members do
		if member.Key ~= me.Key then
			local d = flatDist(member.Position, enemy.Position)
			if member.Downed and d < 7 then
				score += 6 -- on a downed teammate
			elseif d < 5 then
				score += if member.IsPlayer then 2.2 else 1.5
			end
		end
	end
	if distance < 5 then
		score += 2
	end
	if enemy.Linked and distance > 8 then
		score *= 0.6 -- the Leech shields it: kill the Leech
	end
	if enemy.Marked then
		score *= 1.15
	end
	if enemy.MaxHealth and enemy.MaxHealth > 0 and enemy.Health then
		score += 0.5 * (1 - math.clamp(enemy.Health / enemy.MaxHealth, 0, 1))
	end
	if bot.Memory and bot.Memory.TargetKey == enemy.Key then
		score *= 1.3 -- don't flick between targets
	end
	return score
end

-- The best target the bot can see (checking sight on the best few only), and its score.
function BotBrain.chooseTarget(world: any, bot: any, plan: any?): (any?, number)
	local hunted = plan and plan.Posts and plan.Posts[bot.Key] and plan.Posts[bot.Key].Target
	local list = {}
	for _, enemy in world.Enemies do
		local score = BotBrain.scoreTarget(world, bot, enemy)
		if score then
			if hunted and enemy.Key == hunted then
				score += 5
			end
			table.insert(list, { Enemy = enemy, Score = score })
		end
	end
	table.sort(list, function(a, b)
		return a.Score > b.Score
	end)
	for i = 1, math.min(#list, 8) do
		local enemy = list[i].Enemy
		if not bot.CanSee or bot.CanSee(enemy) then
			return enemy, list[i].Score
		end
	end
	return nil, 0
end

-- Where to aim at `enemy`: head or chest (by class, rolled per target), led by the bullet's travel time.
-- Bot shots are resolved at once along the aim, so the lead stays small enough to keep the shot on the
-- body; it is there for the tracer players see.
function BotBrain.aimPoint(world: any, bot: any, enemy: any, weapon: any): Vector3
	local memory = bot.Memory
	local base = enemy.Aim or enemy.Position
	if enemy.Head and not enemy.Boss and not enemy.Pustule then
		if memory.HeadKey ~= enemy.Key or world.Time >= (memory.HeadUntil or 0) then
			memory.HeadKey = enemy.Key
			memory.HeadUntil = world.Time + 1.5
			memory.HeadShot = random(memory) < (HEAD_CHANCE[bot.Class] or 0.25)
		end
		if memory.HeadShot then
			base = enemy.Head
		end
	end
	local eye = bot.Member.Position + Vector3.new(0, 1.5, 0)
	local travel = (base - eye).Magnitude / math.max(200, (weapon and weapon.Velocity) or 2000)
	local lead = flat(enemy.Velocity or Vector3.zero) * travel
	if lead.Magnitude > 0.8 then
		lead = lead.Unit * 0.8
	end
	return base + lead
end

-- True when a teammate stands in the line of fire from the bot to `aim`.
function BotBrain.lineBlocked(world: any, bot: any, aim: Vector3): boolean
	local me = bot.Member
	local eye = me.Position + Vector3.new(0, 1.5, 0)
	local segment = aim - eye
	local length2 = segment:Dot(segment)
	if length2 < 1e-6 then
		return false
	end
	for _, member in world.Members do
		if member.Key ~= me.Key then
			local body = member.Position + Vector3.new(0, if member.Downed then -1 else 0.6, 0)
			local s = (body - eye):Dot(segment) / length2
			if s > 0 and s < 1.05 then
				local closest = eye + segment * math.min(s, 1)
				if (body - closest).Magnitude < 2.4 then
					return true
				end
			end
		end
	end
	return false
end

-- Rounds in the next burst: full auto in short bursts (longer for the LMG, shorter far away).
local function burstFor(bot: any, weapon: any, distance: number): number
	if not weapon.Auto then
		return 1
	end
	local base = if weapon.Type == "LMG" then 8 elseif weapon.Type == "SMG" then 5 else 4
	if distance > 60 then
		base = math.max(2, math.floor(base * 0.5))
	end
	return base + math.floor(random(bot.Memory) * 3)
end

-- The launch direction that lands a throw from `origin` at `point` (AbilityService launches at
-- direction * speed plus `lift` upwards, under THROW_GRAVITY).
function BotBrain.throwDirection(origin: Vector3, point: Vector3, speed: number, lift: number): Vector3
	local offset = flat(point - origin)
	local distance = offset.Magnitude
	local heading = if distance > 0.1 then offset / distance else Vector3.new(0, 0, -1)
	local dy = point.Y - origin.Y
	local bestAngle, bestError = 0, math.huge
	for degrees = -25, 65 do
		local angle = math.rad(degrees)
		local vx = speed * math.cos(angle)
		local vy = speed * math.sin(angle) + lift
		local disc = vy * vy - 2 * THROW_GRAVITY * dy
		if disc >= 0 then
			local time = (vy + math.sqrt(disc)) / THROW_GRAVITY
			local err = math.abs(vx * time - distance)
			if err < bestError then
				bestAngle, bestError = angle, err
			end
		end
	end
	return (heading * math.cos(bestAngle) + Vector3.new(0, math.sin(bestAngle), 0)).Unit
end

---------------------------------------------------------------------------------------------------
-- Meds and abilities

local function firstItem(items: any, list: { string }): string?
	for _, id in list do
		if (items[id] or 0) > 0 then
			return id
		end
	end
	return nil
end

-- A medical item to use now (nil: none). Only when nothing is about to hit the bot.
local function medFor(world: any, bot: any, view: any): string?
	if bot.Using then
		return nil
	end
	local me = bot.Member
	local items = bot.Items or {}
	local hp = healthShare(me)
	local close = view.NearestDistance
	local phase = world.Phase
	local calm = phase == "Break" or phase == "Travel" or phase == "Supply" or phase == "Waiting" or phase == "EvacCall"
	if (me.Bleed or 0) > 0 and close > 9 then
		local id = firstItem(items, if hp < 0.7 then { "Bandage", "TraumaPad" } else { "TraumaPad", "Bandage" })
		if id then
			return id
		end
	end
	if hp < 0.25 and close > 5 then
		local id = firstItem(items, { "Adrenaline", "Bandage", "TraumaPad" })
		if id then
			return id
		end
	end
	if hp < 0.5 and close > 12 then
		local id = firstItem(items, if hp < 0.35 and calm and close > 25 then { "Medkit", "Bandage", "TraumaPad" } else { "Bandage", "TraumaPad" })
		if id then
			return id
		end
	end
	if bot.Fractured and bot.Fractured.Leg and calm and close > 18 and (items.Splint or 0) > 0 then
		return "Splint"
	end
	if hp < 0.7 and calm and close > 30 and (items.Bandage or 0) >= 2 then
		return "Bandage"
	end
	return nil
end

-- The thickest knot of infected `minDist`-`maxDist` studs from the bot: its middle and weight.
local function clusterPoint(world: any, bot: any, minDist: number, maxDist: number, radius: number): (Vector3?, number, any)
	local position = bot.Member.Position
	local best, bestWeight, bestSeed = nil, 0, nil
	for _, enemy in world.Enemies do
		if enemy.Pustule or enemy.Kind == "Stalker" then
			continue
		end
		local d = flatDist(position, enemy.Position)
		if d < minDist or d > maxDist then
			continue
		end
		local weight, sum = 0, Vector3.zero
		for _, other in world.Enemies do
			if not other.Pustule and other.Kind ~= "Stalker" and flatDist(other.Position, enemy.Position) <= radius then
				local w = if other.Boss then 3 else (BotBrain.Threat[other.Kind] or 1)
				weight += w
				sum += other.Position * w
			end
		end
		if weight > bestWeight then
			best, bestWeight, bestSeed = sum / weight, weight, enemy
		end
	end
	return best, bestWeight, bestSeed
end

local function eliteNear(world: any, bot: any, maxDist: number): any?
	local best, bestDistance = nil, math.huge
	for _, enemy in world.Enemies do
		local d = flatDist(bot.Member.Position, enemy.Position)
		if d <= maxDist and d < bestDistance and (ELITE[enemy.Kind] or (enemy.Boss and not enemy.Shroud)) then
			if not bot.CanSee or bot.CanSee(enemy) then
				best, bestDistance = enemy, d
			end
		end
	end
	return best
end

local function seen(bot: any, enemy: any?): boolean
	return enemy ~= nil and (not bot.CanSee or bot.CanSee(enemy))
end

local function throwAt(bot: any, kind: string, point: Vector3): any
	local spec = THROW[kind] or THROW.Throw
	local eye = bot.Member.Position + Vector3.new(0, 1.5, 0)
	return { Point = point, Direction = BotBrain.throwDirection(eye, point, spec[1], spec[2]) }
end

-- Infected winding up an attack that a stun cancels, near the squad.
local function windupNear(world: any, point: Vector3, radius: number): any?
	for _, enemy in world.Enemies do
		local telegraph = enemy.Telegraph
		if (telegraph == "Lunge" or telegraph == "Grab" or telegraph == "Tether" or telegraph == "Slam" or enemy.Tether) and flatDist(point, enemy.Position) <= radius then
			return enemy
		end
	end
	return nil
end

local function hurtTeammates(world: any, point: Vector3, radius: number, below: number): { any }
	local out = {}
	for _, member in world.Members do
		if not member.Downed and flatDist(point, member.Position) <= radius and (healthShare(member) < below or (member.Bleed or 0) > 0) then
			table.insert(out, member)
		end
	end
	return out
end

-- Enemies (not bosses or pustules) in a strip `width` wide running `length` ahead of `from` along `look`,
-- and one of them winding up, if any.
local function enemiesAlong(world: any, from: Vector3, look: Vector3, length: number, width: number): (number, any?)
	local count, windup = 0, nil
	for _, enemy in world.Enemies do
		if enemy.Boss or enemy.Pustule then
			continue
		end
		local offset = flat(enemy.Position - from)
		local along = offset:Dot(look)
		local side = (offset - look * along).Magnitude
		if along >= -1 and along <= length and side <= width / 2 + 1 then
			count += 1
			if enemy.Telegraph and enemy.Telegraph ~= "Scream" then
				windup = enemy
			end
		end
	end
	return count, windup
end

-- A hero skill worth using now: { Slot, Point?, Direction?, Face? } or nil.
local function abilityFor(world: any, bot: any, view: any, target: any?, post: any?): any?
	local t = world.Time
	local memory = bot.Memory
	if bot.Using or (memory.NextAbility or 0) > t then
		return nil
	end
	memory.NextAbility = t + 0.5
	local me = bot.Member
	local position = me.Position
	local hp = healthShare(me)
	local fighting = view.NearestDistance < 30
	local phase = world.Phase
	local holding = phase == "Wave" or phase == "Boss" or phase == "Surge"
	local atPost = post ~= nil and flatDist(position, post.Position) < 3.5
	for _, slot in { "Q", "F" } do
		local ability = bot.Abilities and bot.Abilities[slot]
		if not ability or not ability.Ready then
			continue
		end
		local kind = ability.Kind
		local params = ability.Params or {}
		local use = nil
		if kind == "Throw" and ability.Item == "Flashbang" then
			-- Stun what is about to hurt someone, or a crowd on the squad.
			local windup = nil
			for _, member in world.Members do
				windup = windup or windupNear(world, member.Position, 18)
			end
			if windup and flatDist(position, windup.Position) < 40 and seen(bot, windup) then
				use = throwAt(bot, "Throw", windup.Position)
			else
				local point, weight, seed = clusterPoint(world, bot, 6, 30, 10)
				if point and weight >= 4 and seen(bot, seed) then
					use = throwAt(bot, "Throw", point)
				end
			end
		elseif kind == "Throw" then
			local point, weight, seed = clusterPoint(world, bot, 12, 38, 9)
			local elite = eliteNear(world, bot, 35)
			if point and weight >= 3.5 and seen(bot, seed) then
				use = throwAt(bot, "Throw", point)
			elseif elite and flatDist(position, elite.Position) >= 10 then
				use = throwAt(bot, "Throw", elite.Position)
			end
		elseif kind == "SelfBuff" and ability.Id == "Unbreakable" then
			-- Wade in: when the crowd is on the bot (it pulls them off the others) or it is hurt in a fight.
			if view.Within10 >= 3 or (hp < 0.5 and fighting) or bot.Concussed then
				use = {}
			end
		elseif kind == "SelfBuff" and ability.Id == "Quickdraw" then
			local busy = 0
			for _, enemy in world.Enemies do
				if not enemy.Pustule and flatDist(position, enemy.Position) < 32 then
					busy += 1
				end
			end
			if busy >= 3 or eliteNear(world, bot, 30) then
				use = {}
			end
		elseif kind == "SelfBuff" then
			if (hp < 0.5 and fighting) or bot.Concussed then
				use = {}
			end
		elseif kind == "ThrowHeal" then
			local hurt = hurtTeammates(world, position, 32, 0.65)
			if #hurt > 0 then
				table.sort(hurt, function(a, b)
					return healthShare(a) < healthShare(b)
				end)
				use = throwAt(bot, "ThrowHeal", hurt[1].Position - Vector3.new(0, 2.5, 0))
			end
		elseif kind == "Deploy" and (ability.Prop == "TraumaStation" or ability.Prop == "SanctuaryWard") then
			local hurt = hurtTeammates(world, position, (params.Radius or 14) - 2, 0.7)
			local downedNear = false
			for _, member in world.Members do
				if member.Downed and flatDist(member.Position, position) < (params.Radius or 14) - 3 then
					downedNear = true
				end
			end
			if #hurt >= 2 or (hp < 0.45 and #hurt >= 1) or (downedNear and ability.Prop == "SanctuaryWard") then
				use = {}
			end
		elseif kind == "Deploy" and ability.Prop == "RallyBanner" then
			-- At the post when a pack comes, or with the squad hurt round the bot.
			local coming = 0
			for _, enemy in world.Enemies do
				local d = flatDist(position, enemy.Position)
				if not enemy.Pustule and d < 35 then
					coming += 1
				end
			end
			local hurt = hurtTeammates(world, position, (params.Radius or 18) - 3, 0.6)
			if (holding and coming >= 4) or #hurt >= 2 then
				use = {}
			end
		elseif kind == "Deploy" and ability.Prop == "AmmoCrate" then
			local primary = bot.Slots and bot.Slots[1]
			local low = primary and primary.Kind == "Gun" and primary.ReserveFull and primary.Reserve < primary.ReserveFull * 0.5
			local company = 0
			for _, member in world.Members do
				if member.Key ~= me.Key and not member.Downed and flatDist(member.Position, position) < 9 then
					company += 1
				end
			end
			if low or (phase == "Break" and company >= 1) then
				use = {}
			end
		elseif kind == "Deploy" and ability.Prop == "SandbagWall" then
			-- A wall in front of the post when a pack comes at it.
			if holding and atPost and post.Face then
				local coming = 0
				for _, enemy in world.Enemies do
					local offset = flat(enemy.Position - position)
					local d = offset.Magnitude
					if d > 12 and d < 50 and offset.Unit:Dot(post.Face) > 0.8 then
						coming += 1
					end
				end
				if coming >= 3 then
					use = { Face = post.Face }
				end
			end
		elseif kind == "Mine" then
			if holding and atPost and post.Face and view.NearestDistance > 12 then
				use = { Face = post.Face }
			end
		elseif kind == "ThrowMark" then
			local point, weight, seed = clusterPoint(world, bot, 10, 55, params.Radius or 20)
			local elite = eliteNear(world, bot, 55)
			if point and weight >= 4 and seen(bot, seed) then
				use = throwAt(bot, "ThrowMark", point)
			elseif elite then
				use = throwAt(bot, "ThrowMark", elite.Position)
			end
		elseif kind == "Cone" and params.Width then
			-- A shockwave line (Earthsplitter): along a file of Hollow, or at one winding up.
			local look = if target then unitFlat(target.Position - position) else unitFlat(me.Look or Vector3.new(0, 0, -1))
			local count, windup = enemiesAlong(world, position, look, (params.Range or 20) - 2, params.Width)
			if count >= 3 or (windup and count >= 1) then
				use = { Face = look }
			end
		elseif kind == "Dash" then
			-- Shield charge: through a knot of Hollow ahead, or into one winding up at the squad.
			local look = if target then unitFlat(target.Position - position) else unitFlat(me.Look or Vector3.new(0, 0, -1))
			local count, windup = enemiesAlong(world, position, look, (params.Distance or 16) - 1, params.Width or 5)
			if count >= 2 or windup then
				use = { Face = look }
			end
		elseif kind == "Barrage" then
			-- Volley: rain on the thickest knot in reach.
			local point, weight, seed = clusterPoint(world, bot, 10, (params.Range or 90) * 0.85, params.Radius or 10)
			if point and weight >= 4 and seen(bot, seed) then
				local eye = position + Vector3.new(0, 1.5, 0)
				use = { Point = point, Direction = (point - eye).Unit }
			end
		elseif kind == "Nova" then
			-- Frost nova: a crowd close round the bot, or something winding up next to it.
			local radius = (params.Radius or 16) - 2
			local count = 0
			for _, enemy in world.Enemies do
				if not enemy.Pustule and not enemy.Boss and flatDist(position, enemy.Position) < radius then
					count += 1
				end
			end
			local windup = windupNear(world, position, radius)
			if count >= 3 or (windup and count >= 1) then
				use = {}
			end
		elseif kind == "Bolt" then
			-- Fireball: at a pack, or at an elite at a safe distance.
			local point, weight, seed = clusterPoint(world, bot, 14, 60, math.max(6, (params.Radius or 12) * 0.6))
			local elite = eliteNear(world, bot, 50)
			local eye = position + Vector3.new(0, 1.5, 0)
			if point and weight >= 3.5 and seen(bot, seed) then
				use = { Point = point, Direction = (point - eye).Unit }
			elseif elite and flatDist(position, elite.Position) >= 14 then
				use = { Point = elite.Position, Direction = (elite.Position - eye).Unit }
			end
		elseif kind == "Cone" then
			-- Kick what is in front: a crowd, or an elite winding up.
			local look = if target then unitFlat(target.Position - position) else unitFlat(me.Look or Vector3.new(0, 0, -1))
			local count, windup = 0, nil
			for _, enemy in world.Enemies do
				local offset = flat(enemy.Position - position)
				local d = offset.Magnitude
				if d < (params.Range or 10) - 1.5 and not enemy.Boss and not enemy.Pustule and (d < 2 or offset.Unit:Dot(look) > 0.55) then
					count += 1
					if enemy.Telegraph and enemy.Telegraph ~= "Scream" then
						windup = enemy
					end
				end
			end
			if count >= 2 or windup then
				use = { Face = look }
			end
		elseif kind == "Aura" then
			local hurt = hurtTeammates(world, position, (params.Radius or 25) - 3, 0.7)
			if #hurt >= 2 or (#hurt >= 1 and view.Within10 >= 4) then
				use = {}
			end
		end
		if use then
			use.Slot = slot
			return use
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Deciding

local function othersFor(world: any, bot: any, claims: { Vector3 }, except: any?): { Vector3 }
	local list = table.clone(claims)
	for _, member in world.Members do
		if member.Key ~= bot.Key and member.Key ~= except and (not member.IsBot or member.Downed) then
			table.insert(list, member.Position)
		end
	end
	return list
end

-- A sidestep along the post (left or right of where it faces) that changes every couple of seconds, so a
-- bot holding a spot while it shoots keeps moving like a player would.
local function strafe(world: any, bot: any, post: any): Vector3
	local memory = bot.Memory
	local t = world.Time
	if t >= (memory.StrafeUntil or 0) then
		local r = random(memory)
		memory.StrafeSide = (r - 0.5) * 2 -- -1..1
		memory.StrafeUntil = t + 1.3 + random(memory) * 1.6
	end
	local face = post.Face or unitFlat(bot.Member.Look or Vector3.new(0, 0, -1))
	return rightOf(face) * ((memory.StrafeSide or 0) * 2.6)
end

-- Where a bot with nothing to shoot looks: out from its post, sweeping slowly either side.
local function scanPoint(world: any, bot: any, origin: Vector3, face: Vector3): Vector3
	local memory = bot.Memory
	local t = world.Time
	if t >= (memory.ScanUntil or 0) then
		memory.ScanAngle = (random(memory) - 0.5) * math.rad(80)
		memory.ScanUntil = t + 2.2 + random(memory) * 2.5
	end
	return origin + rotate(face, memory.ScanAngle or 0) * 25
end

local function downedIntent(world: any, bot: any, view: any, intent: any, circle: any?): any
	intent.Mode = "Downed"
	intent.Speed = "Crawl"
	local me = bot.Member
	local position = me.Position
	local t = world.Time
	if BotBrain.danger(position, world.Hazards, t, 0.5, bot) > 0 then
		intent.Goal = BotBrain.safeSpot(world, position, position, { Circle = circle, Spacing = 0, Bot = bot })
	elseif circle and not insideCircle(circle, position, 1) then
		intent.Goal = clampToCircle(circle, position, 4)
	else
		-- Crawl towards the nearest teammate on their feet, so a revive is quick.
		local nearest, nearestDistance = nil, 30
		for _, member in world.Members do
			if member.Key ~= me.Key and not member.Downed then
				local d = flatDist(member.Position, position)
				if d < nearestDistance then
					nearest, nearestDistance = member, d
				end
			end
		end
		if nearest and nearestDistance > 4 then
			intent.Goal = nearest.Position + unitFlat(position - nearest.Position) * 3
		end
	end
	-- Fight back with the downed weapon, as downed players do: the sidearm, or a primary that works lying
	-- down (the Cleric's crossbow, the Gunslinger's pistols).
	local sidearm = bot.Slots and bot.Slots[2]
	if not sidearm or sidearm.Kind ~= "Gun" then
		local primary = bot.Slots and bot.Slots[1]
		sidearm = if primary and primary.Kind == "Gun" and primary.Type ~= "Bow" and primary.Type ~= "Staff" then primary else nil
	end
	if not sidearm then
		return intent
	end
	if bot.Weapon.Slot ~= sidearm.Slot then
		intent.Equip = sidearm.Slot
		return intent
	end
	if sidearm.Mag <= 0 then
		intent.Reload = sidearm.Reserve > 0 and not sidearm.Reloading
		return intent
	end
	local best, bestDistance = nil, 30
	for _, enemy in world.Enemies do
		local d = flatDist(position, enemy.Position)
		if d < bestDistance and not enemy.Pustule and not (enemy.Boss and enemy.Shroud) and seen(bot, enemy) then
			best, bestDistance = enemy, d
		end
	end
	if best then
		intent.Target = best
		intent.Aim = BotBrain.aimPoint(world, bot, best, sidearm)
		intent.Face = best.Position
		if not BotBrain.lineBlocked(world, bot, intent.Aim) then
			intent.Fire = true
			intent.Burst = 1
		end
	end
	return intent
end

-- Movement: revive, post, engage or back off, detours, hazards; then the goal is fitted to the circle,
-- the hazards and the spacing.
local function movement(world: any, bot: any, plan: any, view: any, target: any?, circle: any?, claims: { Vector3 }, intent: any)
	local t = world.Time
	local me = bot.Member
	local position = me.Position
	local memory = bot.Memory
	local post = plan.Posts and plan.Posts[bot.Key]
	local weapon = bot.Weapon or {}
	local revivee = plan.Revives and plan.Revives[bot.Key]
	local goal: Vector3? = nil
	local face: Vector3? = nil
	local speed = "Walk"
	local mode = "Hold"
	local keepSpacing = true
	local exceptKey = nil

	-- Revive
	if revivee then
		exceptKey = revivee.Key
		local d = flatDist(position, revivee.Position)
		local pressure = pressureAt(world, revivee.Position, 9)
		local left = (revivee.DownedUntil or (t + 30)) - t
		local hazardous = BotBrain.danger(revivee.Position, world.Hazards, t, 0.5, bot) > 0
		local safe = (pressure < 2.5 or left < 9) and not hazardous
		local side = unitFlat(position - revivee.Position)
		if safe and d <= BotBrain.ReviveReach then
			mode = "Revive"
			intent.Revive = revivee
			face = revivee.Position
			speed = "Still"
			keepSpacing = false
		elseif safe then
			goal = revivee.Position + side * (BotBrain.ReviveReach - 1)
			mode = "ToRevive"
			speed = "Sprint"
			keepSpacing = false
		else
			-- Too hot to kneel: hold a few studs off and clear them first (whatever is on a downed
			-- teammate scores high as a target).
			mode = "Cover"
			if d > 12 then
				goal = revivee.Position + side * 10
				speed = if d > 16 then "Sprint" else "Walk"
			else
				speed = "Still"
			end
		end
	end

	-- The post
	if mode == "Hold" and post then
		local kind = post.Kind
		local d = flatDist(position, post.Position)
		if kind == "Idle" then
			mode, speed = "Idle", "Still"
		elseif kind == "Follow" then
			mode = "Follow"
			goal = post.Position
			speed = if d > 9 then "Sprint" else "Walk"
			-- Walking, a bot looks where it goes; settled in a slot round a still leader, it watches out.
			if post.Idle and not target and d < 4 then
				face = scanPoint(world, bot, post.Position, post.Face)
			end
		elseif kind == "Lead" then
			mode = "Lead"
			goal = post.Position
			speed = if post.Waiting then "Still" else "Walk"
		else
			mode = kind
			goal = post.Position
			speed = if d > 10 then "Sprint" else "Walk"
			if target and d < 4 and (kind == "Defend" or kind == "Evac" or kind == "Ring" or kind == "Hunt") then
				goal = post.Position + strafe(world, bot, post)
			end
			if not target and post.Face and d < 6 then
				face = scanPoint(world, bot, post.Position, post.Face)
			end
		end
	end

	-- Engage or back off
	if mode ~= "Revive" and mode ~= "ToRevive" and mode ~= "Idle" then
		local bloater = view.Bloater
		if bloater and view.BloaterDistance < 9 then
			-- Out of its burst before it dies.
			local away = unitFlat(position - bloater.Position)
			goal = position + away * (10.5 - view.BloaterDistance)
			mode = "BackOff"
			speed = "Walk"
		elseif target and weapon.Kind == "Melee" and not NO_MELEE[target.Kind] then
			local d = flatDist(position, target.Position)
			if d <= MELEE_LEASH then
				local reach = math.max(2, (weapon.MeleeRange or 6) * 0.5)
				goal = target.Position + unitFlat(position - target.Position) * reach
				mode = "Engage"
				speed = if d > 6 then "Sprint" else "Walk"
			end
		elseif weapon.Kind == "Gun" and #view.Close > 0 then
			-- A clawing infected at arm's length: step back while shooting.
			local away = Vector3.zero
			for _, enemy in view.Close do
				away += unitFlat(position - enemy.Position) * (5 - math.min(4.9, flatDist(position, enemy.Position)))
			end
			goal = position + unitFlat(away, unitFlat(position - view.Close[1].Position)) * 5
			mode = "BackOff"
			speed = "Walk"
		end
	end

	-- Detours: ammo from a crate, healing at a station, a restock at the supply cache.
	if mode == "Defend" or mode == "Ring" or mode == "Follow" or mode == "Hold" or mode == "Evac" then
		local primary = bot.Slots and bot.Slots[1]
		local quiet = view.NearestDistance > 14
		if quiet and primary and primary.Kind == "Gun" and primary.ReserveFull and primary.Reserve < primary.ReserveFull * 0.3 then
			for _, crate in world.Crates or {} do
				if flatDist(position, crate) < 35 and (not circle or insideCircle(circle, crate, 1)) then
					goal, mode, speed = crate, "Ammo", "Sprint"
					break
				end
			end
		end
		if mode ~= "Ammo" and quiet and healthShare(me) < 0.55 then
			for _, station in world.Stations or {} do
				if flatDist(position, station) < 30 and (not circle or insideCircle(circle, station, 1)) then
					goal = station + unitFlat(position - station) * 4
					mode, speed = "Heal", "Walk"
					break
				end
			end
		end
		if world.Phase == "Supply" and world.Supply and memory.Restocked ~= world.SupplyKey and quiet then
			local cache = world.Supply
			local outside = if circle then flatDist(cache, circle.Center) - circle.Radius else 0
			-- A short run into the dark for ammo is worth it; a long one isn't.
			if outside < 22 and (outside <= 0 or healthShare(me) > 0.6) then
				local d = flatDist(position, cache)
				if d <= 12 then
					intent.Restock = true
					memory.Restocked = world.SupplyKey
				else
					goal = cache + unitFlat(position - cache) * 6
					mode, speed = "Restock", "Sprint"
					keepSpacing = false
				end
			end
		end
	end

	-- Hazards: out of anything about to hurt, wherever the bot was going.
	local options = {
		Circle = if mode == "Restock" then nil else circle,
		Others = if keepSpacing then othersFor(world, bot, claims, exceptKey) else {},
		Spacing = if keepSpacing then BotBrain.Spacing else 0,
		Bot = bot,
	}
	if BotBrain.danger(position, world.Hazards, t, 0.5, bot) > 0 then
		goal = BotBrain.safeSpot(world, goal or position, position, options)
		mode, speed = "Evade", "Sprint"
		if intent.Revive then
			intent.Revive = nil
		end
	elseif goal then
		goal = BotBrain.safeSpot(world, goal, position, options)
	elseif mode ~= "Revive" and mode ~= "Idle" and keepSpacing and not spacedFrom(position, options.Others, BotBrain.Spacing - 0.5) then
		-- Standing on top of someone: make room.
		goal = BotBrain.safeSpot(world, position, position, options)
	end

	intent.Goal = goal
	intent.Face = face
	intent.Speed = speed
	intent.Mode = mode
	intent.Arrive = if mode == "Follow" then 1.6 elseif mode == "Lead" then 2.5 else 1.1
	intent.Jump = BotBrain.ringJump(position, world.Hazards, t)
end

-- Weapon handling and shooting.
local function combat(world: any, bot: any, view: any, target: any?, intent: any)
	local t = world.Time
	local memory = bot.Memory
	local weapon = bot.Weapon or {}
	local slots = bot.Slots or {}
	local position = bot.Member.Position
	if target then
		if memory.TargetKey ~= target.Key then
			memory.TargetKey = target.Key
			memory.ReactAt = t + 0.18 + random(memory) * 0.22
		end
	else
		memory.TargetKey = nil
	end
	intent.Target = target
	if intent.Revive or bot.Using then
		return -- hands busy
	end
	local distance = if target then flatDist(position, target.Position) else math.huge
	if target then
		intent.Face = target.Position
	end
	-- In a pinch (the primary ran dry with infected at arm's length) the sidearm stays in hand until
	-- there is room to reload.
	if memory.Pinch and (view.NearestDistance >= 14 or not loaded(slots[2])) then
		memory.Pinch = nil
	end
	-- The right weapon in hand
	if target then
		local want = if memory.Pinch then slots[2] else weaponFor(bot, target, distance)
		if want and want.Slot and want.Slot ~= weapon.Slot then
			intent.Equip = want.Slot
			return
		end
	elseif memory.Pinch then
		-- keep the sidearm up
	elseif weapon.Slot ~= 1 and view.NearestDistance > 16 then
		local primary = slots[1]
		if primary and (primary.Kind == "Melee" or hasAmmo(primary)) then
			intent.Equip = 1 -- back to the primary once it is quiet
			return
		end
	end
	-- Reloads
	if weapon.Kind == "Gun" then
		if weapon.Mag <= 0 then
			if weapon.Slot == 1 and view.NearestDistance < 7 and loaded(slots[2]) then
				-- In someone's face with an empty magazine: the loaded sidearm beats a reload.
				intent.Equip = 2
				memory.Pinch = true
			elseif weapon.Reserve > 0 then
				intent.Reload = not weapon.Reloading
			elseif weapon.Slot == 1 and hasAmmo(slots[2]) then
				intent.Equip = 2
			elseif slots[3] then
				intent.Equip = 3
			end
			return
		end
		if weapon.Reloading then
			return
		end
		if weapon.Reserve > 0 and weapon.Mag < weapon.MagSize then
			if (weapon.Mag < weapon.MagSize * 0.35 and view.NearestDistance > 22) or (not target and view.NearestDistance > 40) then
				intent.Reload = true
				return
			end
		end
	end
	if weapon.HealAllies and weapon.Mag > 0 and not weapon.Reloading and (not target or distance > 14) then
		-- The Cleric's crossbow: a bolt into a hurt squadmate heals them.
		local ally = BotBrain.healTarget(world, bot)
		if ally then
			intent.HealShot = ally
			intent.Target = nil
			intent.Aim = ally.Position + Vector3.new(0, 0.6, 0)
			intent.Face = ally.Position
			return
		end
	end
	if not target then
		return
	end
	intent.Aim = BotBrain.aimPoint(world, bot, target, weapon)
	if t < (memory.ReactAt or 0) then
		return
	end
	if weapon.Kind == "Melee" then
		if distance <= (weapon.MeleeRange or 6) - 0.4 and not NO_MELEE[target.Kind] then
			intent.Melee = true
			-- The heavy staggers: worth it on a wind-up, and now and then on an elite.
			local telegraph = target.Telegraph
			intent.Heavy = (telegraph == "Lunge" or telegraph == "Slam" or telegraph == "Grab")
				or (ELITE[target.Kind] == true and random(memory) < 0.3)
		end
		return
	end
	if distance > (weapon.Range or 120) then
		return
	end
	if BotBrain.lineBlocked(world, bot, intent.Aim) then
		intent.Blocked = true
		memory.StrafeUntil = 0 -- step aside for a clear line next think
		return
	end
	intent.Fire = true
	intent.Burst = burstFor(bot, weapon, distance)
end

-- A squadmate on their feet, hurt (under 65 %) and 6-40 studs off with a clear line (no teammate in the
-- way), for a healing bolt; the most hurt first.
function BotBrain.healTarget(world: any, bot: any): any?
	local me = bot.Member
	local best, bestShare = nil, 0.65
	for _, member in world.Members do
		if member.Key ~= me.Key and not member.Downed then
			local d = flatDist(member.Position, me.Position)
			local share = healthShare(member)
			if d >= 6 and d <= 40 and share < bestShare then
				-- Nobody else in the way.
				local others = { Members = {} }
				for _, other in world.Members do
					if other.Key ~= member.Key then
						table.insert(others.Members, other)
					end
				end
				if not BotBrain.lineBlocked(others, bot, member.Position + Vector3.new(0, 0.6, 0)) then
					best, bestShare = member, share
				end
			end
		end
	end
	return best
end

-- What one bot does now. `claims` are the goals bots before it took this think (spacing).
function BotBrain.decide(world: any, bot: any, plan: any, claims: { Vector3 }?): any
	local intent = {
		Mode = "Hold",
		Goal = nil,
		Arrive = 1.2,
		Speed = "Walk",
		Face = nil,
		Fire = false,
		Burst = 0,
		Reload = false,
		Melee = false,
		Restock = false,
		Jump = false,
	}
	bot.Memory = bot.Memory or {}
	if world.Phase == "Results" then
		intent.Mode = "Idle"
		intent.Speed = "Still"
		return intent
	end
	local circle = BotBrain.holdCircle(world)
	local view = survey(world, bot)
	if bot.Member.Downed then
		return downedIntent(world, bot, view, intent, circle)
	end
	local target = BotBrain.chooseTarget(world, bot, plan)
	movement(world, bot, plan, view, target, circle, claims or {}, intent)
	combat(world, bot, view, target, intent)
	if not intent.Revive and intent.Mode ~= "ToRevive" then
		intent.UseItem = medFor(world, bot, view)
		if not intent.UseItem then
			intent.Ability = abilityFor(world, bot, view, target, plan.Posts and plan.Posts[bot.Key])
		end
	else
		-- Going to revive someone: a sanctuary by them speeds it up.
		local revivee = intent.Revive or (plan.Revives and plan.Revives[bot.Key])
		for _, slot in { "Q", "F" } do
			local ability = bot.Abilities and bot.Abilities[slot]
			if revivee and ability and ability.Ready and ability.Prop == "SanctuaryWard" and not bot.Using then
				local radius = (ability.Params and ability.Params.Radius) or 14
				if flatDist(revivee.Position, bot.Member.Position) < radius - 3 then
					intent.Ability = { Slot = slot, Face = unitFlat(revivee.Position - bot.Member.Position) }
				end
			end
		end
	end
	if intent.UseItem then
		intent.Fire = false
		intent.Melee = false
		intent.HealShot = nil
	end
	return intent
end

return BotBrain
