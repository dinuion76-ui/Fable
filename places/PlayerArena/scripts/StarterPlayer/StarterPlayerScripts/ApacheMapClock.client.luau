--!strict
-- Map rotation on screen: the map's name and "next map in" at the very top, and a fade to black with the next map's name while
-- the server swaps maps. Reads Workspace attributes MapName, MapEndsAt (server time) and MapChanging (ApacheMaps).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local BG, BONE, DIM, CRIMSON = Color3.fromHex("#0B0B0D"), Color3.fromHex("#F0EBE1"), Color3.fromHex("#C4BEB2"), Color3.fromHex("#D21F3C")
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local function new(class: string, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	o.Parent = props.Parent
	return o
end

local gui = new("ScreenGui", { Name = "ApacheMapClock", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5, Parent = pg })
local pill = new("Frame", { Name = "Clock", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(0, 36),
	AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = BG, BackgroundTransparency = 0.3, Parent = gui })
new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = pill })
new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), Parent = pill })
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10),
	SortOrder = Enum.SortOrder.LayoutOrder, Parent = pill })
local scale = new("UIScale", { Parent = pill })
local nameLbl = new("TextLabel", { Name = "MapName", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36),
	FontFace = BOLD, TextSize = 18, TextColor3 = BONE, Text = "", LayoutOrder = 1, Parent = pill })
new("Frame", { Name = "Split", Size = UDim2.fromOffset(1, 18), BackgroundColor3 = DIM, BackgroundTransparency = 0.5, BorderSizePixel = 0, LayoutOrder = 2, Parent = pill })
new("TextLabel", { Name = "Next", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36),
	FontFace = BOLD, TextSize = 13, TextColor3 = DIM, Text = "NEXT MAP IN", LayoutOrder = 3, Parent = pill })
-- fixed width, so the pill doesn't twitch as the digits change
local timeLbl = new("TextLabel", { Name = "Time", BackgroundTransparency = 1, Size = UDim2.fromOffset(46, 36), FontFace = BOLD, TextSize = 18,
	TextColor3 = BONE, TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 4, Parent = pill })
local function rescale()
	local v = camera.ViewportSize
	scale.Scale = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.66, 1.15) -- same curve as the HUD
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

local shown = -1
RunService.Heartbeat:Connect(function()
	local ends = workspace:GetAttribute("MapEndsAt")
	pill.Visible = type(ends) == "number" and not player:GetAttribute("InTutorial")
	if type(ends) ~= "number" then return end
	local left = math.max(math.ceil(ends - workspace:GetServerTimeNow()), 0)
	if left == shown then return end
	shown = left
	nameLbl.Text = string.upper(tostring(workspace:GetAttribute("MapName") or ""))
	timeLbl.Text = ("%d:%02d"):format(left // 60, left % 60)
	timeLbl.TextColor3 = left <= 30 and CRIMSON or BONE
end)

-- fade between maps
local cover = new("ScreenGui", { Name = "ApacheMapFade", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 50, Enabled = false, Parent = pg })
local black = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), GroupTransparency = 1, Parent = cover })
new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, -8), Size = UDim2.fromOffset(600, 24),
	FontFace = BOLD, TextSize = 16, TextColor3 = DIM, Text = "NEXT MAP", Parent = black })
local nextLbl = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(900, 60),
	FontFace = BOLD, TextSize = 48, TextColor3 = BONE, Text = "", Parent = black })
local function changing()
	local name = workspace:GetAttribute("MapChanging")
	if type(name) == "string" and not player:GetAttribute("InTutorial") then
		nextLbl.Text = string.upper(name)
		cover.Enabled = true
		TweenService:Create(black, TweenInfo.new(0.45), { GroupTransparency = 0 }):Play()
	elseif cover.Enabled then
		local t = TweenService:Create(black, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { GroupTransparency = 1 })
		t.Completed:Once(function() if workspace:GetAttribute("MapChanging") == nil then cover.Enabled = false end end)
		t:Play()
	end
end
workspace:GetAttributeChangedSignal("MapChanging"):Connect(changing)
changing()
