-- Apache UI v4 "Ink": charcoal + bone + crimson, dry-brush textures, classical serif, and tweens on everything.
-- HUD:  vitals (bottom-left), arms list (bottom-right, X/C/V rows + ammo), wallet emblem / coins / XP / armory prompt (top-right),
--       crosshair + hit marker, toasts, level-up banner, low-health vignette. Clusters slide in on spawn.
-- Shop: "ARMORY" window (B). Ink-wipe reveal, stamped emblem, staggered rows, live preview pane, brush-arrow close.
-- Public API (used by ApacheClient): onModeTapped, setMode, setAmmo, cooldown, flashStamina, hitMarker, crosshair, shopOpen,
-- setShop, toggleShop.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local StarterPack = game:GetService("StarterPack")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Remotes = Apache:WaitForChild("Remotes")
local ShopRemote: RemoteFunction = Remotes:WaitForChild("Shop")
local Fx: RemoteEvent = Remotes:WaitForChild("Fx")
local ST = Config.Stamina
local Keys = require(Apache:WaitForChild("Keybinds")) -- rebindable keys: read Config.Keys.<Action> at input time

local UI = {}
-- string.upper leaves accented letters alone (Liège place names): upper-case those too
local ACCENT_UP = { ["à"] = "À", ["â"] = "Â", ["ç"] = "Ç", ["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["ë"] = "Ë", ["î"] = "Î", ["ï"] = "Ï", ["ô"] = "Ô", ["û"] = "Û", ["ù"] = "Ù" }
function UI.up(str: string): string
	return (string.upper(str):gsub("[\195][\128-\191]", function(ch) return ACCENT_UP[ch] or ch end))
end
UI.onModeTapped = function(_name: string) end
UI.shopOpen = false

--------------------------------------------------------------------------- tokens
local hex = Color3.fromHex
local INK = {
	bg = hex("#0B0B0D"), panel = hex("#141416"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"),
	crimson = hex("#D21F3C"), crimsonDeep = hex("#7E0F21"), brass = hex("#C9A24A"), steel = hex("#C9D0D9"), black = hex("#060607"),
}
local ACCENT = { Gun = INK.crimson, Knife = hex("#8DB0DA"), Knuckles = INK.brass } -- knife: light denim blue
local NAMES = { Gun = "REVOLVER", Knife = "BLADE", Knuckles = "KNUCKLES" }
local RARITY = { Common = hex("#9A968E"), Rare = hex("#6F9BC8"), Epic = hex("#A27BD6"), Legendary = hex("#D9A441") }
local IMG = {
	bar = "rbxassetid://101997380521729", enso = "rbxassetid://123220881648275", disc = "rbxassetid://137278466255622",
	panel = "rbxassetid://128998146277156", arrow = "rbxassetid://129226377936566", slash = "rbxassetid://138307318383204",
	underline = "rbxassetid://79779738445866", grain = "rbxassetid://104716809636286", glow = "rbxassetid://119845067831675",
}
local SERIF = "rbxasset://fonts/families/AccanthisADFStd.json"
local F_REG = Font.new(SERIF, Enum.FontWeight.Regular)
local F_BOLD = Font.new(SERIF, Enum.FontWeight.Bold)
local EXPO, QUINT, BACK, SINE, QUAD = Enum.EasingStyle.Exponential, Enum.EasingStyle.Quint, Enum.EasingStyle.Back, Enum.EasingStyle.Sine, Enum.EasingStyle.Quad
local IN, OUT, INOUT = Enum.EasingDirection.In, Enum.EasingDirection.Out, Enum.EasingDirection.InOut

--------------------------------------------------------------------------- helpers
local function new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do (o :: any)[k] = v end
	for _, c in ipairs(children or {}) do c.Parent = o end
	return o
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or QUINT, dir or OUT, 0, false, delay or 0), props)
	tw:Play()
	return tw
end
-- letter-spaced caps for labels (hair spaces)
local HAIR = utf8.char(0x200A)
local function track(s: string, n: number?): string
	local sep = string.rep(HAIR, n or 3)
	local out = {}
	for _, c in utf8.codes(s) do table.insert(out, utf8.char(c)) end
	return table.concat(out, sep)
end
local function text(props: { [string]: any }): TextLabel
	local l = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = INK.bone, FontFace = F_REG, TextSize = 14,
		Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY })
	for k, v in pairs(props) do (l :: any)[k] = v end
	-- a soft ink stroke keeps the HUD readable over bright plaster and sky (skipped for deliberately faint text)
	if props.TextStrokeTransparency == nil and (props.TextTransparency or 0) < 0.3 then
		l.TextStrokeColor3 = INK.black
		l.TextStrokeTransparency = 0.72
	end
	return l
end
local function img(id: string, props: { [string]: any }): ImageLabel
	local i = new("ImageLabel", { BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Stretch })
	for k, v in pairs(props) do (i :: any)[k] = v end
	return i
end
-- soft-edged left-to-right wipe on any GuiObject / CanvasGroup via a UIGradient
local function wipeGrad(o: Instance): UIGradient
	local g = o:FindFirstChild("Wipe") :: UIGradient
	if not g then
		g = new("UIGradient", { Name = "Wipe", Parent = o, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.42, 0), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }) })
	end
	return g
end
local function wipe(o: Instance, show: boolean, t: number, delay: number?, instant: boolean?)
	local g = wipeGrad(o)
	if instant then g.Offset = Vector2.new(show and 0.6 or -0.6, 0) return end
	if show then g.Offset = Vector2.new(-0.6, 0) end
	return tween(g, t, { Offset = Vector2.new(show and 0.6 or -0.6, 0) }, show and QUINT or SINE, show and OUT or IN, delay)
end
local function fmt(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function coin(size: number): ImageLabel
	local c = img(IMG.disc, { Name = "Coin", Size = UDim2.fromOffset(size, size), ImageColor3 = INK.brass })
	img(IMG.enso, { Size = UDim2.fromScale(0.78, 0.78), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		ImageColor3 = INK.bg, ImageTransparency = 0.35, Parent = c })
	return c
end
local function sound(id: string, vol: number, speed: number?, parent: Instance)
	local s = new("Sound", { SoundId = id, Volume = vol, PlaybackSpeed = speed or 1, Parent = parent })
	s:Play()
	Debris:AddItem(s, 3)
end

-- brush bar meter: dim track + trailing ghost + fill, all the same brush texture clipped by width
local function inkMeter(parent: Instance, w: number, h: number, fillColor: Color3, order: number?)
	local root = new("Frame", { Name = "Meter", LayoutOrder = order or 0, BackgroundTransparency = 1, Size = UDim2.fromOffset(w, h), Parent = parent })
	img(IMG.bar, { Name = "Track", Size = UDim2.fromScale(1, 1), ImageColor3 = INK.faint, ImageTransparency = 0.25, Parent = root })
	local function layer(name: string, color: Color3, tr: number, z: number)
		local clip = new("Frame", { Name = name, BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = root })
		local i = img(IMG.bar, { Size = UDim2.fromOffset(w, h), ImageColor3 = color, ImageTransparency = tr, ZIndex = z, Parent = clip })
		return clip, i
	end
	local trailClip, trailImg = layer("Trail", INK.bone, 0.55, 2)
	local fillClip, fillImg = layer("Fill", fillColor, 0, 3)
	return {
		root = root, fillImg = fillImg, trailImg = trailImg,
		set = function(f: number) fillClip.Size = UDim2.new(math.clamp(f, 0, 1), 0, 1, 0) end,
		trail = function(f: number) trailClip.Size = UDim2.new(math.clamp(f, 0, 1), 0, 1, 0) end,
	}
end

--------------------------------------------------------------------------- root
task.spawn(function()
	local StarterGui = game:GetService("StarterGui")
	for _ = 1, 20 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) -- replaced by the Tab scoreboard (ApacheScoreboard)
		end) then break end
		task.wait(0.25)
	end
end)
local pg = player:WaitForChild("PlayerGui")
for _, n in ipairs({ "ApacheUI", "ApacheShop", "ApacheHUD" }) do local o = pg:FindFirstChild(n); if o then o:Destroy() end end
local screen = new("ScreenGui", { Name = "ApacheUI", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
local scales: { UIScale } = {}
local clusters: { { group: CanvasGroup, home: UDim2, from: Vector2 } } = {}
local function cluster(name: string, anchor: Vector2, pos: UDim2, from: Vector2): CanvasGroup
	local f = new("CanvasGroup", { Name = name, AnchorPoint = anchor, Position = pos, BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, Parent = screen })
	table.insert(scales, new("UIScale", { Parent = f }))
	table.insert(clusters, { group = f, home = pos, from = from })
	return f
end

--------------------------------------------------------------------------- vignette (low health)
local vignette = new("Frame", { Name = "Vignette", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = screen })
for _, e in ipairs({ { UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.24, 0), 90 }, { UDim2.new(0, 0, 0.76, 0), UDim2.new(1, 0, 0.24, 0), -90 },
	{ UDim2.new(0, 0, 0, 0), UDim2.new(0.18, 0, 1, 0), 0 }, { UDim2.new(0.82, 0, 0, 0), UDim2.new(0.18, 0, 1, 0), 180 } }) do
	new("Frame", { Position = e[1], Size = e[2], BorderSizePixel = 0, BackgroundColor3 = INK.crimsonDeep, Parent = vignette },
		{ new("UIGradient", { Rotation = e[3], Transparency = NumberSequence.new(0.2, 1) }) })
end

--------------------------------------------------------------------------- vitals (bottom-left)
local vitalsC = cluster("Vitals", Vector2.new(0, 1), UDim2.new(0, 34, 1, -58), Vector2.new(-60, 0)) -- raised: the dash / shift lock chips (ApacheCooldowns) sit under stamina
local vitalsBody = new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromOffset(390, 142), Parent = vitalsC })
local function vitalRow(name: string, y: number, label: string, valueSize: number, w: number, h: number, color: Color3)
	local row = new("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(w, valueSize + h + 10), Parent = vitalsBody })
	-- health / stamina always use the dash / shift lock chips' lettering (Merriweather Bold), whatever the Bold text setting
	local chipFont = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
	local value = text({ Name = "Value", Text = "100", TextSize = valueSize, FontFace = chipFont, Position = UDim2.fromOffset(0, 0), Parent = row })
	local valueScale = new("UIScale", { Parent = value })
	local tag = text({ Name = "Tag", Text = track(label), TextSize = 16, FontFace = chipFont, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromOffset(valueSize * 1.9 + 8, valueSize - 3), Parent = row })
	-- the label follows the value's real width, so a wide value ("SPENT") never runs into it
	local function placeTag()
		tag.Position = UDim2.fromOffset(math.max(valueSize * 1.9 + 8, value.TextBounds.X + 14), valueSize - 3)
	end
	value:GetPropertyChangedSignal("TextBounds"):Connect(placeTag)
	placeTag()
	local meter = inkMeter(row, w, h, color)
	meter.root.Position = UDim2.fromOffset(-4, valueSize + 4)
	return { row = row, value = value, valueScale = valueScale, tag = tag, meter = meter }
end
local hpV = vitalRow("Health", 0, "HEALTH", 36, 360, 20, INK.crimson)
local stV = vitalRow("Stamina", 72, "STAMINA", 30, 340, 17, INK.bone) -- nearly health-sized so it's easy to watch

--------------------------------------------------------------------------- weapon icons: the real Apache rendered in each mode's configuration
local ICON_POSE = {
	Gun = { Blade = -178, Trigger = 0, Hammer = 28 }, Knife = { Blade = 0, Trigger = 80, Hammer = 0 },
	Knuckles = { Blade = -178, Trigger = 80, Hammer = 0 },
}
local function weaponIcon(mode: string, props: { [string]: any }): GuiObject
	-- 2D side-view icon (Apache posed for the mode, active part solid, rest ghosted) when uploaded
	local id = Config.ModeIcons and Config.ModeIcons[mode]
	if id and id ~= "" then
		local il = new("ImageLabel", { BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit })
		for k, v in pairs(props) do (il :: any)[k] = v end
		il.Size = UDim2.fromOffset(84, 42)
		if mode == "Knife" then
			-- a second copy laid over the icon while the blade is drawn: the ghosted gun (baked at 20% opacity) reads
			-- at ~30% (10% less transparent) without changing the uploaded image
			new("ImageLabel", { Name = "Boost", BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit,
				ImageTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = il.ZIndex, Parent = il })
		end
		return il
	end
	local vp = new("ViewportFrame", { BackgroundTransparency = 1, Ambient = Color3.fromRGB(205, 200, 194), LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-0.4, -1, -0.8) })
	for k, v in pairs(props) do (vp :: any)[k] = v end
	local src = StarterPack:FindFirstChild(Config.ToolName)
	local handle = src and src:FindFirstChild("Handle")
	if not handle then return vp end
	local wm = new("WorldModel", { Parent = vp })
	local pose = ICON_POSE[mode] or {}
	for _, mp in ipairs(src:GetChildren()) do
		local wc = mp:IsA("MeshPart") and mp:FindFirstChildOfClass("WeldConstraint")
		local root = wc and wc.Part0
		if root then
			local rel = CFrame.identity
			if root ~= handle then
				local mo = handle:FindFirstChild(root.Name .. "Motor") :: Motor6D?
				if mo then rel = mo.C0 * Config.PartTransform(root.Name, pose[root.Name] or 0) * mo.C1:Inverse() end
			end
			local c = mp:Clone()
			for _, ch in ipairs(c:GetChildren()) do if not ch:IsA("SurfaceAppearance") then ch:Destroy() end end
			c.Anchored = true
			c.CFrame = rel * root.CFrame:ToObjectSpace(mp.CFrame)
			c.Parent = wm
		end
	end
	local cf, size = wm:GetBoundingBox()
	local aspect = (vp.Size.X.Offset > 0 and vp.Size.Y.Offset > 0) and vp.Size.X.Offset / vp.Size.Y.Offset or 1.5
	local cam = new("Camera", { FieldOfView = 18, Parent = vp })
	-- side view: the rings' holes face the camera, barrel to the right
	local dist = math.max(size.Y, size.Z / aspect) / (2 * math.tan(math.rad(9))) * 1.12
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist, 0, 0), cf.Position)
	vp.CurrentCamera = cam
	return vp
end

--------------------------------------------------------------------------- arms list (bottom-right)
local armsC = cluster("Arms", Vector2.new(1, 1), UDim2.new(1, -30, 1, -30), Vector2.new(60, 0))
local armsBody = new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromOffset(360, 230), Parent = armsC })
text({ Text = track("ARMS", 4), TextSize = 15, TextColor3 = INK.dim, Position = UDim2.fromOffset(28, 4), Parent = armsBody })
img(IMG.underline, { Size = UDim2.fromOffset(130, 10), Position = UDim2.fromOffset(22, 22), ImageColor3 = INK.faint, Parent = armsBody })

local rows: { [string]: any } = {}
local ROW_H = 56
for i, name in ipairs(Config.Order) do
	local m = Config.Modes[name]
	local y = 40 + (i - 1) * (ROW_H + 6)
	local btn = new("TextButton", { Name = name, Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(360, ROW_H), Parent = armsBody })
	local content = new("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = btn })
	local hl = img(IMG.bar, { Name = "Highlight", Size = UDim2.new(1, 10, 1, 4), Position = UDim2.fromOffset(-6, -2), ImageColor3 = ACCENT[name],
		ImageTransparency = 0.1, Parent = content })
	wipe(hl, false, 0, nil, true)
	local slash = img(IMG.slash, { Size = UDim2.fromOffset(12, 26), Position = UDim2.new(0, 22, 0.5, -13), ImageColor3 = INK.dim, ZIndex = 2, Parent = content })
	local key = text({ Text = Keys.label(name), TextSize = 18, TextColor3 = INK.dim, FontFace = F_BOLD, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 40, 0.5, 0), ZIndex = 2, Parent = content })
	Keys.Changed:Connect(function() key.Text = Keys.label(name) end)
	local label = text({ Text = track(NAMES[name] or m.Label), TextSize = 22, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 66, 0.5, m.Line and -8 or 0), ZIndex = 2, Parent = content })
	local line = nil
	if m.Line then -- what this weapon is for, in a few words (Config.Modes[...].Line)
		line = text({ Name = "Line", Text = m.Line, TextSize = 13, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 67, 0.5, 12), ZIndex = 2, Parent = content })
	end
	local icon = weaponIcon(name, { Size = UDim2.fromOffset(66, 42), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
		ImageColor3 = INK.dim, ImageTransparency = 0.12, ZIndex = 2, Parent = content })
	local charge = new("Frame", { Name = "Charge", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 64, 1, -6), Size = UDim2.fromOffset(0, 2),
		BorderSizePixel = 0, BackgroundColor3 = INK.bone, BackgroundTransparency = 0.2, ZIndex = 3, Parent = content })
	local sc = new("UIScale", { Parent = btn })
	btn.Activated:Connect(function() UI.onModeTapped(name) end)
	btn.MouseEnter:Connect(function()
		if rows[name].on then return end
		tween(content, 0.25, { Position = UDim2.fromOffset(-6, 0) })
		tween(label, 0.2, { TextColor3 = INK.bone })
		tween(slash, 0.2, { ImageColor3 = ACCENT[name] })
	end)
	btn.MouseLeave:Connect(function()
		if rows[name].on then return end
		tween(content, 0.3, { Position = UDim2.fromOffset(0, 0) })
		tween(label, 0.25, { TextColor3 = INK.dim })
		tween(slash, 0.25, { ImageColor3 = INK.dim })
	end)
	rows[name] = { button = btn, content = content, hl = hl, slash = slash, key = key, label = label, line = line, icon = icon, charge = charge, scale = sc, on = false }
