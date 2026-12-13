--!strict
-- Mod panel (only given to Config.ModUserIds by ApacheServer; the server checks every action too).
-- A "MOD" button next to the settings gear opens it: spawn training dummies or any enemy kind 10-12 studs in front of
-- you, make spawned enemies passive (they keep their reflexes but never attack), clear everything you spawned, and
-- switch to any map in the rotation right away (its 10 minutes start over).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Remote = Apache:WaitForChild("Remotes"):WaitForChild("ModAction") :: RemoteFunction

local BG, PANEL, BONE, DIM, FAINT, CRIMSON = Color3.fromHex("#0B0B0D"), Color3.fromHex("#1A1A1F"), Color3.fromHex("#F0EBE1"),
	Color3.fromHex("#C4BEB2"), Color3.fromHex("#5C5752"), Color3.fromHex("#D21F3C")
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local function new(class: string, props: { [string]: any }, kids: { Instance }?): any
	local o = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then (o :: any)[k] = v end end
	for _, k in ipairs(kids or {}) do k.Parent = o end
	o.Parent = props.Parent
	return o
end
local function corner(r: number) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.FontFace = props.FontFace or BOLD
	props.TextColor3 = props.TextColor3 or BONE
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", props)
end

-- top-bar button, right of the settings gear
local btn = new("TextButton", { Name = "ModButton", Text = "MOD", FontFace = BOLD, TextSize = 13, TextColor3 = BONE, AutoButtonColor = false,
	BackgroundColor3 = Color3.fromRGB(18, 18, 21), BackgroundTransparency = 0.3, Size = UDim2.fromOffset(52, 44), Parent = gui }, { corner(22) })
local panel = new("CanvasGroup", { Name = "Panel", BackgroundColor3 = BG, BackgroundTransparency = 0.1, GroupTransparency = 1, Visible = false,
	Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = gui }, {
	corner(10),
	new("UIStroke", { Color = CRIMSON, Thickness = 1, Transparency = 0.4 }),
	new("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local scale = new("UIScale", { Parent = panel })
label({ Text = "MOD PANEL", TextSize = 18, LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 22), Parent = panel })
label({ Text = "Only you can see this. Spawns appear in front of you.", TextSize = 12, TextColor3 = DIM, LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 16), Parent = panel })
local status = label({ Name = "Status", Text = "", TextSize = 12, TextColor3 = DIM, LayoutOrder = 99, Size = UDim2.new(1, 0, 0, 16), Parent = panel })

local function say(ok: boolean, msg: any)
	status.Text = tostring(msg or "")
	status.TextColor3 = ok and BONE or CRIMSON
end
local function section(text: string, order: number)
	label({ Text = text, TextSize = 13, TextColor3 = DIM, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), Parent = panel })
end
local function rowButton(order: number, title: string, note: string?, onClick: () -> (), tagText: string?)
	local b = new("TextButton", { Text = "", AutoButtonColor = false, LayoutOrder = order, BackgroundColor3 = PANEL, BackgroundTransparency = 0.15,
		Size = UDim2.new(1, 0, 0, note and 40 or 30), Parent = panel }, { corner(6) })
	label({ Text = title, TextSize = 14, Position = UDim2.fromOffset(10, note and 4 or 0), Size = UDim2.new(1, -70, 0, note and 18 or 30), Parent = b })
	if note then label({ Text = note, TextSize = 11, TextColor3 = DIM, Position = UDim2.fromOffset(10, 21), Size = UDim2.new(1, -70, 0, 14), Parent = b }) end
	local tag = label({ Text = tagText or "SPAWN", TextSize = 11, TextColor3 = BG, TextXAlignment = Enum.TextXAlignment.Center, BackgroundTransparency = 0,
		BackgroundColor3 = BONE, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(54, 20), Parent = b })
	tag.BackgroundTransparency = 0
	corner(4).Parent = tag
	b.MouseEnter:Connect(function() TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = CRIMSON }):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(b, TweenInfo.new(0.2), { BackgroundColor3 = PANEL }):Play() end)
	b.Activated:Connect(onClick)
	return b, tag
end
local function call(action: string, arg: any)
	task.spawn(function()
		local ok, a, b = pcall(function() return Remote:InvokeServer(action, arg) end)
		if ok then say(a == true, b) else say(false, a) end
	end)
end

