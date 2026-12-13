--!strict
-- Client-side render budget for the Liège map.
-- The map has ~500 PointLights (lamps, windows, interiors); every enabled light costs the renderer each frame even
-- when it lights nothing on screen. Only the nearest few near the camera stay on.
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local RANGE = 130 -- studs from the camera
local MAX_ON = 28 -- nearest lights kept enabled
local PERIOD = 0.25

local camera = workspace.CurrentCamera
local lights: { [Light]: boolean } = {} -- light -> designer's original Enabled
local function add(d: Instance)
	if d:IsA("Light") and lights[d] == nil then
		lights[d] = d.Enabled
		d.Enabled = false
	end
end
-- the active map (workspace.MapRoot); the rotation swaps it for another one
local conns: { RBXScriptConnection } = {}
local function watch()
	local id = workspace:GetAttribute("MapRoot") or "Liege"
	local map = workspace:WaitForChild(id, 30)
	if not map or id ~= (workspace:GetAttribute("MapRoot") or "Liege") then return end
	for _, c in ipairs(conns) do c:Disconnect() end
	table.clear(conns)
	table.clear(lights)
	for _, d in ipairs(map:GetDescendants()) do add(d) end
	table.insert(conns, map.DescendantAdded:Connect(add)) -- streaming brings parts in and out
	table.insert(conns, map.DescendantRemoving:Connect(function(d) if d:IsA("Light") then lights[d] = nil end end))
end
workspace:GetAttributeChangedSignal("MapRoot"):Connect(watch)
task.spawn(watch)

-- street lamps follow the ambience (lit at dusk / night, out in daylight: workspace.LiegeAmbience.LampsOn)
local ambience = workspace:FindFirstChild("LiegeAmbience")
local function lampsOn(): boolean
	return not ambience or ambience:GetAttribute("LampsOn") ~= false
end
local function isLamp(l: Light): boolean
	local p = l.Parent
	return p ~= nil and CollectionService:HasTag(p, "LiegeLamp")
end

local acc = 0
local scratch: { { light: Light, d: number } } = {}
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < PERIOD then return end
	acc = 0
	local cam = camera.CFrame.Position
	table.clear(scratch)
	local lit = lampsOn()
	for l, original in pairs(lights) do
		local wanted = if isLamp(l) then lit else original
		local p = l.Parent
		if wanted and p and p:IsA("BasePart") then
			local d = (p.Position - cam).Magnitude
			if d <= RANGE then table.insert(scratch, { light = l, d = d }) elseif l.Enabled then l.Enabled = false end
		elseif l.Enabled then
			l.Enabled = false
		end
	end
	table.sort(scratch, function(a, b) return a.d < b.d end)
	for i, e in ipairs(scratch) do
		local on = i <= MAX_ON
		if e.light.Enabled ~= on then e.light.Enabled = on end
	end
end)
