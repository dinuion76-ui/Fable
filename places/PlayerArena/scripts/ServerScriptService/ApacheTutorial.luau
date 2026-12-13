-- First-join tutorial (server). Each player gets a private copy of ServerStorage.TutorialYard far from the map, goes through the
-- steps in Apache.TutorialSteps, and is then put on one of their team's pads. Started by ApacheServer (TUTORIAL on the title
-- screen, or the mod panel). While it runs the player has the attribute InTutorial: no coins, XP, stats or missions, nobody else
-- can hurt them, and the lessons never knock them out.
-- ApacheEconomy.onTutorial tells this module what the player does; the sparring partner is a normal gang enemy whose brain
-- sleeps while it has the attribute "Drill" (think() in ApacheServer), so here it only swings on cue.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Apache = ReplicatedStorage:WaitForChild("Apache")
local Script = require(Apache:WaitForChild("TutorialSteps"))
local Remotes = Apache:WaitForChild("Remotes")
local Remote = Remotes:WaitForChild("Tutorial") :: RemoteEvent

local LEAD = 0.95 -- warning before a drill swing (the ring on screen closes in this time)
local FIGHT = 10 -- seconds since the last hit given or taken before the tutorial can be replayed
local SLOT0, PITCH, COLS = Vector3.new(6000, 0, 0), 700, 8 -- yards sit beyond streaming range of the map and each other

local T = {}
local api: any = nil -- what ApacheServer lends: spawn, setMode, swing, economy, maps
local sessions: { [Player]: any } = {}
local slots: { [number]: boolean } = {}
local home = workspace:FindFirstChild("ApacheTutorial") or Instance.new("Folder")
home.Name = "ApacheTutorial"
home.Parent = workspace

---------------------------------------------------------------- helpers
local function alive(s): boolean return not s.skipped and not s.gone end
local function body(s): (Model?, Humanoid?, BasePart?)
	local char = s.player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if char and hum and root and hum.Health > 0 then return char, hum, root end
	return nil, nil, nil
end
-- waits for pred() to hold; false if the player skipped or left, or the time ran out
local function waitFor(s, pred: () -> any, limit: number?): boolean
	local t0 = os.clock()
	while alive(s) do
		if pred() then return true end
		if limit and os.clock() - t0 > limit then return false end
		task.wait(0.05)
	end
	return false
end
local function pause(s, t: number) waitFor(s, function() return false end, t) end
local function tell(s, msg) if not s.gone then Remote:FireClient(s.player, msg) end end
local function at(s, mark: string): Vector3 return s.origin + s.yard:GetAttribute(mark) end
local function bump(s)
	s.count += 1
	tell(s, { kind = "Count", n = s.count })
end
local function heal(s)
	local _, hum = body(s)
	if hum then hum.Health = hum.MaxHealth end
end
-- puts the player down at a spot in the yard, looking down it (-Z)
local function put(s, pos: Vector3)
	local char = body(s)
	if not char then return end
	char:PivotTo(CFrame.new(pos))
	s.spot = pos
end

