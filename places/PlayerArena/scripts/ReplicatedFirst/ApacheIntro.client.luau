-- Loading screen -> title cinematic (ApacheCinematic) -> title with a PLAY button.
-- Until PLAY the player is "InMenu" on the server (can't be hurt, can't fight); pressing it fires Remotes.EnterGame.
-- The game keeps loading behind the cinematic. Once it has, any key or click skips to the title.
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local StarterGui = game:GetService("StarterGui")

local TITLE, SUBTITLE = "APACHE ARENA", "REVOLVER  ·  KNUCKLES  ·  BLADE"
local LOAD_LIMIT = 25 -- seconds: a stuck download never keeps anyone out of the game

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local hex = Color3.fromHex
local INK = { bg = hex("#0B0B0D"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"), crimson = hex("#D21F3C"), black = hex("#060607") }
local IMG = { bar = "rbxassetid://101997380521729", enso = "rbxassetid://123220881648275", grain = "rbxassetid://104716809636286",
	underline = "rbxassetid://79779738445866", glow = "rbxassetid://119845067831675" }
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SOUNDS = { -- same ids as Config.Sounds (ReplicatedStorage may not have arrived yet)
	Shot = "rbxassetid://120771468205926", Recock = "rbxassetid://101762788296811", GunCock = "rbxassetid://101762788296811", KnifeOpen = "rbxassetid://9116320625",
	KnuckleGrip = "rbxassetid://9116321025", ModeClick = "rbxassetid://9116321026", Draw = "rbxassetid://9113578180", Slash = "rbxassetid://86260983935758",
	SlashAlt = "rbxassetid://77455801864283", Punch = "rbxassetid://137832890763917", PunchHit = "rbxassetid://133222621872339", Finisher = "rbxassetid://80082905136506",
}
local QUINT, BACK, QUAD = Enum.EasingStyle.Quint, Enum.EasingStyle.Back, Enum.EasingStyle.Quad
local OUT, IN = Enum.EasingDirection.Out, Enum.EasingDirection.In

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
local WIPE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.42, 0), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) })

---------------------------------------------------------------- screen
local gui = new("ScreenGui", { Name = "ApacheIntro", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
-- the backdrop is a button so clicks never reach the game behind it
local root = new("TextButton", { Name = "Root", Text = "", AutoButtonColor = false, Modal = true, BackgroundColor3 = INK.black, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = gui })
local under = new("Frame", { Name = "Cinematic", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root })
new("ImageLabel", { Name = "Grain", BackgroundTransparency = 1, Image = IMG.grain, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(160, 160), Size = UDim2.fromScale(1, 1),
	ImageColor3 = INK.bone, ImageTransparency = 0.88, ZIndex = 5, Parent = root })
local bars = {}
for _, y in ipairs({ 0, 1 }) do -- film bars
	table.insert(bars, new("Frame", { Name = "FilmBar", AnchorPoint = Vector2.new(0, y), Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, 0.1), BackgroundColor3 = Color3.new(), BorderSizePixel = 0, ZIndex = 6, Parent = root }))
end
-- text and button, laid out at 1920 x 1080 and scaled to the window
local ui = new("Frame", { Name = "UI", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1920, 1080), ZIndex = 7, Parent = root })
local uiScale = new("UIScale", { Parent = ui })
local function fit()
	local s = gui.AbsoluteSize
	if s.Y > 0 then uiScale.Scale = math.min(s.X / 1400, s.Y / 1080) end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()
pcall(function() ReplicatedFirst:RemoveDefaultLoadingScreen() end)

local function label(props: any): TextLabel
	props.BackgroundTransparency = 1
	props.FontFace = FONT
	props.AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5)
	props.TextColor3 = props.TextColor3 or INK.bone
	return new("TextLabel", props)
end
local function img(id: string, props: any): ImageLabel
	props.BackgroundTransparency = 1
	props.Image = id
	props.AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5)
	return new("ImageLabel", props)
