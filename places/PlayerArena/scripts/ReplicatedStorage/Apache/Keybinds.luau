--!strict
-- Rebindable keys. Defaults are Config.Keys; a player's own choices are saved in their profile (ApacheEconomy,
-- Settings.Keys) and reach the client as the player attribute "Keybinds" (JSON { [action] = KeyCode name }, only the
-- keys that differ from the default). On the client this module watches that attribute and rewrites Config.Keys, plus
-- the older Config fields that point at keys, so any script reading them at input time follows the change.
-- Keybinds.Changed fires after every update. The server uses sanitize() to check what a client sends.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Config = require(script.Parent:WaitForChild("Config"))

local K = {}
K.Actions = Config.KeyActions
local DEFAULTS: { [string]: string } = {}
for id, kc in pairs(Config.Keys) do DEFAULTS[id] = (kc :: EnumItem).Name end
K.Defaults = DEFAULTS

-- keys nobody can take: walking, jumping, chat, the Roblox menu
local RESERVED = { W = true, A = true, S = true, D = true, Space = true, Escape = true, Tab = true, Slash = true, Backquote = true,
	Return = true, Unknown = true, Up = true, Down = true, Left = true, Right = true, Menu = true, Print = true, LeftSuper = true, RightSuper = true }
local SHORT = { LeftControl = "CTRL", RightControl = "RCTRL", LeftShift = "SHIFT", RightShift = "RSHIFT", LeftAlt = "ALT", RightAlt = "RALT",
	CapsLock = "CAPS", Backspace = "BKSP", Delete = "DEL", Insert = "INS", PageUp = "PGUP", PageDown = "PGDN", Home = "HOME", End = "END",
	Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
	Semicolon = ";", Quote = "'", Comma = ",", Period = ".", LeftBracket = "[", RightBracket = "]", BackSlash = "\\", Minus = "-", Equals = "=",
	KeypadZero = "NUM0", KeypadOne = "NUM1", KeypadTwo = "NUM2", KeypadThree = "NUM3", KeypadFour = "NUM4", KeypadFive = "NUM5",
	KeypadSix = "NUM6", KeypadSeven = "NUM7", KeypadEight = "NUM8", KeypadNine = "NUM9" }

function K.valid(name: any): boolean
	if type(name) ~= "string" or #name > 24 or RESERVED[name] then return false end
	local ok, kc = pcall(function() return (Enum.KeyCode :: any)[name] end)
	if not ok or typeof(kc) ~= "EnumItem" then return false end
	for _, bad in ipairs({ "Button", "Thumbstick", "DPad", "Mouse", "World", "Touch", "Trackpad" }) do
		if string.find(name, bad, 1, true) then return false end
	end
	return true
end

-- a client's overrides -> only valid, non-default entries for known actions; refuses two actions on one key
function K.sanitize(raw: any): ({ [string]: string }?, string?)
	if type(raw) ~= "table" then return nil, "Bad keys" end
	local clean: { [string]: string }, used: { [string]: string } = {}, {}
	for id, def in pairs(DEFAULTS) do
		local name = raw[id]
		if name ~= nil and name ~= def then
			if not K.valid(name) then return nil, "That key can't be used" end
			clean[id] = name
		end
		local eff = clean[id] or def
		if used[eff] then return nil, "Two actions on one key" end
		used[eff] = id
	end
	return clean
end

local current: { [string]: string } = {}
local changed = Instance.new("BindableEvent")
K.Changed = changed.Event

function K.name(id: string): string return current[id] or DEFAULTS[id] or "Unknown" end
function K.get(id: string): Enum.KeyCode return (Enum.KeyCode :: any)[K.name(id)] end
function K.labelOf(name: string): string return SHORT[name] or string.upper(name) end
function K.label(id: string): string return K.labelOf(K.name(id)) end
function K.overrides(): { [string]: string } return table.clone(current) end

local function apply(over: { [string]: string })
	current = over
	for id in pairs(DEFAULTS) do (Config.Keys :: any)[id] = K.get(id) end
	for _, m in ipairs({ "Gun", "Knife", "Knuckles" }) do
		local mode = (Config.Modes :: any)[m]
		if mode then mode.Key = K.get(m); mode.KeyText = K.label(m) end
	end
	;(Config.Defense :: any).Key = K.get("Defend")
	;(Config.Movement :: any).DashKey = K.get("Dash")
	;(Config.Movement :: any).SlideKey = K.get("Slide")
	if (Config :: any).UI then (Config :: any).UI.ShopKey = K.get("Armory") end
	changed:Fire()
end
K.apply = apply

if RunService:IsClient() then
	local player = Players.LocalPlayer
	local function read()
		local raw = player:GetAttribute("Keybinds")
		local ok, t = pcall(function() return HttpService:JSONDecode(raw :: any) end)
		local clean = ok and K.sanitize(t) or nil
		apply(clean or {})
	end
	player:GetAttributeChangedSignal("Keybinds"):Connect(read)
	read()
end

return K
