--!nocheck
--[[
	Liège ambience (server), adapted from the "1800s Liège" cloud session (github dinuion76-ui/Fable).
	Applies the lighting mood, optionally runs a day/night cycle, lights the gas lamps and windows after dark.
	Configure with the attributes on workspace.LiegeAmbience: Mood (Dusk | Night | Dawn | Overcast), CycleMinutes
	(0 = hold the mood; >0 = minutes per full day), ManageLighting, InteriorGrading, FireFlicker.

	Our map comes from ServerStorage.LiegeGenerator, which doesn't tag anything for the ambience, so this script
	tags it at startup: street-lamp heads (LiegeLamp), lit shop windows and lamp cores (LiegeLitWindow), hearth and
	furnace lights (LiegeFire), and turns every close-quarters house into an interior colour-grade zone.
]]
local CollectionService = game:GetService("CollectionService")

local ambience = workspace:WaitForChild("LiegeAmbience")
local Core = require(ambience:WaitForChild("AmbienceCore"))
local liege = workspace:WaitForChild(workspace:GetAttribute("MapRoot") or "Liege", 30)
local seen: { [Instance]: boolean } = {} -- maps already tagged (the rotation brings them back)

-- per-house interior grade (warm forge, smoky tavern, cold lair ...)
local ZONE_GRADES = {
	["Atelier Dolne"] = { Tint = Color3.fromRGB(255, 232, 206), Brightness = 0.02, Contrast = 0.06, Saturation = -0.05 },
	["Taverne du Perron"] = { Tint = Color3.fromRGB(255, 224, 190), Brightness = 0.01, Contrast = 0.08, Saturation = -0.04 },
	["Les Ruelles"] = { Tint = Color3.fromRGB(236, 228, 238), Brightness = -0.02, Contrast = 0.06, Saturation = -0.16 },
	["Le Tripot"] = { Tint = Color3.fromRGB(226, 242, 224), Brightness = 0, Contrast = 0.1, Saturation = -0.08 },
	["Brasserie Saint-Léonard"] = { Tint = Color3.fromRGB(255, 228, 200), Brightness = 0.01, Contrast = 0.07, Saturation = -0.05 },
	["Repaire du Chef"] = { Tint = Color3.fromRGB(230, 214, 238), Brightness = -0.03, Contrast = 0.12, Saturation = -0.12 },
}

local function near(a: number, b: number) return math.abs(a - b) < 0.05 end
local function alreadyTagged(): boolean
	-- the cloud session's map arrives with its lamps, windows and fires tagged
	for _, p in ipairs(CollectionService:GetTagged(Core.TAG_LAMP)) do
		if p:IsDescendantOf(liege) then return true end
	end
	return false
end

local function tagMap()
	if not liege then return end
	local lamps, windows, fires = 0, 0, 0
	local pretagged = seen[liege] or alreadyTagged()
	seen[liege] = true
	for _, l in ipairs(pretagged and {} or liege:GetDescendants()) do
		if l:IsA("PointLight") and l.Parent and l.Parent:IsA("BasePart") then
			local p, s = l.Parent :: BasePart, (l.Parent :: BasePart).Size
			if p.Material == Enum.Material.Neon and p.Color.R > 0.8 and p.Color.G < 0.65 then
				-- hearths and furnaces flicker (client)
				CollectionService:AddTag(l, Core.TAG_FIRE)
				l:SetAttribute("BaseBrightness", l.Brightness)
				fires += 1
			elseif near(s.X, 1.2) and near(s.Y, 1.6) then
				CollectionService:AddTag(p, Core.TAG_LAMP) -- gas-lamp head
				lamps += 1
			elseif near(s.X, 3.4) and near(s.Y, 3.4) then
				CollectionService:AddTag(p, Core.TAG_WINDOW) -- shop window with a lamp behind it
				windows += 1
			end
		elseif l:IsA("BasePart") and l.Material == Enum.Material.Neon and near(l.Size.X, 0.45) and near(l.Size.Y, 0.8) then
			CollectionService:AddTag(l, Core.TAG_WINDOW) -- the flame inside a gas lamp
		end
	end
	-- interior zones from the close-quarters houses
	local zones = ambience:FindFirstChild("InteriorZones") or Instance.new("Folder")
	zones.Name = "InteriorZones"
	zones:ClearAllChildren()
	for _, z in ipairs(CollectionService:GetTagged("CQBZone")) do
		if z:IsA("BasePart") and z:IsDescendantOf(liege) then
			local name = z:GetAttribute("ZoneName") or "House"
			-- a zone that carries its own grade (the cloud session's interiors) keeps it
			local own = z:GetAttribute("Tint") and { Tint = z:GetAttribute("Tint"), Brightness = z:GetAttribute("Brightness") or 0,
				Contrast = z:GetAttribute("Contrast") or 0, Saturation = z:GetAttribute("Saturation") or 0 }
			local g = own or ZONE_GRADES[name] or { Tint = Color3.fromRGB(255, 236, 214), Brightness = 0, Contrast = 0.06, Saturation = -0.06 }
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Transparency = 1
			p.Size = z.Size + Vector3.new(0, 4, 0)
			p.CFrame = z.CFrame
			for k, v in pairs(g) do p:SetAttribute(k, v) end
			p.Parent = zones
		end
	end
	zones.Parent = ambience
	if pretagged then
		print(string.format("[LiegeAmbience] map came pre-tagged; %d interior zones", #zones:GetChildren()))
	else
		print(string.format("[LiegeAmbience] tagged %d lamps, %d lit windows, %d fires, %d interior zones", lamps, windows, fires, #zones:GetChildren()))
	end
end
tagMap()
-- map rotation: the interior zones follow the active map
workspace:GetAttributeChangedSignal("MapRoot"):Connect(function()
	liege = workspace:FindFirstChild(workspace:GetAttribute("MapRoot") or "Liege")
	tagMap()
end)

local controller = Core.start(ambience)
if not controller then return end

-- publish the lamp state so the client light budget (ApachePerf) knows whether lamps should be lit
local function publishLamps() ambience:SetAttribute("LampsOn", controller.state.lampsOn ~= false) end
publishLamps()

local alive = true
local function stop()
	if not alive then return end
	alive = false
	controller.stop()
	ambience:SetAttribute("LampsOn", true)
end
ambience.AncestryChanged:Connect(function()
	if not ambience:IsDescendantOf(workspace) then stop() end
end)
ambience.Destroying:Connect(stop)

while alive do
	local dt = task.wait(1)
	if not alive then break end
	if ambience:GetAttribute("ManageLighting") == false then
		stop()
		break
	end
	controller.step(dt)
	publishLamps()
end
