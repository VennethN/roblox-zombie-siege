-- Real-server check of the bot squadmates (BotBrain, BotNav, BotService):
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id 72664042853100 --timeout 300 tests/check_bots.luau
--
-- Cloud test servers run scripts, raycasts, PathfindingService and Heartbeat but no physics and no
-- players: humanoids don't walk. So this checks what the bots decide, not how they walk:
--   1. BotBrain on hand-built worlds: defence posts (inside the light, on the threatened side, spread out,
--      4+ studs from everyone, facing out, moving when a side gets heavy and not before), formation slots
--      behind a moving player (and not swinging when the player only looks round), leading along the
--      route with no player standing (nobody ahead of the lead), target priorities (the attacker of a
--      downed teammate, a Ripper winding up, a tethering Binder, the Leech, pustules while the boss is
--      shrouded), no melee on a Bloater, no shots through a teammate, revives (players first, one bot
--      each, not into a swarm), goals that leave acid, Brute slams, boss cones and geysers, reloads and
--      the sidearm, meds, abilities, the supply cache, the landing zone, results, and 40 random waves in
--      which no goal leaves the light and no two goals crowd.
--   2. BotService on a real arena with real bots, infected and hazards: spaced spawns, the snapshot it
--      builds, defence goals from real infected, line of sight through a wall, a teammate in the line of
--      fire, shots that hit, acid from a real Bloater, a real Brute slam wind-up, paths asked for in the
--      background going round a wall, a revive and a bandage carried out, and that a think never yields
--      and stays cheap.
-- Returns { passed, failures, report }.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")

local report: { [string]: any } = {}
local failures: { string } = {}

local function check(ok: any, message: string): boolean
	if not ok then
		table.insert(failures, message)
		return false
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- 1. Decisions on hand-built worlds (only BotBrain and Vector3: this part also runs outside Roblox)

