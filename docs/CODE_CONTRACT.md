# Code contract for the grounded rebuild

How the match code is split so several people can build it at once. The design is `docs/DESIGN.md`;
assets are in `docs/ASSETS.md`, audio in `docs/AUDIO.md`. The server is authoritative. Everything a
client needs to draw is in attributes or sent through the remotes below.

## Folders and owners

| Path | What | Owner |
| --- | --- | --- |
| `src/match/server/Maps/` | `Kit.luau` (building blocks) and one module per campaign map: `LowTide.luau`, `ColdIron.luau`, `GreenSilence.luau`. Replaces `Stages/`. | maps |
| `src/match/server/Systems/MapBuilder.luau`, `StageLighting.luau` | Builds the chosen campaign's map; dusk-to-night lighting and weather. | maps |
| `src/lobby/server/Systems/LobbyMap.luau` | The lobby (a safehouse at night). | maps |
| `src/shared/Config/Enemies.luau` | The infected roster and stats. | enemies |
| `src/match/server/Systems/InfectedService.luau`, `BossService.luau` | Spawning, AI, special attacks, bosses. | enemies |
| `src/match/client/Controllers/InfectedFx.luau` | Telegraphs and effects of the infected and bosses on clients. | enemies |
| `src/shared/Story/` | `LowTide.luau`, `ColdIron.luau`, `GreenSilence.luau`, `Codex.luau`. | story |
| everything else under `src/` | Config, remotes, run director, players, health, weapons, perks, supply, beacons, story playback, data, UI, view model. | core |
| `tests/` | Each owner adds their own `check_*.luau`. | each |

Nobody edits a file they don't own; ask the core owner for a new remote, attribute or API instead.

## Campaigns, sites and ids

| Campaign id | Title | Map | Weather | Sites (id: name), act I to VI | Evac |
| --- | --- | --- | --- | --- | --- |
| `LowTide` | Low Tide | Harrowmouth docks (from the Dockyard stage) | Rain | `Customs`: Customs House · `Cannery`: Cannery · `Market`: Fish Market · `Cranes`: Crane Yard · `Sluice`: Sea Wall Sluice · `Ferry`: Ferry Slip | Boat at the end of the pier |
| `ColdIron` | Cold Iron | Stellhorn Pass (from the Relay Station stage) | Snow | `Depot`: Plough Depot · `Chapel`: Hillside Chapel · `Bridge`: Gorge Bridge · `Mast`: Signal Mast · `Sanatorium`: The Sanatorium · `Gallery`: Avalanche Gallery | Chopper on the ridge |
| `GreenSilence` | Green Silence | Tamarind Ridge (from the Outpost stage, re-themed from sci-fi to a jungle mining concession) | Spores | `Landing`: River Landing · `Village`: Stilt Village · `Crash`: Crash Site · `Gatehouse`: Security Gatehouse · `Camp`: Research Camp · `Mine`: Mine Mouth | Chopper at the helipad |

Bosses: `Matriarch` (LowTide), `Warden` (ColdIron), `Dragon` (GreenSilence; Cindermaw, built from rigid parts by DragonBoss/DragonRig, not an R15 rig).
Journal note ids: `<Campaign short>01` .. `10`: `LT01`.., `CI01`.., `GS01`...

## Map module shape (maps → core)

Each map module returns `{ Id, DisplayName, Description, Lighting = { Start, End }, build: () -> Map }`.

```lua
export type Site = {
	Id: string, -- e.g. "Customs"
	Name: string, -- e.g. "Customs House"
	Act: number, -- 1..6
	Beacon: CFrame, -- the beacon's foot (bottom centre), on the ground
	Radius: number, -- the light circle, 45-65 studs; the circle must be mostly walkable open ground
	Spawns: { Vector3 }, -- 10-16 infected spawn points on walkable ground, 70-130 studs from the beacon,
	                      -- out of sight of the circle where possible, all with a walkable path to it
	Pustules: { Vector3 }?, -- act VI only: 6 spots inside the circle where boss shroud nodes grow
}
export type Map = {
	Folder: Folder,
	CampaignId: string,
	DisplayName: string,
	PlayerSpawns: { CFrame }, -- 4+ spots at the insertion point, facing towards site 1
	Sites: { Site }, -- exactly 6, in act order
	SupplySites: { CFrame }, -- 4 open, reachable spots for the supply cache (foot of the crate)
	Evac: {
		Radio: CFrame, -- where the RadioSet stands, near the landing zone
		LandingZone: Vector3, -- centre, on the ground
		Radius: number, -- 14-24
		Vehicle: "Chopper" | "Boat",
		Approach: { CFrame }, -- the vehicle's path in, last point = where it waits (a boat floats at the pier)
	},
	Notes: { { Id: string, CFrame: CFrame } }, -- the 10 journal note spots, each lying on a surface
	RoamSpawns: { Vector3 }, -- 20+ spawn points spread over the map, for infected roaming between acts
	Bounds: { Min: Vector3, Max: Vector3 },
	Water: { Part: BasePart, LowY: number, HighY: number }?, -- LowTide: the flood plane the rising tide lifts
	Lighting: { Start: any, End: any }, -- StageLighting presets
}
```

