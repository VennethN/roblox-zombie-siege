-- Checks the campaign story data and the codex against docs/CODE_CONTRACT.md ("Story data") and the
-- writing rules in docs/CAMPAIGNS.md: every key present, six acts on the right sites, every radio event
-- (1-4 lines, each under 110 characters), ten notes per campaign (ids, acts, sites, 60-150 words),
-- both epilogues, a codex entry for every infected kind and boss (40-90 word notes), ASCII text,
-- none of the names we must not borrow, and that docs/CAMPAIGNS.md carries every note and radio line.
--
--     lune run tests/check_story.luau        (from the repository root)

local fs = require("@lune/fs")
local process = require("@lune/process")

local STORY = {
	LowTide = {
		module = require("../src/shared/Story/LowTide") :: any,
		short = "LT",
		title = "Low Tide",
		boss = "Matriarch",
		sites = { "Customs", "Cannery", "Market", "Cranes", "Sluice", "Ferry" },
	},
	ColdIron = {
		module = require("../src/shared/Story/ColdIron") :: any,
		short = "CI",
		title = "Cold Iron",
		boss = "Warden",
		sites = { "Depot", "Chapel", "Bridge", "Mast", "Sanatorium", "Gallery" },
	},
	GreenSilence = {
		module = require("../src/shared/Story/GreenSilence") :: any,
		short = "GS",
		title = "Green Silence",
		boss = "Dragon",
		sites = { "Landing", "Village", "Crash", "Gatehouse", "Camp", "Mine" },
	},
}
local ORDER = { "LowTide", "ColdIron", "GreenSilence" }
local Codex = require("../src/shared/Story/Codex") :: any

local RADIO_EVENTS = {
	"Intro", "DarkRising", "Stalker", "Supply", "PowerFail", "Weather", "BossIntro", "BossShroud",
	"BossDefeated", "EvacCalled", "EvacArrived", "FirstDowned", "Wipe",
}
local CODEX_KINDS = {
	"Shambler", "Runner", "Bloater", "Howler", "Spitter", "Binder", "Ripper", "Brute", "Leech", "Stalker",
	"Matriarch", "Warden", "Dragon",
}
local THREATS = { Low = true, Moderate = true, High = true, Severe = true, Extreme = true, Catastrophic = true }

local MAX_LINE = 110 -- radio lines must be shorter than this (characters)
local NOTE_WORDS = { 60, 150 }
local CODEX_WORDS = { 40, 90 }

-- Names from Blackout: Revival and other games that must not appear (lower case; whole words or phrases).
local BANNED = {
	"nightbound", "nightbounds", "wraith", "wraiths", "lunar", "eclipse", "relay", "mensong", "sombre",
	"killzone", "vulture", "vultures", "rebel", "rebels", "broker", "brokers", "pyreblast", "vapormaw",
	"voidshackle", "void shackle", "shademirror", "dreadcoil", "hellfire", "canal district", "hollow town",
	"azure forest", "agent", "agents", "tactician", "scourge",
}
-- Character names from Left 4 Dead (checked case-sensitively, as capitalised whole words).
local BANNED_NAMES = { "Zoey", "Louis", "Francis", "Ellis", "Rochelle", "Nick", "Bill", "Coach" }

local failures: { string } = {}
local function fail(where: string, message: string)
	table.insert(failures, where .. ": " .. message)
end

local allText: { { where: string, text: string } } = {}
local function remember(where: string, text: string)
	table.insert(allText, { where = where, text = text })
end

local function isText(value: any): boolean
	return type(value) == "string" and string.find(value, "%S") ~= nil
end

local function words(text: string): number
	local n = 0
	for _ in string.gmatch(text, "%S+") do
		n += 1
	end
	return n
end

local function sentences(text: string): number
	local n = 0
	for _ in string.gmatch(text, "[%.!?]+[%s]") do
		n += 1
	end
	if string.find(text, "[%.!?]%s*$") then
		n += 1
	end
	return n
end

local function needText(where: string, value: any)
	if isText(value) then
		remember(where, value)
	else
		fail(where, "missing or empty text")
	end
end

local function checkLines(where: string, lines: any, allowEmpty: boolean?)
	if type(lines) ~= "table" then
		fail(where, "missing radio event")
		return
	end
	local count = #lines
	if count < 1 or count > 4 then
		fail(where, string.format("has %d lines (needs 1-4)", count))
	end
	for i, line in lines do
		local at = string.format("%s[%s]", where, tostring(i))
		if type(line) ~= "table" then
			fail(at, "not a { Speaker, Text } table")
			continue
		end
		if not isText(line.Speaker) then
			fail(at, "missing Speaker")
		end
		if not isText(line.Text) then
			fail(at, "missing Text")
			continue
		end
		local length = utf8.len(line.Text) or #line.Text
		if length >= MAX_LINE then
			fail(at, string.format("line is %d characters (must be under %d): %s", length, MAX_LINE, line.Text))
		end
		remember(at, line.Text)
		remember(at .. ".Speaker", line.Speaker)
	end