end
-- loading: a turning brush circle first, then just a thin stroke along the bottom while the cinematic plays
local spinner = img(IMG.enso, { Name = "Spinner", Position = UDim2.fromOffset(960, 500), Size = UDim2.fromOffset(170, 170), ImageColor3 = INK.crimson, ZIndex = 7, Parent = ui })
local load = new("Frame", { Name = "Load", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(960, 640), Size = UDim2.fromOffset(420, 60), ZIndex = 7, Parent = ui })
local loadText = label({ Name = "Text", Text = track("LOADING", 4), TextSize = 22, TextColor3 = INK.dim, Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(600, 28), ZIndex = 7, Parent = load })
img(IMG.underline, { Name = "Track", Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.fromOffset(420, 10), ImageColor3 = INK.faint, ImageTransparency = 0.4, ZIndex = 7, Parent = load })
local fillClip = new("Frame", { Name = "Fill", BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.fromOffset(0, 37), Size = UDim2.fromOffset(0, 14), ZIndex = 8, Parent = load })
img(IMG.underline, { AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(420, 10), ImageColor3 = INK.crimson, ZIndex = 8, Parent = fillClip })

-- every key and pad button is swallowed until PLAY, so nothing behind the title reacts; they count as "press any key"
local pressed = false
local aim = false -- two buttons on the title (new players): a click beside them does nothing
root.Activated:Connect(function() if not aim then pressed = true end end)
ContextActionService:BindActionAtPriority("ApacheIntroSink", function(_, state, input)
	if state == Enum.UserInputState.Begin and (input.UserInputType == Enum.UserInputType.Keyboard or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.ButtonStart) then pressed = true end
	return Enum.ContextActionResult.Sink
end, false, 10000, Enum.UserInputType.Keyboard, Enum.UserInputType.Gamepad1, Enum.UserInputType.MouseWheel)
local coreWas = {}
pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) end) -- stays off: the game has its own Tab scoreboard
for _, c in ipairs({ Enum.CoreGuiType.Chat }) do
	pcall(function() coreWas[c] = StarterGui:GetCoreGuiEnabled(c); StarterGui:SetCoreGuiEnabled(c, false) end)
end

