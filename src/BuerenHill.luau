--!nocheck
--[[
	Bueren Hill: a 250 × 250 stud duel map for PlayerArena, on the hillside stairs of 1880s Liège.

	Returns a function:   build(config?, R?) -> Model, stats
	  config.seed      number   house variation (default 1881)
	  config.scripts   table    { core, server, client } sources of src/Ambience. Only the standalone preview needs
	                            them; PlayerArena has its own LiegeAmbience, so leave this out there.
	  R                table    { Instance, Vector3, CFrame, Color3, Enum, UDim2, Font, BrickColor }; defaults to the
	                            Roblox globals, so the same file runs in Studio and under Lune.

	Footprint: x and z in [-125, 125]. North = -Z (Red), east = +X. Both teams start at street level (y = 0) at the
	foot of the same hill and meet on its crest (y = 28).

	Everything is authored once, for Red's half (z < 0), and built again turned 180° about the centre for Blue, so
	both teams have the same map. What each team finds, looking uphill from its own spawn:

	  centre   the grand stair: two side flights to a landing (y = 14), then one wide flight to the crest
	  right    Les Impasses: narrow alleys, a courtyard and a fencing hall you can walk through (y = 8), then the
	           lane along the old city wall (y = 16)
	  left     Les Coteaux: four garden terraces, 4 studs a step (vault height), up to the same wall
	  below    L'Araine: a drainage tunnel at street level, from the arch between the side flights to a cistern
	           under the crest. The belfry's well drops into it, one way.

	Heights:  street 0 · terraces 4, 8, 12, 16 · alleys 0, 8, 16 · landing 14 · crest 28 · tunnel 0
	Z lines:  -125 edge · -116 spawn court · -94 mansion · -82 street · -69 foot of the stair · -46 landing · -38
	          upper flight · -15 crest · 0 centre

	Only Part / WedgePart primitives: no unions, meshes or textures.
]]

