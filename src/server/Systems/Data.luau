--!strict
-- Saved diners (docs/CONTRACT.md, "Core APIs": Data).
--
-- When a player joins, their profile is read from the DataStore Economy.DataStore under the key
-- "u_<UserId>" and repaired against a fresh default (Systems/DataSchema). A light session lock in the saved
-- record (this server's JobId and the time) keeps two servers from writing one save at once: a lock that
-- another server still renews is waited out for a few tries and then taken over; a stale one (its server
-- crashed) is taken over at once. The profile is mirrored to its owner (the "Profile" remote, at most
-- every 0.25 s) and saved every Economy.AutosaveSeconds, when the player leaves and when the server shuts
-- down.
--
-- Characters: Players.CharacterAutoLoads is off. A player's character loads once their profile has loaded
-- (at their diner's Home when Plots gave them one, else at the street's Spawn) and again 3 s after each
-- death.
--
-- Without DataStores (an unpublished place, Studio without API access, an outage) the game runs on a
-- fresh, unsaved profile, and the player is told so once.
--
-- Beyond the contract: Data.Changed (fired after each push, for server systems that show something from
-- the profile: Plots writes the name on the diner), Data.isSaved and Data.setSpawnPoint (Plots says where
-- owners appear).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local Types = require(Shared.Types)
local Handles = require(script.Parent.Parent.World.Handles)
local DataSchema = require(script.Parent.DataSchema)

local Data = {}

Data.Loaded = Signal.new() -- (player: Player, profile: Types.Profile) once per join, after the profile loads
Data.Releasing = Signal.new() -- (player: Player, profile: Types.Profile) when a player leaves, before the last save
-- (player: Player, profile: Types.Profile) after changes have been sent to the player (at most every
-- 0.25 s): for server systems that show something from the profile (Plots writes the name on the diner).
Data.Changed = Signal.new()

local LOCK_STALE = 180 -- seconds: a lock older than this was left by a server that is gone
local LOCK_TRIES = 5 -- tries against a lock another server still holds, before taking it over
local LOCK_WAIT = 5 -- seconds between those tries
local PUSH_GAP = 0.25 -- seconds between two "Profile" pushes to one player
local RESPAWN_DELAY = 3 -- seconds from a death to the new character
local CLOSE_TIMEOUT = 25 -- seconds the server waits for the last saves when it shuts down

type Session = {
	Player: Player,
	UserId: number,
	Key: string,
	Profile: Types.Profile?,
	Saving: boolean, -- the profile is written to the DataStore (false: an unsaved profile)
	Loaded: boolean, -- Data.Loaded has fired; Data.get answers
	Left: boolean, -- the player has left (or the server is shutting down)
	Releasing: boolean, -- the last save has started
	SaveBusy: boolean,
	PushQueued: boolean,
	LastPush: number,
	Connections: { RBXScriptConnection },
}

local sessions: { [Player]: Session } = {}
local releasingUsers: { [number]: number } = {} -- user id -> last saves still being written for them
local world: Handles.WorldHandles? = nil
local spawnResolver: ((player: Player) -> CFrame?)? = nil
local profileRemote = Remotes.get("Profile")
local notifyRemote = Remotes.get("Notify")
local started = false
local closing = false

local store: DataStore? = nil
local storeOff = false -- DataStores can't be used in this server (profiles are not saved)

-- The profile store, or nil when DataStores can't be used here.
local function openStore(): DataStore?
	if storeOff then
		return nil
	end
	if store then
		return store
	end
	if game.PlaceId == 0 then
		storeOff = true
		warn("[Data] this place isn't published, so DataStores are off: profiles won't be saved")
		return nil
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Economy.DataStore)
	end)
	if not ok then
		storeOff = true
		warn("[Data] DataStores are unavailable, profiles won't be saved: " .. tostring(result))
		return nil
	end
	store = result
	return result
end