local function pureChecks(BotBrain: any, check: (any, string) -> boolean, report: { [string]: any })
	local V = Vector3.new
	local T0 = 1000

	local function flatDist(a: Vector3, b: Vector3): number
		local dx, dz = a.X - b.X, a.Z - b.Z
		return math.sqrt(dx * dx + dz * dz)
	end

	local function fmt(v: Vector3?): string
		if not v then
			return "nil"
		end
		return string.format("(%.1f, %.1f)", v.X, v.Z)
	end

	-- The heroes' weapons as BotService describes them to the brain: a bow is a gun whose magazine is its
	-- quiver (no reserve), a staff a full-auto gun whose magazine is the bolts its mana pays for (its
	-- reserve standing for the refill).
	local WEAPONS = {
		TwinFlintlocks = { Kind = "Gun", Type = "Twin", Auto = false, MagSize = 2, ReserveFull = 72, Range = 100, Velocity = 1000 },
		Flintlock = { Kind = "Gun", Type = "Pistol", Auto = false, MagSize = 1, ReserveFull = 20, Range = 100, Velocity = 900 },
		HandCrossbow = { Kind = "Gun", Type = "Crossbow", Auto = false, MagSize = 1, ReserveFull = 36, Range = 100, Velocity = 650, HealAllies = true },
		Longbow = { Kind = "Gun", Type = "Bow", Auto = false, MagSize = 40, ReserveFull = 0, Range = 110, Velocity = 480 },
		RuneStaff = { Kind = "Gun", Type = "Staff", Auto = true, MagSize = 20, ReserveFull = 20, Range = 100, Velocity = 700 },
		BusterSword = { Kind = "Melee", Type = "Greatsword", MeleeRange = 9 },
		ArmingSword = { Kind = "Melee", Type = "Sword", MeleeRange = 7.5 },
		Mace = { Kind = "Melee", Type = "Mace", MeleeRange = 7 },
		HuntingKnife = { Kind = "Melee", Type = "Knife", MeleeRange = 6 },
	}
	local KITS = {
		Gunslinger = { "TwinFlintlocks", nil, nil, Q = { Id = "PowderBomb", Kind = "Throw", Item = "PipeBomb" }, F = { Id = "Quickdraw", Kind = "SelfBuff" } },
		Cleric = { "HandCrossbow", nil, "Mace", Q = { Id = "MendingLight", Kind = "ThrowHeal", Params = { Radius = 12 } }, F = { Id = "Sanctuary", Kind = "Deploy", Prop = "SanctuaryWard", Params = { Radius = 14 } } },
		Knight = { "ArmingSword", "Flintlock", nil, Q = { Id = "ShieldCharge", Kind = "Dash", Params = { Distance = 18, Width = 5 } }, F = { Id = "RallyBanner", Kind = "Deploy", Prop = "RallyBanner", Params = { Radius = 18 } } },
		Arcanist = { "RuneStaff", "Flintlock", nil, Q = { Id = "Fireball", Kind = "Bolt", Params = { Radius = 14 } }, F = { Id = "FrostNova", Kind = "Nova", Params = { Radius = 16 } } },
		Ranger = { "Longbow", "Flintlock", "HuntingKnife", Q = { Id = "Volley", Kind = "Barrage", Params = { Radius = 10, Range = 90 } }, F = { Id = "Snare", Kind = "Mine", Prop = "Snare", Params = {} } },
		Breaker = { "BusterSword", "Flintlock", nil, Q = { Id = "Earthsplitter", Kind = "Cone", Params = { Range = 26, Width = 6 } }, F = { Id = "Unbreakable", Kind = "SelfBuff" } },
	}

	local function weapon(slot: number, id: string, mag: number?, reserve: number?): any
		local w = table.clone(WEAPONS[id])
		w.Slot = slot
		w.Id = id
		w.Mag = mag or w.MagSize or 0
		w.Reserve = reserve or w.ReserveFull or 0
		w.Reloading = false
		return w
	end

	local function newWorld(phase: string, t: number?): any
		return { Time = t or T0, Phase = phase, Members = {}, Enemies = {}, Hazards = {}, Crates = {}, Stations = {}, Dark = true }
	end

	local function site(x: number, z: number, radius: number?): any
		local spawns = {}
		for k = 1, 12 do
			local a = k / 12 * math.pi * 2
			table.insert(spawns, V(x + math.cos(a) * 95, 0, z + math.sin(a) * 95))
		end
		return { Id = "Test", Center = V(x, 0, z), Radius = radius or 52, Spawns = spawns }
	end

	local function player(world: any, key: string, x: number, z: number, opts: any?): any
		opts = opts or {}
		local m = {
			Key = key,
			Name = key,
			Position = V(x, 3, z),
			Velocity = opts.Velocity or Vector3.zero,
			Look = opts.Look or V(0, 0, -1),
			IsBot = false,
			IsPlayer = true,
			Downed = opts.Downed == true,
			DownedUntil = opts.DownedUntil,
			Health = opts.Health or 100,
			MaxHealth = 100,
			Bleed = 0,
		}
		table.insert(world.Members, m)
		return m
	end

	local function bot(world: any, key: string, index: number, class: string, x: number, z: number, opts: any?): any
		opts = opts or {}
		local m = {
			Key = key,
			Name = key,
			Position = V(x, 3, z),
			Velocity = Vector3.zero,
			Look = opts.Look or V(0, 0, -1),
			IsBot = true,
			IsPlayer = false,
			Downed = opts.Downed == true,
			DownedUntil = opts.DownedUntil,
			Health = opts.Health or 100,
			MaxHealth = 100,
			Bleed = opts.Bleed or 0,
			Index = index,
		}
		table.insert(world.Members, m)
		local kit = KITS[class]
		local slots = {}
		for slot = 1, 3 do
			if kit[slot] then
				slots[slot] = weapon(slot, kit[slot])
			end
		end
		local abilities = {}
		for _, s in { "Q", "F" } do
			local a = kit[s]
			if a then
				abilities[s] = { Id = a.Id, Kind = a.Kind, Item = a.Item, Prop = a.Prop, Params = a.Params or {}, Ready = opts.Ready == s or opts.Ready == true }
			end
		end
		return {
			Key = key,
			Index = index,
			Class = class,
			Member = m,
			Memory = { Seed = index * 31 + 7 },
			Weapon = slots[1],
			Slots = slots,
			Items = opts.Items or { Bandage = 2, TraumaPad = 1 },
			Abilities = abilities,
			Rooted = false,
			Concussed = false,
			Mask = false,
			Fractured = { Leg = false, Arm = false },
			CanSee = opts.CanSee,
		}
	end

	local function enemy(world: any, key: string, kind: string, x: number, z: number, opts: any?): any
		opts = opts or {}
		local e = {
			Key = key,
			Kind = kind,
			Position = V(x, 3, z),
			Aim = V(x, 3.5, z),
			Head = V(x, 4.5, z),
			Velocity = opts.Velocity or Vector3.zero,
			Look = opts.Look or V(-1, 0, 0),
			Health = 100,
			MaxHealth = 100,
			Boss = opts.Boss,
			Pustule = opts.Pustule,
			Shroud = opts.Shroud,
			Telegraph = opts.Telegraph,
			TelegraphEnds = opts.TelegraphEnds,
			TelegraphRadius = opts.TelegraphRadius,
			Tether = opts.Tether,
		}
		table.insert(world.Enemies, e)
		return e
	end

	-- One think for the squad: the plan and each bot's intent (in index order, sharing claims).
	local function think(world: any, bots: { any }, previous: any?): (any, { [any]: any })
		local plan = BotBrain.plan(world, bots, previous)
		local intents = {}
		local claims = {}
		for _, b in bots do
			local intent = BotBrain.decide(world, b, plan, claims)
			intents[b.Key] = intent
			table.insert(claims, intent.Goal or b.Member.Position)
		end
		return plan, intents
	end

	-- Smallest flat distance between any two points.
	local function minSpacing(points: { Vector3 }): number
		local best = math.huge
		for i = 1, #points do
			for j = i + 1, #points do
				best = math.min(best, flatDist(points[i], points[j]))
			end
		end
		return best
	end

	local function angleFrom(center: Vector3, point: Vector3, direction: Vector3): number
		local offset = Vector3.new(point.X - center.X, 0, point.Z - center.Z)
		if offset.Magnitude < 1e-3 then
			return 0
		end
		return math.deg(math.acos(math.clamp(offset.Unit:Dot(direction.Unit), -1, 1)))
	end

	local function scenario(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if not ok then
			check(false, name .. " errored: " .. tostring(err))
		end
	end

	-- A wave from the east: three bots stacked in the middle, a player standing near them.
	scenario("defend east", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local p1 = player(world, "P1", -5, 6)
		local bots = {
			bot(world, "B1", 1, "Gunslinger", 1, 0),
			bot(world, "B2", 2, "Cleric", 2, 1),
			bot(world, "B3", 3, "Arcanist", 1.5, -1),
		}
		for i = 1, 8 do
			enemy(world, "E" .. i, "Shambler", 70 + i * 2, (i - 4.5) * 4, { Velocity = V(-8, 0, 0) })
		end
		local plan, intents = think(world, bots)
		local points = { p1.Position }
		local detail = {}
		for _, b in bots do
			local post = plan.Posts[b.Key]
			local intent = intents[b.Key]
			check(post and post.Kind == "Defend", "defend: " .. b.Key .. " should have a defence post")
			if not post then
				continue
			end
			local r = flatDist(post.Position, world.Site.Center) / world.Site.Radius
			check(r >= 0.3 and r <= 0.75, string.format("defend: %s post at %.2f of the radius", b.Key, r))
			check(angleFrom(world.Site.Center, post.Position, V(1, 0, 0)) < 75, "defend: " .. b.Key .. " post not on the threatened (east) side: " .. fmt(post.Position))
			local outward = Vector3.new(post.Position.X, 0, post.Position.Z).Unit
			check(post.Face:Dot(outward) > 0.9, "defend: " .. b.Key .. " post doesn't face outwards")
			check(intent.Goal ~= nil and flatDist(intent.Goal, post.Position) < 3.5, "defend: " .. b.Key .. " goal isn't its post")
			check(intent.Speed == "Sprint", "defend: " .. b.Key .. " should sprint to a post 25+ studs away")
			table.insert(points, intent.Goal or b.Member.Position)
			table.insert(detail, b.Key .. "=" .. fmt(post.Position))
		end
		report.defendPosts = table.concat(detail, " ")
		report.defendMinSpacing = math.floor(minSpacing(points) * 10) / 10
		check(minSpacing(points) >= 4, "defend: goals closer than 4 studs: " .. minSpacing(points))
		-- The same layout a moment later: nobody dithers.
		local world2 = table.clone(world)
		world2.Time = T0 + 0.5
		local plan2 = BotBrain.plan(world2, bots, plan)
		for _, b in bots do
			check(plan2.Posts[b.Key] == plan.Posts[b.Key], "defend: posts changed within half a second")
		end
	end)

	scenario("defend two sides", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 0), bot(world, "B2", 2, "Cleric", 2, 0), bot(world, "B3", 3, "Ranger", -2, 0) }
		for i = 1, 5 do
			enemy(world, "E" .. i, "Runner", 80, (i - 3) * 5)
			enemy(world, "W" .. i, "Runner", -80, (i - 3) * 5)
		end
		local plan = think(world, bots)
		local east, west = 0, 0
		for _, b in bots do
			local post = plan.Posts[b.Key]
			if post.Position.X > 5 then
				east += 1
			elseif post.Position.X < -5 then
				west += 1
			end
		end
		check(east >= 1 and west >= 1, string.format("defend: threats east and west should split the bots (east %d, west %d)", east, west))
	end)

	-- The threat moves north: the posts follow (after the re-plan time), then hold through a small drift.
	scenario("defend shift", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 0), bot(world, "B2", 2, "Cleric", 3, 0), bot(world, "B3", 3, "Arcanist", -3, 0) }
		for i = 1, 8 do
			enemy(world, "E" .. i, "Shambler", 80, (i - 4.5) * 4)
		end
		local plan1 = think(world, bots)
		for _, b in bots do
			b.Member.Position = plan1.Posts[b.Key].Position + V(0, 3, 0)
		end
		local world3 = table.clone(world)
		world3.Time = T0 + 1.6
		world3.Enemies = {}
		for i = 1, 8 do
			enemy(world3, "N" .. i, "Shambler", (i - 4.5) * 4, -80)
		end
		local plan3 = think(world3, bots, plan1)
		local north = 0
		for _, b in bots do
			if angleFrom(world.Site.Center, plan3.Posts[b.Key].Position, V(0, 0, -1)) < 75 then
				north += 1
			end
		end
		check(north == 3, "defend: after the threat moved north only " .. north .. " posts moved north")
		local world4 = table.clone(world3)
		world4.Time = T0 + 3.4
		world4.Enemies = {}
		for i = 1, 8 do
			local a = math.rad(-90 + 10) + (i - 4.5) * 0.05
			enemy(world4, "D" .. i, "Shambler", math.cos(a) * 80, math.sin(a) * 80)
		end
		local plan4 = think(world4, bots, plan3)
		local kept = true
		for _, b in bots do
			if plan4.Posts[b.Key] ~= plan3.Posts[b.Key] then
				kept = false
			end
		end
		check(kept, "defend: a 10 degree drift of the threat shouldn't reshuffle the posts")
	end)

	-- Spacing where it is tight: a player walks onto a post, a crowd in one spot, strafing beside a
	-- player, backing off into a teammate.
	scenario("spacing", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 0), bot(world, "B2", 2, "Cleric", 3, 0), bot(world, "B3", 3, "Arcanist", -3, 0) }
		for i = 1, 6 do
			enemy(world, "E" .. i, "Shambler", 80, (i - 3.5) * 4)
		end
		local plan = think(world, bots)
		local taken = plan.Posts.B1.Position
		local p1 = player(world, "P1", taken.X, taken.Z)
		world.Time = T0 + 1.1
		local plan2, intents2 = think(world, bots, plan)
		check(flatDist(plan2.Posts.B1.Position, p1.Position) >= 4.5, "spacing: a player standing on a post should move the post, now " .. flatDist(plan2.Posts.B1.Position, p1.Position))
		for _, b in bots do
			local goal = intents2[b.Key].Goal or b.Member.Position
			check(flatDist(goal, p1.Position) >= 4, "spacing: " .. b.Key .. " goal within 4 studs of the player on its post")
		end

		-- Everyone in one spot, the leader standing still: the bots spread round them.
		local crowd = newWorld("Travel")
		crowd.Dark = false
		local leader = player(crowd, "P1", 0, 0)
		player(crowd, "P2", 2, 1)
		player(crowd, "P3", -1, 2)
		local stacked = { bot(crowd, "B1", 1, "Gunslinger", 0.5, 0.5), bot(crowd, "B2", 2, "Cleric", 1, 0), bot(crowd, "B3", 3, "Ranger", 0, 1) }
		local _, crowdIntents = think(crowd, stacked)
		local others = {}
		for _, m in crowd.Members do
			if not m.IsBot then
				table.insert(others, m.Position)
			end
		end
		local nearest = math.huge
		for _, b in stacked do
			local goal = crowdIntents[b.Key].Goal or b.Member.Position
			for _, other in others do
				nearest = math.min(nearest, flatDist(goal, other))
			end
			table.insert(others, goal)
		end
		check(nearest >= 4, "spacing: bots stacked on three players should spread out, closest " .. nearest)
		check(leader ~= nil, "spacing: crowd leader")

		-- Strafing at a post with a player standing just beside it: never onto the player.
		local strafeWorld = newWorld("Wave")
		strafeWorld.Site = site(0, 0)
		local s1 = bot(strafeWorld, "B1", 1, "Gunslinger", 0, 0)
		enemy(strafeWorld, "E1", "Shambler", 80, 0)
		local strafePlan = BotBrain.plan(strafeWorld, { s1 }, nil)
		local post = strafePlan.Posts.B1.Position
		s1.Member.Position = post + V(0, 3, 0)
		local beside = player(strafeWorld, "P1", post.X, post.Z + 3.5)
		local closest = math.huge
		for i = 1, 30 do
			strafeWorld.Time = T0 + i * 0.4
			local intent = BotBrain.decide(strafeWorld, s1, strafePlan, {})
			if intent.Goal then
				closest = math.min(closest, flatDist(intent.Goal, beside.Position))
			end
		end
		check(closest >= 4, "spacing: strafing shouldn't step onto the player beside the post, closest " .. closest)

		-- Backing off from an infected with a teammate right behind.
		local backWorld = newWorld("Wave")
		backWorld.Site = site(0, 0, 80)
		local front = bot(backWorld, "B1", 1, "Gunslinger", 0, 0)
		local behind = player(backWorld, "P1", -5, 0)
		enemy(backWorld, "Close", "Shambler", 3, 0)
		local backPlan = BotBrain.plan(backWorld, { front }, nil)
		local backIntent = BotBrain.decide(backWorld, front, backPlan, {})
		check(backIntent.Goal and flatDist(backIntent.Goal, behind.Position) >= 4, "spacing: backing off shouldn't walk into the player behind, goal " .. fmt(backIntent.Goal))
	end)

	-- A player walking north: bots take slots behind and beside them.
	scenario("formation", function()
		local world = newWorld("Travel")
		world.Dark = false
		world.Armed = { Center = V(0, 0, -300), Radius = 50, Spawns = {} }
		local leader = player(world, "P1", 0, 0, { Velocity = V(0, 0, -14) })
		local bots = { bot(world, "B1", 1, "Gunslinger", 2, 1), bot(world, "B2", 2, "Cleric", 1, 2), bot(world, "B3", 3, "Arcanist", 3, 0) }
		local plan, intents = think(world, bots)
		local heading = V(0, 0, -1)
		local points = { leader.Position }
		local laterals = {}
		for _, b in bots do
			local post = plan.Posts[b.Key]
			check(post and post.Kind == "Follow", "formation: " .. b.Key .. " should follow")
			local offset = post.Position - leader.Position
			check(offset:Dot(heading) < -2, "formation: " .. b.Key .. " slot isn't behind the leader: " .. fmt(post.Position))
			check(flatDist(post.Position, leader.Position) < 14, "formation: " .. b.Key .. " slot too far from the leader")
			laterals[math.floor(offset.X + 0.5)] = true
			table.insert(points, intents[b.Key].Goal or b.Member.Position)
		end
		local distinct = 0
		for _ in laterals do
			distinct += 1
		end
		check(distinct == 3, "formation: the three slots should differ (left, right, behind)")
		check(minSpacing(points) >= 4, "formation: goals closer than 4 studs: " .. minSpacing(points))
		report.formationSlots = string.format("%s %s %s", fmt(plan.Posts.B1.Position), fmt(plan.Posts.B2.Position), fmt(plan.Posts.B3.Position))
		-- Speed: sprint from far behind, walk when close.
		local farWorld = newWorld("Travel")
		farWorld.Dark = false
		player(farWorld, "P1", 0, 0, { Velocity = V(0, 0, -14) })
		local far = bot(farWorld, "B1", 1, "Gunslinger", 0, 45)
		local _, farIntents = think(farWorld, { far })
		check(farIntents.B1.Speed == "Sprint", "formation: a bot 45 studs behind should sprint, got " .. tostring(farIntents.B1.Speed))
		check(intents.B1.Speed == "Walk", "formation: a bot near its slot should walk, got " .. tostring(intents.B1.Speed))
	end)

	-- The leader stops and looks round: the formation doesn't swing until they keep looking one way.
	scenario("formation heading", function()
		local world = newWorld("Travel")
		world.Dark = false
		local leader = player(world, "P1", 0, 0, { Velocity = V(0, 0, -14) })
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 6), bot(world, "B2", 2, "Cleric", 4, 6) }
		local plan = think(world, bots)
		leader.Velocity = Vector3.zero
		leader.Look = V(1, 0, 0)
		local swung = false
		for _, dt in { 0.2, 0.6, 1.2 } do
			world.Time = T0 + dt
			plan = think(world, bots, plan)
			for _, b in bots do
				if (plan.Posts[b.Key].Position - leader.Position):Dot(V(0, 0, -1)) > -2 then
					swung = true
				end
			end
		end
		check(not swung, "formation: glancing east for a second shouldn't swing the slots")
		for _, dt in { 2.5, 3.2 } do
			world.Time = T0 + dt
			plan = think(world, bots, plan)
		end
		local behindEast = true
		for _, b in bots do
			if (plan.Posts[b.Key].Position - leader.Position):Dot(V(1, 0, 0)) > -1 then
				behindEast = false
			end
		end
		check(behindEast, "formation: after looking east for 3 s the slots should be behind the leader's new facing")
	end)

	-- Nobody standing but bots: the first leads along the route, the others follow, nobody goes ahead.
	scenario("lead route", function()
		local world = newWorld("Travel")
		world.Dark = false
		world.Armed = { Center = V(100, 0, -100), Radius = 50, Spawns = {} }
		world.Route = { V(0, 0, 0), V(0, 0, -100), V(100, 0, -100) }
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, -10), bot(world, "B2", 2, "Cleric", 0, -4), bot(world, "B3", 3, "Arcanist", 2, 0) }
		local plan, intents = think(world, bots)
		check(plan.Posts.B1 and plan.Posts.B1.Kind == "Lead", "lead: the first bot should lead")
		check(intents.B1.Goal and intents.B1.Goal.Z < -25, "lead: the lead should head on along the route, goal " .. fmt(intents.B1.Goal))
		for _, key in { "B2", "B3" } do
			local goal = intents[key].Goal
			check(plan.Posts[key].Kind == "Follow", "lead: " .. key .. " should follow the lead")
			check(goal and goal.Z > -10, "lead: " .. key .. " goal is ahead of the lead: " .. fmt(goal))
		end
		-- A straggler: the lead waits.
		bots[3].Member.Position = V(0, 3, 40)
		local plan2, intents2 = think(world, bots, plan)
		check(plan2.Posts.B1.Waiting == true, "lead: the lead should wait for a bot 50 studs behind")
		check(intents2.B1.Speed == "Still" or not intents2.B1.Goal or flatDist(intents2.B1.Goal, bots[1].Member.Position) < 3, "lead: the waiting lead shouldn't walk on")
	end)

	-- The only player is down on the way: the bots stay with them, nobody leads off along the route.
	scenario("guard downed", function()
		local world = newWorld("Travel")
		world.Dark = false
		world.Armed = { Center = V(0, 0, -300), Radius = 50, Spawns = {} }
		world.Route = { V(0, 0, 0), V(0, 0, -300) }
		local p1 = player(world, "P1", 0, 0, { Downed = true, DownedUntil = T0 + 25 })
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 12), bot(world, "B2", 2, "Cleric", 6, 12), bot(world, "B3", 3, "Arcanist", -6, 12) }
		local plan, intents = think(world, bots)
		local revivers = 0
		for _, b in bots do
			check(plan.Posts[b.Key].Kind ~= "Lead", "guard: nobody leads off while the player is down")
			check(flatDist(plan.Posts[b.Key].Position, p1.Position) < 16, "guard: " .. b.Key .. " should stay by the downed player")
			if plan.Revives[b.Key] == p1 then
				revivers += 1
			end
			local goal = intents[b.Key].Goal
			check(goal == nil or flatDist(goal, p1.Position) < 16, "guard: " .. b.Key .. " goal wanders off " .. fmt(goal))
		end
		check(revivers == 1, "guard: one bot should revive the player, got " .. revivers)
	end)

	-- A beacon just lit, its first wave a few seconds off (the phase still says Travel): into the light.
	scenario("lit beacon", function()
		local world = newWorld("Travel")
		world.Site = site(0, 0)
		player(world, "P1", 2, 3)
		local bots = { bot(world, "B1", 1, "Gunslinger", 60, 0), bot(world, "B2", 2, "Cleric", 62, 5), bot(world, "B3", 3, "Arcanist", 64, -5) }
		local plan, intents = think(world, bots)
		for _, b in bots do
			check(plan.Posts[b.Key].Kind == "Defend", "lit beacon: " .. b.Key .. " should take a defence post")
			local goal = intents[b.Key].Goal
			check(goal and flatDist(goal, world.Site.Center) <= world.Site.Radius - 2, "lit beacon: " .. b.Key .. " should head into the light, goal " .. fmt(goal))
		end
	end)

	local function targetOf(world: any, b: any): string?
		local target = BotBrain.chooseTarget(world, b, nil)
		return target and target.Key
	end

	scenario("targets", function()
		local function base(): (any, any)
			local world = newWorld("Wave")
			world.Site = site(0, 0, 80)
			local b = bot(world, "B1", 1, "Gunslinger", 0, 0)
			return world, b
		end
		local world, b = base()
		enemy(world, "Ripper", "Ripper", 25, 0)
		enemy(world, "Far", "Shambler", 60, 0)
		check(targetOf(world, b) == "Ripper", "targets: a Ripper at 25 should beat a Shambler at 60")

		world, b = base()
		player(world, "P1", 30, 0, { Downed = true, DownedUntil = T0 + 20 })
		enemy(world, "OnDowned", "Shambler", 31, 1)
		enemy(world, "Runner", "Runner", 0, 15)
		check(targetOf(world, b) == "OnDowned", "targets: the infected on a downed teammate should come first, got " .. tostring(targetOf(world, b)))

		world, b = base()
		player(world, "P1", 20, 20)
		enemy(world, "Binder", "Binder", 35, 0, { Tether = "P1" })
		enemy(world, "Runner", "Runner", 12, 0)
		check(targetOf(world, b) == "Binder", "targets: a Binder tethering a teammate should come first")

		world, b = base()
		enemy(world, "Leech", "Leech", 30, 0)
		enemy(world, "Shambler", "Shambler", 20, 0)
		check(targetOf(world, b) == "Leech", "targets: the Leech should come before a Shambler")

		world, b = base()
		enemy(world, "Lunging", "Ripper", 30, 0, { Telegraph = "Lunge", TelegraphEnds = T0 + 0.5 })
		enemy(world, "Brute", "Brute", 22, 0)
		check(targetOf(world, b) == "Lunging", "targets: a Ripper winding up its lunge should be shot first")

		world, b = base()
		enemy(world, "Stalker", "Stalker", 50, 0)
		enemy(world, "Shambler", "Shambler", 60, 0)
		check(targetOf(world, b) == "Shambler", "targets: the Stalker far from everyone isn't worth bullets")
		local near = world.Enemies[1]
		near.Position = V(10, 3, 0)
		check(BotBrain.scoreTarget(world, b, near) ~= nil, "targets: the Stalker on someone should be shot (to stagger it)")

		world, b = base()
		enemy(world, "Boss", "Matriarch", 20, 0, { Boss = true, Shroud = true })
		enemy(world, "Pustule", "Pustule", 15, 10, { Pustule = true })
		check(targetOf(world, b) == "Pustule", "targets: with the boss shrouded the pustule should be shot")

		world, b = base()
		b.CanSee = function(e: any): boolean
			return e.Key ~= "Hidden"
		end
		enemy(world, "Hidden", "Ripper", 20, 0)
		enemy(world, "Open", "Shambler", 50, 0)
		check(targetOf(world, b) == "Open", "targets: nothing behind a wall")
	end)

	-- No shots through a teammate.
	scenario("line of fire", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local b = bot(world, "B1", 1, "Gunslinger", 0, 0)
		local p1 = player(world, "P1", 15, 0.5)
		enemy(world, "E1", "Shambler", 30, 0)
		local plan = BotBrain.plan(world, { b }, nil)
		BotBrain.decide(world, b, plan, {})
		world.Time = T0 + 0.6
		local intent = BotBrain.decide(world, b, plan, {})
		check(intent.Target and intent.Target.Key == "E1", "line of fire: the bot should still have the target")
		check(not intent.Fire and intent.Blocked, "line of fire: a teammate in the way should stop the shot")
		p1.Position = V(15, 3, 9)
		world.Time = T0 + 1.2
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Fire, "line of fire: with the way clear the bot should fire")
	end)

	scenario("bloater", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local v = bot(world, "V1", 1, "Breaker", 0, 0)
		local bloater = enemy(world, "Bloater", "Bloater", 3, 0)
		table.insert(world.Hazards, { Kind = "Bloater", Position = V(3, 0, 0), Radius = 8.5 })
		local plan = BotBrain.plan(world, { v }, nil)
		local intent = BotBrain.decide(world, v, plan, {})
		check(not intent.Melee, "bloater: never melee a Bloater")
		check(not intent.Fire, "bloater: don't pop a Bloater in your own face")
		check(intent.Goal and flatDist(intent.Goal, bloater.Position) >= 9, "bloater: back away out of its burst, goal " .. fmt(intent.Goal))
		-- At range: the Breaker takes the flintlock to it.
		bloater.Position = V(16, 3, 0)
		bloater.Aim = V(16, 3.5, 0)
		world.Hazards = { { Kind = "Bloater", Position = V(16, 0, 0), Radius = 8.5 } }
		intent = BotBrain.decide(world, v, plan, {})
		check(intent.Equip == 2 and not intent.Melee, "bloater: the Breaker should draw the flintlock for a Bloater at range")
		v.Weapon = v.Slots[2]
		world.Time = T0 + 0.6
		intent = BotBrain.decide(world, v, plan, {})
		check(intent.Fire and not intent.Melee, "bloater: then shoot it from range")
		-- Flintlock dry: the blade stays off it, the Breaker keeps away.
		v.Weapon = v.Slots[1]
		v.Slots[2].Mag, v.Slots[2].Reserve = 0, 0
		bloater.Position = V(6, 3, 0)
		bloater.Aim = V(6, 3.5, 0)
		world.Hazards = { { Kind = "Bloater", Position = V(6, 0, 0), Radius = 8.5 } }
		world.Time = T0 + 1.2
		intent = BotBrain.decide(world, v, plan, {})
		check(not intent.Melee, "bloater: with no pistol rounds, never swing at it")
		check(intent.Goal and flatDist(intent.Goal, bloater.Position) >= 9, "bloater: with no pistol rounds, keep away from it (mode " .. tostring(intent.Mode) .. ")")
	end)

	scenario("revive", function()
		-- Players first, even when a downed bot is closer.
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local p1 = player(world, "P1", 20, 0, { Downed = true, DownedUntil = T0 + 25 })
		local b1 = bot(world, "B1", 1, "Gunslinger", -12, 6)
		local b3 = bot(world, "B3", 3, "Arcanist", -8, 0, { Downed = true, DownedUntil = T0 + 10 })
		local plan = BotBrain.plan(world, { b1, b3 }, nil)
		check(plan.Revives.B1 == p1, "revive: the player should be revived before a downed bot")

		-- One bot per downed teammate.
		world = newWorld("Wave")
		world.Site = site(0, 0)
		p1 = player(world, "P1", 0, 0, { Downed = true, DownedUntil = T0 + 25 })
		local a = bot(world, "B1", 1, "Gunslinger", 6, 0)
		local c = bot(world, "B2", 2, "Arcanist", -6, 0)
		plan = BotBrain.plan(world, { a, c }, nil)
		local count = (if plan.Revives.B1 == p1 then 1 else 0) + (if plan.Revives.B2 == p1 then 1 else 0)
		check(count == 1, "revive: exactly one bot should take the revive, got " .. count)

		-- Adjacent and quiet: revive, hands off the trigger.
		world = newWorld("Wave")
		world.Site = site(0, 0)
		p1 = player(world, "P1", 10, 0, { Downed = true, DownedUntil = T0 + 25 })
		a = bot(world, "B1", 1, "Gunslinger", 12.5, 0)
		plan = BotBrain.plan(world, { a }, nil)
		local intent = BotBrain.decide(world, a, plan, {})
		check(intent.Revive == p1 and not intent.Fire and intent.Speed == "Still", "revive: an adjacent bot should revive (mode " .. tostring(intent.Mode) .. ")")

		-- A swarm on them: clear it first, from a few studs off.
		world = newWorld("Wave")
		world.Site = site(0, 0)
		p1 = player(world, "P1", 10, 0, { Downed = true, DownedUntil = T0 + 25 })
		a = bot(world, "B1", 1, "Gunslinger", -15, 0)
		for i, offset in { V(2, 0, 1), V(1, 0, -2), V(-2, 0, 2), V(-1, 0, -1) } do
			enemy(world, "S" .. i, "Shambler", 10 + offset.X, offset.Z)
		end
		plan = BotBrain.plan(world, { a }, nil)
		intent = BotBrain.decide(world, a, plan, {})
		check(intent.Revive == nil and intent.Mode == "Cover", "revive: don't kneel into a swarm (mode " .. tostring(intent.Mode) .. ")")
		check(intent.Goal == nil or flatDist(intent.Goal, p1.Position) >= 7, "revive: cover from a few studs off, goal " .. fmt(intent.Goal))
		check(intent.Target and string.sub(intent.Target.Key, 1, 1) == "S", "revive: shoot what is on the downed teammate")
		-- ...unless they are about to bleed out.
		p1.DownedUntil = T0 + 5
		intent = BotBrain.decide(world, a, plan, {})
		check(intent.Mode == "ToRevive" and intent.Goal and flatDist(intent.Goal, p1.Position) < BotBrain.ReviveReach, "revive: with 5 s left, go anyway")

		-- Out in the dark during a wave: no bot follows them out (they crawl back in).
		world = newWorld("Wave")
		world.Site = site(0, 0)
		player(world, "P1", 60, 0, { Downed = true, DownedUntil = T0 + 25 })
		a = bot(world, "B1", 1, "Gunslinger", 40, 0)
		plan = BotBrain.plan(world, { a }, nil)
		check(plan.Revives.B1 == nil, "revive: never out of the light during a wave")
	end)

	scenario("hazards", function()
		local function base(): (any, any)
			local world = newWorld("Wave")
			world.Site = site(0, 0)
			local b = bot(world, "B1", 1, "Gunslinger", 10, 0)
			return world, b
		end
		local function inside(world: any, point: Vector3?): boolean
			return point ~= nil and flatDist(point, world.Site.Center) <= world.Site.Radius - 2
		end
		-- In acid.
		local world, b = base()
		table.insert(world.Hazards, { Kind = "Acid", Position = V(10, 0, 0), Radius = 7.5, Ends = T0 + 6, Static = true })
		local _, intents = think(world, { b })
		local goal = intents.B1.Goal
		check(goal and flatDist(goal, V(10, 0, 0)) >= 8.5 and inside(world, goal), "hazards: out of the acid and still in the light, goal " .. fmt(goal))
		check(intents.B1.Mode == "Evade" and intents.B1.Speed == "Sprint", "hazards: sprint out of acid")
		-- A Brute winding up a slam 6 studs away.
		world, b = base()
		enemy(world, "Brute", "Brute", 16, 0, { Telegraph = "Slam", TelegraphEnds = T0 + 3, TelegraphRadius = 14 })
		table.insert(world.Hazards, { Kind = "Slam", Position = V(16, 0, 0), Radius = 14, Ends = T0 + 3.4 })
		_, intents = think(world, { b })
		goal = intents.B1.Goal
		check(goal and flatDist(goal, V(16, 0, 0)) >= 14 and inside(world, goal), "hazards: out of the slam radius, goal " .. fmt(goal))
		-- A boss cone aimed at the bot.
		world, b = base()
		b.Member.Position = V(0, 3, 0)
		enemy(world, "Boss", "Matriarch", 0, -20, { Boss = true, Look = V(0, 0, 1), Telegraph = "Cone", TelegraphEnds = T0 + 1, TelegraphRadius = 32 })
		local cone = { Kind = "Cone", Shape = "Cone", Position = V(0, 0, -20), Direction = V(0, 0, 1), Radius = 32, Angle = math.rad(27.5), Ends = T0 + 2 }
		table.insert(world.Hazards, cone)
		table.insert(world.Hazards, { Kind = "BossReach", Position = V(0, 0, -20), Radius = 12 })
		_, intents = think(world, { b })
		goal = intents.B1.Goal
		check(goal and BotBrain.danger(goal, { cone }, T0, 0) == 0 and inside(world, goal), "hazards: out of the boss's cone, goal " .. fmt(goal))
		-- A geyser marker under the bot.
		world, b = base()
		table.insert(world.Hazards, { Kind = "Geyser", Position = V(10, 0, 0), Radius = 5, Ends = T0 + 1.5, Static = true })
		_, intents = think(world, { b })
		goal = intents.B1.Goal
		check(goal and flatDist(goal, V(10, 0, 0)) >= 6, "hazards: off the geyser, goal " .. fmt(goal))
		-- Posts aren't laid in acid.
		world, b = base()
		b.Member.Position = V(0, 3, 0)
		for i = 1, 6 do
			enemy(world, "E" .. i, "Shambler", 80, (i - 3.5) * 3)
		end
		table.insert(world.Hazards, { Kind = "Acid", Position = V(28.6, 0, 0), Radius = 7.5, Ends = T0 + 6, Static = true })
		local plan = BotBrain.plan(world, { b }, nil)
		check(flatDist(plan.Posts.B1.Position, V(28.6, 0, 0)) >= 9, "hazards: a post was laid in acid at " .. fmt(plan.Posts.B1.Position))
		-- A stomp ring: jump just before it passes.
		local ring = { { Kind = "Stomp", Shape = "Ring", Position = V(0, 0, 0), Radius = 48, Speed = 34, Started = T0 - 0.5, Ends = T0 + 1 } }
		check(BotBrain.ringJump(V(19, 3, 0), ring, T0), "hazards: jump the stomp ring as it arrives")
		check(not BotBrain.ringJump(V(40, 3, 0), ring, T0), "hazards: don't jump a ring that is still far off")
	end)

	-- Somewhere with no room to stand (a building): no post there, and no back-off into it.
	scenario("ground", function()
		local function solid(p: Vector3): boolean
			return p.X > 20 and p.X < 36 and math.abs(p.Z) < 18
		end
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		world.Ground = function(p: Vector3): Vector3?
			if solid(p) then
				return nil
			end
			return V(p.X, 0, p.Z)
		end
		local b = bot(world, "B1", 1, "Gunslinger", 0, 0)
		for i = 1, 6 do
			enemy(world, "E" .. i, "Shambler", 80, (i - 3.5) * 3)
		end
		local plan, intents = think(world, { b })
		check(not solid(plan.Posts.B1.Position), "ground: a post was laid inside a building at " .. fmt(plan.Posts.B1.Position))
		check(intents.B1.Goal and not solid(intents.B1.Goal), "ground: a goal inside a building " .. fmt(intents.B1.Goal))
		-- Backing off from an infected towards the building.
		local backWorld = newWorld("Wave")
		backWorld.Site = site(0, 0, 80)
		backWorld.Ground = world.Ground
		local front = bot(backWorld, "B1", 1, "Gunslinger", 17, 0)
		enemy(backWorld, "Close", "Shambler", 14, 0)
		local backPlan = BotBrain.plan(backWorld, { front }, nil)
		local intent = BotBrain.decide(backWorld, front, backPlan, {})
		check(intent.Goal and not solid(intent.Goal), "ground: backing off into a building, goal " .. fmt(intent.Goal))
	end)

	scenario("weapons", function()
		-- The Arcanist: a full-auto staff (its mana as a magazine) and a flintlock sidearm.
		local function base(): (any, any)
			local world = newWorld("Wave")
			world.Site = site(0, 0, 80)
			local b = bot(world, "B1", 1, "Arcanist", 0, 0)
			return world, b
		end
		local world, b = base()
		b.Weapon.Mag = 0
		local plan = BotBrain.plan(world, { b }, nil)
		local intent = BotBrain.decide(world, b, plan, {})
		check(intent.Reload and not intent.Fire, "weapons: an empty magazine with nothing near should reload")
		-- Empty with a Shambler in the face: the pistol, and it stays out while it's close.
		world, b = base()
		b.Weapon.Mag = 0
		enemy(world, "Close", "Shambler", 4, 0)
		plan = BotBrain.plan(world, { b }, nil)
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Equip == 2, "weapons: empty primary with an infected at 4 studs should draw the sidearm, got " .. tostring(intent.Equip))
		b.Weapon = b.Slots[2]
		world.Time = T0 + 0.6
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Equip == nil and intent.Fire, "weapons: keep shooting the sidearm while it's close")
		-- Low magazine: reload in a lull, not with infected close.
		world, b = base()
		b.Weapon.Mag = 5
		enemy(world, "Mid", "Shambler", 30, 0)
		plan = BotBrain.plan(world, { b }, nil)
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Reload, "weapons: 5 of 20 with the nearest at 30 studs should hold for mana")
		world.Enemies[1].Position = V(15, 3, 0)
		intent = BotBrain.decide(world, b, plan, {})
		check(not intent.Reload, "weapons: 5 of 20 with an infected at 15 studs should keep shooting")
		-- Dry primary: the sidearm.
		world, b = base()
		b.Weapon.Mag, b.Weapon.Reserve = 0, 0
		enemy(world, "Far", "Shambler", 40, 0)
		plan = BotBrain.plan(world, { b }, nil)
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Equip == 2, "weapons: a dry primary should switch to the sidearm")
		-- A Shambler at arm's length: step back while shooting.
		world, b = base()
		local close = enemy(world, "Close", "Shambler", 3, 0)
		plan = BotBrain.plan(world, { b }, nil)
		BotBrain.decide(world, b, plan, {})
		world.Time = T0 + 0.6
		intent = BotBrain.decide(world, b, plan, {})
		check(intent.Mode == "BackOff" and intent.Goal and flatDist(intent.Goal, close.Position) > 6, "weapons: back off from an infected at arm's length, goal " .. fmt(intent.Goal))
		check(intent.Fire and not intent.Melee, "weapons: and keep shooting (no blade)")
		-- A melee hero (the Breaker) closes on what is near and swings.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local v = bot(world, "V1", 1, "Breaker", 0, 0)
		local near = enemy(world, "Near", "Shambler", 6, 0)
		plan = BotBrain.plan(world, { v }, nil)
		BotBrain.decide(world, v, plan, {})
		world.Time = T0 + 0.6
		intent = BotBrain.decide(world, v, plan, {})
		check(intent.Mode == "Engage" and intent.Goal and flatDist(intent.Goal, near.Position) < 5, "weapons: the Breaker should close on an infected 6 studs away")
		check(intent.Melee, "weapons: and swing at it")
		-- The heavy (it staggers) on one winding up.
		near.Telegraph = "Lunge"
		near.TelegraphEnds = T0 + 1.5
		world.Time = T0 + 1.2
		intent = BotBrain.decide(world, v, plan, {})
		check(intent.Melee and intent.Heavy, "weapons: the Breaker should swing the heavy at an infected winding up")
		-- Lying down, the Cleric and the Gunslinger fight with their primaries; the Ranger with the flintlock.
		for _, entry in { { "Cleric", 1 }, { "Gunslinger", 1 }, { "Ranger", 2 } } do
			world = newWorld("Wave")
			world.Site = site(0, 0, 80)
			local down = bot(world, "D1", 1, entry[1], 0, 0, { Downed = true, DownedUntil = T0 + 20 })
			enemy(world, "Close", "Shambler", 10, 0)
			-- Holding something else where there is something else to hold.
			down.Weapon = down.Slots[if entry[2] == 1 then 3 else 1] or down.Slots[1]
			plan = BotBrain.plan(world, { down }, nil)
			intent = BotBrain.decide(world, down, plan, {})
			local holds = if intent.Equip then intent.Equip else down.Weapon.Slot
			check(holds == entry[2], string.format("weapons: a downed %s should fight from slot %d, got %s", entry[1], entry[2], tostring(holds)))
			if not intent.Equip then
				check(intent.Fire, "weapons: a downed " .. entry[1] .. " should shoot back")
			end
		end
		-- The Cleric puts a healing bolt into a hurt squadmate when nothing presses.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local cleric = bot(world, "C1", 1, "Cleric", 0, 0)
		local hurt = player(world, "P1", 18, 0, { Health = 35 })
		plan = BotBrain.plan(world, { cleric }, nil)
		intent = BotBrain.decide(world, cleric, plan, {})
		check(intent.HealShot == hurt and intent.Aim ~= nil, "weapons: the Cleric should shoot a healing bolt into a hurt squadmate")
	end)

	scenario("meds", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local b = bot(world, "B1", 1, "Gunslinger", 0, 0, { Health = 30 })
		local plan = BotBrain.plan(world, { b }, nil)
		check(BotBrain.decide(world, b, plan, {}).UseItem == "Bandage", "meds: hurt with nothing near should bandage")
		world = newWorld("Wave")
		world.Site = site(0, 0)
		b = bot(world, "B1", 1, "Gunslinger", 0, 0, { Health = 80, Bleed = 2 })
		plan = BotBrain.plan(world, { b }, nil)
		local item = BotBrain.decide(world, b, plan, {}).UseItem
		check(item == "TraumaPad" or item == "Bandage", "meds: bleeding with nothing near should stop the bleeding")
		world = newWorld("Wave")
		world.Site = site(0, 0)
		b = bot(world, "B1", 1, "Gunslinger", 0, 0, { Health = 30 })
		enemy(world, "Runner", "Runner", 4, 0)
		plan = BotBrain.plan(world, { b }, nil)
		check(BotBrain.decide(world, b, plan, {}).UseItem == nil, "meds: not with a Runner at 4 studs")
	end)

	scenario("abilities", function()
		local function aimedEast(ability: any): boolean
			return ability ~= nil and ability.Direction ~= nil and Vector3.new(ability.Direction.X, 0, ability.Direction.Z).Unit.X > 0.95
		end
		-- A powder bomb into a pack.
		local world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local b = bot(world, "B1", 1, "Gunslinger", 0, 0, { Ready = "Q" })
		for i = 1, 5 do
			enemy(world, "E" .. i, "Shambler", 25 + (i % 2) * 2, (i - 3) * 1.5)
		end
		local plan = BotBrain.plan(world, { b }, nil)
		local intent = BotBrain.decide(world, b, plan, {})
		local ability = intent.Ability
		check(ability and ability.Slot == "Q" and aimedEast(ability), "abilities: the Gunslinger should throw a powder bomb into the pack to the east")
		-- Quickdraw with a pack on the squad.
		b = bot(world, "B2", 2, "Gunslinger", 2, 6, { Ready = "F" })
		plan = BotBrain.plan(world, { b }, nil)
		ability = BotBrain.decide(world, b, plan, {}).Ability
		check(ability and ability.Slot == "F", "abilities: the Gunslinger should quickdraw with a pack in reach")
		-- Mending light to a hurt player.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local cleric = bot(world, "M1", 1, "Cleric", 0, 0, { Ready = "Q" })
		local hurt = player(world, "P1", 15, 0, { Health = 40 })
		plan = BotBrain.plan(world, { cleric }, nil)
		ability = BotBrain.decide(world, cleric, plan, {}).Ability
		check(ability and ability.Slot == "Q" and ability.Point and flatDist(ability.Point, hurt.Position) < 2, "abilities: the Cleric should throw mending light to the hurt player")
		-- A sanctuary by a downed teammate.
		world = newWorld("Break")
		world.Site = site(0, 0, 80)
		cleric = bot(world, "M1", 1, "Cleric", 0, 0, { Ready = "F" })
		player(world, "P1", 6, 0, { Downed = true, DownedUntil = T0 + 20 })
		plan = BotBrain.plan(world, { cleric }, nil)
		ability = BotBrain.decide(world, cleric, plan, {}).Ability
		check(ability and ability.Slot == "F", "abilities: the Cleric should raise a sanctuary by a downed teammate")
		-- Frost nova on a Ravager (Ripper) winding up next to the Arcanist.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local arcanist = bot(world, "A1", 1, "Arcanist", 0, 0, { Ready = "F" })
		enemy(world, "Ripper", "Ripper", 6, 2, { Telegraph = "Lunge", TelegraphEnds = T0 + 0.6 })
		plan = BotBrain.plan(world, { arcanist }, nil)
		ability = BotBrain.decide(world, arcanist, plan, {}).Ability
		check(ability and ability.Slot == "F", "abilities: the Arcanist should frost-nova a Ripper winding up beside it")
		-- A fireball into a pack.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		arcanist = bot(world, "A1", 1, "Arcanist", 0, 0, { Ready = "Q" })
		for i = 1, 5 do
			enemy(world, "E" .. i, "Shambler", 30 + (i % 2) * 2, (i - 3) * 1.5)
		end
		plan = BotBrain.plan(world, { arcanist }, nil)
		ability = BotBrain.decide(world, arcanist, plan, {}).Ability
		check(ability and ability.Slot == "Q" and aimedEast(ability), "abilities: the Arcanist should hurl a fireball into the pack to the east")
		-- A volley on a pack.
		local ranger = bot(world, "R1", 2, "Ranger", 0, 6, { Ready = "Q" })
		plan = BotBrain.plan(world, { ranger }, nil)
		ability = BotBrain.decide(world, ranger, plan, {}).Ability
		check(ability and ability.Slot == "Q" and ability.Point and flatDist(ability.Point, V(31, 0, 0)) < 6, "abilities: the Ranger should loose a volley on the pack")
		-- Earthsplitter along a file in front.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local breaker = bot(world, "V1", 1, "Breaker", 0, 0, { Ready = "Q" })
		enemy(world, "A", "Shambler", 3, 0)
		enemy(world, "B", "Shambler", 8, 1)
		enemy(world, "C", "Shambler", 14, -1)
		plan = BotBrain.plan(world, { breaker }, nil)
		ability = BotBrain.decide(world, breaker, plan, {}).Ability
		check(ability and ability.Slot == "Q", "abilities: the Breaker should split the earth along a file in front of it")
		-- Unbreakable when the crowd is on it.
		breaker = bot(world, "V2", 2, "Breaker", 1, 1, { Ready = "F" })
		enemy(world, "D", "Shambler", 2, 3)
		plan = BotBrain.plan(world, { breaker }, nil)
		ability = BotBrain.decide(world, breaker, plan, {}).Ability
		check(ability and ability.Slot == "F", "abilities: the Breaker should stand unbreakable with the crowd on it")
		-- A shield charge through a knot in front.
		world = newWorld("Wave")
		world.Site = site(0, 0, 80)
		local knight = bot(world, "K1", 1, "Knight", 0, 0, { Ready = "Q" })
		enemy(world, "A", "Shambler", 5, 0)
		enemy(world, "B", "Shambler", 9, 1)
		plan = BotBrain.plan(world, { knight }, nil)
		ability = BotBrain.decide(world, knight, plan, {}).Ability
		check(ability and ability.Slot == "Q", "abilities: the Knight should charge through the Hollow in front")
	end)

	scenario("supply", function()
		local world = newWorld("Supply")
		world.Site = site(0, 0)
		world.Supply = V(20, 0, 0)
		world.SupplyKey = "drop1"
		local bots = { bot(world, "B1", 1, "Gunslinger", -10, 0), bot(world, "B2", 2, "Cleric", -12, 4), bot(world, "B3", 3, "Arcanist", -8, -4) }
		local plan, intents = think(world, bots)
		local points = {}
		for _, b in bots do
			local post = plan.Posts[b.Key]
			check(post and flatDist(post.Position, world.Supply) <= 12, "supply: " .. b.Key .. " should hold near the cache")
			local goal = intents[b.Key].Goal
			check(goal and flatDist(goal, world.Supply) <= 12, "supply: " .. b.Key .. " should go to the cache, goal " .. fmt(goal))
			table.insert(points, post.Position)
		end
		check(minSpacing(points) >= 4, "supply: posts closer than 4 studs")
		bots[1].Member.Position = V(14, 3, 0)
		local _, intents2 = think(world, bots, plan)
		check(intents2.B1.Restock, "supply: a bot at the cache should restock")
		-- A cache out in the dark, too far for a quick run: wait at the edge of the light.
		world.Supply = V(85, 0, 0)
		world.SupplyKey = "drop2"
		for _, b in bots do
			b.Memory.Restocked = nil
		end
		local plan3, intents3 = think(world, bots)
		for _, b in bots do
			local post = plan3.Posts[b.Key]
			check(post.Position.X > 35 and flatDist(post.Position, world.Site.Center) <= world.Site.Radius - 2, "supply: with the cache in the dark, wait at the near edge of the light")
			check(intents3[b.Key].Mode ~= "Restock", "supply: no long run into the dark")
		end
	end)

	scenario("evac", function()
		local world = newWorld("Boarding")
		world.Dark = false
		world.Evac = { Center = V(0, 0, 200), Radius = 18 }
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 170), bot(world, "B2", 2, "Cleric", 5, 172), bot(world, "B3", 3, "Arcanist", -5, 168) }
		local plan, intents = think(world, bots)
		local points = {}
		for _, b in bots do
			local goal = intents[b.Key].Goal
			check(plan.Posts[b.Key].Kind == "Evac", "evac: " .. b.Key .. " should take a landing zone post")
			check(goal and flatDist(goal, world.Evac.Center) <= world.Evac.Radius - 1, "evac: " .. b.Key .. " goal outside the landing zone " .. fmt(goal))
			table.insert(points, goal or b.Member.Position)
		end
		check(minSpacing(points) >= 4, "evac: goals closer than 4 studs: " .. minSpacing(points))
	end)

	scenario("results", function()
		local world = newWorld("Results")
		local b = bot(world, "B1", 1, "Gunslinger", 0, 0)
		enemy(world, "E", "Shambler", 10, 0)
		local plan = BotBrain.plan(world, { b }, nil)
		local intent = BotBrain.decide(world, b, plan, {})
		check(intent.Speed == "Still" and not intent.Fire and intent.Goal == nil, "results: bots stand still")
	end)

	-- Walks a bot one think towards its goal the way BotNav.drive does: straight, plus a push away from
	-- squad members closer than 4.6 studs.
	local function walk(b: any, intent: any, world: any)
		local goal = intent.Goal
		if not goal or intent.Speed == "Still" then
			return
		end
		local position = b.Member.Position
		local to = Vector3.new(goal.X - position.X, 0, goal.Z - position.Z)
		local distance = to.Magnitude
		local push = Vector3.zero
		for _, m in world.Members do
			if m ~= b.Member then
				local away = Vector3.new(position.X - m.Position.X, 0, position.Z - m.Position.Z)
				local d = away.Magnitude
				if d < 4.6 and d > 0.01 then
					push += away.Unit * (1 - d / 4.6)
				end
			end
		end
		if distance < 1.1 and push.Magnitude < 0.35 then
			return
		end
		local direction = (if distance > 0.01 then to.Unit else Vector3.zero) + push * 1.3
		if direction.Magnitude < 0.01 then
			return
		end
		local speed = if intent.Speed == "Sprint" then 19.5 else 14
		local stride = if distance < 1.1 then 0.3 else math.min(distance, speed * 0.15)
		b.Member.Position += direction.Unit * stride
	end

	-- 15 seconds of a wave, the bots walking to their goals each think (the servers can't walk them): they
	-- settle on the threatened side, spaced, in the light, without reshuffling or jittering.
	scenario("settle", function()
		local world = newWorld("Wave")
		world.Site = site(0, 0)
		local p1 = player(world, "P1", -4, 4)
		local bots = { bot(world, "B1", 1, "Gunslinger", 0, 0), bot(world, "B2", 2, "Cleric", 1, 0), bot(world, "B3", 3, "Arcanist", 0, 1) }
		for i = 1, 10 do
			local a = math.rad(-25 + i * 5)
			enemy(world, "E" .. i, if i % 3 == 0 then "Runner" else "Shambler", math.cos(a) * 110, math.sin(a) * 110)
		end
		local plan = nil
		local layouts, lastLayout = 0, nil
		local jitter = 0
		local lastGoal: { [string]: Vector3 } = {}
		local closest = math.huge
		for n = 1, 100 do
			world.Time = T0 + n * 0.15
			for _, e in world.Enemies do
				local offset = Vector3.new(-e.Position.X, 0, -e.Position.Z)
				if offset.Magnitude > 46 then
					e.Velocity = offset.Unit * 9
					e.Position += e.Velocity * 0.15
					e.Aim = e.Position + V(0, 0.5, 0)
					e.Head = e.Position + V(0, 1.5, 0)
				else
					e.Velocity = Vector3.zero
				end
			end
			local intents
			plan, intents = think(world, bots, plan)
			if plan.Layout ~= lastLayout then
				layouts += 1
				lastLayout = plan.Layout
			end
			for _, b in bots do
				local intent = intents[b.Key]
				local goal = intent.Goal
				local post = plan.Posts[b.Key]
				if goal and post and flatDist(b.Member.Position, post.Position) < 1.5 and lastGoal[b.Key] then
					jitter = math.max(jitter, flatDist(goal, lastGoal[b.Key]))
				end
				lastGoal[b.Key] = goal
				walk(b, intent, world)
			end
			if n > 20 then
				local points = { p1.Position }
				for _, b in bots do
					table.insert(points, b.Member.Position)
				end
				closest = math.min(closest, minSpacing(points))
			end
		end
		local east = 0
		for _, b in bots do
			local position = b.Member.Position
			check(flatDist(position, world.Site.Center) <= world.Site.Radius - 2, "settle: " .. b.Key .. " ended outside the light")
			if position.X > 5 then
				east += 1
			end
		end
		report.settle = string.format("%d layouts in 15 s, closest pair %.1f studs (after 3 s), goal jitter at a post %.1f studs", layouts, closest, jitter)
		check(east == 3, "settle: all three bots should end on the threatened (east) side, got " .. east)
		check(closest >= 4, "settle: two squad members came within 4 studs: " .. closest)
		check(layouts <= 4, "settle: the defence was laid out " .. layouts .. " times in 15 s (dithering)")
		check(jitter <= 6, "settle: a bot at its post moved its goal " .. jitter .. " studs in one think")
	end)

	-- A player walks north, turns east, then stops and looks round; the bots walk their goals each think.
	scenario("follow walk", function()
		local world = newWorld("Travel")
		world.Dark = false
		local p1 = player(world, "P1", 0, 0)
		local bots = { bot(world, "B1", 1, "Gunslinger", 1, 1), bot(world, "B2", 2, "Cleric", 0, 2), bot(world, "B3", 3, "Ranger", 2, 0) }
		local plan = nil
		local farthest, closest, ahead = 0, math.huge, 0
		for n = 1, 100 do
			local t = n * 0.15
			world.Time = T0 + t
			if t < 5 then
				p1.Velocity = V(0, 0, -14)
				p1.Look = V(0, 0, -1)
			elseif t < 10 then
				p1.Velocity = V(14, 0, 0)
				p1.Look = V(1, 0, 0)
			else
				p1.Velocity = Vector3.zero
				local a = math.sin(t * 1.7) * 2.5
				p1.Look = V(math.cos(a), 0, math.sin(a))
			end
			p1.Position += p1.Velocity * 0.15
			local intents
			plan, intents = think(world, bots, plan)
			for _, b in bots do
				walk(b, intents[b.Key], world)
			end
			if t > 1.5 then
				local points = { p1.Position }
				for _, b in bots do
					table.insert(points, b.Member.Position)
					farthest = math.max(farthest, flatDist(b.Member.Position, p1.Position))
					-- Walking: nobody gets out in front of the player.
					if p1.Velocity.Magnitude > 1 and (b.Member.Position - p1.Position):Dot(p1.Velocity.Unit) > 2 then
						ahead += 1
					end
				end
				closest = math.min(closest, minSpacing(points))
			end
		end
		report.followWalk = string.format("farthest %.1f studs behind, closest pair %.1f studs, %d bot-thinks ahead of the walking player", farthest, closest, ahead)
		check(farthest <= 18, "follow: a bot fell " .. farthest .. " studs behind a walking player")
		check(closest >= 4, "follow: two squad members came within 4 studs: " .. closest)
		check(ahead <= 6, "follow: bots walked ahead of the player " .. ahead .. " times")
	end)

	-- Random waves: no goal leaves the light, no two goals crowd, every think stays cheap.
	scenario("random waves", function()
		local seed = 12345
		local function rand(): number
			seed = (seed * 16807) % 2147483647
			return seed / 2147483647
		end
		local kinds = { "Shambler", "Runner", "Bloater", "Howler", "Spitter", "Binder", "Ripper", "Brute", "Leech" }
		local classes = { "Gunslinger", "Cleric", "Knight", "Arcanist", "Ranger", "Breaker" }
		local worst = 0
		local outside, crowded, thinks = 0, 0, 0
		local started = os.clock()
		for n = 1, 40 do
			local world = newWorld("Wave", T0 + n)
			world.Site = site(0, 0)
			local R = world.Site.Radius
			local people = {}
			for i = 1, math.floor(rand() * 2.99) do
				local a, r = rand() * math.pi * 2, rand() * R * 0.8
				local p = player(world, "P" .. i, math.cos(a) * r, math.sin(a) * r)
				table.insert(people, p.Position)
			end
			local bots = {}
			for i = 1, 3 do
				local a, r = rand() * math.pi * 2, rand() * R * 1.1
				table.insert(bots, bot(world, "B" .. i, i, classes[math.floor(rand() * 5.99) + 1], math.cos(a) * r, math.sin(a) * r, { Ready = rand() < 0.5, Health = 40 + rand() * 60 }))
			end
			for i = 1, math.floor(rand() * 14) do
				local a, r = rand() * math.pi * 2, 15 + rand() * 95
				enemy(world, "E" .. i, kinds[math.floor(rand() * 8.99) + 1], math.cos(a) * r, math.sin(a) * r)
			end
			if rand() < 0.5 then
				local a, r = rand() * math.pi * 2, rand() * R * 0.7
				table.insert(world.Hazards, { Kind = "Acid", Position = V(math.cos(a) * r, 0, math.sin(a) * r), Radius = 7.5, Ends = T0 + n + 5, Static = true })
			end
			local t0 = os.clock()
			local _, intents = think(world, bots)
			worst = math.max(worst, os.clock() - t0)
			thinks += 1
			local goals = table.clone(people)
			for _, b in bots do
				local intent = intents[b.Key]
				local goal = intent.Goal
				if goal and flatDist(goal, world.Site.Center) > R - 2 + 0.05 then
					outside += 1
					check(false, string.format("random waves %d: %s goal %s outside the light (mode %s)", n, b.Key, fmt(goal), tostring(intent.Mode)))
				end
				if intent.Mode ~= "ToRevive" and intent.Mode ~= "Revive" then
					local point = goal or b.Member.Position
					for _, other in goals do
						if flatDist(point, other) < 3.9 then
							crowded += 1
							check(false, string.format("random waves %d: %s goal %s within 4 studs of a teammate (mode %s)", n, b.Key, fmt(point), tostring(intent.Mode)))
							break
						end
					end
					table.insert(goals, point)
				end
			end
		end
		report.randomWaves = string.format("%d thinks, %d goals outside the light, %d crowded, worst think %.2f ms, %.2f ms each", thinks, outside, crowded, worst * 1000, (os.clock() - started) / thinks * 1000)
	end)
end
-- END OF PURE CHECKS

local BotBrain = require(Systems:WaitForChild("BotBrain")) :: any
do
	local started = os.clock()
	local ok, err = pcall(pureChecks, BotBrain, check, report)
	check(ok, "pure checks errored: " .. tostring(err))
	report.time_pure = string.format("%.2f s", os.clock() - started)
end

---------------------------------------------------------------------------------------------------
-- 2. BotService on a real server: real bots, infected, hazards, raycasts and paths

local function waitFor(predicate: () -> boolean, timeout: number): boolean
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		if predicate() then
			return true
		end
		task.wait(0.05)
	end
	return predicate()
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function step(name: string, fn: () -> ())
	local started = os.clock()
	local ok, err = pcall(fn)
	if not ok then
		check(false, name .. " errored: " .. tostring(err))
	end
	report["time_" .. name] = string.format("%.1f s", os.clock() - started)
end

-- Errors inside a bot's think are caught and warned about: collect them.
local botWarnings: { string } = {}
local logConnection = LogService.MessageOut:Connect(function(message, kind)
	if kind ~= Enum.MessageType.MessageOutput and kind ~= Enum.MessageType.MessageInfo and string.find(message, "Bot", 1, true) then
		table.insert(botWarnings, message)
	end
end)

-- Collision groups as Bootstrap sets them.
for _, group in { "Characters", "Infected", "Barriers", "Deployables" } do
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
end
for _, a in { "Characters", "Infected" } do
	for _, b in { "Characters", "Infected" } do
		PhysicsService:CollisionGroupSetCollidable(a, b, false)
	end
end
PhysicsService:CollisionGroupSetCollidable("Barriers", "Characters", false)
for _, group in { "Characters", "Infected", "Barriers", "Deployables" } do
	PhysicsService:CollisionGroupSetCollidable("Deployables", group, false)
end

local arena = Instance.new("Folder")
arena.Name = "BotTestArena"
arena.Parent = workspace

local function block(name: string, size: Vector3, position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Material = Enum.Material.Concrete
	part.Parent = arena
	return part
end

block("Baseplate", Vector3.new(900, 2, 900), Vector3.new(0, -1, 0))
-- Built now so the navigation mesh has it by the time the path check runs.
block("PathWall", Vector3.new(80, 14, 2), Vector3.new(0, 7, 222))

local Squad = require(Systems.Squad)
local PlayerStats = require(Systems.PlayerStats)
local HealthService = require(Systems.HealthService)
local Inventory = require(Systems.Inventory)
local ScripService = require(Systems.ScripService)
local WeaponService = require(Systems.WeaponService)
local AbilityService = require(Systems.AbilityService)
local InfectedService = require(Systems.InfectedService)
local AssetLoader = require(Systems.AssetLoader)
local GameState = require(Systems.GameState)
local BotNav = require(Systems.BotNav)
local BotService = require(Systems.BotService)
local I = InfectedService.Internal

-- Players can't join a cloud test server: dummies stand in for them (in the squad, seen as players).
local standIns: { Model } = {}
local function isStandIn(model: Model): boolean
	return table.find(standIns, model) ~= nil
end

local function liveStandIns(): { Model }
	local out = {}
	for _, model in standIns do
		if model.Parent and Squad.isAlive(model) then
			table.insert(out, model)
		end
	end
	return out
end

local squad = setmetatable({
	targets = function(): { Model }
		local out = Squad.targets()
		for _, model in liveStandIns() do
			table.insert(out, model)
		end
		return out
	end,
	standing = function(): { Model }
		local out = Squad.standing()
		for _, model in liveStandIns() do
			if not model:GetAttribute("Downed") then
				table.insert(out, model)
			end
		end
		return out
	end,
	players = function(): { Player }
		return {}
	end,
}, { __index = Squad })

local testSite: any = nil
local testArmed: any = nil
local supplyPosition: Vector3? = nil
local spawns = {}
for k = 1, 12 do
	local a = k / 12 * math.pi * 2
	table.insert(spawns, Vector3.new(math.cos(a) * 95, 0, math.sin(a) * 95))
end
local site = { Id = "Arena", Name = "Arena", Act = 1, Beacon = CFrame.new(0, 0, 0), Radius = 52, Spawns = spawns }

local ctx: any = {
	Map = {
		Folder = arena,
		Sites = { site },
		Routes = { { Vector3.new(0, 0, 300), Vector3.new(0, 0, 0) } },
		Evac = { LandingZone = Vector3.new(0, 0, -300), Radius = 18, Radio = CFrame.new(10, 0, -300) },
		RoamSpawns = {},
		Bounds = { Min = Vector3.new(-450, -20, -450), Max = Vector3.new(450, 200, 450) },
	},
	Squad = squad,
	Stats = PlayerStats,
	Health = HealthService,
	Inventory = Inventory,
	Weapons = WeaponService,
	Abilities = AbilityService,
	Infected = InfectedService,
	Scrip = ScripService,
	RunConfig = require(ReplicatedStorage.Shared.Config.Run),
	Beacons = {
		activeSite = function()
			return testSite
		end,
		armedSite = function()
			return testArmed
		end,
	},
	Supply = {
		position = function()
			return supplyPosition
		end,
		price = function()
			return 100
		end,
	},
	Run = {
		hasModifier = function()
			return false
		end,
		act = function()
			return 1
		end,
		threatActive = function()
			return false
		end,
	},
	Fx = function() end,
}

AssetLoader.init()
AssetLoader.waitForUploads(15)
Inventory.init(ctx)
HealthService.init(ctx)
WeaponService.init(ctx)
AbilityService.init(ctx)
ScripService.init(ctx)
InfectedService.init(ctx)
InfectedService.Paused = true -- the infected stand still (and don't claw the bots)
BotService.init(ctx)
BotService.Paused = true -- think only when the test says so
BotService.Internal.playerOf = function(model: Model): any
	return if isStandIn(model) then model else Players:GetPlayerFromCharacter(model)
end

local function rootOf(model: Model): BasePart
	return model:FindFirstChild("HumanoidRootPart") :: BasePart
end

-- A stand-in player: an R15 rig with health, standing at `feet`.
local function standIn(name: string, feet: Vector3): Model
	local model = Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	model.Name = name
	model:SetAttribute("InRun", true)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part.Name == "HumanoidRootPart"
			part.CollisionGroup = "Characters"
		end
	end
	model:PivotTo(CFrame.new(feet + Vector3.new(0, 3, 0)))
	model.Parent = workspace
	local owner = { Name = name }
	PlayerStats.setClass(owner, "Gunslinger")
	HealthService.setup(model, owner, false)
	table.insert(standIns, model)
	return model
end

local function place(model: Model, feet: Vector3, look: Vector3?)
	local root = rootOf(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local height = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local position = feet + Vector3.new(0, height, 0)
	model:PivotTo(CFrame.lookAt(position, position + (look or Vector3.new(0, 0, -1))))
end

local function spawnInfected(kind: string, feet: Vector3): Model
	local model = InfectedService.spawn(kind, feet)
	assert(model, "could not spawn " .. kind)
	return model
end

local function clearInfected()
	InfectedService.clearAll()
	local zones = workspace:FindFirstChild("InfectedZones")
	if zones then
		for _, child in zones:GetChildren() do
			child:Destroy()
		end
	end
	task.wait(0.1)
end

local function setPhase(phase: string)
	GameState.setPhase(phase)
end

-- Full magazines again (earlier steps fire, and a bot reloading holds its fire).
local function freshLoadout(model: Model)
	WeaponService.equipLoadout(model, model, model:GetAttribute("Class"), nil)
	local bot = BotService.Internal.botOf(model)
	if bot then
		bot.Trigger = nil
	end
end

-- Runs one think in a coroutine: it must finish without yielding.
local yields = 0
local function think(): boolean
	local co = coroutine.create(BotService.Internal.step)
	local ok, err = coroutine.resume(co, 0.15)
	if not ok then
		check(false, "think errored: " .. tostring(err))
	end
	if coroutine.status(co) ~= "dead" then
		yields += 1
		return false
	end
	return true
end

local function intentOf(model: Model): any
	local bot = BotService.Internal.botOf(model)
	return bot and bot.Intent
end

local bots: { Model } = {}
local player: Model

step("spawn", function()
	player = standIn("StandInPlayer", Vector3.new(-6, 0, 4))
	BotService.setDesired(3)
	-- Two spawn spots a stud apart: the bots must still not stack.
	BotService.spawnAll({ CFrame.new(0, 0, 0), CFrame.new(1, 0, 0) })
	for _, bot in BotService.Internal.bots() do
		table.insert(bots, bot.Model)
	end
	check(#bots == 3, "spawn: expected 3 bots, got " .. #bots)
	local closest = math.huge
	for i = 1, #bots do
		for j = i + 1, #bots do
			closest = math.min(closest, flatDist(rootOf(bots[i]).Position, rootOf(bots[j]).Position))
		end
	end
	report.spawnSpacing = math.floor(closest * 10) / 10
	check(closest >= 4, "spawn: bots spawned within 4 studs of each other: " .. closest)
	for _, model in bots do
		local loadout = WeaponService.botLoadout(model)
		check(loadout and loadout.Slots[1] and (loadout.MagSize[1] or loadout.MagSize[2] or loadout.Mana), "spawn: botLoadout should describe " .. model.Name)
		check(model.Parent and model.Parent.Name == "Bots", "spawn: bots live in workspace.Bots")
	end
	report.botClasses = string.format("%s %s %s", tostring(bots[1]:GetAttribute("Class")), tostring(bots[2]:GetAttribute("Class")), tostring(bots[3]:GetAttribute("Class")))
end)

step("defend", function()
	testSite = site
	setPhase("Wave")
	place(player, Vector3.new(-6, 0, 4))
	for i, model in bots do
		place(model, Vector3.new(i * 1.5, 0, 0))
	end
	for i = 1, 6 do
		spawnInfected("Shambler", Vector3.new(76 + i * 2, 0, (i - 3.5) * 5))
	end
	task.wait(0.2)
	check(think(), "defend: the think yielded")
	local world = BotService.Internal.world()
	check(world and #world.Enemies >= 6, "defend: the snapshot should see the 6 infected")
	check(world and world.Site and world.Site.Radius == 52, "defend: the snapshot should have the lit site")
	local points = { rootOf(player).Position }
	local detail = {}
	for _, model in bots do
		local intent = intentOf(model)
		local goal = intent and intent.Goal
		check(goal ~= nil, "defend: " .. model.Name .. " has no goal")
		if goal then
			local r = flatDist(goal, Vector3.zero)
			check(r >= 0.3 * 52 and r <= 52 - 2, string.format("defend: %s goal %.1f studs from the beacon", model.Name, r))
			check(goal.X > 5, "defend: " .. model.Name .. " should defend the east side, goal x " .. goal.X)
			table.insert(points, goal)
			table.insert(detail, string.format("%s (%.0f, %.0f) %s", model.Name, goal.X, goal.Z, tostring(intent.Mode)))
		end
	end
	local closest = math.huge
	for i = 1, #points do
		for j = i + 1, #points do
			closest = math.min(closest, flatDist(points[i], points[j]))
		end
	end
	check(closest >= 4, "defend: goals within 4 studs: " .. closest)
	report.defendReal = table.concat(detail, "; ")
	clearInfected()
end)

step("think cost", function()
	for i = 1, 30 do
		local a = i / 30 * math.pi * 2
		spawnInfected(if i % 5 == 0 then "Runner" else "Shambler", Vector3.new(math.cos(a) * (50 + (i % 4) * 12), 0, math.sin(a) * (50 + (i % 4) * 12)))
	end
	task.wait(0.2)
	local times = {}
	for _ = 1, 20 do
		local started = os.clock()
		think()
		table.insert(times, os.clock() - started)
		task.wait()
	end
	table.sort(times)
	local total = 0
	for _, value in times do
		total += value
	end
	report.thinkCost = string.format("3 bots, 30 infected: mean %.2f ms, median %.2f ms, worst %.2f ms", total / #times * 1000, times[10] * 1000, times[#times] * 1000)
	check(total / #times < 0.006, "think cost: a think for 3 bots and 30 infected should take under 6 ms on average")
	check(yields == 0, "think cost: thinks yielded " .. yields .. " times")
	clearInfected()
end)

step("sight", function()
	-- One bot far from the others, a lone Shambler behind a wall.
	local shooter = bots[1]
	freshLoadout(shooter)
	place(shooter, Vector3.new(0, 0, 150), Vector3.new(0, 0, 1))
	place(bots[2], Vector3.new(-300, 0, -300))
	place(bots[3], Vector3.new(-310, 0, -300))
	place(player, Vector3.new(-320, 0, -300))
	local wall = block("SightWall", Vector3.new(30, 14, 2), Vector3.new(0, 7, 165))
	local hidden = spawnInfected("Shambler", Vector3.new(0, 0, 180))
	task.wait(0.2)
	think()
	local intent = intentOf(shooter)
	check(intent and intent.Target == nil, "sight: a Shambler behind a wall shouldn't be a target")
	wall:Destroy()
	-- In the open to the side: it is shot.
	place(hidden, Vector3.new(40, 0, 150))
	local _, max = InfectedService.healthOf(hidden)
	task.wait(0.1)
	local targeted = false
	for _ = 1, 8 do
		think()
		intent = intentOf(shooter)
		targeted = targeted or (intent ~= nil and intent.Target ~= nil and intent.Target.Key == hidden)
		task.wait(0.15)
	end
	check(targeted, "sight: the Shambler in the open should be the target")
	local health = InfectedService.healthOf(hidden)
	report.sightDamage = string.format("%.0f of %.0f", max - health, max)
	check(health < max or not hidden.Parent, "sight: the bot's shots should have hit the Shambler")
	clearInfected()
end)

step("line of fire", function()
	local shooter = bots[1]
	freshLoadout(shooter)
	place(shooter, Vector3.new(0, 0, 150), Vector3.new(1, 0, 0))
	place(player, Vector3.new(20, 0, 150))
	local target = spawnInfected("Shambler", Vector3.new(40, 0, 150))
	task.wait(0.2)
	local _, max = InfectedService.healthOf(target)
	local blocked = false
	for _ = 1, 6 do
		think()
		local intent = intentOf(shooter)
		blocked = blocked or (intent ~= nil and intent.Blocked == true)
		task.wait(0.15)
	end
	local health = InfectedService.healthOf(target)
	check(blocked, "line of fire: the teammate in the way should block the shot")
	check(health >= max, "line of fire: no rounds through the teammate (took " .. (max - health) .. ")")
	place(player, Vector3.new(-320, 0, -300))
	clearInfected()
end)

step("acid", function()
	local bot = bots[1]
	place(bot, Vector3.new(10, 0, 0))
	place(bots[2], Vector3.new(-20, 0, 10))
	place(bots[3], Vector3.new(-20, 0, -10))
	place(player, Vector3.new(-30, 0, 0))
	local bloater = spawnInfected("Bloater", Vector3.new(11, 0, 1))
	task.wait(0.1)
	InfectedService.damage(bloater, 1e6, { Zone = "Torso", Kind = "Bullet" })
	local pool: BasePart? = nil
	waitFor(function()
		local zones = workspace:FindFirstChild("InfectedZones")
		for _, marker in if zones then zones:GetChildren() else {} do
			if marker:GetAttribute("Zone") == "Acid" then
				pool = marker :: BasePart
				return true
			end
		end
		return false
	end, 2)
	check(pool ~= nil, "acid: the Bloater should leave an acid pool")
	if pool then
		place(bot, Vector3.new(pool.Position.X, 0, pool.Position.Z))
		think()
		local intent = intentOf(bot)
		local radius = pool:GetAttribute("Radius") or 7.5
		check(intent and intent.Mode == "Evade", "acid: a bot in acid should evade, mode " .. tostring(intent and intent.Mode))
		check(intent and intent.Goal and flatDist(intent.Goal, pool.Position) >= radius + 0.5, "acid: the goal should be out of the pool")
		check(intent and intent.Goal and flatDist(intent.Goal, Vector3.zero) <= 50, "acid: and still in the light")
	end
	clearInfected()
end)

step("slam", function()
	local bot = bots[1]
	place(bot, Vector3.new(10, 0, 0))
	local brute = spawnInfected("Brute", Vector3.new(16, 0, 0))
	task.wait(0.1)
	I.startSpecial(brute, "Slam", bot)
	check(brute:GetAttribute("Telegraph") == "Slam", "slam: the Brute should be winding up")
	think()
	local intent = intentOf(bot)
	local radius = brute:GetAttribute("TelegraphRadius") or 14
	local feet = rootOf(brute).Position
	check(intent and intent.Goal and flatDist(intent.Goal, feet) >= radius, string.format("slam: the goal should leave the %d stud slam radius", radius))
	clearInfected()
end)

step("paths", function()
	testSite = nil
	testArmed = { Id = "Arena", Beacon = CFrame.new(0, 0, -600), Radius = 50, Spawns = {} }
	setPhase("Travel")
	-- The player stands on the far side of a long wall, looking north (away from the wall).
	place(player, Vector3.new(0, 0, 238), Vector3.new(0, 0, -1))
	for i, model in bots do
		place(model, Vector3.new((i - 2) * 6, 0, 205))
	end
	task.wait(0.1)
	local bot = BotService.Internal.botOf(bots[1])
	bot.Nav.Path = nil -- whatever an earlier step left (and a computation still in flight)
	bot.Nav.PathGoal = nil
	bot.Nav.Token += 1
	bot.Nav.Pending = false
	bot.Nav.FailedUntil = 0
	local before = BotNav.Stats.Requested
	check(think(), "paths: the think yielded")
	check(BotNav.Stats.Requested > before, "paths: a bot behind a wall should ask for a path")
	check(bot.Nav.Path == nil or bot.Nav.Pending, "paths: the path is computed in the background, not in the think")
	local found = waitFor(function()
		return bot.Nav.Path ~= nil
	end, 4)
	check(found, "paths: the path should arrive within 4 s")
	if bot.Nav.Path then
		local around = false
		for _, waypoint in bot.Nav.Path do
			if math.abs(waypoint.Position.X) > 38 then
				around = true
			end
		end
		check(around, "paths: the path should go round the end of the wall")
		report.pathWaypoints = #bot.Nav.Path
	end
	-- Formation goals behind the player (south of them: they face north), spaced.
	local points = { rootOf(player).Position }
	for _, model in bots do
		local intent = intentOf(model)
		check(intent and intent.Mode == "Follow", "paths: " .. model.Name .. " should follow the player")
		if intent and intent.Goal then
			check(intent.Goal.Z > 238 + 2, "paths: " .. model.Name .. " slot should be behind the player")
			table.insert(points, intent.Goal)
		end
	end
	local closest = math.huge
	for i = 1, #points do
		for j = i + 1, #points do
			closest = math.min(closest, flatDist(points[i], points[j]))
		end
	end
	check(closest >= 4, "paths: formation goals within 4 studs: " .. closest)
	report.pathStats = string.format("requested %d, computed %d, failed %d", BotNav.Stats.Requested, BotNav.Stats.Computed, BotNav.Stats.Failed)
	testArmed = nil
end)

step("revive", function()
	testSite = site
	setPhase("Wave")
	local reviver = bots[1]
	place(player, Vector3.new(5, 0, 0))
	place(reviver, Vector3.new(7.5, 0, 0))
	place(bots[2], Vector3.new(-25, 0, 0))
	place(bots[3], Vector3.new(-25, 0, 10))
	local state = HealthService.state(player) :: any
	state.InvulnerableUntil = 0
	HealthService.damage(player, 500, { Kind = "Slam", Limb = "Torso" })
	check(player:GetAttribute("Downed") == true, "revive: the stand-in should be downed")
	think()
	local intent = intentOf(reviver)
	check(intent and intent.Revive and intent.Revive.Key == player, "revive: the adjacent bot should revive, mode " .. tostring(intent and intent.Mode))
	local s = HealthService.state(player) :: any
	check(s and s.BotReviver and s.BotReviver.Model == reviver, "revive: HealthService should have the bot as the reviver")
	local revived = waitFor(function()
		return player:GetAttribute("Downed") ~= true
	end, 7)
	check(revived, "revive: the stand-in should be back up")
	report.reviverClass = reviver:GetAttribute("Class")
end)

step("meds", function()
	local patient = bots[2]
	place(patient, Vector3.new(-25, 0, 0))
	local state = HealthService.state(patient) :: any
	state.InvulnerableUntil = 0
	HealthService.damage(patient, 55, { Kind = "Claw", Limb = "Torso", Bleed = 1 })
	think()
	local intent = intentOf(patient)
	check(intent and (intent.UseItem == "Bandage" or intent.UseItem == "TraumaPad"), "meds: a bleeding bot with nothing near should use a bandage or trauma pad")
	check(patient:GetAttribute("Using") ~= nil, "meds: the item should be in use")
end)

step("loop", function()
	-- Thinking on its own (Heartbeat) for a second: it runs, and nothing it does warns.
	local before = BotService.Internal.stats().Steps
	BotService.Paused = false
	task.wait(1.2)
	BotService.Paused = true
	local steps = BotService.Internal.stats().Steps - before
	report.loopSteps = steps
	check(steps >= 5, "loop: the Heartbeat loop should think about 7 times a second, got " .. steps .. " in 1.2 s")
end)

step("wave", function()
	-- A real wave against the bots alone, their loop thinking on its own: they hold the light and kill.
	clearInfected()
	testSite = site
	testArmed = nil
	setPhase("Wave")
	place(player, Vector3.new(-3, 0, -3))
	for i, model in bots do
		freshLoadout(model)
		place(model, Vector3.new(i * 2, 0, 2))
	end
	InfectedService.setSite(site)
	local killed = 0
	local connection = InfectedService.Killed.Event:Connect(function()
		killed += 1
	end)
	InfectedService.startWave({ Quota = 8, AliveCap = 6, Pool = { Shambler = 3, Runner = 1 }, HealthScale = 1, DamageScale = 1, Act = 2, Threats = {} })
	BotService.Paused = false
	local outside = 0
	local started = os.clock()
	while os.clock() - started < 25 and killed < 8 do
		task.wait(0.5)
		for _, model in bots do
			local intent = intentOf(model)
			if intent and intent.Goal and flatDist(intent.Goal, Vector3.zero) > 52 - 2 + 0.05 then
				outside += 1
			end
		end
	end
	BotService.Paused = true
	InfectedService.stopWave()
	connection:Disconnect()
	report.wave = string.format("%d infected killed in %.1f s by the bots alone, %d goals outside the light", killed, os.clock() - started, outside)
	check(killed >= 4, "wave: the bots should have killed at least 4 of the wave's infected, killed " .. killed)
	check(outside == 0, "wave: a bot's goal left the light")
	clearInfected()
end)

-- Clean up
logConnection:Disconnect()
report.botWarnings = #botWarnings
for i = 1, math.min(5, #botWarnings) do
	check(false, "warning: " .. botWarnings[i])
end
BotService.despawnAll()
for _, model in standIns do
	model:Destroy()
end
clearInfected()
arena:Destroy()

report.passed = #failures == 0
report.failures = failures
return report
