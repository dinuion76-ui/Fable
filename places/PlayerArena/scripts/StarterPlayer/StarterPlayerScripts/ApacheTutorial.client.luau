-- First-join tutorial on screen: the lesson card at the top, the marker over what to walk to or hit, the closing ring that says
-- when to press, the skip button, and the fades in and out of the training yard. The server (ApacheTutorial) decides when a
-- step is done; the words are in Apache.TutorialSteps. Keys shown are the player's own (Settings > Controls).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Keys = require(Apache:WaitForChild("Keybinds"))
local Script = require(Apache:WaitForChild("TutorialSteps"))
local Remote = Apache:WaitForChild("Remotes"):WaitForChild("Tutorial") :: RemoteEvent

local HOLD = 0.7 -- seconds Enter is held to skip
local hex = Color3.fromHex
local INK = { bg = hex("#0B0B0D"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"), crimson = hex("#D21F3C"), brass = hex("#C9A24A"), black = hex("#060607") }
local ACCENT = { Gun = INK.crimson, Knife = hex("#8DB0DA"), Knuckles = INK.brass }
local IMG = { bar = "rbxassetid://101997380521729", enso = "rbxassetid://123220881648275", arrow = "rbxassetid://129226377936566" }
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local WIPE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.42, 0), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) })
local CENTER = Vector2.new(0.5, 0.5)
local MID_V, MID_H = Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Center

local function new(class: string, props: { [string]: any }, kids: { Instance }?): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	for _, k in ipairs(kids or {}) do k.Parent = o end
	o.Parent = props.Parent
	return o
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.FontFace = BOLD
	props.TextColor3 = props.TextColor3 or INK.bone
	props.Text = props.Text or ""
	return new("TextLabel", props)
end
local function sound(id: string?, vol: number, speed: number?)
	if not id or id == "" then return end
	local s = new("Sound", { SoundId = id, Volume = vol, PlaybackSpeed = speed or 1, Parent = pg })
	s:Play()
	Debris:AddItem(s, 3)
end
local function touch(): boolean return UserInputService.PreferredInput == Enum.PreferredInput.Touch end

---------------------------------------------------------------- screen
local gui = new("ScreenGui", { Name = "ApacheTutorial", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
local scales: { UIScale } = {}
local function scaled(o: Instance) table.insert(scales, new("UIScale", { Parent = o })) end

-- the lesson card: brush stroke with the title, then the lines, then one dot per step
local lesson = new("CanvasGroup", { Name = "Lesson", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.fromOffset(760, 0), AutomaticSize = Enum.AutomaticSize.Y, GroupTransparency = 1, Parent = gui }, {
	new("UIListLayout", { HorizontalAlignment = MID_H, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingBottom = UDim.new(0, 6) }),
})
scaled(lesson)
local head = new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.fromOffset(560, 60), LayoutOrder = 1, Parent = lesson })
local stroke = new("ImageLabel", { Name = "Stroke", BackgroundTransparency = 1, Image = IMG.bar, ImageColor3 = INK.crimson, Size = UDim2.fromScale(1, 1), Parent = head })
local wipe = new("UIGradient", { Transparency = WIPE, Offset = Vector2.new(0.6, 0), Parent = stroke })
local title = label({ Name = "Title", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.49), Size = UDim2.fromScale(1, 1), TextSize = 30, ZIndex = 2, Parent = head })
local titleScale = new("UIScale", { Parent = title })
local card = new("Frame", { Name = "Card", BackgroundColor3 = INK.bg, BackgroundTransparency = 0.2, AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2, Parent = lesson }, {
	new("UICorner", { CornerRadius = UDim.new(0, 10) }),
	new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20) }),
	new("UIListLayout", { HorizontalAlignment = MID_H, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local dots = new("Frame", { Name = "Steps", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 3, Parent = lesson }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = MID_V, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local warn1 = label({ Name = "Miss", TextSize = 20, TextColor3 = hex("#FF5A6E"), TextTransparency = 1, TextStrokeColor3 = INK.black, TextStrokeTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.72), Size = UDim2.fromOffset(800, 28), Parent = gui })
scaled(warn1)

-- a keycap like the ones in the control hints, bigger; LMB is the little mouse with its left button red
local function cap(text: string, accent: Color3, parent: Instance, order: number)
	local c = new("Frame", { Name = "Key", BackgroundColor3 = INK.bone, Size = UDim2.fromOffset(34, 34), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order, Parent = parent }, {
		new("UICorner", { CornerRadius = UDim.new(0, 6) }),
		new("UIStroke", { Color = accent, Thickness = 2 }),
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})
	label({ Name = "Text", Text = text, TextSize = 19, TextColor3 = INK.bg, Size = UDim2.fromOffset(14, 34), AutomaticSize = Enum.AutomaticSize.X, Parent = c })
	return c
end
local function mouse(parent: Instance, order: number)
	local W, H, R = 26, 37, UDim.new(0, 12)
	local b = new("Frame", { Name = "Mouse", BackgroundColor3 = INK.bone, BorderSizePixel = 0, Size = UDim2.fromOffset(W, H), LayoutOrder = order, Parent = parent }, { new("UICorner", { CornerRadius = R }) })
	local clip = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromOffset(12, 16), Parent = b })
	new("Frame", { Size = UDim2.fromOffset(W, H), BackgroundColor3 = hex("#F0203F"), BorderSizePixel = 0, Parent = clip }, { new("UICorner", { CornerRadius = R }) })
	new("Frame", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(2, 16), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = b })
	new("Frame", { Position = UDim2.fromOffset(0, 16), Size = UDim2.fromOffset(W, 1), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = b })
	new("Frame", { Position = UDim2.fromOffset(11, 5), Size = UDim2.fromOffset(4, 8), BackgroundColor3 = INK.bg, BorderSizePixel = 0, Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
end
local function line(order: number, key: string, text: string, accent: Color3)
	local row = new("Frame", { Name = "Line", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = order, Parent = card }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = MID_V, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local t = touch()
	if key == "WASD" then
		for i, k in ipairs({ "W", "A", "S", "D" }) do cap(k, accent, row, i) end
	elseif key == "LMB" then
		if t then cap("TAP", accent, row, 1) else mouse(row, 1) end
	elseif key == "SPACE" then
		cap(t and "JUMP" or "SPACE", accent, row, 1)
	elseif key ~= "" and not t then
		cap(Keys.label(key), accent, row, 1)
	end
	label({ Name = "Text", Text = text, TextSize = 22, Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 9, Parent = row }, nil)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), Parent = row.Text })
