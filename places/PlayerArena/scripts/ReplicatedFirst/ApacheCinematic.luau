-- The title cinematic: the Apache unfolds and fires, folds up and punches, then flips the blade out and cuts.
-- The gun is the real weapon (ReplicatedFirst.ApacheProp, one sub-model per moving part) in a ViewportFrame; muzzle flash,
-- smoke, impacts and cuts are brush strokes drawn over it. Everything is a function of time: edit TRACKS (what moves) and
-- EVENTS (sound / flashes) below. Used by ReplicatedFirst.ApacheIntro.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Cinematic = {}
Cinematic.Length = 8.1 -- seconds until the gun rests above the title
Cinematic.TitleAt = 7.02 -- the last cut reveals the title

local hex = Color3.fromHex
local BONE, CRIMSON, BRASS, BLACK = hex("#F0EBE1"), hex("#D21F3C"), hex("#C9A24A"), hex("#060607")
local IMG = { bar = "rbxassetid://101997380521729", enso = "rbxassetid://123220881648275", glow = "rbxassetid://119845067831675" }
local FOV = 30
local TAN = math.tan(math.rad(FOV / 2))

---------------------------------------------------------------- tracks
-- Each track: { time, value, ease from the previous key }. Eases: l linear, o out, i in, s smooth, b overshoot, x hard out.
-- x, y = studs from the middle of the screen, d = distance; ry = turn (0 = side on, barrel right; 90 = rings at the viewer),
-- rz = screen roll (+ = barrel up), rx = tilt. blade / trigger / hammer / rings = hinge degrees, cyl = cylinder.
local EASE = {
	l = function(u) return u end,
	o = function(u) return 1 - (1 - u) ^ 3 end,
	i = function(u) return u * u * u end,
	s = function(u) return u * u * (3 - 2 * u) end,
	x = function(u) return 1 - (1 - u) ^ 5 end,
	b = function(u) local c = 1.9; return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2 end,
}
local SHOTS = { 2.0, 2.38, 2.76 }
local HITS = { 3.98, 4.38, 5.0 }
local CUTS = { 6.2, 6.6, 7.02 }
local TRACKS = {
	x = { { 0, 0.16 }, { 1.1, 0.02, "s" }, { 1.6, 0.08, "o" }, { 3.1, 0.08 }, { 3.5, 0, "s" },
		{ 3.8, -1.1, "s" }, { 3.98, 0, "i" }, { 4.2, 1.1, "s" }, { 4.38, 0, "i" }, { 4.82, 0, "s" }, { 5.0, 0 }, { 5.5, -0.05, "s" },
		{ 6.02, -0.75, "s" }, { 6.2, -0.55, "i" }, { 6.42, -0.55 }, { 6.6, -0.8, "i" }, { 6.8, -2.6, "s" }, { 7.02, 2.4, "l" }, { 7.03, 0 } },
	y = { { 0, 0.02 }, { 1.1, 0.06, "s" }, { 1.6, 0.06, "o" }, { 3.1, 0.06 }, { 3.5, 0, "s" },
		{ 3.8, -0.4, "s" }, { 3.98, 0, "i" }, { 4.2, -0.15, "s" }, { 4.38, 0, "i" }, { 4.82, -0.4, "s" }, { 5.0, 0, "i" }, { 5.5, 0.2, "s" },
		{ 6.02, -0.45, "s" }, { 6.2, 0.15, "i" }, { 6.42, 0.2, "o" }, { 6.6, -0.45, "i" }, { 6.8, 0.12, "s" }, { 7.02, -0.05, "l" }, { 7.03, 2.1 }, { 7.18, 2.1 }, { 7.95, 0.33, "b" } },
	d = { { 0, 1.35 }, { 1.1, 1.75, "s" }, { 1.6, 3.55, "o" }, { 3.1, 3.4, "s" }, { 3.5, 3.6, "s" },
		{ 3.8, 4.4, "s" }, { 3.98, 2.2, "i" }, { 4.2, 4.4, "s" }, { 4.38, 2.1, "i" }, { 4.82, 5.4, "s" }, { 5.0, 1.65, "i" }, { 5.5, 3.2, "o" },
		{ 6.02, 3.3, "s" }, { 6.6, 3.2 }, { 6.8, 2.6 }, { 7.02, 2.1 }, { 7.03, 3.9 } },
	ry = { { 0, 34 }, { 1.1, 12, "s" }, { 1.6, 0, "o" }, { 3.1, 0 }, { 3.5, 18, "s" }, { 3.8, 38, "s" }, { 3.98, 20, "i" }, { 4.2, -38, "s" },
		{ 4.38, -22, "i" }, { 4.82, 10, "s" }, { 5.0, -5, "i" }, { 5.45, 0, "s" }, { 6.02, 10, "s" }, { 6.2, -12, "i" }, { 6.6, 12, "s" }, { 7.02, 0 }, { 7.95, 14, "s" } },
	rz = { { 0, -9 }, { 1.1, 0, "s" }, { 3.12, 0 }, { 3.55, -360, "s" }, { 3.56, 0 }, { 3.8, -24, "s" }, { 3.98, 10, "i" }, { 4.2, 24, "s" }, { 4.38, -11, "i" }, { 4.82, -10, "s" }, { 5.0, 2, "i" },
		{ 5.45, 0, "s" }, { 5.7, 8, "b" }, { 6.02, 88, "s" }, { 6.2, -38, "i" }, { 6.42, -48, "o" }, { 6.6, 78, "i" }, { 6.8, 20, "s" }, { 7.02, -14, "l" }, { 7.03, 120 }, { 7.18, 120 }, { 7.95, 7, "b" } },
	-- negative rx brings the folded rings' bumps round to the viewer: that face lands the punches
	rx = { { 0, 14 }, { 1.1, 4, "s" }, { 1.6, 0, "s" }, { 3.1, 0 }, { 3.5, -24, "s" }, { 3.8, -16, "s" }, { 3.98, -50, "i" }, { 4.2, -16, "s" }, { 4.38, -50, "i" }, { 4.82, -24, "s" }, { 5.0, -60, "i" }, { 5.45, 0, "s" } },
	-- what x / y / d place: fist 1 = the middle of the folded rings, focus 1 = the hand on the open grip, both 0 = the gun's middle
	fist = { { 0, 0 }, { 3.1, 0 }, { 3.5, 1, "s" }, { 5.05, 1 }, { 5.45, 0, "s" } },
	focus = { { 0, 0 }, { 5.75, 0 }, { 6.02, 1, "s" }, { 6.62, 1 }, { 6.8, 0, "s" } },
	blade = { { 0, -178 }, { 5.5, -178 }, { 5.72, 0, "b" } },
	rings = { { 0, 112 }, { 1.12, 112 }, { 1.4, 0, "b" }, { 3.16, 0 }, { 3.44, 112, "o" }, { 5.16, 112 }, { 5.42, 0, "o" } },
	trigger = { { 0, 80 }, { 1.42, 80 }, { 1.6, 0, "b" }, { 3.1, 0 }, { 3.24, 80, "o" } },
	hammer = { { 0, 0 }, { 1.68, 0 }, { 1.76, 28, "o" }, { 3.1, 28 }, { 3.2, 0, "o" } },
}
local function sample(tr: any, t: number): number
	local n = #tr
	if t <= tr[1][1] then return tr[1][2] end
	for i = 2, n do
		local k = tr[i]
		if t < k[1] then
			local p = tr[i - 1]
			return p[2] + (k[2] - p[2]) * EASE[k[3] or "s"]((t - p[1]) / (k[1] - p[1]))
		end
	end
	return tr[n][2]
