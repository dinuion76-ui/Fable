--!strict
-- Missions + stats, client side (same ink style as ApacheUI):
--   * HUD tracker (top-left, under the settings gear): the three active missions with progress
--   * Journal (J): MISSIONS, STATS and WEAPONS tabs (WEAPONS is built by ApacheWeapons), and REPLAY TUTORIAL
--   * a "MISSION COMPLETE" banner when one pays out
-- Data comes from player attributes "Missions" / "Stats" (JSON) published by ApacheEconomy.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Fx: RemoteEvent = Apache:WaitForChild("Remotes"):WaitForChild("Fx")
local camera = workspace.CurrentCamera

local function hex(h: string) return Color3.fromHex(h) end
local INK = { bg = hex("#0B0B0D"), panel = hex("#141416"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"),
	crimson = hex("#D21F3C"), brass = hex("#C9A24A"), black = hex("#060607") }
local IMG = { bar = "rbxassetid://101997380521729", panel = "rbxassetid://128998146277156", underline = "rbxassetid://79779738445866",
	grain = "rbxassetid://104716809636286", slash = "rbxassetid://138307318383204" }
local SERIF = "rbxasset://fonts/families/AccanthisADFStd.json"
local F_REG, F_BOLD = Font.new(SERIF, Enum.FontWeight.Regular), Font.new(SERIF, Enum.FontWeight.Bold)
local HAIR = utf8.char(0x200A)

local function new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do if k ~= "Parent" then (o :: any)[k] = v end end
	for _, c in ipairs(children or {}) do c.Parent = o end
	if props and props.Parent then o.Parent = props.Parent end
	return o
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out, 0, false, delay or 0), props)
	tw:Play()
	return tw
end
local function track(s: string, n: number?): string
	local out = {}
	for _, c in utf8.codes(s) do table.insert(out, utf8.char(c)) end
	return table.concat(out, string.rep(HAIR, n or 2))
end
local function text(props: { [string]: any }): TextLabel
	local l = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = INK.bone, FontFace = F_REG, TextSize = 14,
		Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, TextStrokeColor3 = INK.black, TextStrokeTransparency = 0.72 })
	for k, v in pairs(props) do (l :: any)[k] = v end
	return l