end

-- the closing ring: it meets the key at the moment to press it
local cue = new("Frame", { Name = "Cue", BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.62), Size = UDim2.fromOffset(90, 90), Visible = false, Parent = gui })
scaled(cue)
local ring = new("ImageLabel", { Name = "Ring", BackgroundTransparency = 1, Image = IMG.enso, ImageColor3 = INK.crimson, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Parent = cue })
local cueKey = new("Frame", { Name = "Key", BackgroundColor3 = INK.bone, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(52, 52), Parent = cue }, {
	new("UICorner", { CornerRadius = UDim.new(0, 9) }) })
local cueText = label({ Name = "Text", TextSize = 26, TextScaled = false, TextColor3 = INK.bg, Size = UDim2.fromScale(1, 1), Parent = cueKey })
local cueScale = new("UIScale", { Parent = cueKey })
local cueGen = 0
local function swingCue(lead: number)
	cueGen += 1
	local g = cueGen
	cueText.Text = Keys.label("Defend")
	cueText.TextSize = #cueText.Text > 2 and 15 or 26
	cue.Visible = true
	cueKey.BackgroundColor3, cueText.TextColor3, cueScale.Scale = INK.bone, INK.bg, 1
	ring.Size, ring.ImageTransparency, ring.Rotation = UDim2.fromOffset(300, 300), 0.75, 60
	local close = math.max(lead - 0.16, 0.2) -- a touch early, for reaction time
	tween(ring, close, { Size = UDim2.fromOffset(84, 84), ImageTransparency = 0, Rotation = -30 }, Enum.EasingStyle.Linear)
	task.delay(close, function()
		if g ~= cueGen then return end
		cueKey.BackgroundColor3, cueText.TextColor3, cueScale.Scale = INK.crimson, INK.bone, 1.3
		tween(cueScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(ring, 0.35, { Size = UDim2.fromOffset(130, 130), ImageTransparency = 1 })
		task.wait(0.45)
		if g == cueGen then cue.Visible = false end
	end)
end

-- skip: click it, or hold Enter (Enter can't be rebound to anything else)
local skip = new("TextButton", { Name = "Skip", AutoButtonColor = false, Text = "", BackgroundColor3 = INK.bg, BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(250, 38), ClipsDescendants = true, Parent = gui }, { new("UICorner", { CornerRadius = UDim.new(0, 8) }) })
scaled(skip)
local skipFill = new("Frame", { Name = "Fill", BackgroundColor3 = INK.crimson, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = skip }, { new("UICorner", { CornerRadius = UDim.new(0, 8) }) })
local skipText = label({ Name = "Text", TextSize = 15, TextColor3 = INK.dim, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = skip })
skip.MouseEnter:Connect(function() tween(skipText, 0.15, { TextColor3 = INK.bone }) end)
skip.MouseLeave:Connect(function() tween(skipText, 0.15, { TextColor3 = INK.dim }) end)

-- black between the yard and the arena
local cover = new("ScreenGui", { Name = "ApacheTutorialFade", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, Enabled = false, Parent = pg })
local black = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK.black, GroupTransparency = 1, Parent = cover })
local coverText = label({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(900, 60), TextSize = 40, Parent = black })
local function fade(on: boolean, t: number)
	cover.Enabled = true
	if t <= 0 then black.GroupTransparency = on and 0 or 1 else tween(black, t, { GroupTransparency = on and 0 or 1 }, Enum.EasingStyle.Quad) end
	if not on then task.delay(t + 0.05, function() if black.GroupTransparency >= 0.99 then cover.Enabled = false end end) end