end

-- ammo: six brush slashes inside the revolver row
local gunRow = rows.Gun
local ammoF = new("Frame", { Name = "Ammo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -46, 0.5, 0),
	Size = UDim2.fromOffset(100, 28), ZIndex = 3, Parent = gunRow.content })
local pips: { any } = {}
for i = 1, (Config.Modes.Gun.ClipSize or 6) do
	-- same brush slash as before, just heavier so the count reads at a glance
	local p = img(IMG.slash, { Name = "Pip" .. i, Size = UDim2.fromOffset(15, 27), Position = UDim2.fromOffset((i - 1) * 16, 0), ImageColor3 = INK.bone, ZIndex = 3, Parent = ammoF })
	-- a second stroke a hair to the side doubles the line weight; it mirrors the pip's colour / fade
	local thick = img(IMG.slash, { Name = "Weight", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(2.5, 0), ImageColor3 = INK.bone, ZIndex = 3, Parent = p })
	p:GetPropertyChangedSignal("ImageColor3"):Connect(function() thick.ImageColor3 = p.ImageColor3 end)
	p:GetPropertyChangedSignal("ImageTransparency"):Connect(function() thick.ImageTransparency = p.ImageTransparency end)
	pips[i] = { img = p, scale = new("UIScale", { Parent = p }), loaded = true }
end
local reloadTxt = text({ Name = "Reload", Text = track("RELOADING"), TextSize = 13, TextColor3 = INK.bone, AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -54, 0.5, 0), Visible = false, ZIndex = 3, Parent = gunRow.content })
ammoF.Visible = false

local currentMode: string? = nil
function UI.setMode(mode: string?)
	local changed = mode ~= currentMode
	currentMode = mode
	for name, r in pairs(rows) do
		local on = name == mode
		local was = r.on
		r.on = on
		if on and not was then
			wipe(r.hl, true, 0.45)
			r.scale.Scale = 0.94
			tween(r.scale, 0.45, { Scale = 1 }, BACK)
		elseif was and not on then
			wipe(r.hl, false, 0.3)
		end
		local ink = INK.bone -- white text on every highlight
		tween(r.content, 0.35, { Position = UDim2.fromOffset(on and -14 or 0, 0) })
		tween(r.label, 0.3, { TextColor3 = on and ink or INK.dim, TextSize = on and 24 or 22 })
		tween(r.key, 0.3, { TextColor3 = on and ink or INK.dim })
		if r.line then tween(r.line, 0.3, { TextColor3 = on and ink or INK.dim, TextStrokeTransparency = on and 0.35 or 0.72 }) end
		tween(r.slash, 0.3, { ImageColor3 = on and ink or INK.dim })
		tween(r.icon, 0.3, { ImageColor3 = on and ink or INK.dim, ImageTransparency = on and 0 or 0.12 })
		local boost = r.icon:FindFirstChild("Boost") :: ImageLabel?
		if boost then tween(boost, 0.3, { ImageColor3 = on and ink or INK.dim, ImageTransparency = on and 0.375 or 1 }) end
		if name == "Gun" then
			for _, p in ipairs(pips) do p.img.ImageColor3 = p.loaded and (on and INK.bone or INK.dim) or INK.faint end
			reloadTxt.TextColor3 = on and INK.bone or INK.dim
		end
	end
	ammoF.Visible = mode == "Gun" and not reloadTxt.Visible
	if changed then
		gunRow.icon.Visible = mode ~= "Gun"
	end
	UI.crosshair.Visible = mode == "Gun" and not UserInputService.TouchEnabled
	UserInputService.MouseIconEnabled = UI.shopOpen or mode ~= "Gun" or UserInputService.TouchEnabled
end

local lastAmmo = -1
function UI.setAmmo(ammo: number, clip: number, reloading: boolean)
	for i, p in ipairs(pips) do
		local loaded = i <= ammo
		if p.loaded and not loaded and not reloading then
			-- spent round: kick up and fade to ink
			p.scale.Scale = 1.7
			tween(p.scale, 0.35, { Scale = 1 }, BACK)
			p.img.Rotation = -25
			tween(p.img, 0.35, { Rotation = 0 }, BACK)
		end
		if loaded and not p.loaded then
			p.scale.Scale = 0.2
			tween(p.scale, 0.3, { Scale = 1 }, BACK, OUT, (i - 1) * 0.04)
		end
		p.loaded = loaded
		local on = currentMode == "Gun"
		tween(p.img, 0.2, { ImageColor3 = loaded and (on and INK.bone or INK.dim) or (ammo == 0 and INK.crimson or INK.faint) })
	end
	if reloading ~= reloadTxt.Visible then
		reloadTxt.Visible = reloading
		if reloading then
			reloadTxt.TextTransparency = 1
			tween(reloadTxt, 0.25, { TextTransparency = 0 })
		end
	end
	ammoF.Visible = currentMode == "Gun" and not reloading
	lastAmmo = ammo
end

function UI.cooldown(mode: string, duration: number)
	local r = rows[mode]
	if not r then return end
	r.charge.Size = UDim2.fromOffset(0, 2)
	r.charge.BackgroundTransparency = 0.1
	tween(r.charge, duration, { Size = UDim2.fromOffset(200, 2) }, Enum.EasingStyle.Linear)
	tween(r.charge, 0.25, { BackgroundTransparency = 1 }, QUAD, OUT, duration)
	r.scale.Scale = 1.04
	tween(r.scale, 0.25, { Scale = 1 }, BACK)
end

--------------------------------------------------------------------------- crosshair + hit marker
UI.crosshair = new("Frame", { Name = "Crosshair", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
	Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Visible = false, Parent = screen })
UI._ticks = {}
for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
	local vert = d[1] == 0
	table.insert(UI._ticks, { d = d, f = new("Frame", { Size = vert and UDim2.fromOffset(2, 7) or UDim2.fromOffset(7, 2), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, d[1] * 11, 0.5, d[2] * 11), BorderSizePixel = 0, BackgroundColor3 = INK.bone, BackgroundTransparency = 0.1, Parent = UI.crosshair }) })
end
-- movement inaccuracy: the ticks open up with the extra spread (degrees) and go crimson when it's bad
function UI.setSpread(deg: number)
	local r = 11 + deg * 2.4
	for _, t in ipairs(UI._ticks) do
		t.f.Position = UDim2.new(0.5, t.d[1] * r, 0.5, t.d[2] * r)
		t.f.BackgroundColor3 = deg > 4 and INK.crimson or INK.bone
	end
end
local crossScale = new("UIScale", { Parent = UI.crosshair })
-- blocked shot: crimson X over the crosshair + a ring where the round would actually land
local crossTicks = {}
for _, c in ipairs(UI.crosshair:GetChildren()) do if c:IsA("Frame") then table.insert(crossTicks, c) end end
local blockX = new("Frame", { Name = "Blocked", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26),
	BackgroundTransparency = 1, Parent = UI.crosshair })
local blockLines = {}
for _, r in ipairs({ 45, -45 }) do
	table.insert(blockLines, new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 3),
		Rotation = r, BorderSizePixel = 0, BackgroundColor3 = INK.crimson, BackgroundTransparency = 1, Parent = blockX }))
end
local blockScale = new("UIScale", { Parent = blockX })
local impactMark = new("Frame", { Name = "Impact", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1,
	Visible = false, Parent = screen }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	new("UIStroke", { Color = INK.crimson, Thickness = 2, Transparency = 0.15 }) })
local blockedState = false
function UI.setBlocked(blocked: boolean, impact: Vector2?)
	impactMark.Visible = blocked and impact ~= nil and UI.crosshair.Visible
	if impact then impactMark.Position = UDim2.fromOffset(impact.X, impact.Y) end
	if blocked == blockedState then return end
	blockedState = blocked
	for _, l in ipairs(blockLines) do tween(l, 0.12, { BackgroundTransparency = blocked and 0 or 1 }) end
	for _, t in ipairs(crossTicks) do tween(t, 0.12, { BackgroundTransparency = blocked and 0.75 or 0.1 }) end
	if blocked then
		blockScale.Scale = 1.5
		tween(blockScale, 0.25, { Scale = 1 }, BACK)
	end
end
local hitMarker = new("Frame", { Name = "HitMarker", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
	Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Rotation = 45, Parent = screen })
local hitScale = new("UIScale", { Parent = hitMarker })
local hitLines = {}
for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
	local vert = d[1] == 0
	table.insert(hitLines, new("Frame", { Size = vert and UDim2.fromOffset(3, 10) or UDim2.fromOffset(10, 3), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, d[1] * 10, 0.5, d[2] * 10), BorderSizePixel = 0, BackgroundColor3 = INK.bone, BackgroundTransparency = 1, Parent = hitMarker }))
end
function UI.hitMarker(_color: Color3, crit: boolean)
	local mp = UserInputService:GetMouseLocation()
	hitMarker.Position = UI.crosshair.Visible and UDim2.fromOffset(mp.X, mp.Y) or UDim2.fromScale(0.5, 0.5)
	hitScale.Scale = crit and 1.8 or 1.35
	tween(hitScale, 0.22, { Scale = 1 }, BACK)
	hitMarker.Rotation = crit and 20 or 45
	tween(hitMarker, 0.22, { Rotation = 45 }, BACK)
	for _, l in ipairs(hitLines) do
		l.BackgroundColor3 = crit and INK.crimson or INK.bone
		l.BackgroundTransparency = 0
		tween(l, 0.4, { BackgroundTransparency = 1 }, QUAD, IN)
	end
	crossScale.Scale = 1.35
	tween(crossScale, 0.2, { Scale = 1 }, BACK)
end

--------------------------------------------------------------------------- wallet (top-right): emblem with level, coins, XP, armory prompt
local walletC = cluster("Wallet", Vector2.new(1, 0), UDim2.new(1, -30, 0, 24), Vector2.new(60, 0))
local walletBody = new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromOffset(330, 140), Parent = walletC })
local emblem = new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6),
	Size = UDim2.fromOffset(84, 84), Parent = walletBody })
local emblemScale = new("UIScale", { Parent = emblem })
img(IMG.disc, { Size = UDim2.fromScale(0.86, 0.86), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ImageColor3 = INK.black, ImageTransparency = 0.05, Parent = emblem })
local ensoImg = img(IMG.enso, { Size = UDim2.fromScale(1, 1), ImageColor3 = INK.crimson, Parent = emblem })
local lvlTxt = text({ Text = "1", TextSize = 35, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Parent = emblem })

local coinRow = new("Frame", { Name = "Coins", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -102, 0, 12),
	Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, Parent = walletBody },
	{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
local ci = coin(20); ci.LayoutOrder = 1; ci.Parent = coinRow
local coinTxt = text({ LayoutOrder = 2, Text = "0", TextSize = 32, FontFace = F_BOLD, Parent = coinRow })
local coinScale = new("UIScale", { Parent = coinRow })
local xpTxt = text({ Text = track("LV 1  ·  0 / 100"), TextSize = 17, TextColor3 = INK.dim, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -104, 0, 48), Parent = walletBody })
local xpMeter = inkMeter(walletBody, 190, 8, INK.crimson)
xpMeter.root.AnchorPoint = Vector2.new(1, 0)
xpMeter.root.Position = UDim2.new(1, -100, 0, 72)
xpMeter.trailImg.ImageTransparency = 1

local shopBtn = new("TextButton", { Name = "ShopButton", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -4, 0, 100), Size = UDim2.fromOffset(200, 38), Parent = walletBody })
local shopKey = text({ Text = Keys.label("Armory"), TextSize = 16, FontFace = F_BOLD, TextColor3 = INK.bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 16, 0.5, 0), ZIndex = 3, Parent = shopBtn })
img(IMG.disc, { Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 16, 0.5, 0), ImageColor3 = INK.bone, ZIndex = 2, Parent = shopBtn })
local shopLbl = text({ Text = track("ARMORY", 4), TextSize = 24, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 38, 0.5, -2), Parent = shopBtn })
local shopLine = img(IMG.underline, { Size = UDim2.fromOffset(150, 10), Position = UDim2.new(0, 34, 1, -6), ImageColor3 = INK.crimson, Parent = shopBtn })
wipe(shopLine, true, 0, nil, true)
do
	local mapHint = text({ Name = "MapHint", Text = "", TextSize = 17, TextColor3 = INK.dim, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 144), Parent = walletBody })
	local function relabel()
		mapHint.Text = track(Keys.label("Map") .. "  ·  MAP", 2)
		shopKey.Text = Keys.label("Armory")
		shopKey.TextSize = #shopKey.Text > 1 and 11 or 16
	end
	Keys.Changed:Connect(relabel)
	relabel()
end
walletBody.Size = UDim2.fromOffset(330, 172)
local shopArrow = img(IMG.arrow, { Size = UDim2.fromOffset(26, 16), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, -4, 0.5, -2), ImageColor3 = INK.crimson,
	ImageTransparency = 1, Parent = shopBtn })
shopBtn.MouseEnter:Connect(function()
	wipe(shopLine, true, 0.35)
	tween(shopLbl, 0.25, { Position = UDim2.new(0, 44, 0.5, -2), TextColor3 = INK.bone })
	tween(shopArrow, 0.3, { ImageTransparency = 0, Position = UDim2.new(1, 4, 0.5, -2) })
end)
shopBtn.MouseLeave:Connect(function()
	tween(shopLbl, 0.3, { Position = UDim2.new(0, 38, 0.5, -2) })
	tween(shopArrow, 0.3, { ImageTransparency = 1, Position = UDim2.new(1, -4, 0.5, -2) })
end)

-- toasts live outside the canvas group so they can slide in from off-cluster
local toastsC = new("Frame", { Name = "Toasts", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -34, 0, 196), BackgroundTransparency = 1,
	Size = UDim2.fromOffset(320, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = screen },
	{ new("UIListLayout", { Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }) })
table.insert(scales, new("UIScale", { Parent = toastsC }))

local shown = { coins = -1 }
local coinNum = new("NumberValue", { Value = 0 })
coinNum.Changed:Connect(function(v) coinTxt.Text = fmt(v) end)
local xpFrac = new("NumberValue", { Value = 0 })
xpFrac.Changed:Connect(function(v) xpMeter.set(v) end)
local function refreshWallet(animate: boolean)
	local coins = player:GetAttribute("Coins") or 0
	local xp, nextXp, lvl = player:GetAttribute("XP") or 0, player:GetAttribute("XPNext") or 100, player:GetAttribute("Level") or 1
	if animate then tween(coinNum, 0.8, { Value = coins }, EXPO) else coinNum.Value = coins end
	if animate and shown.coins >= 0 and coins ~= shown.coins then
		coinScale.Scale = 1.18
		tween(coinScale, 0.45, { Scale = 1 }, BACK)
		ci.Rotation = -40
		tween(ci, 0.6, { Rotation = 0 }, BACK)
	end
	shown.coins = coins
	lvlTxt.Text = tostring(lvl)
	xpTxt.Text = track(("LV %d  ·  %s / %s"):format(lvl, fmt(xp), fmt(nextXp)))
	local f = math.clamp(xp / nextXp, 0, 1)
	if animate then tween(xpFrac, 0.6, { Value = f }) else xpFrac.Value = f end
