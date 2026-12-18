-- Players in the match: choosing a class, spawning with its loadout, respawning at the next act,
-- leaving. Characters don't load on their own (Players.CharacterAutoLoads = false).
--
-- Player attributes: Class, InRun, Alive, RespawnAt (server time or nil), Kills.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local Talents = require(Shared.Config.Talents)
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local AssetLoader = require(script.Parent.AssetLoader)
local Flashlight = require(script.Parent.Flashlight)
local PlayerStats = require(script.Parent.PlayerStats)

local PlayerService = {}

local ctx: any
local chosen: { [Player]: string } = {}
local spawning: { [Player]: boolean } = {}
local kills: { [Player]: number } = {}
PlayerService.Spawned = Instance.new("BindableEvent") -- (player, character)

function PlayerService.classOf(player: Player): string
	return chosen[player] or Classes.resolve(player:GetAttribute("Class")) or Classes.Order[1]
end

-- Picks a hero (an old class id picks the hero that replaced it).
function PlayerService.setClass(player: Player, classId: string)
	local hero = Classes.resolve(classId)
	if hero then
		chosen[player] = hero
		player:SetAttribute("Class", hero)
	end
end

function PlayerService.kills(player: Player): number
	return kills[player] or 0
end

function PlayerService.resetKills()
	kills = {}
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Kills", 0)
	end
end

-- The primary this player chose for the class (an unlocked alternative) or the class default.
local function primaryFor(player: Player, classId: string): string?
	local class = Classes.get(classId)
	if not class or not ctx.Data then
		return nil
	end
	local choice = ctx.Data.chosenPrimary(player, classId)
	if choice == class.AltPrimary and ctx.Data.classLevel(player, classId) >= 3 and Weapons.get(choice) then
		return choice
	end
	return nil
end