end

local function rescale()
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.55, 1.15) -- same curve as the HUD
	for _, u in ipairs(scales) do u.Scale = s end
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

---------------------------------------------------------------- markers: an arrow over a target, or a circle on the ground
-- The arrow is drawn on the screen: over the target while you can see it, at the edge pointing the way when you can't.
local marks: { { arrow: ImageLabel, over: BasePart, up: number, part: BasePart?, disc: ImageLabel?, dead: boolean? } } = {}
local function clearMarks()
	for _, m in ipairs(marks) do
		m.arrow:Destroy()
		if m.part then m.part:Destroy() end
	end
	table.clear(marks)
end
local function arrowOver(over: BasePart, up: number): any
	local a = new("ImageLabel", { Name = "Arrow", BackgroundTransparency = 1, Image = IMG.arrow, ImageColor3 = hex("#F0203F"), AnchorPoint = CENTER, ZIndex = 0,
		Size = UDim2.fromOffset(78, 50), Visible = false, Parent = gui })
	return { arrow = a, over = over, up = up }
end
local function placeArrow(m, t: number)
	if m.dead or not m.over.Parent then m.arrow.Visible = false return end
	local size = camera.ViewportSize
	local p, seen = camera:WorldToViewportPoint(m.over.Position + Vector3.new(0, m.up, 0))
	m.arrow.Visible = true
	if seen then
		m.arrow.Position = UDim2.fromOffset(p.X, math.max(p.Y, 60) + math.sin(t * 5) * 6)
		m.arrow.Rotation = 90
	else
		local d = Vector2.new(p.X - size.X / 2, p.Y - size.Y / 2)
		if p.Z < 0 then d = -d end
		d = d.Magnitude > 1 and d.Unit or Vector2.new(0, 1)
		local r = 0.3 * size.Y + math.sin(t * 5) * 6
		m.arrow.Position = UDim2.fromOffset(size.X / 2 + d.X * r, size.Y / 2 + d.Y * r)
		m.arrow.Rotation = math.deg(math.atan2(d.Y, d.X))
	end
end
local function markAt(pos: Vector3)
	local p = new("Part", { Name = "TutorialCircle", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1,
		Size = Vector3.new(10, 0.1, 10), CFrame = CFrame.new(pos + Vector3.new(0, 0.12, 0)), Parent = camera })
	local sg = new("SurfaceGui", { Face = Enum.NormalId.Top, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(400, 400), LightInfluence = 0, Parent = p })
	local disc = new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.enso, ImageColor3 = INK.crimson, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.95, 0.95), Parent = sg })
	local m = arrowOver(p, 6)
	m.part, m.disc = p, disc
	table.insert(marks, m)