-- contents come from the server (Config.ModEnemies + the dummy templates)
local passive = false
task.spawn(function()
	local ok, good, data = pcall(function() return Remote:InvokeServer("List") end)
	if not (ok and good and type(data) == "table") then say(false, "Couldn't load the spawn list") return end
	passive = data.passive == true
	section("MAP", 2)
	local mapTags: { [string]: TextLabel } = {}
	for i, m in ipairs(data.maps or {}) do
		local _, tag = rowButton(2 + i, m.name, nil, function()
			if workspace:GetAttribute("MapRoot") ~= m.id then say(true, "Switching to " .. m.name .. "...") end
			call("Map", m.id)
		end, "SWITCH")
		mapTags[m.id] = tag
	end
	local function showMap()
		for id, tag in pairs(mapTags) do
			local here = workspace:GetAttribute("MapRoot") == id
			tag.Text = here and "ACTIVE" or "SWITCH"
			tag.BackgroundColor3 = here and CRIMSON or BONE
			tag.TextColor3 = here and BONE or BG
		end
	end
	workspace:GetAttributeChangedSignal("MapRoot"):Connect(showMap)
	showMap()
	section("TUTORIAL", 6)
	rowButton(7, "Play it now", nil, function() call("Tutorial", "Start") end, "START")
	rowButton(8, "Offer it at my next join", nil, function() call("Tutorial", "Reset") end, "RESET")
	section("TRAINING DUMMIES", 10)
	for i, d in ipairs(data.dummies) do rowButton(10 + i, d.title, nil, function() call("Dummy", d.id) end) end
	section("ENEMIES", 30)
	for i, e in ipairs(data.enemies) do rowButton(30 + i, e.title, e.note, function() call("Enemy", e.id) end) end
	-- passive toggle + clear
	local pRow = new("TextButton", { Text = "", AutoButtonColor = false, LayoutOrder = 80, BackgroundColor3 = PANEL, BackgroundTransparency = 0.15,
		Size = UDim2.new(1, 0, 0, 40), Parent = panel }, { corner(6) })
	label({ Text = "PASSIVE ENEMIES", TextSize = 14, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -80, 0, 18), Parent = pRow })
	label({ Text = "Never attack; still block, parry, weave", TextSize = 11, TextColor3 = DIM, Position = UDim2.fromOffset(10, 21),
		Size = UDim2.new(1, -80, 0, 14), Parent = pRow })
	local track = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(44, 22),
		BackgroundColor3 = FAINT, Parent = pRow }, { corner(11) })
	local knob = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = BONE, Parent = track }, { corner(8) })
	local function showPassive()
		track.BackgroundColor3 = passive and CRIMSON or FAINT
		knob.Position = passive and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
	end
	showPassive()
	pRow.Activated:Connect(function()
		passive = not passive
		showPassive()
		call("Passive", passive)
	end)
	local clear = new("TextButton", { Text = "CLEAR EVERYTHING I SPAWNED", FontFace = BOLD, TextSize = 13, TextColor3 = BG, AutoButtonColor = false,
		LayoutOrder = 90, BackgroundColor3 = BONE, Size = UDim2.new(1, 0, 0, 30), Parent = panel }, { corner(6) })
	clear.Activated:Connect(function() call("Clear") end)
end)

-- placement + scale (same idea as Settings: grows and shrinks with the window, always fits under the top bar)
local panelTop = 0
local function fit()
	local v = workspace.CurrentCamera.ViewportSize
	local s = math.clamp(math.min(v.Y / 1080 * 1.35, v.X / 1000), 0.5, 1.15)
	local natural = panel.AbsoluteSize.Y / math.max(scale.Scale, 0.01)
	if natural > 1 then s = math.min(s, (v.Y - panelTop - 12) / natural) end
	s = math.max(s, 0.4)
	if math.abs(scale.Scale - s) > 0.001 then scale.Scale = s end
end
local function place()
	local ins = GuiService.TopbarInset
	local h = math.max(ins.Height, 44)
	local y = ins.Min.Y + (h - 44) / 2 + 5 -- level with Roblox's own buttons and the settings gear
	btn.Position = UDim2.fromOffset(ins.Min.X + 6 + 52, y) -- right of the gear
	-- right of where the Settings panel opens, so both can be open
	panel.Position = UDim2.fromOffset(ins.Min.X + 6 + 400 * scale.Scale, y + 70)
	panelTop = y + 70
	fit()
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
place()

local open = false
local function setOpen(on: boolean)
	open = on
	player:SetAttribute("ApacheModOpen", on) -- frees the mouse from shift lock while the panel is open
	if on then
		panel.Visible = true
		TweenService:Create(panel, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
		UserInputService.MouseIconEnabled = true
	else
		TweenService:Create(panel, TweenInfo.new(0.15), { GroupTransparency = 1 }):Play()
		task.delay(0.16, function() if not open then panel.Visible = false end end)
	end
	btn.BackgroundColor3 = on and CRIMSON or Color3.fromRGB(18, 18, 21)
	btn.BackgroundTransparency = on and 0.05 or 0.3
end
btn.Activated:Connect(function() setOpen(not open) end)
-- out of the way when the tutorial starts
player:GetAttributeChangedSignal("InTutorial"):Connect(function() if open and player:GetAttribute("InTutorial") then setOpen(false) end end)