end

local function checkCampaign(id: string)
	local spec = STORY[id]
	local s = spec.module
	local function at(path: string): string
		return id .. "." .. path
	end
	if s.Id ~= id then
		fail(at("Id"), "should be " .. id)
	end
	if s.Title ~= spec.title then
		fail(at("Title"), "should be " .. spec.title)
	end
	needText(at("Region"), s.Region)
	needText(at("Blurb"), s.Blurb)
	if isText(s.Blurb) then
		local n = sentences(s.Blurb)
		if n < 2 or n > 3 then
			fail(at("Blurb"), string.format("has %d sentences (needs 2-3)", n))
		end
	end

	if type(s.Contact) ~= "table" then
		fail(at("Contact"), "missing")
	else
		needText(at("Contact.Name"), s.Contact.Name)
		needText(at("Contact.Callsign"), s.Contact.Callsign)
		needText(at("Contact.Role"), s.Contact.Role)
	end

	if type(s.Boss) ~= "table" then
		fail(at("Boss"), "missing")
	else
		if s.Boss.Id ~= spec.boss then
			fail(at("Boss.Id"), "should be " .. spec.boss)
		end
		needText(at("Boss.Name"), s.Boss.Name)
		needText(at("Boss.Description"), s.Boss.Description)
	end

	if type(s.Acts) ~= "table" or #s.Acts ~= 6 then
		fail(at("Acts"), "needs exactly 6 acts")
	else
		for i, act in s.Acts do
			if act.Site ~= spec.sites[i] then
				fail(at("Acts[" .. i .. "].Site"), string.format("is %s, should be %s", tostring(act.Site), spec.sites[i]))
			end
			needText(at("Acts[" .. i .. "].Title"), act.Title)
			needText(at("Acts[" .. i .. "].Objective"), act.Objective)
			if isText(act.Objective) and #act.Objective > 70 then
				fail(at("Acts[" .. i .. "].Objective"), "longer than 70 characters for the HUD")
			end
		end
	end

	local radio = s.Radio
	if type(radio) ~= "table" then
		fail(at("Radio"), "missing")
	else
		for _, event in RADIO_EVENTS do
			checkLines(at("Radio." .. event), radio[event])
		end
		for i = 1, 6 do
			checkLines(at("Radio.ActStart[" .. i .. "]"), radio.ActStart and radio.ActStart[i])
		end
		for i = 1, 5 do
			checkLines(at("Radio.ActClear[" .. i .. "]"), radio.ActClear and radio.ActClear[i])
		end
		if radio.ActClear and radio.ActClear[6] ~= nil then
			fail(at("Radio.ActClear[6]"), "act VI has no clear event (the boss and evac events cover it)")
		end
		local known = { ActStart = true, ActClear = true }
		for _, event in RADIO_EVENTS do
			known[event] = true
		end
		for key in radio do
			if not known[key] then
				fail(at("Radio." .. tostring(key)), "unknown radio event")
			end
		end
	end

	local notes = s.Notes
	if type(notes) ~= "table" or #notes ~= 10 then
		fail(at("Notes"), "needs exactly 10 notes")
	else
		local perAct = { 0, 0, 0, 0, 0, 0 }
		local lastAct = 0
		for i, note in notes do
			local where = at(string.format("Notes[%d]", i))
			local expectedId = string.format("%s%02d", spec.short, i)
			if note.Id ~= expectedId then
				fail(where, string.format("Id is %s, should be %s", tostring(note.Id), expectedId))
			end
			if type(note.Act) ~= "number" or note.Act < 1 or note.Act > 6 or note.Act % 1 ~= 0 then
				fail(where, "Act must be 1-6")
			else
				perAct[note.Act] += 1
				if note.Act < lastAct then
					fail(where, "notes should be listed in act order")
				end
				lastAct = note.Act
				if note.Site ~= spec.sites[note.Act] then
					fail(where, string.format("Site is %s but act %d is at %s", tostring(note.Site), note.Act, spec.sites[note.Act]))
				end
			end
			needText(where .. ".Title", note.Title)
			needText(where .. ".Author", note.Author)
			needText(where .. ".Text", note.Text)
			if isText(note.Text) then
				local n = words(note.Text)
				if n < NOTE_WORDS[1] or n > NOTE_WORDS[2] then
					fail(where, string.format("%s has %d words (needs %d-%d)", tostring(note.Id), n, NOTE_WORDS[1], NOTE_WORDS[2]))
				end
			end
		end
		for act, n in perAct do
			if n == 0 then
				fail(at("Notes"), "no note in act " .. act)
			end
		end
	end

	if type(s.Epilogue) ~= "table" then
		fail(at("Epilogue"), "missing")
	else
		needText(at("Epilogue.Victory"), s.Epilogue.Victory)
		needText(at("Epilogue.Defeat"), s.Epilogue.Defeat)
	end