Lamps that the Act III power failure turns off carry the CollectionService tag `SiteLamp` and the
attribute `Site` = the site id (lights are children of tagged parts). Navigation must work with
PathfindingService for an agent 2.5 studs wide and 5 tall that can jump 4 studs: no gaps narrower than
4 studs on routes, no invisible walls inside the play area, steps no higher than 2 studs.

## Infected API (enemies → core, core → enemies)

`InfectedService` (server):

```lua
InfectedService.init(ctx)
InfectedService.setSite(site: Site?) -- where waves spawn (nil between acts: roam spawns are used)
InfectedService.startWave(spec: {
	Quota: number, -- kills that end the wave
	AliveCap: number,
	Pool: { [string]: number }, -- enemy type → weight
	HealthScale: number, DamageScale: number,
	Act: number,
	Threats: { [string]: boolean }, -- "Bleeding", "Shrouded", "Rot" are active
})
InfectedService.waveState(): (number, number, number) -- killed, quota, alive
InfectedService.stopWave() -- stop spawning; the alive ones keep fighting
InfectedService.clearAll() -- remove every infected (results, supply round start)
InfectedService.setTrickle(perMinute: number) -- light roaming spawns from map.RoamSpawns between acts
InfectedService.spawn(kind: string, position: Vector3): Model?
InfectedService.spawnStalker(near: Vector3) / InfectedService.removeStalker()
InfectedService.damage(model: Model, amount: number, info: {
	Attacker: Player?, -- nil for bots and the environment
	Zone: "Head" | "Torso" | "Limb",
	Kind: "Bullet" | "Melee" | "Explosion" | "Fire",
	Stagger: number?, -- seconds
	Position: Vector3?,
}): boolean -- true if it died
InfectedService.stun(model: Model, seconds: number) -- flashbang, shove, parry
InfectedService.mark(model: Model, seconds: number) -- the Scout's flare: outlined, +25 % damage taken
InfectedService.isInfected(inst: Instance): Model? -- the infected model an instance belongs to
InfectedService.Killed: BindableEvent -- (model, kind, killer: Player?, assisters: { Player })
```

Infected models live in `workspace.Infected`, are R15 rigs with a Humanoid and carry attributes
`Infected = true`, `Kind`, `Act`; specials add state attributes the client effects read (for example
`Telegraph` = "Slam" / "Lunge" / "Scream" / "Grab" with `TelegraphEnds` (server time), `Tether` = the
tethered character's name, `Linked` = true, `Marked` until a server time, `Shroud` = true on a
shrouded boss). Corpses are removed within a few seconds and never block shots.

`BossService.start(campaignId, site, callbacks: { OnDefeated: () -> () })`, `BossService.stop()`.
The boss is a big R15 rig in `workspace.Infected` with `Boss = true`; shroud phases at 80/60/40/20 %
make it ignore damage until its three pustules (`workspace.Infected`, attribute `Pustule = true`,
damaged through `InfectedService.damage`) are destroyed.

What the infected may call in the core:

```lua
ctx.Health.damage(character: Model, amount: number, info: {
	Limb: "Head" | "Torso" | "LeftArm" | "RightArm" | "LeftLeg" | "RightLeg" | nil, -- nil: picked by Kind
	Kind: "Claw" | "Bite" | "Lunge" | "Slam" | "Scream" | "Acid" | "Gas" | "Fling" | "Spit" | "Boss",
	Source: Model?, -- the attacker
	Bleed: number?, -- bleeding stacks to add
	Concuss: number?, -- seconds of no jump / no reload
	Knockback: Vector3?,
	Unblockable: boolean?, -- can't be parried or blocked
}): string -- "Hit", "Blocked", "Parried" (then stun the attacker), "Ignored" (downed/dead/invulnerable)
ctx.Health.isDowned(character: Model): boolean
ctx.Health.setRooted(character: Model, until: number?) -- Binder tether, boss traps (server time; nil frees)
ctx.Health.addGas(character: Model, amount: number) -- Spitter gas; the gas mask absorbs it
ctx.Squad.targets(): { Model } -- living characters of players and bots, downed ones included
ctx.Squad.isDowned(model: Model): boolean
```

## Story data (story → core)

