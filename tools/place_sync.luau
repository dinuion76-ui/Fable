--[[
	Work on a Studio place from text files.

	lune run tools/place_sync extract <place.rbxl> <folder>
	    Writes every script in the place to <folder>/scripts/... as a .luau file
	    (.server.luau = Script, .client.luau = LocalScript or client Script, .luau = ModuleScript),
	    <folder>/manifest.json (which file is which script), and <folder>/tree.txt (an outline of the
	    whole place: every instance's class, attributes and tags, but not part positions).
	    The place file is only read.

	lune run tools/place_sync pack <place.rbxl> <folder> <out.rbxl>
	    Reads <place.rbxl>, replaces each script's source with its file from <folder>/scripts, and
	    writes the result to <out.rbxl>. The input place is never modified. Scripts whose file is
	    unchanged keep their source; scripts added to the folder are not created (add them in Studio).
]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local mode, placePath, dir, outPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (mode and placePath and dir) or (mode ~= "extract" and mode ~= "pack") or (mode == "pack" and not outPath) then
	error("usage: lune run tools/place_sync extract <place.rbxl> <folder>\n       lune run tools/place_sync pack <place.rbxl> <folder> <out.rbxl>")
end
if mode == "pack" and outPath == placePath then error("pack writes a new file; <out.rbxl> must differ from the input") end

local game = roblox.deserializePlace(fs.readFile(placePath))

-- A stable address for every instance: names from the DataModel down, with "~n" when siblings share a name.
local function address(inst)
	local parts = {}
	while inst and inst.ClassName ~= "DataModel" do
		local name = inst.Name
		local n, idx = 0, 0
		for _, sib in inst.Parent:GetChildren() do
			if sib.Name == name then
				n += 1
				if sib == inst then idx = n end
			end
		end
		table.insert(parts, 1, n > 1 and (name .. "~" .. idx) or name)
		inst = inst.Parent
	end
	return parts
end
local function safe(s)
	return (string.gsub(s, '[<>:"/\\|%?%*%c]', "_"))
end
local function suffix(s)
	if s.ClassName == "LocalScript" then return ".client.luau" end
	if s.ClassName == "Script" then
		local ok, rc = pcall(function() return s.RunContext end)
		if ok and rc == roblox.Enum.RunContext.Client then return ".client.luau" end
		return ".server.luau"
	end
	return ".luau"
end

local scripts = {}
for _, d in game:GetDescendants() do
	if d:IsA("LuaSourceContainer") then table.insert(scripts, d) end
end

if mode == "extract" then
	local manifest = {}
	for _, s in scripts do
		local addr = address(s)
		local segs = {}
		for i, a in addr do segs[i] = safe(a) end
		local file = "scripts/" .. table.concat(segs, "/") .. suffix(s)
		-- a script with children (e.g. a ModuleScript holding others) gets its own folder
		local folderPath = dir .. "/" .. string.match(file, "^(.*)/[^/]*$")
		fs.writeDir(folderPath)
		fs.writeFile(dir .. "/" .. file, s.Source)
		table.insert(manifest, { file = file, path = addr, class = s.ClassName })
	end
	table.sort(manifest, function(a, b) return a.file < b.file end)
	fs.writeFile(dir .. "/manifest.json", serde.encode("json", manifest, true))

	-- outline of the place
	local lines = {}
	local function walk(inst, depth)
		local bits = { string.rep("  ", depth) .. inst.Name .. " [" .. inst.ClassName .. "]" }
		local attrs = {}
		for k, v in inst:GetAttributes() do
			table.insert(attrs, k .. "=" .. tostring(v))
		end
		table.sort(attrs)
		if #attrs > 0 then table.insert(bits, "{" .. table.concat(attrs, ", ") .. "}") end
		local tags = inst:GetTags()
		if #tags > 0 then table.insert(bits, "#" .. table.concat(tags, " #")) end
		table.insert(lines, table.concat(bits, " "))
		local kids = inst:GetChildren()
		table.sort(kids, function(a, b) return a.Name < b.Name end)
		for _, c in kids do walk(c, depth + 1) end
	end
	local services = game:GetChildren()
	table.sort(services, function(a, b) return a.Name < b.Name end)
	for _, s in services do walk(s, 0) end
	fs.writeFile(dir .. "/tree.txt", table.concat(lines, "\n") .. "\n")
	print(string.format("extracted %d scripts and an outline of %d instances to %s", #scripts, #lines, dir))
else
	local manifest = serde.decode("json", fs.readFile(dir .. "/manifest.json"))
	local byAddr = {}
	for _, s in scripts do byAddr[table.concat(address(s), "\0")] = s end
	local changed, missing = 0, {}
	for _, m in manifest do
		local s = byAddr[table.concat(m.path, "\0")]
		local p = dir .. "/" .. m.file
		if not s then
			table.insert(missing, table.concat(m.path, "."))
		elseif fs.isFile(p) then
			local src = fs.readFile(p)
			if src ~= s.Source then
				s.Source = src
				changed += 1
				print("updated " .. table.concat(m.path, "."))
			end
		end
	end
	for _, m in missing do print("WARNING: no script at " .. m .. " in the place; skipped") end
	fs.writeFile(outPath, roblox.serializePlace(game))
	print(string.format("wrote %s with %d updated script(s); %s was not modified", outPath, changed, placePath))
end