end
for _, a in ipairs({ "Coins", "XP", "Level", "XPNext" }) do
	player:GetAttributeChangedSignal(a):Connect(function() refreshWallet(true) end)
end
refreshWallet(false)

local toastN = 0
local function toast(msg: string, color: Color3, withCoin: boolean)
	toastN += 1
	local holder = new("Frame", { LayoutOrder = toastN, BackgroundTransparency = 1, Size = UDim2.fromOffset(320, 30), ClipsDescendants = false, Parent = toastsC })
	local row = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 50, 0.5, 0),
		Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, Parent = holder })
	-- dark brush swipe sized to the text (scale-sized, so it doesn't feed back into the row's auto size)
	local brush = img(IMG.bar, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 18, 0.5, 0), Size = UDim2.new(1, 60, 1, 8),
		ImageColor3 = INK.black, ImageTransparency = 0.2, ZIndex = 0, Parent = row })
	wipe(brush, true, 0.4)
	local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 2, Parent = row },
		{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 7),
			SortOrder = Enum.SortOrder.LayoutOrder }) })
	local ic
	if withCoin then ic = coin(16); ic.LayoutOrder = 1; ic.ZIndex = 2; ic.Parent = inner end
	local l = text({ Text = msg, TextSize = 18, FontFace = F_BOLD, TextColor3 = color, LayoutOrder = 2, TextTransparency = 1, ZIndex = 2, Parent = inner })
	tween(row, 0.45, { Position = UDim2.new(1, 0, 0.5, 0) }, BACK)
	tween(l, 0.3, { TextTransparency = 0 })
	task.delay(1.8, function()
		tween(row, 0.35, { Position = UDim2.new(1, 0, 0.5, -14) }, QUAD, IN)
		tween(l, 0.3, { TextTransparency = 1 })
		if ic then tween(ic, 0.3, { ImageTransparency = 1 }) end
		wipe(brush, false, 0.35)
		task.wait(0.4)
		holder:Destroy()
	end)
end

--------------------------------------------------------------------------- level-up banner (top-centre)
local banner = new("CanvasGroup", { Name = "LevelUp", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 96),
	Size = UDim2.fromOffset(700, 190), BackgroundTransparency = 1, Visible = false, Parent = screen })
table.insert(scales, new("UIScale", { Parent = banner }))
local bannerBar = img(IMG.bar, { Size = UDim2.fromOffset(640, 110), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 96),
	ImageColor3 = INK.crimson, Parent = banner })
local bannerEnso = img(IMG.enso, { Size = UDim2.fromOffset(150, 150), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 96),
	ImageColor3 = INK.black, ImageTransparency = 0.15, Parent = banner })
local bannerTop = text({ Text = track("LEVEL UP", 4), TextSize = 16, TextColor3 = INK.bone, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Parent = banner })
local bannerNum = text({ Text = "2", TextSize = 72, FontFace = F_BOLD, TextColor3 = INK.bone, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 98), Parent = banner })
local bannerNumScale = new("UIScale", { Parent = bannerNum })
local bannerSub = text({ Text = "+50 COIN", TextSize = 15, TextColor3 = INK.bone, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 158), Parent = banner })
local bannerGen = 0

local function levelUp(level: number, coins: number)
	bannerGen += 1
	local gen = bannerGen
	bannerNum.Text = tostring(level)
	bannerSub.Text = track(("+%d COIN"):format(coins))
	banner.Visible = true
	banner.GroupTransparency = 0
	wipe(bannerBar, true, 0.55)
	bannerEnso.Rotation = 120
	bannerEnso.ImageTransparency = 1
	tween(bannerEnso, 0.9, { Rotation = 0, ImageTransparency = 0.15 }, QUINT, OUT, 0.1)
	bannerNumScale.Scale = 2.2
	bannerNum.TextTransparency = 1
	tween(bannerNumScale, 0.55, { Scale = 1 }, BACK, OUT, 0.18)
	tween(bannerNum, 0.25, { TextTransparency = 0 }, QUAD, OUT, 0.18)
	for i, l in ipairs({ bannerTop, bannerSub }) do
		l.TextTransparency = 1
		l.Position = l.Position + UDim2.fromOffset(0, i == 1 and 10 or -10)
		tween(l, 0.45, { TextTransparency = 0, Position = l.Position - UDim2.fromOffset(0, i == 1 and 10 or -10) }, QUINT, OUT, 0.3 + i * 0.08)
	end
	emblemScale.Scale = 1.45
	tween(emblemScale, 0.7, { Scale = 1 }, Enum.EasingStyle.Elastic)
	ensoImg.Rotation = 180
	tween(ensoImg, 0.9, { Rotation = 0 }, QUINT)
	sound("rbxasset://sounds/electronicpingshort.wav", 0.6, 0.8, screen)
	task.delay(2.4, function()
		if gen ~= bannerGen then return end
		tween(banner, 0.45, { GroupTransparency = 1 }, QUAD, IN)
		wipe(bannerBar, false, 0.45)
		task.wait(0.47)
		if gen == bannerGen then banner.Visible = false end
	end)
end

Fx.OnClientEvent:Connect(function(data)
	if data.kind == "Reward" then
		if data.coins and data.coins > 0 then toast("+" .. fmt(data.coins), INK.brass, true) end
		if data.xp and data.xp > 0 then
			toast(track("+" .. data.xp .. " XP" .. (data.reason and ("  ·  " .. UI.up(data.reason)) or ""), 1), INK.bone, false)
		end
	elseif data.kind == "LevelUp" then
		levelUp(data.level, data.coins or 0)
	end
end)

--------------------------------------------------------------------------- HUD intro (each spawn)
local function hudIntro()
	for i, c in ipairs(clusters) do
		c.group.GroupTransparency = 1
		c.group.Position = c.home + UDim2.fromOffset(c.from.X, c.from.Y)
		tween(c.group, 0.7, { Position = c.home }, QUINT, OUT, 0.15 + i * 0.09)
		tween(c.group, 0.5, { GroupTransparency = 0 }, QUAD, OUT, 0.15 + i * 0.09)
	end
	for _, r in pairs(rows) do
		if r.on then r.hl:FindFirstChild("Wipe").Offset = Vector2.new(-0.6, 0); wipe(r.hl, true, 0.6, 0.5) end
	end
end
player.CharacterAdded:Connect(function() task.wait(0.2); hudIntro() end)
hudIntro()
-- and once more when PLAY is pressed on the title screen (it covered the first one)
player:GetAttributeChangedSignal("InMenu"):Connect(function() if player:GetAttribute("InMenu") == false then hudIntro() end end)

--------------------------------------------------------------------------- vitals loop
local vit = { hp = 1, hpTrail = 1, hold = 0, st = 1, stTrail = 1, stHold = 0, flash = 0, shake = 0, lastHp = nil :: number? }
function UI.flashStamina()
	vit.flash = 1
	vit.shake = 0.3
	stV.valueScale.Scale = 1.3
	tween(stV.valueScale, 0.3, { Scale = 1 }, BACK)
end
RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and hum) then return end
	local now = os.clock()
	local hpFrac = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0
	if vit.lastHp and hum.Health < vit.lastHp - 0.5 then
		-- took damage: punch the number, flash it red, shake the cluster
		vit.hold = now + 0.5
		vit.shake = math.max(vit.shake, 0.22)
		hpV.valueScale.Scale = 1.3
		tween(hpV.valueScale, 0.35, { Scale = 1 }, BACK)
		hpV.value.TextColor3 = INK.crimson
		tween(hpV.value, 0.6, { TextColor3 = INK.bone })
	elseif vit.lastHp and hum.Health > vit.lastHp + 0.5 then
		hpV.meter.fillImg.ImageColor3 = INK.bone
		tween(hpV.meter.fillImg, 0.5, { ImageColor3 = INK.crimson })
	end
	vit.lastHp = hum.Health
	vit.hp += (hpFrac - vit.hp) * (1 - math.exp(-14 * dt))
	if hpFrac > vit.hpTrail then vit.hpTrail = hpFrac elseif now > vit.hold then vit.hpTrail += (hpFrac - vit.hpTrail) * (1 - math.exp(-4 * dt)) end
	hpV.meter.set(vit.hp)
	hpV.meter.trail(vit.hpTrail)
	local low = hpFrac < 0.3 and hum.Health > 0
	local pulse = low and (0.5 + 0.5 * math.sin(now * 7)) or 0
	hpV.value.Text = tostring(math.ceil(hum.Health))
	local vs = low and (1 - hpFrac / 0.3) * (0.55 + 0.45 * pulse) or 0
	vignette.Visible = vs > 0.01
	for _, e in ipairs(vignette:GetChildren()) do (e :: Frame).BackgroundTransparency = 1 - vs * 0.9 end

	local maxSt = char:GetAttribute("MaxStamina") or ST.Max
	local stFrac = math.clamp((char:GetAttribute("Stamina") or maxSt) / maxSt, 0, 1)
	if stFrac < vit.st - 0.02 then vit.stHold = now + 0.3 end
	vit.st += (stFrac - vit.st) * (1 - math.exp(-16 * dt))
	if stFrac > vit.stTrail then vit.stTrail = stFrac elseif now > vit.stHold then vit.stTrail += (stFrac - vit.stTrail) * (1 - math.exp(-5 * dt)) end
	stV.meter.set(vit.st)
	stV.meter.trail(vit.stTrail)
	local exhausted = char:GetAttribute("Exhausted") == true
	vit.flash = math.max(vit.flash - dt * 3, 0)
	local warn = math.max(vit.flash, exhausted and (0.5 + 0.5 * math.sin(now * 10)) or 0)
	stV.meter.fillImg.ImageColor3 = INK.bone:Lerp(INK.crimson, warn)
	stV.value.Text = exhausted and track("SPENT") or tostring(math.floor(stFrac * maxSt + 0.5))
	stV.value.TextColor3 = INK.bone:Lerp(INK.crimson, warn)
	if vit.shake > 0 then
		vit.shake -= dt
		vitalsBody.Position = UDim2.fromOffset(math.sin(now * 70) * 6 * (vit.shake / 0.3), 0)
	else
		vitalsBody.Position = UDim2.fromOffset(0, 0)
	end
	if UI.crosshair.Visible and not UI.shopOpen then
		local mp = UserInputService:GetMouseLocation()
		UI.crosshair.Position = UDim2.fromOffset(mp.X, mp.Y)
	end
end)

--------------------------------------------------------------------------- ARMORY (shop)
local shopGui = new("ScreenGui", { Name = "ApacheShop", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10, Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
local backdrop = new("TextButton", { Name = "Backdrop", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = INK.black, BackgroundTransparency = 1, Parent = shopGui })
local holder = new("Frame", { Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromOffset(1000, 600), BackgroundTransparency = 1, Parent = shopGui })
local holderScale = new("UIScale", { Parent = holder })
-- catches clicks on the window itself so they never reach the backdrop (only a click outside, or the arrow, closes it)
new("TextButton", { Name = "ClickCatcher", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = holder })
local win = new("CanvasGroup", { Name = "Window", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Parent = holder })
local winScale = new("UIScale", { Parent = win })
img(IMG.panel, { Name = "Paper", Size = UDim2.fromScale(1, 1), ImageTransparency = 0.04, Parent = win })
img(IMG.grain, { Name = "Grain", Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(160, 160),
	ImageColor3 = INK.bone, ImageTransparency = 0.82, Parent = win })
img(IMG.glow, { Name = "Glow", Size = UDim2.fromOffset(700, 500), Position = UDim2.fromOffset(-240, -220), ImageColor3 = INK.crimsonDeep, ImageTransparency = 0.6, Parent = win })
wipe(win, true, 0, nil, true)

-- header
local title = text({ Text = track("ARMORY", 3), TextSize = 42, FontFace = F_BOLD, Position = UDim2.fromOffset(118, 26), Parent = win })
local subtitle = text({ Text = track("EQUIP YOUR APACHE", 2), TextSize = 15, TextColor3 = INK.dim, Position = UDim2.fromOffset(122, 76), Parent = win })
local shopCoins = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -122, 0, 34),
	Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, Parent = win },
	{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder }) })
local sci = coin(20); sci.LayoutOrder = 1; sci.Parent = shopCoins
local shopCoinTxt = text({ LayoutOrder = 2, Text = "0", TextSize = 26, FontFace = F_BOLD, Parent = shopCoins })
local shopCoinScale = new("UIScale", { Parent = shopCoins })
local shopCoinNum = new("NumberValue", { Value = 0 })
shopCoinNum.Changed:Connect(function(v) shopCoinTxt.Text = fmt(v) end)

-- tabs with a sliding brush underline
local TAB_X = { 0, 150 }
local tabsF = new("Frame", { Name = "Tabs", BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 118), Size = UDim2.fromOffset(640, 40), Parent = win })
local tabLine = img(IMG.underline, { Size = UDim2.fromOffset(110, 12), Position = UDim2.fromOffset(-6, 30), ImageColor3 = INK.crimson, Parent = tabsF })
local tabs: { [string]: any } = {}
local activeTab = Config.Shop.Categories[1]
for i, cat in ipairs(Config.Shop.Categories) do
	local tb = new("TextButton", { Name = cat, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(TAB_X[i] or (i - 1) * 150, 0),
		Size = UDim2.fromOffset(130, 34), Parent = tabsF })
	local tl = text({ Text = track(UI.up(cat), 3), TextSize = 19, TextColor3 = INK.dim, Position = UDim2.fromOffset(0, 4), Parent = tb })
	tabs[cat] = { button = tb, label = tl, x = TAB_X[i] or (i - 1) * 150 }
	tb.MouseEnter:Connect(function() if activeTab ~= cat then tween(tl, 0.2, { TextColor3 = INK.bone }) end end)
	tb.MouseLeave:Connect(function() if activeTab ~= cat then tween(tl, 0.25, { TextColor3 = INK.dim }) end end)
end
img(IMG.underline, { Size = UDim2.fromOffset(896, 8), Position = UDim2.fromOffset(52, 164), ImageColor3 = INK.faint, ImageTransparency = 0.2, Parent = win })