---------------------------------------------------------------- shooting dummies: a post, a stuffed sack and a head with a target
local function makeDummy(s, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "Range Dummy"
	local function part(name: string, size: Vector3, off: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.Material = name, size, color, mat
		p.Anchored, p.CanTouch = true, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape then p.Shape = shape end
		p.CFrame = CFrame.new(pos) * off
		p.Parent = m
		return p
	end
	local wood, sack, red = Color3.fromRGB(92, 62, 40), Color3.fromRGB(196, 178, 140), Color3.fromRGB(190, 36, 44)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	part("Post", Vector3.new(2.6, 0.5, 0.5), CFrame.new(0, 1.3, 0) * upright, wood, Enum.Material.Wood, Enum.PartType.Cylinder)
	part("Arms", Vector3.new(4.2, 0.4, 0.4), CFrame.new(0, 4.1, 0), wood, Enum.Material.Wood)
	part("Torso", Vector3.new(2.6, 2.1, 2.1), CFrame.new(0, 3.5, 0) * upright, sack, Enum.Material.Fabric, Enum.PartType.Cylinder)
	part("Head", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 5.6, 0), sack, Enum.Material.Fabric, Enum.PartType.Ball)
	local lay = CFrame.Angles(0, math.pi / 2, 0)
	for i, r in ipairs({ { 1.7, red }, { 1.1, Color3.fromRGB(236, 230, 214) }, { 0.5, red } }) do
		local d = part("Target", Vector3.new(0.1, r[1], r[1]), CFrame.new(0, 3.7, 1.02 + i * 0.04) * lay, r[2], Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		d.CanCollide, d.CastShadow = false, false
	end
	local root = part("HumanoidRootPart", Vector3.new(2, 2, 1), CFrame.new(0, 3, 0), wood, Enum.Material.Wood)
	root.Transparency, root.CanCollide, root.CanQuery = 1, false, false
	local hum = Instance.new("Humanoid")
	hum.RequiresNeck, hum.BreakJointsOnDeath, hum.EvaluateStateMachine = false, false, false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.MaxHealth, hum.Health = 10, 10 -- one hit
	hum.Parent = m
	m.PrimaryPart = root
	m.WorldPivot = CFrame.new(pos)
	m.Parent = s.live
	-- swings up out of the ground; falls over backwards when it's hit
	local function swing(a0: number, a1: number, t: number)
		task.spawn(function()
			local t0 = os.clock()
			while m.Parent do
				local k = math.min((os.clock() - t0) / t, 1)
				local e = 1 - (1 - k) ^ 3
				m:PivotTo(CFrame.new(pos) * CFrame.Angles(math.rad(a0 + (a1 - a0) * e), 0, 0))
				if k >= 1 then break end
				task.wait()
			end
		end)
	end
	swing(-92, 0, 0.45)
	return { model = m, hum = hum, fall = function() swing(0, -92, 0.35) end }
end

---------------------------------------------------------------- the sparring partner
local function dropPartner(s)
	if s.npc then api.drop(s.npc, s.marker) end
	s.npc, s.brain, s.marker = nil, nil, nil
end
local function partner(s, kind: string, yaw: number)
	dropPartner(s)
	local m = Instance.new("Part")
	m.Name = kind
	m.Anchored, m.CanCollide, m.CanQuery, m.CanTouch, m.Transparency, m.Size = true, false, false, false, 1, Vector3.one
	m.Position = at(s, "Ring") + Vector3.new(0, 3, 0)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("ModSpawn", true) -- no bounty, no respawn
	m:SetAttribute("Yaw", yaw)
	m.Parent = s.live
	local npc, brain = api.spawn(m, s.live)
	if not npc then error("couldn't spawn " .. kind) end
	npc:SetAttribute("Drill", true)
	brain.hum.MaxHealth, brain.hum.Health = 500, 500
	s.npc, s.brain, s.marker, s.face = npc, brain, m, false
	return npc
end
-- keeps the partner turned toward the player (s.face) and topped up
task.spawn(function()
	while true do
		task.wait(0.1)
		for _, s in pairs(sessions) do
			local b = s.brain
			if not (b and s.npc and s.npc.Parent and s.npc:GetAttribute("Drill")) then continue end
			if b.hum.Health > 0 then b.hum.Health = b.hum.MaxHealth end
			local _, _, root = body(s)
			if s.face and root then
				local flat = Vector3.new(root.Position.X - b.root.Position.X, 0, root.Position.Z - b.root.Position.Z)
				if flat.Magnitude > 0.1 then
					b.hum.AutoRotate = false
					b.align.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
					b.align.Enabled = true
				end
				if s.follow then -- each punch shoves him back: he steps in again so the next one can land
					b.hum.WalkSpeed = 14
					b.hum:MoveTo(flat.Magnitude > 4.5 and flat.Magnitude < 20 and root.Position or b.root.Position)
				end
			else
				b.align.Enabled = false
			end
		end
	end
end)
-- he walks up to you and swings on cue; judge() decides after each swing whether it counted
local function drill(s, mode: string, goal: number, judge: () -> ())
	local npc, b = s.npc, s.brain
	s.face = true
	api.setMode(npc, mode)
	pause(s, 1)
	while alive(s) and s.count < goal and npc.Parent do
		local char, _, root = body(s)
		local gap = root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(b.root.Position.X, 0, b.root.Position.Z)).Magnitude
		if not (char and root and gap) or char:GetAttribute("ApacheMode") ~= mode then
			b.hum:MoveTo(b.root.Position) -- waits until you hold the right weapon
			task.wait(0.15)
		elseif gap > (mode == "Knuckles" and 4.5 or 5.5) then
			b.hum.WalkSpeed = 13
			b.hum:MoveTo(root.Position)
			task.wait(0.1)
		else
			b.hum:MoveTo(b.root.Position)
			s.hurt, s.slipAt, s.slipped, s.guarded = false, nil, false, false
			tell(s, { kind = "Swing", lead = LEAD })
			local t0 = os.clock()
			local swung, was = false, char:GetAttribute("Dodging") == true
			while alive(s) and os.clock() - t0 < LEAD + 0.3 do
				if not swung and os.clock() - t0 >= LEAD then swung = true; api.swing(npc, b, mode) end
				local now = char:GetAttribute("Dodging") == true
				if now and not was then s.slipAt = os.clock() - t0 end -- the latest weave started during this swing
				was = now
				task.wait(0.03)
			end
			if alive(s) then judge() end
			heal(s)
			pause(s, s.count >= goal and 0 or 1.1)
		end
	end
end

---------------------------------------------------------------- the steps: setup returns what to point at, play waits until it's done
local STEP: { [string]: { setup: (any) -> any, play: (any, number) -> () } } = {}
STEP.Move = {
	setup = function(s) return at(s, "Lantern") end,
	play = function(s)
		local goal = at(s, "Lantern")
		waitFor(s, function()
			local _, _, root = body(s)
			return root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(goal.X, 0, goal.Z)).Magnitude < 5
		end)
	end,
}
STEP.Dash = {
	setup = function(s) s.dashed = false return nil end,
	play = function(s) waitFor(s, function() return s.dashed end) end,
}
STEP.Vault = {
	setup = function(s) return at(s, "Line") end,
	play = function(s)
		local z = s.origin.Z + s.yard:GetAttribute("WallZ")
		waitFor(s, function()
			local _, _, root = body(s)
			return root and root.Position.Z < z
		end)
		s.spot = at(s, "Line") + Vector3.new(0, 3, 0)
	end,
}
STEP.Gun = {
	setup = function(s)
		s.dummies = {}
		for i = 1, 3 do
			local function stand()
				local d = makeDummy(s, at(s, "Dummy" .. i))
				s.dummies[i] = d
				local down = false
				d.hum.HealthChanged:Connect(function(h) -- (Died needs the Humanoid's state machine, which is off here)
					if down or h > 0 then return end
					down = true
					task.wait() -- the Kill report for this shot lands first
					d.fall()
					if s.killMode == "Gun" then
						bump(s)
					else
						tell(s, { kind = "Miss", why = "gunonly" })
						task.delay(1.2, function() if alive(s) and s.live.Parent then d.model:Destroy(); stand() end end)
					end
				end)
			end
			stand()
		end
		return "Live" -- an arrow over everyone standing in this player's Live folder
	end,
	play = function(s, goal)
		waitFor(s, function() return s.count >= goal end)
		local list = s.dummies
		task.delay(1.5, function() for _, d in pairs(list) do d.model:Destroy() end end)
	end,
}
STEP.Backstab = {
	setup = function(s) partner(s, "Cutthroat", 0) return "Live" end, -- his back to whoever walks up the yard
	play = function(s, goal)
		local back = false
		s.on = function(ev, _, ctx)
			if ctx and ctx.dot then return end -- a tick of bleeding, not a hit
			if ev == "Backstab" then
				back = true
				if s.count < goal then bump(s) end
			elseif ev == "Damage" then
				-- Damage comes just before Backstab for the same hit
				back = false
				task.defer(function() if not back and s.count < goal then tell(s, { kind = "Miss", why = "front" }) end end)
			end
		end
		waitFor(s, function() return s.count >= goal end)
	end,
}
STEP.Weave = {
	setup = function(s)
		if not (s.npc and s.npc.Parent) then partner(s, "Cutthroat", math.pi) end
		return "Live"
	end,
	play = function(s, goal)
		s.on = function(ev)
			if ev == "Dodge" then s.slipped = true elseif ev == "DamageTaken" then s.hurt = true end
		end
		drill(s, "Knife", goal, function()
			-- a weave can also carry you out of his reach: that counts when it was timed to the swing
			if s.slipped or (s.slipAt and not s.hurt and s.slipAt > LEAD - 0.45) then
				bump(s)
			else
				tell(s, { kind = "Miss", why = s.slipAt and "early" or "late" })
			end
		end)
	end,
}
STEP.Combo = {
	setup = function(s)
		partner(s, "Bruiser", math.pi)
		s.face = true
		return "Live"
	end,
	play = function(s, goal)
		s.on = function(ev) if ev == "Finisher" and s.count < goal then bump(s) end end
		s.follow = true
		waitFor(s, function() return s.count >= goal end)
		s.follow = false
	end,
}
STEP.Guard = {
	setup = function(s)
		if not (s.npc and s.npc.Parent) then partner(s, "Bruiser", math.pi) end
		return "Live"
	end,
	play = function(s, goal)
		s.on = function(ev)
			if ev == "Block" or ev == "Parry" then s.guarded = true elseif ev == "DamageTaken" then s.hurt = true end
		end
		drill(s, "Knuckles", goal, function()
			if s.guarded then bump(s) elseif s.hurt then tell(s, { kind = "Miss", why = "guard" }) end
		end)
	end,
}
STEP.Duel = {
	setup = function(s)
		if not (s.npc and s.npc.Parent) then partner(s, "Bruiser", math.pi) end
		local b = s.brain
		b.hum.MaxHealth, b.hum.Health = 100, 100
		s.npc:SetAttribute("Drill", nil) -- his own brain takes over
		return "Live"
	end,
	play = function(s, goal)
		local b = s.brain
		waitFor(s, function() return b.hum.Health <= 0 or not s.npc.Parent end)
		if alive(s) and s.count < goal then bump(s) end
	end,
}

---------------------------------------------------------------- a session
local function course(s)
	local player: Player = s.player
	s.yard = ServerStorage.TutorialYard:Clone()
	s.yard.Name = "Yard_" .. player.UserId
	s.yard:PivotTo(CFrame.new(s.origin))
	s.yard.Parent = home
	s.yard:AddPersistentPlayer(player) -- streamed to this player, all of it
	s.live = Instance.new("Folder")
	s.live.Name = "Live_" .. player.UserId
	s.live.Parent = home
	s.spot = at(s, "Spawn")
	if not waitFor(s, function() return body(s) end, 15) then return end
	local _, _, root = body(s)
	;(root :: BasePart).Anchored = true -- until the yard has reached the client
	put(s, s.spot)
	tell(s, { kind = "Begin", at = s.spot })
	waitFor(s, function() return s.ready end, 10)
	if root.Parent then root.Anchored = false end
	-- "Reset Character" mid-lesson: back to the yard, not to the arena
	table.insert(s.conns, player.CharacterAdded:Connect(function(char)
		char:WaitForChild("HumanoidRootPart", 5)
		task.wait(0.15)
		if alive(s) then put(s, s.spot) end
	end))
	pause(s, 0.8)

	local list = {}
	for _, st in ipairs(Script.Steps) do if not (s.touch and st.Keys) then table.insert(list, st) end end
	for i, st in ipairs(list) do
		if not alive(s) then return end
		s.count, s.on, s.killMode = 0, nil, nil
		heal(s)
		local def = STEP[st.Id]
		local target = def.setup(s)
		tell(s, { kind = "Step", id = st.Id, i = i, total = #list, target = target })
		def.play(s, st.Goal)
		s.on = nil
		if not alive(s) then return end
		tell(s, { kind = "Good", i = i })
		pause(s, st.Id == "Duel" and 1.6 or 1.1)
	end
	if not alive(s) then return end
	heal(s)
	tell(s, { kind = "Done" })
	pause(s, 8) -- time to read it; holding Enter goes at once
end
local function leave(s)
	local player: Player = s.player
	if not s.gone then
		api.economy.setTutorialDone(player, true)
		tell(s, { kind = "Leave" })
		task.wait(0.6) -- the client's fade to black
	end
	for _, c in ipairs(s.conns) do c:Disconnect() end
	if not s.gone then
		heal(s)
		local _, _, root = body(s)
		if root then root.Anchored = false end
		api.maps.place(player)
		player:SetAttribute("InTutorial", nil)
	end
	dropPartner(s)
	if s.live then s.live:Destroy() end
	if s.yard then s.yard:Destroy() end
	slots[s.slot] = nil
	sessions[player] = nil
end

-- puts a player through the tutorial; false if it can't (already in it, or the yard is missing)
function T.start(player: Player): boolean
	if sessions[player] or not api or not ServerStorage:FindFirstChild("TutorialYard") then return false end
	local slot = 0
	while slots[slot] do slot += 1 end
	slots[slot] = true
	local s = { player = player, slot = slot, origin = SLOT0 + Vector3.new(slot % COLS, 0, slot // COLS) * PITCH, conns = {}, count = 0 }
	sessions[player] = s
	player:SetAttribute("InTutorial", true)
	task.spawn(function()
		local ok, err = pcall(course, s)
		if not ok then warn("[ApacheTutorial] " .. tostring(err)) end -- whatever happened, they get to play
		leave(s)
	end)
	return true
end

function T.init(lent: any)
	api = lent
	api.economy.onTutorial = function(player: Player, ev: string, n: number?, ctx: any)
		local s = sessions[player]
		if not s then return end
		if ev == "Kill" then s.killMode = ctx and ctx.mode end
		if s.on then s.on(ev, n, ctx) end
	end
	Remote.OnServerEvent:Connect(function(player, what, arg)
		local s = sessions[player]
		if what == "Replay" then -- from the journal. Not in a fight: it would be a way out of one
			if s or player:GetAttribute("InMenu") or workspace:GetAttribute("MapChanging") then return end
			local _, hum = body({ player = player })
			if not hum or os.clock() - api.foughtAt(player) < FIGHT or not T.start(player) then Remote:FireClient(player, { kind = "NoReplay" }) end
			return
		end
		if not s then return end
		if what == "Ready" then s.touch, s.ready = arg == true, true elseif what == "Skip" then s.skipped = true end
	end)
	;(Remotes:WaitForChild("Move") :: RemoteEvent).OnServerEvent:Connect(function(player, kind)
		local s = sessions[player]
		if s and kind == "Dash" then s.dashed = true end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local s = sessions[player]
		if s then s.gone = true end
	end)
end

return T