end

for _, id in ORDER do
	checkCampaign(id)
end

-- Codex
for _, kind in CODEX_KINDS do
	local entry = Codex[kind]
	local where = "Codex." .. kind
	if type(entry) ~= "table" then
		fail(where, "missing entry")
		continue
	end
	needText(where .. ".Name", entry.Name)
	if not THREATS[entry.Threat] then
		fail(where .. ".Threat", "must be Low, Moderate, High, Severe, Extreme or Catastrophic")
	end
	needText(where .. ".Description", entry.Description)
	if isText(entry.Description) then
		local n = sentences(entry.Description)
		if n < 2 or n > 3 then
			fail(where .. ".Description", string.format("has %d sentences (needs 2-3)", n))
		end
	end
	if type(entry.Note) ~= "table" then
		fail(where .. ".Note", "missing")
	else
		needText(where .. ".Note.Author", entry.Note.Author)
		needText(where .. ".Note.Text", entry.Note.Text)
		if isText(entry.Note.Text) then
			local n = words(entry.Note.Text)
			if n < CODEX_WORDS[1] or n > CODEX_WORDS[2] then
				fail(where .. ".Note", string.format("has %d words (needs %d-%d)", n, CODEX_WORDS[1], CODEX_WORDS[2]))
			end
		end
	end
end
for kind in Codex do
	if not table.find(CODEX_KINDS, kind) then
		fail("Codex." .. tostring(kind), "unknown kind")
	end
end

-- Every line of the story files and the readable doc: no borrowed names; the data files in plain ASCII
-- (subtitle fonts).
local SOURCES = {
	"src/shared/Story/LowTide.luau",
	"src/shared/Story/ColdIron.luau",
	"src/shared/Story/GreenSilence.luau",
	"src/shared/Story/Codex.luau",
	"docs/CAMPAIGNS.md",
}
for _, path in SOURCES do
	local ok, source = pcall(fs.readFile, path)
	if not ok then
		fail(path, "can't be read (run from the repository root)")
		continue
	end
	local lineNo = 0
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		lineNo += 1
		local where = path .. ":" .. lineNo
		if string.sub(path, -5) == ".luau" and string.find(line, "[\128-\255]") then
			fail(where, "contains non-ASCII characters")
		end
		local flat = " " .. string.gsub(string.lower(line), "[^%a]+", " ") .. " "
		for _, word in BANNED do
			if string.find(flat, " " .. word .. " ", 1, true) then
				fail(where, "uses the borrowed name '" .. word .. "'")
			end
		end
		local spaced = " " .. string.gsub(line, "[^%a]+", " ") .. " "
		for _, name in BANNED_NAMES do
			if string.find(spaced, " " .. name .. " ", 1, true) then
				fail(where, "uses the Left 4 Dead name '" .. name .. "'")
			end
		end
	end
end

-- docs/CAMPAIGNS.md must carry the full text of every note, radio line and codex note.
local docOk, doc = pcall(fs.readFile, "docs/CAMPAIGNS.md")
if not docOk then
	fail("docs/CAMPAIGNS.md", "missing (run from the repository root)")
else
	local missing = 0
	for _, item in allText do
		if string.find(item.where, "%.Speaker$") then
			continue
		end
		for paragraph in string.gmatch(item.text, "[^\n]+") do
			if not string.find(doc, paragraph, 1, true) then
				missing += 1
				if missing <= 10 then
					fail("docs/CAMPAIGNS.md", "doesn't contain the text of " .. item.where .. ": " .. string.sub(paragraph, 1, 60))
				end
			end
		end
	end
	if missing > 10 then
		fail("docs/CAMPAIGNS.md", string.format("... and %d more missing passages", missing - 10))
	end
end

-- Summary
local radioLines, noteWords, longest = 0, 0, 0
for _, id in ORDER do
	local s = STORY[id].module
	for _, note in s.Notes or {} do
		noteWords += words(note.Text or "")
	end
end
for _, item in allText do
	if string.find(item.where, "Radio") and not string.find(item.where, "%.Speaker$") then
		radioLines += 1
		longest = math.max(longest, utf8.len(item.text) or #item.text)
	end
end
print(string.format("Story: 3 campaigns, %d radio lines (longest %d characters), %d note words, %d codex entries",
	radioLines, longest, noteWords, #CODEX_KINDS))

if #failures > 0 then
	for _, message in failures do
		print("FAIL " .. message)
	end
	print(string.format("%d problem(s)", #failures))
	process.exit(1)
end
print("Story checks passed")