end
local function fmt(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function decode(attr: string): any
	local raw = player:GetAttribute(attr)
	if type(raw) ~= "string" then return nil end
	local ok, v = pcall(function() return HttpService:JSONDecode(raw) end)
	return ok and v or nil
end

local pg = player:WaitForChild("PlayerGui")
for _, n in ipairs({ "ApacheJournal", "ApacheMissionHud" }) do local o = pg:FindFirstChild(n); if o then o:Destroy() end end

--------------------------------------------------------------------------- HUD tracker
local hud = new("ScreenGui", { Name = "ApacheMissionHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, Parent = pg })
local card = new("CanvasGroup", { Name = "Tracker", BackgroundColor3 = INK.bg, BackgroundTransparency = 0.4, Size = UDim2.fromOffset(300, 0),
	AutomaticSize = Enum.AutomaticSize.Y, Parent = hud }, {
	new("UICorner", { CornerRadius = UDim.new(0, 8) }),
	new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local hudScale = new("UIScale", { Parent = card })
-- the header is a button: it opens the journal on its MISSIONS tab (wired below, next to setOpen)
local missionsBtn = new("TextButton", { Name = "MissionsButton", AutoButtonColor = false, Text = "", LayoutOrder = 0, BackgroundColor3 = INK.bone,
	BackgroundTransparency = 0.88, Size = UDim2.new(1, 0, 0, 30), Parent = card }, {
	new("UICorner", { CornerRadius = UDim.new(0, 6) }),
	new("UIStroke", { Color = INK.bone, Transparency = 0.75, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
})
local missionsHdr = text({ Text = track("MISSIONS", 2), TextSize = 15, FontFace = F_BOLD, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Parent = missionsBtn })
local missionsCap = new("Frame", { Name = "Key", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -7, 0.5, 0), Size = UDim2.fromOffset(20, 18),
	AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = INK.bone, Parent = missionsBtn }, {
	new("UICorner", { CornerRadius = UDim.new(0, 4) }), new("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }),
})
local missionsKey = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(0, 10, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, FontFace = F_BOLD,
	TextColor3 = INK.bg, Text = "", Parent = missionsCap })
missionsBtn.MouseEnter:Connect(function() tween(missionsBtn, 0.15, { BackgroundColor3 = INK.crimson, BackgroundTransparency = 0.15 }) end)
missionsBtn.MouseLeave:Connect(function() tween(missionsBtn, 0.2, { BackgroundColor3 = INK.bone, BackgroundTransparency = 0.88 }) end)
do -- its keycap shows the player's own journal key
	local Keys = require(Apache:WaitForChild("Keybinds"))
	local function hdr() missionsKey.Text = Keys.label("Journal") end
	Keys.Changed:Connect(hdr)
	hdr()
end
local hudRows: { any } = {}
for i = 1, Config.Missions.Slots do
	local row = new("Frame", { Name = "M" .. i, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Parent = card })
	local label = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -56, 0, 20), TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 15, FontFace = F_REG, TextColor3 = INK.bone, TextStrokeColor3 = INK.black,
		TextStrokeTransparency = 0.72, Text = "", Parent = row })
	local count = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(56, 20),
		TextXAlignment = Enum.TextXAlignment.Right, TextSize = 14, FontFace = F_BOLD, TextColor3 = INK.dim, Text = "", Parent = row })
	local trackBar = new("Frame", { Position = UDim2.new(0, 0, 0, 25), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = INK.faint,
		BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = row }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = INK.crimson, BorderSizePixel = 0, Parent = trackBar },
		{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	hudRows[i] = { row = row, label = label, count = count, fill = fill, id = nil, n = -1 }
end
-- a small arrow tab on the tracker's right edge slides it off to the left (and back); the choice lasts the session
local collapsed = false
local tab = new("TextButton", { Name = "TrackerToggle", AutoButtonColor = false, Text = "‹", TextSize = 26, FontFace = F_BOLD,
	TextColor3 = INK.bone, BackgroundColor3 = INK.bg, BackgroundTransparency = 0.4, AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromOffset(22, 44), Parent = hud }, { new("UICorner", { CornerRadius = UDim.new(0, 6) }) })
local TweenService = game:GetService("TweenService")
local function placeHud(animate: boolean?)
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.66, 1.15)
	hudScale.Scale = s
	-- bottom-left, stacked just above the health / stamina block (ApacheUI vitals: 34 px in, 58 px up, 142 px tall;
	-- the dash / shift lock chips fill the strip under it)
	card.AnchorPoint = Vector2.new(0, 1)
	local w = 300 * s
	local x = collapsed and -(w + 20) or 34
	local goal = UDim2.new(0, x, 1, -58 - (142 + 18) * s)
	local tabGoal = UDim2.new(0, collapsed and 6 or (34 + w + 6), 1, -58 - (142 + 18) * s - card.AbsoluteSize.Y / 2)
	if animate then
		local info = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(card, info, { Position = goal }):Play()
		TweenService:Create(tab, info, { Position = tabGoal }):Play()
	else
		card.Position = goal
		tab.Position = tabGoal
	end
	tab.Text = collapsed and "›" or "‹"
end
tab.Activated:Connect(function()
	collapsed = not collapsed
	placeHud(true)
end)
tab.MouseEnter:Connect(function() tab.BackgroundTransparency = 0.15 end)
tab.MouseLeave:Connect(function() tab.BackgroundTransparency = 0.4 end)
card:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() placeHud(false) end)
camera:GetPropertyChangedSignal("ViewportSize"):Connect(function() placeHud(false) end)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function() placeHud(false) end)
placeHud(false)

--------------------------------------------------------------------------- journal window (J)
local jgui = new("ScreenGui", { Name = "ApacheJournal", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 11, Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
-- dim backdrop (just a frame: J / Esc close the journal, so a stray click never does)
local shade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK.black, BackgroundTransparency = 1, ZIndex = 0, Parent = jgui })
local holder = new("Frame", { Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(860, 560),
	BackgroundTransparency = 1, ZIndex = 2, Parent = jgui })
local holderScale = new("UIScale", { Parent = holder })
local win = new("CanvasGroup", { Name = "Window", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Parent = holder })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.panel, Size = UDim2.fromScale(1, 1), ImageTransparency = 0.04, Parent = win })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.grain, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(160, 160),
	ImageColor3 = INK.bone, ImageTransparency = 0.82, Size = UDim2.fromScale(1, 1), Parent = win })