-- Whether a DataStore error means this server may not use DataStores at all (Studio without API access,
-- an unpublished place), rather than a passing outage.
local function isAccessError(message: string): boolean
	local lower = string.lower(message)
	return string.find(lower, "studio", 1, true) ~= nil
		or string.find(lower, "publish", 1, true) ~= nil
		or string.find(lower, "403", 1, true) ~= nil
end

-- A lock that another server wrote and still renews.
local function heldElsewhere(lock: any): boolean
	return typeof(lock) == "table"
		and lock.JobId ~= game.JobId
		and typeof(lock.Time) == "number"
		and os.time() - lock.Time < LOCK_STALE
end

-- A lock that another server wrote (it took the save over from this one).
local function takenOver(lock: any): boolean
	return typeof(lock) == "table" and lock.JobId ~= game.JobId
end

-- Waits (at most `seconds`) until the server may make another UpdateAsync request.
local function waitForBudget(seconds: number)
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		local ok, budget = pcall(function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
		end)
		if not ok or budget > 0 then
			return
		end
		task.wait(0.5)
	end
end

local function toast(player: Player, text: string, kind: string)
	if player.Parent then
		notifyRemote:FireClient(player, text, kind)
	end
end

-- Reads the player's saved record and takes its lock. Returns the record (nil for a new player) and
-- whether the profile will be saved (false: DataStores failed or the player left, so it won't be).
local function fetch(session: Session): (any, boolean)
	local dataStore = openStore()
	if not dataStore then
		return nil, false
	end
	local lockedTries, failures = 0, 0
	local maxFailures = if RunService:IsStudio() then 2 else 5
	while not session.Left do
		waitForBudget(10)
		local takeOver = lockedTries >= LOCK_TRIES
		local record: any = nil
		local locked = false
		local ok, err = pcall(function()
			dataStore:UpdateAsync(session.Key, function(old: any)
				record, locked = old, false
				if typeof(old) == "table" and not takeOver and heldElsewhere(old.Lock) then
					locked = true
					return nil -- leave the save alone; try again shortly
				end
				local new = if typeof(old) == "table" then table.clone(old) else {}
				new.Lock = { JobId = game.JobId, Time = os.time() }
				return new
			end)
		end)
		if ok and not locked then
			if takeOver then
				warn("[Data] took over the lock on " .. session.Key .. " from another server")
			end
			return record, true
		elseif ok then
			lockedTries += 1
			task.wait(LOCK_WAIT)
		else
			failures += 1
			local message = tostring(err)
			warn(string.format("[Data] couldn't load %s (try %d): %s", session.Key, failures, message))
			if isAccessError(message) then
				storeOff = true
				return nil, false
			end
			if failures >= maxFailures then
				return nil, false
			end
			task.wait(math.min(2 ^ failures, 10))
		end
	end
	return nil, false
end

-- Writes the profile to the DataStore. A last save (`final`) clears the lock and tries harder. Returns
-- whether it was written.
local function save(session: Session, final: boolean): boolean
	while session.SaveBusy do
		task.wait(0.1)
	end
	local profile = session.Profile
	local dataStore = store
	if not session.Saving or not profile or not dataStore then
		return false
	end
	session.SaveBusy = true
	local record = DataSchema.serialize(profile)
	if not final then
		record.Lock = { JobId = game.JobId, Time = os.time() }
	end
	local saved, lost = false, false
	local tries = if final then 3 else 1
	for try = 1, tries do
		waitForBudget(if final then 4 else 10)
		lost = false
		local ok, err = pcall(function()
			dataStore:UpdateAsync(session.Key, function(old: any)
				lost = typeof(old) == "table" and takenOver(old.Lock)
				if lost then
					return nil -- another server owns this save now: don't overwrite it
				end
				return record
			end)
		end)
		if ok then
			saved = not lost
			break
		end
		warn(string.format("[Data] couldn't save %s (try %d of %d): %s", session.Key, try, tries, tostring(err)))
		if try < tries then
			task.wait(try)
		end
	end
	session.SaveBusy = false
	if lost then
		session.Saving = false
		warn("[Data] another server took over " .. session.Key .. "; this server stops saving it")
		toast(session.Player, "⚠️ Your diner was opened in another server, so this one has stopped saving it.", "bad")
	end
	return saved
end

-- The player's last save (if their profile is saved), then forgets them. Fires Data.Releasing first when
-- their profile had loaded.
local function release(session: Session)
	if session.Releasing then
		return
	end
	session.Releasing = true
	session.Left = true
	local player = session.Player
	releasingUsers[session.UserId] = (releasingUsers[session.UserId] or 0) + 1
	local profile = session.Profile
	if session.Loaded and profile then
		Data.Releasing:Fire(player, profile)
		task.wait() -- let quick handlers finish writing into the profile
	end
	if session.Saving then
		save(session, true)
	end
	for _, connection in session.Connections do
		connection:Disconnect()
	end
	if sessions[player] == session then
		sessions[player] = nil
	end
	local count = (releasingUsers[session.UserId] or 1) - 1
	releasingUsers[session.UserId] = if count > 0 then count else nil
end

-- Sends the profile to its owner.
local function push(session: Session)
	session.PushQueued = false
	local profile = session.Profile
	local player = session.Player
	if not profile or not session.Loaded or session.Releasing or not player.Parent then
		return
	end
	session.LastPush = os.clock()
	profileRemote:FireClient(player, profile)
	Data.Changed:Fire(player, profile)
end

-- Where a character appears: the resolver's answer (Plots: the player's diner), else the street's Spawn.
local function spawnPoint(player: Player): CFrame?
	local resolver = spawnResolver
	if resolver then
		local ok, result = pcall(resolver, player)
		if ok and typeof(result) == "CFrame" then
			return result
		end
	end
	return if world then world.Spawn else nil