--------------------------------------------------------------------------- settings: a gear in the Roblox top bar (next to the
-- menu / chat / voice buttons) that drops a small panel. Toggles save to the player's profile (player attributes Setting*).
do -- (scoped: the module's top level is near Luau's 200-local limit)
local GuiService = game:GetService("GuiService")
local topGui = new("ScreenGui", { Name = "ApacheTopbar", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 9, -- under the Armory (10)
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
-- round dark button in the style of Roblox's own top-bar buttons
local gear = new("ImageButton", { Name = "Settings", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(18, 18, 21),
	BackgroundTransparency = 0.3, Size = UDim2.fromOffset(44, 44), Image = "", Parent = topGui }, {
	new("UICorner", { CornerRadius = UDim.new(1, 0) }),
})
-- our own gear, drawn exactly centred so it spins on the spot (W:/Apache Revolver/icons/make_gear.py)
local gearIcon = img("rbxassetid://88026482364149", { Size = UDim2.fromOffset(26, 26),
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ImageColor3 = INK.bone, ScaleType = Enum.ScaleType.Fit, Parent = gear })
local panel = new("CanvasGroup", { Name = "Panel", BackgroundColor3 = INK.bg, BackgroundTransparency = 0.12, GroupTransparency = 1, Visible = false,
	Size = UDim2.fromOffset(380, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = topGui }, {
	new("UICorner", { CornerRadius = UDim.new(0, 10) }),
	new("UIStroke", { Color = INK.faint, Thickness = 1, Transparency = 0.2 }),
	new("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
text({ Text = track("SETTINGS", 3), TextSize = 18, FontFace = F_BOLD, LayoutOrder = 0, Parent = panel })
local settingsF = panel
-- the panel scales with the window like the rest of the HUD, and shrinks further if it wouldn't fit below the top bar
local panelScale = new("UIScale", { Parent = panel })
local panelTop = 0
local function fitPanel()
	local v = workspace.CurrentCamera.ViewportSize
	local s = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.5, 1.15) -- same curve as the HUD clusters
	local natural = panel.AbsoluteSize.Y / math.max(panelScale.Scale, 0.01) -- unscaled height
	if natural > 1 then s = math.min(s, (v.Y - panelTop - 12) / natural) end
	s = math.max(s, 0.4)
	if math.abs(panelScale.Scale - s) > 0.001 then panelScale.Scale = s end
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitPanel)
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
-- tiny keycap under the gear: the shortcut
local gearKey = new("Frame", { Name = "Key", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(18, 16), BackgroundColor3 = INK.bone,
	BackgroundTransparency = 0.1, Parent = topGui }, {
	new("UICorner", { CornerRadius = UDim.new(0, 4) }),
	new("TextLabel", { Name = "Label", Text = "L", TextSize = 11, FontFace = F_BOLD, TextColor3 = INK.bg, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }),
})
local function place()
	-- sit right after Roblox's own buttons, vertically centred in the top bar
	local ins = GuiService.TopbarInset
	local h = math.max(ins.Height, 44)
	local y = ins.Min.Y + (h - 44) / 2 + 5 -- +5: level with Roblox's own buttons (they sit 12 px down in the 58 px bar)
	gear.Position = UDim2.fromOffset(ins.Min.X + 6, y)
	gearKey.Position = UDim2.fromOffset(ins.Min.X + 6 + 22, y + 47)
	panel.Position = UDim2.fromOffset(ins.Min.X + 6, y + 70)
	panelTop = y + 70
	fitPanel()
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
place()
local open = false
local function setOpen(on: boolean)
	open = on
	player:SetAttribute("ApacheMenuOpen", on) -- the Alt shift lock frees the mouse while this is set
	if on then
		panel.Visible = true
		panel.Position = panel.Position - UDim2.fromOffset(0, 8)
		tween(panel, 0.25, { GroupTransparency = 0, Position = panel.Position + UDim2.fromOffset(0, 8) })
		UserInputService.MouseIconEnabled = true
	else
		tween(panel, 0.18, { GroupTransparency = 1 })
		task.delay(0.19, function() if not open then panel.Visible = false; place() end end)
		UserInputService.MouseIconEnabled = UI.shopOpen or currentMode ~= "Gun" or UserInputService.TouchEnabled
	end
	tween(gear, 0.2, { BackgroundTransparency = on and 0.05 or 0.3 })
	-- a full eighth-turn spin (one tooth) about the exact centre
	tween(gearIcon, 0.45, { Rotation = on and 45 or 0, ImageColor3 = on and INK.crimson or INK.bone }, BACK)
end
gear.Activated:Connect(function() setOpen(not open) end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Settings then setOpen(not open) end
end)
gear.MouseEnter:Connect(function() tween(gear, 0.15, { BackgroundTransparency = 0.1 }) end)
gear.MouseLeave:Connect(function() if not open then tween(gear, 0.2, { BackgroundTransparency = 0.3 }) end end)
UI.setSettingsOpen = setOpen
local SETTINGS = {
	{ key = "Hints", label = "CONTROL HINTS", desc = "The key list above ARMS, and the line under each weapon's name" },
	{ key = "Tracker", label = "MISSION TRACKER", desc = "Your three active missions on the left of the screen (J opens the journal)" },
}
local settingRows: { [string]: any } = {}
local function settingOn(key: string): boolean return player:GetAttribute("Setting" .. key) ~= false end
local function styleSetting(key: string, animate: boolean)
	local r = settingRows[key]
	if not r then return end
	local on = settingOn(key)
	local t = animate and 0.25 or 0
	tween(r.track, t, { BackgroundColor3 = on and INK.crimson or INK.faint })
	tween(r.knob, t, { Position = on and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) }, QUINT)
	r.state.Text = track(on and "ON" or "OFF", 2)
	r.state.TextColor3 = on and INK.bone or INK.dim
end
for i, s in ipairs(SETTINGS) do
	local row = new("TextButton", { Name = s.key, Text = "", AutoButtonColor = false, LayoutOrder = i, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.2,
		Size = UDim2.new(1, 0, 0, 62), Parent = settingsF }, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
	text({ Text = track(s.label, 2), TextSize = 17, FontFace = F_BOLD, Position = UDim2.fromOffset(14, 10), Parent = row })
	new("TextLabel", { Text = s.desc, TextSize = 13, TextColor3 = INK.dim, FontFace = F_REG, BackgroundTransparency = 1, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -120, 0, 26), Parent = row })
	local trk = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(56, 28),
		BackgroundColor3 = INK.crimson, Parent = row }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local knob = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, -25, 0.5, 0), Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = INK.bone, Parent = trk }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local state = text({ Text = "", TextSize = 14, FontFace = F_BOLD, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -80, 0.5, 0), Parent = row })
	settingRows[s.key] = { track = trk, knob = knob, state = state }
	row.Activated:Connect(function()
		local want = not settingOn(s.key)
		player:SetAttribute("Setting" .. s.key, want) -- instant locally; the server saves it
		styleSetting(s.key, true)
		task.spawn(function() pcall(function() ShopRemote:InvokeServer("Setting", s.key, want) end) end)
	end)
	player:GetAttributeChangedSignal("Setting" .. s.key):Connect(function() styleSetting(s.key, true) end)
	styleSetting(s.key, false)
end

-- Sound: master + music volume sliders. Dragging changes the player attribute at once (ApacheAudio applies it);
-- letting go saves it through ShopRemote "Volume".
text({ Text = track("SOUND", 2), TextSize = 15, FontFace = F_BOLD, TextColor3 = INK.dim, LayoutOrder = 10, Parent = settingsF })
for i, sl in ipairs({ { key = "Master", label = "MASTER VOLUME", def = 1 }, { key = "Music", label = "MUSIC VOLUME", def = 0.5 } }) do
	local attr = "Volume" .. sl.key
	local row = new("Frame", { Name = attr, LayoutOrder = 10 + i, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.2,
		Size = UDim2.new(1, 0, 0, 52), Parent = settingsF }, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
	text({ Text = track(sl.label, 2), TextSize = 15, FontFace = F_BOLD, Position = UDim2.fromOffset(14, 8), Parent = row })
	local pct = text({ Text = "", TextSize = 15, FontFace = F_BOLD, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 8), Parent = row })
	-- a tall invisible hit area around the thin line, so it's easy to grab
	local hit = new("TextButton", { Name = "Slider", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 26),
		Size = UDim2.new(1, -28, 0, 22), Parent = row })
	local line = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = INK.faint,
		BorderSizePixel = 0, Parent = hit }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local fillF = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK.crimson, BorderSizePixel = 0, Parent = line },
		{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local knob = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = INK.bone,
		Parent = line }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local function show()
		local v = player:GetAttribute(attr)
		v = type(v) == "number" and v or sl.def
		fillF.Size = UDim2.fromScale(v, 1)
		knob.Position = UDim2.fromScale(v, 0.5)
		pct.Text = ("%d%%"):format(math.floor(v * 100 + 0.5))
	end
	local dragging = false
	local function setFrom(x: number)
		local v = math.clamp((x - line.AbsolutePosition.X) / math.max(line.AbsoluteSize.X, 1), 0, 1)
		player:SetAttribute(attr, math.floor(v * 100 + 0.5) / 100)
	end
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	hit.InputBegan:Connect(function(input)
		if isPress(input) then dragging = true; setFrom(input.Position.X) end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then setFrom(input.Position.X) end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and isPress(input) then
			dragging = false
			local v = player:GetAttribute(attr)
			task.spawn(function() pcall(function() ShopRemote:InvokeServer("Volume", sl.key, v) end) end)
		end
	end)
	player:GetAttributeChangedSignal(attr):Connect(show)
	show()
end

-- Music: a small player. Song name and time on top, a progress line, then PREV / PLAY-PAUSE / NEXT in the middle and
-- LOOP (keep repeating this song; saved like the other settings) on the right.
-- ApacheAudio writes MusicNow (song name) and MusicTrack (its Sound), and listens for MusicPrev / MusicSkip (counters)
-- and MusicPaused (all local only).
do
	local ICON = { play = "rbxassetid://98320340933187", pause = "rbxassetid://105013742160654", next = "rbxassetid://115237897263672",
		prev = "rbxassetid://120202258975037", loop = "rbxassetid://104391101617867" } -- W:/Apache Revolver/icons/make_music_icons.py
	local row = new("Frame", { Name = "Music", LayoutOrder = 13, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.2,
		Size = UDim2.new(1, 0, 0, 100), Parent = settingsF }, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
	local now = new("TextLabel", { Name = "Song", Text = "", TextSize = 15, FontFace = F_BOLD, TextColor3 = INK.bone, BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -120, 0, 20), Parent = row })
	local time = new("TextLabel", { Name = "Time", Text = "0:00 / 0:00", TextSize = 13, FontFace = F_BOLD, TextColor3 = INK.dim, BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 9), Size = UDim2.fromOffset(100, 20), Parent = row })
	local bar = new("Frame", { Name = "Progress", BackgroundColor3 = INK.faint, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 36),
		Size = UDim2.new(1, -28, 0, 4), Parent = row }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local fill = new("Frame", { BackgroundColor3 = INK.crimson, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar },
		{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local function iconBtn(name: string, x: number, size: number, icon: string, round: boolean): ImageButton
		local b = new("ImageButton", { Name = name, AutoButtonColor = false, Image = "", AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, x, 0, 70), Size = UDim2.fromOffset(size, size), BackgroundColor3 = INK.bone,
			BackgroundTransparency = round and 0 or 1, Parent = row }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		img(icon, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(round and 0.5 or 0.72, round and 0.5 or 0.72),
			ImageColor3 = round and INK.bg or INK.bone, ScaleType = Enum.ScaleType.Fit, Parent = b })
		return b
	end
	local prev = iconBtn("Prev", -52, 30, ICON.prev, false)
	local playB = iconBtn("PlayPause", 0, 40, ICON.pause, true)
	local skip = iconBtn("Next", 52, 30, ICON.next, false)
	local loop = new("ImageButton", { Name = "Loop", AutoButtonColor = false, Image = "", AnchorPoint = Vector2.new(1, 0.5), BackgroundTransparency = 1,
		Position = UDim2.new(1, -12, 0, 70), Size = UDim2.fromOffset(30, 30), Parent = row })
	local loopIcon = img(ICON.loop, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8),
		ScaleType = Enum.ScaleType.Fit, Parent = loop })
	local loopDot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = INK.crimson, Parent = loop }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local function hover(b: GuiButton, icon: ImageLabel, base: Color3)
		b.MouseEnter:Connect(function() if b ~= playB then tween(icon, 0.12, { ImageColor3 = INK.crimson }) end end)
		b.MouseLeave:Connect(function() if b ~= playB then tween(icon, 0.15, { ImageColor3 = base }) end end)
	end
	hover(prev, prev.Icon :: ImageLabel, INK.bone)
	hover(skip, skip.Icon :: ImageLabel, INK.bone)
	local function mmss(t: number): string
		t = math.max(0, math.floor(t))
		return ("%d:%02d"):format(t // 60, t % 60)
	end
	local function sound(): Sound?
		local m = game:GetService("SoundService"):FindFirstChild("ApacheMaster")
		local mu = m and m:FindFirstChild("ApacheMusic")
		local s = mu and mu:FindFirstChild(tostring(player:GetAttribute("MusicTrack") or ""))
		return (s and s:IsA("Sound")) and s or nil
	end
	local function show(animate: boolean?)
		now.Text = UI.up((player:GetAttribute("MusicNow") :: string?) or "-")
		local on = player:GetAttribute("SettingLoopSong") == true
		local t = animate and 0.2 or 0
		tween(loopIcon, t, { ImageColor3 = on and INK.crimson or INK.dim })
		loopDot.Visible = on
		local p = player:GetAttribute("MusicPaused") == true;
		(playB.Icon :: ImageLabel).Image = p and ICON.play or ICON.pause
	end
	local function tick()
		local s = sound()
		local len = s and s.TimeLength or 0
		local pos = s and math.min(s.TimePosition, len) or 0
		time.Text = mmss(pos) .. " / " .. mmss(len)
		fill.Size = UDim2.fromScale(len > 0 and pos / len or 0, 1)
	end
	local function flash(b: GuiButton)
		local ic = b:FindFirstChild("Icon") :: ImageLabel?
		if ic and b ~= playB then ic.ImageColor3 = INK.crimson; tween(ic, 0.4, { ImageColor3 = INK.bone }) end
		if b == playB then playB.BackgroundColor3 = INK.crimson; tween(playB, 0.35, { BackgroundColor3 = INK.bone }) end
	end
	local function press(b: GuiButton, attr: string)
		b.Activated:Connect(function()
			player:SetAttribute(attr, ((player:GetAttribute(attr) :: number?) or 0) + 1)
			flash(b)
		end)
	end
	press(skip, "MusicSkip")
	press(prev, "MusicPrev")
	playB.Activated:Connect(function()
		player:SetAttribute("MusicPaused", player:GetAttribute("MusicPaused") ~= true)
		flash(playB)
	end)
	loop.Activated:Connect(function()
		local want = player:GetAttribute("SettingLoopSong") ~= true
		player:SetAttribute("SettingLoopSong", want) -- instant locally; the server saves it
		task.spawn(function() pcall(function() ShopRemote:InvokeServer("Setting", "LoopSong", want) end) end)
	end)
	player:GetAttributeChangedSignal("MusicNow"):Connect(function() show(false); tick() end)
	player:GetAttributeChangedSignal("MusicPaused"):Connect(function() show(false) end)
	player:GetAttributeChangedSignal("SettingLoopSong"):Connect(function() show(true) end)
	show(false)
	task.spawn(function() -- the clock only runs while the settings panel is open
		while row.Parent do
			if settingsF.Visible then tick() end
			task.wait(0.25)
		end
	end)
end

-- Controls: click a key, press the new one. Taking a key another action uses swaps the two. Esc cancels.
-- Saved to the profile through ShopRemote "Keybinds" (the server checks it with Keybinds.sanitize).
text({ Text = track("CONTROLS", 2), TextSize = 15, FontFace = F_BOLD, TextColor3 = INK.dim, LayoutOrder = 20, Parent = settingsF })
local keyList = new("ScrollingFrame", { Name = "Controls", LayoutOrder = 21, BackgroundTransparency = 1, BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, 200), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
	ScrollBarImageColor3 = INK.faint, Parent = settingsF }, {
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
-- while waiting for a key, a focused (invisible) TextBox makes every other script see the press as "processed" and ignore it
local capture = new("TextBox", { Name = "KeyCapture", Text = "", TextTransparency = 1, BackgroundTransparency = 1, ClearTextOnFocus = true,
	Size = UDim2.fromOffset(1, 1), Parent = topGui })
local keyBtns: { [string]: TextButton } = {}
local waiting: string? = nil
local function refreshKeys()
	for id, b in pairs(keyBtns) do
		local w = waiting == id
		b.Text = w and "PRESS A KEY" or Keys.label(id)
		b.BackgroundColor3 = w and INK.crimson or INK.bone
		b.TextColor3 = w and INK.bone or INK.bg
	end
	local gl = gearKey:FindFirstChild("Label") :: TextLabel?
	if gl then
		gl.Text = Keys.label("Settings")
		gearKey.Size = UDim2.fromOffset(math.max(18, 8 + 7 * #gl.Text), 16)
	end
end
local function sendKeys(over: { [string]: string })
	local json = HttpService:JSONEncode(over)
	player:SetAttribute("Keybinds", json) -- instant locally; the server checks and saves it
	task.spawn(function() pcall(function() ShopRemote:InvokeServer("Keybinds", "all", json) end) end)
end
for i, a in ipairs(Keys.Actions) do
	local row = new("Frame", { Name = a.Id, LayoutOrder = i, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.2,
		Size = UDim2.new(1, -8, 0, 30), Parent = keyList }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	new("TextLabel", { Text = UI.up(a.Label), TextSize = 14, FontFace = F_BOLD, TextColor3 = INK.bone, BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -130, 1, 0), Parent = row })
	local b = new("TextButton", { Name = "Key", AutoButtonColor = false, Text = "", TextSize = 13, FontFace = F_BOLD, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(112, 22), BackgroundColor3 = INK.bone, TextColor3 = INK.bg, Parent = row },
		{ new("UICorner", { CornerRadius = UDim.new(0, 4) }) })
	keyBtns[a.Id] = b
	b.Activated:Connect(function()
		waiting = (waiting ~= a.Id) and a.Id or nil
		refreshKeys()
		if waiting then capture:CaptureFocus() else capture:ReleaseFocus() end
	end)
end
local resetBtn = new("TextButton", { Name = "ResetKeys", LayoutOrder = 22, AutoButtonColor = false, Text = track("RESET KEYS TO DEFAULT", 1),
	TextSize = 13, FontFace = F_BOLD, TextColor3 = INK.bg, BackgroundColor3 = INK.bone, BackgroundTransparency = 0,
	Size = UDim2.new(1, 0, 0, 28), Parent = settingsF }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
resetBtn.Activated:Connect(function()
	waiting = nil
	capture:ReleaseFocus()
	sendKeys({})
	refreshKeys()
end)
capture.FocusLost:Connect(function() if waiting then waiting = nil; refreshKeys() end end)
UserInputService.InputBegan:Connect(function(input)
	if not waiting or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local id = waiting :: string
	waiting = nil
	capture:ReleaseFocus()
	local name = input.KeyCode.Name
	if input.KeyCode == Enum.KeyCode.Escape or not Keys.valid(name) then refreshKeys() return end
	local over = Keys.overrides()
	local old = Keys.name(id)
	for _, other in ipairs(Keys.Actions) do
		if other.Id ~= id and Keys.name(other.Id) == name then over[other.Id] = old end -- it was taken: swap
	end
	over[id] = name
	for k, v in pairs(over) do if Keys.Defaults[k] == v then over[k] = nil end end
	sendKeys(over)
	refreshKeys()
end)
Keys.Changed:Connect(refreshKeys)
refreshKeys()
end -- settings scope

-- list
local list = new("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(40, 182), Size = UDim2.fromOffset(560, 380), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = INK.crimson, ScrollBarImageTransparency = 0.3, CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = win },
	{ new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }), new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 6) }) })