end

local function new(class: string, props: any): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	o.Parent = props.Parent
	return o
end
local function tween(o: Instance, t: number, props: any, style: any?, dir: any?, delay: number?)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out, 0, false, delay or 0), props):Play()
end
local function img(id: string, props: any): ImageLabel
	props.BackgroundTransparency = 1
	props.Image = id
	props.AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5)
	return new("ImageLabel", props)
end

-- The weapon was modelled lying over (27.8 deg about its barrel) and nose-down (6.5 deg); same numbers as Config.WeaponAxis. Everything here works on the upright gun, so the
-- hinges turn square to the plate and the blade, trigger and rings fold flat against it, and the cylinder spins true.
local ROLL = CFrame.Angles(0, 0, math.rad(27.8)) * CFrame.Angles(math.rad(-6.5), 0, 0)
local PINS = { Trigger = Vector3.new(0.083, -0.2193, 0.1459) } -- turns on its screw (the motor's own pivot is a little off it)
local PIVOT = CFrame.new(0, -0.221, 0.176) -- the point of the gun the tracks move (fist and focus 0)
local HAND = CFrame.new(0, -0.529, 0.665) -- focus 1
local FIST = CFrame.new(0, -0.452, -0.011) -- fist 1
local SIDE = CFrame.Angles(0, math.rad(-90), 0)
-- MUZZLE: the gun has no long barrel, shots leave through the hole at the top front of the frame (the bar under it is the blade's hinge)
local MUZZLE, TIP, RINGS = Vector3.new(0, 0.078, -0.27), Vector3.new(-0.064, -0.081, -1.056), Vector3.new(0, -0.62, -0.03) -- RINGS: folded

---------------------------------------------------------------- build
-- parent: a full-screen Frame. sounds: { Name = assetId }. Returns the stage object.
function Cinematic.build(parent: GuiObject, prop: Model, sounds: { [string]: string })
	local self: any = { t = 0, fired = {}, shake = 0, quiet = false, pose = {}, idle = nil }
	local stage = new("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = parent })
	self.stage = stage
	self.glow = img(IMG.glow, { Name = "Glow", Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.25, 1.5), ImageColor3 = CRIMSON, ImageTransparency = 1, Parent = stage })
	self.enso = img(IMG.enso, { Name = "Enso", Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.86), SizeConstraint = Enum.SizeConstraint.RelativeYY, ImageColor3 = CRIMSON,
		ImageTransparency = 1, ZIndex = 2, Parent = stage })
	local back = new("Frame", { Name = "Back", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = stage }) -- brushwork behind the gun
	local v = new("ViewportFrame", { Name = "Gun", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Ambient = Color3.fromRGB(120, 112, 110),
		LightColor = Color3.fromRGB(255, 232, 212), LightDirection = Vector3.new(-0.5, -1, -0.8), ImageColor3 = Color3.new(0, 0, 0), Parent = stage })
	v.CurrentCamera = new("Camera", { FieldOfView = FOV, CFrame = CFrame.identity, Parent = v })
	local wm = new("WorldModel", { Parent = v })
	local front = new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = stage }) -- brushwork over it
	self.view = v

	-- flatten the prop: per part its group and its offset from that group's hinge
	local parts, info = {}, {}
	for _, g in ipairs(prop:GetChildren()) do
		local pin = PINS[g.Name] or (g:GetAttribute("Hinge") or CFrame.identity).Position
		local hinge = CFrame.new(ROLL:PointToObjectSpace(pin))
		for _, p in ipairs(g:GetChildren()) do
			local c = p:Clone()
			c.Parent = wm
			table.insert(parts, c)
			table.insert(info, { group = g.Name, hinge = hinge, rel = hinge:ToObjectSpace(ROLL:ToObjectSpace(p.CFrame)) })
		end
	end
	self.parts = parts

	local clips: { [string]: Sound } = {}
	for name, id in pairs(sounds) do clips[name] = new("Sound", { Name = name, SoundId = id, Parent = stage }) end
	self.clips = clips
	local function play(name: string, vol: number, speed: number?)
		local s = clips[name]
		if not s or self.quiet then return end
		local c = s:Clone()
		c.Volume = vol
		c.PlaybackSpeed = speed or 1
		c.Parent = stage
		c:Play()
		Debris:AddItem(c, 5)
	end
	self.play = play

	local gunCF, pivot = CFrame.new(0, 0, -3), PIVOT
	local function screenAt(p: Vector3): UDim2 -- a point on the gun -> its place on screen
		local w = gunCF * (pivot:PointToObjectSpace(p))
		local z = math.max(-w.Z, 0.2)
		local s = v.AbsoluteSize
		local asp = s.X / math.max(s.Y, 1)
		return UDim2.fromScale(0.5 + w.X / (z * TAN * 2 * asp), 0.5 - w.Y / (z * TAN * 2))
	end

	---------------------------------------------------------------- brush effects (sizes in fractions of the screen height)
	local function h(f: number): number return f * math.max(v.AbsoluteSize.Y, 1) end
	local function flash(color: Color3, from: number, t: number)
		local f = new("Frame", { Size = UDim2.fromScale(1.2, 1.2), Position = UDim2.fromScale(-0.1, -0.1), BackgroundColor3 = color, BackgroundTransparency = from, BorderSizePixel = 0, ZIndex = 9, Parent = front })
		tween(f, t, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		Debris:AddItem(f, t)
	end
	local function rays(at: UDim2, color: Color3, n: number, reach: number, thick: number, where: Instance)
		local a0 = math.random() * 360
		for i = 1, n do
			local a = a0 + i / n * 360 + math.random(-9, 9)
			local dx, dy = math.cos(math.rad(a)), math.sin(math.rad(a))
			local r = img(IMG.bar, { Position = at + UDim2.fromOffset(dx * h(0.05), dy * h(0.05)), Size = UDim2.fromOffset(h(0.06), h(thick)), Rotation = a, ImageColor3 = color, ZIndex = 6, Parent = where })
			local far = reach * (0.75 + math.random() * 0.5)
			tween(r, 0.45, { Position = at + UDim2.fromOffset(dx * h(far), dy * h(far)), Size = UDim2.fromOffset(h(far * 0.75), h(thick * 0.5)), ImageTransparency = 1 })
			Debris:AddItem(r, 0.5)
		end
	end
	local function shot(i: number)
		local at = screenAt(MUZZLE)
		play("Shot", 0.6, 0.96 + i * 0.03)
		self.shake = 1
		flash(BONE, 0.72, 0.12)
		local g = img(IMG.glow, { Position = at + UDim2.fromOffset(h(0.06), 0), Size = UDim2.fromOffset(h(0.75), h(0.6)), ImageColor3 = hex("#FFB45A"), ZIndex = 5, Parent = front })
		tween(g, 0.16, { ImageTransparency = 1, Size = UDim2.fromOffset(h(0.95), h(0.7)) }, Enum.EasingStyle.Quad)
		Debris:AddItem(g, 0.2)
		-- tongue of flame, side jets from the cylinder gap, the bullet's streak
		local f = img(IMG.bar, { AnchorPoint = Vector2.new(0, 0.5), Position = at, Size = UDim2.fromOffset(h(0.12), h(0.11)), ImageColor3 = hex("#FFE9B8"), ZIndex = 7, Parent = front })
		tween(f, 0.13, { Size = UDim2.fromOffset(h(0.38), h(0.03)), ImageTransparency = 1 })
		Debris:AddItem(f, 0.15)
		for _, a in ipairs({ -38, 38 }) do
			local j = img(IMG.bar, { Position = at + UDim2.fromOffset(h(0.05), h(a > 0 and 0.04 or -0.04)), Size = UDim2.fromOffset(h(0.14), h(0.035)), Rotation = a, ImageColor3 = hex("#FF9A3C"), ZIndex = 6, Parent = front })
			tween(j, 0.12, { ImageTransparency = 1, Size = UDim2.fromOffset(h(0.2), h(0.01)) })
			Debris:AddItem(j, 0.15)
		end
		local s = img(IMG.bar, { AnchorPoint = Vector2.new(0, 0.5), Position = at + UDim2.fromOffset(h(0.1), 0), Size = UDim2.new(1, 0, 0, h(0.022)), ImageColor3 = CRIMSON, ZIndex = 6, Parent = front })
		tween(s, 0.4, { Size = UDim2.new(1, 0, 0, h(0.004)), Position = at + UDim2.fromOffset(h(0.5), 0), ImageTransparency = 1 })
		Debris:AddItem(s, 0.45)
		for k = 1, 3 do -- smoke
			local m = img(IMG.glow, { Position = at + UDim2.fromOffset(h(0.04 * k), 0), Size = UDim2.fromOffset(h(0.12), h(0.12)), ImageColor3 = hex("#8A8580"), ImageTransparency = 0.45, ZIndex = 5, Parent = front })
			tween(m, 1.1 + k * 0.15, { Position = at + UDim2.fromOffset(h(0.07 * k + 0.05), -h(0.1 + 0.04 * k)), Size = UDim2.fromOffset(h(0.34), h(0.34)), ImageTransparency = 1 }, Enum.EasingStyle.Quad)
			Debris:AddItem(m, 1.7)
		end
	end
	local function hit(i: number)
		local last = i == #HITS
		local at = screenAt(RINGS)
		play(last and "Finisher" or "PunchHit", last and 0.9 or 0.7, last and 1 or 0.95 + i * 0.06)
		self.shake = last and 2.2 or 1.2
		flash(last and CRIMSON or BONE, last and 0.25 or 0.7, last and 0.4 or 0.15)
		rays(at, last and BONE or BRASS, last and 18 or 11, last and 0.95 or 0.5, last and 0.05 or 0.032, back)
		local e = img(IMG.enso, { Position = at, Size = UDim2.fromOffset(h(0.15), h(0.15)), Rotation = math.random(0, 360), ImageColor3 = last and CRIMSON or BRASS, ZIndex = 5, Parent = back })
		local z = h(last and 1.5 or 0.75)
		tween(e, last and 0.7 or 0.45, { Size = UDim2.fromOffset(z, z), ImageTransparency = 1 })
		Debris:AddItem(e, 0.8)
	end
	local function cut(i: number)
		local last = i == #CUTS
		play(i == 2 and "SlashAlt" or "Slash", last and 0.9 or 0.65, last and 0.85 or 1.05)
		self.shake = last and 1.6 or 0.8
		if last then flash(BONE, 0.35, 0.3) end
		local rot = ({ 38, -40, -2 })[i]
		for k, c in ipairs({ CRIMSON, BONE }) do
			local b = img(IMG.bar, { Position = UDim2.fromScale(0.5, last and 0.53 or 0.5), Size = UDim2.new(last and 1.5 or 0.95, 0, k == 1 and (last and 0.2 or 0.15) or 0.016, 0), Rotation = rot,
				ImageColor3 = c, ZIndex = 5 + k, Parent = k == 1 and back or front })
			local g = new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.42, 0), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }),
				Rotation = i == 2 and 180 or 0, Offset = Vector2.new(i == 2 and 0.6 or -0.6, 0), Parent = b })
			tween(g, 0.16, { Offset = Vector2.new(i == 2 and -0.6 or 0.6, 0) }, Enum.EasingStyle.Quad)
			tween(b, 0.5, { ImageTransparency = 1, Size = UDim2.new(b.Size.X.Scale, 0, b.Size.Y.Scale * 0.3, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, k == 1 and 0.16 or 0.02)
			Debris:AddItem(b, 0.75)
		end
	end
	local function glint()
		local at = screenAt(TIP)
		for _, a in ipairs({ 0, 90 }) do
			local b = img(IMG.bar, { Position = at, Size = UDim2.fromOffset(h(0.02), h(0.012)), Rotation = a + 20, ImageColor3 = BONE, ZIndex = 7, Parent = front })
			tween(b, 0.16, { Size = UDim2.fromOffset(h(0.34), h(0.016)), Rotation = a + 50 })
			tween(b, 0.25, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0.14)
			Debris:AddItem(b, 0.45)
		end
	end

	local EVENTS = {
		{ 0.05, function() play("Draw", 0.5, 0.7) end },
		{ 1.14, function() play("KnuckleGrip", 0.8, 0.9) end }, -- rings swing open
		{ 1.46, function() play("ModeClick", 0.7, 1.15) end }, -- trigger drops
		{ 1.68, function() play("GunCock", 0.8, 1) end },
		{ 3.1, function() play("ModeClick", 0.7, 0.95) end }, -- folds away
		{ 3.36, function() play("KnuckleGrip", 0.8, 1) end }, -- rings under the frame
		{ 5.2, function() play("KnuckleGrip", 0.6, 1.15) end },
		{ 3.82, function() play("Punch", 0.6, 1.05) end }, { 4.22, function() play("Punch", 0.6, 1.15) end }, { 4.8, function() play("Punch", 0.8, 0.85) end },
		{ 5.52, function() play("KnifeOpen", 0.9, 1.05) end }, { 5.71, glint },
	}
	for i, t in ipairs(SHOTS) do
		table.insert(EVENTS, { t, function() shot(i) end })
		table.insert(EVENTS, { t + 0.16, function() play("Recock", 0.35, 1.1) end })
	end
	for i, t in ipairs(HITS) do table.insert(EVENTS, { t, function() hit(i) end }) end
	for i, t in ipairs(CUTS) do table.insert(EVENTS, { t - 0.1, function() cut(i) end }) end

	---------------------------------------------------------------- per frame
	local cfs = table.create(#parts)
	local function place(p: any)
		local s = v.AbsoluteSize
		local fit = math.max(1, 1.55 / (s.X / math.max(s.Y, 1))) -- narrow screens stand further back
		gunCF = CFrame.new(p.x * math.min(1, 1 / fit + 0.2), p.y, -p.d * fit) * CFrame.Angles(0, 0, math.rad(p.rz)) * CFrame.Angles(0, math.rad(p.ry), 0) * CFrame.Angles(math.rad(p.rx), 0, 0) * SIDE
		pivot = PIVOT:Lerp(FIST, p.fist):Lerp(HAND, p.focus)
		local root = gunCF * pivot:Inverse()
		local turn = { Handle = CFrame.identity, Cylinder = CFrame.Angles(0, 0, math.rad(p.cyl)), Hammer = CFrame.Angles(math.rad(p.hammer), 0, 0), Trigger = CFrame.Angles(math.rad(p.trigger), 0, 0),
			Knuckles = CFrame.Angles(math.rad(p.rings), 0, 0), Blade = CFrame.Angles(math.rad(p.blade), 0, 0) }
		for i, n in ipairs(info) do cfs[i] = root * n.hinge * turn[n.group] * n.rel end
		wm:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- the pose at time t of the cinematic (no effects): also handy for checking a single frame
	function self.poseAt(t: number): any
		local p = { cyl = 0 }
		for name, tr in pairs(TRACKS) do p[name] = sample(tr, t) end
		for _, s in ipairs(SHOTS) do -- recoil, hammer fall, trigger squeeze and the cylinder's sixth of a turn
			local e = t - s
			if e >= 0 then p.cyl -= 60 * EASE.o(math.clamp((e - 0.1) / 0.12, 0, 1)) end
			if e >= 0 and e < 0.38 then
				local k = e < 0.045 and e / 0.045 or math.exp(-(e - 0.045) * 11)
				p.rz += 17 * k
				p.x -= 0.1 * k
				p.hammer = 28 * EASE.o(math.clamp((e - 0.08) / 0.14, 0, 1))
			end
			if e > -0.08 and e < 0.1 then p.trigger = -16 * (1 - math.abs(e - 0.01) / 0.09) end
		end
		return p
	end
	local function light(a: number) v.ImageColor3 = Color3.new(a, a, a) end
	function self.step(dt: number)
		if self.idle then
			-- resting above the title: sways, and works through its three shapes
			local it = self.idle
			it.t += dt
			local shapes = { { blade = 0, rings = 0, trigger = 80, hammer = 0 }, { blade = -178, rings = 0, trigger = 0, hammer = 28 }, { blade = -178, rings = 112, trigger = 80, hammer = 0 } }
			local to = it.force or shapes[math.floor(it.t / 4.5) % 3 + 1]
			for k, goal in pairs(to) do
				local s = it.s[k]
				s.v += ((goal - s.x) * 190 - s.v * (k == "rings" and 27 or 17)) * math.min(dt, 1 / 40)
				s.x += s.v * math.min(dt, 1 / 40)
				self.p[k] = s.x
			end
			local e = EASE.s(math.clamp(it.t / 1.5, 0, 1)) -- eases into the sway from wherever the cinematic left it
			self.p.ry = 14 * (1 - e) + math.sin(it.t * 0.6 + 0.6) * 22 * e
			self.p.rz = 7 + math.sin(it.t * 0.9) * 2 * e + (it.kick or 0) * 16
			self.p.y = 0.33 + math.sin(it.t * 1.1) * 0.025 * e
			it.kick = (it.kick or 0) * math.exp(-9 * dt)
			place(self.p)
		else
			self.t += dt
			local t = self.t
			self.p = self.poseAt(t)
			place(self.p)
			for i, ev in ipairs(EVENTS) do
				if t >= ev[1] and not self.fired[i] then self.fired[i] = true; ev[2]() end
			end
			local a = math.clamp(t / 0.9, 0, 1)
			light(a)
			self.glow.ImageTransparency = 1 - 0.36 * a
			self.enso.ImageTransparency = 1 - 0.28 * math.clamp((t - 1) / 0.6, 0, 1)
			if t >= Cinematic.Length then self.rest() end
		end
		self.enso.Rotation -= dt * 5
		self.shake *= math.exp(-9 * dt)
		local k = self.shake * h(0.012)
		stage.Position = UDim2.new(0.5, (math.random() - 0.5) * 2 * k, 0.5, (math.random() - 0.5) * 2 * k)
	end
	-- jump to the resting pose (the end of the cinematic, or a skip)
	function self.rest()
		if self.idle then return end
		self.t = Cinematic.Length
		self.p = self.poseAt(Cinematic.Length)
		light(1)
		self.glow.ImageTransparency = 0.64
		self.enso.ImageTransparency = 0.72
		local s = {}
		for _, k in ipairs({ "blade", "rings", "trigger", "hammer" }) do s[k] = { x = self.p[k], v = 0 } end
		self.idle = { t = 0, s = s }
	end
	-- PLAY was pressed: snaps into the revolver and fires once
	function self.salute()
		self.rest()
		self.idle.force = { blade = -178, rings = 0, trigger = 0, hammer = 0 }
		task.delay(0.2, function() -- once the blade has folded away
			if not stage.Parent then return end
			self.idle.kick = 1
			shot(1)
		end)
	end
	self.p = self.poseAt(0)
	place(self.p)
	return self
end

return Cinematic
