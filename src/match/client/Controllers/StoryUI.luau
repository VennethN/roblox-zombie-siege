-- How the campaign's story reaches you: radio transmissions as typed-out subtitles with radio static,
-- found notes on a paper reader, codex unlocks, and the results screen with the campaign's epilogue,
-- your XP and the retry vote.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local UIKit = require(Shared.UI.UIKit)
local ClientState = require(Shared.UI.ClientState)
local EffectsController = require(script.Parent.EffectsController)

local GameState = ReplicatedStorage:WaitForChild("GameState")
local C = UIKit.Colors
local F = UIKit.Fonts

local StoryUI = {}

local gui: ScreenGui
local radioFrame: Frame
local radioSpeaker: TextLabel
local radioText: TextLabel
local queue: { { Speaker: string, Text: string } } = {}
local playing = false
local noteFrame: Frame
local noteTitle: TextLabel
local noteBody: TextLabel
local noteAuthor: TextLabel
local toast: TextLabel
local resultsFrame: Frame
local resultsTitle: TextLabel
local resultsSub: TextLabel
local resultsEpilogue: TextLabel
local resultsStats: TextLabel
local resultsRetry: TextButton
local resultsTimer: TextLabel
local resultsEnds = 0

local function codexModule(): any
	local folder = Shared:FindFirstChild("Story")
	local module = folder and folder:FindFirstChild("Codex")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return {}
end

---------------------------------------------------------------------------------------------------
-- Radio

local function playQueue()
	if playing then
		return
	end
	playing = true
	task.spawn(function()
		local static = EffectsController.playSound("Radio_Static", nil, 0.6)
		if static then
			static.Looped = true
		end
		EffectsController.playSound("Radio_Open", nil, 1)
		radioFrame.Visible = true
		radioFrame.GroupTransparency = 0
		while #queue > 0 do
			local line = table.remove(queue, 1) :: any
			radioSpeaker.Text = string.upper(line.Speaker)
			radioSpeaker.TextColor3 = if line.Speaker == "SQUAD" then C.Shield else C.Accent
			local text = line.Text
			radioText.Text = text
			radioText.MaxVisibleGraphemes = 0
			local length = utf8.len(text) or #text
			local reveal = math.min(1.6, length * 0.025)
			local start = os.clock()
			while os.clock() - start < reveal do
				radioText.MaxVisibleGraphemes = math.floor((os.clock() - start) / reveal * length)
				task.wait()
			end
			radioText.MaxVisibleGraphemes = -1
			EffectsController.playSound("Radio_Beep", nil, 0.6)
			task.wait(2.4 + length * 0.045)
		end
		EffectsController.playSound("Radio_Close", nil, 1)
		if static then
			static:Stop()
			static:Destroy()
		end
		TweenService:Create(radioFrame, TweenInfo.new(0.5), { GroupTransparency = 1 }):Play()
		task.wait(0.5)
		if #queue == 0 then
			radioFrame.Visible = false
		end
		playing = false
		if #queue > 0 then
			playQueue()
		end
	end)
end

local function buildRadio()
	local frame = Instance.new("CanvasGroup")
	frame.Name = "Radio"
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 18, 1, -150)
	frame.Size = UDim2.fromOffset(520, 92)
	frame.BackgroundColor3 = C.Panel
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	UIKit.stroke(frame, C.Bone, 1, 0.75)
	local bar = UIKit.frame(frame, { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = C.Accent, BackgroundTransparency = 0 })
	local _ = bar
	radioSpeaker = UIKit.label(frame, "", { Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -24, 0, 18), Font = F.Heading, TextSize = 15, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Left })
	radioText = UIKit.label(frame, "", { Position = UDim2.fromOffset(14, 26), Size = UDim2.new(1, -24, 1, -32), Font = F.Body, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
	radioFrame = frame :: any
end

---------------------------------------------------------------------------------------------------
-- Notes

local function closeNote()
	noteFrame.Visible = false
	ClientState.setMenu("Note", false)
end

local function showNote(note: any)
	noteTitle.Text = tostring(note.Title or "")
	noteAuthor.Text = "— " .. tostring(note.Author or "unknown")
	noteBody.Text = tostring(note.Text or "")
	noteFrame.Visible = true
	ClientState.setMenu("Note", true)
	EffectsController.playSound("Note_Pickup", nil, 1)
end

local function buildNote()
	noteFrame = UIKit.frame(gui, {
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(540, 600),
		BackgroundColor3 = Color3.fromRGB(226, 218, 196),
		BackgroundTransparency = 0,
		Visible = false,
		Rotation = -1.2,
	})
	UIKit.stroke(noteFrame, Color3.fromRGB(120, 108, 84), 2, 0.2)
	noteTitle = UIKit.label(noteFrame, "", { Position = UDim2.fromOffset(34, 26), Size = UDim2.new(1, -68, 0, 34), Font = F.Note, TextSize = 24, TextColor3 = Color3.fromRGB(40, 34, 28), TextXAlignment = Enum.TextXAlignment.Left })
	noteBody = UIKit.label(noteFrame, "", { Position = UDim2.fromOffset(34, 72), Size = UDim2.new(1, -68, 1, -150), Font = F.Note, TextSize = 18, TextColor3 = Color3.fromRGB(46, 40, 34), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
	noteAuthor = UIKit.label(noteFrame, "", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -34, 1, -54), Size = UDim2.fromOffset(400, 24), Font = F.Note, TextSize = 18, TextColor3 = Color3.fromRGB(70, 60, 48), TextXAlignment = Enum.TextXAlignment.Right })
	UIKit.button(noteFrame, "CLOSE", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(140, 30), BackgroundColor3 = Color3.fromRGB(70, 62, 50), TextColor3 = Color3.fromRGB(230, 222, 200) }, closeNote)
end

---------------------------------------------------------------------------------------------------
-- Toasts and results

local function showToast(text: string)
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.5
	TweenService:Create(toast, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
end

local function buildResults()
	resultsFrame = UIKit.frame(gui, { Name = "Results", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.25, Visible = false })
	resultsTitle = UIKit.label(resultsFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 0), Size = UDim2.fromOffset(900, 70), Font = F.Title, TextSize = 64 })
	resultsSub = UIKit.label(resultsFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 74), Size = UDim2.fromOffset(900, 26), Font = F.Body, TextSize = 18, TextColor3 = C.Bone })
	resultsEpilogue = UIKit.label(resultsFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 120), Size = UDim2.fromOffset(760, 190), Font = F.Note, TextSize = 19, TextColor3 = C.Text, TextYAlignment = Enum.TextYAlignment.Top })
	resultsStats = UIKit.label(resultsFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 320), Size = UDim2.fromOffset(760, 80), Font = F.Mono, TextSize = 17, TextColor3 = C.Accent, RichText = true })
	resultsRetry = UIKit.button(resultsFrame, "RETRY", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 410), Size = UDim2.fromOffset(220, 44) }, function()
		Remotes.get("Retry"):FireServer()
		resultsRetry.Text = "VOTED"
	end)
	resultsTimer = UIKit.label(resultsFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.12, 462), Size = UDim2.fromOffset(600, 22), Font = F.Body, TextSize = 15, TextColor3 = C.Muted })