end

-- Stands a newly loaded character at its spawn point (feet on the point).
local function place(player: Player, character: Model)
	local target = spawnPoint(player)
	if not target then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or not root:IsA("BasePart") or not character.Parent then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local lift = if humanoid then humanoid.HipHeight + root.Size.Y / 2 + 0.25 else 3
	local cframe = CFrame.new(target.Position + Vector3.new(0, lift, 0)) * target.Rotation
	character:PivotTo(cframe)
	-- If spawning logic moved it back in the same moment, put it there once more.
	task.delay(0.3, function()
		if character.Parent and player.Character == character and (root.Position - cframe.Position).Magnitude > 25 then
			character:PivotTo(cframe)
		end
	end)
end

local function loadCharacter(session: Session)
	local player = session.Player
	if session.Left or not player.Parent then
		return
	end
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok and string.find(tostring(err), "not a valid member", 1, true) then
			-- An engine without the Async name: the older method does the same.
			ok, err = pcall(function()
				(player :: any):LoadCharacter()
			end)
		end
		if not ok then
			warn("[Data] couldn't load " .. player.Name .. "'s character: " .. tostring(err))
		end
	end)
end

local function onCharacterAdded(session: Session, character: Model)
	local player = session.Player
	place(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Once(function()
		task.delay(RESPAWN_DELAY, function()
			if not session.Left and player.Parent and player.Character == character then
				loadCharacter(session)
			end
		end)
	end)
end

-- Loads a joining player's profile, then their character.
local function load(session: Session)
	local player = session.Player
	-- A save from this player's last visit to this server may still be being written: read after it.
	local since = os.clock()
	while releasingUsers[session.UserId] and os.clock() - since < 30 do
		task.wait(0.25)
	end
	local record, saving = fetch(session)
	local profile = if record ~= nil
		then DataSchema.reconcile(record, player.DisplayName, os.time())
		else DataSchema.new(player.DisplayName, os.time())
	session.Profile = profile
	session.Saving = saving
	if session.Left or not player.Parent then
		-- They left while it loaded: write it straight back, which also frees the lock.
		release(session)
		return
	end
	session.Loaded = true
	if not saving then
		if RunService:IsStudio() then
			toast(player, "🛠️ Studio test: saving is off, so this session's progress won't be kept.", "info")
		else
			toast(player, "⚠️ The save servers can't be reached, so this visit won't be saved. Rejoin later to keep your progress.", "bad")
		end
	end
	Data.changed(player)
	Data.Loaded:Fire(player, profile)
	if not world then
		warn("[Data] the world isn't built; loading " .. player.Name .. "'s character anyway")
	end
	loadCharacter(session)
end

local function onPlayerAdded(player: Player)
	if sessions[player] or closing then
		return
	end
	local session: Session = {
		Player = player,
		UserId = player.UserId,
		Key = "u_" .. player.UserId,
		Profile = nil,
		Saving = false,
		Loaded = false,
		Left = false,
		Releasing = false,
		SaveBusy = false,
		PushQueued = false,
		LastPush = 0,
		Connections = {},
	}
	sessions[player] = session
	table.insert(
		session.Connections,
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(session, character)
		end)
	)
	load(session)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	session.Left = true
	if session.Loaded then
		release(session)
	end
	-- (Still loading: load() writes it back and releases it when the read finishes.)
