-- Cindermaw, the dragon of the Green Silence (docs/FANTASY.md, docs/DESIGN.md "Bosses"), on BossService's
-- fight engine: BossService.start builds the fight, its shroud phases, pustules and callbacks as for every
-- boss and hands the body and the brain to this module (Enemies.Dragon has Dragon = true).
--
-- The body. A wyvern of rigid parts (DragonRig: body, hips, neck in three, head and jaw, tail in five,
-- wings in three a side, hind legs), each with the hit zone of what it is (head and jaw Head, body and
-- neck Torso, the rest Limb; wing parts carry Wing = true and take Enemies.Dragon.WingDamage on top). The
-- uploaded Blender model (Boss_Dragon, through HollowAssets) when there is one, else a stand-in built
-- from parts. It is registered with InfectedService like every infected (workspace.Infected, Boss = true,
-- a Humanoid that mirrors its health, an invisible anchored HumanoidRootPart that the shots pass
-- through), so weapons, bots and the core treat it as a boss.
--
-- Movement. The server moves the root every frame (it flies on a kinematic path: no physics) and sets
-- Pose / PoseAt / PrevPose attributes; every client poses the parts procedurally from them
-- (DragonFx with DragonRig: wing beats, neck and tail sway, the jaw, the head turning to its breath) and
-- smooths the replicated root. The server poses its own copy ten times a second so its hit boxes follow.
--
-- The fight (all in the site's circle round the last wardfire):
--   Air     it circles the wardfire (raised over high ground on the way round) and, between breathers,
--           sweeps a fire-breath cone from a hover at the edge (the ground it touches burns), rains
--           homing fireballs, or dives: a marked spot near someone, a crush where it lands and a
--           shockwave ring to jump. After AirTime it must dive.
--   Ground  it turns and stalks the nearest, bites along a line (blockable), tail-sweeps all round it
--           (a ring to step out of), breathes a shorter cone, roars (a blur and Hollow called from the
--           dark); after GroundTime or GroundAttacks it takes off again.
--   Shroud  at 80/60/40/20 % it climbs out of reach (Shroud = true, invulnerable) and circles high,
--           dropping fireballs, while three egg sacs (the pustules) grow in the arena and send out the
--           brood. When they burst (or the shroud's wave is cleared) it falls out of the sky near the
--           wardfire and reels on the ground (its head low: the moment to hit it).
--   Death   it falls if airborne, lies dead (Pose Dead) for a while, then fades.
-- Telegraphs use the names the bots already avoid: Cone (breath), Lunge (bite), Slam (tail sweep, a
-- ring), Scream (roar), Homing (fireballs), Dive (with a Geyser zone, Flavour "Dive", on the landing
-- spot) and the Stomp zone for the shockwave. Burning ground is an Acid zone with Flavour "Fire".
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local InfectedService = require(script.Parent.InfectedService)
local HollowAssets = require(script.Parent.HollowAssets)

local function rigModule(): ModuleScript
	local scripts = StarterPlayer:WaitForChild("StarterPlayerScripts", 10)
	local client = scripts and scripts:WaitForChild("Client", 10)
	local controllers = client and client:WaitForChild("Controllers", 10)
	local module = controllers and controllers:WaitForChild("DragonRig", 10)
	assert(module and module:IsA("ModuleScript"), "DragonRig is missing from StarterPlayerScripts.Client.Controllers")
	return module :: ModuleScript
end
local DragonRig = require(rigModule()) :: any

local I = InfectedService.Internal

local DragonBoss = {}

type Fight = { [string]: any }

-- BossService's helpers (DragonBoss.bind): token, stillOn, alive, standing, squadSize, scaleOf,
-- clampToArena, groundPoint, orbPart, spawnGuards, shockwave, grounded.
local H: { [string]: any } = {}

local FIRE = Color3.fromRGB(255, 132, 46)
local POSE_RATE = 0.1 -- the server poses its copy this often
local COLLISION_GROUP = "Infected"

local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatUnit(v: Vector3, fallback: Vector3?): Vector3
	local f = flat(v)
	if f.Magnitude < 1e-4 then
		return fallback or Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function rotateY(v: Vector3, angle: number): Vector3
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(v.X * c + v.Z * s, v.Y, -v.X * s + v.Z * c)
end

-- Yaw (radians, about +Y) that faces along `dir` (the forward of an unturned model is -Z).
local function yawOf(dir: Vector3): number
	return math.atan2(-dir.X, -dir.Z)
end

local function lookOf(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function angleDiff(a: number, b: number): number
	return (b - a + math.pi) % (2 * math.pi) - math.pi
end

local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number): Vector3
	local a = 1 - u
	return p0 * (a * a * a) + p1 * (3 * a * a * u) + p2 * (3 * a * u * u) + p3 * (u * u * u)
end

local function playerOf(model: Model): Player?
	return Players:GetPlayerFromCharacter(model)
end

---------------------------------------------------------------------------------------------------
-- Pose (attributes for the clients; the server's own copy)

local function setPose(f: Fight, pose: string)
	local D = f.D
	if D.Pose == pose then
		return
	end
	D.PrevPose = D.Pose
	D.Pose = pose
	D.PoseAt = now()
	local model = D.Model
	model:SetAttribute("PrevPose", D.PrevPose)
	model:SetAttribute("Pose", pose)
	model:SetAttribute("PoseAt", D.PoseAt)
end

local function setLook(f: Fight, point: Vector3?)
	f.D.LookAt = point
	f.D.Model:SetAttribute("LookAt", point)
end

-- Applies the current pose to the server's motors (live servers step joints; the hit boxes follow).
local function poseServer(f: Fight, t: number)
	local D = f.D
	local look = nil
	if D.LookAt then
		look = D.Root.CFrame:VectorToObjectSpace((D.LookAt :: Vector3) - D.Root.Position)
	end
	local ok, transforms = pcall(DragonRig.transforms, {
		Pose = D.Pose,
		Previous = D.PrevPose,
		Since = t - D.PoseAt,
		Time = t,
		Look = look,
		Stride = D.Stride,
	})
	if not ok then
		return
	end
	for name, motor in D.Motors do
		local transform = transforms[name]
		if transform and motor.Parent then
			motor.Transform = transform
		end
	end
end

-- The snout tip in the world (the head part carries it: its offset was measured in the rest pose).
local function mouth(f: Fight): Vector3
	local D = f.D
	local head = D.Parts.Head
	if head and head.Parent and D.MouthOffset then
		return head.CFrame:PointToWorldSpace(D.MouthOffset)
	end
	return D.Root.CFrame:PointToWorldSpace(DragonRig.Mouth - DragonRig.RootCenter)
end

---------------------------------------------------------------------------------------------------
-- Flight and footing

local function groundY(f: Fight, point: Vector3): number
	local y = I.groundAt(Vector3.new(point.X, math.max(point.Y, f.Center.Y) + 40, point.Z), 4, 160)
	return y or f.Center.Y
end

-- The ground straight below a point, however high the point is.
local function groundBelow(f: Fight, point: Vector3): Vector3
	return Vector3.new(point.X, groundY(f, point), point.Z)
end

-- Altitude (above the arena's centre ground) to fly at round an orbit, raised wherever the ground under
-- the path (and a little to either side) climbs: sampled once per fight.
local function altitudeProfile(f: Fight, radius: number, altitude: number): { number }
	local profile = {}
	local samples = 36
	local clearance = f.Cfg.Flight.Clearance or 14
	for i = 1, samples do
		local a = (i - 1) / samples * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local highest = -math.huge
		for _, r in { radius - 10, radius, radius + 10 } do
			local p = f.Center + dir * r
			local y = I.groundAt(Vector3.new(p.X, f.Center.Y + 200, p.Z), 4, 400)
			if y then
				highest = math.max(highest, y)
			end
		end
		local need = if highest > -math.huge then highest - f.Center.Y + clearance else altitude
		profile[i] = math.max(altitude, need)
	end
	-- Climb before the high ground comes: each sample takes the highest of its neighbours.
	local smoothed = {}
	for i = 1, samples do
		local best = profile[i]
		for d = -2, 2 do
			best = math.max(best, profile[(i - 1 + d) % samples + 1])
		end
		smoothed[i] = best
	end
	return smoothed
end

local function profileAt(profile: { number }, angle: number): number
	local n = #profile
	local x = (angle % (2 * math.pi)) / (2 * math.pi) * n
	local i = math.floor(x)
	local frac = x - i
	local a = profile[i % n + 1]
	local b = profile[(i + 1) % n + 1]
	return a + (b - a) * frac
end

local function orbitPoint(f: Fight, orbit: any, angle: number): Vector3
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	return f.Center + dir * orbit.Radius + Vector3.new(0, profileAt(orbit.Profile, angle), 0)
end

local function bearing(f: Fight, position: Vector3): number
	local d = flat(position - f.Center)
	return math.atan2(d.Z, d.X)
end

-- Turns the body to face along `dir` at `rate` rad/s; returns the yaw rate it used (for banking).
local function turnTowards(D: any, dir: Vector3, rate: number, dt: number): number
	local want = yawOf(dir)
	local diff = angleDiff(D.Yaw, want)
	local step = math.clamp(diff, -rate * dt, rate * dt)
	D.Yaw += step
	return if dt > 0 then step / dt else 0
end

-- Flies towards `target` at up to `speed`, slowing to arrive (`gain`: how hard it brakes into the spot);
-- faces its velocity (or `face`).
local function steerTo(D: any, target: Vector3, speed: number, dt: number, face: Vector3?, gain: number?)
	local offset = target - D.Pos
	local distance = offset.Magnitude
	local want = if distance > 0.05 then offset.Unit * math.min(speed, distance * (gain or 1.6)) else Vector3.zero
	local accel = 46
	local delta = want - D.Vel
	if delta.Magnitude > accel * dt then
		delta = delta.Unit * accel * dt
	end
	D.Vel += delta
	D.Pos += D.Vel * dt
	local horizontal = flat(D.Vel)
	local yawRate = 0
	if face then
		yawRate = turnTowards(D, flatUnit(face), 2.4, dt)
	elseif horizontal.Magnitude > 4 then
		yawRate = turnTowards(D, horizontal.Unit, 1.6, dt)
	end
	local bank = math.clamp(yawRate * 0.45, -0.6, 0.6)
	D.Roll += (bank - D.Roll) * math.min(1, dt * 3)
	local climb = math.clamp(D.Vel.Y / math.max(8, D.Vel.Magnitude) * 0.8, -0.45, 0.4)
	D.Pitch += (climb - D.Pitch) * math.min(1, dt * 3)
end

local function settle(D: any, dt: number)
	D.Roll += (0 - D.Roll) * math.min(1, dt * 4)
	D.Pitch += (0 - D.Pitch) * math.min(1, dt * 4)
end

local function stepMotion(f: Fight, dt: number, t: number)
	local D = f.D
	local m = D.Motion
	local kind = m.Kind
	if kind == "Orbit" then
		local orbit = m.Orbit
		orbit.Angle += orbit.Dir * orbit.Speed / orbit.Radius * dt
		local target = orbitPoint(f, orbit, orbit.Angle + orbit.Dir * 0.32)
		steerTo(D, target, orbit.Speed * 1.15, dt, nil)
	elseif kind == "Goto" then
		steerTo(D, m.Target, m.Speed, dt, m.Face, m.Gain)
	elseif kind == "Hover" then
		local bob = Vector3.new(0, 0.6 * math.sin(t * 2.6), 0)
		steerTo(D, m.Target + bob, 24, dt, m.Face, 3)
		D.Pitch += (0 - D.Pitch) * math.min(1, dt * 3)
	elseif kind == "Path" then
		local u = math.clamp((t - m.Start) / m.Duration, 0, 1)
		local eased = if m.Ease == "Out" then 1 - (1 - u) * (1 - u) elseif m.Ease == "In" then u * u else u * u * (3 - 2 * u)
		local position = bezier(m.P0, m.P1, m.P2, m.P3, eased)
		local velocity = (position - D.Pos) / math.max(dt, 1 / 240)
		D.Pos = position
		D.Vel = velocity
		local dir = if m.Face then m.Face else flatUnit(velocity, lookOf(D.Yaw))
		local yawRate = turnTowards(D, dir, 3, dt)
		local bank = math.clamp(yawRate * 0.35, -0.5, 0.5)
		D.Roll += (bank - D.Roll) * math.min(1, dt * 4)
		local pitch = if m.Pitch then m.Pitch else math.clamp(velocity.Y / math.max(10, velocity.Magnitude) * 0.9, -0.7, 0.4)
		D.Pitch += (pitch - D.Pitch) * math.min(1, dt * 5)
	elseif kind == "Stand" then
		-- On the ground: turn to face, step towards WalkTo at the walk speed.
		local position = m.Position
		D.Stride = 0
		if m.WalkTo then
			local offset = flat(m.WalkTo - position)
			local distance = offset.Magnitude
			if distance > 0.5 then
				local facingErr = math.abs(angleDiff(D.Yaw, yawOf(offset.Unit)))
				local speed = if facingErr < 0.6 then (f.Cfg.WalkSpeed or { 9 })[1] else 0
				local step = math.min(distance, speed * dt)
				position += offset.Unit * step
				m.Position = position
				D.Stride = speed
			end
		end
		if m.Face then
			turnTowards(D, flatUnit(m.Face - position, lookOf(D.Yaw)), 1.9, dt)
		end
		if t >= (m.NextGround or 0) then
			m.NextGround = t + 0.25
			m.GroundY = groundY(f, position)
		end
		local y = (m.GroundY or groundY(f, position)) + DragonRig.StandHeight
		local target = Vector3.new(position.X, y, position.Z)
		D.Vel = (target - D.Pos) / math.max(dt, 1 / 240)
		D.Pos = D.Pos:Lerp(target, math.min(1, dt * 10))
		settle(D, dt)
	elseif kind == "Spin" then
		local u = math.clamp((t - m.Start) / m.Duration, 0, 1)
		D.Yaw = m.FromYaw + (m.Turns or 1) * 2 * math.pi * (u * u * (3 - 2 * u))
		settle(D, dt)
	end
	D.Root.CFrame = CFrame.new(D.Pos) * CFrame.Angles(0, D.Yaw, 0) * CFrame.Angles(D.Pitch, 0, D.Roll)
	local airborne = D.Pos.Y - groundY(f, D.Pos) > DragonRig.StandHeight + 3
	if airborne ~= D.Airborne then
		D.Airborne = airborne
		D.Model:SetAttribute("Flying", airborne)
	end
end

---------------------------------------------------------------------------------------------------
-- Phases

local function orbitFor(f: Fight, climb: boolean): any
	local flight = f.Cfg.Flight
	local D = f.D
	local key = if climb then "ClimbOrbit" else "Orbit"
	if not D[key] then
		local radius = f.Radius * (if climb then flight.ClimbOrbit else flight.Orbit)
		local altitude = if climb then flight.ClimbAltitude else flight.Altitude
		D[key] = {
			Radius = radius,
			Speed = if climb then flight.ClimbSpeed else flight.Speed,
			Profile = altitudeProfile(f, radius, altitude),
			Dir = if rng:NextNumber() < 0.5 then 1 else -1,
			Angle = 0,
		}
	end
	local orbit = D[key]
	orbit.Angle = bearing(f, D.Pos)
	return orbit
end

-- Into the air (resume: back to circling after an attack in the air, keeping its time up there).
local function startAir(f: Fight, resume: boolean?)
	local D = f.D
	D.Mode = "Air"
	if not (resume and D.AirSince) then
		D.AirSince = now()
		D.AirLimit = rng:NextNumber(f.Cfg.AirTime[1], f.Cfg.AirTime[2])
		D.PhaseAttacks = 0
	end
	D.Motion = { Kind = "Orbit", Orbit = orbitFor(f, false) }
	setPose(f, "Fly")
	setLook(f, nil)
end

local function startGround(f: Fight, position: Vector3)
	local D = f.D
	D.Mode = "Ground"
	D.GroundSince = now()
	D.GroundLimit = rng:NextNumber(f.Cfg.GroundTime[1], f.Cfg.GroundTime[2])
	D.PhaseAttacks = 0
	D.Motion = { Kind = "Stand", Position = position }
	setPose(f, "Ground")
	setLook(f, nil)
end

local function startClimb(f: Fight)
	local D = f.D
	D.Mode = "Climb"
	D.Motion = { Kind = "Orbit", Orbit = orbitFor(f, true) }
	setPose(f, "Climb")
	setLook(f, nil)
end

---------------------------------------------------------------------------------------------------
-- Hazards

-- Burning ground: an Acid zone flavoured Fire (the bots step out of it, the clients draw flames).
local function burn(f: Fight, point: Vector3, radius: number?, duration: number?)
	local b = f.Cfg.Burn
	local ground = H.groundPoint(point)
	local damageScale = H.scaleOf(f)
	local zone = I.addZone({
		Kind = "Acid",
		Position = ground,
		Radius = radius or b.Radius,
		Height = 5,
		Duration = duration or b.Duration,
		Tick = b.Tick,
		FirstTick = 0.3,
		Flavour = "Fire",
		OnTick = function(_zone, inside)
			for _, model in inside do
				I.hurt(nil, model, b.Damage * damageScale, { Kind = "Boss", Unblockable = true, Source = if f.Entry.Dead then nil else f.Entry.Model })
			end
		end,
	})
	table.insert(f.Zones, zone)
	return zone
end

-- Everyone on the ground near `center` (flat distance), for crushes and gusts.
local function near(center: Vector3, radius: number, height: number): { Model }
	local out = {}
	for _, model in I.targets() do
		local root = I.rootOf(model)
		if root and I.flatDist(root.Position, center) <= radius and math.abs(root.Position.Y - center.Y) < height then
			table.insert(out, model)
		end
	end
	return out
end

-- The breath: a cone `width` wide from `apex` (on the ground) sweeping from `from` to `to` (flat
-- directions) over `sweep` seconds. Hits whoever is inside it and in sight of the mouth; burns the
-- ground it passes over.
local function breathe(f: Fight, my: number, apex: Vector3, from: Vector3, to: Vector3, a: any, minRange: number)
	local entry = f.Entry
	local half = math.rad(a.Width / 2)
	local damageScale = H.scaleOf(f)
	local started = now()
	local lastHit: { [Model]: number } = {}
	local nextBurn = started + 0.15
	local fromYaw = yawOf(from)
	local turn = angleDiff(fromYaw, yawOf(to))
	I.sfx(entry, "Breath")
	while H.stillOn(f, my) do
		local t = now()
		local u = math.clamp((t - started) / a.Sweep, 0, 1)
		local dir = lookOf(fromYaw + turn * u)
		f.D.BreathDir = dir
		setLook(f, apex + dir * a.Range * 0.55)
		local origin = mouth(f)
		for _, model in I.targets() do
			local root = I.rootOf(model)
			if root then
				local offset = flat(root.Position - apex)
				local distance = offset.Magnitude
				local dy = root.Position.Y - apex.Y
				local inCone = distance <= a.Range and distance >= minRange and (distance < 3 or math.acos(math.clamp(offset.Unit:Dot(dir), -1, 1)) <= half)
				if inCone and dy > -6 and dy < 16 and t - (lastHit[model] or -99) >= a.HitGap then
					local aim = I.torsoOf(model) or root.Position
					if I.lineOfSight(origin, aim, model) then
						lastHit[model] = t
						f.D.BreathHits = (f.D.BreathHits or 0) + 1
						I.hurt(entry, model, a.Damage * damageScale, { Kind = "Boss", Unblockable = true })
					end
				end
			end
		end
		if t >= nextBurn then
			nextBurn = t + 0.32
			local distance = math.max(minRange + 3, a.Range * rng:NextNumber(0.3, 0.85))
			burn(f, apex + dir * distance + rotateY(dir, math.pi / 2) * rng:NextNumber(-2, 2))
		end
		if u >= 1 then
			break
		end
		task.wait(a.Tick)
	end
	f.D.BreathDir = nil
end

---------------------------------------------------------------------------------------------------
-- Attacks (each returns how long it keeps the dragon busy, or nil when it can't be done now)

local Attacks = {}

local function target(f: Fight): Model?
	local position = f.D.Pos
	local best, bestScore = nil, math.huge
	for _, model in H.standing() do
		local root = I.rootOf(model)
		if root then
			local d = I.flatDist(root.Position, position)
			if I.flatDist(root.Position, f.Center) > f.Radius + 6 then
				d += 60
			end
			if d < bestScore then
				best, bestScore = model, d
			end
		end
	end
	return best
end

local function squadCentre(f: Fight): Vector3?
	local sum, count = Vector3.zero, 0
	for _, model in H.standing() do
		local root = I.rootOf(model)
		if root and I.flatDist(root.Position, f.Center) <= f.Radius + 10 then
			sum += root.Position
			count += 1
		end
	end
	return if count > 0 then sum / count else nil
end

-- Air: swoop to a hover Standoff studs from its victim (over the circle's edge at most a little beyond
-- it) and sweep the breath across them.
function Attacks.Breath(f: Fight, victim: Model?): number?
	local a = f.Cfg.Attacks.Breath
	local D = f.D
	local entry = f.Entry
	local victimRoot = victim and I.rootOf(victim)
	local aimAt = (victimRoot and victimRoot.Position) or squadCentre(f) or f.Center
	local fromVictim = flatUnit(D.Pos - aimAt, flatUnit(D.Pos - f.Center, Vector3.new(1, 0, 0)))
	local spot = flat(aimAt) + fromVictim * (a.Standoff or 30)
	local offset = flat(spot - f.Center)
	if offset.Magnitude > f.Radius * 1.05 then
		spot = flat(f.Center) + offset.Unit * f.Radius * 1.05
	end
	local hoverY = math.max(groundY(f, spot + Vector3.new(0, f.Center.Y, 0)), f.Center.Y) + f.Cfg.Flight.HoverHeight
	local hover = Vector3.new(spot.X, hoverY, spot.Z)
	local approach = math.clamp((hover - D.Pos).Magnitude / 34 + 0.5, 0.8, a.Approach)
	local my = H.token(f)
	D.Mode = "Air"
	D.Motion = { Kind = "Goto", Target = hover, Speed = 44, Face = flat(aimAt - hover), Gain = 3 }
	setPose(f, "Hover")
	local total = approach + a.Windup + a.Sweep + 0.6
	f.BusyUntil = now() + total
	task.delay(approach, function()
		if not H.stillOn(f, my) then
			return
		end
		local apex = groundBelow(f, hover)
		local at = (victim and victim.Parent and I.rootOf(victim) and (I.rootOf(victim) :: BasePart).Position) or aimAt
		local centre = flatUnit(at - apex, flatUnit(f.Center - apex))
		local from = rotateY(centre, math.rad(a.Angle / 2))
		local to = rotateY(centre, -math.rad(a.Angle / 2))
		D.Motion = { Kind = "Hover", Target = hover, Face = centre }
		setPose(f, "Breath")
		setLook(f, apex + from * a.Range * 0.55)
		local startsAt = now() + a.Windup
		I.setTelegraph(entry, "Cone", a.Windup + a.Sweep, a.Range)
		entry.Model:SetAttribute("ConeAngle", a.Angle + a.Width)
		entry.Model:SetAttribute("BreathFrom", from)
		entry.Model:SetAttribute("BreathTo", to)
		entry.Model:SetAttribute("BreathStart", startsAt)
		entry.Model:SetAttribute("BreathEnd", startsAt + a.Sweep)
		I.fx("DragonBreath", { M = entry.Model, P = apex, From = from, To = to, W = a.Width, R = a.Range, S = startsAt, E = startsAt + a.Sweep })
		I.sfx(entry, "Roar")
		task.wait(a.Windup)
		if not H.stillOn(f, my) then
			return
		end
		breathe(f, my, apex, from, to, a, 0)
		if H.stillOn(f, my) then
			I.setTelegraph(entry, nil)
			setLook(f, nil)
			startAir(f, true)
		end
	end)
	return total
end

-- Ground: a shorter cone in front of it.
function Attacks.Flame(f: Fight, victim: Model?): number?
	local a = f.Cfg.Attacks.Flame
	local D = f.D
	local entry = f.Entry
	local root = victim and I.rootOf(victim)
	local look = if root then flatUnit(root.Position - D.Pos, lookOf(D.Yaw)) else lookOf(D.Yaw)
	local my = H.token(f)
	D.Motion = { Kind = "Stand", Position = D.Motion.Position or D.Pos, Face = D.Pos + look * 20 }
	setPose(f, "Flame")
	local apex = groundBelow(f, D.Pos)
	local from = rotateY(look, math.rad(a.Angle / 2))
	local to = rotateY(look, -math.rad(a.Angle / 2))
	local reach = a.Range + 14
	local startsAt = now() + a.Windup
	I.setTelegraph(entry, "Cone", a.Windup + a.Sweep, reach)
	entry.Model:SetAttribute("ConeAngle", a.Angle + a.Width)
	entry.Model:SetAttribute("BreathFrom", from)
	entry.Model:SetAttribute("BreathTo", to)
	entry.Model:SetAttribute("BreathStart", startsAt)
	entry.Model:SetAttribute("BreathEnd", startsAt + a.Sweep)
	I.fx("DragonBreath", { M = entry.Model, P = apex, From = from, To = to, W = a.Width, R = reach, S = startsAt, E = startsAt + a.Sweep, Near = 8 })
	setLook(f, apex + look * 24 - Vector3.new(0, 6, 0))
	I.sfx(entry, "Attack")
	local total = a.Windup + a.Sweep + 0.5
	f.BusyUntil = now() + total
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		local swept = table.clone(a)
		swept.Range = reach
		breathe(f, my, apex, from, to, swept, 8)
		if H.stillOn(f, my) then
			I.setTelegraph(entry, nil)
			setPose(f, "Ground")
			setLook(f, nil)
		end
	end)
	return total
end

-- Air (and the climb): slow homing fireballs from the mouth at whoever stands.
function Attacks.Fireballs(f: Fight, _victim: Model?): number?
	local a = f.Cfg.Attacks.Fireballs
	local entry = f.Entry
	local prey = H.standing()
	if #prey == 0 then
		return nil
	end
	local count = math.min(a.Max, a.Count + a.PerExtra * (H.squadSize() - 1))
	local my = H.token(f)
	I.setTelegraph(entry, "Homing", a.Windup)
	I.sfx(entry, "Roar")
	local total = a.Windup + count * a.Gap + 0.3
	f.BusyUntil = now() + total
	local damageScale = H.scaleOf(f)
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		local zoneFolder = I.zoneFolder()
		for i = 1, count do
			if not H.alive(f) then
				return
			end
			local victim = prey[(i - 1) % #prey + 1]
			local victimRoot = I.rootOf(victim)
			if not (victimRoot and victim.Parent) then
				continue
			end
			local origin = mouth(f)
			local toward = (victimRoot.Position - origin)
			local side = flatUnit(toward):Cross(Vector3.yAxis)
			local spread = (i - (count + 1) / 2) * 0.35
			local velocity = (toward.Unit + side * spread + Vector3.new(0, 0.25, 0)).Unit * a.Speed
			local orb = H.orbPart(FIRE)
			orb.Size = Vector3.new(2.2, 2.2, 2.2)
			orb.CFrame = CFrame.new(origin)
			orb:SetAttribute("Flavour", "Fire")
			orb.Parent = zoneFolder
			local projectile = I.launch({
				Origin = origin,
				Velocity = velocity,
				Gravity = 0,
				Radius = 1,
				MaxTime = a.Life,
				Part = orb,
				Homing = { Target = victim, Speed = a.Speed, Turn = a.Turn },
				OnImpact = function(_p, position)
					I.fx("HomingBurst", { P = position, R = a.Radius, F = "Fire" })
					for _, model in I.targets() do
						local root = I.rootOf(model)
						if root and (root.Position - position).Magnitude <= a.Radius + 1 then
							f.D.FireballHits = (f.D.FireballHits or 0) + 1
							I.hurt(nil, model, a.Damage * damageScale, {
								Kind = "Boss",
								Unblockable = true,
								Source = if entry.Dead then nil else entry.Model,
								Knockback = I.flatUnit(root.Position - position) * 22 + Vector3.new(0, 18, 0),
							})
						end
					end
					if f.Entry and not f.Entry.Dead and not f.Stopped then
						burn(f, position, 4, 3)
					end
				end,
			})
			table.insert(f.Projectiles, projectile)
			I.sfx(entry, "Fireball")
			task.wait(a.Gap)
		end
	end)
	return total
end

-- Air: pull up, then dive onto a marked spot near someone; the crush, the shockwave, then the ground.
function Attacks.Dive(f: Fight, victim: Model?): number?
	local a = f.Cfg.Attacks.Dive
	local D = f.D
	local entry = f.Entry
	local who = victim or target(f)
	local root = who and I.rootOf(who)
	local aim = if root then root.Position else f.Center
	local inward = flatUnit(f.Center - aim, Vector3.zero)
	local landing = H.groundPoint(H.clampToArena(f, aim + inward * 6, 12))
	local my = H.token(f)
	local landAt = now() + a.Windup + a.Time
	D.Mode = "Dive"
	D.Landing = landing
	-- Pull up and roar.
	local forward = flatUnit(D.Vel, lookOf(D.Yaw))
	D.Motion = { Kind = "Goto", Target = D.Pos + forward * 8 + Vector3.new(0, 6, 0), Speed = 18, Face = flat(landing - D.Pos) }
	setPose(f, "Glide")
	I.setTelegraph(entry, "Dive", a.Windup + a.Time)
	I.sfx(entry, "Roar")
	local marker = I.addZone({
		Kind = "Geyser",
		Position = landing,
		Radius = a.CrushRadius,
		Height = 6,
		Duration = a.Windup + a.Time + 0.8,
		Flavour = "Dive",
		Attributes = { EruptAt = landAt },
	})
	table.insert(f.Zones, marker)
	local total = a.Windup + a.Time + 1.2
	f.BusyUntil = now() + total
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		local p0 = D.Pos
		local stand = landing + Vector3.new(0, DragonRig.StandHeight, 0)
		local approach = flatUnit(landing - p0, forward)
		D.Motion = {
			Kind = "Path",
			Start = now(),
			Duration = a.Time,
			P0 = p0,
			P1 = p0 + forward * 10 + Vector3.new(0, 2, 0),
			P2 = stand - approach * 10 + Vector3.new(0, 8, 0),
			P3 = stand,
			Ease = "In",
		}
		setPose(f, "Dive")
		task.wait(a.Time * 0.72)
		if not H.stillOn(f, my) then
			return
		end
		setPose(f, "Land")
		task.wait(math.max(0, landAt - now()))
		if not H.stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		D.Motion = { Kind = "Stand", Position = stand, Face = D.Pos + lookOf(D.Yaw) * 10 }
		D.Pos = stand
		local damageScale = H.scaleOf(f)
		for _, model in near(landing, a.CrushRadius, 7) do
			local hitRoot = I.rootOf(model) :: BasePart
			D.CrushHits = (D.CrushHits or 0) + 1
			I.hurt(entry, model, a.CrushDamage * damageScale, {
				Kind = "Boss",
				Unblockable = true,
				Knockback = I.flatUnit(hitRoot.Position - landing) * 50 + Vector3.new(0, 25, 0),
			})
		end
		H.shockwave(f, landing, f.Cfg.Attacks.Shockwave, "Landing")
		I.fx("DragonLand", { M = entry.Model, P = landing })
		I.sfx(entry, "Land")
		I.sfx(entry, "Quake")
		startGround(f, stand)
		D.Landings = (D.Landings or 0) + 1
		f.BusyUntil = now() + 1
		f.NextAttack = now() + 1.6
	end)
	return total
end

-- Ground: rise and take to the air again.
function Attacks.TakeOff(f: Fight, _victim: Model?): number?
	local a = f.Cfg.Attacks.TakeOff
	local D = f.D
	local entry = f.Entry
	local my = H.token(f)
	local p0 = D.Pos
	local forward = lookOf(D.Yaw)
	D.Mode = "TakeOff"
	D.Motion = {
		Kind = "Path",
		Start = now(),
		Duration = a.Time,
		P0 = p0,
		P1 = p0 + Vector3.new(0, a.Height * 0.5, 0),
		P2 = p0 + Vector3.new(0, a.Height * 0.9, 0) + forward * 2,
		P3 = p0 + Vector3.new(0, a.Height, 0) + forward * 6,
		Ease = "Out",
		Face = forward,
		Pitch = 0,
	}
	setPose(f, "TakeOff")
	I.sfx(entry, "Wings")
	I.fx("DragonGust", { M = entry.Model, P = groundBelow(f, p0), R = 18 })
	f.BusyUntil = now() + a.Time + 0.3
	task.delay(a.Time, function()
		if H.stillOn(f, my) then
			D.TakeOffs = (D.TakeOffs or 0) + 1
			if f.Shroud then
				startClimb(f)
			else
				startAir(f)
			end
		end
	end)
	return a.Time + 0.3
end

-- Ground: a lunging bite along a line in front of it.
function Attacks.Bite(f: Fight, victim: Model?): number?
	local a = f.Cfg.Attacks.Bite
	local D = f.D
	local entry = f.Entry
	local root = victim and I.rootOf(victim)
	local my = H.token(f)
	D.Motion = { Kind = "Stand", Position = D.Motion.Position or D.Pos, Face = if root then root.Position else nil }
	setPose(f, "BiteWindup")
	I.setTelegraph(entry, "Lunge", a.Windup)
	I.sfx(entry, "Attack")
	local total = a.Windup + 0.75
	f.BusyUntil = now() + total
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		setPose(f, "Bite")
		I.sfx(entry, "Bite")
		local look = lookOf(D.Yaw)
		local base = flat(D.Pos)
		local damageScale = H.scaleOf(f)
		for _, model in I.targets() do
			local hitRoot = I.rootOf(model)
			if hitRoot and math.abs(hitRoot.Position.Y - (D.Pos.Y - DragonRig.StandHeight)) < 10 then
				local p = flat(hitRoot.Position)
				local along = (p - base):Dot(look)
				local off = ((p - base) - look * along).Magnitude
				if along >= 2 and along <= a.Range and off <= a.Width / 2 + 1.1 then
					D.BiteHits = (D.BiteHits or 0) + 1
					local result = I.hurt(entry, model, a.Damage * damageScale, {
						Kind = "Bite",
						Knockback = look * a.Knockback + Vector3.new(0, 18, 0),
					})
					if result == "Parried" then
						-- A parried bite rocks its head back: a moment to hit it.
						D.Parried = (D.Parried or 0) + 1
						f.BusyUntil = now() + 1.4
						f.NextAttack = now() + 1.8
						I.fx("Cancel", { M = entry.Model })
					end
				end
			end
		end
		task.wait(0.45)
		if H.stillOn(f, my) then
			setPose(f, "Ground")
		end
	end)
	return total
end

-- Ground: crouch, then sweep the tail all the way round.
function Attacks.Tail(f: Fight, _victim: Model?): number?
	local a = f.Cfg.Attacks.Tail
	local D = f.D
	local entry = f.Entry
	local my = H.token(f)
	D.Motion = { Kind = "Stand", Position = D.Motion.Position or D.Pos }
	setPose(f, "Tail")
	I.setTelegraph(entry, "Slam", a.Windup, a.Radius)
	I.sfx(entry, "Attack")
	local total = a.Windup + a.Spin + 0.5
	f.BusyUntil = now() + total
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		I.sfx(entry, "Tail")
		local fromYaw = D.Yaw
		local started = now()
		local stand = D.Motion.Position or D.Pos
		D.Motion = { Kind = "Spin", Start = started, Duration = a.Spin, FromYaw = fromYaw, Turns = 1 }
		local hit: { [Model]: boolean } = {}
		local damageScale = H.scaleOf(f)
		local centre = flat(D.Pos)
		while H.stillOn(f, my) do
			local u = math.clamp((now() - started) / a.Spin, 0, 1)
			-- The tail points behind the body: it has swept from fromYaw + pi to here.
			local swept = 2 * math.pi * (u * u * (3 - 2 * u))
			for _, model in I.targets() do
				local root = I.rootOf(model)
				if root and not hit[model] then
					local offset = flat(root.Position) - centre
					local distance = offset.Magnitude
					if distance <= a.Radius and math.abs(root.Position.Y - (D.Pos.Y - DragonRig.StandHeight)) < 8 then
						-- Bearing of the target measured from the tail's start, in the spin's direction.
						local bearingFromTail = (yawOf(offset.Unit) - (fromYaw + math.pi)) % (2 * math.pi)
						if bearingFromTail <= swept or distance < 4 then
							hit[model] = true
							D.TailHits = (D.TailHits or 0) + 1
							local tangent = Vector3.new(-offset.Unit.Z, 0, offset.Unit.X)
							I.hurt(entry, model, a.Damage * damageScale, {
								Kind = "Boss",
								Unblockable = true,
								Knockback = (offset.Unit * 0.7 + tangent * 0.5).Unit * a.Knockback + Vector3.new(0, 24, 0),
							})
						end
					end
				end
			end
			if u >= 1 then
				break
			end
			task.wait(0.04)
		end
		if H.stillOn(f, my) then
			D.Motion = { Kind = "Stand", Position = stand }
			setPose(f, "Ground")
		end
	end)
	return total
end

-- Ground: a roar that rattles everyone near and calls Hollow from the dark.
function Attacks.Roar(f: Fight, _victim: Model?): number?
	local a = f.Cfg.Attacks.Roar
	local D = f.D
	local entry = f.Entry
	local my = H.token(f)
	D.Motion = { Kind = "Stand", Position = D.Motion.Position or D.Pos }
	setPose(f, "Roar")
	I.setTelegraph(entry, "Scream", a.Windup, a.Radius)
	local total = a.Windup + 1
	f.BusyUntil = now() + total
	task.delay(a.Windup * 0.4, function()
		if H.stillOn(f, my) then
			I.sfx(entry, "Roar")
		end
	end)
	task.delay(a.Windup, function()
		if not H.stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		local feet = groundBelow(f, D.Pos)
		I.fx("Scream", { P = feet + Vector3.new(0, 6, 0), R = a.Radius })
		I.fx("DragonRoar", { M = entry.Model, P = feet })
		local damageScale = H.scaleOf(f)
		for _, model in near(feet, a.Radius, 14) do
			D.RoarHits = (D.RoarHits or 0) + 1
			I.hurt(entry, model, a.Damage * damageScale, { Kind = "Scream", Unblockable = true })
			local player = playerOf(model)
			if player then
				I.fxTo(player, "ScreamHit", { S = 0.55, T = a.Blur })
			end
		end
		-- The brood answers from the edge of the light.
		for _ = 1, a.Calls do
			local dir = rotateY(Vector3.new(1, 0, 0), rng:NextNumber(0, math.pi * 2))
			H.spawnGuards(f, H.groundPoint(f.Center + dir * f.Radius * 0.85), 1)
		end
		task.wait(1)
		if H.stillOn(f, my) then
			setPose(f, "Ground")
		end
	end)
	return total
end

DragonBoss.Attacks = Attacks

---------------------------------------------------------------------------------------------------
-- The brain (BossService calls it every 0.1 s while the fight runs)

local AIR = { "Breath", "Fireballs", "Dive" }
local GROUND = { "Bite", "Tail", "Flame", "Roar" }

local function pick(f: Fight, names: { string }, weights: { [string]: number }, usable: (string) -> boolean): string?
	local t = now()
	local options, total = {}, 0
	for _, name in names do
		local weight = weights[name] or 0
		if weight > 0 and t >= (f.Cooldowns[name] or 0) and usable(name) then
			table.insert(options, { Name = name, Weight = weight })
			total += weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber(0, total)
	for _, option in options do
		roll -= option.Weight
		if roll <= 0 then
			return option.Name
		end
	end
	return options[#options].Name
end

-- Starts an attack by name (the brain, and the tests through BossService.Internal.perform).
function DragonBoss.perform(f: Fight, name: string, victim: Model?): number?
	local attack = Attacks[name]
	if not attack then
		return nil
	end
	local duration = attack(f, victim)
	if duration then
		local cfg = f.Cfg.Attacks[name]
		f.Cooldowns[name] = now() + (cfg and cfg.Cooldown or 3)
		local gap = f.Cfg.AttackGap or { 2, 3 }
		f.NextAttack = now() + duration + rng:NextNumber(gap[1], gap[2])
		f.LastAttack = name
		f.AttackCount = (f.AttackCount or 0) + 1
		f.D.PhaseAttacks = (f.D.PhaseAttacks or 0) + 1
		f.D.Used = f.D.Used or {}
		f.D.Used[name] = (f.D.Used[name] or 0) + 1
	end
	return duration
end

function DragonBoss.think(f: Fight, t: number)
	local D = f.D
	-- Lost outside the world (a bad map): back over the wardfire.
	if D.Pos.Y < f.Center.Y - 40 or I.flatDist(D.Pos, f.Center) > f.Radius * 3 then
		D.Pos = f.Center + Vector3.new(0, f.Cfg.Flight.Altitude, 0)
		D.Vel = Vector3.zero
		startAir(f)
	end
	if t < f.BusyUntil then
		return
	end
	local mode = D.Mode
	if mode == "Climb" then
		if t >= f.NextAttack and #H.standing() > 0 then
			DragonBoss.perform(f, "Fireballs", nil)
			f.NextAttack = t + rng:NextNumber(5.5, 7.5)
		end
		return
	end
	if mode == "Reel" then
		D.Mode = "Rising"
		local my = H.token(f)
		setPose(f, "Roar")
		I.sfx(f.Entry, "Roar")
		f.BusyUntil = t + 1.2
		task.delay(1.2, function()
			if H.stillOn(f, my) then
				startGround(f, D.Pos)
			end
		end)
		return
	end
	if mode == "Intro" then
		startAir(f)
		return
	end
	if mode == "Air" then
		if D.Motion.Kind ~= "Orbit" then
			startAir(f, true)
		end
		local airTime = t - D.AirSince
		if airTime >= D.AirLimit and #H.standing() > 0 then
			DragonBoss.perform(f, "Dive", nil)
			return
		end
		if t >= f.NextAttack and #H.standing() > 0 then
			local name = pick(f, AIR, f.Cfg.Weights.Air, function(n)
				return n ~= "Dive" or airTime >= f.Cfg.AirTime[1]
			end)
			if name then
				DragonBoss.perform(f, name, target(f))
			end
		end
		return
	end
	if mode == "Ground" then
		local groundTime = t - D.GroundSince
		if groundTime >= D.GroundLimit or D.PhaseAttacks >= (f.Cfg.GroundAttacks or 4) then
			DragonBoss.perform(f, "TakeOff", nil)
			return
		end
		local victim = target(f)
		local root = victim and I.rootOf(victim)
		if not root then
			D.Motion = { Kind = "Stand", Position = D.Motion.Position or D.Pos }
			return
		end
		local offset = flat((root :: BasePart).Position - D.Pos)
		local distance = offset.Magnitude
		local facing = math.abs(angleDiff(D.Yaw, yawOf(flatUnit(offset))))
		if t >= f.NextAttack then
			local name = pick(f, GROUND, f.Cfg.Weights.Ground, function(n)
				local cfg = f.Cfg.Attacks[n]
				if n == "Bite" then
					return distance <= cfg.Range + 2 and facing < 0.9
				elseif n == "Tail" then
					return distance <= cfg.Radius - 2 and (facing > 1.2 or distance < 10)
				elseif n == "Flame" then
					return distance <= cfg.Range + 10 and distance > 8 and facing < 0.8
				end
				return true
			end)
			if name then
				DragonBoss.perform(f, name, victim)
				return
			end
		end
		-- Stalk it: turn to face, walk in while it is out of reach (never out of the circle).
		local walkTo = nil
		if distance > 15 then
			walkTo = H.clampToArena(f, (root :: BasePart).Position - offset.Unit * 12, 10)
		end
		local position = D.Motion.Position or D.Pos
		D.Motion = { Kind = "Stand", Position = position, Face = (root :: BasePart).Position, WalkTo = walkTo, NextGround = D.Motion.NextGround, GroundY = D.Motion.GroundY }
		setPose(f, if D.Stride and D.Stride > 0.5 then "Walk" else "Ground")
		return
	end
end

---------------------------------------------------------------------------------------------------
-- Shroud phases: climb out of reach, then fall when the egg sacs burst

function DragonBoss.onShroud(f: Fight)
	local D = f.D
	local my = H.token(f)
	I.setTelegraph(f.Entry, nil)
	setLook(f, nil)
	local flight = f.Cfg.Flight
	local orbit = orbitFor(f, true)
	local up = orbitPoint(f, orbit, orbit.Angle)
	if D.Airborne then
		D.Mode = "Climbing"
		D.Motion = { Kind = "Goto", Target = up, Speed = flight.ClimbSpeed * 1.3 }
		setPose(f, "Climb")
	else
		D.Mode = "Climbing"
		local p0 = D.Pos
		D.Motion = {
			Kind = "Path",
			Start = now(),
			Duration = 3,
			P0 = p0,
			P1 = p0 + Vector3.new(0, 18, 0),
			P2 = up + flat(p0 - up) * 0.3,
			P3 = up,
			Ease = "Out",
		}
		setPose(f, "TakeOff")
		I.fx("DragonGust", { M = f.Entry.Model, P = groundBelow(f, p0), R = 18 })
	end
	I.sfx(f.Entry, "Wings")
	f.BusyUntil = now() + 3
	f.NextAttack = now() + 5
	task.delay(3, function()
		if H.stillOn(f, my) and f.Shroud then
			startClimb(f)
		end
	end)
end

function DragonBoss.onShroudBroken(f: Fight, _reason: string)
	local D = f.D
	local a = f.Cfg.Attacks.Crash
	local my = H.token(f)
	I.setTelegraph(f.Entry, nil)
	setLook(f, nil)
	local dir = rotateY(Vector3.new(1, 0, 0), rng:NextNumber(0, math.pi * 2))
	local crash = H.groundPoint(H.clampToArena(f, f.Center + dir * f.Radius * rng:NextNumber(0.15, 0.35), 14))
	local rest = crash + Vector3.new(0, DragonRig.StandHeight, 0)
	local p0 = D.Pos
	D.Mode = "Fall"
	D.Motion = {
		Kind = "Path",
		Start = now(),
		Duration = a.Time,
		P0 = p0,
		P1 = p0 + Vector3.new(0, 4, 0),
		P2 = rest + Vector3.new(0, 18, 0) + flat(p0 - rest) * 0.2,
		P3 = rest,
		Ease = "In",
	}
	setPose(f, "Fall")
	local reel = f.Cfg.ReelTime or 4.5
	f.BusyUntil = now() + a.Time + reel
	f.NextAttack = now() + a.Time + reel + 1.5
	task.delay(a.Time, function()
		if not H.stillOn(f, my) then
			return
		end
		D.Mode = "Reel"
		D.Motion = { Kind = "Stand", Position = rest }
		setPose(f, "Reel")
		local damageScale = H.scaleOf(f)
		for _, model in near(crash, a.Radius, 8) do
			local root = I.rootOf(model) :: BasePart
			I.hurt(f.Entry, model, a.Damage * damageScale, {
				Kind = "Boss",
				Unblockable = true,
				Knockback = I.flatUnit(root.Position - crash) * 45 + Vector3.new(0, 22, 0),
			})
		end
		I.fx("DragonLand", { M = f.Entry.Model, P = crash, Crash = true })
		I.sfx(f.Entry, "Land")
		I.sfx(f.Entry, "Quake")
		D.Crashes = (D.Crashes or 0) + 1
	end)
end

---------------------------------------------------------------------------------------------------
-- Building the dragon

local function palette(cfg: any): any
	local c = cfg.Colors or {}
	return {
		Scales = c.Scales or Color3.fromRGB(54, 46, 42),
		Belly = c.Belly or Color3.fromRGB(112, 86, 64),
		Membrane = c.Membrane or Color3.fromRGB(78, 40, 32),
		Horn = c.Horn or Color3.fromRGB(186, 172, 150),
		Claw = c.Claw or Color3.fromRGB(40, 36, 34),
		Glow = cfg.Glow or FIRE,
		Eyes = cfg.Eyes or Color3.fromRGB(255, 200, 96),
	}
end

-- The dragon model in the rest pose (model space), rigged: the uploaded one when there is one.
function DragonBoss.buildModel(cfg: any): (Model, string)
	local model: Model? = nil
	local source = "standin"
	local ok, uploaded = pcall(HollowAssets.dragon)
	if ok and uploaded then
		local rigged, err = pcall(DragonRig.rig, uploaded)
		if rigged and uploaded:FindFirstChild("Head", true) and uploaded:FindFirstChild("Torso", true) then
			model = uploaded
			source = "uploaded"
		else
			warn("[DragonBoss] the uploaded dragon could not be rigged: " .. tostring(err))
			uploaded:Destroy()
		end
	end
	if not model then
		model = DragonRig.buildStandIn(palette(cfg))
	end
	local m = model :: Model
	m.Name = "Dragon"
	local p = palette(cfg)
	for _, inst in m:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CollisionGroup = COLLISION_GROUP
			inst.CanCollide = false
			inst.CanTouch = false
			inst.Massless = true
			if inst.Name == "HumanoidRootPart" then
				inst.Anchored = true
				inst.CanQuery = false
				inst.Transparency = 1
			else
				inst.Anchored = false
				inst.CanQuery = true
				local segment = DragonRig.segmentOf(inst.Name)
				local seg = segment and DragonRig.ByName[segment]
				inst:SetAttribute("Zone", if seg then seg.Zone else "Torso")
				if seg and seg.Wing then
					inst:SetAttribute("Wing", true)
				end
				if string.find(inst.Name, "Glow", 1, true) then
					inst.Material = Enum.Material.Neon
					inst.Color = if segment == "Head" then p.Eyes else p.Glow
					inst.CastShadow = false
				end
			end
		end
	end
	return m, source
end

-- Spawns the dragon for a fight at `spot` (a point outside the arena, in the air) and registers it.
-- hooks: OnDamage(entry, amount, info), OnDeath, OnRemoved (BossService's).
function DragonBoss.spawn(f: Fight, health: number, hooks: { [string]: any }): any
	local cfg = f.Cfg
	local model, source = DragonBoss.buildModel(cfg)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = Instance.new("Humanoid")
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.NameDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.HipHeight = DragonRig.StandHeight - root.Size.Y / 2
	humanoid.Parent = model
	pcall(function()
		humanoid.EvaluateStateMachine = false
	end)
	for _, state in { Enum.HumanoidStateType.Climbing, Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Seated, Enum.HumanoidStateType.Swimming } do
		pcall(humanoid.SetStateEnabled, humanoid, state, false)
	end
	-- The AnimationController plays nothing on it (no such clip); DragonFx poses it.
	model:SetAttribute("WalkAnim", "DragonPose")
	model:SetAttribute("IdleAnim", "DragonPose")
	model:SetAttribute("WalkAnimSpeed", 9)
	model:SetAttribute("Dragon", true)
	model:SetAttribute("Source", source)
	-- Arrive from beyond the circle, on the side away from the squad, high up.
	local sum, count = Vector3.zero, 0
	for _, member in I.targets() do
		local r = I.rootOf(member)
		if r then
			sum += r.Position
			count += 1
		end
	end
	local squad = if count > 0 then sum / count else f.Center + Vector3.new(0, 0, 10)
	local away = flatUnit(f.Center - squad, Vector3.new(1, 0, 0))
	local start = f.Center + away * f.Radius * 2.2 + Vector3.new(0, f.Cfg.Flight.Altitude + 18, 0)
	local yaw = yawOf(flatUnit(f.Center - start))
	local head = model:FindFirstChild("Head", true)
	local mouthOffset = if head and head:IsA("BasePart") then head.CFrame:PointToObjectSpace(DragonRig.Mouth) else nil
	model.Parent = I.folder()
	root.CFrame = CFrame.new(start) * CFrame.Angles(0, yaw, 0)
	local D = {
		Model = model,
		Root = root,
		Source = source,
		Pos = start,
		Vel = Vector3.zero,
		Yaw = yaw,
		Pitch = 0,
		Roll = 0,
		Mode = "Intro",
		Pose = "",
		PoseAt = now(),
		Airborne = true,
		Parts = {},
		Motors = {},
		Wings = {},
		MouthOffset = mouthOffset,
	}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and DragonRig.ByName[inst.Name] then
			D.Parts[inst.Name] = inst
		elseif inst:IsA("Motor6D") and inst.Part1 and DragonRig.ByName[inst.Part1.Name] then
			D.Motors[inst.Part1.Name] = inst
		end
		if inst:IsA("BasePart") and inst:GetAttribute("Wing") then
			table.insert(D.Wings, inst)
		end
	end
	f.D = D
	setPose(f, "Fly")
	model:SetAttribute("Flying", true)
	local entry = I.register(model, f.Kind, cfg, {
		Health = health,
		Brain = "Boss",
		NoAI = true,
		Regular = false,
		Act = 6,
		Scale = 4,
		DamageScale = hooks.DamageScale or 1,
		OnDamage = hooks.OnDamage,
		OnDeath = hooks.OnDeath,
		OnRemoved = hooks.OnRemoved,
		OnCorpse = function(e)
			DragonBoss.corpse(f, e)
		end,
	})
	-- The approach: fly in over the circle.
	local orbit = orbitFor(f, false)
	local entryAngle = bearing(f, start)
	D.Motion = { Kind = "Goto", Target = orbitPoint(f, orbit, entryAngle), Speed = cfg.Flight.Speed * 1.2 }
	-- Motion every frame, the server's pose ten times a second.
	local poseClock = 0
	f.MotionConnection = RunService.Heartbeat:Connect(function(dt)
		if f.Stopped or entry.Dead then
			return
		end
		local t = now()
		local okStep, err = pcall(stepMotion, f, math.min(dt, 0.1), t)
		if not okStep then
			warn("[DragonBoss] " .. tostring(err))
		end
		poseClock += dt
		if poseClock >= POSE_RATE then
			poseClock = 0
			poseServer(f, t)
		end
	end)
	return entry
end

-- Damage hook: hits on a wing (by the hit's position) take WingDamage.
function DragonBoss.adjustDamage(f: Fight, amount: number, info: { [string]: any }?): number
	local position = info and info.Position
	if typeof(position) ~= "Vector3" or not f.D then
		return amount
	end
	for _, part in f.D.Wings do
		if part.Parent then
			local localPoint = part.CFrame:PointToObjectSpace(position)
			local half = part.Size / 2 + Vector3.new(0.6, 0.6, 0.6)
			if math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z then
				return amount * (f.Cfg.WingDamage or 0.5)
			end
		end
	end
	return amount
end

-- Its death: it falls if it is in the air, lies dead a while (Pose Dead), then fades away.
function DragonBoss.corpse(f: Fight, entry: any)
	local D = f.D
	local model = entry.Model
	model:SetAttribute("Dead", true)
	model:SetAttribute("Telegraph", nil)
	model:SetAttribute("Shroud", nil)
	if entry.Humanoid then
		entry.Humanoid.Health = 0
	end
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CanQuery = false
			inst.CanTouch = false
		end
	end
	if not D then
		model:Destroy()
		return
	end
	if f.MotionConnection then
		f.MotionConnection:Disconnect()
		f.MotionConnection = nil
	end
	local ground = groundBelow(f, D.Pos)
	local rest = ground + Vector3.new(0, DragonRig.StandHeight, 0)
	local falling = D.Pos.Y - rest.Y > 4
	setPose(f, if falling then "Fall" else "Dead")
	D.Mode = "Dead"
	task.spawn(function()
		local p0 = D.Pos
		local duration = if falling then math.clamp((p0.Y - rest.Y) / 30, 0.8, 2.2) else 0.6
		local started = os.clock()
		while model.Parent do
			local u = math.clamp((os.clock() - started) / duration, 0, 1)
			local eased = if falling then u * u else u * u * (3 - 2 * u)
			D.Pos = p0:Lerp(rest, eased)
			D.Pitch += (0 - D.Pitch) * 0.1
			D.Roll += (0 - D.Roll) * 0.1
			D.Root.CFrame = CFrame.new(D.Pos) * CFrame.Angles(0, D.Yaw, 0) * CFrame.Angles(D.Pitch, 0, D.Roll)
			if u >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if not model.Parent then
			return
		end
		setPose(f, "Dead")
		if falling then
			I.fx("DragonLand", { M = model, P = ground, Crash = true })
		end
		model:SetAttribute("Flying", false)
		task.wait(1)
		poseServer(f, now())
		task.wait(13)
		-- Sink and fade.
		local parts = {}
		for _, inst in model:GetDescendants() do
			if inst:IsA("BasePart") and inst.Name ~= "HumanoidRootPart" then
				table.insert(parts, inst)
			end
		end
		for step = 1, 20 do
			if not model.Parent then
				return
			end
			for _, part in parts do
				part.Transparency = math.max(part.Transparency, step / 20)
			end
			D.Root.CFrame -= Vector3.new(0, 0.15, 0)
			task.wait(0.08)
		end
		model:Destroy()
	end)
end

-- The egg sacs (the dragon's pustules): leathery eggs in a ring of scorched stones, ember light
-- showing through their cracks. In local space, the foot at the origin; BossService adds the root.
function DragonBoss.eggSac(f: Fight): Model
	local cfg = f.Cfg
	local p = palette(cfg)
	local model = Instance.new("Model")
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, sphere: boolean?): Part
		local x = Instance.new("Part")
		x.Name = name
		x.Size = size
		x.CFrame = cf
		x.Color = color
		x.Material = material
		x.TopSurface = Enum.SurfaceType.Smooth
		x.BottomSurface = Enum.SurfaceType.Smooth
		if sphere then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = x
		end
		x.Parent = model
		return x
	end
	local shell = Color3.fromRGB(70, 58, 50)
	part("Sac", Vector3.new(2.3, 3.1, 2.3), CFrame.new(0, 1.65, 0) * CFrame.Angles(0, 0, math.rad(6)), shell, Enum.Material.Slate, true)
	part("Egg", Vector3.new(1.7, 2.3, 1.7), CFrame.new(1.5, 1.15, 0.7) * CFrame.Angles(math.rad(-10), 0, math.rad(-18)), shell, Enum.Material.Slate, true)
	part("Egg", Vector3.new(1.5, 2, 1.5), CFrame.new(-1.3, 1.0, 0.9) * CFrame.Angles(math.rad(8), 0, math.rad(22)), shell, Enum.Material.Slate, true)
	-- Ember cracks and the glow at the heart of the clutch.
	part("Glow", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 1.5, -0.95), p.Glow, Enum.Material.Neon, true)
	for i, a in { 0.4, 2.3, 4.1 } do
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		part("Glow_Crack" .. i, Vector3.new(0.14, 1.5, 0.14), CFrame.new(dir * 1.12 + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, -a, math.rad(14)), p.Glow, Enum.Material.Neon)
	end
	-- The nest: scorched stones in a ring.
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2 + 0.3
		local r = 2.6 + 0.3 * math.sin(i * 2.1)
		local size = Vector3.new(1.3 + 0.3 * math.sin(i), 0.8 + 0.25 * math.cos(i * 1.7), 1.1)
		part("Nest", size, CFrame.new(math.cos(a) * r, size.Y / 2 - 0.1, math.sin(a) * r) * CFrame.Angles(0.2 * math.sin(i), a, 0.15 * math.cos(i)), Color3.fromRGB(46, 42, 40), Enum.Material.Basalt)
	end
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- The fight is over (BossService.finish): stop moving it (a dead dragon's fall runs on its own).
function DragonBoss.finish(f: Fight)
	if f.MotionConnection then
		f.MotionConnection:Disconnect()
		f.MotionConnection = nil
	end
end

function DragonBoss.bind(helpers: { [string]: any })
	H = helpers
end

DragonBoss.Rig = DragonRig

return DragonBoss
