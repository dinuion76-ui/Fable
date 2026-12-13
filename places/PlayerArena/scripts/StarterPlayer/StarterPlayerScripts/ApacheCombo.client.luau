--!strict
-- Punch combo counter, bottom centre, only while the knuckles are in hand: one brush stroke per punch, the third (bigger,
-- crimson) is the throw. The thin line under them is the time left to keep the combo going (ComboWindow).
-- ApacheClient writes the punch number as the player attribute ApacheCombo and when it was thrown as ApacheComboAt (os.clock()).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Config")) :: any
local pg = player:WaitForChild("PlayerGui")

local BG, BONE, CRIMSON, BRASS = Color3.fromHex("#0B0B0D"), Color3.fromHex("#F0EBE1"), Color3.fromHex("#D21F3C"), Color3.fromHex("#D9A441")
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local BRUSH = "rbxassetid://101997380521729"
local WINDOW: number = Config.Modes.Knuckles.ComboWindow or 1
local OFF = 0.78 -- transparency of a stroke that hasn't been earned yet

local function new(class: string, props: { [string]: any }): any
	local o = Instance.new(class) :: any
	for k, v in pairs(props) do if k ~= "Parent" then o[k] = v end end
	o.Parent = props.Parent
	return o
end
local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local gui = new("ScreenGui", { Name = "ApacheCombo", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, Parent = pg })
local group = new("CanvasGroup", { Name = "Combo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -64),
	Size = UDim2.fromOffset(380, 104), GroupTransparency = 1, Visible = false, Parent = gui })
local scale = new("UIScale", { Parent = group })
local caption = new("TextLabel", { Name = "Caption", BackgroundTransparency = 1, FontFace = FONT, TextSize = 17, TextColor3 = BONE, Text = "", Size = UDim2.new(1, 0, 0, 24), Parent = group })
new("UIStroke", { Color = BG, Thickness = 1.5, Transparency = 0.3, Parent = caption })

local strokes: { any } = {}
for i, x in ipairs({ 76, 164, 278 }) do
	local last = i == 3
	local holder = new("Frame", { Name = "Punch" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, 58),
		Size = UDim2.fromOffset(last and 128 or 80, last and 50 or 40), Parent = group })
	new("ImageLabel", { Name = "Back", BackgroundTransparency = 1, Image = BRUSH, ImageColor3 = BG, ImageTransparency = 0.35, Size = UDim2.fromScale(1, 1), Parent = holder })
	local paint = new("ImageLabel", { Name = "Paint", BackgroundTransparency = 1, Image = BRUSH, ImageColor3 = last and CRIMSON or BRASS, ImageTransparency = OFF,
		Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = holder })
	local text = new("TextLabel", { Name = "Number", BackgroundTransparency = 1, FontFace = FONT, TextSize = last and 22 or 20, Text = last and "THROW" or tostring(i), TextColor3 = BONE,
		TextTransparency = 0.35, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = holder })
	new("UIStroke", { Color = BG, Thickness = 1.5, Transparency = 0.4, Parent = text })
	strokes[i] = { paint = paint, text = text, pop = new("UIScale", { Parent = holder }) }
end
local track = new("Frame", { Name = "Time", BackgroundColor3 = BG, BackgroundTransparency = 0.45, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92),
	Size = UDim2.fromOffset(300, 4), Parent = group })
local line = new("Frame", { Name = "Left", BackgroundColor3 = BRASS, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0, 1), Parent = track })

local shown = -1
local function show(n: number) -- 0 = no combo running, 1..3 = that punch was just thrown
	if n == shown then return end
	local up = n > 0
	shown = n
	caption.Text = n == 2 and "NEXT PUNCH THROWS" or "COMBO"
	caption.TextColor3 = n == 2 and BRASS or BONE
	for i, s in ipairs(strokes) do
		local lit = i <= n
		tween(s.paint, lit and 0.08 or 0.25, { ImageTransparency = lit and 0 or OFF })
		tween(s.text, lit and 0.08 or 0.25, { TextTransparency = lit and 0 or 0.35 })
		if up and i == n then
			s.pop.Scale = i == 3 and 1.35 or 1.22
			tween(s.pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		elseif not up then
			tween(s.pop, 0.2, { Scale = 1 })
		end
	end
end
show(0)

local alpha = 0
local scaleFrom: UIScale? = nil
local vitals: CanvasGroup? = nil
RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local held = char ~= nil and char:GetAttribute("ApacheMode") == "Knuckles"
	if not held and alpha <= 0.01 then
		if group.Visible then
			group.Visible = false
			show(0)
		end
		return
	end
	-- same size and fade as the health and stamina block (it hides in menus)
	if not vitals or not vitals.Parent then
		local ui = pg:FindFirstChild("ApacheUI")
		vitals = (ui and ui:FindFirstChild("Vitals")) :: any
		scaleFrom = vitals and vitals:FindFirstChildOfClass("UIScale") or nil
	end
	alpha += ((held and 1 or 0) - alpha) * (1 - math.exp(-16 * dt))
	group.Visible = vitals == nil or vitals.Visible
	group.GroupTransparency = 1 - alpha * (1 - (vitals and vitals.GroupTransparency or 0))
	scale.Scale = scaleFrom and scaleFrom.Scale or 1

	local n = (player:GetAttribute("ApacheCombo") :: number?) or 0
	local age = os.clock() - ((player:GetAttribute("ApacheComboAt") :: number?) or 0)
	local punch = n > 0 and (n - 1) % 3 + 1 or 0
	-- the throw ends the combo: leave it lit for a moment, then start over
	if not held or age > (punch == 3 and 0.5 or WINDOW) then punch = 0 end
	show(punch)
	line.Size = UDim2.fromScale((punch == 1 or punch == 2) and math.clamp(1 - age / WINDOW, 0, 1) or 0, 1)
	if punch == 2 then -- the throw is loaded: its stroke breathes
		strokes[3].paint.ImageTransparency = 0.42 + math.sin(os.clock() * 16) * 0.2
	end
end)