---------------------------------------------------------------- loading (real progress: downloads, then the world and the profile)
local loaded, progress = false, 0
local prop = ReplicatedFirst:WaitForChild("ApacheProp", 10)
local Cinematic = nil
pcall(function() Cinematic = require(ReplicatedFirst:WaitForChild("ApacheCinematic", 10)) end)
local meshesIn = false
task.spawn(function()
	pcall(function()
		local first = { prop }
		for _, id in pairs(IMG) do table.insert(first, new("ImageLabel", { Image = id })) end
		for _, id in pairs(SOUNDS) do table.insert(first, new("Sound", { SoundId = id })) end
		ContentProvider:PreloadAsync(first)
	end)
	meshesIn = true
end)
task.spawn(function()
	local t0 = os.clock()
	local function late(): boolean return os.clock() - t0 > LOAD_LIMIT end
	while not meshesIn and not late() do progress = math.min(progress + 0.01, 0.3); task.wait(0.05) end
	progress = 0.35
	while not game:IsLoaded() and not late() do task.wait(0.05) end
	progress = 0.5
	pcall(function()
		local Config = require(ReplicatedStorage:WaitForChild("Apache", 10):WaitForChild("Config", 10))
		local list = {}
		for _, id in pairs(Config.Sounds) do table.insert(list, new("Sound", { SoundId = id })) end
		for _, id in pairs(Config.ModeIcons) do table.insert(list, new("ImageLabel", { Image = id })) end
		for i = 1, #list, 4 do
			if late() then break end
			ContentProvider:PreloadAsync({ table.unpack(list, i, math.min(i + 3, #list)) })
			progress = 0.5 + 0.35 * math.min(i + 3, #list) / #list
		end
	end)
	progress = 0.88
	while not (player.Character and player:GetAttribute("Coins")) and not late() do task.wait(0.05) end -- character and saved profile
	progress = 1
	task.wait(0.25)
	loaded = true
end)

local alive = true
local shown = 0
local stage: any = nil
local loop = RunService.RenderStepped:Connect(function(dt)
	spinner.Rotation -= dt * 220
	shown += (progress - shown) * (1 - math.exp(-6 * dt))
	fillClip.Size = UDim2.fromOffset(420 * math.clamp(shown + 0.005, 0, 1), 14)
	if stage then stage.step(dt) end
end)

---------------------------------------------------------------- cinematic
local t0 = os.clock()
while not meshesIn and os.clock() - t0 < 12 do task.wait() end
local holdFor = 0.5 - (os.clock() - t0) -- no flicker of a loading screen on a fast connection
if holdFor > 0 then task.wait(holdFor) end
tween(spinner, 0.35, { ImageTransparency = 1 }, QUAD)
tween(load, 0.5, { Position = UDim2.fromOffset(960, 1030) })
local okStage, err = pcall(function()
	local s = Cinematic.build(under, prop, SOUNDS)
	-- your own equipped skin, if the profile is already here
	pcall(function()
		local skin = player:GetAttribute("Skin")
		local apache = ReplicatedStorage:FindFirstChild("Apache")
		local cfg = apache and apache:FindFirstChild("Config")
		if skin and cfg then
			local Config = require(cfg)
			for _, p in ipairs(s.parts) do Config.SkinPart(p, Config.ShopItem(skin)) end
		end
	end)
	stage = s
end)
if not okStage then warn("[ApacheIntro] " .. tostring(err)) end -- no cinematic: straight to the title
pressed = false
local skipHint = label({ Name = "Skip", Text = track("PRESS ANY KEY TO SKIP", 2), TextSize = 18, TextColor3 = INK.dim, TextTransparency = 1, Position = UDim2.fromOffset(960, 1030), Size = UDim2.fromOffset(600, 24), ZIndex = 7, Parent = ui })
local hinted = false
while stage and stage.t < Cinematic.TitleAt do
	if loaded then
		if not hinted then
			hinted = true
			load.Visible = false
			tween(skipHint, 0.4, { TextTransparency = 0.2 }, QUAD)
		end
		if pressed then stage.rest() break end
	else
		pressed = false
	end
	task.wait()
end
skipHint:Destroy()

---------------------------------------------------------------- title
for i, b in ipairs(bars) do tween(b, 0.9, { Size = UDim2.fromScale(1, 0.035) }) end
local titleBar = img(IMG.bar, { Name = "TitleStroke", Position = UDim2.fromOffset(960, 730), Size = UDim2.fromOffset(1180, 150), ImageColor3 = INK.crimson, ImageTransparency = 0.05, ZIndex = 7, Parent = ui })
local tg = new("UIGradient", { Transparency = WIPE, Offset = Vector2.new(-0.6, 0), Parent = titleBar })
tween(tg, 0.45, { Offset = Vector2.new(0.6, 0) })
local title = label({ Name = "Title", Text = track(TITLE, 5), TextSize = 104, Position = UDim2.fromOffset(960, 726), Size = UDim2.fromOffset(1800, 130), ZIndex = 8, Parent = ui })
local ts = new("UIScale", { Scale = 1.35, Parent = title })
title.TextTransparency = 1
tween(title, 0.2, { TextTransparency = 0 }, QUAD, OUT, 0.08)
tween(ts, 0.6, { Scale = 1 }, QUINT, OUT, 0.08)
local sub = label({ Name = "Subtitle", Text = track(SUBTITLE, 3), TextSize = 25, TextColor3 = INK.dim, TextTransparency = 1, Position = UDim2.fromOffset(960, 828), Size = UDim2.fromOffset(1400, 34), ZIndex = 8, Parent = ui })
tween(sub, 0.5, { TextTransparency = 0 }, QUAD, OUT, 0.5)

while not loaded do task.wait() end
load.Visible = false
task.wait(stage and stage.idle and 0.25 or 0.8)

-- new here (nothing saved yet): PLAY becomes TUTORIAL, with SKIP TUTORIAL beside it
local fresh = player:GetAttribute("NewPlayer") == true
local playBtn = new("TextButton", { Name = "Play", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(960, 950), Size = UDim2.fromOffset(fresh and 500 or 380, 96), ZIndex = 9, Parent = ui })
local pbar = img(IMG.bar, { Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ImageColor3 = INK.bone, ZIndex = 9, Parent = playBtn })
local pgr = new("UIGradient", { Transparency = WIPE, Offset = Vector2.new(-0.6, 0), Parent = pbar })
tween(pgr, 0.5, { Offset = Vector2.new(0.6, 0) })
local ptxt = label({ Text = track(fresh and "TUTORIAL" or "PLAY", fresh and 5 or 8), TextSize = 46, TextColor3 = INK.bg, TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 10, Parent = playBtn })
tween(ptxt, 0.3, { TextTransparency = 0 }, QUAD, OUT, 0.2)
local ps = new("UIScale", { Scale = 0.7, Parent = playBtn })
tween(ps, 0.5, { Scale = 1 }, BACK)
local hover = false
playBtn.MouseEnter:Connect(function()
	hover = true
	tween(ps, 0.2, { Scale = 1.1 }, BACK); tween(pbar, 0.2, { ImageColor3 = INK.crimson }); tween(ptxt, 0.2, { TextColor3 = INK.bone })
	if stage then stage.play("ModeClick", 0.4, 1.2) end
end)
playBtn.MouseLeave:Connect(function()
	hover = false
	tween(ps, 0.25, { Scale = 1 }); tween(pbar, 0.25, { ImageColor3 = INK.bone }); tween(ptxt, 0.25, { TextColor3 = INK.bg })
end)
local keyHint = label({ Name = "KeyHint", Text = track(fresh and "PRESS ANY KEY TO START THE TUTORIAL" or "CLICK, OR PRESS ANY KEY", 2), TextSize = 16, TextColor3 = INK.dim, TextTransparency = 1, Position = UDim2.fromOffset(960, 1020), Size = UDim2.fromOffset(700, 22), ZIndex = 9, Parent = ui })
tween(keyHint, 0.6, { TextTransparency = 0.25 }, QUAD, OUT, 0.6)

local go, skipped = false, false
playBtn.Activated:Connect(function() go = true end)
local skipBtn: TextButton? = nil
if fresh then
	aim = true
	local b = new("TextButton", { Name = "SkipTutorial", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(1250, 950),
		Size = UDim2.fromOffset(300, 76), ZIndex = 9, Parent = ui })
	local st = label({ Text = track("SKIP TUTORIAL", 3), TextSize = 25, TextColor3 = INK.dim, TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(1, 1), ZIndex = 10, Parent = b })
	local sl = img(IMG.underline, { Position = UDim2.fromScale(0.5, 0.82), Size = UDim2.fromOffset(270, 9), ImageColor3 = INK.faint, ImageTransparency = 1, ZIndex = 9, Parent = b })
	tween(st, 0.5, { TextTransparency = 0 }, QUAD, OUT, 0.5)
	tween(sl, 0.5, { ImageTransparency = 0.1 }, QUAD, OUT, 0.5)
	b.MouseEnter:Connect(function()
		tween(st, 0.2, { TextColor3 = INK.bone }); tween(sl, 0.2, { ImageColor3 = INK.crimson })
		if stage then stage.play("ModeClick", 0.3, 1.35) end
	end)
	b.MouseLeave:Connect(function() tween(st, 0.25, { TextColor3 = INK.dim }); tween(sl, 0.25, { ImageColor3 = INK.faint }) end)
	b.Activated:Connect(function() skipped = true; go = true end)
	skipBtn = b
end
task.wait(0.35) -- the press that skipped the cinematic doesn't also press PLAY
pressed = false
local w0 = os.clock()
while not go and not pressed do
	if not hover then ps.Scale = 1 + math.max(math.sin((os.clock() - w0) * 2.6), 0) * 0.035 end -- breathes until it's pressed
	task.wait()
end

---------------------------------------------------------------- into the game
playBtn.Active = false
if skipBtn then skipBtn.Active = false end
if not skipped then
	tween(ps, 0.12, { Scale = 0.88 }, QUAD)
	tween(pbar, 0.1, { ImageColor3 = INK.crimson })
	tween(ptxt, 0.1, { TextColor3 = INK.bone })
end
if stage then pcall(stage.salute) end
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Remotes")
	remotes:WaitForChild("EnterGame"):FireServer(fresh and (skipped and "Skip" or "Tutorial") or nil)
end)
task.wait(0.6)
local cover = new("Frame", { Name = "Cover", BackgroundColor3 = INK.black, BorderSizePixel = 0, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = gui })
tween(cover, 0.22, { BackgroundTransparency = 0 }, QUAD)
task.wait(0.25)
alive = false
loop:Disconnect()
root:Destroy()
ContextActionService:UnbindAction("ApacheIntroSink")
for c, on in pairs(coreWas) do pcall(function() StarterGui:SetCoreGuiEnabled(c, on) end) end
local cg = new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.58, 0), NumberSequenceKeypoint.new(1, 0) }),
	Rotation = -18, Offset = Vector2.new(-0.75, 0), Parent = cover })
tween(cg, 0.8, { Offset = Vector2.new(0.75, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
task.wait(0.85)
gui:Destroy()