local function setCollision(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Characters"
		end
	end
	character.DescendantAdded:Connect(function(part)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Characters"
		end
	end)
end

-- The hero's tree (Config.Talents): its stats and card effects on every spawn, its draft bonuses, and at
-- the start of a run (`fresh`) its embers and free cards. Waits a little for the profile, which loads a
-- moment after the player joins.
local function applyTree(player: Player, classId: string, fresh: boolean)
	if not ctx.Data then
		return
	end
	local deadline = os.clock() + 8
	while not player:GetAttribute("ProfileLoaded") and player.Parent and os.clock() < deadline do
		task.wait(0.2)
	end
	local hero = Classes.resolve(classId) or classId
	local effects = Talents.effects(hero, ctx.Data.talents(player, hero))
	PlayerStats.setTalents(player, effects.Stats, effects.Hooks)
	ctx.Perks.setTreeDraft(player, effects.Run.DraftChoices or 0, effects.Run.FreeRerolls or 0)
	if fresh then
		if (effects.Run.StartEmbers or 0) > 0 then
			ctx.Scrip.add(player, effects.Run.StartEmbers, "Hero tree")
		end
		for _ = 1, effects.Run.StartCard or 0 do
			ctx.Perks.grantRandom(player)
		end
	end
end

-- Every hero moves with Roblox's standard animations, whatever animation pack the avatar wears: the weapon
-- holds and attacks are made over them (a levitating or stylised walk under a greatsword looks broken).
local STANDARD_ANIMATIONS = {
	"IdleAnimation",
	"WalkAnimation",
	"RunAnimation",
	"JumpAnimation",
	"FallAnimation",
	"ClimbAnimation",
	"SwimAnimation",
	"MoodAnimation",
}

local function useStandardAnimations(humanoid: Humanoid)
	local ok, description = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not ok or not description then
		return
	end
	local changed = false
	for _, property in STANDARD_ANIMATIONS do
		local okRead, value = pcall(function()
			return (description :: any)[property]
		end)
		if okRead and typeof(value) == "number" and value ~= 0 then
			(description :: any)[property] = 0
			changed = true
		end
	end
	if changed then
		local okApply, err = pcall(function()
			humanoid:ApplyDescriptionAsync(description)
		end)
		if not okApply then
			warn("[PlayerService] standard animations: " .. tostring(err))
		end
	end
end

-- Spawns (or respawns) a player at `cframe` with their class. `fresh`: the start of a run (full kit).
function PlayerService.spawn(player: Player, cframe: CFrame, fresh: boolean, weakened: boolean?)
	if spawning[player] or not player.Parent then
		return
	end
	spawning[player] = true
	local classId = PlayerService.classOf(player)
	local class = Classes.get(classId) :: any
	local ok, err = pcall(function()
		player:LoadCharacterAsync()
	end)
	spawning[player] = nil
	if not ok then
		warn("[PlayerService] could not spawn " .. player.Name .. ": " .. tostring(err))
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not humanoid or not root then
		return
	end
	character:PivotTo(cframe + Vector3.new(0, 3, 0))
	useStandardAnimations(humanoid)
	if not character.Parent then
		return
	end
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 38
	humanoid.WalkSpeed = 14
	setCollision(character)
	player:SetAttribute("InRun", true)
	player:SetAttribute("Alive", true)
	player:SetAttribute("RespawnAt", nil)
	character:SetAttribute("InRun", true)
	character:SetAttribute("Class", classId)
	PlayerStats.setClass(player, classId)
	if ctx.Data then
		local level = ctx.Data.classLevel(player, classId)
		ctx.Perks.setCapacityBonus(player, if level >= 6 then 2 else 0)
	end
	task.spawn(applyTree, player, classId, fresh)
	AssetLoader.mountKit(character, class.Kit)
	Flashlight.attach(character)
	ctx.Health.setup(character, player, weakened)
	local primary = primaryFor(player, classId)
	if ctx.Run.act() >= 3 then
		primary = class.Signature
	end
	ctx.Weapons.equipLoadout(player, character, classId, primary)
	if fresh then
		ctx.Inventory.clear(player)
	end
	for item, count in class.StartItems do
		if ctx.Inventory.count(player, item) < count then
			ctx.Inventory.add(player, item, count - ctx.Inventory.count(player, item))
		end
	end
	ctx.Abilities.resetCooldowns(player)
	humanoid.Died:Connect(function()
		player:SetAttribute("Alive", false)
		character:SetAttribute("Dead", true)
	end)
	ctx.Perks.refresh(player)
	PlayerService.Spawned:Fire(player, character)
end

-- Removes a player's character (dead body cleanup or the end of a run).
function PlayerService.despawn(player: Player)
	local character = player.Character
	if character then
		character:Destroy()
	end
	player.Character = nil
	player:SetAttribute("Alive", false)
end

function PlayerService.init(context: any)
	ctx = context
	Players.CharacterAutoLoads = false
	Remotes.get("SelectClass").OnServerEvent:Connect(function(player, classId)
		if typeof(classId) ~= "string" or not Classes.get(classId) then
			return
		end
		-- Switching takes effect at the next spawn; mid-run only while dead or not yet spawned.
		local character = player.Character
		local alive = character and ctx.Health.isAlive(character)
		if alive and ctx.Run.inProgress() then
			Remotes.get("Notify"):FireClient(player, "You can switch hero when you next spawn", Color3.fromRGB(230, 210, 150), 2)
		end
		PlayerService.setClass(player, classId)
	end)
	Remotes.get("Settings").OnServerEvent:Connect(function(player, settings)
		if ctx.Data then
			ctx.Data.setSettings(player, settings)
		end
	end)
	ctx.Health.Died.Event:Connect(function(character)
		local player = Players:GetPlayerFromCharacter(character)
		if player then
			player:SetAttribute("Alive", false)
			task.delay(6, function()
				if player.Character == character and character:GetAttribute("Dead") then
					character:Destroy()
				end
			end)
		end
	end)
	ctx.Infected.Killed.Event:Connect(function(_model, _kind, killer)
		if killer then
			kills[killer] = (kills[killer] or 0) + 1
			killer:SetAttribute("Kills", kills[killer])
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("InRun", false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		chosen[player] = nil
		kills[player] = nil
		ctx.Weapons.remove(player)
		ctx.Inventory.remove(player)
		ctx.Scrip.remove(player)
		PlayerStats.remove(player)
	end)
end

return PlayerService
