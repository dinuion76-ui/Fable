--!strict
-- Map rotation (server). Every Maps.Minutes the next map in Apache.Maps takes over; the mod panel can switch on demand
-- (ApacheServer calls Maps.change). Required once by ApacheServer, which starts it.
-- Workspace attributes the clients read: MapRoot (active map's Id), MapName, MapEndsAt (server time), and MapChanging
-- (the next map's name while the switch runs: screens fade to black and nobody can be hurt).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local List = require(ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Maps"))

local FADE = 0.6 -- the clients' fade to black (ApacheMapClock)
local SETTLE = 1.4 -- time for the new map to reach the clients before anyone can move

local Maps = { onSwap = nil :: (() -> ())? }
local store = ServerStorage:FindFirstChild("Maps") or Instance.new("Folder")
store.Name = "Maps"
store.Parent = ServerStorage

local current = 1
local busy = false

local function indexOf(id: any): number?
	for i, m in ipairs(List.List) do if m.Id == id then return i end end
	return nil
end
local function modelOf(id: string): Instance?
	return workspace:FindFirstChild(id) or store:FindFirstChild(id)
end
local function publish()
	local m = List.List[current]
	workspace:SetAttribute("MapRoot", m.Id)
	workspace:SetAttribute("MapName", m.Name)
	workspace:SetAttribute("MapEndsAt", workspace:GetServerTimeNow() + List.Minutes * 60)
end
-- exactly one map in Workspace (parented before MapRoot changes, so whoever reacts to the attribute finds it there)
local function activate(i: number)
	for j, m in ipairs(List.List) do
		local model = modelOf(m.Id)
		if model and j ~= i then model.Parent = store end
	end
	local model = modelOf(List.List[i].Id)
	if model then model.Parent = workspace end
	current = i
	publish()
end

-- a free spawn pad of the player's team on the active map
local function spawnFor(player: Player, used: { [Instance]: boolean }): CFrame?
	local model = workspace:FindFirstChild(List.List[current].Id)
	local pads = model and model:FindFirstChild("TeamSpawns")
	if not pads then return nil end
	local fallback: BasePart? = nil
	for _, p in ipairs(pads:GetChildren()) do
		if p:IsA("SpawnLocation") and (p.Neutral or p.TeamColor == player.TeamColor) then
			fallback = fallback or p
			if not used[p] then
				used[p] = true
				return p.CFrame + Vector3.new(0, 3, 0)
			end
		end
	end
	return fallback and fallback.CFrame + Vector3.new(0, 3, 0) or nil
end

-- puts one player on a random pad of their team (coming out of the tutorial), held still until the ground has reached them
function Maps.place(player: Player)
	local t0 = os.clock()
	while busy and os.clock() - t0 < 6 do task.wait(0.1) end
	local model = workspace:FindFirstChild(List.List[current].Id)
	local pads = model and model:FindFirstChild("TeamSpawns")
	local mine = {}
	for _, p in ipairs(pads and pads:GetChildren() or {}) do
		if p:IsA("SpawnLocation") and (p.Neutral or p.TeamColor == player.TeamColor) then table.insert(mine, p) end
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if #mine == 0 or not (char and root) then return end
	local cf = mine[math.random(1, #mine)].CFrame + Vector3.new(0, 3, 0)
	root.Anchored = true
	char:PivotTo(cf)
	pcall(function() player:RequestStreamAroundAsync(cf.Position, 5) end)
	task.wait(0.6)
	if root.Parent then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = false
	end
end

function Maps.list()
	local out = {}
	for i, m in ipairs(List.List) do table.insert(out, { id = m.Id, name = m.Name, active = i == current }) end
	return out
end

function Maps.change(id: any): (boolean, string)
	local i = indexOf(id)
	if not i then return false, "Unknown map" end
	if busy then return false, "Already changing map" end
	if i == current then return false, "Already on " .. List.List[i].Name end
	if not modelOf(List.List[i].Id) then return false, List.List[i].Name .. " is missing" end
	busy = true
	workspace:SetAttribute("MapChanging", List.List[i].Name)
	task.wait(FADE)
	-- hold everyone still while the floor is swapped out from under them
	local held: { { player: Player, char: Model, root: BasePart } } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("InTutorial") then continue end -- in their own yard, away from the map
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if char and hum and hum.Health > 0 and root then
			root.Anchored = true
			table.insert(held, { player = p, char = char, root = root })
		end
	end
	if Maps.onSwap then pcall(Maps.onSwap) end
	activate(i)
	local used: { [Instance]: boolean } = {}
	for _, h in ipairs(held) do
		local cf = spawnFor(h.player, used)
		if cf and h.char.Parent then
			h.char:PivotTo(cf)
			local hum = h.char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then hum.Health = hum.MaxHealth end
			task.spawn(function() pcall(function() h.player:RequestStreamAroundAsync(cf.Position, 5) end) end)
		end
	end
	task.wait(SETTLE)
	for _, h in ipairs(held) do
		if h.root.Parent then
			h.root.AssemblyLinearVelocity = Vector3.zero
			h.root.Anchored = false
		end
	end
	workspace:SetAttribute("MapChanging", nil)
	busy = false
	return true, "Now on " .. List.List[i].Name
end

function Maps.start()
	workspace:SetAttribute("MapChanging", nil)
	activate(1)
	task.spawn(function()
		while true do
			task.wait(0.25)
			if not busy and workspace:GetServerTimeNow() >= (workspace:GetAttribute("MapEndsAt") :: number) then
				local ok, why = Maps.change(List.List[current % #List.List + 1].Id)
				if not ok then
					warn("[ApacheMaps] couldn't rotate:", why)
					publish() -- stay here for another round
				end
			end
		end
	end)
end

return Maps