-- preview pane (text in the canvas; the 3D viewport floats above it outside the canvas)
local pane = new("Frame", { Name = "Pane", BackgroundTransparency = 1, Position = UDim2.fromOffset(630, 182), Size = UDim2.fromOffset(330, 380), Parent = win })
img(IMG.disc, { Size = UDim2.fromOffset(250, 250), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 104), ImageColor3 = INK.black, ImageTransparency = 0.45, Parent = pane })
local paneEnso = img(IMG.enso, { Size = UDim2.fromOffset(270, 270), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 104), ImageColor3 = INK.crimson, ImageTransparency = 0.5, Parent = pane })
local pName = text({ Text = "", TextSize = 28, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 236), Parent = pane })
local pRarity = text({ Text = "", TextSize = 13, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 272), Parent = pane })
local pReq = text({ Text = "", TextSize = 12, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 292), Parent = pane })
local action = new("TextButton", { Name = "Action", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(300, 58), Parent = pane })
local actionBar = img(IMG.bar, { Size = UDim2.fromScale(1, 1), ImageColor3 = INK.crimson, Parent = action })
local actionTxt = text({ Text = "", TextSize = 19, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 2, Parent = action })
local actionScale = new("UIScale", { Parent = action })
local msg = text({ Name = "Message", Text = "", TextSize = 13, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), TextTransparency = 1, Parent = win })

local viewport = new("ViewportFrame", { Name = "Preview", BackgroundTransparency = 1, Position = UDim2.fromOffset(630 + 35, 182), Size = UDim2.fromOffset(260, 210),
	Ambient = Color3.fromRGB(170, 160, 155), LightColor = Color3.fromRGB(255, 236, 220), LightDirection = Vector3.new(-1, -1.2, -0.6), ImageTransparency = 1, ZIndex = 3, Parent = holder })
local vpCam = new("Camera", { FieldOfView = 28, Parent = viewport })
viewport.CurrentCamera = vpCam
local vpWorld = new("WorldModel", { Parent = viewport })
local trailFx = img(IMG.bar, { Name = "TrailPreview", Size = UDim2.fromOffset(250, 46), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(630 + 165, 286),
	Rotation = -12, ImageTransparency = 1, ZIndex = 3, Parent = holder })
local trailGrad = new("UIGradient", { Parent = trailFx })

-- emblem stamped over the top-left corner + brush-arrow close, both outside the canvas so they can overhang
local sEmblem = new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(60, 52),
	Size = UDim2.fromOffset(136, 136), ZIndex = 4, Parent = holder })
local sEmblemScale = new("UIScale", { Parent = sEmblem })
local sDisc = img(IMG.disc, { Size = UDim2.fromScale(0.84, 0.84), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ImageColor3 = INK.black, Parent = sEmblem })
local sEnso = img(IMG.enso, { Size = UDim2.fromScale(1, 1), ImageColor3 = INK.crimson, Parent = sEmblem })
-- the Apache itself (the 2D side-view mode icon) instead of the old generic revolver
local sIcon = img((Config.ModeIcons and Config.ModeIcons.Gun) or "", { Size = UDim2.fromScale(0.7, 0.7), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
	ImageColor3 = INK.bone, ScaleType = Enum.ScaleType.Fit, Parent = sEmblem })
local closeBtn = new("ImageButton", { Name = "Close", Image = IMG.arrow, ImageColor3 = INK.crimson, BackgroundTransparency = 1, AutoButtonColor = false,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 24), Size = UDim2.fromOffset(84, 52), ZIndex = 4, Parent = holder })
local closeHome = closeBtn.Position
closeBtn.MouseEnter:Connect(function() tween(closeBtn, 0.25, { Position = closeHome + UDim2.fromOffset(8, 0), Rotation = 8, ImageColor3 = INK.bone }, BACK) end)
closeBtn.MouseLeave:Connect(function() tween(closeBtn, 0.3, { Position = closeHome, Rotation = 0, ImageColor3 = INK.crimson }) end)

-- weapon preview model per skin
local PART_SLOT = { FrameMesh = "Frame", FrameDetailMesh = "Detail", HammerMesh = "Detail", TriggerMesh = "Detail",
	CylinderMesh = "Cylinder", KnucklesMesh = "Knuckles", BladeMesh = "Blade" }
local BASE_MAT = { Frame = Enum.Material.Metal, Detail = Enum.Material.Metal, Cylinder = Enum.Material.SmoothPlastic,
	Knuckles = Enum.Material.Metal, Blade = Enum.Material.Foil }
local vp = { model = nil :: Model?, pivot = CFrame.new(), base = CFrame.new() }
local function showWeapon(item: any)
	vpWorld:ClearAllChildren()
	vp.model = nil
	vp.id = item.Id
	local src = StarterPack:FindFirstChild(Config.ToolName) or player.Backpack:FindFirstChild(Config.ToolName)
	if not src then return end
	local handle = src:FindFirstChild("Handle") :: BasePart
	local m = Instance.new("Model")
	for _, p in ipairs(src:GetChildren()) do
		if p:IsA("MeshPart") then
			local c = p:Clone()
			for _, ch in ipairs(c:GetChildren()) do if not ch:IsA("SurfaceAppearance") then ch:Destroy() end end
			c.Anchored = true
			c.CFrame = handle.CFrame:ToObjectSpace(p.CFrame)
			Config.SkinPart(c, item) -- tinted PBR texture, same as the real weapon
			c.Parent = m
		end
	end
	m.Parent = vpWorld
	local cf, size = m:GetBoundingBox()
	-- far enough back that the whole gun stays in frame through a full spin (it turns about the vertical axis)
	local rh = math.sqrt(size.X * size.X + size.Z * size.Z) / 2 -- radius of the spin
	local ry = size.Y / 2
	local halfV = math.rad(vpCam.FieldOfView / 2)
	local halfH = math.atan(math.tan(halfV) * viewport.AbsoluteSize.X / math.max(viewport.AbsoluteSize.Y, 1))
	if viewport.AbsoluteSize.Y < 1 then halfH = math.atan(math.tan(halfV) * 260 / 210) end
	local dist = (math.max(rh / math.tan(halfH), ry / math.tan(halfV)) + rh) * 1.08
	vpCam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(-1, 0.2, 0).Unit * dist, cf.Position)
	vp.model, vp.pivot, vp.base = m, CFrame.new(cf.Position), m:GetPivot()
end

local entries: { [string]: any } = {}
local order: { string } = {}
local selected: { [string]: string } = {}
local function owned(): { [string]: boolean }
	local ok, t = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("Owned") or "{}")
	return ok and t or {}
end
local function stateOf(it: any): string
	local have = owned()
	local coins, lvl = player:GetAttribute("Coins") or 0, player:GetAttribute("Level") or 1
	if it.Category == "Crates" then
		if player:GetAttribute("CratesRestricted") ~= false then return "restricted" end
		return coins < it.Price and "poor" or "open"
	elseif it.Category == "Coins" then
		return "robux"
	end
	if (it.Category == "Skins" and player:GetAttribute("Skin") == it.Id) or (it.Category == "Trails" and player:GetAttribute("Trail") == it.Id) then return "equipped" end
	if have[it.Id] then return "owned" end
	if it.CrateOnly then return "crateonly" end
	if lvl < it.Level then return "locked" end
	if coins < it.Price then return "poor" end
	return "buy"
end

-- crates: the odds list (shown before every open) and the roll; coin packs: the amount, big
UI.crate = { gen = 0, busy = false, rows = {} } -- (on UI: the module is at Luau's 200-local limit)
UI.crate.frame = new("Frame", { Name = "Odds", Visible = false, BackgroundColor3 = INK.bg, BackgroundTransparency = 0.15, Position = UDim2.fromOffset(15, 0),
	Size = UDim2.fromOffset(300, 226), ZIndex = 3, Parent = pane }, {
	new("UICorner", { CornerRadius = UDim.new(0, 8) }),
	new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
	new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }),
})
UI.crate.big = text({ Name = "PackAmount", Text = "", TextSize = 46, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 104),
	Visible = false, ZIndex = 3, Parent = pane })
function UI.crate.build(it: any)
	for _, c in ipairs(UI.crate.frame:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	UI.crate.rows = {}
	text({ Text = track("DROP ODDS", 2), TextSize = 12, TextColor3 = INK.dim, LayoutOrder = 0, ZIndex = 3, Parent = UI.crate.frame })
	local have, total = owned(), 0
	for _, e in ipairs(it.Pool) do total += e[2] end
	for i, e in ipairs(it.Pool) do
		local drop = Config.ShopItem(e[1])
		if not drop then continue end
		local r = new("Frame", { LayoutOrder = i, BackgroundColor3 = INK.crimson, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), ZIndex = 3,
			Parent = UI.crate.frame }, { new("UICorner", { CornerRadius = UDim.new(0, 4) }) })
		text({ Text = track(UI.up(drop.Name), 1) .. (have[drop.Id] and "   · OWNED" or ""), TextSize = 14, FontFace = F_BOLD,
			TextColor3 = RARITY[drop.Rarity] or INK.bone, Position = UDim2.fromOffset(6, 4), ZIndex = 4, Parent = r })
		text({ Text = ("%g%%"):format(math.floor(e[2] / total * 1000 + 0.5) / 10), TextSize = 14, FontFace = F_BOLD, AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4), ZIndex = 4, Parent = r })
		UI.crate.rows[i] = r
	end
end

local function flashMsg(s: string, good: boolean)
	msg.Text = track(UI.up(s), 1)
	msg.TextColor3 = good and INK.bone or INK.crimson
	msg.TextTransparency = 0
	msg.Position = UDim2.new(0.5, 0, 1, -12)
	tween(msg, 0.3, { Position = UDim2.new(0.5, 0, 1, -18) }, BACK)
	tween(msg, 1.4, { TextTransparency = 1 }, QUAD, IN, 1)
end

local refreshPane
local function styleRow(e: any)
	local st = stateOf(e.item)
	e.state = st
	local right = e.right
	e.coin.Visible = st == "buy" or st == "poor" or st == "open"
	if st == "equipped" then right.Text = track("EQUIPPED"); right.TextColor3 = INK.crimson
	elseif st == "restricted" then right.Text = track("UNAVAILABLE"); right.TextColor3 = INK.dim
	elseif st == "robux" then right.Text = ("R$ %d"):format(e.item.Robux); right.TextColor3 = INK.bone
	elseif st == "crateonly" then right.Text = track("CRATE DROP"); right.TextColor3 = INK.faint:Lerp(INK.dim, 0.5)
	elseif st == "owned" then right.Text = track("OWNED"); right.TextColor3 = INK.dim
	elseif st == "locked" then right.Text = track(("LEVEL %d"):format(e.item.Level)); right.TextColor3 = INK.faint:Lerp(INK.dim, 0.5)
	else right.Text = e.item.Price == 0 and track("FREE") or fmt(e.item.Price); right.TextColor3 = st == "poor" and INK.crimson or INK.bone end
	local sel = selected[e.item.Category] == e.item.Id
	e.name.TextColor3 = (sel or e.hover) and INK.bone or (st == "locked" and INK.dim or INK.bone:Lerp(INK.dim, 0.35))
	e.slash.ImageColor3 = (sel or st == "equipped") and INK.crimson or INK.faint:Lerp(INK.dim, 0.5)
end

local function selectItem(id: string, animate: boolean)
	local e = entries[id]
	if not e then return end
	local prev = selected[e.item.Category]
	selected[e.item.Category] = id
	if prev and entries[prev] and prev ~= id then
		local p = entries[prev]
		wipe(p.hl, false, 0.25)
		tween(p.content, 0.3, { Position = UDim2.fromOffset(0, 0) })
		styleRow(p)
	end
	if prev ~= id or not animate then
		e.hl.ImageColor3 = INK.crimson
		wipe(e.hl, true, animate and 0.4 or 0, nil, not animate)
		tween(e.content, 0.35, { Position = UDim2.fromOffset(10, 0) })
	end
	styleRow(e)
	refreshPane(animate)
end

