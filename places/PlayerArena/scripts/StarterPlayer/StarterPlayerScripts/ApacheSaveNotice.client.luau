--!strict
-- "Progress isn't being saved": on screen while the player attribute SaveOffline is set (ApacheEconomy couldn't read the save
-- and gave a temporary profile), then a short "save loaded" once it could. Waits for PLAY (InMenu) behind the title screen.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local BG, BONE, DIM = Color3.fromHex("#0B0B0D"), Color3.fromHex("#F0EBE1"), Color3.fromHex("#C4BEB2")
local CRIMSON, BRASS = Color3.fromHex("#D21F3C"), Color3.fromHex("#C9A45C")
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local function new(class: string, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	o.Parent = props.Parent
	return o
end

local gui = new("ScreenGui", { Name = "ApacheSaveNotice", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 13, Enabled = false, Parent = pg }) -- over the Armory
local box = new("CanvasGroup", { Name = "Notice", AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(34, 88), Size = UDim2.fromOffset(330, 62),
	BackgroundColor3 = BG, BackgroundTransparency = 0.2, GroupTransparency = 1, Parent = gui })
new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = box })
local scale = new("UIScale", { Parent = box })
local edge = new("Frame", { Name = "Edge", Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = CRIMSON, BorderSizePixel = 0, Parent = box })
local title = new("TextLabel", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -24, 0, 20), FontFace = BOLD,
	TextSize = 15, TextColor3 = BONE, TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = box })
local sub = new("TextLabel", { Name = "Sub", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 32), Size = UDim2.new(1, -24, 0, 18), FontFace = BOLD,
	TextSize = 12, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = box })
local function rescale()
	local v = camera.ViewportSize
	scale.Scale = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.66, 1.15) -- same curve as the HUD
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

local gen = 0
local function show(head: string, text: string, color: Color3)
	gen += 1
	title.Text, sub.Text, edge.BackgroundColor3 = head, text, color
	gui.Enabled = true
	TweenService:Create(box, TweenInfo.new(0.35), { GroupTransparency = 0 }):Play()
end
local function hide()
	gen += 1
	local g = gen
	TweenService:Create(box, TweenInfo.new(0.5), { GroupTransparency = 1 }):Play()
	task.delay(0.5, function() if g == gen then gui.Enabled = false end end)
end

local warned = false -- the warning was on screen, so say when it's over
local function update()
	if player:GetAttribute("InMenu") ~= false then return end
	if player:GetAttribute("SaveOffline") then
		warned = true
		show("PROGRESS ISN'T BEING SAVED", "We can't load your save right now. It's safe. Retrying...", CRIMSON)
	elseif warned then
		warned = false
		show("SAVE LOADED", "Your progress is being saved again.", BRASS)
		local g = gen
		task.delay(5, function() if g == gen then hide() end end)
	end
end
player:GetAttributeChangedSignal("SaveOffline"):Connect(update)
player:GetAttributeChangedSignal("InMenu"):Connect(update)
update()
