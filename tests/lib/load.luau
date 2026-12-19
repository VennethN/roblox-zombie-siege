-- Loads the game's shared modules under Lune, in a small Roblox-like environment: Roblox data types from
-- @lune/roblox, and `script.Parent...` / require resolved against the files in src/shared. Only modules that
-- don't use Roblox services at load time work here (the configs, Quality, PantryMath, Util).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any
local Random = require("./random")

local environment = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	Random = Random,
	math = math,
	string = string,
	table = table,
	os = os,
	pairs = pairs,
	ipairs = ipairs,
	next = next,
	pcall = pcall,
	error = error,
	assert = assert,
	select = select,
	typeof = typeof,
	tostring = tostring,
	tonumber = tonumber,
	type = type,
	setmetatable = setmetatable,
	getmetatable = getmetatable,
	rawget = rawget,
	print = print,
	warn = print,
}

local cache: { [string]: any } = {}

-- A stand-in for a script instance at `path` (a folder or a .luau file without the extension).
local function node(path: string): any
	return setmetatable({ __path = path }, {
		__index = function(self, key)
			if key == "Parent" then
				return node(string.match(path, "^(.*)/[^/]+$") or ".")
			end
			if key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, name)
					return node(path .. "/" .. name)
				end
			end
			return node(path .. "/" .. key)
		end,
	})
end

local function load(path: string): any
	-- `path` without .luau: a module file, or a folder with an init.luau
	local file = path .. ".luau"
	if not fs.isFile(file) and fs.isFile(path .. "/init.luau") then
		file = path .. "/init.luau"
	end
	if cache[file] then
		return cache[file]
	end
	local env = table.clone(environment)
	env.script = node(path)
	env.require = function(target)
		return load(rawget(target, "__path"))
	end
	local chunk = luau.load(fs.readFile(file), { debugName = file, environment = env })
	local result = chunk()
	cache[file] = result
	return result
end

return load