end
-- "Live": everyone standing in our own Live folder gets an arrow (looked up here, since they may stream in late)
local watching = false
local function markLiving()
	local live = workspace:FindFirstChild("ApacheTutorial") and workspace.ApacheTutorial:FindFirstChild("Live_" .. player.UserId)
	for _, c in ipairs(live and live:GetChildren() or {}) do
		local hum = c:FindFirstChildOfClass("Humanoid")
		local head1 = c:FindFirstChild("Head")
		if not (hum and head1 and hum.Health > 0) then continue end
		local known = false
		for _, m in ipairs(marks) do if m.over == head1 then known = true break end end
		if known then continue end
		local m = arrowOver(head1, 3)
		hum.HealthChanged:Connect(function(h) if h <= 0 then m.dead = true end end)
		table.insert(marks, m)
	end
end

---------------------------------------------------------------- steps
local step: any = nil -- the definition in TutorialSteps
local count = 0
local drawn: string? = nil -- which version of the card is up
local countText: TextLabel? = nil
local byId = {}
for _, s in ipairs(Script.Steps) do byId[s.Id] = s end

local function mode(): string? local c = player.Character return c and c:GetAttribute("ApacheMode") end
local function draw(force: boolean?)
	if not step then return end
	local need = step.Mode and mode() ~= step.Mode and step.Mode or nil
	local key = tostring(step.Id or step.Title) .. ":" .. tostring(need)
	if key == drawn and not force then return end
	drawn = key
	for _, c in ipairs(card:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	countText = nil
	local accent = step.Mode and ACCENT[step.Mode] or INK.crimson
	if need then
		line(1, need, touch() and (Script.Draw[need] .. ": tap it in the list, bottom right") or Script.Draw[need], accent)
	else
		for i, l in ipairs(touch() and step.Touch or step.Lines) do line(i, l[1], l[2], accent) end
	end
	if step.Note then
		label({ Name = "Note", Text = step.Note, TextSize = 16, TextColor3 = INK.dim, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 20, Parent = card })
	end
	if (step.Goal or 1) > 1 then
		countText = label({ Name = "Count", Text = count .. " / " .. step.Goal, TextSize = 26, TextColor3 = count > 0 and INK.brass or INK.bone, Size = UDim2.fromOffset(120, 30),
			LayoutOrder = 21, Parent = card })
	end
end
local function setTitle(text: string)
	title.Text = text
	stroke.ImageColor3 = INK.crimson
	wipe.Offset = Vector2.new(-0.6, 0)
	tween(wipe, 0.5, { Offset = Vector2.new(0.6, 0) })
	titleScale.Scale = 1.25
	tween(titleScale, 0.45, { Scale = 1 })
end
local function setDots(i: number, total: number)
	for _, c in ipairs(dots:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	for n = 1, total do
		local now = n == i
		new("Frame", { Name = tostring(n), LayoutOrder = n, BorderSizePixel = 0, Size = UDim2.fromOffset(now and 30 or 12, 12), BackgroundColor3 = n < i and INK.crimson or (now and INK.bone or INK.faint), Parent = dots }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIStroke", { Color = INK.black, Thickness = 1.5, Transparency = 0.4 }),
		})
	end
end
local missGen = 0
local function miss(why: string)
	missGen += 1
	local g = missGen
	warn1.Text = Script.Miss[why] or ""
	warn1.TextTransparency, warn1.TextStrokeTransparency = 0, 0.3
	sound(Config.Sounds.EmptyClick, 0.4, 0.9)
	task.delay(1.5, function()
		if g == missGen then tween(warn1, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 }) end
	end)
end

