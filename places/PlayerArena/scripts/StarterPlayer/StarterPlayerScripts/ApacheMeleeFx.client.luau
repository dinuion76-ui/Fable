-- What sets a blade hit apart from a knuckle hit (looks and sounds only; the rules are in ApacheServer, the numbers in
-- Config.Modes.Knife / Knuckles):
--   blade: a thin red stroke across the target and a few drops; someone bleeding leaves drops on the ground behind them
--   knuckles: an ink ring that bursts off the target; a wall slam stamps a big one on the wall
-- plus short notes when a weave opens a riposte and when a blade kill gives its rush.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Fx = Apache:WaitForChild("Remotes"):WaitForChild("Fx") :: RemoteEvent
local UI = nil
task.defer(function() UI = require(script.Parent:WaitForChild("ApacheUI")) end)

local CRIMSON, RED_DARK, BRASS, INK, DENIM = Color3.fromRGB(226, 26, 52), Color3.fromRGB(132, 14, 26), Color3.fromRGB(201, 162, 74), Color3.fromRGB(14, 11, 12), Color3.fromRGB(141, 176, 218)
local ENSO, STROKE = "rbxassetid://123220881648275", "rbxassetid://101997380521729" -- the HUD's brush circle and brush stroke
local FAR = 160 -- studs from the camera: nothing is drawn beyond this
local rng = Random.new()

local function part(size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.SmoothPlastic
	if shape then p.Shape = shape end
	p.Parent = workspace
	return p
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out), props):Play()
end
local function sound(id: string, at: Vector3, vol: number, speed: number)
	local holder = part(Vector3.one * 0.1, CFrame.new(at), INK)
	holder.Transparency = 1
	local s = Instance.new("Sound")
	s.SoundId, s.Volume, s.PlaybackSpeed, s.RollOffMaxDistance = id, vol, speed, 120
	s.Parent = holder
	s:Play()
	Debris:AddItem(holder, 3)
end
local function near(pos: Vector3): boolean return (camera.CFrame.Position - pos).Magnitude < FAR end
-- falling drops (a burst, then gone)
local function drops(pos: Vector3, count: number, color: Color3, speed: number, size: number)
	local a = part(Vector3.one * 0.1, CFrame.new(pos), INK)
	a.Transparency = 1
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission, pe.LightInfluence = 0, 0.6
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 0.4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.35, 0.6)
	pe.Speed = NumberRange.new(speed * 0.4, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -46, 0)
	pe.Enabled = false
	pe.Parent = a
	pe:Emit(count)
	Debris:AddItem(a, 0.8)
