--!strict
-- The scoreboard, in the middle of the screen: hold Tab to look, or tap Tab to leave it up until the next tap. On touch,
-- tap the map clock at the top. Red and Blue side by side, best first. It replaces Roblox's own player list (switched off
-- in ApacheIntro / ApacheUI). Reads player attributes Level, MapKills and MapDeaths (ApacheEconomy; they restart on every map).
local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local TAP = 0.25 -- a Tab press shorter than this leaves the board up
local W, H, COL = 1000, 600, 440
local LIST_H, ROW, GAP = 392, 38, 4 -- rows shrink to fit a big team, so nobody is ever cut off
local hex = Color3.fromHex
local INK = { bg = hex("#0B0B0D"), bone = hex("#F0EBE1"), dim = hex("#C4BEB2"), faint = hex("#5C5752"), crimson = hex("#D21F3C"), brass = hex("#C9A24A"), black = hex("#060607") }
local TEAM_INK = { Red = INK.crimson, Blue = hex("#3F6FB5") }
local IMG = { panel = "rbxassetid://128998146277156", bar = "rbxassetid://101997380521729", grain = "rbxassetid://104716809636286" }
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local LEFT, RIGHT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

local function new(class: string, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	o.Parent = props.Parent
	return o
end
local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.FontFace = BOLD
	props.TextColor3 = props.TextColor3 or INK.bone
	props.Text = props.Text or ""
	return new("TextLabel", props)
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint), props):Play()
end

local gui = new("ScreenGui", { Name = "ApacheScoreboard", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 12, Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
local holder = new("Frame", { Name = "Holder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(W, H), Parent = gui })
local scale = new("UIScale", { Parent = holder })
local win = new("CanvasGroup", { Name = "Window", BackgroundTransparency = 1, GroupTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = holder })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.panel, Size = UDim2.fromScale(1, 1), ImageTransparency = 0.04, Parent = win })
new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.grain, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(160, 160), ImageColor3 = INK.bone,
	ImageTransparency = 0.82, Size = UDim2.fromScale(1, 1), Parent = win })
local mapLbl = label({ Name = "Map", Position = UDim2.fromOffset(52, 30), Size = UDim2.fromOffset(560, 40), TextSize = 32, TextXAlignment = LEFT, Parent = win })
local clockLbl = label({ Name = "Clock", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -52, 0, 34), Size = UDim2.fromOffset(340, 36), TextSize = 18,
	TextColor3 = INK.dim, TextXAlignment = RIGHT, Parent = win })

-- columns: x of each number's centre inside a team's half
local NUMS = { { key = "Level", head = "LVL", x = 250 }, { key = "Kills", head = "K", x = 306 }, { key = "Deaths", head = "D", x = 356 }, { key = "KD", head = "K/D", x = 408 } }

type Row = { frame: Frame, edge: Frame, face: ImageLabel, name: TextLabel, nums: { [string]: TextLabel }, userId: number }
type Side = { team: string, total: TextLabel, count: TextLabel, list: Frame, rows: { Row }, empty: TextLabel }
local function buildSide(teamName: string, x: number): Side
	local color = (TEAM_INK :: any)[teamName] or INK.brass
	local f = new("Frame", { Name = teamName, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 88), Size = UDim2.fromOffset(COL, 480), Parent = win })
	new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.bar, ImageColor3 = color, Size = UDim2.fromOffset(COL, 46), Parent = f })
	label({ Text = string.upper(teamName), Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(160, 44), TextSize = 22, TextXAlignment = LEFT, ZIndex = 2, Parent = f })
	local count = label({ Name = "Count", Position = UDim2.fromOffset(130, 0), Size = UDim2.fromOffset(160, 44), TextSize = 13, TextXAlignment = LEFT, ZIndex = 2, Parent = f })
	local total = label({ Name = "Total", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(COL - 24, 0), Size = UDim2.fromOffset(120, 44), TextSize = 26,
		TextXAlignment = RIGHT, ZIndex = 2, Parent = f })
	label({ Text = "PLAYER", Position = UDim2.fromOffset(52, 54), Size = UDim2.fromOffset(120, 20), TextSize = 12, TextColor3 = INK.dim, TextXAlignment = LEFT, Parent = f })
	for _, n in ipairs(NUMS) do
		label({ Text = n.head, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(n.x, 54), Size = UDim2.fromOffset(60, 20), TextSize = 12, TextColor3 = INK.dim,
			TextXAlignment = CENTER, Parent = f })
	end
	local list = new("Frame", { Name = "List", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 78), Size = UDim2.fromOffset(COL, LIST_H), Parent = f })
	local empty = label({ Text = "Nobody here yet", Position = UDim2.fromOffset(0, 16), Size = UDim2.fromOffset(COL, 30), TextSize = 15, TextColor3 = INK.faint, TextXAlignment = CENTER, Parent = list })
	return { team = teamName, total = total, count = count, list = list, rows = {}, empty = empty }
end
local sides: { Side } = { buildSide("Red", 48), buildSide("Blue", W - 48 - COL) }

