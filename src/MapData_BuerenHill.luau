--!strict
-- Bueren Hill (ServerStorage.Maps.BuerenHill) for the M screen: sides, districts, buildings.
-- { kind, x, z, width, depth, label?, hex? }, x and z are centres. The map is point-symmetric, so only Red's half is listed
-- here and Blue's is the same list turned 180 degrees; "house" and "spawn" take the colour of the side they are on.
local HOUSE = { Red = "#4B3633", Blue = "#343A4C" }
local SPAWN = { Red = "#8A3A34", Blue = "#3A4E8A" }
local STREET, YARD, PAVING, STAIR, ALLEY, STONE, WAY, MELEE = "#5E574C", "#5A5048", "#7C7360", "#94866C", "#54493E", "#A79B86", "#8E7D5E", "#5F95A5"

local half: { { any } } = {
	-- ground
	{ "zone", 0, -105, 60, 22, "Spawn", "spawn" },
	{ "zone", -55, -99, 18, 10, nil, YARD },
	{ "zone", 55, -99, 18, 10, nil, YARD },
	{ "zone", -84, -93, 40, 22, "Brewery yard", YARD },
	{ "zone", 84, -93, 40, 22, "Washhouse", YARD },
	{ "zone", -73, -75.5, 78, 13, "Lower street", STREET },
	{ "zone", 73, -72.5, 78, 19, "Lower street", STREET },
	{ "zone", 0, -75.5, 44, 13, "Square", PAVING },
	{ "zone", 0, -57.5, 44, 23, nil, STAIR },
	{ "zone", 0, -42, 44, 8, nil, "#A5967A" }, -- the landing
	{ "zone", 0, -26.5, 44, 23, "Grand stair", STAIR },
	{ "zone", 36, 0, 20, 12, nil, STAIR },
	{ "zone", -39, -42, 10, 54, "Alley", ALLEY },
	{ "zone", -106, -43.5, 12, 51, "Back alley", ALLEY },
	{ "zone", -75, -38, 26, 24, "Court", YARD },
	{ "zone", -73, -7.5, 54, 15, "Wall lane", STREET },
	{ "zone", -106, -9, 12, 18, nil, STREET },
	{ "zone", -40, -10.5, 12, 9, nil, STREET },
	-- garden terraces: the lighter, the higher
	{ "zone", 73, -55.5, 78, 15, "Kitchen garden", "#46532F" },
	{ "zone", 73, -40.5, 78, 15, "Vineyard", "#505E38" },
	{ "zone", 73, -25.5, 78, 15, "Orchard", "#5A6941" },
	{ "zone", 79, -9, 66, 18, nil, "#65754B" },
	{ "zone", 40, -12, 12, 12, nil, "#65754B" },
	-- the edge of the map
	{ "block", 0, -120.5, 92, 9, nil, "house" },
	{ "block", -55, -114.5, 18, 21, nil, "house" },
	{ "block", 55, -114.5, 18, 21, nil, "house" },
	{ "block", -84, -114.5, 40, 21, "Brewery", "house" },
	{ "block", 84, -114.5, 40, 21, "Church", "house" },
	{ "block", -114.5, -103.5, 21, 43, nil, "house" },
	{ "block", 114.5, -103.5, 21, 43, nil, "house" },
	{ "block", -118.5, -41, 13, 82, nil, "house" },
	{ "block", 118.5, -41, 13, 82, nil, "house" },
	-- between the courts and the lower street
	{ "block", -47, -88, 34, 12, nil, "house" },
	{ "block", 47, -88, 34, 12, nil, "house" },
	{ "block", -13, -88, 34, 12, nil, "house" },
	{ "block", 29, -88, 2, 12, nil, "house" },
	-- along the grand stair
	{ "block", -28, -57.5, 12, 23, nil, "house" },
	{ "block", 28, -57.5, 12, 23, nil, "house" },
	{ "block", -28, -26.5, 12, 23, nil, "house" },
	{ "block", 28, -26.5, 12, 23, nil, "house" },
	{ "block", -30, -10.5, 8, 9, nil, "house" },
	{ "block", 30, -10.5, 8, 9, nil, "house" },
	-- the alleys
	{ "block", -81, -59.5, 38, 19, nil, "house" },
	{ "block", -53, -57.5, 18, 23, nil, "house" },
	{ "block", -94, -47, 12, 6, nil, "house" },
	{ "block", -94, -25.5, 12, 21, nil, "house" },
	{ "block", -84, -20.5, 8, 11, nil, "house" },
	{ "block", -58, -21.5, 28, 13, nil, "house" },
	{ "block", 37.5, -57.2, 7, 7.6, nil, "house" },
	-- ways through a building
	{ "landmark", -38, -105, 16, 22, nil, WAY },
	{ "landmark", 38, -105, 16, 22, nil, WAY },
	{ "landmark", 16, -88, 24, 12, "Hall", WAY },
	{ "landmark", -28, -75.5, 12, 13, nil, WAY },
	{ "landmark", 28, -75.5, 12, 13, nil, WAY },
	{ "landmark", -28, -42, 12, 8, nil, WAY },
	{ "landmark", 28, -42, 12, 8, nil, WAY },
	{ "landmark", -94, -40, 12, 8, nil, WAY },
	{ "landmark", -76, -20.5, 8, 11, nil, WAY },
	{ "bridge", -53, -37, 18, 18, "Fencing", MELEE },
	-- the old wall, with the gate beside the stair and the breach at the far end
	{ "wall", 75.5, 0, 39, 3.5, nil, STONE },
	{ "wall", 110, 0, 4, 3.5, nil, STONE },
	{ "wall", 75.5, -3.8, 11, 11.2, nil, STONE },
	-- the tunnel under the stair, and the outline of the cistern it opens into
	{ "bridge", 0, -52.5, 2.5, 23, "Tunnel", MELEE },
	{ "bridge", 6, -42.2, 14.5, 2.5, nil, MELEE },
	{ "bridge", 12, -28, 2.5, 26, nil, MELEE },
	{ "bridge", 0, -14.4, 44, 1.2, nil, MELEE },
	{ "bridge", -21.4, -7.5, 1.2, 15, nil, MELEE },
	{ "bridge", 21.4, -7.5, 1.2, 15, nil, MELEE },
}

local rects: { { any } } = {
	{ "team", 0, -62.5, 250, 125, nil, "#5A2A26" },
	{ "team", 0, 62.5, 250, 125, nil, "#26345A" },
	{ "square", 0, 0, 52, 30, nil, "#B3A17D" }, -- the crest
	{ "landmark", 0, 0, 12.8, 12.8, "Belfry", "#7A4A36" },
}
for side, s in pairs({ Red = 1, Blue = -1 }) do
	for _, r in ipairs(half) do
		local hex = r[7]
		if hex == "house" then hex = HOUSE[side] elseif hex == "spawn" then hex = SPAWN[side] end
		local label = r[6]
		if label == "Spawn" then label = side .. " spawn" end
		table.insert(rects, { r[1], s * r[2], s * r[3], r[4], r[5], label, hex })
	end
end

return {
	title = "Bueren Hill  ·  Duel",
	size = 260,
	legend = { { "team", "RED SIDE", "#8A3A34" }, { "team", "BLUE SIDE", "#3A4E8A" }, { "landmark", "WALK-THROUGH BUILDING", WAY },
		{ "bridge", "NO REVOLVER", MELEE } },
	rects = rects,
	spawns = { { -20, -106 }, { 20, 106 } },
}