`src/shared/Story/<CampaignId>.luau` returns:

```lua
return {
	Id = "LowTide", Title = "Low Tide", Region = "Harrowmouth",
	Blurb = "...", -- 2-3 sentences for the lobby card
	Goal = "...", -- the run in one line (where to go, what ends it), for the briefing and the status screen
	Contact = { Name = "...", Callsign = "...", Role = "..." },
	Boss = { Id = "Matriarch", Name = "...", Description = "..." },
	Acts = { -- 6, in order; Site = the site id from the table above
		{ Site = "Customs", Title = "...", Objective = "one line shown on the HUD" }, ...
	},
	-- Radio lines: { Speaker = callsign or "SQUAD" or a name, Text = "..." }; each event is a list
	-- played in order (about 3 s per line plus 0.06 s per character).
	Radio = {
		Intro = { ... }, ActStart = { [1] = { ... }, ..., [6] = { ... } },
		ActClear = { [1] = { ... }, ..., [5] = { ... } },
		DarkRising = { ... }, Stalker = { ... }, Supply = { ... }, PowerFail = { ... },
		Weather = { ... }, BossIntro = { ... }, BossShroud = { ... }, BossDefeated = { ... },
		EvacCalled = { ... }, EvacArrived = { ... }, FirstDowned = { ... }, Wipe = { ... },
	},
	Notes = { -- exactly 10, ids LT01..LT10; Act = the act after which the note can appear
		{ Id = "LT01", Act = 1, Site = "Customs", Title = "...", Author = "...", Text = "..." }, ...
	},
	Epilogue = { Victory = "...", Defeat = "..." },
}
```

`src/shared/Story/Codex.luau` returns `{ [kind] = { Name, Threat, Description, Note = { Author, Text } } }`
for every infected kind and boss (threat: Low, Moderate, High, Severe, Extreme, Catastrophic).

## Remotes (`src/shared/Remotes.luau`)

Reliable C→S: `Ready`, `SelectClass` (a hero id), `Equip` (slot), `Reload`, `FireMode`, `Fire` (shot batch),
`Hit` (hit reports), `Melee` (kind), `Block` (on/off), `Draw` (on/off), `Ability` (slot, aim), `UseItem` (item), `Throw`,
`Stance` (sprint/crouch state), `Draft` (choice index | "Burn" | "Reroll"), `Buy` (item id),
`SkipSupply`, `ReadNote` (note id), `Settings` (table), `Retry`, `SquadAction`.
Reliable S→C: `Notify`, `Radio` (lines), `Banner`, `DraftOffer`, `Results`, `NoteText`, `CodexUnlock`,
`Damaged` (amount, direction, limb), `Hitmarker` ({ Kill, Headshot, Damage, Position, Kind: Ranged, Spell,
Melee or Heavy, Target }), `Flinch`, `Knockback`.
Unreliable S→C: `InfectedFx` (kind, data), `ShotFx` (other players' and bots' shots). `Fx` (kind, data) is
reliable: it carries one-off events and on/off pairs (alarm, whiteout) that must not be dropped.
`PlayAnim` (both ways) stays for animation relaying.

## Heroes and weapon kinds (core)

Heroes (`Config.Classes`, docs/DESIGN.md "Heroes"): `Order = { "Breaker", "Ranger", "Knight", "Arcanist", "Cleric",
"Gunslinger" }`, each with Primary, AltPrimary (level 3), Signature (act III), Sidearm and Melee (both optional),
Abilities Q/F, Innate, SignaturePerk, StartItems, `Kit = "Kit_<Hero>"`, Portrait. `Classes.Legacy` maps the old
class ids to heroes; `Classes.get(id)` and `Classes.resolve(id)` accept both, so store `Classes.resolve(id)` (or
`hero.Id`). DataService migrates profiles saved under the old ids (version 3) and also writes the XP under the old
ids for servers still running the old code. `Weapons.downedSlot(slots)` is the slot a downed member fights from (the
sidearm, or a primary gun: the Cleric's crossbow, the Gunslinger's pistols).

Weapon kinds (`Config.Weapons`):

