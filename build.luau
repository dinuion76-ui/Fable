--[[
	Lune build script:  lune run build [LiegeDuel | BuerenHill | npcs ...]      (no names = everything)
	Writes
	  build/<Map>.rbxm               one 250 x 250 duel map as one model (drag into an existing place), plus its
	                                 M-screen module when there is a src/MapData_<Map>.luau
	  build/<Map>_Preview.rbxl       a standalone place: the map, its lighting, a spawn on each side and two
	                                 duellists for scale; press Play to walk it
	  build/LiegeNPCs_R15.rbxm       every NPC as an R15 rig, plus the NPCCatalog module
	  build/LiegeNPCs_R6.rbxm        the same NPCs as R6 rigs
	  build/parts_<Map>.json, build/npc_gallery_*.json   flat part lists used by tools/ (not committed)
	Maps: LiegeDuel = "Le Bief" (src/LiegeDuel.luau), BuerenHill = "Bueren Hill" (src/BuerenHill.luau)
]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local makeNPCs = require("./src/LiegeNPCs")
local Core = require("./src/Ambience/AmbienceCore")

local R = {
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
	UDim2 = roblox.UDim2,
	Font = roblox.Font,
	BrickColor = roblox.BrickColor,
}
local function wanted(name)
	return #process.args == 0 or table.find(process.args, name) ~= nil
end
if not fs.isDir("build") then fs.writeDir("build") end

local scripts = {
	core = fs.readFile("src/Ambience/AmbienceCore.luau"),
	server = fs.readFile("src/Ambience/LiegeAmbience.server.luau"),
	client = fs.readFile("src/Ambience/LiegeAmbienceClient.client.luau"),
}

---------------------------------------------------------------- flat part list (for tools/check_*.py and tools/preview)
local function partList(root)
	local out = {}
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	local counts = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local c = { d.CFrame:GetComponents() }
			local s = d.Size
			local shape = d.ClassName == "WedgePart" and "Wedge" or d.Shape.Name
			counts[shape] = (counts[shape] or 0) + 1
			local h = { s.X / 2, s.Y / 2, s.Z / 2 }
			for axis = 1, 3 do
				local r = 0
				for k = 1, 3 do
					r += math.abs(c[3 + (axis - 1) * 3 + k]) * h[k]
				end
				lo[axis] = math.min(lo[axis], c[axis] - r)
				hi[axis] = math.max(hi[axis], c[axis] + r)
			end
			for i = 1, 12 do c[i] = math.floor(c[i] * 1000 + 0.5) / 1000 end
			-- spawns: Le Bief marks them with attributes, Bueren Hill uses the game's SpawnLocations (Red_1 ...)
			local team, slot = d:GetAttribute("Team"), d:GetAttribute("Slot")
			if d.ClassName == "SpawnLocation" then
				team, slot = string.match(d.Name, "^(%a+)_(%d+)$")
				slot = tonumber(slot)
			end
			table.insert(out, {
				k = shape, n = d.Name, c = c, s = { s.X, s.Y, s.Z },
				col = { math.floor(d.Color.R * 255 + 0.5), math.floor(d.Color.G * 255 + 0.5), math.floor(d.Color.B * 255 + 0.5) },
				t = d.Transparency, m = d.Material.Name, col2 = d.CanCollide, q = d.CanQuery,
				team = team, slot = slot, zone = d:GetAttribute("ZoneName"),
				path = d.Parent.Name,
				text = d:FindFirstChild("Text") and d.Text.TextLabel.Text or nil, -- signs: the words and the face they are on
				face = d:FindFirstChild("Text") and d.Text.Face.Name or nil,
			})
		end
	end
	return out, lo, hi, counts
end

---------------------------------------------------------------- NPC libraries (independent of the maps)
local NPCs = makeNPCs(R)
if wanted("npcs") then
	for _, rig in { "R15", "R6" } do
		local lib, st = NPCs.library(rig)
		fs.writeFile("build/LiegeNPCs_" .. rig .. ".rbxm", roblox.serializeModel({ lib }))
		fs.writeFile("build/npc_gallery_" .. rig .. ".json", serde.encode("json", (partList(lib))))
		print(string.format("NPCs %s: %d models, %d parts (max %d per model)", rig, st.models, st.parts, st.maxParts))
	end
end

---------------------------------------------------------------- maps
-- a place that runs on its own: the map with its lighting, one neutral spawn a side, two duellists for scale
local function previewPlace(map)
	local game = roblox.Instance.new("DataModel")
	local ws = game:GetService("Workspace")
	local li = game:GetService("Lighting")
	-- bake the default mood in, so the place already looks right in Studio's edit mode
	Core.begin({ Lighting = li, Instance = roblox.Instance, Color3 = roblox.Color3 }).apply(Core.presets.Dusk)
	map.Parent = ws
	local duellists = { Red = "ApacheKnife", Blue = "ApacheGunman" }
	local slots = {}
	if map:FindFirstChild("Markers") then
		for _, m in map.Markers.Spawns:GetChildren() do
			if m:GetAttribute("Slot") == 1 then slots[m:GetAttribute("Team")] = m.CFrame end
		end
	else
		for team in duellists do slots[team] = map.TeamSpawns[team .. "_1"].CFrame * roblox.CFrame.new(0, -0.4, 0) end
		map.TeamSpawns:Destroy() -- team pads need the game's Teams; the neutral pads below replace them here
	end
	for _, team in { "Red", "Blue" } do
		local sp = roblox.Instance.new("SpawnLocation")
		sp.Name = "Spawn_" .. team
		sp.Anchored = true
		sp.Size = roblox.Vector3.new(6, 0.2, 6)
		sp.CFrame = slots[team]
		sp.Transparency = 1
		sp.CanCollide = false
		sp.Neutral = true
		sp.Duration = 0
		sp.Parent = ws
		local npc = NPCs.build(duellists[team], 1, "R15", slots[team] * roblox.CFrame.new(-6, -0.1, 0))
		npc.HumanoidRootPart.Anchored = true
		npc.Parent = ws
	end
	return game
end

-- Le Bief carries its own lighting scripts; Bueren Hill leaves lighting to the place, so only its preview has them
for _, m in { { id = "LiegeDuel", embed = true }, { id = "BuerenHill", embed = false } } do
	if not wanted(m.id) then continue end
	local generate = require("./src/" .. m.id)
	local map, stats = generate({ scripts = m.embed and scripts or nil }, R)
	local parts, lo, hi, counts = partList(map)
	local model, place = "build/" .. m.id .. ".rbxm", "build/" .. m.id .. "_Preview.rbxl"
	fs.writeFile("build/parts_" .. m.id .. ".json", serde.encode("json", parts))
	local roots = { map }
	if fs.isFile("src/MapData_" .. m.id .. ".luau") then
		local data = roblox.Instance.new("ModuleScript")
		data.Name = "MapData_" .. m.id
		data.Source = fs.readFile("src/MapData_" .. m.id .. ".luau")
		table.insert(roots, data)
	end
	fs.writeFile(model, roblox.serializeModel(roots))
	local lit = m.embed and map:Clone() or (generate({ scripts = scripts }, R))
	fs.writeFile(place, roblox.serializePlace(previewPlace(lit)))

	print(string.format("%s: %d parts (lights %d, signs %d)", m.id, stats.parts, stats.lights, stats.signs))
	for k, v in counts do print("  " .. k, v) end
	print(string.format("bounds x[%.1f, %.1f] y[%.1f, %.1f] z[%.1f, %.1f]", lo[1], hi[1], lo[2], hi[2], lo[3], hi[3]))
	print(string.format("rbxm %.0f KB, preview rbxl %.0f KB", #fs.readFile(model) / 1024, #fs.readFile(place) / 1024))
end