local function buildRow(side: Side): Row
	local f = new("Frame", { BackgroundColor3 = INK.bone, BackgroundTransparency = 0.94, BorderSizePixel = 0, Parent = side.list })
	new("UICorner", { CornerRadius = UDim.new(0, 5), Parent = f })
	local edge = new("Frame", { Name = "You", BackgroundColor3 = INK.brass, BorderSizePixel = 0, Size = UDim2.new(0, 4, 1, 0), Visible = false, Parent = f })
	new("UICorner", { CornerRadius = UDim.new(0, 2), Parent = edge })
	local face = new("ImageLabel", { Name = "Face", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), BackgroundColor3 = INK.faint,
		BackgroundTransparency = 0.5, Parent = f })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = face })
	local nums: { [string]: TextLabel } = {}
	for _, n in ipairs(NUMS) do
		nums[n.key] = label({ Name = n.key, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(n.x, 0), Size = UDim2.new(0, 60, 1, 0), TextXAlignment = CENTER,
			TextColor3 = n.key == "Kills" and INK.bone or INK.dim, Parent = f })
	end
	local name = label({ Name = "PlayerName", Position = UDim2.fromOffset(52, 0), Size = UDim2.new(0, 166, 1, 0), TextXAlignment = LEFT, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
	return { frame = f, edge = edge, face = face, name = name, nums = nums, userId = 0 }
end

local function num(p: Player, attr: string): number
	local v = p:GetAttribute(attr)
	return type(v) == "number" and v or 0
end
local function sideOf(p: Player): string
	local t = p.Team
	return t and t.Name == "Blue" and "Blue" or "Red"
end
local function refreshClock()
	local ends = workspace:GetAttribute("MapEndsAt")
	mapLbl.Text = string.upper(tostring(workspace:GetAttribute("MapName") or ""))
	if type(ends) ~= "number" then clockLbl.Text = "" return end
	local left = math.max(math.ceil(ends - workspace:GetServerTimeNow()), 0)
	clockLbl.Text = ("NEXT MAP IN  %d:%02d"):format(left // 60, left % 60)
end
local function refresh()
	refreshClock()
	for _, side in ipairs(sides) do
		local list = {}
		local total = 0
		for _, p in ipairs(Players:GetPlayers()) do
			if sideOf(p) == side.team then
				local k, d = num(p, "MapKills"), num(p, "MapDeaths")
				total += k
				table.insert(list, { p = p, k = k, d = d, lvl = math.max(num(p, "Level"), 1) })
			end
		end
		table.sort(list, function(a, b)
			if a.k ~= b.k then return a.k > b.k end
			if a.d ~= b.d then return a.d < b.d end
			if a.lvl ~= b.lvl then return a.lvl > b.lvl end
			return a.p.UserId < b.p.UserId
		end)
		side.total.Text = tostring(total)
		side.count.Text = #list == 1 and "1 PLAYER" or (#list .. " PLAYERS")
		side.empty.Visible = #list == 0
		local pitch = math.min(ROW + GAP, LIST_H / math.max(#list, 1))
		local gap = pitch > 24 and GAP or 1
		local h = pitch - gap
		local size = math.clamp(math.floor(h * 0.45), 9, 17)
		for i, e in ipairs(list) do
			local r = side.rows[i]
			if not r then r = buildRow(side); side.rows[i] = r end
			local me = e.p == player
			r.frame.Visible = true
			r.frame.Position = UDim2.fromOffset(0, (i - 1) * pitch)
			r.frame.Size = UDim2.fromOffset(COL, h)
			r.frame.BackgroundTransparency = me and 0.8 or 0.94
			r.edge.Visible = me
			r.face.Size = UDim2.fromOffset(math.min(h - 4, 30), math.min(h - 4, 30))
			if r.userId ~= e.p.UserId then
				r.userId = e.p.UserId
				r.face.Image = e.p.UserId > 0 and ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(e.p.UserId) or ""
			end
			r.name.Text = e.p.DisplayName
			r.name.TextSize = size
			r.nums.Level.Text = tostring(e.lvl)
			r.nums.Kills.Text = tostring(e.k)
			r.nums.Deaths.Text = tostring(e.d)
			r.nums.KD.Text = ("%.1f"):format(e.d > 0 and e.k / e.d or e.k)
			for _, l in pairs(r.nums) do l.TextSize = size end
		end
		for i = #list + 1, #side.rows do side.rows[i].frame.Visible = false end
	end
end

local open = false
local gen = 0
local function setOpen(on: boolean)
	if on == open then return end
	open = on
	gen += 1
	local g = gen
	if on then
		local v = camera.ViewportSize
		scale.Scale = math.clamp(math.min(v.X / (W + 60), v.Y / (H + 110)), 0.35, 1.15)
		refresh()
		gui.Enabled = true
		win.Position = UDim2.fromOffset(0, 14)
		tween(win, 0.14, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
		tween(win, 0.3, { Position = UDim2.fromOffset(0, 0) })
		task.spawn(function() -- only costs anything while it's up
			while open and gen == g do
				task.wait(0.25)
				if open and gen == g then refresh() end
			end
		end)
	else
		tween(win, 0.12, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(0.13, function() if gen == g then gui.Enabled = false end end)
	end
end

local pressedAt: number? = nil -- set while this Tab press is the one that opened the board
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode ~= Enum.KeyCode.Tab or processed or UserInputService:GetFocusedTextBox() then return end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then return end -- Alt+Tab leaves the game
	if open then
		pressedAt = nil
		setOpen(false)
	else
		pressedAt = os.clock()
		setOpen(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode ~= Enum.KeyCode.Tab or not pressedAt then return end
	if os.clock() - pressedAt > TAP then setOpen(false) end
	pressedAt = nil
end)
UserInputService.WindowFocusReleased:Connect(function() pressedAt = nil; setOpen(false) end)

-- no keyboard: tap the map clock
task.spawn(function()
	local clock = pg:WaitForChild("ApacheMapClock"):WaitForChild("Clock") :: GuiObject
	clock.Active = true
	clock.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then setOpen(not open) end
	end)
end)
holder.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then setOpen(false) end
end)