| Kind | What | Fields beyond the shared ones |
| --- | --- | --- |
| `Gun` | Magazine and reserve: the flintlock (`Type` "Pistol"), the twin flintlocks ("Twin": `OffHand` is the second pistol; shots alternate right/left by the rounds left, reloads by the pair), the hand crossbow ("Crossbow": `HealAllies`), the old guns | `Reload.Style` "Powder", "Pair", "Crossbow" (no round stays chambered), `AutoReload` (reloads itself after the shot), `Projectile` |
| `Melee` | Light (LMB), heavy (RMB), block (V) | `Light/Heavy.Targets` (most hit by one swing; a heavy with `Cleave` or the HeavyCleave stat hits everything in its arc), `Heavy.Knockback`, `Shield` { Resist, Arc, Parry } with `OffHand` the shield model |
| `Bow` | Hold to draw, release to loose | `Quiver` (arrows; kept in Mag, no reserve or reloads), `Draw` { Time, Min, MinDamage, MinSpeed, Overhold, Nock }, `Hand = "LeftHand"`, `Arrow` (model), `Drop`, `Pierce` |
| `Staff` | Bolts from a mana pool | `Mana` { Max, Cost, Regen, IdleRegen, Delay }, `Charge` { Time, Cost, Damage, Radius, Blast, Speed, Stagger } |

`Projectile` ("Arrow", "Bolt", "Arcane", "Ball") is what everyone's effects draw in flight. Models are
`Hero_BusterSword`, `Hero_Longbow` (+ `Hero_Arrow`), `Hero_RuneStaff`, `Hero_ArmingSword`, `Hero_KiteShield`,
`Hero_Mace`, `Hero_HandCrossbow`, `Hero_Flintlock`, `Hero_HuntingKnife`; AssetLoader builds part stand-ins with the
same markers and moving parts (`String`, `Bolt`, `Hammer` get Motor6Ds) until they are uploaded, and
`AssetLoader.mountWeaponSet(character, weapon)` puts a weapon's model in its hand and its `OffHand` in the left.

Remotes and attributes:

- `Draw` (C→S, on: boolean): a bow's draw or a staff's charge starts (true) or is let down (false). The server times
  it: a `Fire` shot of a bow carries `Draw` (the client's 0-1) and counts as min(claim, server time + 0.08 s /
  draw time); one arrow per draw, the next draw no sooner than the nock. A staff shot with `Heavy = true` is the
  charged bolt (needs Charge.Time of charging and its mana; the server flies it and bursts it).
- `ShotFx` gains a sixth argument `{ Speed, Hand, Heavy }` (an arrow's speed after its draw; "Left" for the left
  pistol of a pair; a charged bolt).
- Player attributes `Mana`, `ManaMax` (with a staff; refreshed while refilling). Character attributes `Drawing`
  (a bow drawn), `Blocking`, `Buff_<SkillId>` (server time a self buff ends). Infected attributes `Snared`,
  `Chilled` (server time).
- `Fx` kinds: `Dash` (to the charging player: Direction, Distance, Time; MovementController carries them),
  `Earthsplitter`, `ShieldCharge`, `Volley`, `FrostNova`, `Snare`, `Banner`, `SelfBuff`, `ArcaneBurst`, `Fireball`
  (the cast), `ShieldBlock` (a blow taken on a shield), `BowDraw` (Character; the drawer hears their own at once);
  `Station` takes an optional Color and `Sanctuary` (the sanctuary's gold and sound). `HealBurst` is Mending light
  or a healing bolt.
- `WeaponService.defense(character, source, kind)` returns "Parry", "Block" with the share let through (a shield's)
  or nil; HealthService asks it for every blockable hit.

Ability kinds (`AbilityService`): Throw, SelfBuff (Params.Buff stats for Duration × BuffTime; Taunt radius),
ThrowHeal, Deploy (RallyBanner, SanctuaryWard, TraumaStation, AmmoCrate, SandbagWall), Mine (Prop; Params.Root makes
it a snare), ThrowMark, Cone (Params.Width makes it a line), Aura, and new: **Dash** (Distance, Time, Width, Damage,
Knockback, Stun), **Barrage** (Radius, Duration, Dps, Range, Delay), **Nova** (Radius, Damage, Slow, SlowTime, Stun),
**Bolt** (Speed, Gravity, Damage, Radius, BurnTime, BurnDps, BurnRadius). New stats: DrawSpeed, DrawSteady,
ManaRegen, ManaMax, HeavyCleave, ShieldResist, Unstoppable, AbilityRange, DeployTime, BuffTime, TrapDamage,
RootTime, BurnDamage, SlowTime (Config.Perks lists the additive ones).

Asked of the enemies owner: Unbreakable turns the Hollow near the Breaker on him through `InfectedService.taunt(model,
target, seconds)` when that exists; until then AbilityService points the entry's target at him through
`InfectedService.Internal.entryOf` and holds off its retarget.

Animations: the hero clips (Greatsword_*, Bow_*, Staff_*, SwordShield_Hold, Sword_Swing1/2, Shield_Block,
Shield_Bash, Crossbow_*, Flintlock_*, Spell_Throw, Banner_Plant, Earth_Slam) play an existing clip until they are
uploaded or exported (`src/shared/AnimFallbacks.luau`; `AnimLibrary.resolve`, also used by `getClip`).
