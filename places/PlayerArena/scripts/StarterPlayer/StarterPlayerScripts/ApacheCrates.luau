-- The crate opening, staged over the Armory window: the crate rattles and bursts, a reel of drops rolls past the marker
-- and slows to a stop, then the drop is shown off. Purely visual: the server has already rolled and granted the item.
-- The tiles that roll past are drawn with the crate's real odds (no staged near-misses).
--  Crates.play({ holder, crate, drop, res, owned, onClose = function(equip: boolean) end })
--  Crates.cancel()  closes it at once (the Armory was closed); onClose still runs, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPack = game:GetService("StarterPack")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Config"))

local Crates = {}
local hex = Color3.fromHex
local INK = { bg = hex("#0B0B0D"), panel = hex("#141416"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"),
	crimson = hex("#D21F3C"), brass = hex("#C9A24A"), black = hex("#060607") }
local RARITY = { Common = hex("#9A968E"), Rare = hex("#6F9BC8"), Epic = hex("#A27BD6"), Legendary = hex("#D9A441") }
local IMG = { bar = "rbxassetid://101997380521729", enso = "rbxassetid://123220881648275", panel = "rbxassetid://128998146277156",
	glow = "rbxassetid://119845067831675", underline = "rbxassetid://79779738445866" }
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local QUINT, BACK, QUAD, SINE = Enum.EasingStyle.Quint, Enum.EasingStyle.Back, Enum.EasingStyle.Quad, Enum.EasingStyle.Sine
local OUT, IN = Enum.EasingDirection.Out, Enum.EasingDirection.In

-- reel layout (design pixels) and timing
local TILE, GAP, STRIP_W, STRIP_H = 168, 8, 920, 230
local STEP = TILE + GAP
local LAND, ROLL_TIME = 46, 5.8 -- the winning tile's index, seconds of rolling
local SLOTS = 8 -- tiles on screen at once are reused, so a long reel costs the same as a short one
local VIEW_H = 2.95 -- studs shown over the strip's height

local function new(class: string, props: any, children: any?): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	for _, c in ipairs(children or {}) do c.Parent = o end
	o.Parent = props.Parent
	return o
end
local function tween(o: Instance, t: number, props: any, style: any?, dir: any?, delay: number?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or QUINT, dir or OUT, 0, false, delay or 0), props)
	tw:Play()
	return tw
end
local HAIR = utf8.char(0x200A)
local function track(s: string, n: number): string
	local out = {}
	for _, c in utf8.codes(s) do table.insert(out, utf8.char(c)) end
	return table.concat(out, string.rep(HAIR, n))
end
local function img(id: string, props: any): ImageLabel
	props.BackgroundTransparency = 1
	props.Image = id
	return new("ImageLabel", props)
end
local function label(props: any): TextLabel
	props.BackgroundTransparency = 1
	props.FontFace = FONT
	props.TextColor3 = props.TextColor3 or INK.bone
	return new("TextLabel", props)
end
local function sound(parent: Instance, id: string, vol: number, speed: number)
	local s = new("Sound", { SoundId = id, Volume = vol, PlaybackSpeed = speed, Parent = parent })
	s:Play()
	Debris:AddItem(s, 5)
end

-- the weapon's meshes in handle space, posed as modelled (blade out). mainOnly leaves out the bolts for the small tiles.
local CENTRE = CFrame.new(0.05, -0.2, 0)
local function buildGun(wm: WorldModel, mainOnly: boolean): any
	local src = StarterPack:FindFirstChild(Config.ToolName)
	local handle = src and src:FindFirstChild("Handle") :: BasePart?
	local gun = { parts = {}, rel = {} }
	if not (src and handle) then return gun end
	for _, p in ipairs(src:GetChildren()) do
		if p:IsA("MeshPart") and (not mainOnly or Config.MeshSlot[p.Name] or p.Name == "Detail_metalcurve" or p.Name == "Detail_Bentmetal") then
			local c = p:Clone()
			for _, ch in ipairs(c:GetChildren()) do if not ch:IsA("SurfaceAppearance") then ch:Destroy() end end
			c.Anchored = true
			c.Parent = wm
			table.insert(gun.parts, c)
			table.insert(gun.rel, CENTRE:ToObjectSpace(handle.CFrame:ToObjectSpace(p.CFrame)))
		end
	end
	return gun
