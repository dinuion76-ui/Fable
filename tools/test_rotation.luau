--[[
	lune run tools/test_rotation [place.rbxl]       (default: places/PlayerArena.rbxl, which is only read)

	Puts build/BuerenHill.rbxm into the place, in memory, the way the README describes, then runs the place's own
	ApacheMaps code against it with eight stand-in players: does the rotation find the map, does everyone land on a pad
	of their own team, do the M screen and the lighting get what they read? Nothing is written to disk.
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local ID, NAME = "BuerenHill", "Bueren Hill"
local passed, failed = 0, 0
local function check(ok, what)
	if ok then passed += 1 else failed += 1 end
	print((ok and "  ok   " or "  FAIL ") .. what)
	return ok
end

local place = roblox.deserializePlace(fs.readFile(process.args[1] or "places/PlayerArena.rbxl"))
local ws, rs, ss = place:GetService("Workspace"), place:GetService("ReplicatedStorage"), place:GetService("ServerStorage")

---------------------------------------------------------------- the three installation steps
local map, data
for _, inst in roblox.deserializeModel(fs.readFile("build/" .. ID .. ".rbxm")) do
	if inst.Name == ID then map = inst elseif inst.Name == "MapData_" .. ID then data = inst end
end
check(map ~= nil and map.ClassName == "Model", "the file holds the map model, named after its Id")
check(data ~= nil and data.ClassName == "ModuleScript", "the file holds the M-screen module")
local apache = rs.Apache
map.Parent = ss.Maps
data.Parent = apache
local listSource = apache.Maps.Source
local withMap, n = string.gsub(listSource, "(List = {.-)(\n\t},)", '%1\n\t\t{ Id = "' .. ID .. '", Name = "' .. NAME .. '" },%2', 1)
check(n == 1, "the rotation list takes one more line")
apache.Maps.Source = withMap

---------------------------------------------------------------- the model
local pads, loose, scripts, parts, lamps, thin = {}, 0, 0, 0, 0, 0
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		if not d.Anchored then loose += 1 end
		if d:HasTag("LiegeLamp") then lamps += 1 end
		if math.min(d.Size.X, d.Size.Y, d.Size.Z) < 0.0499 then thin += 1 end
	elseif d:IsA("LuaSourceContainer") then scripts += 1 end
end
check(loose == 0, "all " .. parts .. " parts are anchored")
check(thin == 0, "every part has a size Studio accepts (0.05 studs or more each way)")
check(scripts == 0, "no scripts inside the model")
check(lamps > 0, lamps .. " lamps tagged, so LiegeAmbience and ApachePerf manage them")
local zones, graded = 0, 0
for _, z in map.CQBZones:GetChildren() do
	if z:HasTag("CQBZone") and z:GetAttribute("ZoneName") then zones += 1 end
	if z:GetAttribute("Tint") then graded += 1 end
end
check(zones == #map.CQBZones:GetChildren() and graded == zones, zones .. " no-revolver zones carry the tag, a name and a colour grade")

---------------------------------------------------------------- the place's own rotation code, with stand-in players
roblox.implementMethod("Instance", "WaitForChild", function(self, name) return self:FindFirstChild(name) end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function() return os.clock() end)
roblox.implementMethod("Model", "PivotTo", function(self, cf) self.HumanoidRootPart.CFrame = cf end)
local players = {}
roblox.implementMethod("Players", "GetPlayers", function() return players end)
for i = 1, 8 do
	local char = roblox.Instance.new("Model")
	local root = roblox.Instance.new("Part"); root.Name = "HumanoidRootPart"; root.Parent = char
	local hum = roblox.Instance.new("Humanoid"); hum.Health = 60; hum.MaxHealth = 100; hum.Parent = char
	char.Parent = ws
	players[i] = {
		Character = char, TeamColor = roblox.BrickColor.new(i <= 4 and "Really red" or "Really blue"),
		GetAttribute = function() return nil end, RequestStreamAroundAsync = function() end,
	}
end
local env
env = {
	game = place, workspace = ws, Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	task = { wait = function() end, spawn = function(f, ...) return coroutine.wrap(f)(...) end },
	require = function(ms) return luau.load(ms.Source, { debugName = ms.Name, environment = env, injectGlobals = true })() end,
	warn = print,
}
local Maps = env.require(place:GetService("ServerScriptService").ApacheMaps)
check(#Maps.list() >= 3, "the rotation now lists " .. #Maps.list() .. " maps")
local ok, why = Maps.change(ID)
check(ok, "ApacheMaps.change(\"" .. ID .. "\"): " .. tostring(why))
check(map.Parent == ws and ws:GetAttribute("MapRoot") == ID and ws:GetAttribute("MapName") == NAME, "it is the map in Workspace and MapRoot says so")
local others = 0
for _, m in Maps.list() do if m.id ~= ID and ws:FindFirstChild(m.id) then others += 1 end end
check(others == 0, "every other map went back to ServerStorage.Maps")
local taken, wrong = {}, 0
for i, p in players do
	local at = p.Character.HumanoidRootPart.CFrame.Position
	local own = (i <= 4 and at.Z < -90) or (i > 4 and at.Z > 90)
	local key = string.format("%.1f %.1f", at.X, at.Z)
	if not own or taken[key] or math.abs(at.Y - 3.5) > 0.01 then wrong += 1 end
	taken[key] = true
	pads[i] = at
end
check(wrong == 0, "eight players stand on eight different pads, each on their own side")
check(Maps.change("LiegeDuel") and map.Parent == ss.Maps and ws:FindFirstChild("LiegeDuel") ~= nil, "and it rotates away again")

---------------------------------------------------------------- the M screen
local d = env.require(apache["MapData_" .. ID])
local KINDS = { team = 1, zone = 1, water = 1, block = 1, square = 1, landmark = 1, bridge = 1, wall = 1, hotspot = 1 }
local bad = 0
for _, r in d.rects do
	local fits = math.abs(r[2]) + r[4] / 2 <= d.size / 2 and math.abs(r[3]) + r[5] / 2 <= d.size / 2
	if not (KINDS[r[1]] and fits and (r[6] == nil or type(r[6]) == "string") and (r[7] == nil or string.match(r[7], "^#%x%x%x%x%x%x$"))) then bad += 1 end
end
check(bad == 0, "the M screen can draw all " .. #d.rects .. " shapes")
for _, l in d.legend do
	if not (KINDS[l[1]] and type(l[2]) == "string" and string.match(l[3] or "#000000", "^#%x%x%x%x%x%x$")) then bad += 1 end
end
check(bad == 0 and type(d.title) == "string" and #d.spawns == 2, "title, legend and spawns are filled in")

print(failed == 0 and ("\n" .. passed .. " checks, ALL PASSED") or ("\n" .. failed .. " FAILED"))
if failed > 0 then process.exit(1) end