for i, it in ipairs(Config.Shop.Items) do
	local rar = RARITY[it.Rarity] or INK.dim
	local row = new("CanvasGroup", { Name = it.Id, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 56), Parent = list })
	local btn = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = row })
	local content = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = row })
	local hl = img(IMG.bar, { Size = UDim2.new(1, 0, 1, 0), ImageColor3 = INK.crimson, ImageTransparency = 0.55, Parent = content })
	wipe(hl, false, 0, nil, true)
	local slash = img(IMG.slash, { Size = UDim2.fromOffset(11, 24), Position = UDim2.new(0, 16, 0.5, -12), ImageColor3 = INK.dim, ZIndex = 2, Parent = content })
	local name = text({ Text = track(UI.up(it.Name)), TextSize = 20, FontFace = F_BOLD, Position = UDim2.fromOffset(38, 7), ZIndex = 2, Parent = content })
	local kind = it.Category == "Crates" and ("%d POSSIBLE DROPS"):format(#it.Pool) or it.Category == "Coins" and (fmt(it.Coins) .. " COINS")
		or (UI.up(it.Rarity) .. "  ·  " .. (it.Category == "Skins" and "SKIN" or "TRAIL") .. (it.CrateOnly and "  ·  CRATE ONLY" or ""))
	text({ Text = track(kind, 1), TextSize = 11, TextColor3 = rar,
		Position = UDim2.fromOffset(40, 33), ZIndex = 2, Parent = content })
	local rightF = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X, ZIndex = 2, Parent = content },
		{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local c = coin(15); c.LayoutOrder = 1; c.ZIndex = 2; c.Parent = rightF
	local right = text({ Text = "", TextSize = 16, FontFace = F_BOLD, LayoutOrder = 2, ZIndex = 2, Parent = rightF })
	local e = { item = it, row = row, content = content, hl = hl, slash = slash, name = name, right = right, coin = c, state = "buy", hover = false }
	entries[it.Id] = e
	table.insert(order, it.Id)
	btn.MouseEnter:Connect(function()
		e.hover = true
		if selected[it.Category] ~= it.Id then
			hl.ImageColor3 = INK.bone
			hl.ImageTransparency = 0.9
			wipe(hl, true, 0.3)
			tween(content, 0.25, { Position = UDim2.fromOffset(6, 0) })
		end
		styleRow(e)
	end)
	btn.MouseLeave:Connect(function()
		e.hover = false
		if selected[it.Category] ~= it.Id then
			wipe(hl, false, 0.25)
			tween(content, 0.3, { Position = UDim2.fromOffset(0, 0) })
		end
		styleRow(e)
	end)
	btn.Activated:Connect(function()
		if UI.crate.phase == "roll" then return end -- a crate is rolling: the pane is busy
		UI.crate.endReveal() -- a drop on show gives way to the new pick
		hl.ImageTransparency = 0.55
		selectItem(it.Id, true)
	end)
end

local function setActionLook(st: string, it: any)
	local label, color, tr = "", INK.crimson, 0
	if st == "equipped" then label, color, tr = "EQUIPPED", INK.faint, 0.1
	elseif st == "owned" then label, color = "EQUIP", INK.bone
	elseif st == "open" then label = ("OPEN  ·  %s"):format(fmt(it.Price))
	elseif st == "restricted" then label, color, tr = "NOT AVAILABLE", INK.faint, 0.1
	elseif st == "robux" then label = ("BUY  ·  R$ %d"):format(it.Robux)
	elseif st == "crateonly" then label, color, tr = "FOUND IN CRATES", INK.faint, 0.1
	elseif st == "locked" then label, color, tr = ("REQUIRES LEVEL %d"):format(it.Level), INK.faint, 0.1
	elseif st == "poor" then label, color, tr = ("NEED %s"):format(fmt(it.Price)), INK.crimsonDeep, 0.15
	else label = it.Price == 0 and "CLAIM" or ("PURCHASE  ·  %s"):format(fmt(it.Price)) end
	actionTxt.Text = track(label, 2)
	actionTxt.TextColor3 = (st == "owned") and INK.bg or INK.bone
	tween(actionBar, 0.25, { ImageColor3 = color, ImageTransparency = tr })
end

refreshPane = function(animate: boolean)
	if UI.crate.busy then return end -- a crate roll owns the pane until it's revealed
	local id = selected[activeTab]
	local e = id and entries[id]
	if not e then return end
	local it = e.item
	pName.Text = track(UI.up(it.Name), 2)
	pRarity.Text = track(UI.up(it.Rarity), 3)
	pRarity.TextColor3 = RARITY[it.Rarity] or INK.dim
	pReq.Text = it.CrateOnly and track("ONLY DROPS FROM CRATES", 1) or it.Level > 1 and track(("UNLOCKS AT LEVEL %d"):format(it.Level), 1) or track("AVAILABLE TO ALL", 1)
	setActionLook(e.state, it)
	UI.crate.frame.Visible = it.Category == "Crates"
	UI.crate.big.Visible = it.Category == "Coins"
	if it.Category == "Crates" or it.Category == "Coins" then
		vpWorld:ClearAllChildren(); vp.model = nil
		trailFx.ImageTransparency = 1
		if it.Category == "Crates" then
			UI.crate.build(it)
			pRarity.Text = track("ONE RANDOM DROP", 2); pRarity.TextColor3 = INK.bone
			pReq.Text = e.state == "restricted" and track("NOT AVAILABLE FOR YOUR ACCOUNT", 1)
				or track(("DUPLICATES GIVE %s COINS OR MORE"):format(fmt(Config.CrateMinRefund(it))), 1)
		else
			UI.crate.big.Text = "+" .. fmt(it.Coins)
			UI.crate.big.TextColor3 = RARITY[it.Rarity] or INK.bone
			pRarity.Text = track(fmt(it.Coins) .. " COINS", 2)
			pReq.Text = track(("R$ %d  ·  PAID WITH ROBUX"):format(it.Robux), 1)
		end
	elseif it.Category == "Skins" then
		if animate or not vp.model or vp.id ~= it.Id then showWeapon(it) end -- (also when the profile's skin arrived after the first build)
		trailFx.ImageTransparency = 1
	else
		vpWorld:ClearAllChildren(); vp.model = nil
		local seq = it.Trail and Config.TrailSequence(it.Id, Config.Modes.Knife.Color) or ColorSequence.new(INK.crimson, INK.bone)
		trailGrad.Color = seq
	end
	if animate and UI.shopOpen then
		for i, l in ipairs({ pName, pRarity, pReq }) do
			l.TextTransparency = 1
			local home = UDim2.new(0.5, 0, 0, l.Position.Y.Offset)
			l.Position = home + UDim2.fromOffset(18, 0)
			tween(l, 0.4, { Position = home, TextTransparency = 0 }, QUINT, OUT, (i - 1) * 0.05)
		end
		viewport.ImageTransparency = 1
		tween(viewport, 0.35, { ImageTransparency = 0 })
		if it.Category == "Trails" then
			trailFx.ImageTransparency = 0
			wipe(trailFx, true, 0.5)
		end
		UI.ringSpeed = 220 -- a kick that settles back into the slow turn
	end
end

-- opening a crate is staged over the whole window by ApacheCrates (crate bursts, reel, reveal); while it plays the pane is
-- "busy" and phase is "roll". Closing the Armory ends it at once: the server granted the drop before the show started.
UI.crate.stage = require(script.Parent:WaitForChild("ApacheCrates"))
function UI.crate.endReveal() UI.crate.stage.cancel() end
function UI.crate.reel(it: any, res: any, done: () -> ())
	local drop = Config.ShopItem(res.item)
	if not drop then UI.crate.busy = false; done() return end
	UI.crate.busy = true
	UI.crate.phase = "roll"
	UI.crate.stage.play({ holder = holder, hide = { win, viewport, trailFx, sEmblem, closeBtn }, crate = it, drop = drop, res = res, onClose = function(equip: boolean)
		UI.crate.busy = false
		UI.crate.phase = nil
		done()
		flashMsg(res.dup and ("Duplicate " .. drop.Name .. ": +" .. fmt(res.refund or 0) .. " coins") or ("You found " .. drop.Name .. "!"), true)
		if equip then
			task.spawn(function()
				local ok, ans = ShopRemote:InvokeServer("Equip", drop.Id)
				flashMsg(ok and (drop.Name .. " equipped") or tostring(ans), ok == true)
			end)
		end
		if UI.shopOpen then UI.crate.refresh() end
	end })
end
do -- a Robux coin pack went through
	local fxr = Apache:WaitForChild("Remotes"):WaitForChild("Fx") :: RemoteEvent
	fxr.OnClientEvent:Connect(function(data)
		if type(data) == "table" and data.kind == "CoinPack" then
			flashMsg("+" .. fmt(data.coins or 0) .. " coins. Thank you!", true)
			shopCoinScale.Scale = 1.25
			tween(shopCoinScale, 0.5, { Scale = 1 }, BACK)
		end
	end)
end

local function refreshAll()
	for _, e in pairs(entries) do styleRow(e) end
	local coins = player:GetAttribute("Coins") or 0
	if UI.shopOpen then tween(shopCoinNum, 0.6, { Value = coins }, EXPO) else shopCoinNum.Value = coins end
	refreshPane(false)
end

UI.crate.refresh = refreshAll

local function visibleRows(): { any }
	local out = {}
	for _, id in ipairs(order) do
		local e = entries[id]
		local on = e.item.Category == activeTab
		e.row.Visible = on
		if on then table.insert(out, e) end
	end
	return out
end
local function cascadeRows(delay0: number)
	for i, e in ipairs(visibleRows()) do
		e.row.GroupTransparency = 1
		e.row.Position = UDim2.fromOffset(-24, 0)
		tween(e.row, 0.45, { GroupTransparency = 0 }, QUAD, OUT, delay0 + (i - 1) * 0.045)
	end
end

local function setTab(cat: string, animate: boolean)
	activeTab = cat
	for name, t in pairs(tabs) do
		tween(t.label, 0.25, { TextColor3 = name == cat and INK.bone or INK.dim })
	end
	local t = tabs[cat]
	tween(tabLine, 0.45, { Position = UDim2.fromOffset(t.x - 6, 30), Size = UDim2.fromOffset(t.label.AbsoluteSize.X > 0 and t.label.AbsoluteSize.X / holderScale.Scale + 14 or 110, 12) }, QUINT)
	visibleRows()
	if not selected[cat] then
		local first
		for _, id in ipairs(order) do
			local e = entries[id]
			if e.item.Category == cat then
				first = first or id
				if stateOf(e.item) == "equipped" then selected[cat] = id break end
			end
		end
		selected[cat] = selected[cat] or first
	end
	for _, e in pairs(entries) do
		local sel = selected[e.item.Category] == e.item.Id
		e.hl.ImageColor3 = INK.crimson
		e.hl.ImageTransparency = 0.55
		wipe(e.hl, sel, 0, nil, true)
		e.content.Position = UDim2.fromOffset(sel and 10 or 0, 0)
	end
	refreshAll()
	if animate then cascadeRows(0.05) end
	refreshPane(animate)
	list.CanvasPosition = Vector2.zero
end
for name, t in pairs(tabs) do t.button.Activated:Connect(function()
	if activeTab == name or UI.crate.phase == "roll" then return end
	UI.crate.endReveal()
	setTab(name, true)
end) end
for _, a in ipairs({ "Coins", "Level", "Owned", "Skin", "Trail", "CratesRestricted" }) do
	player:GetAttributeChangedSignal(a):Connect(function() if UI.shopOpen then refreshAll() end end)
end

action.MouseEnter:Connect(function() tween(actionScale, 0.2, { Scale = 1.04 }, BACK) end)
action.MouseLeave:Connect(function() tween(actionScale, 0.25, { Scale = 1 }) end)
local busy = false
action.Activated:Connect(function()
	local id = selected[activeTab]
	local e = id and entries[id]
	if not e or busy then return end
	local it, st = e.item, e.state
	actionScale.Scale = 0.94
	tween(actionScale, 0.35, { Scale = 1.04 }, BACK)
	if st == "equipped" then return end
	if st == "restricted" then flashMsg("Crates aren't available for your account", false) return end
	if st == "crateonly" then flashMsg(it.Name .. " only drops from crates", false) return end
	if st == "robux" then
		if (it.ProductId or 0) == 0 then flashMsg("Coin packs aren't on sale yet", false) return end
		game:GetService("MarketplaceService"):PromptProductPurchase(player, it.ProductId)
		return
	end
	if st == "open" then
		busy = true
		UI.crate.busy = true -- hold the odds list as it is (the coin / owned updates land before the roll)
		local ok, res = ShopRemote:InvokeServer("Open", it.Id)
		if not ok or type(res) ~= "table" then
			busy = false
			UI.crate.busy = false
			flashMsg(tostring(res), false)
			refreshAll()
			return
		end
		UI.crate.reel(it, res, function() busy = false; for _, x in pairs(entries) do styleRow(x) end end)
		return
	end
	if st == "locked" then flashMsg(("Reach level %d to unlock %s"):format(it.Level, it.Name), false) return end
	if st == "poor" then
		flashMsg("Not enough coin", false)
		shopCoinScale.Scale = 1.15
		tween(shopCoinScale, 0.35, { Scale = 1 }, BACK)
		shopCoinTxt.TextColor3 = INK.crimson
		tween(shopCoinTxt, 0.6, { TextColor3 = INK.bone })
		return
	end
	busy = true
	local verb = st == "buy" and "Buy" or "Equip"
	local ok, res = ShopRemote:InvokeServer(verb, it.Id)
	busy = false
	if ok then
		flashMsg(verb == "Buy" and ("Unlocked " .. it.Name) or (it.Name .. " equipped"), true)
		sound("rbxasset://sounds/electronicpingshort.wav", 0.5, verb == "Buy" and 1.1 or 1.4, shopGui)
		-- stamp: emblem pulse + ink burst behind the button
		sEmblemScale.Scale = 1.25
		tween(sEmblemScale, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
		sEnso.Rotation = 90
		tween(sEnso, 0.55, { Rotation = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		wipe(actionBar, true, 0.4)
	else
		flashMsg(tostring(res), false)
	end
	refreshAll()
	styleRow(e)
	setActionLook(e.state, it)
end)

-- open / close
local blur = Lighting:FindFirstChild("ApacheShopBlur") or new("BlurEffect", { Name = "ApacheShopBlur", Size = 0, Parent = Lighting })
local shopGen = 0
function UI.setShop(open: boolean)
	if open == UI.shopOpen then return end
	UI.shopOpen = open
	shopGen += 1
	local gen = shopGen
	if open then
		UI.crate.endReveal()
		selected = {} -- reopen on whatever is equipped
		shopGui.Enabled = true
		UserInputService.MouseIconEnabled = true
		backdrop.BackgroundTransparency = 1
		tween(backdrop, 0.35, { BackgroundTransparency = 0.3 })
		tween(blur, 0.4, { Size = 18 })
		-- window: fade + rise + ink wipe
		win.GroupTransparency = 1
		win.Position = UDim2.fromOffset(0, 28)
		winScale.Scale = 0.97
		tween(win, 0.35, { GroupTransparency = 0 }, QUAD)
		tween(win, 0.65, { Position = UDim2.fromOffset(0, 0) }, QUINT)
		tween(winScale, 0.65, { Scale = 1 }, QUINT)
		wipe(win, true, 0.6)
		-- emblem stamps down
		sEmblemScale.Scale = 1.8
		sEmblem.Rotation = -25
		for _, i in ipairs({ sDisc, sEnso, sIcon }) do i.ImageTransparency = 1; tween(i, 0.3, { ImageTransparency = 0 }, QUAD, OUT, 0.12) end
		tween(sEmblemScale, 0.55, { Scale = 1 }, BACK, OUT, 0.12)
		tween(sEmblem, 0.7, { Rotation = 0 }, QUINT, OUT, 0.12)
		sEnso.Rotation = 140
		tween(sEnso, 0.8, { Rotation = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0.12)
		-- header slides in
		for i, l in ipairs({ title, subtitle }) do
			local home = l.Position
			l.Position = home + UDim2.fromOffset(-22, 0)
			l.TextTransparency = 1
			tween(l, 0.55, { Position = home, TextTransparency = 0 }, QUINT, OUT, 0.18 + i * 0.06)
		end
		-- close arrow flies in
		closeBtn.Position = closeHome + UDim2.fromOffset(40, 0)
		closeBtn.ImageTransparency = 1
		tween(closeBtn, 0.55, { Position = closeHome, ImageTransparency = 0 }, QUINT, OUT, 0.3)
		setTab(activeTab, false)
		cascadeRows(0.3)
		-- preview
		viewport.ImageTransparency = 1
		tween(viewport, 0.5, { ImageTransparency = 0 }, QUAD, OUT, 0.42)
		if activeTab == "Trails" then trailFx.ImageTransparency = 0; wipe(trailFx, true, 0.6, 0.42) end
		-- the preview's red circle unwinds into place: eased at both ends and fading in, so it glides instead of snapping
		-- the preview's red circle: a quick, even unwind that glides to a stop (Sine out: no slow start, no hard snap)
		UI.ringSpeed = 320
		paneEnso.ImageTransparency = 1
		tween(paneEnso, 0.45, { ImageTransparency = 0.5 }, QUAD, OUT, 0.15)
		actionScale.Scale = 0.8
		tween(actionScale, 0.5, { Scale = 1 }, BACK, OUT, 0.5)
		wipe(actionBar, true, 0.5, 0.5)
		shopCoinNum.Value = 0
		tween(shopCoinNum, 0.9, { Value = player:GetAttribute("Coins") or 0 }, EXPO, OUT, 0.3)
	else
		UI.crate.endReveal() -- an opening in progress ends with the window
		tween(backdrop, 0.3, { BackgroundTransparency = 1 })
		tween(blur, 0.3, { Size = 0 })
		tween(win, 0.3, { GroupTransparency = 1, Position = UDim2.fromOffset(0, 16) }, QUAD, IN)
		wipe(win, false, 0.3)
		tween(sEmblemScale, 0.25, { Scale = 0.6 }, BACK, IN)
		for _, i in ipairs({ sDisc, sEnso, sIcon }) do tween(i, 0.22, { ImageTransparency = 1 }) end
		tween(closeBtn, 0.25, { ImageTransparency = 1, Position = closeHome + UDim2.fromOffset(30, 0) }, QUAD, IN)
		tween(viewport, 0.2, { ImageTransparency = 1 })
		tween(trailFx, 0.2, { ImageTransparency = 1 })
		task.delay(0.32, function()
			if gen ~= shopGen then return end
			shopGui.Enabled = false
			UI.setMode(currentMode)
		end)
	end
end
function UI.toggleShop() UI.setShop(not UI.shopOpen) end
closeBtn.Activated:Connect(function() UI.setShop(false) end)
backdrop.Activated:Connect(function() UI.setShop(false) end)
shopBtn.Activated:Connect(UI.toggleShop)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Armory then UI.toggleShop()
	elseif input.KeyCode == Enum.KeyCode.Escape and UI.shopOpen then UI.setShop(false) end
end)

-- free the mouse while the shop is open; sway the preview
RunService:BindToRenderStep("ApacheShopMouse", Enum.RenderPriority.Last.Value, function(dt)
	if not UI.shopOpen then return end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local t = os.clock()
	if vp.model then
		vp.model:PivotTo(vp.pivot * CFrame.Angles(0, t * 0.6, 0) * vp.pivot:ToObjectSpace(vp.base))
	end
	trailFx.Rotation = -12 + math.sin(t * 1.4) * 3
	-- the ring behind the preview never stops turning (counter-clockwise, like every other one)
	UI.ringSpeed = 26 + ((UI.ringSpeed or 26) - 26) * math.exp(-4 * dt)
	paneEnso.Rotation = (paneEnso.Rotation - UI.ringSpeed * dt) % 360
end)

--------------------------------------------------------------------------- close quarters: banner + revolver lock
do -- (scoped: 200-local limit)
local cqBanner = new("CanvasGroup", { Name = "CloseQuarters", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52),
	Size = UDim2.fromOffset(440, 74), BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = screen })
table.insert(scales, new("UIScale", { Parent = cqBanner }))
local cqBar = img(IMG.bar, { Size = UDim2.fromOffset(420, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
	ImageColor3 = INK.crimson, ImageTransparency = 0.08, Parent = cqBanner })
local cqTitle = text({ Text = track("CLOSE QUARTERS", 3), TextSize = 22, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 23), ZIndex = 2, Parent = cqBanner })
local cqSub = text({ Text = "", TextSize = 13, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52), ZIndex = 2, Parent = cqBanner })
local cqScale = new("UIScale", { Parent = cqTitle })
local gunLock = text({ Name = "Lock", Text = track("LOCKED"), TextSize = 13, FontFace = F_BOLD, TextColor3 = INK.crimson,
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -78, 0.5, 0), Visible = false, ZIndex = 4, Parent = rows.Gun.content })
local cqOn = false
function UI.setCloseQuarters(on: boolean, reason: string?)
	local where = (reason and reason ~= "Engaged") and (UI.up(reason) .. "  ·  ") or ""
	cqSub.Text = track(where .. "REVOLVER LOCKED  ·  HASTE", 1)
	if on == cqOn then return end
	cqOn = on
	gunLock.Visible = on
	tween(rows.Gun.label, 0.25, { TextTransparency = on and 0.55 or 0 })
	tween(rows.Gun.icon, 0.25, { ImageTransparency = on and 0.75 or 0.3 })
	if on then
		cqBanner.Visible = player:GetAttribute("InTutorial") ~= true -- the lesson card has that spot
		tween(cqBanner, 0.25, { GroupTransparency = 0 })
		wipe(cqBar, true, 0.4)
		cqScale.Scale = 1.3
		tween(cqScale, 0.4, { Scale = 1 }, BACK)
	else
		tween(cqBanner, 0.35, { GroupTransparency = 1 })
		wipe(cqBar, false, 0.35)
		task.delay(0.37, function() if not cqOn then cqBanner.Visible = false end end)
	end
end
function UI.flashGunLocked()
	local r = rows.Gun
	r.scale.Scale = 1.08
	tween(r.scale, 0.3, { Scale = 1 }, BACK)
	r.content.Position = UDim2.fromOffset(10, 0)
	tween(r.content, 0.45, { Position = UDim2.fromOffset(r.on and -14 or 0, 0) }, Enum.EasingStyle.Elastic)
	gunLock.TextColor3 = INK.bone
	tween(gunLock, 0.5, { TextColor3 = INK.crimson })
	if cqOn then cqScale.Scale = 1.15; tween(cqScale, 0.3, { Scale = 1 }, BACK) end
	sound("rbxassetid://117629133235583", 0.4, 1.2, screen)
end
end

--------------------------------------------------------------------------- map of Liège (M)
local MapData = nil
task.spawn(function()
	-- each map in the rotation has its own data; the screen is redrawn when the map changes
	local function load()
		local ms = Apache:FindFirstChild("MapData_" .. tostring(workspace:GetAttribute("MapRoot"))) or Apache:WaitForChild("MapData", 10)
		if ms then pcall(function() MapData = require(ms) end) end
		if UI.redrawMap then UI.redrawMap() end
	end
	workspace:GetAttributeChangedSignal("MapRoot"):Connect(load)
	load()
end)
local mapGui = new("ScreenGui", { Name = "ApacheMap", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
local mapShade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK.black, BackgroundTransparency = 1, Parent = mapGui })
local mapHolder = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(720, 740),
	BackgroundTransparency = 1, Parent = mapGui })
