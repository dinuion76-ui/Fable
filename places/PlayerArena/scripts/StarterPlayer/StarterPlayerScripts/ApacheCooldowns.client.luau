--!strict
-- Two chips side by side right under the stamina bar (bottom-left, out of the line of sight). They follow the vitals
-- block's position, scale and fade (ApacheUI.Vitals).
--  Dash: while it recharges the chip fills crimson, shows the seconds left and has a red outline; when it's ready again
--  it pops and flashes. ApacheMovement writes the ready time as the player attribute ApacheDashReady (os.clock()).
--  Block (only while the knuckles are in hand): the same cooldown look after the guard comes down
--  (player attribute ApacheBlockReady, written by ApacheClient); lit brass while the guard is up.
--  Shift lock: lit brass and ON while the lock applies (player attribute ApacheShiftLock, from ApacheMouseLock), dim and
--  OFF otherwise. While the revolver holds the lock on, the keycap becomes a padlock and the chip reads LOCKED; pressing
--  the key then rattles the padlock (ApacheLockDenied).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Keys = require(Apache:WaitForChild("Keybinds"))
local pg = player:WaitForChild("PlayerGui")

local BG, BONE, DIM, CRIMSON, BRASS = Color3.fromHex("#0B0B0D"), Color3.fromHex("#F0EBE1"), Color3.fromHex("#C4BEB2"), Color3.fromHex("#D21F3C"), Color3.fromHex("#D9A441")
local F_BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local DASH_W, LOCK_W, BLOCK_W, H = 146, 212, 150, 36

local gui = Instance.new("ScreenGui")
gui.Name = "ApacheCooldowns"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 4
gui.Parent = pg
local col = Instance.new("CanvasGroup")
col.Name = "Column"
col.BackgroundTransparency = 1
col.AnchorPoint = Vector2.new(0, 0)
col.Size = UDim2.fromOffset(DASH_W + LOCK_W + BLOCK_W + 8 * 3 + 8, H + 8)
col.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = col
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.Padding = UDim.new(0, 4)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = col

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- the shared look: keycap, name, right-aligned value, fill and outline
local function chip(order: number, action: string, label: string, W: number)
	local holder = Instance.new("Frame") -- fixed slot; the chip inside can pop without shoving its neighbour
	holder.Name = action
	holder.LayoutOrder = order
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(W + 8, H)
	holder.Parent = col
	local f = Instance.new("Frame")
	f.Name = "Chip"
	f.AnchorPoint = Vector2.new(0, 0.5)
	f.Position = UDim2.new(0, 4, 0.5, 0)
	f.Size = UDim2.fromOffset(W, H)
	f.BackgroundColor3 = BG
	f.BackgroundTransparency = 0.25
	f.ClipsDescendants = true
	f.Parent = holder
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 7)
	local pop = Instance.new("UIScale")
	pop.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = BONE
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = BONE
	fill.BackgroundTransparency = 0.85
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = f
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 7)
	local key = Instance.new("TextLabel")
	key.Name = "Key"
	key.BackgroundColor3 = BONE
	key.TextColor3 = BG
	key.FontFace = F_BOLD
	key.TextSize = 14
	key.AnchorPoint = Vector2.new(0, 0.5)
	key.Position = UDim2.new(0, 7, 0.5, 0)
	key.Size = UDim2.fromOffset(0, 24)
	key.AutomaticSize = Enum.AutomaticSize.X
	key.ZIndex = 3
	key.Parent = f
	Instance.new("UICorner", key).CornerRadius = UDim.new(0, 4)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 7), UDim.new(0, 7)
	pad.Parent = key
	local name = Instance.new("TextLabel")
	name.Name = "Label"
	name.BackgroundTransparency = 1
	name.Text = label
	name.TextColor3 = BONE
	name.FontFace = F_BOLD
	name.TextSize = 16
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Position = UDim2.fromOffset(0, 0)
	name.Size = UDim2.new(1, -60, 1, 0)
	name.ZIndex = 3
	name.Parent = f
	local secs = Instance.new("TextLabel")
	secs.Name = "Seconds"
	secs.BackgroundTransparency = 1
	secs.Text = ""
	secs.TextColor3 = BONE
	secs.FontFace = F_BOLD
	secs.TextSize = 18
	secs.TextXAlignment = Enum.TextXAlignment.Right
	secs.AnchorPoint = Vector2.new(1, 0)
	secs.Position = UDim2.new(1, -10, 0, 0)
	secs.Size = UDim2.new(0, 50, 1, 0)
	secs.ZIndex = 3
	secs.Parent = f
	local function relabel()
		key.Text = Keys.label(action)
		task.defer(function() name.Position = UDim2.fromOffset(key.AbsoluteSize.X / math.max(scale.Scale, 0.01) + 16, 0) end)
	end
	Keys.Changed:Connect(relabel)
	relabel()
	return { frame = f, fill = fill, stroke = stroke, name = name, key = key, value = secs, pop = pop, relabel = relabel }
