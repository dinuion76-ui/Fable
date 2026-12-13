--!strict
-- The Foundry: graybox duel map, 250 x 250, the same footprint and spawn points as Le Bief.
-- Only Red's half (-Z) is written out; every `both` piece is repeated for Blue turned 180 degrees about the centre.
-- Rebuild in Studio's command bar: require(game.ServerStorage.FoundryGenerator:Clone())()   -> ServerStorage.Maps.Foundry
-- Colours mean something: orange = waist-high (vault it), blue = ramp, light grey = wall, dark grey = tall cover.
local FLOOR, WALL, TALL, LOW, RAMP, DECK = Color3.fromHex("#83878D"), Color3.fromHex("#B9BDC4"), Color3.fromHex("#6E757F"),
	Color3.fromHex("#D08A4A"), Color3.fromHex("#5F8FB8"), Color3.fromHex("#9DA4AE")
local TEAM = { Red = Color3.fromHex("#A8554E"), Blue = Color3.fromHex("#4E69A8") }
local LOW_H = 3.2 -- vaultable (Config.Movement: 1.4 to 4.6)

return function(): Model
	local map = Instance.new("Model")
	map.Name = "Foundry"
	map:SetAttribute("DisplayName", "The Foundry")
	map:SetAttribute("Size", "250 x 250")
	map.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
	local function folder(name: string): Folder
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = map
		return f
	end
	local centre, red, blue = folder("Centre"), folder("RedSide"), folder("BlueSide")
	local limits, spawns = folder("MapLimits"), folder("TeamSpawns")

	local function part(parent: Instance, class: string, name: string, cf: CFrame, size: Vector3, color: Color3): BasePart
		local p = Instance.new(class) :: any
		p.Name = name
		p.Anchored = true
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Color = color
		p.Size = size
		p.CFrame = cf
		p.Parent = parent
		return p
	end
	local HALF_TURN = CFrame.Angles(0, math.pi, 0)
	type Tint = Color3 | "team"
	local function both(class: string, name: string, cf: CFrame, size: Vector3, color: Tint): (BasePart, BasePart)
		local r = part(red, class, name, cf, size, color == "team" and TEAM.Red or color :: Color3)
		local b = part(blue, class, name, HALF_TURN * cf, size, color == "team" and TEAM.Blue or color :: Color3)
		return r, b
	end
	-- a box given by its extents: x0..x1, y0..y1, z0..z1
	local function box(name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Tint)
		return both("Part", name, CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3.new(x1 - x0, y1 - y0, z1 - z0), color)
	end
	-- waist-high cover centred on x, z
	local function low(x: number, z: number, w: number, d: number)
		box("LowCover", x - w / 2, x + w / 2, 0, LOW_H, z - d / 2, z + d / 2, LOW)
	end
	-- a ramp filling width w, running `len` and climbing `rise` from y0; yaw = the way it climbs (0 = toward +Z, 90 = toward +X)
	local function ramp(x: number, y0: number, z: number, w: number, len: number, rise: number, yaw: number)
		both("WedgePart", "Ramp", CFrame.new(x, y0 + rise / 2, z) * CFrame.Angles(0, math.rad(yaw), 0), Vector3.new(w, rise, len), RAMP)
	end
	local function label(p: BasePart, face: Enum.NormalId, textStr: string)
		local g = Instance.new("SurfaceGui")
		g.Name = "Label"
		g.Face = face
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 20
		g.LightInfluence = 0.4
		g.MaxDistance = 220
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Text = textStr
		t.TextSize = 72
		t.TextColor3 = Color3.fromHex("#2A2D33")
		t.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
		t.Parent = g
		g.Parent = p
	end
	local function lamp(x: number, y: number, z: number)
		for _, p in ipairs({ both("Part", "Lamp", CFrame.new(x, y, z), Vector3.new(2.4, 0.4, 2.4), Color3.fromHex("#FFE2B0")) }) do
			p.Material = Enum.Material.Neon
			p.CanCollide = false
			p.CastShadow = false
			local l = Instance.new("PointLight")
			l.Color = Color3.fromHex("#FFD9A0")
			l.Range = 26
			l.Brightness = 0.4
			l.Shadows = false
			l.Parent = p
		end
	end

	------------------------------------------------------------------ ground and the outer wall (open floor: 110 each way)
	part(centre, "Part", "Ground", CFrame.new(0, -2, 0), Vector3.new(250, 4, 250), FLOOR)
	box("OuterWall", -125, 125, 0, 26, -125, -110, WALL)
	box("OuterWall", 110, 125, 0, 26, -110, 110, WALL) -- turned for the west side
	for _, l in ipairs({ { 0, 124.5, 250, 1 }, { 0, -124.5, 250, 1 }, { 124.5, 0, 1, 248 }, { -124.5, 0, 1, 248 } }) do
		local p = part(limits, "Part", "Limit", CFrame.new(l[1], 57, l[2]), Vector3.new(l[3], 126, l[4]), WALL)
		p.Transparency = 1
		p.CastShadow = false
	end

	------------------------------------------------------------------ spawn courtyard: three ways out
	for _, s in ipairs({ { -110, -76 }, { -62, -7 }, { 7, 62 }, { 76, 110 } }) do box("SpawnWall", s[1], s[2], 0, 12, -90, -88, "team") end
	box("SpawnLintel", -76, -62, 9.5, 12, -90, -88, "team")
	box("SpawnLintel", -7, 7, 9.5, 12, -90, -88, "team")
	box("SpawnLintel", 62, 76, 9.5, 12, -90, -88, "team")
	box("Baffle", -13, 13, 0, 10, -79, -76, "team") -- no straight view from the spawn to the middle

	------------------------------------------------------------------ casting hall (indoors): x 40..100, z -80..-26, roof at 16
	local hallW = box("HallWall", 40, 42, 0, 16, -80, -60, WALL) -- west side, door at z -60..-48
	box("HallWall", 40, 42, 10, 16, -60, -48, WALL)
	local hallW2 = box("HallWall", 40, 42, 0, 16, -48, -26, WALL)
	box("HallWall", 98, 100, 0, 16, -80, -26, WALL)
	box("HallWall", 42, 62, 0, 16, -80, -78, WALL) -- spawn side, door at x 62..76
	box("HallWall", 62, 76, 10, 16, -80, -78, WALL)
	box("HallWall", 76, 98, 0, 16, -80, -78, WALL)
	box("HallWall", 42, 50, 0, 16, -28, -26, WALL) -- middle side: upstairs window x 50..66, door x 84..94
	box("HallWall", 50, 66, 0, 11, -28, -26, WALL)
	box("HallWall", 50, 66, 15, 16, -28, -26, WALL)
	box("HallWall", 66, 84, 0, 16, -28, -26, WALL)
	box("HallWall", 84, 94, 10, 16, -28, -26, WALL)
	box("HallWall", 94, 98, 0, 16, -28, -26, WALL)
	for _, z in ipairs({ { -80, -66 }, { -60, -46 }, { -40, -26 } }) do box("HallRoof", 40, 100, 16, 17, z[1], z[2], DECK) end -- skylights between
	box("Gallery", 42, 82, 8, 9, -40, -28, DECK) -- the upstairs firing step
	box("GalleryRail", 42, 69, 9, 12, -40.5, -39.5, LOW)
	ramp(74, 0, -49, 8, 18, 9, 0)
	for _, p in ipairs({ { 58, -66 }, { 86, -66 }, { 58, -50 }, { 90, -50 } }) do box("Pillar", p[1] - 2, p[1] + 2, 0, 16, p[2] - 2, p[2] + 2, TALL) end
	low(72, -65, 10, 3); low(50, -71, 8, 3); low(86, -38, 3, 8); low(64, -50, 3, 6)
	lamp(58, 15.4, -53.5); lamp(86, 15.4, -53.5); lamp(60, 15.4, -71); lamp(88, 15.4, -71); lamp(60, 15.4, -34)
	label(hallW, Enum.NormalId.Left, "CASTING HALL")
	label(hallW2, Enum.NormalId.Left, "CASTING HALL")

	------------------------------------------------------------------ centre yard: x -34..40
	local shed = box("PatternShop", -46, -34, 0, 14, -74, -50, TALL)
	box("PatternShop", -46, -34, 0, 14, -40, -24, TALL)
	label(shed, Enum.NormalId.Left, "COAL YARD")
	box("CrateStack", 9, 19, 0, 8, -50, -40, TALL)
	box("CrateStack", -26, -18, 0, 8, -44, -36, TALL)
	low(-16, -62, 8, 3); low(18, -66, 3, 8); low(0, -32, 12, 2.5); low(30, -34, 8, 3)

	------------------------------------------------------------------ coal yard (open): x -110..-46
	box("Container", -97, -87, 0, 8, -81, -59, TALL)
	box("Container", -81, -59, 0, 8, -68, -60, TALL)
	box("Container", -103, -81, 0, 8, -43, -33, TALL) -- climb: step crate, container, top container
	box("Container", -103, -93, 8, 16, -43, -33, TALL)
	box("StepCrate", -81, -75, 0, 4, -41, -35, LOW)
	ramp(-61, 0, -38, 14, 10, 5, 0) -- coal heap: up one side, down the other
	ramp(-61, 0, -28, 14, 10, 5, 180)
	low(-66, -50, 12, 2.5); low(-104, -51, 8, 2.5); low(-54, -78, 3, 8)
	lamp(-92, 8.4, -70); lamp(-70, 8.4, -64)

	------------------------------------------------------------------ the middle: raised furnace floor, rail line either side
	part(centre, "Part", "FurnaceFloor", CFrame.new(0, 2.5, 0), Vector3.new(48, 5, 24), DECK)
	part(centre, "Part", "Furnace", CFrame.new(0, 14, 0), Vector3.new(10, 18, 10), TALL)
	local mouth = part(centre, "Part", "FurnaceGlow", CFrame.new(0, 8, 0), Vector3.new(10.4, 3, 4), Color3.fromHex("#FF9A3C"))
	mouth.Material = Enum.Material.Neon
	mouth.CanCollide = false
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness = Color3.fromHex("#FF9A3C"), 40, 2
	glow.Parent = mouth
	ramp(-13, 0, -18, 10, 12, 5, 0) -- one ramp facing each team...
	ramp(30, 0, 0, 10, 12, 5, -90) -- ...and one at each end
	box("LowCover", 6, 16, 5, 5 + LOW_H, -10, -8, LOW)
	box("RailWagon", 48, 76, 0, 9, -4.5, 4.5, TALL)
	box("FlatWagon", 84, 100, 0, 4, -4.5, 4.5, LOW)
	for _, z in ipairs({ -2.5, 2.5 }) do box("Rail", 36, 110, 0, 0.15, z - 0.25, z + 0.25, WALL) end
	low(-40, -13, 10, 3); low(42, -14, 3, 8); low(80, -15, 8, 3)

	------------------------------------------------------------------ spawns: the same eight spots as Le Bief
	for _, side in ipairs({ { "Red", -106, BrickColor.new("Really red"), 180 }, { "Blue", 106, BrickColor.new("Really blue"), 0 } }) do
		for i, x in ipairs({ -4, 4, -12, 12 }) do
			local s = part(spawns, "SpawnLocation", side[1] .. "_" .. i, CFrame.new(x, 0.5, side[2]) * CFrame.Angles(0, math.rad(side[4]), 0),
				Vector3.new(4, 1, 4), WALL) :: SpawnLocation
			s.TeamColor = side[3]
			s.Neutral = false
			s.AllowTeamChangeOnTouch = false
			s.Duration = 0
			s.Transparency = 1
			s.CanCollide = false
		end
	end
	return map
end