local mapHolderScale = new("UIScale", { Parent = mapHolder })
local mapWin = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Parent = mapHolder })
local mapWinScale = new("UIScale", { Parent = mapWin })
img(IMG.panel, { Size = UDim2.fromScale(1, 1), Parent = mapWin })
img(IMG.grain, { Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(160, 160), ImageColor3 = INK.bone,
	ImageTransparency = 0.85, Parent = mapWin })
text({ Name = "MapTitle", Text = track("LIÈGE  ·  1860", 3), TextSize = 30, FontFace = F_BOLD, Position = UDim2.fromOffset(60, 26), Parent = mapWin })
text({ Text = track("M  TO CLOSE", 2), TextSize = 12, TextColor3 = INK.dim, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 38), Parent = mapWin })
wipe(mapWin, true, 0, nil, true)
local MAPPX = 600
local field = new("Frame", { Name = "Field", Position = UDim2.fromOffset(60, 76), Size = UDim2.fromOffset(MAPPX, MAPPX), BackgroundColor3 = hex("#2C2824"),
	BorderSizePixel = 0, ClipsDescendants = true, Parent = mapWin })
local legend = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(60, 686), Size = UDim2.fromOffset(MAPPX, 30), Parent = mapWin },
	{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 18), VerticalAlignment = Enum.VerticalAlignment.Center }) })
-- kinds: team (a side of the map), zone (a named district), water, block (buildings), square, landmark (enterable),
-- bridge, wall, hotspot. A rect may carry its own colour as a 7th field (hex).
local MAPCOL = { water = hex("#3B5560"), block = hex("#3E3833"), square = hex("#8C7B62"), landmark = hex("#B09466"), hotspot = INK.crimson,
	bridge = hex("#9A8A70"), wall = hex("#171513"), zone = hex("#6E6252"), team = hex("#2C2824") }
local MAPZ = { team = 1, water = 2, zone = 2, block = 3, square = 3, landmark = 4, bridge = 4, wall = 4, hotspot = 5 }
for i, l in ipairs({ { "hotspot", "GANG HOTSPOT" }, { "landmark", "LANDMARK" }, { "water", "WATER" } }) do
	local row = new("Frame", { LayoutOrder = i, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Parent = legend },
		{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 7), VerticalAlignment = Enum.VerticalAlignment.Center }) })
	new("Frame", { Size = UDim2.fromOffset(14, 14), BackgroundColor3 = MAPCOL[l[1]], BorderSizePixel = 0, Parent = row })
	text({ Text = track(l[2], 1), TextSize = 12, TextColor3 = INK.dim, LayoutOrder = 2, Parent = row })
end
local youArrow = img(IMG.arrow, { Size = UDim2.fromOffset(30, 19), AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = INK.bone, ZIndex = 9, Parent = field })
local youRing = img(IMG.enso, { Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = INK.crimson, ZIndex = 8, Parent = field })
local mapBuilt = false
local function toMap(x: number, z: number): (number, number)
	local s = (MapData and MapData.size) or 800 -- world span of the generated map
	return (x + s / 2) / s * MAPPX, (z + s / 2) / s * MAPPX
end
local function buildMap()
	if mapBuilt or not MapData then return end
	mapBuilt = true
	local titleLbl = mapWin:FindFirstChild("MapTitle") :: TextLabel?
	if titleLbl and MapData.title then titleLbl.Text = track(UI.up(MapData.title), 3) end
	if MapData.legend then
		-- this map's own legend replaces the default one
		for _, c in ipairs(legend:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
		for i, l in ipairs(MapData.legend) do
			local row = new("Frame", { LayoutOrder = i, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Parent = legend },
				{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 7), VerticalAlignment = Enum.VerticalAlignment.Center }) })
			new("Frame", { Size = UDim2.fromOffset(14, 14), BackgroundColor3 = l[3] and hex(l[3]) or MAPCOL[l[1]] or INK.faint, BorderSizePixel = 0, Parent = row })
			text({ Text = track(l[2], 1), TextSize = 12, TextColor3 = INK.dim, LayoutOrder = 2, Parent = row })
		end
	end
	for _, r in ipairs(MapData.rects) do
		local k, x, z, w, d, label, col = r[1], r[2], r[3], r[4], r[5], r[6], r[7]
		local px, pz = toMap(x - w / 2, z - d / 2)
		local span = (MapData and MapData.size) or 800 -- same scale as the positions
		local sw, sd = w / span * MAPPX, d / span * MAPPX
		local f = new("Frame", { Position = UDim2.fromOffset(px, pz), Size = UDim2.fromOffset(math.max(sw, 1), math.max(sd, 1)),
			BackgroundColor3 = (type(col) == "string" and hex(col)) or MAPCOL[k] or INK.faint, BorderSizePixel = 0, ZIndex = MAPZ[k] or 2, Parent = field })
		if k == "hotspot" then
			f.BackgroundTransparency = 0.72
			new("UIStroke", { Color = INK.crimson, Thickness = 2, Parent = f })
		elseif k == "zone" then
			new("UIStroke", { Color = INK.bone, Transparency = 0.7, Thickness = 1, Parent = f })
		elseif k == "landmark" then
			new("UIStroke", { Color = INK.bone, Transparency = 0.35, Thickness = 1, Parent = f })
		end
		if label and k ~= "wall" then
			local big = k == "hotspot" or k == "zone" or k == "team"
			local t = text({ Text = track(UI.up(label), 1), TextSize = k == "team" and 14 or (big and 12 or 10), FontFace = big and F_BOLD or F_REG,
				TextColor3 = big and INK.bone or INK.dim, TextStrokeColor3 = INK.black, TextStrokeTransparency = 0.4, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(px + sw / 2, pz + sd / 2), ZIndex = 7, Parent = field })
			if k == "water" then
				-- a tall river (Arena's Meuse) reads down its length; a wide canal (Le Bief) along it, near the left edge
				if sd > sw then t.Rotation = 90; t.Position = UDim2.fromOffset(px + sw / 2, pz + sd * 0.72)
				else t.Rotation = 0; t.Position = UDim2.fromOffset(px + sw * 0.055, pz + sd / 2) end
			end
			if k == "zone" and sd > sw * 2.5 then t.Rotation = 90 end -- long thin streets read along their length
			if k == "bridge" then t.Position = UDim2.fromOffset(px + sw / 2, pz - 8) end
			if k == "team" then
				-- side names sit on the outer edge of their half
				t.Position = UDim2.fromOffset(px + sw / 2, z < 0 and (pz + 12) or (pz + sd - 12))
				if type(col) == "string" then t.TextColor3 = hex(col):Lerp(INK.bone, 0.55) end
			end
		end
	end
	for _, s in ipairs(MapData.spawns or {}) do
		local px, pz = toMap(s[1], s[2])
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(px, pz), Size = UDim2.fromOffset(5, 5), BackgroundColor3 = INK.bone,
			BorderSizePixel = 0, ZIndex = 6, Parent = field }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
end
UI.mapOpen = false
function UI.redrawMap()
	for _, c in ipairs(field:GetChildren()) do if c ~= youArrow and c ~= youRing then c:Destroy() end end
	mapBuilt = false
	if UI.mapOpen then buildMap() end
end
local mapGen = 0
function UI.setMap(open: boolean)
	if open == UI.mapOpen or (open and player:GetAttribute("InTutorial")) then return end
	UI.mapOpen = open
	mapGen += 1
	local gen = mapGen
	if open then
		buildMap()
		mapGui.Enabled = true
		tween(mapShade, 0.3, { BackgroundTransparency = 0.45 })
		mapWin.GroupTransparency = 1
		mapWinScale.Scale = 0.95
		tween(mapWin, 0.3, { GroupTransparency = 0 }, QUAD)
		tween(mapWinScale, 0.55, { Scale = 1 }, QUINT)
		wipe(mapWin, true, 0.55)
		youRing.Rotation = 120
		tween(youRing, 0.8, { Rotation = 0 }, QUINT)
	else
		tween(mapShade, 0.25, { BackgroundTransparency = 1 })
		tween(mapWin, 0.25, { GroupTransparency = 1 }, QUAD, IN)
		wipe(mapWin, false, 0.25)
		task.delay(0.27, function() if gen == mapGen then mapGui.Enabled = false end end)
	end
end
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Map then UI.setMap(not UI.mapOpen) end
end)
RunService.RenderStepped:Connect(function()
	if not UI.mapOpen then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local px, pz = toMap(root.Position.X, root.Position.Z)
	youArrow.Position = UDim2.fromOffset(px, pz)
	youRing.Position = UDim2.fromOffset(px, pz)
	local look = root.CFrame.LookVector
	youArrow.Rotation = math.deg(math.atan2(look.Z, look.X))
end)

--------------------------------------------------------------------------- notices (lifesteal, momentum, parry ...)
function UI.notify(msg: string, color: Color3?)
	toast(track(UI.up(msg), 1), color or INK.bone, false)
end

--------------------------------------------------------------------------- boss bar
-- bottom centre, clear of the close-quarters banner up top
local bossC = new("CanvasGroup", { Name = "Boss", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -34),
	Size = UDim2.fromOffset(520, 64), BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = screen })
table.insert(scales, new("UIScale", { Parent = bossC }))
local bossName = text({ Text = "", TextSize = 18, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Parent = bossC })
local bossMeter = inkMeter(bossC, 480, 18, INK.crimson)
bossMeter.root.AnchorPoint = Vector2.new(0.5, 0)
bossMeter.root.Position = UDim2.new(0.5, 0, 0, 28)
local bossTag = text({ Text = "", TextSize = 12, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 48), Parent = bossC })
local boss = { npc = nil :: Model?, shown = 1, trail = 1, hold = 0 }
function UI.setBoss(npc: Model?)
	if npc == boss.npc then return end
	boss.npc = npc
	if npc then
		bossName.Text = track(UI.up(npc.Name), 3)
		bossC.Visible = true
		bossC.GroupTransparency = 1
		tween(bossC, 0.35, { GroupTransparency = 0 })
		wipe(bossMeter.root, true, 0.6)
	else
		tween(bossC, 0.4, { GroupTransparency = 1 })
		task.delay(0.42, function() if not boss.npc then bossC.Visible = false end end)
	end
end
RunService.RenderStepped:Connect(function(dt)
	local npc = boss.npc
	local hum = npc and npc:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local f = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
	if f < boss.shown - 0.001 then boss.hold = os.clock() + 0.5 end
	boss.shown += (f - boss.shown) * (1 - math.exp(-12 * dt))
	if f > boss.trail then boss.trail = f elseif os.clock() > boss.hold then boss.trail += (f - boss.trail) * (1 - math.exp(-4 * dt)) end
	bossMeter.set(boss.shown)
	bossMeter.trail(boss.trail)
	bossTag.Text = track(f < 0.5 and "ENRAGED" or ("BOUNTY  " .. tostring(npc:GetAttribute("BountyCoins") or "?") .. " COINS"), 2)
	bossTag.TextColor3 = f < 0.5 and INK.crimson or INK.dim
end)