end

local function cooldownChip(order: number, action: string, label: string, cooldown: number, attr: string)
	local c = chip(order, action, label, DASH_W)
	local fill, stroke, name, key, secs, pop = c.fill, c.stroke, c.name, c.key, c.value, c.pop
	local wasCooling = false
	return function()
		local readyAt = player:GetAttribute(attr) :: number?
		local left = readyAt and (readyAt - os.clock()) or 0
		local cooling = left > 0
		if cooling then
			fill.Size = UDim2.fromScale(math.clamp(1 - left / cooldown, 0, 1), 1)
			secs.Text = string.format("%.1f", left)
			if not wasCooling then
				-- just used: punch in, go red
				fill.BackgroundColor3 = CRIMSON
				fill.BackgroundTransparency = 0.3
				stroke.Color = CRIMSON
				stroke.Transparency = 0.1
				name.TextColor3 = DIM
				key.BackgroundTransparency = 0.45
				pop.Scale = 0.9
				tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		elseif wasCooling then
			-- ready again: pop + white flash, then settle
			fill.Size = UDim2.fromScale(1, 1)
			secs.Text = ""
			fill.BackgroundColor3 = BONE
			fill.BackgroundTransparency = 0.2
			tween(fill, 0.6, { BackgroundTransparency = 0.85 })
			stroke.Color = BONE
			stroke.Transparency = 0
			tween(stroke, 0.8, { Transparency = 0.55 })
			name.TextColor3 = BONE
			key.BackgroundTransparency = 0
			pop.Scale = 1.14
			tween(pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		wasCooling = cooling
	end
end

local function lockChip(order: number)
	local c = chip(order, "ShiftLock", "SHIFT LOCK", LOCK_W)
	c.value.TextSize = 16
	c.value.Size = UDim2.new(0, 80, 1, 0)
	-- the padlock that stands in for the keycap: a brass tile with a dark body and shackle
	local function frame(props: { [string]: any }, round: number): Frame
		local o = Instance.new("Frame")
		o.BorderSizePixel = 0
		for k, v in pairs(props) do (o :: any)[k] = v end
		Instance.new("UICorner", o).CornerRadius = UDim.new(0, round)
		return o
	end
	local padlock = frame({ Name = "Padlock", BackgroundColor3 = BRASS, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0),
		Size = UDim2.fromOffset(26, 24), ZIndex = 3, Visible = false, Parent = c.frame }, 4)
	local shackle = frame({ Name = "Shackle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5),
		Size = UDim2.fromOffset(7, 10), ZIndex = 4, Parent = padlock }, 4)
	local bow = Instance.new("UIStroke")
	bow.Color, bow.Thickness = BG, 2
	bow.Parent = shackle
	frame({ Name = "Body", BackgroundColor3 = BG, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(14, 10), ZIndex = 5, Parent = padlock }, 2)
	player:GetAttributeChangedSignal("ApacheLockDenied"):Connect(function()
		padlock.Rotation = 16
		TweenService:Create(padlock, TweenInfo.new(0.45, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
	end)
	local shownOn: boolean?, shownForced: boolean? = nil, nil
	Keys.Changed:Connect(function() shownForced = nil end) -- a rebind re-lays the keycap and name: lay them out again
	return function()
		local char = player.Character
		local on = player:GetAttribute("ApacheShiftLock") == true
		local forced = on and Config.ShiftLock.GunForced and char ~= nil and char:GetAttribute("ApacheMode") == "Gun"
		if forced ~= shownForced then
			shownForced = forced
			c.key.Visible = not forced
			padlock.Visible = forced
			c.value.Text = forced and "LOCKED" or on and "ON" or "OFF"
			if forced then c.name.Position = UDim2.fromOffset(42, 0) else c.relabel() end
		end
		if on == shownOn then return end
		local first = shownOn == nil
		shownOn = on
		c.value.Text = forced and "LOCKED" or on and "ON" or "OFF"
		c.value.TextColor3 = on and BRASS or DIM
		c.name.TextColor3 = on and BONE or DIM
		c.fill.BackgroundColor3 = BRASS
		c.stroke.Color = on and BRASS or BONE
		tween(c.fill, 0.2, { BackgroundTransparency = on and 0.72 or 1 })
		tween(c.stroke, 0.2, { Transparency = on and 0.1 or 0.7 })
		if not first then
			c.pop.Scale = on and 1.1 or 0.93
			tween(c.pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
end

-- BLOCK: shown only with the knuckles in hand. Cooling down like DASH after the guard drops; brass while it's up.
local function blockChip(order: number)
	local cool = cooldownChip(order, "Defend", "BLOCK", Config.Defense.BlockCooldown, "ApacheBlockReady")
	local holder = col:FindFirstChild("Defend") :: Frame
	local chipF = holder:FindFirstChild("Chip") :: Frame
	local stroke = chipF:FindFirstChildOfClass("UIStroke") :: UIStroke
	local label = chipF:FindFirstChild("Label") :: TextLabel
	local wasUp = false
	return function()
		local char = player.Character
		local held = char ~= nil and char:GetAttribute("ApacheMode") == "Knuckles"
		holder.Visible = held
		if not held then return end
		local up = char:GetAttribute("Blocking") == true
		if up ~= wasUp then
			wasUp = up
			stroke.Color = up and BRASS or BONE
			stroke.Transparency = up and 0.1 or 0.55
			label.TextColor3 = up and BRASS or BONE
		end
		if not up then cool() end
	end
end

local updaters = {
	cooldownChip(1, "Dash", "DASH", Config.Movement.DashCooldown, "ApacheDashReady"),
	lockChip(2),
	blockChip(3),
}

-- sit right under the stamina bar, left edges lined up, same scale and fade as the vitals block
local function vitals(): CanvasGroup?
	local ui = pg:FindFirstChild("ApacheUI")
	local v = ui and ui:FindFirstChild("Vitals")
	return (v and v:IsA("CanvasGroup")) and v or nil
end
RunService.RenderStepped:Connect(function()
	local v = vitals()
	if v then
		local vs = v:FindFirstChildOfClass("UIScale")
		local s = vs and vs.Scale or 1
		scale.Scale = s
		local body = v:FindFirstChild("Body")
		local st = body and body:FindFirstChild("Stamina") :: GuiObject?
		-- AbsolutePosition is measured below the top bar; this gui ignores the inset, so add it back
		local inset = GuiService:GetGuiInset()
		if st then
			col.Position = UDim2.fromOffset(st.AbsolutePosition.X - 8 * s + inset.X, st.AbsolutePosition.Y + st.AbsoluteSize.Y + 2 * s + inset.Y)
		else
			col.Position = UDim2.fromOffset(v.AbsolutePosition.X + 4 * s + inset.X, v.AbsolutePosition.Y + v.AbsoluteSize.Y + inset.Y)
		end
		col.GroupTransparency = v.GroupTransparency
		col.Visible = v.Visible
	else
		col.Position = UDim2.new(0, 34, 1, -46)
	end
	for _, u in ipairs(updaters) do u() end
end)