text({ Text = track("JOURNAL", 3), TextSize = 40, FontFace = F_BOLD, Position = UDim2.fromOffset(56, 28), Parent = win })
text({ Text = track("J  TO CLOSE", 2), TextSize = 13, TextColor3 = INK.dim, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -56, 0, 44), Parent = win })
-- tabs
local tabsF = new("Frame", { Name = "Tabs", BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 92), Size = UDim2.fromOffset(748, 36), Parent = win })
local tabLine = new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.underline, ImageColor3 = INK.crimson, Size = UDim2.fromOffset(120, 12),
	Position = UDim2.fromOffset(-6, 28), Parent = tabsF })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.underline, ImageColor3 = INK.faint, ImageTransparency = 0.2, Size = UDim2.fromOffset(748, 8),
	Position = UDim2.fromOffset(56, 136), Parent = win })
local pages: { [string]: Frame } = {}
local tabs: { [string]: any } = {}
local activeTab = "Missions"
for i, name in ipairs({ "Missions", "Stats", "Weapons" }) do
	local b = new("TextButton", { Name = name .. "Tab", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset((i - 1) * 170, 0),
		Size = UDim2.fromOffset(150, 32), Parent = tabsF })
	local l = text({ Text = track(string.upper(name), 3), TextSize = 19, TextColor3 = INK.dim, Position = UDim2.fromOffset(0, 2), Parent = b })
	tabs[name] = { button = b, label = l, x = (i - 1) * 170 }
	pages[name] = new("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 156), Size = UDim2.fromOffset(748, 370),
		Visible = false, Parent = win })
end

-- missions page: one card per active mission
local mCards: { any } = {}
new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = pages.Missions })
for i = 1, Config.Missions.Slots do
	local c = new("Frame", { LayoutOrder = i, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.25, Size = UDim2.new(1, 0, 0, 100), Parent = pages.Missions },
		{ new("UICorner", { CornerRadius = UDim.new(0, 8) }) })
	new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.slash, ImageColor3 = INK.crimson, Size = UDim2.fromOffset(12, 28), Position = UDim2.fromOffset(18, 18), Parent = c })
	local title = text({ Text = "", TextSize = 22, FontFace = F_BOLD, Position = UDim2.fromOffset(42, 16), Parent = c })
	local reward = text({ Text = "", TextSize = 14, TextColor3 = INK.brass, Position = UDim2.fromOffset(44, 46), Parent = c })
	local count = text({ Text = "", TextSize = 18, FontFace = F_BOLD, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 18), Parent = c })
	local bar = new("Frame", { Position = UDim2.new(0, 44, 0, 74), Size = UDim2.new(1, -66, 0, 8), BackgroundColor3 = INK.faint, BackgroundTransparency = 0.2,
		BorderSizePixel = 0, Parent = c }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = INK.crimson, BorderSizePixel = 0, Parent = bar }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	mCards[i] = { title = title, reward = reward, count = count, fill = fill }
end
text({ Text = "Finish a mission and a new one takes its place.", TextSize = 13, TextColor3 = INK.dim, LayoutOrder = 99, Parent = pages.Missions })

-- stats page: three columns of label / value
local statCells: { [string]: TextLabel } = {}
local statsGrid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = pages.Stats }, {
	new("UIGridLayout", { CellSize = UDim2.fromOffset(240, 36), CellPadding = UDim2.fromOffset(14, 4), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical, FillDirectionMaxCells = 9 }),
})
for i, s in ipairs(Config.StatList) do
	local cell = new("Frame", { LayoutOrder = i, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.45, Parent = statsGrid },
		{ new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -90, 1, 0), TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 14, FontFace = F_REG, TextColor3 = INK.dim, Text = s.Label, Parent = cell })
	statCells[s.Key] = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0, 80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right, TextSize = 17, FontFace = F_BOLD, TextColor3 = INK.bone, Text = "0", Parent = cell })
end

-- weapons page: what each weapon does, with moving examples. It only runs while you can see it
local weapons = require(script.Parent:WaitForChild("ApacheWeapons"))(pages.Weapons, { new = new, text = text, track = track, tween = tween, INK = INK, IMG = IMG,
	bold = F_BOLD, regular = F_REG, scale = function(): number return holderScale.Scale end })