do -- death screen (scoped: the module's top level is near Luau's 200-local limit)
--------------------------------------------------------------------------- death screen: dim, drain the colour, an ironic quote
local QUOTES = {
	{ "Three weapons in one. And yet.", "overheard on the Arches Bridge" },
	{ "Liège makes the finest guns in Europe. Pity about the aim.", "a gunsmith's apprentice" },
	{ "You brought a knife to a knuckle fight. Or was it the other way round?", "the tavern, closing time" },
	{ "Mr Dolne sends his regards — and his invoice.", "Dolne's workshop, accounts" },
	{ "Blades only, they said. You heard 'blades optional'.", "a Cutthroat, laughing" },
	{ "The Meuse is lovely this time of year. You'll see it from below.", "a bargeman" },
	{ "A gentleman always holsters his revolver. Preferably before dying.", "etiquette of 1860" },
	{ "Six chambers. No survivors. One of them was you.", "a Pistolier" },
	{ "The cobblestones of Liège have seen worse. Not much worse.", "a street sweeper" },
	{ "Even the Perron is still standing.", "the Market Square" },
	{ "The gang thanks you for your generous contribution.", "the Apache Chief" },
	{ "The Apache had no trigger guard. You, it seems, had no guard at all.", "a fencing master" },
	{ "Paris called. It wants its Apache back.", "the police prefecture" },
	{ "Dodging works better when you actually move.", "a Cutthroat, unhurt" },
	{ "In fairness, the knuckle-duster was mostly decorative.", "no one, ever" },
}
local deathGui = new("ScreenGui", { Name = "ApacheDeath", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, Enabled = false, Parent = pg })
local deathShade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK.black, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = deathGui })
local deathVig = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = deathGui })
for _, e in ipairs({ { UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.35, 0), 90 }, { UDim2.new(0, 0, 0.65, 0), UDim2.new(1, 0, 0.35, 0), -90 } }) do
	new("Frame", { Position = e[1], Size = e[2], BorderSizePixel = 0, BackgroundColor3 = INK.crimsonDeep, Parent = deathVig },
		{ new("UIGradient", { Rotation = e[3], Transparency = NumberSequence.new(0.35, 1) }) })
end
local deathBox = new("CanvasGroup", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(900, 300),
	BackgroundTransparency = 1, GroupTransparency = 1, Parent = deathGui })
local deathScale = new("UIScale", { Parent = deathBox })
local deathBar = img(IMG.bar, { Size = UDim2.fromOffset(520, 70), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20),
	ImageColor3 = INK.crimson, ImageTransparency = 0.05, Parent = deathBox })
local deathTitle = text({ Text = track("FALLEN", 6), TextSize = 46, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 55), ZIndex = 2, Parent = deathBox })
local deathQuote = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.fromOffset(820, 80),
	TextWrapped = true, TextSize = 24, FontFace = Font.new(SERIF, Enum.FontWeight.Regular, Enum.FontStyle.Italic), TextColor3 = INK.bone, Text = "", Parent = deathBox })
local deathWho = text({ Text = "", TextSize = 14, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 206), Parent = deathBox })
local deathCount = text({ Text = "", TextSize = 13, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 250), Parent = deathBox })
local grade = Lighting:FindFirstChild("ApacheDeathGrade") or new("ColorCorrectionEffect", { Name = "ApacheDeathGrade", Enabled = false, Parent = Lighting })
local deathGen = 0
local lastQuote = 0
-- headline: a different word each time (French street slang of the period, with a few dry English ones)
local DEATH_TITLES = { "FALLEN", "DOWNED", "CURTAINS", "LIGHTS OUT", "DONE FOR", "SNUFFED OUT", "FINISHED", "K.O.", "STABBED",
	"LAID OUT", "FLATLINED", "OUTDRAWN", "BAD TIMING", "OUT COLD" }
local lastTitle = 0
local deadChar: Model? = nil
local hideDeath: () -> ()
local function showDeath()
	deathGen += 1
	local gen = deathGen
	local i
	repeat i = math.random(1, #QUOTES) until i ~= lastQuote or #QUOTES < 2
	lastQuote = i
	deathQuote.Text = "“" .. QUOTES[i][1] .. "”"
	local ti
	repeat ti = math.random(1, #DEATH_TITLES) until ti ~= lastTitle
	lastTitle = ti
	local title = DEATH_TITLES[ti]
	deathTitle.Text = track(title, utf8.len(title) > 7 and 3 or 6)
	deathWho.Text = track("— " .. UI.up(QUOTES[i][2]), 2)
	deathGui.Enabled = true
	deathShade.BackgroundTransparency = 1
	deathBox.GroupTransparency = 1
	for _, f in ipairs(deathVig:GetChildren()) do (f :: Frame).BackgroundTransparency = 1; tween(f, 1.2, { BackgroundTransparency = 0 }) end
	grade.Enabled = true
	grade.Saturation, grade.Brightness, grade.Contrast = 0, 0, 0
	tween(grade, 1.6, { Saturation = -1, Brightness = -0.08, Contrast = 0.12 }, SINE, INOUT)
	-- the world dims slowly, then the card comes in
	tween(deathShade, 2.2, { BackgroundTransparency = 0.35 }, SINE, OUT)
	deathScale.Scale = 1.06
	tween(deathBox, 0.9, { GroupTransparency = 0 }, QUAD, OUT, 0.9)
	tween(deathScale, 1.4, { Scale = 1 }, QUINT, OUT, 0.9)
	wipe(deathBar, true, 0.7, 0.9)
	deathQuote.TextTransparency = 1
	tween(deathQuote, 1.0, { TextTransparency = 0 }, QUAD, OUT, 1.5)
	task.spawn(function()
		local t0 = os.clock()
		local total = Players.RespawnTime
		while gen == deathGen and deathGui.Enabled do
			local left = math.max(0, math.ceil(total - (os.clock() - t0)))
			deathCount.Text = track(("RESPAWNING IN %d"):format(left), 2)
			-- safety net: never leave the card up over a living character
			local c = player.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if c ~= deadChar and h and h.Health > 0 then hideDeath() break end
			task.wait(0.2)
		end
	end)
end
hideDeath = function()
	deathGen += 1
	local gen = deathGen
	tween(deathShade, 0.6, { BackgroundTransparency = 1 })
	tween(deathBox, 0.4, { GroupTransparency = 1 })
	tween(grade, 0.8, { Saturation = 0, Brightness = 0, Contrast = 0 })
	for _, f in ipairs(deathVig:GetChildren()) do tween(f, 0.6, { BackgroundTransparency = 1 }) end
	task.delay(0.85, function() if gen == deathGen then deathGui.Enabled = false; grade.Enabled = false end end)
end
local function watchDeath(char: Model)
	hideDeath()
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then return end
	-- a ragdolled body can report Died again (even after the respawn): show the card once, for the current life only
	local shown = false
	hum.Died:Connect(function()
		if shown or player.Character ~= char then return end
		shown = true
		deadChar = char
		showDeath()
	end)
end
player.CharacterAdded:Connect(watchDeath)
if player.Character then task.spawn(watchDeath, player.Character) end
end -- death screen scope

--------------------------------------------------------------------------- control hints: the keys that matter for what you're holding
do -- (scoped: the module's top level is near Luau's 200-local limit)
-- { key text, label, row id } built from the player's current key bindings (Settings > Controls)
local function hintSet(mode: string): { { string } }
	local L = Keys.label
	if mode == "Gun" then
		return { { "LMB", "FIRE" }, { L("Reload"), "RELOAD" }, { L("Knife") .. "  " .. L("Knuckles"), "SWAP" }, { L("Shoulder"), "SWAP HANDS" }, { L("Gun"), "HOLSTER" } }
	elseif mode == "Knife" then
		return { { "LMB", "SLASH" }, { L("Defend"), "WEAVE   A / D  SIDE", "Defend" }, { "BEHIND", "BACKSTAB" }, { L("Shoulder"), "SWAP HANDS" }, { L("Knife"), "HOLSTER" } }
	elseif mode == "Knuckles" then
		return { { "LMB", "PUNCH" }, { L("Defend"), "HOLD TO BLOCK", "Defend" }, { L("Defend"), "TAP " .. L("Defend") .. " TO PARRY", "Parry" }, { L("Shoulder"), "SWAP HANDS" }, { L("Knuckles"), "HOLSTER" } }
	end
	return { { L("Gun") .. "  " .. L("Knife") .. "  " .. L("Knuckles"), "DRAW" }, { L("Dash"), "DASH" }, { L("Sprint"), "SPRINT" }, { L("Journal"), "JOURNAL" } }
end
-- dark backing card so the keys read over bright plaster and sky
local hintsC = new("CanvasGroup", { Name = "Controls", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -36, 1, -270),
	Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, BackgroundColor3 = INK.bg, BackgroundTransparency = 0.38, Parent = screen }, {
	new("UICorner", { CornerRadius = UDim.new(0, 8) }),
	new("UIPadding", { PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 10) }),
})
local hintsScale = new("UIScale", { Parent = hintsC })
new("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Right,
	VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5), Parent = hintsC })
local hintRows: { [string]: { chip: Frame, key: TextLabel, label: TextLabel } } = {}
local hintKey: string? = nil
local function buildHints(key: string)
	for _, c in ipairs(hintsC:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
	table.clear(hintRows)
	local accent = ACCENT[key] or INK.bone
	for i, h in ipairs(hintSet(key)) do
		local row = new("Frame", { Name = "Hint" .. i, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X, Parent = hintsC })
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = row })
		local label = text({ Name = "Label", Text = track(h[2], 1), TextSize = 16, TextColor3 = INK.bone, LayoutOrder = 1, Parent = row })
		if h[1] == "LMB" then -- a little mouse with its left button lit red
			local W, H = 19, 27
			local round = UDim.new(0, 9)
			local mouse = new("Frame", { Name = "Mouse", LayoutOrder = 2, BackgroundTransparency = 1, Size = UDim2.fromOffset(W + 10, H), Parent = row })
			local body = new("Frame", { Name = "Body", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(W, H),
				BackgroundColor3 = INK.bone, BorderSizePixel = 0, Parent = mouse }, { new("UICorner", { CornerRadius = round }) })
			local clip = new("Frame", { Name = "Left", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromOffset(9, 12), Parent = body })
			new("Frame", { Size = UDim2.fromOffset(W, H), BackgroundColor3 = hex("#F0203F"), BorderSizePixel = 0, Parent = clip }, { new("UICorner", { CornerRadius = round }) })
			new("Frame", { Name = "Split", Position = UDim2.fromOffset(9, 0), Size = UDim2.fromOffset(1, 12), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = body })
			new("Frame", { Name = "Seam", Position = UDim2.fromOffset(0, 12), Size = UDim2.fromOffset(W, 1), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = body })
			new("Frame", { Name = "Wheel", Position = UDim2.fromOffset(8, 4), Size = UDim2.fromOffset(3, 6), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = body },
				{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			continue
		end
		-- keycap: pale cap, dark letters, mode-coloured edge
		local chip = new("Frame", { Name = "Key", LayoutOrder = 2, BackgroundColor3 = INK.bone, BackgroundTransparency = 0,
			Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, Parent = row }, {
			new("UICorner", { CornerRadius = UDim.new(0, 5) }),
			new("UIStroke", { Color = accent, Transparency = 0, Thickness = 2 }),
			new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		})
		local key = text({ Name = "Text", Text = h[1], TextSize = 15, FontFace = F_BOLD, TextColor3 = INK.bg, TextStrokeTransparency = 1,
			Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, Parent = chip })
		hintRows[h[3] or h[1]] = { chip = chip, key = key, label = label }
	end
end
local function setHints(mode: string?)
	local key = mode or "None"
	if key == hintKey then return end
	hintKey = key
	hintsC.GroupTransparency = 1
	buildHints(key)
	tween(hintsC, 0.35, { GroupTransparency = 0 })
end
-- light up the block row while the guard is held
local function watchBlock(char: Model)
	char:GetAttributeChangedSignal("Blocking"):Connect(function()
		local r = hintRows.Defend
		if not r or hintKey ~= "Knuckles" then return end
		local on = char:GetAttribute("Blocking") == true
		tween(r.chip, 0.15, { BackgroundColor3 = on and INK.brass or INK.bone })
		r.label.Text = track(on and "BLOCKING" or "HOLD TO BLOCK", 1)
		tween(r.label, 0.15, { TextColor3 = on and INK.brass or INK.bone })
	end)
end
player.CharacterAdded:Connect(watchBlock)
if player.Character then watchBlock(player.Character) end
-- Settings > Control hints
local function applyHintsSetting()
	local on = player:GetAttribute("SettingHints") ~= false
	hintsC.Visible = on
	for _, r in pairs(rows) do -- the line under each weapon's name goes with it, and the name moves back to the middle
		if r.line then
			r.line.Visible = on
			r.label.Position = UDim2.new(0, 66, 0.5, on and -8 or 0)
		end
	end
end
player:GetAttributeChangedSignal("SettingHints"):Connect(applyHintsSetting)
applyHintsSetting()
-- rebinding (or toggling melee shift lock) redraws the key chips for whatever is in hand
local function redrawHints()
	local k = hintKey
	hintKey = nil
	setHints(k ~= "None" and k or nil)
end
Keys.Changed:Connect(redrawHints)
do
	local baseSetMode = UI.setMode
	function UI.setMode(mode: string?)
		baseSetMode(mode)
		setHints(mode)
	end
end
-- rescale() places the card just above the ARMS list at any UI scale
UI.placeHints = function(s: number)
	hintsScale.Scale = s
	hintsC.Position = UDim2.new(1, -36, 1, -36 - 238 * s)
end
end -- hints scope

--------------------------------------------------------------------------- hit direction + kill confirm
do -- (scoped: the module's top level is near Luau's 200-local limit)
	local dirLayer = new("Frame", { Name = "HitDirection", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = screen })
	local pool: { ImageLabel } = {}
	for i = 1, 4 do
		pool[i] = img(IMG.arrow, { Size = UDim2.fromOffset(46, 29), AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = INK.crimson,
			ImageTransparency = 1, ZIndex = 5, Parent = dirLayer })
	end
	local nextI = 1
	-- a red ink arrow on a ring round the screen centre, pointing at whoever just hit you
	function UI.hitDirection(src: Vector3)
		local cf = camera.CFrame
		local rel = cf:VectorToObjectSpace(src - cf.Position)
		local a = math.atan2(rel.X, -rel.Z) -- 0 = ahead, positive = to the right
		local arrow = pool[nextI]
		nextI = nextI % #pool + 1
		local R = 150
		arrow.Position = UDim2.new(0.5, math.sin(a) * R, 0.5, -math.cos(a) * R)
		arrow.Rotation = math.deg(a) - 90
		arrow.ImageTransparency = 0.05
		arrow.Size = UDim2.fromOffset(60, 38)
		tween(arrow, 0.25, { Size = UDim2.fromOffset(46, 29) }, BACK)
		tween(arrow, 0.9, { ImageTransparency = 1 }, QUAD, IN, 0.35)
	end
	-- kill confirm: the crimson hit marker plus an ink ring that bursts out of the crosshair
	local ring = img(IMG.enso, { Size = UDim2.fromOffset(64, 64), AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = INK.crimson,
		ImageTransparency = 1, ZIndex = 6, Parent = dirLayer })
	function UI.killMarker()
		UI.hitMarker(INK.crimson, true)
		local mp = UserInputService:GetMouseLocation()
		ring.Position = UI.crosshair.Visible and UDim2.fromOffset(mp.X, mp.Y) or UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(30, 30)
		ring.Rotation = math.random(0, 360)
		ring.ImageTransparency = 0
		tween(ring, 0.45, { Size = UDim2.fromOffset(92, 92), Rotation = ring.Rotation - 60 }, QUINT)
		tween(ring, 0.5, { ImageTransparency = 1 }, QUAD, IN, 0.1)
	end
end

--------------------------------------------------------------------------- stats line (top-right, deliberately faint)
local statsTxt = new("TextLabel", { Name = "Stats", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 4),
	Size = UDim2.fromOffset(0, 14), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right,
	FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium), TextColor3 = Color3.fromRGB(150, 150, 150),
	TextTransparency = 0.5, Text = "", ZIndex = 0, Parent = screen })
do
	local frames, t0 = 0, os.clock()
	RunService.RenderStepped:Connect(function() frames += 1 end)
	task.spawn(function()
		while statsTxt.Parent do
			task.wait(0.5)
			local now = os.clock()
			local fps = frames / math.max(now - t0, 1e-3)
			frames, t0 = 0, now
			local ok, ping = pcall(function() return player:GetNetworkPing() end)
			local region = ReplicatedStorage:GetAttribute("ServerRegion") or "…"
			statsTxt.Text = ("%s   ·   %d FPS   ·   %d MS"):format(UI.up(region), math.floor(fps + 0.5), ok and math.floor(ping * 1000 + 0.5) or 0)
		end
	end)
end

--------------------------------------------------------------------------- responsive scale
local function rescale()
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.66, 1.15)
	for _, u in ipairs(scales) do u.Scale = s end
	if UI.placeHints then UI.placeHints(s) end
	holderScale.Scale = math.clamp(math.min(v.X / 1080, v.Y / 680), 0.45, 1)
	mapHolderScale.Scale = math.clamp(math.min(v.X / 800, v.Y / 800), 0.4, 1.1)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

setTab(activeTab, false)
UI.setMode(nil)
return UI