return function(config, R)
	config = config or {}
	R = R or {}
	local Instance = R.Instance or Instance
	local Vector3 = R.Vector3 or Vector3
	local CFrame = R.CFrame or CFrame
	local Color3 = R.Color3 or Color3
	local Enum = R.Enum or Enum
	local UDim2 = R.UDim2 or UDim2
	local Font = R.Font or Font
	local BrickColor = R.BrickColor or BrickColor

	local N, S, E, W = "N", "S", "E", "W"
	local OPP = { N = S, S = N, E = W, W = E }
	local PI = math.pi
	local YAW = { N = 0, S = PI, W = PI / 2, E = -PI / 2 }
	local min, max, floor, sqrt, atan2 = math.min, math.max, math.floor, math.sqrt, math.atan2
	local EDGE = 125

	local M = Enum.Material
	local SMOOTH = Enum.SurfaceType.Smooth

	local function C(r, g, b)
		return Color3.fromRGB(r, g, b)
	end

	local P = {
		cobble = C(103, 99, 93), street = C(114, 109, 101), paving = C(150, 143, 130), dirt = C(118, 101, 78),
		stepA = C(188, 181, 164), stepB = C(173, 166, 150), alleyA = C(136, 130, 120), alleyB = C(124, 118, 109),
		lime = C(201, 194, 176), stone = C(152, 147, 136), darkstone = C(104, 102, 99),
		rubble = C(141, 128, 109), rampart = C(124, 115, 100), rampart2 = C(112, 104, 92),
		brick = { C(146, 76, 58), C(126, 64, 51), C(160, 92, 68), C(114, 60, 49), C(138, 82, 66) },
		plaster = { C(214, 200, 170), C(200, 172, 124), C(170, 168, 158), C(222, 216, 198), C(160, 168, 144), C(192, 152, 134) },
		slate = { C(62, 66, 76), C(72, 74, 82), C(54, 58, 66) },
		tile = C(132, 74, 55),
		glass = C(40, 50, 62), lit = C(255, 196, 120), pane = C(196, 208, 196),
		wood = C(104, 72, 47), darkwood = C(64, 45, 32), beam = C(74, 52, 37), hay = C(196, 166, 92),
		iron = C(46, 48, 52), brass = C(184, 146, 70), bronze = C(82, 104, 88),
		water = C(56, 82, 86), coal = C(30, 30, 32), canvas = C(202, 190, 164), white = C(226, 220, 206),
		soil = C(98, 74, 52), grass = C(104, 122, 64), grass2 = C(118, 126, 66), path = C(152, 134, 104),
		leaf = { C(84, 112, 54), C(104, 120, 54), C(74, 100, 52) },
		autumn = { C(172, 126, 48), C(150, 84, 42), C(128, 122, 50), C(184, 108, 44) },
		door = { C(52, 78, 62), C(46, 58, 84), C(104, 40, 36), C(74, 52, 36), C(58, 58, 60) },
		tunnel = C(112, 66, 54), tunnel2 = C(98, 60, 50),
	}
	local TEAMS = {
		{ name = "Red", color = C(166, 34, 32), dark = C(104, 22, 22), pad = "Really red", xf = CFrame.new() },
		{ name = "Blue", color = C(38, 68, 148), dark = C(24, 42, 94), pad = "Really blue", xf = CFrame.Angles(0, PI, 0) },
	}
	local GOLD = C(232, 192, 64)

	---------------------------------------------------------------- RNG (reset per half, so both halves match)
	local baseSeed = (config.seed or 1881) % 2147483647
	if baseSeed <= 0 then baseSeed = 1881 end
	local seed = baseSeed
	local function rnd()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local function rint(a, b)
		return a + floor(rnd() * (b - a + 1))
	end
	local function pick(t)
		return t[rint(1, #t)]
	end

	---------------------------------------------------------------- primitives
	-- Authored in "half" coordinates; XF maps them to the world (identity for Red, a half turn for Blue).
	local XF = CFrame.new()
	local stats = { parts = 0, lights = 0, signs = 0 }

	local function finish(p, parent, name, color, mat, o, cf)
		p.Name = name or "Part"
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = SMOOTH
		p.BottomSurface = SMOOTH
		p.Color = color
		p.Material = mat
		p.CFrame = XF * cf
		if o then
			if o.deco then
				p.CanCollide = false
				p.CanQuery = false
				p.CastShadow = false
			end
			if o.nc then p.CanCollide = false end
			if o.nq then p.CanQuery = false end
			if o.noshadow then p.CastShadow = false end
			if o.t then p.Transparency = o.t end
			if o.refl then p.Reflectance = o.refl end
		end
		if name == "Window" and mat == M.Neon then p:AddTag("LiegeLitWindow") end
		p.Parent = parent
		stats.parts += 1
		return p
	end

	local function box(parent, x0, y0, z0, x1, y1, z1, color, mat, o, name)
		if x1 < x0 then x0, x1 = x1, x0 end
		if y1 < y0 then y0, y1 = y1, y0 end
		if z1 < z0 then z0, z1 = z1, z0 end
		local p = Instance.new("Part")
		p.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
		return finish(p, parent, name, color, mat, o, CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
	end
	-- Wedge filling the box; the slope descends towards `dir`. o.flip puts the flat face on top.
	local function wedge(parent, x0, y0, z0, x1, y1, z1, dir, color, mat, o, name)
		if x1 < x0 then x0, x1 = x1, x0 end
		if z1 < z0 then z0, z1 = z1, z0 end
		local sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
		local p = Instance.new("WedgePart")
		if dir == N or dir == S then
			p.Size = Vector3.new(sx, sy, sz)
		else
			p.Size = Vector3.new(sz, sy, sx)
		end
		local cf = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2) * CFrame.Angles(0, YAW[dir], 0)
		if o and o.flip then cf = cf * CFrame.Angles(0, 0, PI) end
		return finish(p, parent, name or "Wedge", color, mat, o, cf)
	end
	local function cylY(parent, cx, y0, y1, cz, d, color, mat, o, name)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(y1 - y0, d, d)
		return finish(p, parent, name or "Column", color, mat, o, CFrame.new(cx, (y0 + y1) / 2, cz) * CFrame.Angles(0, 0, PI / 2))
	end
	local function cylX(parent, x0, x1, cy, cz, d, color, mat, o, name)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(x1 - x0, d, d)
		return finish(p, parent, name or "Cylinder", color, mat, o, CFrame.new((x0 + x1) / 2, cy, cz))
	end
	local function cylZ(parent, cx, cy, z0, z1, d, color, mat, o, name)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(z1 - z0, d, d)
		return finish(p, parent, name or "Cylinder", color, mat, o, CFrame.new(cx, cy, (z0 + z1) / 2) * CFrame.Angles(0, PI / 2, 0))
	end
	local function ball(parent, cx, cy, cz, d, color, mat, o, name)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(d, d, d)
		return finish(p, parent, name or "Ball", color, mat, o, CFrame.new(cx, cy, cz))
	end
	-- Sloped slab standing `h` high on the line from (z0, y0) to (z1, y1): stair parapets and ledges along Z ...
	local function slopeZ(parent, x0, x1, z0, y0, z1, y1, h, color, mat, o, name)
		local dz, dy = z1 - z0, y1 - y0
		local len = sqrt(dz * dz + dy * dy)
		local t = h * dz / len
		local p = Instance.new("Part")
		p.Size = Vector3.new(x1 - x0, t, len)
		local cf = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2 + dz / len * t / 2, (z0 + z1) / 2 - dy / len * t / 2) * CFrame.Angles(-atan2(dy, dz), 0, 0)
		return finish(p, parent, name or "Parapet", color, mat, o, cf)
	end
	-- ... and along X
	local function slopeX(parent, z0, z1, x0, y0, x1, y1, h, color, mat, o, name)
		local dx, dy = x1 - x0, y1 - y0
		local len = sqrt(dx * dx + dy * dy)
		local t = h * dx / len
		local p = Instance.new("Part")
		p.Size = Vector3.new(len, t, z1 - z0)
		local cf = CFrame.new((x0 + x1) / 2 - dy / len * t / 2, (y0 + y1) / 2 + dx / len * t / 2, (z0 + z1) / 2) * CFrame.Angles(0, 0, atan2(dy, dx))
		return finish(p, parent, name or "Parapet", color, mat, o, cf)
	end

	local function model(parent, name)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = parent
		return m
	end
	local function folder(parent, name)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	local DECO = { deco = true }
	local LOW = { noshadow = true }
	local CLIP = { t = 1, nq = true, noshadow = true }

	---------------------------------------------------------------- wall decoration
	-- A box on a wall plane: `face` is the wall's outward normal, c its plane coordinate, a0..a1 the span along it,
	-- d0..d1 the depth (positive = out of the wall).
	local function fbox(parent, face, c, a0, a1, y0, y1, d0, d1, color, mat, o, name)
		if face == S then return box(parent, a0, y0, c + d0, a1, y1, c + d1, color, mat, o, name)
		elseif face == N then return box(parent, a0, y0, c - d1, a1, y1, c - d0, color, mat, o, name)
		elseif face == E then return box(parent, c + d0, y0, a0, c + d1, y1, a1, color, mat, o, name)
		else return box(parent, c - d1, y0, a0, c - d0, y1, a1, color, mat, o, name) end
	end
	-- A slanted strip on a wall plane, from (a0, y0) to (a1, y1): timber braces.
	local function strip(parent, face, c, a0, y0, a1, y1, w, d, color, mat, name)
		local da, dy = a1 - a0, y1 - y0
		local len = sqrt(da * da + dy * dy)
		local out = (face == S or face == E) and d / 2 or -d / 2
		local p = Instance.new("Part")
		local cf
		if face == N or face == S then
			p.Size = Vector3.new(len, w, d)
			cf = CFrame.new((a0 + a1) / 2, (y0 + y1) / 2, c + out) * CFrame.Angles(0, 0, atan2(dy, da))
		else
			p.Size = Vector3.new(d, w, len)
			cf = CFrame.new(c + out, (y0 + y1) / 2, (a0 + a1) / 2) * CFrame.Angles(-atan2(dy, da), 0, 0)
		end
		return finish(p, parent, name or "Brace", color, mat, DECO, cf)
	end
	local function window(m, face, c, a, y, w, h, lit)
		local col, mat = P.glass, M.Glass
		if rnd() < (lit or 0.16) then col, mat = P.lit, M.Neon end
		return fbox(m, face, c, a - w / 2, a + w / 2, y, y + h, -0.3, 0.14, col, mat, DECO, "Window")
	end
	local function door(m, face, c, a, y, color, step)
		local w, h = 3.6, 7.4
		fbox(m, face, c, a - w / 2 - 0.55, a + w / 2 + 0.55, y - 0.05, y + h + 0.7, -0.2, 0.2, P.lime, M.Limestone, DECO, "DoorFrame")
		fbox(m, face, c, a - w / 2, a + w / 2, y, y + h, -0.2, 0.34, color or pick(P.door), M.Wood, DECO, "Door")
		if step then fbox(m, face, c, a - w / 2 - 0.6, a + w / 2 + 0.6, y - 0.1, y + 0.3, 0, 1.3, P.stone, M.Limestone, DECO, "Doorstep") end
	end
	-- Rounds the top corners of an opening that runs a0..a1 along `axis` and is d0..d1 thick the other way.
	-- Two overlapping wedges a side (a slope of tan 22.5° each way) land within a hair of a true quarter circle.
	local function archTop(parent, axis, a0, a1, yTop, r, d0, d1, color, mat, plain)
		local q = r * 0.414
		local lo, hi = E, W
		if axis == "Z" then lo, hi = S, N end
		local function spandrel(p0, p1, h, dir, inset)
			if axis == "X" then
				wedge(parent, p0, yTop - h, d0 + inset, p1, yTop, d1 - inset, dir, color, mat, { flip = true, noshadow = true }, "Arch")
			else
				wedge(parent, d0 + inset, yTop - h, p0, d1 - inset, yTop, p1, dir, color, mat, { flip = true, noshadow = true }, "Arch")
			end
		end
		if plain then
			spandrel(a0, a0 + r * 0.75, r * 0.75, lo, 0)
			spandrel(a1 - r * 0.75, a1, r * 0.75, hi, 0)
			return
		end
		spandrel(a0, a0 + q, r, lo, 0)
		spandrel(a0, a0 + r, q, lo, 0.02)
		spandrel(a1 - q, a1, r, hi, 0)
		spandrel(a1 - r, a1, q, hi, 0.02)
	end

	---------------------------------------------------------------- houses
	local function newLook(style)
		local r = rnd()
		style = style or (r < 0.58 and "mosan" or r < 0.86 and "plaster" or "timber")
		local L = { style = style, roof = (rnd() < 0.2) and P.tile or pick(P.slate), door = pick(P.door) }
		if style == "mosan" then
			L.wall, L.mat = pick(P.brick), M.Brick
		else
			L.wall, L.mat = pick(P.plaster), M.Plaster
		end
		return L
	end
	-- One wall of windows from ground level g up to the eaves, in storeys of equal height. Brick houses rest their
	-- windows on limestone bands (the Mosan style of the old town), plaster houses frame them, timber houses have
	-- posts between them.
	-- o: n bays, door (bay), shop (bigger ground floor windows and a sign board), blind (no ground-floor windows), lit,
	--    bare (a back wall: no frames, no plinth), noplinth
	local function facade(m, face, c, a0, a1, g, top, L, o)
		o = o or {}
		local len, H = a1 - a0, top - g
		local n = o.n or max(1, floor(len / 6.2 + 0.5))
		local bw = len / n
		local rows = max(1, floor(H / 11.5 + 0.45))
		local step = (H - 0.8) / rows
		local ww, wh = min(3, bw - 1.6), min(max(step * 0.52, 4.4), 6.8)
		if not (o.noplinth or o.bare) then
			fbox(m, face, c, a0, a1, g, g + 1.3, 0, 0.18, P.stone, M.Limestone, DECO, "Plinth")
		end
		for row = 1, rows do
			local y, ground = g + 3.2 + (row - 1) * step, row == 1
			if ground and o.shop then
				fbox(m, face, c, a0 + 0.7, a1 - 0.7, g + 8.1, g + 9.7, 0, 0.45, L.door, M.Wood, DECO, "ShopSign")
				for i = 1, n do
					local a = a0 + (i - 0.5) * bw
					if i == (o.door or 1) then
						door(m, face, c, a, g, L.door)
					else
						window(m, face, c, a, g + 1.9, bw - 1.1, 5.8, 0.5)
					end
				end
			elseif ground and o.blind then
				if o.door then door(m, face, c, a0 + (o.door - 0.5) * bw, g, L.door) end
			else
				if L.style == "mosan" then
					fbox(m, face, c, a0, a1, y - 0.7, y, 0, 0.26, P.lime, M.Limestone, DECO, "Band")
				end
				for i = 1, n do
					local a = a0 + (i - 0.5) * bw
					if ground and o.door == i then
						door(m, face, c, a, g, L.door)
					else
						if L.style == "plaster" and not o.bare then
							fbox(m, face, c, a - ww / 2 - 0.4, a + ww / 2 + 0.4, y - 0.5, y + wh + 0.4, -0.2, 0.08, P.stone, M.Limestone, DECO, "WindowFrame")
						end
						window(m, face, c, a, y, ww, wh, o.lit)
					end
				end
			end
		end
		if L.style == "timber" and rows > 1 then
			local y1 = g + step - 0.55
			fbox(m, face, c, a0, a1, y1, y1 + 0.7, 0, 0.3, P.beam, M.Wood, DECO, "Beam")
			fbox(m, face, c, a0, a1, top - 0.75, top - 0.05, 0, 0.3, P.beam, M.Wood, DECO, "Beam")
			for i = 0, n do
				local a = min(max(a0 + i * bw, a0 + 0.3), a1 - 0.3)
				fbox(m, face, c, a - 0.3, a + 0.3, y1 + 0.7, top - 0.75, 0, 0.24, P.beam, M.Wood, DECO, "Post")
			end
			strip(m, face, c, a0 + 0.4, y1 + 0.8, a0 + bw * 0.5 - ww / 2 + 1.2, y1 + 3.4, 0.45, 0.22, P.beam, M.Wood)
			strip(m, face, c, a1 - 0.4, y1 + 0.8, a1 - bw * 0.5 + ww / 2 - 1.2, y1 + 3.4, 0.45, 0.22, P.beam, M.Wood)
		end
	end
	local function gableRoof(parent, x0, z0, x1, z1, y, h, axis, color, ov)
		ov = ov or 0.7
		if axis == "X" then
			local zc = (z0 + z1) / 2
			wedge(parent, x0, y, max(z0 - ov, -EDGE), x1, y + h, zc, N, color, M.Slate, nil, "Roof")
			wedge(parent, x0, y, zc, x1, y + h, min(z1 + ov, EDGE), S, color, M.Slate, nil, "Roof")
		else
			local xc = (x0 + x1) / 2
			wedge(parent, max(x0 - ov, -EDGE), y, z0, xc, y + h, z1, W, color, M.Slate, nil, "Roof")
			wedge(parent, xc, y, z0, min(x1 + ov, EDGE), y + h, z1, E, color, M.Slate, nil, "Roof")
		end
	end
	local function helm(parent, x0, z0, x1, z1, y, h, color)
		local xc, zc = (x0 + x1) / 2, (z0 + z1) / 2
		wedge(parent, x0, y, z0, x1, y + h, zc, N, color, M.Slate, nil, "Roof")
		wedge(parent, x0, y, zc, x1, y + h, z1, S, color, M.Slate, nil, "Roof")
		wedge(parent, x0, y, z0, xc, y + h, z1, W, color, M.Slate, nil, "Roof")
		wedge(parent, xc, y, z0, x1, y + h, z1, E, color, M.Slate, nil, "Roof")
	end
	local function chimney(parent, x, z, y0, y1)
		box(parent, x - 1.2, y0, z - 0.9, x + 1.2, y1 + 0.6, z + 0.9, P.brick[4], M.Brick, DECO, "Chimney")
	end
	-- Attic window standing on the slope behind the wall plane.
	local function dormer(parent, face, c, a, y, L)
		fbox(parent, face, c, a - 1.6, a + 1.6, y, y + 3.6, -4.6, -0.7, L.wall, L.mat, DECO, "Dormer")
		window(parent, face, c - ((face == S or face == E) and 0.7 or -0.7), a, y + 0.7, 2.1, 2.5, 0.25)
		fbox(parent, face, c, a - 2, a + 2, y + 3.6, y + 4.1, -5.4, -0.2, L.roof, M.Slate, DECO, "DormerRoof")
	end
	-- A stepped brick gable standing in front of a roof whose ridge runs into the wall.
	local function stepGable(parent, face, c, a0, a1, y, h, L)
		local n, len = 4, a1 - a0
		for i = 0, n - 1 do
			local cut = len * i / (2 * n)
			fbox(parent, face, c, a0 + cut, a1 - cut, y + h * i / n, y + h * (i + 1) / n + 0.5, -1, 0.05, L.wall, L.mat, nil, "Gable")
			fbox(parent, face, c, a0 + cut - 0.15, a1 - cut + 0.15, y + h * (i + 1) / n + 0.5, y + h * (i + 1) / n + 0.85, -1.15, 0.2, P.lime, M.Limestone, DECO, "GableCoping")
		end
	end
	-- A terraced house: one solid mass, a gable roof, and the walls you can see.
	-- o: axis (of the ridge), look / style, rh, ov, chimney = false, walls = { { face, ground level, facade options }, ... }
	local function house(m, x0, z0, x1, z1, y0, top, o)
		local L = o.look or newLook(o.style)
		box(m, x0, y0, z0, x1, top, z1, L.wall, L.mat, nil, "House")
		local span = (o.axis == "X") and (z1 - z0) or (x1 - x0)
		local rh = o.rh or min(span * 0.48, 8.5)
		gableRoof(m, x0, z0, x1, z1, top, rh, o.axis, L.roof, o.ov)
		if o.chimney ~= false then
			if o.axis == "X" then chimney(m, x0 + 2.2, (z0 + z1) / 2 + 1, top + rh - 4, top + rh + 2.6)
			else chimney(m, (x0 + x1) / 2 + 1, z0 + 2.2, top + rh - 4, top + rh + 2.6) end
		end
		for _, w in ipairs(o.walls or {}) do
			local face = w[1]
			local c = (face == N and z0) or (face == S and z1) or (face == W and x0) or x1
			if face == N or face == S then
				facade(m, face, c, x0, x1, w[2], top, L, w[3])
			else
				facade(m, face, c, z0, z1, w[2], top, L, w[3])
			end
		end
		return L, rh
	end

	---------------------------------------------------------------- ground and stairs
	-- Visible steps (no collision) over one invisible ramp you actually walk on, from half a step before the first riser
	-- to the top edge. The shots hit the steps, the feet the ramp.
	local function stairs(parent, x0, z0, x1, z1, yLow, yHigh, up, yBase, colA, colB, mat)
		local n = max(1, floor(yHigh - yLow + 0.5))
		local rise = (yHigh - yLow) / n
		local alongX = (up == E or up == W)
		local r = (alongX and (x1 - x0) or (z1 - z0)) / n
		for i = 0, n - 1 do
			local top = yLow + (i + 1) * rise
			local a0, a1 = i * r, (i + 1) * r
			local bx0, bx1, bz0, bz1 = x0, x1, z0, z1
			if up == E then bx0, bx1 = x0 + a0, x0 + a1
			elseif up == W then bx0, bx1 = x1 - a1, x1 - a0
			elseif up == S then bz0, bz1 = z0 + a0, z0 + a1
			else bz0, bz1 = z1 - a1, z1 - a0 end
			box(parent, bx0, yBase, bz0, bx1, top, bz1, i % 2 == 0 and colA or colB, mat, { nc = true, noshadow = true }, "Step")
		end
		local h = r / 2
		wedge(parent, up == E and x0 - h or x0, yLow, up == S and z0 - h or z0, up == W and x1 + h or x1, yHigh, up == N and z1 + h or z1,
			OPP[up], colA, mat, CLIP, "StairRamp")
	end
	-- Garden wall: the stone face of a terrace, with a coping flush with the soil behind it.
	local function retaining(parent, x0, x1, z, yLow, yHigh)
		box(parent, x0, yLow - 1, z - 0.6, x1, yHigh, z + 0.1, P.rubble, M.Cobblestone, nil, "RetainingWall")
		box(parent, x0, yHigh, z - 0.8, x1, yHigh + 0.25, z + 0.9, P.stone, M.Limestone, LOW, "Coping")
	end

	---------------------------------------------------------------- props
	local FACE = { N = Enum.NormalId.Front, S = Enum.NormalId.Back, E = Enum.NormalId.Right, W = Enum.NormalId.Left }
	local function sign(parent, face, c, a, y, w, h, text, bg, fg)
		local p = fbox(parent, face, c, a - w / 2, a + w / 2, y - h / 2, y + h / 2, 0, 0.35, bg or P.darkwood, M.Wood, DECO, "Sign")
		local g = Instance.new("SurfaceGui")
		g.Name = "Text"
		g.Face = FACE[face]
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 24
		g.LightInfluence = 1
		g.Parent = p
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, 0, 1, 0)
		t.BackgroundTransparency = 1
		t.Text = text
		t.TextScaled = true
		t.FontFace = Font.fromEnum(Enum.Font.Antique)
		t.TextColor3 = fg or C(236, 218, 172)
		t.Parent = g
		stats.signs += 1
		return p
	end
	local function glow(part, range, brightness, color)
		local pl = Instance.new("PointLight")
		pl.Range = range
		pl.Brightness = brightness
		pl.Color = color or C(255, 190, 120)
		pl.Shadows = false
		pl.Parent = part
		stats.lights += 1
		return pl
	end
	local function lantern(parent, x, y, z, s, range, brightness, always, bare)
		local l = box(parent, x - s, y, z - s, x + s, y + 1.5, z + s, P.lit, M.Neon, DECO, "Lantern")
		if not bare then box(parent, x - s - 0.15, y + 1.5, z - s - 0.15, x + s + 0.15, y + 1.8, z + s + 0.15, P.iron, M.Metal, DECO, "LanternCap") end
		if not always then l:AddTag("LiegeLamp") end -- street lamps follow the ambience; indoor ones never go out
		glow(l, range, brightness)
	end
	local function lamp(parent, x, z, y0)
		cylY(parent, x, y0, y0 + 12.9, z, 0.6, P.iron, M.Metal, LOW, "LampPost") -- up through the lantern: too tall to jump on
		lantern(parent, x, y0 + 11.15, z, 0.55, 27, 0.95)
	end
	local function wallLamp(parent, face, c, a, y, always)
		fbox(parent, face, c, a - 0.16, a + 0.16, y + 1.5, y + 1.85, 0, 1.9, P.iron, M.Metal, DECO, "Bracket")
		local d = (face == S or face == E) and 1.3 or -1.3
		if face == N or face == S then lantern(parent, a, y, c + d, 0.45, 24, 0.9, always, true)
		else lantern(parent, c + d, y, a, 0.45, 24, 0.9, always, true) end
	end
	local function smoke(parent, x, y, z, size, opacity, rise)
		local e = box(parent, x - 0.5, y - 0.5, z - 0.5, x + 0.5, y + 0.5, z + 0.5, P.coal, M.SmoothPlastic, { deco = true, t = 1 }, "SmokeEmitter")
		local s = Instance.new("Smoke")
		s.Size = size
		s.Opacity = opacity
		s.RiseVelocity = rise
		s.Color = C(110, 106, 100)
		s.Parent = e
	end
	local function tree(parent, x, z, y0, s, leaves)
		local col = leaves or P.leaf
		cylY(parent, x, y0, y0 + 8 * s, z, 1.5 * s, P.darkwood, M.Wood, LOW, "Trunk")
		cylY(parent, x, y0, y0 + 26, z, 1.2 * s, P.darkwood, M.Wood, CLIP, "TrunkGuard") -- or people stand on the trunk, hidden in the crown
		ball(parent, x, y0 + 11.5 * s, z, 10 * s, pick(col), M.LeafyGrass, { nc = true, nq = true }, "Foliage")
		ball(parent, x + 3 * s, y0 + 10 * s, z + 2 * s, 6.5 * s, pick(col), M.LeafyGrass, DECO, "Foliage")
		ball(parent, x - 2.4 * s, y0 + 14.5 * s, z - 1.6 * s, 7 * s, pick(col), M.LeafyGrass, DECO, "Foliage")
	end
	local function bush(parent, x, z, y0, d, col)
		ball(parent, x, y0 + d * 0.3, z, d, col or pick(P.leaf), M.LeafyGrass, DECO, "Bush")
	end
	local function hedge(parent, x0, z0, x1, z1, y0, h)
		box(parent, x0, y0, z0, x1, y0 + h, z1, P.leaf[3], M.LeafyGrass, LOW, "Hedge")
	end
	-- A trellised row of vines along X: tall enough to hide a player, solid to walk into and to shoot.
	local function vines(parent, x0, x1, z, y0, h)
		box(parent, x0, y0 + 0.5, z - 0.55, x1, y0 + h, z + 0.55, pick(P.leaf), M.LeafyGrass, LOW, "Vines")
		local a = x0 + (x1 - x0) * 0.4 * rnd()
		box(parent, a, y0 + h - 1.7, z - 0.8, a + (x1 - x0) * 0.55, y0 + h - 0.2, z + 0.8, pick(P.autumn), M.LeafyGrass, DECO, "VineLeaves")
		local n = max(2, floor((x1 - x0) / 8 + 0.5))
		for i = 0, n do
			local x = x0 + (x1 - x0) * i / n
			box(parent, x - 0.2, y0, z - 0.25, x + 0.2, y0 + h + 0.8, z + 0.25, P.darkwood, M.Wood, DECO, "Stake")
		end
	end
	local function crate(parent, x, z, y0, s)
		s = s or 3
		box(parent, x - s / 2, y0, z - s / 2, x + s / 2, y0 + s, z + s / 2, P.wood, M.WoodPlanks, LOW, "Crate")
	end
	local function barrel(parent, x, z, y0)
		cylY(parent, x, y0, y0 + 3.4, z, 2.6, P.darkwood, M.WoodPlanks, LOW, "Barrel")
	end
	-- Wicker basket of earth, the garrison's quick cover.
	local function gabion(parent, x, z, y0)
		cylY(parent, x, y0, y0 + 3.3, z, 3, P.path, M.WoodPlanks, LOW, "Gabion")
		cylY(parent, x, y0 + 3.3, y0 + 3.45, z, 2.6, P.soil, M.Ground, DECO, "GabionEarth")
	end
	local function cart(parent, x, z, y0, axis, load)
		local function b(u0, y1, v0, u1, y2, v1, col, mat, o, name)
			if axis == "X" then return box(parent, x + u0, y0 + y1, z + v0, x + u1, y0 + y2, z + v1, col, mat, o, name) end
			return box(parent, x + v0, y0 + y1, z + u0, x + v1, y0 + y2, z + u1, col, mat, o, name)
		end
		b(-4.2, 0, -2, 4.2, 2.2, 2, P.darkwood, M.Wood, LOW, "CartChassis")
		b(-4.5, 2.2, -2.4, 4.5, 3.4, 2.4, P.wood, M.WoodPlanks, nil, "CartBed")
		if load then b(-3.9, 3.4, -2, 3.9, 6.6, 2, load, M.Grass, LOW, "CartLoad") end
		b(4.5, 2.4, -0.2, 8.4, 2.8, 0.2, P.darkwood, M.Wood, DECO, "Shaft")
		for _, s in ipairs({ -1, 1 }) do
			local a, c = s * 2.5, s * 3.1
			if axis == "X" then cylZ(parent, x, y0 + 2.2, z + min(a, c), z + max(a, c), 4.4, P.darkwood, M.Wood, DECO, "Wheel")
			else cylX(parent, x + min(a, c), x + max(a, c), y0 + 2.2, z, 4.4, P.darkwood, M.Wood, DECO, "Wheel") end
		end
	end
	-- The citadel omnibus, in the team's colour, with a knifeboard bench on top. Long axis X. The roof is out of jumping
	-- reach on purpose: from there you could get onto the sheds.
	local function omnibus(parent, x0, z0, x1, z1, y0, team)
		box(parent, x0 + 0.5, y0 + 0.4, z0 + 0.5, x1 - 0.5, y0 + 2.2, z1 - 0.5, P.darkwood, M.Wood, LOW, "Chassis")
		box(parent, x0, y0 + 2.2, z0, x1, y0 + 9.8, z1, team.color, M.Wood, nil, "Body")
		box(parent, x0 + 0.8, y0 + 5, z0 - 0.15, x1 - 0.8, y0 + 8.4, z1 + 0.15, P.glass, M.Glass, DECO, "Glazing")
		box(parent, x0 - 0.12, y0 + 3.7, z0 - 0.12, x1 + 0.12, y0 + 4.1, z1 + 0.12, GOLD, M.Metal, DECO, "Trim")
		box(parent, x0 - 0.4, y0 + 9.8, z0 - 0.4, x1 + 0.4, y0 + 10.4, z1 + 0.4, team.dark, M.Wood, nil, "Roof")
		box(parent, x0 + 1.2, y0 + 10.4, (z0 + z1) / 2 - 0.9, x1 - 1.2, y0 + 12, (z0 + z1) / 2 + 0.9, P.wood, M.WoodPlanks, DECO, "RoofBench")
		for _, x in ipairs({ x0 + 2.2, x1 - 2.2 }) do
			cylZ(parent, x, y0 + 1.8, z0 - 0.3, z1 + 0.3, 3.6, P.darkwood, M.Wood, DECO, "Wheel")
		end
		sign(parent, S, z1, (x0 + x1) / 2, y0 + 3, min(9, x1 - x0 - 1), 1, "PLACE – CITADELLE", team.dark, GOLD)
		-- nobody lands on its roof from the pump and goes on to the sheds (bodies stop here, bullets don't)
		box(parent, x0 - 0.45, y0 + 10.4, z0 - 0.45, x1 + 0.45, y0 + 26, z1 + 0.45, P.iron, M.SmoothPlastic, CLIP, "RoofGuard")
	end
	local function bench(parent, x, z, y0, axis)
		if axis == "X" then
			box(parent, x - 3, y0 + 1.3, z - 0.8, x + 3, y0 + 1.7, z + 0.8, P.wood, M.WoodPlanks, DECO, "Bench")
			box(parent, x - 2.6, y0, z - 0.5, x + 2.6, y0 + 1.3, z + 0.5, P.iron, M.Metal, DECO, "BenchLegs")
		else
			box(parent, x - 0.8, y0 + 1.3, z - 3, x + 0.8, y0 + 1.7, z + 3, P.wood, M.WoodPlanks, DECO, "Bench")
			box(parent, x - 0.5, y0, z - 2.6, x + 0.5, y0 + 1.3, z + 2.6, P.iron, M.Metal, DECO, "BenchLegs")
		end
	end
	local function heap(parent, x0, z0, x1, z1, y0, h, color, mat)
		local xc = (x0 + x1) / 2
		wedge(parent, x0, y0, z0, xc, y0 + h, z1, W, color, mat, LOW, "Heap")
		wedge(parent, xc, y0, z0, x1, y0 + h, z1, E, color, mat, LOW, "Heap")
	end
	-- Garrison gun on its carriage, muzzle towards `dir` (N or S).
	local function cannon(parent, x, z, y0, dir)
		local s = (dir == N) and -1 or 1
		box(parent, x - 1.1, y0 + 0.4, z - 2, x + 1.1, y0 + 2, z + 2, P.darkwood, M.Wood, LOW, "Carriage")
		cylZ(parent, x, y0 + 2.6, min(z - s * 2, z + s * 4), max(z - s * 2, z + s * 4), 1.5, P.iron, M.Metal, LOW, "Barrel")
		cylZ(parent, x, y0 + 2.6, min(z + s * 3.6, z + s * 4.3), max(z + s * 3.6, z + s * 4.3), 1.9, P.iron, M.Metal, DECO, "Muzzle")
		cylX(parent, x - 1.7, x - 1.1, y0 + 1.4, z + s * 0.8, 2.8, P.darkwood, M.Wood, DECO, "Wheel")
		cylX(parent, x + 1.1, x + 1.7, y0 + 1.4, z + s * 0.8, 2.8, P.darkwood, M.Wood, DECO, "Wheel")
	end
	-- Team banner on a wall plane, with the city's emblem: a perron, gold, on its steps and under its cross.
	local function banner(parent, team, face, c, a, y0, h)
		h = h or 9
		fbox(parent, face, c, a - 1.8, a + 1.8, y0, y0 + h, 0.3, 0.5, team.color, M.Fabric, DECO, "TeamBanner")
		fbox(parent, face, c, a - 1, a + 1, y0 + h * 0.2, y0 + h * 0.2 + 0.5, 0.5, 0.62, GOLD, M.Fabric, DECO, "BannerEmblem")
		fbox(parent, face, c, a - 0.22, a + 0.22, y0 + h * 0.2, y0 + h * 0.86, 0.5, 0.62, GOLD, M.Fabric, DECO, "BannerEmblem")
		fbox(parent, face, c, a - 0.65, a + 0.65, y0 + h * 0.73, y0 + h * 0.73 + 0.4, 0.5, 0.62, GOLD, M.Fabric, DECO, "BannerEmblem")
	end
	-- The Perron, the city's monument: a fountain house carrying a column, a gilt pine cone and a cross. It stands
	-- exactly on the line between the two arches of the square, so nobody can look (or aim) from one street into the other.
	local function perron(parent, x, z)
		local LIME = M.Limestone
		box(parent, x - 3.8, 0, z - 3.8, x + 3.8, 0.6, z + 3.8, P.stone, LIME, LOW, "PerronStep")
		box(parent, x - 3, 0.6, z - 3, x + 3, 7.6, z + 3, P.lime, LIME, nil, "Perron")
		box(parent, x - 3.4, 7.6, z - 3.4, x + 3.4, 8.3, z + 3.4, P.stone, LIME, nil, "PerronCornice")
		box(parent, x - 2, 8.3, z - 2, x + 2, 9.3, z + 2, P.lime, LIME, LOW, "PerronStep")
		box(parent, x - 1, 9.3, z - 1, x + 1, 10.6, z + 1, P.stone, LIME, LOW, "PerronStep")
		cylY(parent, x, 10.6, 18.2, z, 1.1, P.lime, LIME, { nc = true }, "PerronColumn")
		box(parent, x - 0.9, 18.2, z - 0.9, x + 0.9, 18.9, z + 0.9, P.stone, LIME, DECO, "PerronCapital")
		ball(parent, x, 19.7, z, 1.8, GOLD, M.Metal, DECO, "PineCone")
		box(parent, x - 0.12, 20.4, z - 0.12, x + 0.12, 22.6, z + 0.12, GOLD, M.Metal, DECO, "PerronCross")
		box(parent, x - 0.7, 21.6, z - 0.12, x + 0.7, 21.85, z + 0.12, GOLD, M.Metal, DECO, "PerronCross")
		for _, f in ipairs({ { N, z - 3, x }, { S, z + 3, x }, { W, x - 3, z }, { E, x + 3, z } }) do
			fbox(parent, f[1], f[2], f[3] - 1.5, f[3] + 1.5, 2, 5.4, -0.2, 0.06, P.darkstone, M.Slate, DECO, "Niche")
			fbox(parent, f[1], f[2], f[3] - 1.8, f[3] + 1.8, 0.6, 2, 0, 0.9, P.stone, LIME, DECO, "FountainBasin")
			fbox(parent, f[1], f[2], f[3] - 1.5, f[3] + 1.5, 1.9, 2.06, 0, 0.7, P.water, M.SmoothPlastic, DECO, "FountainWater")
		end
	end
	-- Playbills and notices, pasted up in pairs where a wall would be blank.
	local function posters(parent, face, c, a, y)
		for i, q in ipairs({ { -1.1, 1.9, 2.8, C(208, 188, 140) }, { 1.2, 1.7, 2.3, C(150, 66, 50) } }) do
			fbox(parent, face, c, a + q[1] - q[2] / 2, a + q[1] + q[2] / 2, y + i * 0.3, y + i * 0.3 + q[3], 0, 0.06, q[4], M.SmoothPlastic, DECO, "Poster")
		end
	end
	-- Washing hung across an alley, along X.
	local function laundry(parent, x0, x1, z, y)
		box(parent, x0, y, z - 0.06, x1, y + 0.12, z + 0.06, P.canvas, M.Fabric, DECO, "Line")
		local x = x0 + 1.4
		while x + 2 < x1 - 0.8 do
			local w = 1.6 + rnd() * 1.2
			local h = 2 + rnd() * 1.6
			box(parent, x, y - h, z - 0.08, x + w, y, z + 0.08, pick({ P.white, P.canvas, C(150, 160, 178), C(176, 110, 96) }), M.Fabric, DECO, "Washing")
			x += w + 1.2 + rnd() * 1.4
		end
	end

	---------------------------------------------------------------- root
	local root = Instance.new("Model")
	root.Name = "BuerenHill"
	root:SetAttribute("DisplayName", "Bueren Hill")
	root:SetAttribute("Size", "250 x 250")
	root:SetAttribute("Seed", baseSeed)
	local zones = {} -- { name, x0, y0, z0, x1, y1, z1, tint, brightness, contrast, saturation }
	local GRADE = {
		tunnel = { C(214, 228, 236), -0.03, 0.12, -0.2 },
		hall = { C(255, 230, 204), 0.01, 0.07, -0.05 },
	}

	---------------------------------------------------------------- one side of the hill (authored as Red, north)
	local SPAWNS = { { -4, -106 }, { -12, -106 }, { 4, -106 }, { -20, -106 } }

	local function half(team)
		local H = folder(root, team.name .. "Side")
		local COBBLE, LIME, BRICK, WOOD = M.Cobblestone, M.Limestone, M.Brick, M.WoodPlanks

		------------------------------------------------ ground
		local g = model(H, "Ground")
		box(g, -30, -2, -116, 30, 0, -94, P.cobble, COBBLE, nil, "SpawnCourt")
		box(g, -46, -2, -116, -30, 0, -94, P.dirt, M.Ground, nil, "StableFloor")
		box(g, 30, -2, -116, 46, 0, -94, P.dirt, M.Ground, nil, "CoachHouseFloor")
		box(g, -125, -2, -125, -46, 0, -82, P.dirt, M.Ground, nil, "BreweryYard")
		box(g, 46, -2, -125, 125, 0, -82, P.path, M.Ground, nil, "MarketGarden")
		box(g, -46, -2, -94, 46, 0, -82, P.paving, M.Marble, nil, "HallFloor")
		box(g, -125, -2, -82, -34, 0, -69, P.street, COBBLE, nil, "Street")
		box(g, -34, -2, -82, 34, 0, -69, P.paving, M.Pavement, nil, "Square")
		box(g, 34, -2, -82, 125, 0, -63, P.street, COBBLE, nil, "Street")
		box(g, -125, -2, -69, -34, 0, -46, P.cobble, COBBLE, nil, "AlleyFloor")
		box(g, -8, -2, -69, 8, 0, -38, P.darkstone, COBBLE, nil, "TunnelFloor")
		box(g, 8, -2, -46, 20, 0, -38, P.darkstone, COBBLE, nil, "TunnelFloor")
		box(g, 4, -2, -38, 20, 0, -15, P.darkstone, COBBLE, nil, "TunnelFloor")
		box(g, -23.5, -2, -15, 23.5, 0, 0, P.darkstone, COBBLE, nil, "CisternFloor")
		-- right flank: the alleys' three levels
		box(g, -44, -2, -46, -34, 8, -29, P.cobble, COBBLE, nil, "AlleyLevel")
		box(g, -100, -2, -50, -44, 8, -26, P.cobble, COBBLE, nil, "CourtLevel")
		box(g, -112, -2, -50, -100, 8, -32, P.cobble, COBBLE, nil, "AlleyLevel")
		box(g, -100, -2, -15, -46, 16, 0, P.street, COBBLE, nil, "WallLane")
		box(g, -46, -2, -15, -34, 16, -6, P.street, COBBLE, nil, "WallLane")
		box(g, -112, -2, -18, -100, 16, 0, P.street, COBBLE, nil, "WallLane")
		-- left flank: four garden terraces, each a vault above the last
		box(g, 34, -2, -63, 112, 4, -48, P.grass2, M.Grass, nil, "Terrace1")
		box(g, 34, -2, -48, 112, 8, -33, P.grass, M.Grass, nil, "Terrace2")
		box(g, 34, -2, -33, 112, 12, -18, P.grass2, M.Grass, nil, "Terrace3")
		box(g, 46, -2, -18, 112, 16, 0, P.grass, M.Grass, nil, "Terrace4")
		box(g, 34, -2, -18, 46, 16, -6, P.grass, M.Grass, nil, "Terrace4")
		for i, z in ipairs({ -63, -48, -33, -18 }) do
			retaining(g, 34, 112, z, (i - 1) * 4, i * 4)
		end

		------------------------------------------------ the spawn court and its two sheds
		local sc = model(H, "SpawnCourt")
		-- back row: the north edge of the map
		for i = 0, 3 do
			local x0 = -46 + i * 23
			house(sc, x0, -125, x0 + 23, -116, 0, 26 + (i * 2) % 3, { axis = "X", rh = 6,
				walls = { { S, 0, (i == 1 or i == 2) and { n = 4, door = 1 + i } or { n = 3, blind = true, bare = true } } } })
		end
		for _, a in ipairs({ -23, 0 }) do banner(sc, team, S, -116, a, 11, 12) end
		for _, s in ipairs({ -1, 1 }) do
			-- stable (right hand) and coach house (left hand): in by one end of the wall, out by the other, so no line
			-- from the street reaches a spawn pad
			local sh = model(sc, s < 0 and "Stable" or "CoachHouse")
			local wallC, wallM = (s < 0) and P.brick[2] or P.plaster[2], (s < 0) and BRICK or M.Plaster
			local function wall(x, z0, z1, y0, y1) box(sh, s * x, y0, z0, s * (x + 1), y1, z1, wallC, wallM, nil, "Wall") end
			wall(30, -116, -115, 0, 12.5)
			wall(30, -107, -94, 0, 12.5)
			wall(30, -115, -107, 9, 12.5)
			wall(45, -116, -103, 0, 12.5)
			wall(45, -95, -94, 0, 12.5)
			wall(45, -103, -95, 9, 12.5)
			gableRoof(sh, min(s * 30, s * 46), -116, max(s * 30, s * 46), -94, 12.5, 5.5, "Z", P.slate[s < 0 and 2 or 3], 0.6)
			archTop(sh, "Z", -115, -107, 9, 2.4, min(s * 30, s * 31), max(s * 30, s * 31), wallC, wallM, true)
			archTop(sh, "Z", -103, -95, 9, 2.4, min(s * 45, s * 46), max(s * 45, s * 46), wallC, wallM, true)
			lantern(sh, s * 38, 10.6, -105, 0.5, 26, 0.8, true)
			box(sh, s * 38 - 0.08, 12.1, -105.08, s * 38 + 0.08, 12.5, -104.92, P.iron, M.Metal, DECO, "LampChain")
			if s < 0 then
				-- stalls and hay
				for _, z in ipairs({ -101, -96.6 }) do box(sh, -36.5, 0, z, -31, 4.2, z + 0.5, P.wood, WOOD, LOW, "Stall") end
				box(sh, -44.6, 0, -115.6, -40.6, 3.2, -110.6, P.hay, M.Grass, LOW, "HayBales")
				box(sh, -44.6, 3.2, -115.6, -42.4, 5.6, -112.6, P.hay, M.Grass, LOW, "HayBales")
			else
				for _, q in ipairs({ { 42.8, -114 }, { 42.8, -110.8 }, { 33, -96.6 } }) do barrel(sh, q[1], q[2], 0) end
				crate(sh, 36.2, -96.2, 0, 3.4)
			end
		end
		-- the omnibus stands between the pads and the hall door, so the hall can't be used to shoot at the pads;
		-- nothing you can stand on is within a dash-jump of it or of the sheds (tools/check_map.py checks both)
		omnibus(sc, 7.2, -102.8, 20.7, -98.3, 0, team)
		tree(sc, -24.6, -99.6, 0, 0.9)
		box(sc, -26.7, 0, -101.7, -22.5, 0.7, -97.5, P.stone, LIME, LOW, "TreeKerb")
		box(sc, -12.7, 0, -98.7, -11.3, 4.4, -97.3, P.iron, M.Metal, LOW, "Pump")
		box(sc, -12.3, 3.2, -97.3, -11.7, 3.6, -95.9, P.iron, M.Metal, DECO, "PumpSpout")
		box(sc, -13.6, 0, -97.2, -10.4, 1.2, -94.8, P.stone, LIME, LOW, "PumpTrough")
		crate(sc, -20.6, -95.8, 0, 3)
		barrel(sc, -17.6, -95.6, 0)
		bench(sc, -8, -114.4, 0, "X")
		lamp(sc, -27.5, -113.8, 0)
		lamp(sc, 1.6, -95.2, 0)

		------------------------------------------------ the mansion: its hall bends between the court and the square
		local mn = model(H, "Mansion")
		local mw = P.brick[1]
		box(mn, -30, 0, -94, 4, 10.5, -82, mw, BRICK, nil, "Wall")
		box(mn, 28, 0, -94, 30, 10.5, -82, mw, BRICK, nil, "Wall")
		box(mn, 4, 0, -94, 20, 10.5, -93, mw, BRICK, nil, "Wall")
		box(mn, 20, 9, -94, 28, 10.5, -93, mw, BRICK, nil, "Wall")
		box(mn, 4, 0, -83, 8, 10.5, -82, mw, BRICK, nil, "Wall")
		box(mn, 16, 0, -83, 28, 10.5, -82, mw, BRICK, nil, "Wall")
		box(mn, 8, 9, -83, 16, 10.5, -82, mw, BRICK, nil, "Wall")
		box(mn, -30, 10.5, -94, 30, 31, -82, mw, BRICK, nil, "Wall")
		archTop(mn, "X", 20, 28, 9, 2.4, -94, -93, mw, BRICK, true)
		archTop(mn, "X", 8, 16, 9, 2.4, -83, -82, mw, BRICK, true)
		gableRoof(mn, -30, -94, 30, -82, 31, 8.5, "X", P.slate[1])
		for _, x in ipairs({ -23, -8, 8, 23 }) do chimney(mn, x, -88, 36, 43) end
		local ML = { style = "mosan", wall = mw, mat = BRICK, roof = P.slate[1], door = P.door[1] }
		facade(mn, S, -82, -22, 22, 10.5, 31, ML, { n = 8, noplinth = true, lit = 0.35 })
		facade(mn, N, -94, -30, 30, 10.5, 31, ML, { n = 9, noplinth = true, lit = 0.3 })
		for _, w in ipairs({ { S, -82, -22, 22 }, { N, -94, -30, 30 } }) do
			fbox(mn, w[1], w[2], w[3], w[4], 10.2, 11, -0.1, 0.5, P.lime, LIME, DECO, "Cornice")
			fbox(mn, w[1], w[2], w[3], w[4], 30.2, 31.2, -0.1, 0.8, P.lime, LIME, DECO, "Cornice")
		end
		for _, a in ipairs({ -18, -11, -4, 3.6, 19.2 }) do window(mn, S, -82, a, 3, 3.2, 5.2, 0.5) end
		for _, a in ipairs({ -25, -17, -9, -1, 7, 15 }) do window(mn, N, -94, a, 3, 3.2, 5.2, 0.4) end
		-- pediment with the city's arms over the square
		wedge(mn, -9, 31.2, -82.4, 0, 36.4, -81.3, W, P.lime, LIME, DECO, "Pediment")
		wedge(mn, 0, 31.2, -82.4, 9, 36.4, -81.3, E, P.lime, LIME, DECO, "Pediment")
		cylZ(mn, 0, 33.2, -81.4, -81, 2.8, team.color, M.SmoothPlastic, DECO, "Arms")
		box(mn, -0.18, 32.2, -81.1, 0.18, 34.3, -80.9, GOLD, M.Metal, DECO, "Arms")
		for _, a in ipairs({ -11, 11 }) do banner(mn, team, S, -82, a, 13.4, 14) end
		banner(mn, team, N, -94, 24, 13.4, 14)
		-- the hall: painted plaster over a wainscot, black and white floor, a column between its two doors, a chandelier
		for _, w in ipairs({ { S, -93, 4, 20 }, { N, -83, 16, 28 }, { E, 4, -93, -83 }, { W, 28, -93, -83 } }) do
			fbox(mn, w[1], w[2], w[3], w[4], 3.2, 10.5, 0, 0.08, P.plaster[1], M.Plaster, DECO, "HallPlaster")
			fbox(mn, w[1], w[2], w[3], w[4], 0, 3.2, 0, 0.2, P.darkwood, WOOD, DECO, "Wainscot")
		end
		for _, w in ipairs({ { S, -93, 10, 14 }, { N, -83, 20.4, 24.4 } }) do
			fbox(mn, w[1], w[2], w[3], w[4], 4.4, 9.2, 0, 0.3, GOLD, M.Metal, DECO, "Portrait")
			fbox(mn, w[1], w[2], w[3] + 0.4, w[4] - 0.4, 4.8, 8.8, 0, 0.36, C(44, 36, 32), M.SmoothPlastic, DECO, "Portrait")
			fbox(mn, w[1], w[2], w[3] + 0.9, w[4] - 0.9, 4.84, 6.3, 0, 0.4, team.dark, M.SmoothPlastic, DECO, "Portrait")
			fbox(mn, w[1], w[2], w[3] + 1.55, w[4] - 1.55, 6.1, 6.55, 0, 0.43, P.white, M.SmoothPlastic, DECO, "Portrait")
			local front = w[2] + (w[1] == S and 0.41 or -0.41)
			cylZ(mn, (w[3] + w[4]) / 2, 7.2, min(w[2], front), max(w[2], front), 1.4, C(196, 160, 130), M.SmoothPlastic, DECO, "Portrait")
		end
		for i = 0, 5 do
			local j = i % 2
			box(mn, 4 + i * 4, 0, -93 + j * 5, 8 + i * 4, 0.05, -88 + j * 5, P.darkstone, M.Marble, DECO, "FloorTile")
		end
		cylY(mn, 18, 0, 10.5, -88, 1.9, P.lime, LIME, LOW, "HallColumn")
		box(mn, 16.7, 0, -89.3, 19.3, 1.1, -86.7, P.stone, LIME, LOW, "ColumnBase")
		lantern(mn, 11, 8.2, -88, 0.8, 28, 1, true)

		------------------------------------------------ the square
		local sq = model(H, "Square")
		-- arched houses close the square at both ends; the arches sit off the same line and the perron stands between them
		for _, s in ipairs({ -1, 1 }) do
			local ah = model(sq, s < 0 and "ArchWest" or "ArchEast")
			local x0, x1 = min(s * 22, s * 34), max(s * 22, s * 34)
			local z0, z1 = (s < 0) and -81.5 or -76.5, (s < 0) and -74.5 or -69.5
			local L = newLook(s < 0 and "plaster" or "mosan")
			box(ah, x0, 0, -82, x1, 9.5, z0, L.wall, L.mat, nil, "Wall")
			box(ah, x0, 0, z1, x1, 9.5, -69, L.wall, L.mat, nil, "Wall")
			box(ah, x0, 9.5, -82, x1, 27, -69, L.wall, L.mat, nil, "Wall")
			archTop(ah, "Z", z0, z1, 9.5, 3, x0, x1, L.wall, L.mat)
			gableRoof(ah, x0, -82, x1, -69, 27, 5.5, "Z", L.roof)
			facade(ah, s < 0 and E or W, s * 22, -82, -69, 10.2, 27, L, { n = 2, noplinth = true, lit = 0.4 })
			facade(ah, s < 0 and W or E, s * 34, -82, -69, 10.2, 27, L, { n = 2, noplinth = true })
			sign(ah, s < 0 and E or W, s * 22, (z0 + z1) / 2, 10.9, 8, 1.6, s < 0 and "LES IMPASSES" or "LES COTEAUX")
			wallLamp(ah, s < 0 and W or E, s * 34, s < 0 and -71.4 or -80, 7)
		end
		perron(sq, 0, -75.5)
		lamp(sq, -20.6, -71.6, 0)
		lamp(sq, 20.6, -79.8, 0)

		------------------------------------------------ the grand stair
		local st = model(H, "GrandStair")
		for _, s in ipairs({ -1, 1 }) do
			local x0, x1 = min(s * 8, s * 20), max(s * 8, s * 20)
			stairs(st, x0, -69, x1, -46, 0, 14, S, -2, P.stepA, P.stepB, LIME)
			slopeZ(st, min(s * 8, s * 9), max(s * 8, s * 9), -69, 0, -60.5, 5.17, 3, P.lime, LIME, nil, "Parapet")
			slopeZ(st, min(s * 20, s * 22), max(s * 20, s * 22), -69, -0.2, -46, 13.8, 2, P.stone, LIME, nil, "Kerb")
			box(st, min(s * 7.4, s * 9.6), 0, -70.6, max(s * 7.4, s * 9.6), 4.4, -68.4, P.lime, LIME, nil, "Pedestal")
			lantern(st, s * 8.5, 4.4, -69.5, 0.6, 28, 1)
			-- balcony sides over the flights
			box(st, min(s * 7, s * 8), 14, -61, max(s * 7, s * 8), 17.2, -50, P.lime, LIME, nil, "Parapet")
			-- stepped beds up both sides of the wide flight: cover on the way up, look-outs on the way down
			for k = 0, 2 do
				local z0, z1 = -38 + k * 23 / 3, -38 + (k + 1) * 23 / 3
				local top = 14 + 14 * (k + 1) / 3
				box(st, min(s * 14, s * 22), 12.5, z0, max(s * 14, s * 22), top, z1, k == 2 and P.paving or P.stone, LIME, nil, k == 2 and "Lookout" or "StairBed")
				local ph = (k == 2) and 3.2 or 2.6
				box(st, min(s * 14, s * 22), top, z0, max(s * 14, s * 22), top + ph, z0 + 1, P.lime, LIME, nil, "Parapet")
				if k < 2 then
					box(st, min(s * 18.2, s * 22), top, z0 + 1, max(s * 18.2, s * 22), top + 0.5, z1, P.soil, M.Ground, DECO, "Soil")
					bush(st, s * 20.4, z0 + 2.8, top + 0.4, 3.2)
					bush(st, s * 20.8, z0 + 5.4, top + 0.4, 2.6, pick(P.autumn))
				end
			end
			box(st, min(s * 14, s * 15), 28, -21.67, max(s * 14, s * 15), 31.2, -18.6, P.lime, LIME, nil, "Parapet")
			cannon(st, s * 18.6, -18.2, 28, N)
		end
		box(st, -22, 12.5, -46, 22, 14, -38, P.paving, LIME, nil, "Landing")
		box(st, -8, 12.5, -61, 8, 14, -46, P.paving, LIME, nil, "Balcony")
		box(st, -8, 14, -61.2, 8, 17.2, -60.2, P.lime, LIME, nil, "Parapet")
		stairs(st, -14, -38, 14, -15, 14, 28, S, 12.5, P.stepA, P.stepB, LIME)
		-- iron handrail down the middle of the wide flight
		slopeZ(st, -0.12, 0.12, -37.2, 17.6, -15.6, 30.75, 0.35, P.iron, M.Metal, DECO, "Handrail")
		for i = 0, 4 do
			local z = -36.6 + i * 5.1
			local y = 14 + (z + 38) * 14 / 23
			box(st, -0.12, y, z - 0.12, 0.12, y + 3.3, z + 0.12, P.iron, M.Metal, DECO, "RailPost")
		end
		-- the captain's statue on the landing
		box(st, -2, 14, -43.8, 2, 17.6, -39.8, P.stone, LIME, nil, "StatueBase")
		box(st, -2.4, 14, -44.2, 2.4, 14.7, -39.4, P.lime, LIME, LOW, "StatueBase")
		do -- kettle hat, cloak, both hands on the hilt of his sword; no collision, or his shoulders are a way up to the lamps
			local BR, MT = P.bronze, M.Metal
			box(st, -1.05, 17.6, -42.6, 1.05, 20.3, -41.1, BR, MT, { nc = true }, "Statue")
			box(st, -1, 20.3, -42.5, 1, 22.3, -41.2, BR, MT, { nc = true }, "Statue")
			wedge(st, -1.35, 17.6, -41.2, 1.35, 22.6, -39.95, S, BR, MT, DECO, "Statue")
			box(st, -1.55, 21.7, -42.65, 1.55, 22.4, -40.95, BR, MT, DECO, "Statue")
			ball(st, 0, 23.15, -41.85, 1.35, BR, MT, DECO, "Statue")
			cylY(st, 0, 23.35, 23.5, -41.85, 2.1, BR, MT, DECO, "Statue")
			for _, s in ipairs({ -1, 1 }) do
				box(st, s * 1, 20.2, -42.5, s * 1.6, 21.75, -41.3, BR, MT, DECO, "Statue")
				strip(st, N, -42.5, s * 1.5, 20.4, s * 0.1, 21, 0.6, 0.6, BR, MT, "Statue")
			end
			box(st, -0.16, 17.6, -43.15, 0.16, 20.6, -43, BR, MT, DECO, "Statue")
			box(st, -0.75, 20.55, -43.2, 0.75, 20.75, -42.95, BR, MT, DECO, "Statue")
			ball(st, 0, 21.05, -42.95, 0.75, BR, MT, DECO, "Statue")
			ball(st, 0, 21.65, -43, 0.35, BR, MT, DECO, "Statue")
		end
		sign(st, N, -43.8, 0, 16.4, 3.4, 1.8, "1468", P.lime, C(60, 52, 40)) -- the year of the sack of Liège
		-- lanterns on the balcony's end posts; lamp posts up here would be ladders to the eaves
		for _, s in ipairs({ -1, 1 }) do lantern(st, s * 7.5, 17.2, -50.6, 0.6, 30, 1) end

		------------------------------------------------ the tunnel (l'araine) and this half of the cistern
		local tu = model(H, "Tunnel")
		local tb, tb2 = P.tunnel, P.tunnel2
		box(tu, -8, 0, -61, -5, 12.5, -59.5, P.lime, LIME, nil, "Portal")
		box(tu, 5, 0, -61, 8, 12.5, -59.5, P.lime, LIME, nil, "Portal")
		box(tu, -5, 10, -61, 5, 12.5, -59.5, P.lime, LIME, nil, "Portal")
		archTop(tu, "X", -5, 5, 10, 4.6, -61, -59.5, P.lime, LIME)
		box(tu, -0.9, 9.5, -61.5, 0.9, 12.4, -60.9, P.stone, LIME, DECO, "Keystone")
		sign(tu, N, -61.2, 0, 15.6, 9, 1.8, "L'ARAINE", P.lime, C(60, 52, 40))
		-- first gallery, straight in
		box(tu, -8, 0, -59.5, -6, 12.5, -36.5, tb, BRICK, nil, "TunnelWall")
		box(tu, 6, 0, -59.5, 8, 11.5, -46, tb, BRICK, nil, "TunnelWall")
		box(tu, -6, 0, -38, 6, 12.5, -36.5, tb, BRICK, nil, "TunnelWall")
		box(tu, -6, 11.5, -59.5, 8, 12.5, -38, tb2, BRICK, nil, "TunnelVault")
		wedge(tu, -6, 8.2, -59.5, -2.6, 11.5, -38, E, tb2, BRICK, { flip = true }, "TunnelVault")
		wedge(tu, 2.6, 8.2, -59.5, 6, 11.5, -46, W, tb2, BRICK, { flip = true }, "TunnelVault")
		-- second gallery, a step to the left, on to the cistern
		box(tu, 8, 0, -46, 20, 12.5, -45, tb, BRICK, nil, "TunnelWall")
		box(tu, 18, 0, -45, 20, 12.5, -15, tb, BRICK, nil, "TunnelWall")
		box(tu, 4, 0, -36.5, 6, 12.5, -15, tb, BRICK, nil, "TunnelWall")
		box(tu, 8, 11.5, -45, 18, 12.5, -15, tb2, BRICK, nil, "TunnelVault")
		box(tu, 6, 11.5, -38, 8, 12.5, -15, tb2, BRICK, nil, "TunnelVault")
		wedge(tu, 14.6, 8.2, -45, 18, 11.5, -15, W, tb2, BRICK, { flip = true }, "TunnelVault")
		wedge(tu, 6, 8.2, -38, 9.4, 11.5, -15, E, tb2, BRICK, { flip = true }, "TunnelVault")
		-- limestone ribs, the water channel, lamps
		local function rib(x0, x1, z)
			box(tu, x0, 0, z - 0.6, x0 + 0.35, 8.4, z + 0.6, P.stone, LIME, DECO, "Rib")
			box(tu, x1 - 0.35, 0, z - 0.6, x1, 8.4, z + 0.6, P.stone, LIME, DECO, "Rib")
			box(tu, x0 + 3, 11.2, z - 0.6, x1 - 3, 11.5, z + 0.6, P.stone, LIME, DECO, "Rib")
		end
		for _, z in ipairs({ -56, -49 }) do rib(-6, 6, z) end
		for _, z in ipairs({ -36, -27, -18 }) do rib(6, 18, z) end
		box(tu, -0.9, 0, -71.7, 0.9, 0.07, -42.4, P.water, M.SmoothPlastic, { deco = true, refl = 0.15 }, "Channel") -- it feeds the perron
		box(tu, 0.9, 0, -44.2, 11.1, 0.07, -42.4, P.water, M.SmoothPlastic, { deco = true, refl = 0.15 }, "Channel")
		box(tu, 11.1, 0, -44.2, 12.9, 0.07, -15, P.water, M.SmoothPlastic, { deco = true, refl = 0.15 }, "Channel")
		wallLamp(tu, E, -6, -52.5, 6.4, true)
		wallLamp(tu, W, 18, -33, 6.4, true)
		-- a miners' tub, knocked off its rails: the only cover in the gallery
		box(tu, 13.6, 0.5, -33.6, 17.2, 3.5, -28.6, P.iron, M.CorrodedMetal, LOW, "Tub")
		box(tu, 13.9, 3.4, -33.3, 16.9, 3.8, -28.9, P.coal, M.Slate, LOW, "TubCoal")
		cylX(tu, 13.4, 17.4, 0.7, -32.4, 1.4, P.iron, M.Metal, DECO, "TubWheels")
		cylX(tu, 13.4, 17.4, 0.7, -29.8, 1.4, P.iron, M.Metal, DECO, "TubWheels")
		-- cistern walls and vault
		box(tu, -23.5, 0, -16.5, 4, 17.5, -14.9, tb, BRICK, nil, "CisternWall")
		box(tu, 20, 0, -16.5, 23.5, 17.5, -14.9, tb, BRICK, nil, "CisternWall")
		box(tu, 4, 12.5, -16.5, 20, 17.5, -14.9, tb, BRICK, nil, "CisternWall")
		box(tu, -23.5, 0, -15, -22, 17.5, 0, tb, BRICK, nil, "CisternWall")
		box(tu, 22, 0, -15, 23.5, 17.5, 0, tb, BRICK, nil, "CisternWall")
		box(tu, -22, 16, -14.9, -4.4, 17.5, 0, tb2, BRICK, nil, "CisternVault")
		box(tu, 4.4, 16, -14.9, 22, 17.5, 0, tb2, BRICK, nil, "CisternVault")
		box(tu, -4.4, 16, -14.9, 4.4, 17.5, -4.4, tb2, BRICK, nil, "CisternVault")
		for _, x in ipairs({ -11.5, 11.5 }) do
			cylY(tu, x, 0, 13.4, -7.5, 2.8, P.stone, LIME, LOW, "CisternPillar")
			box(tu, x - 2, 0, -9.5, x + 2, 1.2, -5.5, P.stone, LIME, LOW, "PillarBase")
		end
		box(tu, -22, 13.4, -8.6, 22, 16, -6.4, tb, BRICK, LOW, "CisternArch")
		wallLamp(tu, W, 22, -7.5, 7, true)
		zones[#zones + 1] = { "L'Araine", -6, 0, -57, 6, 9, -38, GRADE.tunnel }
		zones[#zones + 1] = { "L'Araine", 6, 0, -45, 18, 9, -15, GRADE.tunnel }

		------------------------------------------------ this half of the crest
		local cr = model(H, "Crest")
		box(cr, -26, 26, -15, -4.4, 28, 0, P.paving, M.Pavement, nil, "Esplanade")
		box(cr, 4.4, 26, -15, 26, 28, 0, P.paving, M.Pavement, nil, "Esplanade")
		box(cr, -4.4, 26, -15, 4.4, 28, -4.4, P.paving, M.Pavement, nil, "Esplanade")
		for _, s in ipairs({ -1, 1 }) do
			-- corner towers of the esplanade: they close the gap between the stair houses and the side stairs
			local x0, x1 = min(s * 26, s * 34), max(s * 26, s * 34)
			local tw = model(cr, s < 0 and "TowerWest" or "TowerEast")
			box(tw, x0, -2, -15, x1, 45, -6, P.brick[4], BRICK, nil, "Tower")
			for _, x in ipairs({ x0, x1 }) do
				for _, z in ipairs({ -15, -6 }) do
					box(tw, x - 0.5, 16, z - 0.5, x + 0.5, 45, z + 0.5, P.lime, LIME, DECO, "Quoin")
				end
			end
			box(tw, x0 - 0.6, 44, -15.6, x1 + 0.6, 45.2, -5.4, P.lime, LIME, DECO, "Cornice")
			helm(tw, x0 - 0.6, -15.6, x1 + 0.6, -5.4, 45.2, 9, P.slate[1])
			ball(tw, (x0 + x1) / 2, 54.6, -10.5, 1.2, P.brass, M.Metal, DECO, "Finial")
			local inner, outer = (s < 0) and E or W, (s < 0) and W or E
			window(tw, inner, s * 26, -10.5, 32, 2.6, 5, 0.6)
			window(tw, outer, s * 34, -10.5, 24, 2.6, 5, 0.4)
			window(tw, S, -6, (x0 + x1) / 2, 36.5, 2.6, 5, 0.4)
			banner(tw, team, inner, s * 26, -10.5, 38.2 - 0.6, 5.4)
		end
		lamp(cr, -11, -11.6, 28)
		lamp(cr, 23.6, -13, 28)
		-- side stair from the esplanade down to the wall (built once a side; its twin serves the other flank)
		local ss = model(H, "SideStair")
		box(ss, 26, -2, -6, 46, 16, 6, P.rampart, M.Rock, nil, "StairMass")
		stairs(ss, 26, -6, 46, 6, 16, 28, W, 16, P.stepA, P.stepB, LIME)
		for _, z in ipairs({ -6, 5 }) do
			slopeX(ss, z, z + 1, 26, 28, 46, 16, 3, P.lime, LIME, nil, "Parapet")
			box(ss, 45, 16, z - 0.5, 47, 20.4, z + 1.5, P.lime, LIME, nil, "Pedestal")
		end
		lantern(ss, 46, 20.4, -5.5, 0.6, 26, 0.95)
		-- a stone planter screens each side opening of the esplanade
		box(ss, 15.4, 28, -4, 17.8, 31, 4, P.stone, LIME, nil, "Planter")
		box(ss, 15.7, 31, -3.7, 17.5, 31.5, 3.7, P.leaf[1], M.LeafyGrass, DECO, "PlanterGreen")

		------------------------------------------------ houses up both sides of the stair, and the passages through them
		for _, s in ipairs({ -1, 1 }) do
			local sh = model(H, s < 0 and "StairHousesWest" or "StairHousesEast")
			local x0, x1 = min(s * 22, s * 34), max(s * 22, s * 34)
			local front, back = (s < 0) and E or W, (s < 0) and W or E
			local function stairY(z) return z < -46 and (z + 69) * 14 / 23 or 14 + max(0, z + 38) * 14 / 23 end
			-- { z0, z1, eaves, ground behind, stepped gable to the stair }
			local row = {
				{ -69, -57.5, 27, s < 0 and 0 or 4 }, { -57.5, -46, 34, s < 0 and 8 or 8, true },
				{ -38, -26.5, 42.5, 8, s > 0 }, { -26.5, -15, 49, s < 0 and 16 or 12, s < 0 },
			}
			for i, h in ipairs(row) do
				local z0, z1, top, gb, gable = h[1], h[2], h[3], h[4], h[5]
				local L = newLook((i == 1 and "plaster") or (i == 3 and s < 0 and "plaster") or "mosan")
				local ground = stairY(z1)
				house(sh, x0, z0, x1, z1, -2, top, { axis = gable and "X" or "Z", look = L, rh = gable and 7.5 or 6.5,
					walls = { { front, ground, { n = 2, noplinth = true, lit = 0.3 } }, { back, gb, { n = 2, blind = true, bare = true,
						door = (i == 3 or i == 1 and s < 0 or i == 4 and s > 0) and 1 or nil } } } })
				if gable then
					stepGable(sh, front, s * 22, z0, z1, top, 7.5, L)
				else
					dormer(sh, front, s * 22, (z0 + z1) / 2, top, L)
				end
				-- each front door stands on the stair at its own height
				local dz = z0 + 2.6
				door(sh, front, s * 22, dz, (i > 2) and 14.5 + 14 / 3 * (1 + floor((dz + 38) * 3 / 23)) or stairY(dz + 1.8) + 0.6, L.door, true)
			end
			-- the passage from the landing (y 14) down to the alley or the vines (y 8), under a house
			local L = newLook("mosan")
			stairs(sh, x0, -46, x1, -38, 8, 14, front, 6, P.stepA, P.stepB, LIME)
			box(sh, x0, 23, -46, x1, 41, -38, L.wall, L.mat, nil, "House")
			gableRoof(sh, x0, -46, x1, -38, 41, 5, "Z", L.roof)
			facade(sh, front, s * 22, -46, -38, 24.4, 41, L, { n = 1, noplinth = true, lit = 0.6 })
			facade(sh, back, s * 34, -46, -38, 24.4, 41, L, { n = 1, bare = true })
			archTop(sh, "Z", -46, -38, 23, 3, x0, x1, L.wall, L.mat)
			wallLamp(sh, N, -38, s * 28, 18.5)
			sign(sh, front, s * 22, -42, 24.4, 6.4, 1.3, s < 0 and "IMPASSE DE L'ANGE" or "VERS LES VIGNES")
		end

		------------------------------------------------ right flank: Les Impasses
		local im = model(H, "Impasses")
		-- north side of the street, both flanks (their backs close the lanes from the sheds)
		for _, s in ipairs({ -1, 1 }) do
			for i = 0, 2 do
				local a, b = s * (30 + i * 34 / 3), s * (30 + (i + 1) * 34 / 3)
				local walls = { { S, 0, { door = 1 + (i % 2), shop = i == 1 } } }
				if i > 0 then walls[2] = { N, 0, { blind = i == 1, bare = true } } end
				if i == 2 then walls[3] = { s < 0 and W or E, 0, { n = 2 } } end
				house(im, min(a, b), -94, max(a, b), -82, 0, 25 + (i * 2) % 5, { axis = "X", walls = walls })
			end
			-- the lane's far side
			for i = 0, 1 do
				local a, b = s * (46 + i * 9), s * (55 + i * 9)
				house(im, min(a, b), -125, max(a, b), -104, 0, 26 + i * 3, { axis = "Z", ov = 0,
					walls = { { S, 0, { n = 2, door = 1 + i } } } })
			end
		end
		-- the block between the first alley and the street
		house(im, -62, -69, -53, -46, -1, 27, { axis = "Z", walls = { { N, 0, { n = 2, door = 1 } } } })
		house(im, -53, -69, -44, -46, -1, 30, { axis = "Z", style = "timber", walls = { { N, 0, { n = 2, shop = true, door = 2 } }, { E, 0, { n = 3, door = 1, blind = true, bare = true } } } })
		posters(im, W, -34, -72, 2.6)
		posters(im, E, -44, -61.8, 2.4)
		-- a room bridging the first alley
		box(im, -44, 17.5, -56, -34, 27, -50, P.plaster[1], M.Plaster, nil, "BridgeRoom")
		gableRoof(im, -44, -56, -34, -50, 27, 3.4, "X", P.slate[2], 0.5)
		archTop(im, "X", -44, -34, 17.5, 2.6, -56, -50, P.plaster[1], M.Plaster)
		for _, f in ipairs({ { N, -56 }, { S, -50 } }) do
			window(im, f[1], f[2], -41, 20.4, 2.6, 4, 0.6)
			window(im, f[1], f[2], -37, 20.4, 2.6, 4, 0.6)
			fbox(im, f[1], f[2], -44, -34, 17.55, 18.3, 0, 0.25, P.beam, M.Wood, DECO, "Beam")
			fbox(im, f[1], f[2], -44, -34, 26.2, 26.95, 0, 0.25, P.beam, M.Wood, DECO, "Beam")
		end
		stairs(im, -44, -60, -34, -46, 0, 8, S, -2, P.alleyA, P.alleyB, COBBLE)
		stairs(im, -44, -29, -34, -15, 8, 16, S, 6, P.alleyA, P.alleyB, COBBLE)
		-- La Salle d'Armes: the fencing hall between the alley and the courtyard (melee only)
		local sa = model(im, "SalleDArmes")
		local sw = P.brick[5]
		local function hallWall(x0, z0, x1, z1, y0, y1) box(sa, x0, y0, z0, x1, y1, z1, sw, BRICK, nil, "Wall") end
		hallWall(-45, -46, -44, -36, 8, 19)
		hallWall(-45, -31, -44, -28, 8, 19)
		hallWall(-45, -36, -44, -31, 16.5, 19)
		hallWall(-62, -46, -61, -44.5, 8, 19)
		hallWall(-62, -39.5, -61, -28, 8, 19)
		hallWall(-62, -44.5, -61, -39.5, 16.5, 19)
		hallWall(-61, -46, -45, -45, 8, 19)
		hallWall(-61, -29, -45, -28, 8, 19)
		box(sa, -62, 19, -46, -44, 33, -28, sw, BRICK, nil, "House")
		gableRoof(sa, -62, -46, -44, -28, 33, 8, "Z", P.slate[1])
		chimney(sa, -52, -43, 37, 43.5)
		local SL = { style = "mosan", wall = sw, mat = BRICK, roof = P.slate[1], door = P.door[3] }
		facade(sa, E, -44, -46, -28, 19.4, 33, SL, { n = 3, noplinth = true, lit = 0.4 })
		facade(sa, W, -62, -46, -28, 19.4, 33, SL, { n = 3, noplinth = true, lit = 0.4 })
		box(sa, -61, 8, -45, -45, 8.06, -29, P.wood, WOOD, DECO, "Boards")
		box(sa, -54.4, 8, -44, -51.6, 8.1, -30, P.white, M.SmoothPlastic, DECO, "Piste")
		for _, z in ipairs({ -40.4, -37, -33.6 }) do box(sa, -54.35, 8, z - 0.1, -51.65, 8.13, z + 0.1, P.darkwood, M.Wood, DECO, "PisteLine") end
		for _, q in ipairs({ { -57.6, -33.4 }, { -48.4, -41.4 } }) do
			-- straw fencing dummies: the hall's cover
			box(sa, q[1] - 1.7, 8, q[2] - 1.7, q[1] + 1.7, 8.7, q[2] + 1.7, P.darkwood, WOOD, LOW, "DummyBase")
			cylY(sa, q[1], 8.7, 13.4, q[2], 2.2, P.hay, M.Grass, LOW, "Dummy")
			ball(sa, q[1], 14, q[2], 1.7, P.hay, M.Grass, DECO, "DummyHead")
		end
		fbox(sa, S, -45, -57.5, -49.5, 11.6, 15.4, 0, 0.25, P.darkwood, M.Wood, DECO, "SwordRack")
		for i = 0, 6 do fbox(sa, S, -45, -56.9 + i * 1.15, -56.7 + i * 1.15, 11.9, 15.1, 0.25, 0.4, P.lime, M.Metal, DECO, "Foil") end
		fbox(sa, N, -29, -58, -48, 9.6, 15.6, 0, 0.12, C(150, 164, 172), M.Glass, { deco = true, refl = 0.25 }, "Mirror")
		lantern(sa, -53, 16.4, -37, 0.8, 26, 1.1, true)
		sign(sa, E, -44, -33.5, 17.7, 7, 1.4, "SALLE D'ARMES")
		sign(sa, W, -62, -42, 17.7, 7, 1.4, "SALLE D'ARMES")
		zones[#zones + 1] = { "Salle d'Armes", -61, 8, -45, -45, 16, -29, GRADE.hall }
		-- the corner house above it, on the wall lane
		house(im, -62, -28, -44, -15, 4, 38, { axis = "X", walls = { { S, 16, { n = 3, door = 2 } }, { E, 17, { n = 2, blind = true } } } })
		-- street block north of the courtyard
		for i = 0, 2 do
			local x0 = -100 + i * 38 / 3
			local walls = { { N, 0, { n = 2, door = 1 + i % 2, shop = i == 0 } }, { S, 8, { n = 2, door = i == 1 and 1 or nil, blind = i == 0 } } }
			if i == 0 then walls[3] = { W, 1, { n = 3, blind = true } } end
			house(im, x0, -69, x0 + 38 / 3, -50, -1, 27 + (i == 1 and 3 or 0), { axis = "X", walls = walls })
		end
		-- between the courtyard and the second alley, with an arched way through
		local L1 = newLook("mosan")
		box(im, -100, 4, -50, -88, 34, -44, L1.wall, L1.mat, nil, "House")
		box(im, -100, 4, -36, -88, 34, -15, L1.wall, L1.mat, nil, "House")
		box(im, -100, 17, -44, -88, 34, -36, L1.wall, L1.mat, nil, "House")
		archTop(im, "Z", -44, -36, 17, 3, -100, -88, L1.wall, L1.mat)
		gableRoof(im, -100, -50, -88, -15, 34, 6, "Z", L1.roof)
		chimney(im, -94, -30, 36, 43)
		facade(im, E, -88, -50, -26, 17.6, 34, L1, { n = 4, noplinth = true, lit = 0.3 })
		facade(im, W, -100, -50, -15, 17.6, 34, L1, { n = 5, bare = true })
		facade(im, S, -15, -100, -88, 16, 34, L1, { n = 2, door = 2 })
		-- between the courtyard and the wall lane, over a covered stair
		local L2 = newLook("plaster")
		box(im, -88, 4, -26, -80, 38, -15, L2.wall, L2.mat, nil, "House")
		box(im, -72, 4, -26, -62, 38, -15, L2.wall, L2.mat, nil, "House")
		box(im, -80, 25.5, -26, -72, 38, -15, L2.wall, L2.mat, nil, "House")
		gableRoof(im, -88, -26, -62, -15, 38, 5.5, "X", L2.roof)
		chimney(im, -86, -20, 40, 46)
		facade(im, N, -26, -88, -62, 26, 38, L2, { n = 5, noplinth = true, lit = 0.3 })
		facade(im, S, -15, -88, -62, 26, 38, L2, { n = 5, noplinth = true, lit = 0.3 })
		facade(im, N, -26, -72, -62, 8, 20, L2, { n = 2, door = 2 })
		window(im, N, -26, -84, 12, 3, 5, 0.6)
		door(im, S, -15, -67, 16, L2.door)
		window(im, S, -15, -84, 19.2, 3, 5, 0.6)
		stairs(im, -80, -29, -72, -15, 8, 16, S, 6, P.alleyA, P.alleyB, COBBLE)
		wallLamp(im, E, -80, -21, 19.5)
		-- the courtyard
		local ct = model(im, "Courtyard")
		tree(ct, -76, -39.5, 8, 1.15, P.autumn)
		cylY(ct, -76, 8, 9.6, -39.5, 7, P.stone, LIME, LOW, "TreeBench")
		cylY(ct, -76, 9.6, 9.7, -39.5, 5.6, P.soil, M.Ground, DECO, "Soil")
		box(ct, -65.4, 8, -48.6, -64.2, 12.2, -47.4, P.iron, M.Metal, LOW, "Pump")
		box(ct, -66.6, 8, -47.2, -63, 9.5, -44.6, P.stone, LIME, LOW, "PumpTrough")
		crate(ct, -86.2, -47.6, 8, 3.2)
		crate(ct, -86.4, -44.6, 8, 2.6)
		barrel(ct, -64, -28, 8)
		barrel(ct, -66.8, -27.8, 8)
		laundry(ct, -88, -62, -31.6, 20.6)
		laundry(ct, -88, -62, -46.6, 21.6)
		wallLamp(ct, N, -26, -70.6, 17)
		-- the second alley
		stairs(im, -112, -64, -100, -50, 0, 8, S, -2, P.alleyA, P.alleyB, COBBLE)
		stairs(im, -112, -32, -100, -18, 8, 16, S, 6, P.alleyA, P.alleyB, COBBLE)
		local L3 = newLook("timber")
		box(im, -112, 18, -49, -100, 28, -43, L3.wall, L3.mat, nil, "BridgeRoom")
		gableRoof(im, -112, -49, -100, -43, 28, 3.4, "X", L3.roof, 0.5)
		archTop(im, "X", -112, -100, 18, 2.6, -49, -43, L3.wall, L3.mat)
		facade(im, N, -49, -112, -100, 15.6, 28, L3, { n = 2, noplinth = true, lit = 0.6 })
		facade(im, S, -43, -112, -100, 15.6, 28, L3, { n = 2, noplinth = true, lit = 0.6 })
		crate(im, -101.9, -47.2, 8, 3)
		barrel(im, -110.4, -38.6, 8)
		barrel(im, -110.4, -35.8, 8)
		wallLamp(im, E, -112, -40, 16.4)
		wallLamp(im, E, -112, -60, 8.4)
		-- the first alley's clutter
		crate(im, -42.4, -65.8, 0, 3)
		crate(im, -42.8, -62.8, 0, 2.2)
		barrel(im, -35.5, -37.6 + 1.2, 8)
		barrel(im, -35.5, -33.4, 8)
		laundry(im, -44, -34, -39, 21)
		laundry(im, -44, -34, -64, 15)
		wallLamp(im, W, -34, -61, 8.6)
		wallLamp(im, W, -34, -30.5, 17)
		-- the lane under the old wall
		local wl = model(H, "WallLane")
		cart(wl, -84, -8.4, 16, "X")
		gabion(wl, -65.4, -5.6, 16)
		gabion(wl, -62.2, -5.2, 16)
		gabion(wl, -63.9, -8.4, 16)
		crate(wl, -96.6, -12.6, 16, 3.2)
		crate(wl, -93.4, -13, 16, 2.4)
		barrel(wl, -36, -8, 16)
		posters(wl, N, -1.8, -75.5, 19)
		lamp(wl, -58, -13.4, 16)
		lamp(wl, -97.6, -4.2, 16)
		for _, x in ipairs({ -109.6, -90, -66 }) do
			wedge(wl, x - 1.4, 16, -4.2, x + 1.4, 20.4, -1.5, N, P.rampart2, M.Rock, nil, "Buttress")
			box(wl, x - 1, 18, -2.1, x + 1, 29, -1.5, P.rampart2, M.Rock, DECO, "Pilaster")
		end
		-- houses along the map's edge, stepping up the slope
		for i, h in ipairs({ { 26, 0 }, { 29, 0 }, { 33, 6 }, { 35, 8 }, { 39, 13 }, { 43, 16 } }) do
			local z0 = -82 + (i - 1) * 41 / 3
			house(im, -125, z0, -112, z0 + 41 / 3, -2, h[1], { axis = "Z", ov = 0,
				walls = { { E, h[2], { n = 2, door = (i == 1 or i == 4 or i == 6) and 1 + i % 2 or nil, blind = i == 2 or i == 3 or i == 5 } } } })
		end
		-- the street and the brewery yard
		local wy = model(H, "BreweryYard")
		cart(wy, -54, -76.6, 0, "X")
		barrel(wy, -46.2, -71, 0)
		barrel(wy, -49, -70.6, 0)
		posters(wy, S, -82, -70, 0.2)
		crate(wy, -99.6, -79.6, 0, 3.4)
		crate(wy, -96, -80, 0, 2.6)
		cart(wy, -84, -73.6, 0, "X", P.hay)
		box(wy, -104, 0, -83, -94, 3.4, -82.05, P.brick[4], BRICK, nil, "YardWall")
		box(wy, -78, 0, -83, -64, 3.4, -82.05, P.brick[4], BRICK, nil, "YardWall")
		for _, x in ipairs({ -94, -78 }) do
			box(wy, x - 1, 0, -83.5, x + 1, 7.6, -81.5, P.brick[4], BRICK, nil, "GatePost")
			ball(wy, x, 8.3, -82.5, 1.7, P.lime, LIME, DECO, "GateBall")
		end
		-- the dray: a load of barrels tall enough to hide behind
		box(wy, -91, 0.6, -96, -80, 2.8, -91.4, P.darkwood, WOOD, nil, "Dray")
		for i = 0, 3 do cylX(wy, -90.6 + i * 2.65, -90.6 + i * 2.65 + 2.4, 4.1, -92.7, 2.6, P.wood, WOOD, LOW, "Cask") end
		for i = 0, 3 do cylX(wy, -90.6 + i * 2.65, -90.6 + i * 2.65 + 2.4, 4.1, -94.7, 2.6, P.wood, WOOD, LOW, "Cask") end
		for i = 0, 2 do cylX(wy, -89.2 + i * 2.65, -89.2 + i * 2.65 + 2.4, 6.2, -93.7, 2.6, P.wood, WOOD, LOW, "Cask") end
		for _, x in ipairs({ -88.6, -82.4 }) do
			cylZ(wy, x, 1.7, -96.5, -96, 3.4, P.darkwood, M.Wood, DECO, "Wheel")
			cylZ(wy, x, 1.7, -91.4, -90.9, 3.4, P.darkwood, M.Wood, DECO, "Wheel")
		end
		crate(wy, -66.2, -86.4, 0, 3.2)
		crate(wy, -69.6, -85.6, 0, 2.6)
		barrel(wy, -102.3, -102, 0)
		barrel(wy, -102.3, -99.1, 0)
		barrel(wy, -99.4, -102.2, 0)
		lamp(wy, -72, -101.6, 0)
		lamp(wy, -78, -70.6, 0)
		-- the brewery itself: backdrop and landmark
		local br = model(H, "Brewery")
		box(br, -104, 0, -125, -64, 24, -104, P.brick[2], BRICK, nil, "Brewery")
		gableRoof(br, -104, -125, -64, -104, 24, 9, "X", P.slate[3], 0.5)
		box(br, -92, 30, -118, -76, 37, -111, P.brick[4], BRICK, nil, "Lantern")
		gableRoof(br, -92, -118, -76, -111, 37, 3.4, "X", P.slate[2], 0.6)
		box(br, -91, 32, -110.9, -77, 35.6, -110.7, P.glass, M.Glass, DECO, "Louvre")
		for i = 0, 5 do
			local a = -100.6 + i * 6.65
			if i ~= 3 then
				fbox(br, S, -104, a - 1.9, a + 1.9, 10.6, 19.4, -0.1, 0.1, P.lime, LIME, DECO, "WindowFrame")
				window(br, S, -104, a, 11, 3, 8, 0.45)
			end
			fbox(br, S, -104, a + 2.9, a + 3.7, 0, 23, -0.1, 0.5, P.brick[2], BRICK, DECO, "Pilaster")
		end
		fbox(br, S, -104, -84.3, -77.1, 0, 9.6, -0.1, 0.25, P.lime, LIME, DECO, "DoorFrame")
		fbox(br, S, -104, -83.6, -77.8, 0, 9, -0.1, 0.4, P.door[1], M.Wood, DECO, "Door")
		sign(br, S, -104, -84, 21.6, 22, 2, "BRASSERIE DE LA CITADELLE")
		cylY(br, -98.6, 24, 50, -118, 5.6, P.brick[2], BRICK, nil, "Stack")
		cylY(br, -98.6, 50, 62, -118, 4.6, P.brick[2], BRICK, nil, "Stack")
		cylY(br, -98.6, 62, 63.4, -118, 5.8, P.stone, LIME, DECO, "StackCap")
		smoke(br, -98.6, 64, -118, 5, 0.18, 5)
		-- north-west corner of the map
		house(im, -125, -125, -104, -104, 0, 30, { axis = "X", ov = 0, walls = {} })
		house(im, -125, -104, -104, -82, 0, 27, { axis = "Z", ov = 0, walls = { { E, 0, { n = 4, door = 3 } } } })
		window(im, S, -82, -108, 16.6, 3, 6.4, 1)

		------------------------------------------------ left flank: Les Coteaux
		local co = model(H, "Coteaux")
		-- the market garden behind the street
		local lv = model(co, "Washhouse")
		box(lv, 74, 0, -99, 90, 2.4, -98, P.stone, LIME, nil, "Basin")
		box(lv, 74, 0, -92, 90, 2.4, -91, P.stone, LIME, nil, "Basin")
		box(lv, 74, 0, -98, 75, 2.4, -92, P.stone, LIME, nil, "Basin")
		box(lv, 89, 0, -98, 90, 2.4, -92, P.stone, LIME, nil, "Basin")
		box(lv, 75, 0, -98, 89, 1.7, -92, P.water, M.SmoothPlastic, { noshadow = true, refl = 0.15 }, "Water")
		for _, x in ipairs({ 74.6, 82, 89.4 }) do
			for _, z in ipairs({ -98.5, -91.5 }) do box(lv, x - 0.45, 2.4, z - 0.45, x + 0.45, 12.4, z + 0.45, P.beam, M.Wood, LOW, "Post") end
		end
		gableRoof(lv, 73, -100, 91, -90, 12.4, 4, "X", P.tile, 0.6) -- eaves out of reach, or the church roof is next
		laundry(lv, 75, 89, -95, 11.4)
		hedge(co, 64, -83.4, 76, -81.6, 0, 3.4)
		hedge(co, 92, -83.4, 104, -81.6, 0, 3.4)
		cart(co, 98.4, -89.6, 0, "Z")
		crate(co, 67, -86.6, 0, 2.6)
		crate(co, 70, -87, 0, 3)
		barrel(co, 102, -102, 0)
		lamp(co, 69, -101.8, 0)
		-- the street below the gardens
		cart(co, 70, -74.6, 0, "X")
		box(co, 52, 0, -81.6, 60, 2.2, -78.8, P.stone, LIME, LOW, "Trough")
		box(co, 52.5, 2, -81.1, 59.5, 2.25, -79.3, P.water, M.SmoothPlastic, DECO, "TroughWater")
		crate(co, 87, -65.6, 0, 3.2)
		crate(co, 83.6, -65.2, 0, 2.6)
		barrel(co, 38, -79.6, 0)
		barrel(co, 40.9, -79.9, 0)
		crate(co, 104, -76.4, 0, 3.4)
		-- wall lamps only: from a lamp post out here you could cross to the washhouse and on to the church roof
		wallLamp(co, S, -82, 63.2, 7.6)
		wallLamp(co, W, 112, -75.2, 7.6)
		wallLamp(co, W, 112, -41, 15.6)
		-- wall stairs, for walking up what you could vault
		for _, q in ipairs({ { 42, -63, 0, E }, { 94, -63, 0, W }, { 60, -48, 4, W }, { 104, -48, 4, E }, { 40, -33, 8, E }, { 88, -33, 8, W }, { 62, -18, 12, W }, { 102, -18, 12, E } }) do
			stairs(co, q[1], q[2] - 4.6, q[1] + 7, q[2] - 0.6, q[3], q[3] + 4, q[4], q[3] - 1, P.alleyA, P.alleyB, COBBLE)
		end
		-- first terrace: kitchen gardens
		local t1 = model(co, "KitchenGarden")
		box(t1, 34, 4, -61, 41, 11, -53.4, P.wood, WOOD, nil, "ToolShed")
		wedge(t1, 34, 11, -61.6, 41.8, 14, -52.8, E, P.slate[3], M.Slate, nil, "Roof")
		fbox(t1, E, 41, -58.8, -55.4, 4, 10.4, -0.1, 0.25, P.darkwood, M.Wood, DECO, "Door")
		box(t1, 76, 4, -60.4, 92, 6.4, -52, P.brick[3], BRICK, nil, "Greenhouse")
		box(t1, 76.3, 6.4, -60.1, 91.7, 10.6, -52.3, P.pane, M.Glass, { t = 0.12 }, "Greenhouse")
		gableRoof(t1, 76, -60.4, 92, -52, 10.6, 3, "X", P.pane, 0.2)
		for i = 0, 5 do
			box(t1, 76.1 + i * 3.1, 6.4, -60.5, 76.4 + i * 3.1, 10.54, -51.9, P.white, M.Wood, DECO, "GlazingBar")
		end
		for i = 0, 3 do
			local x0 = 47 + i * 7
			box(t1, x0, 4, -60.6, x0 + 4.6, 4.35, -51, P.soil, M.Ground, DECO, "Bed")
			for j = 0, 2 do ball(t1, x0 + 1.4 + (j % 2) * 1.8, 4.7, -58.6 + j * 3, 1.8, pick(P.leaf), M.LeafyGrass, DECO, "Cabbage") end
		end
		hedge(t1, 74, -61.4, 75.6, -53, 4, 3.4)
		hedge(t1, 98, -56.4, 109, -54.8, 4, 3.4)
		barrel(t1, 94.4, -50.6, 4)
		tree(t1, 106.6, -51.4, 4, 0.86)
		-- second terrace: the vineyard
		local t2 = model(co, "Vineyard")
		for _, v in ipairs({ { 50, 64, -44.6 }, { 70, 85, -44.6 }, { 91, 106, -44.6 }, { 43, 55, -40.6 }, { 60, 76, -40.6 }, { 81, 97, -40.6 }, { 51, 67, -36.6 }, { 73, 85, -36.6 }, { 98, 110, -36.6 } }) do
			vines(t2, v[1], v[2], v[3], 8, 6)
		end
		barrel(t2, 37, -35.6, 8)
		barrel(t2, 110, -46, 8)
		-- third terrace: the orchard
		local t3 = model(co, "Orchard")
		box(t3, 47, 12, -31.4, 110, 12.05, -28.6, P.path, M.Ground, DECO, "Path")
		for i, q in ipairs({ { 46, -24 }, { 57, -29.6 }, { 69, -24.6 }, { 80, -29.4 }, { 92, -24.4 }, { 107, -28.6 } }) do
			tree(t3, q[1], q[2], 12, 0.82 + (i % 3) * 0.08, i % 2 == 0 and P.autumn or P.leaf)
		end
		box(t3, 60, 12, -26.6, 66, 15, -25.2, P.rubble, COBBLE, LOW, "DryWall")
		box(t3, 73.4, 12, -26, 79.4, 15, -24.6, P.rubble, COBBLE, LOW, "DryWall")
		box(t3, 97, 12, -27, 103, 15, -25.6, P.rubble, COBBLE, LOW, "DryWall")
		cart(t3, 86, -22.6, 12, "X", P.hay)
		-- a pair of straw beehives on a bench
		box(t3, 35, 12, -23.6, 37, 14.2, -18.9, P.wood, WOOD, LOW, "HiveBench")
		for _, z in ipairs({ -22.6, -20.2 }) do ball(t3, 36, 14.9, z, 2, P.hay, M.Grass, DECO, "Beehive") end
		-- fourth terrace: under the old wall
		local t4 = model(co, "WallTerrace")
		box(t4, 47, 16, -9.8, 70, 16.05, -6.6, P.path, M.Ground, DECO, "Path")
		box(t4, 81, 16, -9.8, 108, 16.05, -6.6, P.path, M.Ground, DECO, "Path")
		box(t4, 70, 16, -13, 81, 16.05, -9.6, P.path, M.Ground, DECO, "Path")
		box(t4, 86, 16, -5.2, 94, 19.6, -2, P.wood, M.Wood, LOW, "Woodpile")
		gabion(t4, 58.4, -11.6, 16)
		gabion(t4, 61.6, -11.2, 16)
		crate(t4, 108.4, -15, 16, 3)
		cart(t4, 95.6, -12.4, 16, "X")
		bench(t4, 38, -16, 16, "X")
		lamp(t4, 84, -15.4, 16)
		-- the backs of the stair houses, under ivy
		for _, v in ipairs({ { -56.4, -50.4, 4, 21 }, { -35.6, -30.6, 8, 25 }, { -24.6, -17.4, 12, 27 } }) do
			fbox(co, E, 34, v[1], v[2], v[3], v[4], 0, 0.45, pick(P.leaf), M.LeafyGrass, DECO, "Ivy")
			fbox(co, E, 34, v[1] + 1.4, v[2] + 1.6, v[3], v[4] - 5, 0, 0.35, pick(P.leaf), M.LeafyGrass, DECO, "Ivy")
		end
		-- houses along the map's edge, looking over the gardens
		for i, h in ipairs({ { 26, 0 }, { 29, 0 }, { 32, 4 }, { 34, 8 }, { 38, 12 }, { 43, 16 } }) do
			local z0 = -82 + (i - 1) * 41 / 3
			house(co, 112, z0, 125, z0 + 41 / 3, -2, h[1], { axis = "Z", ov = 0,
				walls = { { W, h[2], { n = 2, door = (i == 1 or i == 3 or i == 6) and 2 - i % 2 or nil, blind = i == 2 or i == 5 } } } })
		end

		------------------------------------------------ the church of the lower town: backdrop and landmark
		local ch = model(H, "Church")
		local cw = P.plaster[4]
		box(ch, 64, 0, -125, 104, 14, -106, P.stone, LIME, nil, "Aisle")
		wedge(ch, 64, 14, -125, 72, 20, -106, W, P.slate[1], M.Slate, nil, "Roof")
		wedge(ch, 96, 14, -125, 104, 20, -106, E, P.slate[1], M.Slate, nil, "Roof")
		box(ch, 72, 14, -125, 96, 32, -108, cw, M.Plaster, nil, "Nave")
		gableRoof(ch, 72, -125, 96, -108, 32, 11, "Z", P.slate[1], 0.5)
		box(ch, 70, 0, -112, 98, 34, -104, cw, M.Plaster, nil, "WestFront")
		for _, x in ipairs({ 70, 88 }) do
			box(ch, x, 34, -114, x + 10, 50, -104, cw, M.Plaster, nil, "BellTower")
			helm(ch, x - 0.6, -114.6, x + 10.6, -103.4, 50, 14, P.slate[1])
			ball(ch, x + 5, 64.4, -109, 1.1, P.brass, M.Metal, DECO, "Finial")
			for _, d in ipairs({ -2, 2 }) do
				fbox(ch, S, -104, x + 5 + d - 1.1, x + 5 + d + 1.1, 40, 47, -0.1, 0.15, P.glass, M.Slate, DECO, "BellLouvre")
			end
			for _, dx in ipairs({ 0, 10 }) do
				fbox(ch, S, -104, x + dx - 0.6, x + dx + 0.6, 0, 50, -0.1, 0.4, P.brick[3], M.Limestone, DECO, "Pilaster")
			end
		end
		for _, y in ipairs({ 10.8, 21.6, 33.4 }) do fbox(ch, S, -104, 70, 98, y, y + 0.9, -0.1, 0.45, P.brick[3], M.Limestone, DECO, "StringCourse") end
		for _, x in ipairs({ 75, 93 }) do
			fbox(ch, S, -104, x - 1.3, x + 1.3, 13.4, 20, -0.1, 0.15, P.lit, M.Neon, DECO, "Window")
			fbox(ch, S, -104, x - 1.3, x + 1.3, 24, 31.4, -0.1, 0.15, P.glass, M.Glass, DECO, "Window")
		end
		cylZ(ch, 84, 27.6, -104.2, -103.7, 6.4, P.brick[3], M.Limestone, DECO, "RoseFrame")
		cylZ(ch, 84, 27.6, -104.1, -103.6, 5, P.lit, M.Neon, DECO, "Window")
		fbox(ch, S, -104, 80.4, 87.6, 0, 10.2, -0.1, 0.35, P.brick[3], M.Limestone, DECO, "DoorFrame")
		fbox(ch, S, -104, 81.4, 86.6, 0, 9.2, -0.1, 0.5, P.darkwood, M.Wood, DECO, "Door")
		-- north-east corner of the map
		house(co, 104, -125, 125, -104, 0, 28, { axis = "X", ov = 0, walls = {} })
		house(co, 104, -104, 125, -82, 0, 25, { axis = "Z", ov = 0, walls = { { W, 0, { n = 4, door = 2 } } } })
		window(co, S, -82, 108, 15.4, 3, 6.2, 1)

		------------------------------------------------ the old city wall along the ridge (built once a side)
		local rw = model(H, "OldWall")
		local function wallRun(x0, x1, top)
			box(rw, x0, 14, -1.5, x1, top, 1.5, P.rampart, M.Rock, nil, "OldWall")
		end
		-- 34 high: the lowest broken step (30) is more than a jump above anything on either side of it
		wallRun(56, 93, 34)
		wallRun(93, 95, 32)
		wallRun(95, 97, 30)
		wallRun(108, 112, 31)
		box(rw, 58, 30.6, -1.75, 93, 31.4, 1.75, P.stone, LIME, DECO, "StringCourse")
		box(rw, 55.4, 16, -2, 58, 35, 2, P.stone, LIME, nil, "WallEnd")
		helm(rw, 55, -2.4, 58.4, 2.4, 35, 2.2, P.stone)
		local x = 60
		while x < 91 do
			if x < 67 or x > 82 then box(rw, x, 34, -1.5, x + 2.4, 36.2, 1.5, P.rampart, M.Rock, nil, "Merlon") end
			x += 4.6
		end
		-- its tower, on the garden side
		box(rw, 70, 14, -9.4, 81, 44, 1.8, P.rampart, M.Rock, nil, "WallTower")
		box(rw, 69.4, 42.6, -10, 81.6, 44.4, 2.4, P.rampart2, M.Rock, nil, "TowerCornice")
		helm(rw, 69, -10.4, 82, 2.8, 44.4, 9, P.slate[3])
		for _, f in ipairs({ { N, -9.4, 75.5 }, { W, 70, -4 }, { E, 81, -4 }, { S, 1.8, 75.5 } }) do
			fbox(rw, f[1], f[2], f[3] - 0.45, f[3] + 0.45, 26, 31, -0.1, 0.1, P.coal, M.Slate, DECO, "ArrowSlit")
		end
		banner(rw, team, N, -9.4, 75.5, 33, 8)
		-- the breach
		heap(rw, 93.4, -5, 99.6, -0.6, 16, 2.6, P.rampart2, M.Rock)
		heap(rw, 104.6, 0.4, 110, 5, 16, 2.4, P.rampart2, M.Rock)
		box(rw, 100, 16, 3.4, 102.6, 18.4, 5.8, P.rampart, M.Rock, LOW, "FallenBlock")
		box(rw, 103.2, 16, -5.4, 105.4, 17.8, -3.4, P.rampart, M.Rock, LOW, "FallenBlock")
	end

	---------------------------------------------------------------- the centre: belfry, well, cistern pool
	local function centre()
		local c = folder(root, "Centre")
		local LIME, BRICK = M.Limestone, M.Brick
		local w = model(c, "Well")
		for _, s in ipairs({ -1, 1 }) do
			box(w, -4.4, 16, min(s * 3.5, s * 4.4), 4.4, 31.2, max(s * 3.5, s * 4.4), P.stone, LIME, nil, "WellShaft")
			box(w, min(s * 3.5, s * 4.4), 16, -3.5, max(s * 3.5, s * 4.4), 31.2, 3.5, P.stone, LIME, nil, "WellShaft")
			box(w, -4.6, 30.7, min(s * 3.3, s * 4.6), 4.6, 31.25, max(s * 3.3, s * 4.6), P.lime, LIME, DECO, "WellCoping")
			box(w, min(s * 3.3, s * 4.6), 30.7, -3.3, max(s * 3.3, s * 4.6), 31.25, 3.3, P.lime, LIME, DECO, "WellCoping")
		end
		cylX(w, -4.6, 4.6, 35.4, 0, 0.9, P.darkwood, M.Wood, DECO, "Windlass")
		cylY(w, 0, 22, 35, 0, 0.18, P.canvas, M.Fabric, DECO, "WellRope")
		cylY(w, 0, 20.4, 22, 0, 1.5, P.darkwood, M.WoodPlanks, DECO, "Bucket")
		cylY(w, 0, 0, 0.09, 0, 13, P.water, M.SmoothPlastic, { deco = true, refl = 0.2 }, "Pool")
		cylY(w, 0, 0, 0.05, 0, 15, P.stone, LIME, DECO, "PoolRim")
		local glowPart = box(w, -0.5, 13, -0.5, 0.5, 14, 0.5, P.lit, M.SmoothPlastic, { deco = true, t = 1 }, "WellLight")
		glow(glowPart, 26, 0.8, C(196, 214, 230))
		zones[#zones + 1] = { "L'Araine", -22, 0, -15, 22, 10, 15, GRADE.tunnel, once = true }

		local b = model(c, "Belfry")
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				box(b, min(sx * 4.4, sx * 7), 28, min(sz * 4.4, sz * 7), max(sx * 4.4, sx * 7), 38, max(sz * 4.4, sz * 7), P.lime, LIME, nil, "BelfryPier")
				box(b, min(sx * 4.2, sx * 7.4), 28, min(sz * 4.2, sz * 7.4), max(sx * 4.2, sx * 7.4), 29.2, max(sz * 4.2, sz * 7.4), P.stone, LIME, DECO, "PierBase")
				box(b, min(sx * 5.6, sx * 6.7), 43, min(sz * 5.6, sz * 6.7), max(sx * 5.6, sx * 6.7), 60, max(sz * 5.6, sz * 6.7), P.lime, LIME, DECO, "Quoin")
				box(b, min(sx * 4.2, sx * 5.6), 61.4, min(sz * 4.2, sz * 5.6), max(sx * 4.2, sx * 5.6), 68, max(sz * 4.2, sz * 5.6), P.lime, LIME, nil, "BellPost")
			end
		end
		for _, s in ipairs({ -1, 1 }) do
			archTop(b, "X", -4.4, 4.4, 38, 3.6, min(s * 4.6, s * 6.8), max(s * 4.6, s * 6.8), P.lime, LIME)
			archTop(b, "Z", -4.4, 4.4, 38, 3.6, min(s * 4.6, s * 6.8), max(s * 4.6, s * 6.8), P.lime, LIME)
		end
		box(b, -7, 38, -7, 7, 42, 7, P.lime, LIME, nil, "BelfryBase")
		box(b, -7.8, 42, -7.8, 7.8, 43, 7.8, P.stone, LIME, nil, "Cornice")
		box(b, -6.4, 43, -6.4, 6.4, 60, 6.4, P.brick[1], BRICK, nil, "BelfryShaft")
		box(b, -7.6, 60, -7.6, 7.6, 61.4, 7.6, P.lime, LIME, nil, "Cornice")
		box(b, -3.6, 61.4, -3.6, 3.6, 68, 3.6, P.coal, M.Slate, nil, "BellCage")
		box(b, -6.6, 68, -6.6, 6.6, 69, 6.6, P.stone, LIME, nil, "Cornice")
		helm(b, -6.2, -6.2, 6.2, 6.2, 69, 5, P.slate[1])
		helm(b, -3, -3, 3, 3, 71.5, 17, P.slate[1])
		ball(b, 0, 88.6, 0, 1.6, P.brass, M.Metal, DECO, "Finial")
		cylY(b, 0, 89, 93, 0, 0.3, P.brass, M.Metal, DECO, "Vane")
		box(b, -1.6, 91.4, -0.1, 1.6, 92.2, 0.1, P.brass, M.Metal, DECO, "Vane")
		for _, face in ipairs({ N, S, E, W }) do
			local k = (face == N or face == W) and -6.4 or 6.4
			fbox(b, face, k, -1.7, 1.7, 45, 50, -0.1, 0.16, P.coal, M.Slate, DECO, "Louvre")
			fbox(b, face, k, -2.4, 2.4, 44.2, 44.9, -0.1, 0.4, P.lime, LIME, DECO, "Sill")
			local d0, d1 = min(k, k + (k < 0 and -0.3 or 0.3)), max(k, k + (k < 0 and -0.3 or 0.3))
			if face == N or face == S then
				cylZ(b, 0, 55, d0, d1, 6, GOLD, M.Metal, DECO, "ClockRim")
				cylZ(b, 0, 55, d0 - 0.08, d1 + 0.08, 5.2, P.white, M.SmoothPlastic, DECO, "ClockFace")
			else
				cylX(b, d0, d1, 55, 0, 6, GOLD, M.Metal, DECO, "ClockRim")
				cylX(b, d0 - 0.08, d1 + 0.08, 55, 0, 5.2, P.white, M.SmoothPlastic, DECO, "ClockFace")
			end
			fbox(b, face, k, -0.15, 0.15, 55, 57.2, 0.38, 0.5, P.coal, M.Metal, DECO, "ClockHand")
			fbox(b, face, k, 0, 1.5, 54.85, 55.15, 0.38, 0.5, P.coal, M.Metal, DECO, "ClockHand")
		end

		-- the edge of the world: invisible walls round the footprint
		local lim = folder(root, "MapLimits")
		box(lim, -125, -6, -125, 125, 130, -124, P.stone, M.SmoothPlastic, CLIP, "LimitN")
		box(lim, -125, -6, 124, 125, 130, 125, P.stone, M.SmoothPlastic, CLIP, "LimitS")
		box(lim, -125, -6, -124, -124, 130, 124, P.stone, M.SmoothPlastic, CLIP, "LimitW")
		box(lim, 124, -6, -124, 125, 130, 124, P.stone, M.SmoothPlastic, CLIP, "LimitE")
	end

	for _, team in ipairs(TEAMS) do
		XF = team.xf
		seed = baseSeed
		if team.name == "Blue" then zones = {} end -- same zones, built per team below
		half(team)
	end
	XF = CFrame.new()
	centre()

	---------------------------------------------------------------- what the game reads
	-- TeamSpawns: ApacheMaps puts each team on its own pads. CQBZone: the revolver is locked inside, and LiegeAmbience
	-- takes the interior colour grade from the attributes.
	local pads = folder(root, "TeamSpawns")
	local cqb = folder(root, "CQBZones")
	for _, team in ipairs(TEAMS) do
		XF = team.xf
		for i, s in ipairs(SPAWNS) do
			local p = Instance.new("SpawnLocation")
			p.Size = Vector3.new(4, 1, 4)
			finish(p, pads, team.name .. "_" .. i, team.color, M.SmoothPlastic, { t = 1, nc = true, nq = true, noshadow = true },
				CFrame.new(s[1], 0.5, s[2]) * CFrame.Angles(0, PI, 0))
			p.Neutral = false
			p.TeamColor = BrickColor.new(team.pad)
			p.AllowTeamChangeOnTouch = false
			p.Duration = 0
			stats.parts -= 1
		end
		for _, z in ipairs(zones) do
			if not (z.once and team.name == "Blue") then
				local p = box(cqb, z[2], z[3], z[4], z[5], z[6], z[7], P.lit, M.SmoothPlastic, { deco = true, t = 1 }, z.once and z[1] or z[1] .. " " .. team.name)
				local grade = z[8]
				p:SetAttribute("ZoneName", z[1])
				p:SetAttribute("Tint", grade[1])
				p:SetAttribute("Brightness", grade[2])
				p:SetAttribute("Contrast", grade[3])
				p:SetAttribute("Saturation", grade[4])
				p:AddTag("CQBZone")
				stats.parts -= 1
			end
		end
	end
	XF = CFrame.new()

	---------------------------------------------------------------- standalone preview only: the map lights itself
	if config.scripts then
		local ambience = folder(root, "Ambience")
		ambience:SetAttribute("ManageLighting", true)
		ambience:SetAttribute("Mood", "Dusk")
		ambience:SetAttribute("CycleMinutes", 0)
		ambience:SetAttribute("InteriorGrading", true)
		ambience:SetAttribute("FireFlicker", true)
		local zf = folder(ambience, "InteriorZones")
		for _, z in ipairs(cqb:GetChildren()) do
			local p = z:Clone()
			p:RemoveTag("CQBZone")
			p.Parent = zf
		end
		for _, s in ipairs({ { "ModuleScript", "AmbienceCore", "core" }, { "Script", "LiegeAmbience", "server" }, { "Script", "LiegeAmbienceClient", "client" } }) do
			local scr = Instance.new(s[1])
			scr.Name = s[2]
			if s[3] == "client" then scr.RunContext = Enum.RunContext.Client end
			scr.Source = config.scripts[s[3]]
			scr.Parent = ambience
		end
	end

	return root, stats
end
