--!strict
-- Bold text, always on (the setting is gone for now; SettingBoldText = false would still turn it off): every text in the Apache screens
-- uses the dash / slide chips' lettering (Merriweather Bold). Each label's own font is remembered, so switching the
-- setting off brings back the original thin text. A script that later changes a label's font sets its thin-mode font.
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

-- a strong table (a weak one can lose Instances that are still on screen); entries are dropped when a label is destroyed
local original: { [Instance]: Font } = {}
local applying = false
local function boldOn(): boolean return player:GetAttribute("SettingBoldText") ~= false end

local function isText(d: Instance): boolean
	return d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")
end
local function apply(t: any)
	applying = true
	t.FontFace = boldOn() and BOLD or (original[t] or t.FontFace)
	applying = false
end
local function hook(t: any)
	if original[t] then return end
	original[t] = t.FontFace
	t.Destroying:Connect(function() original[t] = nil end)
	t:GetPropertyChangedSignal("FontFace"):Connect(function()
		-- (signals are deferred, so this can run after apply() finished: our own bold font is never taken as the original)
		if applying or t.FontFace == BOLD then return end
		original[t] = t.FontFace
		if boldOn() then apply(t) end
	end)
	if boldOn() then apply(t) end
end
local function watch(gui: Instance)
	if not (gui:IsA("LayerCollector") and gui.Name:sub(1, 6) == "Apache") then return end
	for _, d in ipairs(gui:GetDescendants()) do if isText(d) then hook(d) end end
	gui.DescendantAdded:Connect(function(d) if isText(d) then hook(d) end end)
end
for _, g in ipairs(pg:GetChildren()) do watch(g) end
pg.ChildAdded:Connect(watch)

player:GetAttributeChangedSignal("SettingBoldText"):Connect(function()
	for t in pairs(original) do
		if t.Parent then apply(t) end
	end
end)