local function rootOf(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
-- true once you stand near `near` (or anywhere, if nil) with solid ground loaded underneath
local function arrived(near: Vector3?, limit: number): boolean
	local t0 = os.clock()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	while os.clock() - t0 < limit do
		local r = rootOf()
		if r and (not near or (r.Position - near).Magnitude < 30) then
			params.FilterDescendantsInstances = { player.Character :: Model }
			if workspace:Raycast(r.Position, Vector3.new(0, -12, 0), params) then return true end
		end
		task.wait(0.05)
	end
	return false
end
-- camera behind the character, looking the way they face, or toward a point
local function lookAhead(toward: Vector3?)
	local r = rootOf()
	if not r then return end
	local cf = CFrame.new(r.Position) * r.CFrame.Rotation
	if toward then cf = CFrame.lookAt(r.Position, Vector3.new(toward.X, r.Position.Y, toward.Z)) end
	camera.CFrame = CFrame.lookAt((cf * CFrame.new(0, 5, 13)).Position, (cf * CFrame.new(0, 1, -12)).Position)
end

local active = false
local leaving = false
local enterAt: number? = nil
local function askSkip()
	if not active or leaving then return end
	leaving = true
	skipFill.Size = UDim2.fromScale(1, 1)
	Remote:FireServer("Skip")
end
skip.Activated:Connect(askSkip)
UserInputService.InputBegan:Connect(function(input)
	if active and input.KeyCode == Enum.KeyCode.Return and not UserInputService:GetFocusedTextBox() then enterAt = os.clock() end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Return then
		enterAt = nil
		if not leaving then tween(skipFill, 0.2, { Size = UDim2.fromScale(0, 1) }) end
	end
end)

local loop: RBXScriptConnection? = nil
local function run(on: boolean)
	active = on
	gui.Enabled = on
	if loop then loop:Disconnect(); loop = nil end
	watching = false
	if not on then clearMarks(); cue.Visible = false; step = nil; return end
	leaving, enterAt = false, nil
	skipFill.Size = UDim2.fromScale(0, 1)
	skipText.Text = touch() and "SKIP TUTORIAL" or "HOLD ENTER TO SKIP"
	lesson.GroupTransparency = 1
	local t = 0
	loop = RunService.RenderStepped:Connect(function(dt)
		t += dt
		for _, m in ipairs(marks) do
			placeArrow(m, t)
			if m.disc then m.disc.Rotation -= dt * 50 end
		end
		draw()
		if watching then markLiving() end
		if enterAt and not leaving then
			local k = (os.clock() - enterAt) / HOLD
			skipFill.Size = UDim2.fromScale(math.clamp(k, 0, 1), 1)
			if k >= 1 then askSkip() end
		end
	end)
end

Remote.OnClientEvent:Connect(function(m)
	if m.kind == "Begin" then
		coverText.Text = "TUTORIAL"
		fade(true, 0)
		run(true)
		arrived(m.at, 8)
		lookAhead()
		Remote:FireServer("Ready", touch())
		task.wait(0.3)
		lookAhead()
		fade(false, 0.6)
	elseif m.kind == "Step" then
		step, count, drawn = byId[m.id], 0, nil
		clearMarks()
		setTitle(step.Title)
		setDots(m.i, m.total)
		draw()
		lesson.Position = UDim2.new(0.5, 0, 0, -20)
		tween(lesson, 0.45, { Position = UDim2.new(0.5, 0, 0, 10), GroupTransparency = 0 })
		sound(Config.Sounds.Slash, 0.3, 1.1)
		local t = m.target
		watching = t == "Live"
		if typeof(t) == "Vector3" then markAt(t) end
	elseif m.kind == "Count" then
		count = m.n
		if countText and step then
			countText.Text = count .. " / " .. step.Goal
			countText.TextColor3 = INK.brass
			countText.TextSize = 36
			tween(countText, 0.35, { TextSize = 26 }, Enum.EasingStyle.Back)
		end
		sound(Config.Sounds.ModeClick, 0.5, 1 + count * 0.12)
	elseif m.kind == "Good" then
		watching = false
		clearMarks()
		cueGen += 1
		cue.Visible = false
		title.Text = "WELL DONE"
		titleScale.Scale = 1.3
		tween(titleScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(stroke, 0.2, { ImageColor3 = INK.brass })
		local d = dots:FindFirstChild(tostring(m.i))
		if d then tween(d, 0.25, { BackgroundColor3 = INK.crimson }) end
		sound(Config.Sounds.KnifeOpen, 0.6, 1.15)
	elseif m.kind == "Swing" then
		swingCue(m.lead)
	elseif m.kind == "Miss" then
		miss(m.why)
	elseif m.kind == "Done" then
		step, count, drawn = Script.Done, 0, nil
		clearMarks()
		setTitle(step.Title)
		draw()
		skipText.Text = touch() and "TO THE ARENA" or "HOLD ENTER TO GO NOW"
		sound(Config.Sounds.Finisher, 0.5, 0.9)
	elseif m.kind == "Leave" then
		coverText.Text = "TO THE ARENA"
		fade(true, 0.45)
		task.wait(0.5)
		run(false)
		-- the server puts you on a team pad, then clears InTutorial
		local t0 = os.clock()
		while player:GetAttribute("InTutorial") and os.clock() - t0 < 12 do task.wait(0.05) end
		arrived(nil, 5)
		lookAhead(Vector3.zero) -- the pads look at the middle of the map (the body already turned with the old camera)
		task.wait(0.2)
		fade(false, 0.7)
	end
end)