-- replay the tutorial: the second click starts it, since it takes you out of the arena. The server refuses in the middle of a fight
do
	local Remote = Apache:WaitForChild("Remotes"):WaitForChild("Tutorial") :: RemoteEvent
	local b = new("TextButton", { Name = "ReplayTutorial", Text = "", AutoButtonColor = false, BackgroundColor3 = INK.bone, BackgroundTransparency = 0.88, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, -2), Size = UDim2.fromOffset(212, 32), Parent = tabsF }, {
		new("UICorner", { CornerRadius = UDim.new(0, 6) }),
		new("UIStroke", { Color = INK.bone, Transparency = 0.6, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
	})
	local l = text({ TextSize = 15, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = b })
	local sure, g = false, 0
	local function say(s: string, hot: boolean, back: number?)
		g += 1
		local mine = g
		l.Text = track(s, 1)
		tween(b, 0.15, { BackgroundColor3 = hot and INK.crimson or INK.bone, BackgroundTransparency = hot and 0.1 or 0.88 })
		if back then task.delay(back, function() if mine == g then sure = false; say("REPLAY TUTORIAL", false) end end) end
	end
	say("REPLAY TUTORIAL", false)
	b.Activated:Connect(function()
		if sure then
			sure = false
			say("STARTING", false, 2)
			Remote:FireServer("Replay")
		else
			sure = true
			say("LEAVE THE ARENA?", true, 3)
		end
	end)
	Remote.OnClientEvent:Connect(function(m) if m.kind == "NoReplay" then say("NOT DURING A FIGHT", true, 2.5) end end)
	local function shown() b.Visible = not player:GetAttribute("InTutorial") end
	player:GetAttributeChangedSignal("InTutorial"):Connect(shown)
	shown()
end

local open = false
local function setTab(name: string)
	activeTab = name
	weapons.show(open and name == "Weapons")
	for n, t in pairs(tabs) do
		tween(t.label, 0.25, { TextColor3 = n == name and INK.bone or INK.dim })
		pages[n].Visible = n == name
	end
	tween(tabLine, 0.4, { Position = UDim2.fromOffset(tabs[name].x - 6, 28) })
end
for n, t in pairs(tabs) do t.button.Activated:Connect(function() setTab(n) end) end

--------------------------------------------------------------------------- data -> UI
local function missionRows(): { any }
	local out = {}
	for _, m in ipairs(decode("Missions") or {}) do
		local t = Config.MissionById(m.id)
		if t then table.insert(out, { t = t, n = tonumber(m.n) or 0, id = m.id }) end
	end
	return out
end
local function refreshMissions()
	local list = missionRows()
	for i, r in ipairs(hudRows) do
		local m = list[i]
		r.row.Visible = m ~= nil
		if m then
			local frac = math.clamp(m.n / m.t.Goal, 0, 1)
			r.label.Text = m.t.Text
			r.count.Text = fmt(m.n) .. " / " .. fmt(m.t.Goal)
			if r.id == m.id and m.n > r.n then
				-- progress tick: flash the count
				r.count.TextColor3 = INK.crimson
				tween(r.count, 0.6, { TextColor3 = INK.dim })
			end
			tween(r.fill, 0.35, { Size = UDim2.fromScale(frac, 1) })
			r.id, r.n = m.id, m.n
		end
		local c = mCards[i]
		if c and m then
			c.title.Text = m.t.Text
			c.reward.Text = track(("REWARD  ·  %s COINS  ·  %s XP"):format(fmt(m.t.Coins), fmt(m.t.XP)), 1)
			c.count.Text = fmt(m.n) .. " / " .. fmt(m.t.Goal)
			tween(c.fill, 0.35, { Size = UDim2.fromScale(math.clamp(m.n / m.t.Goal, 0, 1), 1) })
		end
	end
end
local function refreshStats()
	local S = decode("Stats") or {}
	for _, s in ipairs(Config.StatList) do
		local cell = statCells[s.Key]
		if s.Kind == "ratio" then
			local a, b = S[s.A] or 0, S[s.B] or 0
			cell.Text = string.format("%.2f", b > 0 and a / b or a)
		elseif s.Kind == "pct" then
			local a, b = S[s.A] or 0, S[s.B] or 0
			cell.Text = b > 0 and string.format("%d%%", math.floor(a / b * 100 + 0.5)) or "—"
		else
			cell.Text = fmt(S[s.Key] or 0)
		end
	end
end
player:GetAttributeChangedSignal("Missions"):Connect(refreshMissions)
player:GetAttributeChangedSignal("Stats"):Connect(refreshStats)
refreshMissions()
refreshStats()
local function applyTracker() card.Visible = player:GetAttribute("SettingTracker") ~= false and not player:GetAttribute("InTutorial"); tab.Visible = card.Visible end
player:GetAttributeChangedSignal("InTutorial"):Connect(applyTracker)
player:GetAttributeChangedSignal("SettingTracker"):Connect(applyTracker)
applyTracker()

--------------------------------------------------------------------------- open / close
local gen = 0
local function setOpen(on: boolean)
	if on == open then return end
	open = on
	gen += 1
	local g = gen
	player:SetAttribute("ApacheJournalOpen", on) -- the combat camera frees the mouse while this is set
	if on then
		refreshMissions(); refreshStats()
		setTab(activeTab)
		jgui.Enabled = true
		UserInputService.MouseIconEnabled = true
		local v = camera.ViewportSize
		holderScale.Scale = math.clamp(math.min(v.X / 940, v.Y / 640), 0.45, 1)
		tween(shade, 0.3, { BackgroundTransparency = 0.35 })
		win.GroupTransparency = 1
		win.Position = UDim2.fromOffset(0, 24)
		tween(win, 0.35, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
		tween(win, 0.6, { Position = UDim2.fromOffset(0, 0) })
	else
		tween(shade, 0.25, { BackgroundTransparency = 1 })
		tween(win, 0.22, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.24, function() if g == gen then jgui.Enabled = false; weapons.show(false) end end)
		local c = player.Character
		UserInputService.MouseIconEnabled = not (c and c:GetAttribute("ApacheMode") == "Gun") or UserInputService.TouchEnabled
	end
end
player:GetAttributeChangedSignal("InTutorial"):Connect(function() if player:GetAttribute("InTutorial") then setOpen(false) end end)
missionsBtn.Activated:Connect(function()
	if open and activeTab == "Missions" then setOpen(false) return end
	setTab("Missions")
	setOpen(true)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Journal then setOpen(not open)
	elseif input.KeyCode == Enum.KeyCode.Escape and open then setOpen(false) end
end)

--------------------------------------------------------------------------- mission complete banner
local bannerGui = new("ScreenGui", { Name = "ApacheMissionBanner", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 15, Parent = pg })
local banner = new("CanvasGroup", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.fromOffset(620, 110),
	BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = bannerGui })
local bannerScale = new("UIScale", { Parent = banner })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.bar, ImageColor3 = INK.crimson, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4),
	Size = UDim2.fromOffset(460, 60), Parent = banner })