end

-- The player's profile, or nil until it has loaded (and after they have left).
function Data.get(player: Player): Types.Profile?
	local session = sessions[player]
	return if session and session.Loaded then session.Profile else nil
end

-- Waits (yields) until the player's profile has loaded; nil if they leave or `timeout` (default 60 s)
-- passes first.
function Data.waitFor(player: Player, timeout: number?): Types.Profile?
	local profile = Data.get(player)
	if profile then
		return profile
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil
	end
	local deadline = os.clock() + (if typeof(timeout) == "number" then timeout else 60)
	while os.clock() < deadline and player.Parent ~= nil do
		task.wait(0.1)
		profile = Data.get(player)
		if profile then
			return profile
		end
	end
	return Data.get(player)
end

-- Call after changing a profile directly: the player gets the new profile within 0.25 s, and it is saved
-- with the next autosave (or when they leave).
function Data.changed(player: Player)
	local session = sessions[player]
	if not session or not session.Loaded or session.PushQueued or session.Releasing then
		return
	end
	session.PushQueued = true
	local untilNext = session.LastPush + PUSH_GAP - os.clock()
	if untilNext > 0 then
		task.delay(untilNext, push, session)
	else
		task.defer(push, session)
	end
end

-- Whether the player's profile is being saved (false: DataStores are off or failed for them).
function Data.isSaved(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.Loaded and session.Saving
end

-- Where characters appear: `resolver(player)` returns a CFrame (feet position), or nil for the street's
-- Spawn. Plots sets this so owners appear at their diner.
function Data.setSpawnPoint(resolver: (player: Player) -> CFrame?)
	spawnResolver = resolver
end

function Data.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	world = ctx.World
	Players.CharacterAutoLoads = false
	openStore()
end

function Data.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Autosave: every profile that is saved, a little apart from each other.
	task.spawn(function()
		while not closing do
			task.wait(Economy.AutosaveSeconds)
			local due: { Session } = {}
			for _, session in sessions do
				if session.Loaded and session.Saving and not session.Releasing then
					table.insert(due, session)
				end
			end
			for _, session in due do
				if closing then
					break
				end
				if not session.Releasing then
					task.spawn(save, session, false)
				end
				task.wait(0.2)
			end
		end
	end)

	game:BindToClose(function()
		closing = true
		local open: { Session } = {}
		for _, session in sessions do
			table.insert(open, session)
		end
		for _, session in open do
			session.Left = true
			if session.Loaded then
				task.spawn(release, session)
			end
		end
		local deadline = os.clock() + CLOSE_TIMEOUT
		while next(sessions) ~= nil and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return Data
