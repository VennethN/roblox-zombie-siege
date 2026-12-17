-- Plays the campaign's story (src/shared/Story/<Campaign>.luau, docs/CAMPAIGNS.md): radio lines on run
-- events, journal notes placed in the map as the acts unlock them, codex entries on first kills.
-- GameState: Objective (the act's one-line goal), StoryTitle.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local AssetLoader = require(script.Parent.AssetLoader)
local GameState = require(script.Parent.GameState)

local StoryService = {}

local ctx: any
local story: any = nil
local codex: any = nil
local placed: { [string]: Model } = {}
local played: { [string]: boolean } = {}
local notesFolder: Folder? = nil

local FALLBACK = {
	Title = "Zombie Siege",
	Contact = { Name = "Control", Callsign = "CONTROL" },
	Acts = {},
	Radio = {},
	Notes = {},
	Epilogue = { Victory = "You made it out.", Defeat = "The night took you." },
}

local function loadModule(name: string): any
	local folder = Shared:FindFirstChild("Story")
	local module = folder and folder:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	if ok and typeof(result) == "table" then
		return result
	end
	warn("[Story] could not load " .. name .. ": " .. tostring(result))
	return nil
end

function StoryService.load(campaignId: string)
	story = loadModule(campaignId) or FALLBACK
	codex = loadModule("Codex") or {}
	played = {}
	GameState.set("StoryTitle", story.Title)
end

function StoryService.story(): any
	return story or FALLBACK
end

-- Plays a radio event to everyone. `index` picks an entry of a per-act event (ActStart, ActClear).
-- `once` events play only the first time in a run.
function StoryService.radio(key: string, index: number?, once: boolean?)
	local s = story or FALLBACK
	local event = s.Radio and s.Radio[key]
	if typeof(event) ~= "table" then
		return
	end
	local lines = event
	if index ~= nil then
		lines = event[index]
		if typeof(lines) ~= "table" then
			return
		end
	end
	local id = key .. ":" .. tostring(index or 0)
	if once and played[id] then
		return
	end
	played[id] = true
	local out = {}
	for _, line in lines do
		if typeof(line) == "table" and typeof(line.Text) == "string" then
			table.insert(out, { Speaker = tostring(line.Speaker or (s.Contact and s.Contact.Callsign) or ""), Text = line.Text })
		end
	end
	if #out > 0 then
		Remotes.get("Radio"):FireAllClients(out, key)
	end
end

-- The act's objective line and site, for the HUD.
function StoryService.setAct(act: number)
	local s = story or FALLBACK
	local info = s.Acts and s.Acts[act]
	GameState.set("Objective", if info then info.Objective else nil)
	GameState.set("ActTitle", if info then info.Title else nil)
end

local function readNote(player: Player, note: any)
	Remotes.get("NoteText"):FireClient(player, {
		Id = note.Id,
		Title = note.Title,
		Author = note.Author,
		Text = note.Text,
	})
	if ctx.Data and ctx.Data.markNote then
		local fresh = ctx.Data.markNote(player, (story or FALLBACK).Id or "", note.Id)
		if fresh then
			Remotes.get("Notify"):FireClient(player, "Journal note found: " .. tostring(note.Title), Color3.fromRGB(230, 214, 170), 3)
		end
	end
end

-- Places the notes that unlock by `act` (each note's Act) at their map spots.
function StoryService.placeNotes(map: any, act: number)
	local s = story or FALLBACK
	if not notesFolder then
		local folder = Instance.new("Folder")
		folder.Name = "Notes"
		folder.Parent = workspace
		notesFolder = folder
	end
	local spots: { [string]: CFrame } = {}
	for _, spot in map.Notes or {} do
		spots[spot.Id] = spot.CFrame
	end
	for _, note in s.Notes or {} do
		if placed[note.Id] or (note.Act or 1) > act then
			continue
		end
		local cf = spots[note.Id]
		if not cf then
			continue
		end
		local model = AssetLoader.placeProp("JournalNote", cf, notesFolder :: Folder, false)
		model.Name = note.Id
		placed[note.Id] = model
		local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
		if part then
			local glint = Instance.new("PointLight")
			glint.Color = Color3.fromRGB(255, 236, 190)
			glint.Range = 5
			glint.Brightness = 0.6
			glint.Parent = part
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Read"
			prompt.ObjectText = tostring(note.Title)
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
			prompt.Parent = part
			prompt.Triggered:Connect(function(player)
				readNote(player, note)
			end)
		end
	end
end

function StoryService.clearNotes()
	for _, model in placed do
		model:Destroy()
	end
	placed = {}
end

function StoryService.epilogue(victory: boolean): string
	local s = story or FALLBACK
	local e = s.Epilogue or FALLBACK.Epilogue
	return tostring(if victory then e.Victory else e.Defeat)
end

function StoryService.init(context: any)
	ctx = context
	ctx.Infected.Killed.Event:Connect(function(_model, kind)
		if typeof(kind) ~= "string" or not (codex and codex[kind]) or not ctx.Data then
			return
		end
		for _, player in ctx.Squad.players() do
			if ctx.Data.unlockCodex(player, kind) then
				Remotes.get("CodexUnlock"):FireClient(player, kind)
			end
		end
	end)
	Remotes.get("ReadNote").OnServerEvent:Connect(function(player, noteId)
		-- Re-reading from the journal menu: only notes this player has found.
		if typeof(noteId) ~= "string" or not story then
			return
		end
		for _, note in story.Notes or {} do
			if note.Id == noteId and ctx.Data and ctx.Data.hasNote(player, story.Id, noteId) then
				Remotes.get("NoteText"):FireClient(player, { Id = note.Id, Title = note.Title, Author = note.Author, Text = note.Text })
			end
		end
	end)
end

return StoryService