end
-- the brush circle as a flat picture: facing the camera, or lying against a surface
local function ring(cf: CFrame, color: Color3, from: number, to: number, life: number)
	local p = part(Vector3.new(from, from, 0.05), cf * CFrame.Angles(0, 0, rng:NextNumber(0, math.pi * 2)), INK)
	p.Transparency = 1
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local d = Instance.new("Decal")
		d.Texture, d.Color3, d.Face = ENSO, color, face
		d.Parent = p
		tween(d, life, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	tween(p, life, { Size = Vector3.new(to, to, 0.05) })
	Debris:AddItem(p, life + 0.05)
end

-- the first hit of the session shouldn't wait for its picture
task.spawn(function()
	local list = {}
	for _, id in ipairs({ ENSO, STROKE }) do
		local d = Instance.new("Decal")
		d.Texture = id
		table.insert(list, d)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end)

-- a red stroke across the target, at a new angle each time
local function slash(pos: Vector3, crit: boolean)
	local len = crit and 8 or 5.5
	local face = CFrame.lookAt(pos, camera.CFrame.Position) * CFrame.Angles(0, 0, rng:NextNumber(0.35, 1.0) * (rng:NextInteger(0, 1) == 0 and 1 or -1)) * CFrame.new(0, 0, -1.2)
	for i, h in ipairs(crit and { 1.0, 0.55 } or { 0.6 }) do
		local p = part(Vector3.new(len * 0.3, h, 0.04), face * CFrame.new(0, i == 2 and 0.7 or 0, 0) * CFrame.Angles(0, 0, i == 2 and 0.06 or 0), INK)
		p.Transparency = 1
		for _, side in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local d = Instance.new("Decal")
			d.Texture, d.Color3, d.Face = STROKE, CRIMSON, side
			d.Parent = p
			task.delay(0.12, function() tween(d, 0.26, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In) end)
		end
		tween(p, 0.12, { Size = Vector3.new(len, h, 0.04) })
		Debris:AddItem(p, 0.4)
	end
	drops(pos, crit and 16 or 7, RED_DARK, crit and 16 or 11, 0.2)
end
local function punch(pos: Vector3, crit: boolean)
	local face = CFrame.lookAt(pos, camera.CFrame.Position) * CFrame.new(0, 0, -1.3)
	ring(face, crit and CRIMSON or BRASS, 1.5, crit and 10 or 5.5, crit and 0.42 or 0.28)
	if crit then ring(face, INK, 1, 7, 0.34) end
end

Fx.OnClientEvent:Connect(function(data)
	local kind = data.kind
	if kind == "Hit" then
		if typeof(data.pos) ~= "Vector3" or not near(data.pos) then return end
		if data.dot then -- a tick of bleeding
			drops(data.pos, 5, RED_DARK, 6, 0.17)
			if data.killed and data.attacker == player and UI and UI.killMarker then UI.killMarker() end
		elseif data.blocked then
			return
		elseif data.mode == "Knife" then
			slash(data.pos, data.crit)
		elseif data.mode == "Knuckles" then
			punch(data.pos, data.crit)
		end
	elseif kind == "WallSlam" then
		if not near(data.pos) then return end
		local n: Vector3 = data.normal
		local on = CFrame.lookAt(data.pos + n * 0.08, data.pos + n)
		ring(on, INK, 3, 13, 1.3)
		ring(on, CRIMSON, 2, 9, 0.6)
		drops(data.pos + n * 0.6, 22, Color3.fromRGB(150, 138, 122), 20, 0.4) -- dust off the wall
		sound(Config.Sounds.Finisher, data.pos, 0.9, 0.62)
		sound(Config.Sounds.PunchHit, data.pos, 0.8, 0.7)
		if data.attacker == player and UI then UI.notify("Wall slam · stunned", BRASS) end
	elseif kind == "BladeRush" then
		if UI then UI.notify("Blade rush", DENIM) end
		local c = player.Character
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r then sound(Config.Sounds.Dash, r.Position, 0.5, 1.2) end
	end
end)

-- a weave that slipped a hit: the next slash is a backstab
local function watch(char: Model)
	char:GetAttributeChangedSignal("Riposte"):Connect(function()
		if not char:GetAttribute("Riposte") or char:GetAttribute("ApacheMode") ~= "Knife" then return end
		if UI then UI.notify("Strike now · counts as a backstab", DENIM) end
		local r = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r then sound(Config.Sounds.KnifeOpen, r.Position, 0.5, 1.5) end
	end)
end
player.CharacterAdded:Connect(watch)
if player.Character then watch(player.Character) end

-- drops on the ground behind whoever is bleeding, gone after a few seconds
local last: { [Model]: Vector3 } = {}
local count = 0
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function leave(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not near(root.Position) then return end
	local was = last[char]
	if (was and (was - root.Position).Magnitude < 1.1) or count > 70 then return end
	last[char] = root.Position
	groundParams.FilterDescendantsInstances = { char }
	local at = root.Position + Vector3.new(rng:NextNumber(-0.7, 0.7), 0, rng:NextNumber(-0.7, 0.7))
	local hit = workspace:Raycast(at, Vector3.new(0, -7, 0), groundParams)
	if not hit then return end
	local w = rng:NextNumber(0.35, 0.95)
	local lay = CFrame.lookAt(hit.Position + hit.Normal * 0.03, hit.Position + hit.Normal) * CFrame.Angles(0, math.pi / 2, 0)
	local p = part(Vector3.new(0.05, w * 0.4, w * 0.4), lay, RED_DARK, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	count += 1
	tween(p, 0.15, { Size = Vector3.new(0.05, w, w * rng:NextNumber(0.7, 1)) })
	task.delay(4, function() tween(p, 1.5, { Transparency = 1 }, Enum.EasingStyle.Quad) end)
	task.delay(5.6, function() p:Destroy(); count -= 1 end)
end
task.spawn(function()
	while true do
		task.wait(0.12)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and p.Character:GetAttribute("Bleeding") then leave(p.Character) end
		end
		for _, n in ipairs(CollectionService:GetTagged("ApacheNPC")) do
			if n:GetAttribute("Bleeding") then leave(n) end
		end
		for c in pairs(last) do if not c.Parent or not c:GetAttribute("Bleeding") then last[c] = nil end end
	end
end)