local bTitle = text({ Text = track("MISSION COMPLETE", 3), TextSize = 28, FontFace = F_BOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 34), Parent = banner })
local bText = text({ Text = "", TextSize = 18, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Parent = banner })
local bReward = text({ Text = "", TextSize = 14, TextColor3 = INK.brass, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 94), Parent = banner })
local queue: { any } = {}
local showing = false
local function showNext()
	local d = table.remove(queue, 1)
	if not d then showing = false return end
	showing = true
	bText.Text = d.text or ""
	bReward.Text = track(("+%s COINS  ·  +%s XP"):format(fmt(d.coins or 0), fmt(d.xp or 0)), 1)
	banner.Visible = true
	banner.GroupTransparency = 1
	bannerScale.Scale = 1.15
	tween(banner, 0.3, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
	tween(bannerScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	local s = Instance.new("Sound")
	s.SoundId = (Config.Sounds and (Config.Sounds.Finisher or Config.Sounds.Recock)) or ""
	s.Volume = 0.5
	s.Parent = bannerGui
	s:Play()
	game:GetService("Debris"):AddItem(s, 3)
	task.delay(2.6, function()
		tween(banner, 0.4, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.45, function() banner.Visible = false; showNext() end)
	end)
end
-- the Commissaire in the square hands out the missions: talking to him opens the journal
Fx.OnClientEvent:Connect(function(d)
	if typeof(d) == "table" and d.kind == "Talk" and d.open == "Journal" then
		task.delay(0.6, function() setTab("Missions"); setOpen(true) end)
	end
end)
Fx.OnClientEvent:Connect(function(d)
	if typeof(d) ~= "table" or d.kind ~= "Mission" then return end
	table.insert(queue, d)
	if not showing then showNext() end
end)