end
local function skinGun(gun: any, item: any)
	for _, p in ipairs(gun.parts) do Config.SkinPart(p, item) end
end
local function placeGun(wm: WorldModel, gun: any, cf: CFrame)
	local cfs = table.create(#gun.parts)
	for i, rel in ipairs(gun.rel) do cfs[i] = cf * rel end
	wm:BulkMoveTo(gun.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end
local SIDE = CFrame.Angles(0, math.rad(-90), 0) -- barrel to the right, lock plate to the camera

local function viewport(props: any, fov: number): (ViewportFrame, WorldModel)
	props.BackgroundTransparency = 1
	props.Ambient = Color3.fromRGB(165, 155, 150)
	props.LightColor = Color3.fromRGB(255, 236, 220)
	props.LightDirection = Vector3.new(-0.4, -1, -0.9)
	local v = new("ViewportFrame", props)
	v.CurrentCamera = new("Camera", { FieldOfView = fov, CFrame = CFrame.identity, Parent = v })
	return v, new("WorldModel", { Parent = v })
end

local current: any = nil -- { close = fn }
function Crates.active(): boolean return current ~= nil end
function Crates.cancel() if current then current.close(false) end end

function Crates.play(opt: any)
	Crates.cancel()
	local it, drop, res = opt.crate, opt.drop, opt.res
	local S = Config.Sounds
	local alive, skip = true, false
	local conns: { RBXScriptConnection } = {}
	local rng = Random.new()

	-- covers the whole window and takes every click on it
	local root = new("TextButton", { Name = "CrateStage", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		ClipsDescendants = false, ZIndex = 30, Parent = opt.holder })
	for _, o in ipairs(opt.hide or {}) do o.Visible = false end -- the window underneath, so nothing shows through the paper
	new("Frame", { Name = "Solid", BackgroundColor3 = INK.bg, BorderSizePixel = 0, Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -32, 1, -32), Parent = root }, { new("UICorner", { CornerRadius = UDim.new(0, 10) }) })
	img(IMG.panel, { Name = "Paper", Size = UDim2.fromScale(1, 1), ImageColor3 = Color3.fromRGB(205, 200, 200), Parent = root })
	local glow = img(IMG.glow, { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Size = UDim2.fromOffset(900, 620),
		ImageColor3 = INK.crimson, ImageTransparency = 0.75, ZIndex = 2, Parent = root })
	local stage = new("Frame", { Name = "Stage", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root }) -- shaken as one
	local head = label({ Name = "Title", Text = track(string.upper(it.Name), 3), TextSize = 32, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44),
		Size = UDim2.fromOffset(800, 40), ZIndex = 4, Parent = stage })
	local hint = label({ Name = "Hint", Text = track("CLICK TO SKIP", 2), TextSize = 14, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(400, 20), ZIndex = 4, Parent = stage })
	local flash = new("Frame", { Name = "Flash", BackgroundColor3 = INK.bone, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 14),
		Size = UDim2.new(1, -28, 1, -28), ZIndex = 40, Parent = root }, { new("UICorner", { CornerRadius = UDim.new(0, 16) }) })

	local function close(equip: boolean)
		if not alive then return end
		alive = false
		current = nil
		for _, c in ipairs(conns) do c:Disconnect() end
		root:Destroy()
		for _, o in ipairs(opt.hide or {}) do o.Visible = true end
		opt.onClose(equip)
	end
	current = { close = close }
	table.insert(conns, root.Activated:Connect(function() skip = true end))
	local function burst(color: Color3, from: number)
		flash.BackgroundColor3 = color
		flash.BackgroundTransparency = from
		tween(flash, 0.5, { BackgroundTransparency = 1 }, QUAD)
	end
	local function jolt(px: number)
		task.spawn(function()
			for i = 1, 7 do
				if not alive then return end
				local k = px * (1 - i / 7)
				stage.Position = UDim2.fromOffset(rng:NextNumber(-k, k), rng:NextNumber(-k, k))
				RunService.RenderStepped:Wait()
			end
			if alive then stage.Position = UDim2.new() end
		end)
	end
	-- waits, but gives up early when skipped or closed
	local function hold(t: number)
		local t0 = os.clock()
		while alive and not skip and os.clock() - t0 < t do RunService.RenderStepped:Wait() end
	end

	---------------------------------------------------------------- 1. the crate
	local function crateIntro()
		local v, wm = viewport({ Name = "Crate", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(620, 420), ZIndex = 5, Parent = stage }, 30)
		local box, lid = new("Model", { Parent = wm }), new("Model", { Parent = wm })
		local function part(m: Model, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material)
			new("Part", { Anchored = true, Size = size, CFrame = CFrame.new(pos), Color = color, Material = mat, TopSurface = Enum.SurfaceType.Smooth,
				BottomSurface = Enum.SurfaceType.Smooth, Parent = m })
		end
		local W, WD, WL = Enum.Material.Wood, hex("#5B3D24"), hex("#76512F")
		for r = 0, 2 do
			local y, col = -0.42 + r * 0.42, r % 2 == 0 and WL or WD
			part(box, Vector3.new(2.4, 0.4, 0.08), Vector3.new(0, y, 0.75), col, W); part(box, Vector3.new(2.4, 0.4, 0.08), Vector3.new(0, y, -0.75), col, W)
			part(box, Vector3.new(0.08, 0.4, 1.5), Vector3.new(1.2, y, 0), col, W); part(box, Vector3.new(0.08, 0.4, 1.5), Vector3.new(-1.2, y, 0), col, W)
		end
		part(box, Vector3.new(2.3, 0.06, 1.4), Vector3.new(0, -0.6, 0), hex("#1C120B"), W)
		for _, x in ipairs({ -1.2, 1.2 }) do for _, z in ipairs({ -0.77, 0.77 }) do
			part(box, Vector3.new(0.18, 1.32, 0.12), Vector3.new(x, 0, z), INK.brass, Enum.Material.Metal)
		end end
		for i = -1, 1 do part(lid, Vector3.new(2.5, 0.1, 0.53), Vector3.new(0, 0.7, i * 0.54), i == 0 and WD or WL, W) end
		for _, x in ipairs({ -0.7, 0.7 }) do part(lid, Vector3.new(0.2, 0.06, 1.66), Vector3.new(x, 0.78, 0), INK.brass, Enum.Material.Metal) end
		box.WorldPivot, lid.WorldPivot = CFrame.identity, CFrame.identity
		local base = CFrame.new(0, -0.15, -6.6) * CFrame.Angles(math.rad(20), math.rad(-28), 0)
		local t0, hits, nextHit = os.clock(), { 0.3, 0.62, 0.9 }, 1
		local hitAt = -1
		local OPEN = 1.2
		local opened = false
		sound(root, S.Draw, 0.6, 0.8)
		while alive and not skip do
			local t = os.clock() - t0
			if t > OPEN + 0.42 then break end
			if hits[nextHit] and t >= hits[nextHit] then
				hitAt = t
				sound(root, S.KnuckleGrip, 0.35 + nextHit * 0.15, 0.6 + nextHit * 0.08)
				jolt(2 + nextHit * 2)
				nextHit += 1
			end
			local drop0 = math.clamp(t / 0.22, 0, 1)
			local y = (1 - drop0 * drop0) * 2.4
			local k = hitAt >= 0 and math.exp(-(t - hitAt) * 9) or 0
			local a = k * (0.05 + 0.035 * nextHit)
			local cf = CFrame.new(0, y + k * 0.14, 0) * base * CFrame.Angles(math.sin(t * 61) * a, math.sin(t * 43) * a * 0.6, math.cos(t * 53) * a)
			box:PivotTo(cf)
			local o = math.max(t - OPEN, 0)
			if o > 0 and not opened then
				opened = true
				sound(root, S.Finisher, 0.7, 0.9)
				sound(root, S.KnifeOpen, 0.6, 0.8)
				burst(INK.bone, 0.25)
				jolt(12)
			end
			lid:PivotTo(cf * CFrame.new(o * 2.2, o * 9 - o * o * 9, -o * 1.5) * CFrame.Angles(-o * 8, 0, o * 5))
			if o > 0 then v.ImageTransparency = math.clamp(o / 0.4, 0, 1) end
			RunService.RenderStepped:Wait()
		end
		v:Destroy()
	end

	---------------------------------------------------------------- 2. the reel
	local total = 0
	for _, e in ipairs(it.Pool) do total += e[2] end
	local pctOf: { [string]: number } = {}
	for _, e in ipairs(it.Pool) do pctOf[e[1]] = e[2] / total * 100 end
	local function draw(): any -- one drop at the crate's real odds
		local r = rng:NextNumber() * total
		for _, e in ipairs(it.Pool) do
			r -= e[2]
			if r <= 0 then return Config.ShopItem(e[1]) end
		end
		return Config.ShopItem(it.Pool[1][1])
	end
	local seq: { [number]: any } = {}
	for i = 0, LAND + 8 do seq[i] = draw() or drop end
	seq[LAND] = drop

	local function reel()
		local strip = new("Frame", { Name = "Strip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(STRIP_W, STRIP_H),
			BackgroundColor3 = INK.black, BackgroundTransparency = 0.25, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 5, Parent = stage })
		for _, y in ipairs({ 0, 1 }) do
			img(IMG.underline, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, (y - 0.5) * (STRIP_H + 10)), Size = UDim2.fromOffset(STRIP_W + 20, 9),
				ImageColor3 = INK.brass, ZIndex = 9, Parent = stage }).Name = "Rail"
		end
		local v, wm = viewport({ Name = "Guns", Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = strip }, 10)
		local dist = VIEW_H / 2 / math.tan(math.rad(5))
		local studs = VIEW_H / STRIP_H -- per design pixel
		local slots = {}
		for k = 0, SLOTS - 1 do
			local f = new("Frame", { Name = "Tile", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(TILE, STRIP_H - 18), BackgroundColor3 = INK.panel,
				BorderSizePixel = 0, ZIndex = 6, Parent = strip }, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
			local tint = new("Frame", { Name = "Tint", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 6, Parent = f },
				{ new("UICorner", { CornerRadius = UDim.new(0, 6) }), new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.45) }) })
			local band = new("Frame", { Name = "Band", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 5), BorderSizePixel = 0, ZIndex = 7, Parent = f })
			local name = label({ Name = "Name", TextSize = 15, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.new(1, -8, 0, 20), TextScaled = false, ZIndex = 8, Parent = f })
			local sub = label({ Name = "Odds", TextSize = 12, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -8, 0, 16), ZIndex = 8, Parent = f })
			local tr = img(IMG.bar, { Name = "Trail", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.4, 0), Size = UDim2.fromOffset(TILE - 14, 40), Rotation = -24, Visible = false,
				ZIndex = 8, Parent = f })
			local grad = new("UIGradient", { Parent = tr })
			slots[k] = { i = -1, f = f, tint = tint, band = band, name = name, sub = sub, trail = tr, grad = grad, gun = nil }
		end
		local function fill(s: any, i: number)
			s.i = i
			local d = seq[i]
			local col = RARITY[d.Rarity] or INK.bone
			s.tint.BackgroundColor3 = col
			s.band.BackgroundColor3 = col
			s.name.Text = string.upper(d.Name)
			s.name.TextColor3 = INK.bone
			s.sub.Text = ("%s  ·  %g%%"):format(string.upper(d.Rarity), math.floor((pctOf[d.Id] or 0) * 10 + 0.5) / 10)
			s.sub.TextColor3 = col
			local isTrail = d.Category == "Trails"
			s.trail.Visible = isTrail
			s.isGun = not isTrail
			if isTrail then s.grad.Color = Config.TrailSequence(d.Id, Config.Modes.Knife.Color)
			else
				s.gun = s.gun or buildGun(wm, true)
				skinGun(s.gun, d)
			end
		end
		-- marker: a brass pointer top and bottom with a crimson hairline between
		local marker = new("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, STRIP_H), BackgroundColor3 = INK.crimson,
			BorderSizePixel = 0, ZIndex = 10, Parent = stage })
		local pins = {}
		for _, y in ipairs({ 0, 1 }) do
			table.insert(pins, new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromOffset(20, 20), Rotation = 45, BackgroundColor3 = INK.brass,
				BorderSizePixel = 0, ZIndex = 11, Parent = marker }))
		end
		for _, side in ipairs({ 0, 1 }) do -- the ends of the strip fall into shadow
			new("Frame", { Name = "Shade", AnchorPoint = Vector2.new(side, 0), Position = UDim2.fromScale(side, 0), Size = UDim2.new(0, 200, 1, 0), BackgroundColor3 = INK.black, BorderSizePixel = 0,
				ZIndex = 9, Parent = strip }, { new("UIGradient", { Transparency = side == 0 and NumberSequence.new(0.05, 1) or NumberSequence.new(1, 0.05) }) })
		end

		local stop = LAND * STEP + rng:NextNumber(-0.4, 0.4) * TILE -- rests anywhere on the winning tile
		local function render(s: number)
			local lo = math.floor((s - STRIP_W / 2) / STEP)
			for i = lo, lo + SLOTS - 1 do
				local sl = slots[i % SLOTS]
				if not seq[i] then
					sl.f.Visible = false
					if sl.gun then placeGun(wm, sl.gun, CFrame.new(0, 0, 50)) end
					sl.i = -1
					continue
				end
				if sl.i ~= i then fill(sl, i) end
				local x = i * STEP - s
				local near = math.clamp(1 - math.abs(x) / STEP, 0, 1)
				sl.f.Visible = true
				sl.f.Position = UDim2.new(0.5, x, 0.5, 0)
				sl.f.BackgroundColor3 = INK.panel:Lerp(INK.faint, near * 0.5)
				if sl.gun then
					-- behind the camera while the tile shows a trail; otherwise it swings and steps forward as it passes the marker
					placeGun(wm, sl.gun, sl.isGun and CFrame.new(x * studs * (1 - near * 0.12) + 0.06, 0.37, -dist + near * 1.9) * CFrame.Angles(0, 0, math.rad(30))
						* CFrame.Angles(0, math.rad(math.clamp(x / STEP, -3, 3) * 16), 0) * SIDE or CFrame.new(0, 0, 50))
				end
			end
		end

		strip.Size = UDim2.fromOffset(STRIP_W, 4)
		render(0)
		tween(strip, 0.3, { Size = UDim2.fromOffset(STRIP_W, STRIP_H) }, BACK)
		local t0, last = os.clock(), 0
		local kick = 0
		while alive and not skip do
			local dt = RunService.RenderStepped:Wait()
			local u = (os.clock() - t0) / ROLL_TIME
			if u >= 1 then break end
			local s = stop * (1 - (1 - u) ^ 3.7)
			render(s)
			-- one click of the cylinder per tile; the pins kick with it
			local idx = math.floor(s / STEP + 0.5)
			if idx ~= last then
				last = idx
				kick = 1
				sound(root, S.EmptyClick, 0.16 + 0.22 * u, 1.5 - 0.5 * u)
			end
			kick *= math.exp(-14 * dt)
			for j, p in ipairs(pins) do p.Rotation = 45 + kick * (j == 1 and -28 or 28) end
			glow.ImageTransparency = 0.75 - 0.2 * u * u
		end
		if not alive then return end
		hint.Visible = false
		render(stop)
		-- settle the winner under the marker, light it up, drop the rest into shadow
		local col = RARITY[drop.Rarity] or INK.bone
		local win = slots[LAND % SLOTS]
		sound(root, S.Recock, 0.8, 0.9)
		local d0 = os.clock()
		while alive do
			local u = math.min((os.clock() - d0) / 0.35, 1)
			render(stop + (LAND * STEP - stop) * (1 - (1 - u) ^ 3))
			if u >= 1 then break end
			RunService.RenderStepped:Wait()
		end
		if not alive then return end
		new("UIStroke", { Color = col, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = win.f })
		tween(glow, 0.3, { ImageColor3 = col, ImageTransparency = 0.35 })
		for _, sl in pairs(slots) do if sl ~= win then tween(sl.f, 0.3, { BackgroundTransparency = 0.6 }) end end
		skip = false
		hold(0.65)
		if not alive then return end
		for _, c in ipairs(stage:GetChildren()) do if c == strip or c == marker or c.Name == "Rail" then c:Destroy() end end
	end

	---------------------------------------------------------------- 3. the reveal
	local function reveal()
		local col = RARITY[drop.Rarity] or INK.bone
		local big = drop.Rarity == "Legendary" or drop.Rarity == "Epic"
		local mid = UDim2.fromOffset(500, 236)
		burst(col:Lerp(INK.bone, 0.4), big and 0 or 0.3)
		jolt(big and 16 or 8)
		sound(root, S.Finisher, 0.7, 1)
		sound(root, S.KnifeOpen, 0.6, 1.1)
		if big then sound(root, S.Shot, 0.5, 0.85) end
		glow.ImageColor3 = col
		glow.ImageTransparency = 0.2
		tween(glow, 1.2, { ImageTransparency = 0.5 }, SINE)
		head.Text = track(res.dup and "DUPLICATE" or "NEW DROP", 5)
		head.TextColor3 = res.dup and INK.dim or col
		-- brush rays and ink flecks
		local rays = big and 14 or 8
		for i = 1, rays do
			local a = (i / rays) * 360 + rng:NextNumber(-8, 8)
			local r = img(IMG.bar, { Name = "Ray", AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(60, 14), Rotation = a, ImageColor3 = col, ImageTransparency = 0.1, ZIndex = 5, Parent = stage })
			local dir = Vector2.new(math.cos(math.rad(a)), math.sin(math.rad(a)))
			local far = rng:NextNumber(210, 300)
			tween(r, 0.7, { Position = mid + UDim2.fromOffset(dir.X * far, dir.Y * far * 0.75), Size = UDim2.fromOffset(170, 10), ImageTransparency = 1 }, QUINT)
			Debris:AddItem(r, 0.8)
		end
		local flecks = {}
		for _ = 1, big and 46 or 20 do
			local z = rng:NextNumber(4, 11)
			local f = new("Frame", { Name = "Fleck", Size = UDim2.fromOffset(z, z * rng:NextNumber(0.4, 1)), AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 8,
				BackgroundColor3 = rng:NextNumber() < 0.7 and col or INK.bone, Parent = stage })
			local a = rng:NextNumber(0, math.pi * 2)
			local sp = rng:NextNumber(160, 560)
			table.insert(flecks, { f = f, x = 500, y = 236, vx = math.cos(a) * sp, vy = math.sin(a) * sp - 220, r = rng:NextNumber(-500, 500) })
		end
		local ring = img(IMG.enso, { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(120, 120), Rotation = 160, ImageColor3 = col, ZIndex = 5, Parent = stage })
		tween(ring, 0.7, { Size = UDim2.fromOffset(350, 350), Rotation = 0 }, BACK)

		-- the drop itself
		local wm, gun, trail, trailGrad
		if drop.Category == "Skins" then
			local v
			v, wm = viewport({ Name = "Drop", AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(620, 330), ZIndex = 6, Parent = stage }, 24)
			gun = buildGun(wm, false)
			skinGun(gun, drop)
		else
			trail = img(IMG.bar, { Name = "Drop", AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(430, 84), Rotation = -14, ZIndex = 6, Parent = stage })
			trailGrad = new("UIGradient", { Color = Config.TrailSequence(drop.Id, Config.Modes.Knife.Color), Parent = trail })
		end
		local name = label({ Name = "DropName", Text = track(string.upper(drop.Name), 3), TextSize = 42, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(500, 426),
			Size = UDim2.fromOffset(900, 50), ZIndex = 7, Parent = stage })
		local ns = new("UIScale", { Scale = 1.6, Parent = name })
		name.TextTransparency = 1
		tween(name, 0.2, { TextTransparency = 0 }, QUAD, OUT, 0.12)
		tween(ns, 0.45, { Scale = 1 }, BACK, OUT, 0.12)
		local sub = label({ Name = "DropInfo", TextSize = 17, TextColor3 = col, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(500, 462), Size = UDim2.fromOffset(900, 22), TextTransparency = 1,
			Text = track(("%s %s%s"):format(string.upper(drop.Rarity), drop.Category == "Skins" and "SKIN" or "TRAIL",
				res.dup and ("  ·  +%d COINS BACK"):format(res.refund or 0) or ""), 2), ZIndex = 7, Parent = stage })
		tween(sub, 0.3, { TextTransparency = 0 }, QUAD, OUT, 0.3)

		local function button(text: string, x: number, color: Color3, textColor: Color3, fn: () -> ())
			local b = new("TextButton", { Name = text, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, 552),
				Size = UDim2.fromOffset(230, 54), ZIndex = 12, Parent = stage })
			img(IMG.bar, { Size = UDim2.fromScale(1, 1), ImageColor3 = color, ZIndex = 12, Parent = b })
			label({ Text = track(text, 3), TextSize = 19, TextColor3 = textColor, Size = UDim2.fromScale(1, 1), ZIndex = 13, Parent = b })
			local sc = new("UIScale", { Scale = 0.7, Parent = b })
			tween(b, 0.45, { Position = UDim2.fromOffset(x, 518) }, BACK)
			tween(sc, 0.45, { Scale = 1 }, BACK)
			b.MouseEnter:Connect(function() tween(sc, 0.18, { Scale = 1.06 }, BACK) end)
			b.MouseLeave:Connect(function() tween(sc, 0.2, { Scale = 1 }) end)
			b.Activated:Connect(fn)
		end
		task.delay(0.5, function()
			if not alive then return end
			if res.dup then button("CONTINUE", 500, INK.crimson, INK.bone, function() close(false) end)
			else
				button("EQUIP", 378, INK.crimson, INK.bone, function() close(true) end)
				button("CONTINUE", 622, INK.bone, INK.bg, function() close(false) end)
			end
		end)

		local t0 = os.clock()
		table.insert(conns, RunService.RenderStepped:Connect(function(dt)
			local t = os.clock() - t0
			if gun then
				-- flies in spinning fast, then keeps turning slowly
				local i = 1 - math.clamp(t / 0.8, 0, 1)
				local e = i * i * i
				placeGun(wm, gun, CFrame.new(0, 0, -4.5 - e * 7) * CFrame.Angles(0, 0, math.rad(14 + e * 300)) * CFrame.Angles(0, math.sin(t * 0.9) * 0.5 + e * 6, 0) * SIDE)
			elseif trail then
				trail.Rotation = -14 + math.sin(t * 1.5) * 4
				local c = (t * 0.55) % 2.4 -- the stroke sweeps across, rests, sweeps again
				local f = math.clamp(c / 0.45, 0, 1)
				trailGrad.Transparency = f >= 1 and NumberSequence.new(0) or NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(math.clamp(f, 0.001, 0.97), 0),
					NumberSequenceKeypoint.new(math.clamp(f + 0.02, 0.002, 0.99), 1), NumberSequenceKeypoint.new(1, 1) })
			end
			ring.Rotation -= t > 0.75 and dt * 9 or 0
			for j = #flecks, 1, -1 do
				local p = flecks[j]
				p.vy += 900 * dt
				p.x += p.vx * dt; p.y += p.vy * dt
				p.f.Position = UDim2.fromOffset(p.x, p.y)
				p.f.Rotation += p.r * dt
				if p.y > 590 or p.x < 20 or p.x > 980 then p.f:Destroy(); table.remove(flecks, j) end
			end
		end))
	end

	task.spawn(function()
		local ok, err = xpcall(function()
			crateIntro()
			if not alive then return end
			skip = false -- a click on the crate only skips the crate
			reel()
			if not alive then return end
			reveal()
		end, debug.traceback)
		if not ok then warn("[ApacheCrates] " .. tostring(err)); close(false) end -- never leave the Armory covered
	end)
end

return Crates