end

local function showResults(data: any)
	resultsFrame.Visible = true
	ClientState.setMenu("Results", true)
	local victory = data.Victory == true
	resultsTitle.Text = if data.Extracted then "ESCAPED" elseif victory then "THE SQUAD GOT AWAY" else "LOST TO THE DARK"
	resultsTitle.TextColor3 = if victory then C.Good else C.Bad
	resultsSub.Text = string.format("%s  ·  %s  ·  reached act %s, round %d", tostring(data.Title or data.Campaign or ""), tostring(data.Difficulty or ""), tostring(data.Act or 0), data.Round or 0)
	resultsEpilogue.Text = tostring(data.Epilogue or "")
	-- A level up is a hero tree point (Config.Talents), spent in the lobby.
	resultsStats.Text = string.format(
		"%d kills   ·   +%d XP (%s)%s",
		data.Kills or 0,
		data.XP or 0,
		tostring(data.Class or ""),
		if data.LevelUp then string.format('   ·   <font color="#84c478">LEVEL %d!  A new hero tree point: spend it in the lobby (T).</font>', data.Level or 1) else ""
	)
	resultsRetry.Text = "RETRY"
	task.defer(UIKit.focusFirst, resultsFrame)
	resultsEnds = os.clock() + (data.Duration or 25)
	task.spawn(function()
		while resultsFrame.Visible and os.clock() < resultsEnds do
			resultsTimer.Text = string.format("Back to the safehouse in %ds unless everyone votes to retry (%d voted)", math.ceil(resultsEnds - os.clock()), GameState:GetAttribute("RetryVotes") or 0)
			task.wait(0.25)
		end
	end)
end

function StoryUI.init()
	gui = UIKit.screen("Story", 4)
	buildRadio()
	buildNote()
	buildResults()
	toast = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.fromOffset(700, 24),
		Font = F.Body,
		TextSize = 17,
		TextColor3 = C.Accent,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	Remotes.get("Radio").OnClientEvent:Connect(function(lines)
		if typeof(lines) ~= "table" then
			return
		end
		for _, line in lines do
			if typeof(line) == "table" and typeof(line.Text) == "string" then
				table.insert(queue, { Speaker = tostring(line.Speaker or ""), Text = line.Text })
			end
		end
		playQueue()
	end)
	Remotes.get("NoteText").OnClientEvent:Connect(function(note)
		if typeof(note) == "table" then
			showNote(note)
		end
	end)
	Remotes.get("CodexUnlock").OnClientEvent:Connect(function(kind)
		local codex = codexModule()
		local entry = codex[kind]
		showToast(string.format("Bestiary: %s added", if entry and entry.Name then entry.Name else tostring(kind)))
		EffectsController.playSound("Codex_Unlock", nil, 1)
	end)
	Remotes.get("Results").OnClientEvent:Connect(function(data)
		if typeof(data) == "table" then
			showResults(data)
		end
	end)
	GameState:GetAttributeChangedSignal("Phase"):Connect(function()
		if GameState:GetAttribute("Phase") ~= "Results" and resultsFrame.Visible then
			resultsFrame.Visible = false
			UIKit.releaseFocus(resultsFrame)
			ClientState.setMenu("Results", false)
		end
	end)
	ContextActionService:BindAction("SiegeCloseNote", function(_, state)
		if state == Enum.UserInputState.Begin and noteFrame.Visible then
			closeNote()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Escape, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)
end

return StoryUI
