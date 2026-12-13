-- The journal's WEAPONS page (built by ApacheJournal): pick a weapon, read what it's for, and watch each move in a little
-- scene. The words and numbers are in Apache.WeaponGuide, the poses are the game's own (Apache.Poses).
-- A scene is a ViewportFrame with two fighters: you, in your own avatar and weapon skin, and a rival. Nothing is simulated:
-- every frame works out where each part goes at time t from the tracks in SCENES. Hits, numbers and tags are brush strokes
-- and text drawn over the picture. It only runs while the page is open.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPack = game:GetService("StarterPack")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config")) :: any
local Keys = require(Apache:WaitForChild("Keybinds")) :: any
local Poses = require(Apache:WaitForChild("Poses")) :: any
local Guide = require(Apache:WaitForChild("WeaponGuide")) :: any

local rad = math.rad
local hex = Color3.fromHex
local ENSO, STROKE, GLOW = "rbxassetid://123220881648275", "rbxassetid://101997380521729", "rbxassetid://119845067831675"
local C = { bone = hex("#F0EBE1"), crimson = hex("#D21F3C"), hot = hex("#FF5A6E"), brass = hex("#C9A24A"), denim = hex("#8DB0DA"), black = hex("#060607"), ink = hex("#0B0B0D") }
local ACCENT = { Gun = C.crimson, Knife = C.denim, Knuckles = C.brass }
local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local MID = Vector2.new(0.5, 0.5)
local FOV, SLOW = 30, 1.35 -- SLOW: swings play this much slower than in the game, so you can read them
local TAN = math.tan(rad(FOV / 2))

---------------------------------------------------------------- tracks
local function smooth(u: number): number return u * u * (3 - 2 * u) end
local EASE = { l = function(u) return u end, s = smooth, o = function(u) return 1 - (1 - u) ^ 3 end, i = function(u) return u * u end }
-- keys = { { time, value, ease into it } }
local function sample(keys, t: number, default: number): number
	if not keys or #keys == 0 then return default end
	if t <= keys[1][1] then return keys[1][2] end
	for i = 2, #keys do
		local k = keys[i]
		if t < k[1] then
			local p = keys[i - 1]
			return p[2] + (k[2] - p[2]) * EASE[k[3] or "s"]((t - p[1]) / (k[1] - p[1]))
		end
	end
	return keys[#keys][2]
end
local function mixArm(a, b, u: number)
	local r = {}
	for i = 1, 4 do r[i] = (a[i] or 0) + ((b[i] or 0) - (a[i] or 0)) * u end
	return r
end
local function mixPose(a, b, u: number)
	return { RA = mixArm(a.RA, b.RA, u), LA = mixArm(a.LA, b.LA, u), Torso = (a.Torso or 0) + ((b.Torso or 0) - (a.Torso or 0)) * u, Lean = (a.Lean or 0) + ((b.Lean or 0) - (a.Lean or 0)) * u }
end
local function samplePose(keys, t: number)
	if t <= keys[1][1] then return keys[1][2] end
	for i = 2, #keys do
		local k = keys[i]
		if t < k[1] then return mixPose(keys[i - 1][2], k[2], smooth((t - keys[i - 1][1]) / (k[1] - keys[i - 1][1]))) end
	end
	return keys[#keys][2]
end

---------------------------------------------------------------- scenes
-- extra poses for the rival
local IDLE = { RA = { 4, 0, 6 }, LA = { 4, 0, -6 }, Torso = 0, Lean = 0 }
local FLINCH = { RA = { 34, -8, 20 }, LA = { 30, 8, -20 }, Torso = 16, Lean = -16 }
local FLY = { RA = { 70, 0, 26 }, LA = { 70, 0, -26 }, Torso = 0, Lean = -22 }
local DAZED = { RA = { 14, 0, 4 }, LA = { 14, 0, -4 }, Torso = 8, Lean = 22 }

-- one fighter's script. pose = full poses over time; every other field is a number over time:
-- x (along the stage), z (toward you), y (off the ground), yaw (0 = faces right, 180 = left), fall (1 = flat on the back)
local function actor(x: number, yaw: number, mode: string?): any
	local hold = mode and Poses.Hold[mode] or IDLE
	local a: any = { pose = { { 0, hold } }, x = { { 0, x } }, z = {}, y = {}, yaw = { { 0, yaw } }, fall = {}, cyl = {}, hold = hold, modes = { { 0, mode } }, kick = {} }
	function a.to(t0: number, t1: number, nx: number, ease: string?, nz: number?)
		table.insert(a.x, { t0, a.x[#a.x][2] }); table.insert(a.x, { t1, nx, ease })
		if nz then table.insert(a.z, { t0, #a.z > 0 and a.z[#a.z][2] or 0 }); table.insert(a.z, { t1, nz, ease }) end
		return a
	end
	function a.pos(t: number, pose: any, blend: number?) -- go to this pose, arriving at t
		local last = a.pose[#a.pose]
		local from = math.max(t - (blend or 0.12), last[1])
		if from > last[1] then table.insert(a.pose, { from, last[2] }) end
		table.insert(a.pose, { t, pose })
		return a
	end
	function a.mode(t: number, m: string)
		table.insert(a.modes, { t, m })
		a.hold = Poses.Hold[m]
		a.pos(t + 0.16, a.hold, 0.16)
		return a
	end
	function a.steps(at: number, steps: any, slow: number) -- plays the game's keyframes over the hold pose
		table.insert(a.pose, { math.max(at, a.pose[#a.pose][1] + 0.001), a.pose[#a.pose][2] })
		for _, s in ipairs(steps) do
			at += s[1] * slow
			local p = table.clone(a.hold)
			for k, v in pairs(s[2]) do p[k] = v end
			table.insert(a.pose, { at, p })
		end
		return a
	end
	function a.swing(t: number, m: string, n: number) -- a swing that connects at time t
		local steps = m == "Gun" and Poses.Actions.Gun or Poses.Actions[m][n]
		return a.steps(m == "Gun" and t or t - (steps[1][1] + steps[2][1] * 0.75) * SLOW, steps, SLOW)
	end
	return a
end
-- a scene: you (A), the rival (B), the camera { from, to }, and what is drawn at which moment
local function scene(len: number, A, B, cam, at, extra)
	local s = extra or {}
	s.len, s.A, s.B, s.cam, s.at = len, A, B, cam, at
	table.sort(at, function(p, q) return p[1] < q[1] end)
	return s
end
local CAM = { Vector3.new(0, 4.2, 13.5), Vector3.new(0, 3.2, 0) } -- shows about 7 studs either side of the middle
local L, R = 180, 0 -- facing left / right
local KNIFE, FIST, GUN = Config.Modes.Knife, Config.Modes.Knuckles, Config.Modes.Gun
local BACK = KNIFE.Damage * KNIFE.BackstabMultiplier

local SCENES: { [string]: () -> any } = {}
-- you fire at these moments, he keeps coming
local function shots(A, B, times: { number }, head: boolean)
	local at = {}
	A.cyl = { { 0, 0 } }
	for i, t in ipairs(times) do
		A.swing(t, "Gun", 1)
		table.insert(A.kick, t)
		table.insert(A.cyl, { t + 0.1, (i - 1) * -60 }); table.insert(A.cyl, { t + 0.24, i * -60, "o" })
		B.pos(t + 0.09, FLINCH, 0.07).pos(t + 0.42, B.hold, 0.25)
		table.insert(at, { t - 0.02, function(S) S.press() end })
		table.insert(at, { t, function(S) S.shot(head) end })
		table.insert(at, { t + 0.05, function(S) S.hit("B", head and math.floor(GUN.Damage * GUN.HeadshotMultiplier) or GUN.Damage, head) end })
	end
	return at
end
SCENES.Shoot = function()
	local A, B = actor(-5.2, R, "Gun"), actor(6, L, "Knuckles")
	B.to(0.3, 2.9, 4.2, "l")
	return scene(3.7, A, B, CAM, shots(A, B, { 0.9, 1.6, 2.3 }, false))
end
SCENES.Head = function()
	local A, B = actor(-5.2, R, "Gun"), actor(4, L, "Knuckles")
	local at = shots(A, B, { 0.9, 1.7, 2.5 }, true)
	B.fall = { { 2.55, 0 }, { 3.05, 1, "i" } }
	B.pose[#B.pose][2] = IDLE
	return scene(4.1, A, B, CAM, at)
end
SCENES.Close = function()
	local A, B = actor(-3.6, R, "Gun"), actor(9.5, L, "Knuckles")
	B.to(0.3, 1.5, 1.9, "l")
	A.mode(1.05, "Knife").swing(2.1, "Knife", 1).to(1.95, 2.15, -2.6, "o")
	B.pos(2.2, FLINCH, 0.08).pos(2.6, B.hold, 0.25)
	A.swing(2.75, "Knife", 2)
	B.pos(2.85, FLINCH, 0.08).pos(3.2, B.hold, 0.25)
	return scene(3.9, A, B, CAM, {
		{ 0.95, function(S) S.tag("A", "REVOLVER LOCKED", C.hot) end },
		{ 2.1, function(S) S.slash("B"); S.hit("B", KNIFE.Damage, false) end },
		{ 2.75, function(S) S.slash("B"); S.hit("B", KNIFE.Damage, false) end },
	})
end
SCENES.Reload = function()
	local A = actor(0, R, "Gun")
	A.steps(0.7, Poses.Reload, 1)
	A.cyl = { { 1.1, 0 }, { 1.4, -120 }, { 1.6, -120 }, { 1.9, -240 }, { 2.1, -360 } }
	return scene(3.2, A, nil, { Vector3.new(4.6, 4.9, 8.6), Vector3.new(0.8, 3.7, 0) }, {
		{ 0.66, function(S) S.press() end },
		{ 0.8, function(S) S.tag("A", "RELOADING", C.bone) end },
		{ 2.3, function(S) S.tag("A", "READY", C.brass) end },
	})
end
SCENES.Slash = function()
	local A, B, at = actor(-6.5, R, "Knife"), actor(2.4, L, "Knuckles"), {}
	A.to(0.2, 0.8, -3.4)
	for i, t in ipairs({ 1.1, 1.75, 2.4 }) do
		A.swing(t, "Knife", i).to(t - 0.12, t + 0.06, -3.4 + i * 0.45, "o")
		B.pos(t + 0.09, FLINCH, 0.07).pos(t + 0.42, B.hold, 0.25)
		table.insert(at, { t - 0.12, function(S) S.press() end })
		table.insert(at, { t, function(S) S.slash("B"); S.hit("B", KNIFE.Damage, false) end })
	end
	return scene(3.5, A, B, CAM, at)
end
SCENES.Backstab = function()
	local A, B = actor(-8, R, "Knife"), actor(0.6, R, "Knuckles")
	A.to(0.1, 1.2, -3).swing(1.5, "Knife", 1).to(1.38, 1.56, -2.2, "o").to(2.4, 4.6, 1.6, "l")
	B.pos(1.6, FLINCH, 0.08).pos(2.0, IDLE, 0.3).to(1.9, 4.6, 5.2, "l")
	local at = {
		{ 1.36, function(S) S.press() end },
		{ 1.5, function(S) S.slash("B", true); S.hit("B", BACK, true) end },
	}
	local b = KNIFE.Bleed
	if b then
		table.insert(at, { 1.95, function(S) S.tag("B", "BLEEDING", C.hot) end })
		local ticks = math.floor(b.Time / b.Tick + 0.5)
		for i = 1, ticks do table.insert(at, { 1.5 + i * b.Tick, function(S) S.hit("B", b.Damage / ticks, false); S.drop("B") end }) end
		for i = 1, 8 do table.insert(at, { 1.9 + i * 0.3, function(S) S.drop("B") end }) end
	end
	return scene(5, A, B, CAM, at)
end
SCENES.Weave = function()
	local A, B = actor(-2.6, R, "Knife"), actor(2.2, L, "Knife")
	local answer = KNIFE.RiposteTime ~= nil
	B.swing(1.1, "Knife", 1).to(0.95, 1.15, 0.9, "o").pos(1.95, FLINCH, 0.08).pos(2.5, B.hold, 0.3)
	A.to(0.86, 1.14, -2.4, "o", 2.6).pos(1.02, { RA = { 40, -10, 10 }, LA = { 30, -20, -10 }, Torso = -24, Lean = 18 }, 0.14).pos(1.4, A.hold, 0.2)
	A.yaw = { { 0, 0 }, { 1.1, 0 }, { 1.35, 28 } }
	A.swing(1.85, "Knife", 2).to(1.74, 1.9, -1.9, "o", 1.9)
	local at = {
		{ 0.84, function(S) S.press() end },
		{ 1.08, function(S) S.tag("A", "MISSED", C.denim) end },
		{ 1.85, function(S) S.slash("B", true); S.hit("B", answer and BACK or KNIFE.Damage, answer) end },
	}
	if answer then table.insert(at, { 2.1, function(S) S.tag("B", "COUNTS AS A BACKSTAB", C.hot) end }) end
	return scene(3.6, A, B, CAM, at)
end
SCENES.Rush = function()
	local A, B = actor(-4.6, R, "Knife"), actor(1, L, "Knuckles")
	A.to(0.2, 0.7, -2.8).swing(1, "Knife", 3).to(0.88, 1.06, -2.1, "o").to(1.65, 2.75, -13, "i")
	A.yaw = { { 0, 0 }, { 1.5, 0 }, { 1.7, 180 } }
	B.pos(1.1, FLINCH, 0.08)
	B.fall = { { 1.05, 0 }, { 1.5, 1, "i" } }
	B.pos(1.6, IDLE, 0.35)
	local function streak(S) S.streak("A") end
	return scene(3.4, A, B, CAM, {
		{ 0.88, function(S) S.press() end },
		{ 1, function(S) S.slash("B", true); S.hit("B", KNIFE.Damage, true) end },
		{ 1.45, function(S) S.tag("A", KNIFE.KillRush and "BLADE RUSH" or "DOWN", C.denim) end },
		{ 1.95, streak }, { 2.1, streak }, { 2.25, streak },
	}, { hpB = KNIFE.Damage })
end
-- two punches that hold him, a third that throws him (as far as `wall`, or into the open)
local function combo(A, B, at, t0: number, wall: number?): number
	for i, t in ipairs({ t0, t0 + 0.5, t0 + 1.1 }) do
		A.swing(t, "Knuckles", i)
		table.insert(at, { t - 0.14, function(S) S.press() end })
		table.insert(at, { t, function(S) S.ring("B", i == 3); S.hit("B", i == 3 and FIST.FinisherDamage or FIST.Damage, i == 3) end })
		if i < 3 then B.pos(t + 0.09, FLINCH, 0.07).pos(t + 0.34, B.hold, 0.2) end
	end
	local t = t0 + 1.1
	B.pos(t + 0.1, FLY, 0.1).to(t, t + (wall and 0.22 or 0.55), wall or 5.4, "o")
	B.y = { { t, 0 }, { t + (wall and 0.12 or 0.22), 0.9, "o" }, { t + (wall and 0.3 or 0.55), 0, "i" } }
	return t
end
SCENES.Combo = function()
	local A, B, at = actor(-3.8, R, "Knuckles"), actor(1, L, "Knife"), {}
	A.to(0.2, 0.7, -2.3)
	local t = combo(A, B, at, 1)
	A.to(t - 0.1, t + 0.1, -1.6, "o")
	B.pos(t + 1, B.hold, 0.4)
	return scene(3.9, A, B, CAM, at)
end
SCENES.Slam = function()
	local A, B, at = actor(-2.6, R, "Knuckles"), actor(2.2, L, "Knife"), {}
	A.to(0.2, 0.7, -1.1)
	local t = combo(A, B, at, 1, 5.3)
	A.to(t + 0.35, t + 0.8, 2).swing(t + 1.1, "Knuckles", 1)
	B.pos(t + 0.5, DAZED, 0.25).pos(t + 1.2, FLINCH, 0.08).pos(t + 1.6, DAZED, 0.3)
	table.insert(at, { t + 0.2, function(S) S.slam(); S.tag("B", "STUNNED", C.brass) end })
	table.insert(at, { t + 0.98, function(S) S.press() end })
	table.insert(at, { t + 1.1, function(S) S.ring("B", false); S.hit("B", FIST.Damage, false) end })
	return scene(4.3, A, B, CAM, at, { wall = 6.4 })
end
SCENES.Block = function()
	local A, B = actor(-1.9, R, "Knuckles"), actor(5, L, "Knuckles")
	A.pos(0.8, Poses.Hold.Block, 0.2).pos(3.1, A.hold, 0.25)
	A.to(1.2, 1.4, -2.2, "o").to(1.75, 1.95, -2.5, "o").to(2.4, 2.6, -3.2, "o")
	B.to(0.2, 0.8, 1.6)
	local at = { { 0.62, function(S) S.press(2.3) end } }
	for i, t in ipairs({ 1.2, 1.75, 2.4 }) do
		B.swing(t, "Knuckles", i)
		table.insert(at, { t, function(S)
			S.ring("A", false, C.bone)
			S.hit("A", math.floor((i == 3 and FIST.FinisherDamage or FIST.Damage) * Config.Defense.BlockMelee), false)
			if i == 1 then S.tag("A", "BLOCKED", C.brass) end
		end })
	end
	return scene(3.7, A, B, CAM, at, { barA = true })
end
SCENES.Parry = function()
	local A, B = actor(-1.9, R, "Knuckles"), actor(5, L, "Knuckles")
	B.to(0.2, 0.8, 1.6).swing(1.35, "Knuckles", 1).to(1.36, 1.6, 2.5, "o")
	B.pos(1.75, FLINCH, 0.1).pos(2.0, DAZED, 0.2).pos(2.25, FLINCH, 0.08).pos(2.9, B.hold, 0.4)
	A.pos(1.3, Poses.Hold.Block, 0.12).pos(1.7, A.hold, 0.15).to(1.75, 1.95, -0.6, "o").swing(2.15, "Knuckles", 1)
	return scene(3.6, A, B, CAM, {
		{ 1.17, function(S) S.press() end },
		{ 1.35, function(S) S.ring("A", true, C.bone); S.tag("A", "PARRIED", C.brass) end },
		{ 1.6, function(S) S.tag("B", "STAGGERED", C.hot) end },
		{ 2.15, function(S) S.ring("B", false); S.hit("B", FIST.Damage, false) end },
	}, { barA = true })
end

---------------------------------------------------------------- fighters
local LIMBS = { "Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
-- weapon part angles per mode: the same as PART_TARGETS in ApacheClient
local PARTS = { Gun = { Blade = -178, Trigger = 0, Hammer = 28, Knuckles = 0 }, Knife = { Blade = 0, Trigger = 80, Hammer = 0, Knuckles = 0 }, Knuckles = { Blade = -178, Trigger = 80, Hammer = 0, Knuckles = 1 } }
local HAND = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0) -- where RightGrip holds a tool on an R6 arm

-- strips a copy of a character down to its body parts, clothes and accessories
local function bodyFrom(src: Model): (Model?, any)
	local was = src.Archivable
	src.Archivable = true
	local m = src:Clone()
	src.Archivable = was
	if not m then return nil, nil end
	local limb: any, keep: any = {}, {}
	for _, n in ipairs(LIMBS) do
		limb[n] = m:FindFirstChild(n)
		if not limb[n] then m:Destroy() return nil, nil end
		keep[limb[n]] = true
	end
	local worn = {} -- accessories: { part, limb name, offset }
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Parent and d.Parent:IsA("Accessory") and not d:FindFirstChildWhichIsA("WrapLayer") then
			local w = d:FindFirstChildWhichIsA("Weld")
			local on = w and w.Part1 and w.Part1.Name
			if w and on and limb[on] then
				table.insert(worn, { d, on, w.C1 * w.C0:Inverse() })
				keep[d] = true
			end
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			if keep[d] then d.Anchored, d.LocalTransparencyModifier = true, 0 else d:Destroy() end
		elseif d:IsA("JointInstance") or d:IsA("LuaSourceContainer") or d:IsA("Highlight") or d:IsA("Sound") or d:IsA("Constraint") or d:IsA("ForceField") or d:IsA("ParticleEmitter") then
			d:Destroy()
		end
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.RequiresNeck, hum.EvaluateStateMachine = false, false
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	return m, { limb = limb, worn = worn }
end
local BIG = 1.35 -- the weapon is drawn this much larger than life, to read in a small picture
local function big(cf: CFrame): CFrame return CFrame.new(cf.Position * BIG) * cf.Rotation end
local function weaponFor(parent: Instance, skin: any): any
	local src = StarterPack:FindFirstChild(Config.ToolName) :: any
	local handle = src and src:FindFirstChild("Handle")
	if not handle then return nil end
	local g = { parts = {}, joints = {} :: any, muzzle = handle:FindFirstChild("Muzzle") and handle.Muzzle.Position * BIG or Vector3.zero, grip = big(src.Grip) }
	for _, mp in ipairs(src:GetChildren()) do
		local wc = mp:IsA("MeshPart") and mp:FindFirstChildOfClass("WeldConstraint")
		local root = wc and wc.Part0
		if root then
			if root ~= handle and not g.joints[root.Name] then
				local mo = handle:FindFirstChild(root.Name .. "Motor")
				if mo then g.joints[root.Name] = { big(mo.C0), big(mo.C1):Inverse() } end
			end
			local c = mp:Clone()
			for _, ch in ipairs(c:GetChildren()) do if not ch:IsA("SurfaceAppearance") then ch:Destroy() end end
			c.Anchored, c.Size = true, c.Size * BIG
			Config.SkinPart(c, skin)
			c.Parent = parent
			table.insert(g.parts, { c, root ~= handle and root.Name or nil, big(root.CFrame:ToObjectSpace(mp.CFrame)) })
		end
	end
	return g
end
-- the rival: a classic noob
local NOOB = { Head = hex("#F5CD30"), ["Left Arm"] = hex("#F5CD30"), ["Right Arm"] = hex("#F5CD30"), Torso = hex("#0D69AC"), ["Left Leg"] = hex("#A4BD47"), ["Right Leg"] = hex("#A4BD47") }
local function fighter(world: Instance, who: string): any
	local src = who == "A" and player.Character or nil
	local m: any, body: any = nil, nil
	if src then m, body = bodyFrom(src) end
	if not m then
		local sc = StarterPlayer:FindFirstChild("StarterCharacter")
		if not sc then return nil end
		m, body = bodyFrom(sc :: Model)
		if not m then return nil end
		local bc = m:FindFirstChildOfClass("BodyColors")
		if bc then bc:Destroy() end
		for n, col in pairs(NOOB) do body.limb[n].Color = col end
		local logo = body.limb.Torso:FindFirstChildOfClass("Decal")
		if logo then logo:Destroy() end
	end
	m.Parent = world
	local sh = Instance.new("Part")
	sh.Anchored, sh.Shape, sh.Size, sh.Color, sh.Transparency = true, Enum.PartType.Cylinder, Vector3.new(0.02, 3.4, 3.4), Color3.new(0, 0, 0), 0.6
	sh.Parent = m
	return { model = m, limb = body.limb, worn = body.worn, shadow = sh, gun = weaponFor(m, Config.ShopItem(who == "A" and player:GetAttribute("Skin") or "gunmetal")) }
end

---------------------------------------------------------------- the picture
local function stageIn(parent: GuiObject, kit: any): any
	local new, tween = kit.new, kit.tween
	local QUAD, IN = Enum.EasingStyle.Quad, Enum.EasingDirection.In
	local S: any = { shake = 0 }
	local vp = new("ViewportFrame", { Name = "Demo", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Ambient = Color3.fromRGB(150, 144, 142),
		LightColor = Color3.fromRGB(255, 236, 218), LightDirection = Vector3.new(-0.5, -1, -0.9), Parent = parent })
	local cam = new("Camera", { FieldOfView = FOV, Parent = vp })
	vp.CurrentCamera = cam
	local world = new("WorldModel", { Parent = vp })
	local function slab(size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
		return new("Part", { Anchored = true, Size = size, CFrame = cf, Color = color, Material = mat, Parent = world })
	end
	slab(Vector3.new(60, 0.4, 13), CFrame.new(0, -0.2, 0), hex("#4A4340"), Enum.Material.Cobblestone)
	local wall = slab(Vector3.new(1.4, 8, 9), CFrame.new(0, -500, 0), hex("#8A4A3C"), Enum.Material.Brick)
	local drops = new("Folder", { Parent = world })
	local over = new("Frame", { Name = "Over", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 3, Parent = parent })
	local marks = new("Frame", { Name = "Marks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = over })

	local fighters: { [string]: any } = {}
	local act: any, t, nextAt = nil, 0, 1
	local hp = { A = 100, B = 100 }
	local root = { A = CFrame.identity, B = CFrame.identity }
	local muzzleAt = Vector3.zero
	local onPress: ((number?) -> ())? = nil

	local function project(p: Vector3): (number, number, number) -- px inside the picture, px per stud there
		local v = cam.CFrame:PointToObjectSpace(p)
		local size = over.AbsoluteSize / math.max(kit.scale(), 0.01)
		local k = size.Y / (2 * math.max(-v.Z, 0.2) * TAN)
		return size.X / 2 + v.X * k, size.Y / 2 - v.Y * k, k
	end
	local function image(id: string, x: number, y: number, w: number, h: number, color: Color3, rot: number?, z: number?): ImageLabel
		return new("ImageLabel", { BackgroundTransparency = 1, Image = id, ImageColor3 = color, AnchorPoint = MID, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot or 0, ZIndex = z or 4, Parent = marks })
	end
	local function words(s: string, x: number, y: number, size: number, color: Color3): TextLabel
		return new("TextLabel", { BackgroundTransparency = 1, Text = s, TextSize = size, FontFace = BOLD, TextColor3 = color, TextStrokeColor3 = C.black, TextStrokeTransparency = 0.25, AnchorPoint = MID,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, ZIndex = 8, Parent = marks })
	end

	-- health bars over the heads
	local bars: any = {}
	for _, w in ipairs({ "A", "B" }) do
		local b = new("Frame", { Name = "Health" .. w, BackgroundColor3 = C.ink, BackgroundTransparency = 0.25, AnchorPoint = MID, Size = UDim2.fromOffset(62, 8), ZIndex = 5, Parent = over }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local f = new("Frame", { BackgroundColor3 = w == "A" and C.bone or C.crimson, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		bars[w] = { frame = b, fill = f }
	end

	-- what the scenes can draw
	function S.press(hold: number?) if onPress then onPress(hold) end end
	function S.hit(who: string, amount: number, crit: boolean)
		hp[who] = math.max(hp[who] - amount, 0)
		tween(bars[who].fill, 0.2, { Size = UDim2.fromScale(hp[who] / 100, 1) })
		local x, y = project((root[who] * CFrame.new(0, 0.7, 0)).Position)
		x += math.random(-14, 14) + 16
		local l = words(tostring(math.floor(amount + 0.5)), x, y, crit and 30 or 20, crit and C.hot or C.bone)
		tween(l, 0.8, { Position = UDim2.fromOffset(x + 10, y - 38) })
		tween(l, 0.8, { TextTransparency = 1, TextStrokeTransparency = 1 }, QUAD, IN)
		Debris:AddItem(l, 0.85)
	end
	function S.tag(who: string, s: string, color: Color3)
		local x, y = project((root[who] * CFrame.new(0, 3.45, 0)).Position)
		local l = words(s, x, math.max(y, 13), 16, color)
		local sc = new("UIScale", { Scale = 1.5, Parent = l })
		tween(sc, 0.25, { Scale = 1 })
		tween(l, 0.35, { TextTransparency = 1, TextStrokeTransparency = 1 }, QUAD, IN, 0.95)
		Debris:AddItem(l, 1.35)
	end
	function S.slash(who: string, crit: boolean?)
		local x, y, k = project(root[who].Position)
		local w, h = k * (crit and 7 or 5), k * (crit and 0.9 or 0.6)
		local lean = (math.random() < 0.5 and -1 or 1) * math.random(25, 45)
		for i = 1, crit and 2 or 1 do
			local s = image(STROKE, x, y + (i - 1) * 12, w * 0.3, h, C.crimson, lean, 7)
			tween(s, 0.14, { Size = UDim2.fromOffset(w, h) })
			tween(s, 0.28, { ImageTransparency = 1 }, QUAD, IN, 0.14)
			Debris:AddItem(s, 0.45)
		end
	end
	function S.ring(who: string, big: boolean, color: Color3?)
		local x, y, k = project((root[who] * CFrame.new(0, 0.5, -0.6)).Position)
		local s = image(ENSO, x, y, k, k, color or (big and C.crimson or C.brass), math.random(0, 360), 7)
		local z = k * (big and 8 or 4.5)
		tween(s, big and 0.45 or 0.3, { Size = UDim2.fromOffset(z, z), ImageTransparency = 1 })
		Debris:AddItem(s, 0.5)
	end
	function S.slam()
		local x, y, k = project(Vector3.new(act.wall - 0.1, 3.2, 0))
		for i, col in ipairs({ C.black, C.crimson }) do
			local s = image(ENSO, x, y, k, k * 2, col, 0, 7)
			local z = k * (i == 1 and 9 or 6.5)
			tween(s, 0.7, { Size = UDim2.fromOffset(z * 0.55, z), ImageTransparency = 1 })
			Debris:AddItem(s, 0.75)
		end
		S.shake = 1
	end
	function S.shot(head: boolean)
		local x, y, k = project(muzzleAt)
		local bx, by = project((root.B * CFrame.new(0, head and 1.5 or 0.4, 0)).Position)
		local dx, dy = bx - x, by - y
		local len, ang = math.sqrt(dx * dx + dy * dy), math.deg(math.atan2(dy, dx))
		local g = image(GLOW, x, y, k * 3, k * 3, hex("#FFB45A"), 0, 6)
		tween(g, 0.16, { ImageTransparency = 1 }, QUAD)
		local f = image(STROKE, x + k * 0.5, y, k * 1.6, k * 0.7, hex("#FFE9B8"), ang, 7)
		tween(f, 0.14, { Size = UDim2.fromOffset(k * 2.2, k * 0.1), ImageTransparency = 1 })
		local s = image(STROKE, x + dx / 2, y + dy / 2, len, k * 0.2, C.hot, ang, 6)
		tween(s, 0.25, { Size = UDim2.fromOffset(len, 1), ImageTransparency = 1 }, QUAD)
		for _, o in ipairs({ g, f, s }) do Debris:AddItem(o, 0.3) end
	end
	function S.streak(who: string)
		local x, y, k = project(root[who].Position)
		for i = -1, 1 do
			local s = image(STROKE, x + k * 2, y + i * k * 1.3, k * 3, k * 0.22, C.denim, 0, 1)
			tween(s, 0.4, { ImageTransparency = 1, Size = UDim2.fromOffset(k * 5, 1) }, QUAD)
			Debris:AddItem(s, 0.45)
		end
	end
	function S.drop(who: string)
		local p = root[who].Position
		local w = 0.35 + math.random() * 0.5
		new("Part", { Anchored = true, Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.03, w, w), Color = Color3.fromRGB(150, 14, 28), Material = Enum.Material.SmoothPlastic,
			CFrame = CFrame.new(p.X + math.random() - 0.5, 0.02, p.Z + math.random() - 0.5) * CFrame.Angles(0, 0, math.pi / 2), Parent = drops })
	end

	local parts: { BasePart }, cfs: { CFrame } = {}, {}
	local function put(p: BasePart, cf: CFrame) table.insert(parts, p); table.insert(cfs, cf) end
	local AWAY = CFrame.new(0, -500, 0)
	local function pose(who: string, a: any)
		local f = fighters[who]
		if not f then return end
		local g = f.gun
		if not a then -- not in this scene
			for _, p in pairs(f.limb) do put(p, AWAY) end
			for _, w in ipairs(f.worn) do put(w[1], AWAY) end
			for _, gp in ipairs(g and g.parts or {}) do put(gp[1], AWAY) end
			put(f.shadow, AWAY)
			return
		end
		local x, z, y, fall = sample(a.x, t, 0), sample(a.z, t, 0), sample(a.y, t, 0), sample(a.fall, t, 0)
		local base = CFrame.new(x, y, z) * CFrame.Angles(0, rad(sample(a.yaw, t, 0) - 90), 0) * CFrame.Angles(rad(86 * fall), 0, 0) * CFrame.new(0, 3, fall * -0.45)
		root[who] = base
		local p = samplePose(a.pose, t)
		-- steps: how fast the feet are going drives the swing of the legs
		local speed = (math.abs(sample(a.x, t + 0.02, 0) - sample(a.x, t - 0.02, 0)) + math.abs(sample(a.z, t + 0.02, 0) - sample(a.z, t - 0.02, 0))) / 0.04
		local stride = math.clamp(speed * 5, 0, 42) * (1 - fall) * (y > 0.05 and 0.3 or 1)
		local beat = math.sin(t * 13)
		local step, rest = beat * stride, (1 - math.clamp(speed / 4, 0, 1)) * (1 - fall)
		local twist, lean = p.Torso or 0, p.Lean or 0
		local T = base * CFrame.new(0, math.abs(beat) * stride * 0.004 + math.sin(t * 2.4) * 0.02 * rest, 0) * CFrame.Angles(0, rad(twist), 0) * CFrame.Angles(rad(-lean), 0, 0)
		local under = CFrame.new((T * CFrame.new(0, -1, 0)).Position) * base.Rotation * CFrame.Angles(0, rad(twist * 0.35), 0) -- the hips stay level
		local at: any = {
			Torso = T,
			Head = T * CFrame.new(0, 1, 0) * CFrame.Angles(rad(lean), 0, 0) * CFrame.Angles(0, rad(-twist * 0.85), 0) * CFrame.new(0, 0.5, 0),
			["Right Arm"] = T * CFrame.new(1, 0.5, 0) * Poses.arm(p.RA) * CFrame.new(0.5, -0.5, 0),
			["Left Arm"] = T * CFrame.new(-1, 0.5, 0) * Poses.arm(p.LA) * CFrame.new(-0.5, -0.5, 0),
			["Right Leg"] = under * CFrame.new(0.5, 0, 0) * CFrame.Angles(rad(step - 12 * rest), 0, rad(3 * rest)) * CFrame.new(0, -1, 0),
			["Left Leg"] = under * CFrame.new(-0.5, 0, 0) * CFrame.Angles(rad(-step + 12 * rest), 0, rad(-3 * rest)) * CFrame.new(0, -1, 0),
		}
		for n, limb in pairs(f.limb) do put(limb, at[n]) end
		for _, w in ipairs(f.worn) do put(w[1], at[w[2]] * w[3]) end
		put(f.shadow, CFrame.new(T.X, 0.02, T.Z) * CFrame.Angles(0, 0, math.pi / 2))
		if not g then return end
		-- the weapon turns from one shape into the next over a moment
		local m, since, before = a.modes[1][2], 0, nil
		for i = 2, #a.modes do
			local k = a.modes[i]
			if t >= k[1] then before, m, since = m, k[2], t - k[1] end
		end
		local u = 1 - (1 - math.clamp(before and since / 0.22 or 1, 0, 1)) ^ 3
		local from = PARTS[before or m]
		local deg: any = { Cylinder = sample(a.cyl, t, 0) }
		for n, v in pairs(PARTS[m]) do deg[n] = from[n] + (v - from[n]) * u end
		for _, k in ipairs(a.kick) do -- trigger and hammer on a shot
			local e = t - k
			if e > -0.06 and e < 0.08 then deg.Trigger = -16 end
			if e >= 0 and e < 0.12 then deg.Hammer = 0 end
		end
		local kf = deg.Knuckles
		local grip = g.grip:Lerp(big(Config.KnuckleGrip), kf) * CFrame.Angles(0, rad(m == "Gun" and 10 or 0), 0)
		local h = at["Right Arm"] * HAND * grip:Inverse()
		if who == "A" then muzzleAt = h * g.muzzle end
		local joint: any = {}
		for n, j in pairs(g.joints) do
			local turn = n == "Knuckles" and Config.PartTransform("Rings", Config.RingFold * kf) or Config.PartTransform(n, deg[n] or 0)
			joint[n] = h * j[1] * big(turn) * j[2]
		end
		for _, gp in ipairs(g.parts) do put(gp[1], (gp[2] and joint[gp[2]] or h) * gp[3]) end
	end

	local function restart()
		t, nextAt = 0, 1
		marks:ClearAllChildren()
		drops:ClearAllChildren()
		hp.A, hp.B = 100, act.hpB or 100
		for w, b in pairs(bars) do tween(b.fill, 0, { Size = UDim2.fromScale(hp[w] / 100, 1) }) end
	end
	function S.step(dt: number)
		if not act then return end
		t += math.min(dt, 0.1)
		if t >= act.len then restart() end
		table.clear(parts)
		table.clear(cfs)
		pose("A", act.A)
		pose("B", act.B)
		world:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		S.shake *= math.exp(-9 * dt)
		local j = S.shake * 0.12
		cam.CFrame = CFrame.lookAt(act.cam[1], act.cam[2]) * CFrame.new((math.random() - 0.5) * j, (math.random() - 0.5) * j, 0)
		for w, b in pairs(bars) do
			local on = act.B ~= nil and (w == "B" or act.barA == true) and hp[w] > 0
			b.frame.Visible = on
			if on then
				local x, y = project(root[w].Position + Vector3.new(0, 2.9, 0))
				b.frame.Position = UDim2.fromOffset(x, y)
			end
		end
		while act.at[nextAt] and t >= act.at[nextAt][1] do
			nextAt += 1
			act.at[nextAt - 1][2](S)
		end
		vp.ImageTransparency = 1 - math.clamp(math.min(t, act.len - t) / 0.18, 0, 1) -- a short fade between loops
	end
	function S.play(id: string, press: (number?) -> ())
		act, onPress = SCENES[id](), press
		wall.CFrame = act.wall and CFrame.new(act.wall + 0.7, 4, -0.5) or AWAY
		restart()
	end
	-- new fighters each time the page opens, so yours wears what you're wearing now
	function S.dress()
		for _, f in pairs(fighters) do f.model:Destroy() end
		fighters = { A = fighter(world, "A"), B = fighter(world, "B") }
	end
	return S
end

---------------------------------------------------------------- the page
-- kit = what ApacheJournal lends: new, text, track, tween, INK, IMG, bold, regular, scale() (the window's UIScale)
-- returns { show(on) }: call it when the page comes into or goes out of view
return function(page: GuiObject, kit: any): any
	local new, text, track, tween, INK, IMG = kit.new, kit.text, kit.track, kit.tween, kit.INK, kit.IMG
	local W1 = 432 -- width of the picture
	local weapon, move = "Gun", 1
	local picks: any, moveBtns: any = {}, {}
	local function round(r: number) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end

	-- top: the three weapons
	for i, id in ipairs(Guide.Order) do
		local b = new("TextButton", { Name = id, Text = "", AutoButtonColor = false, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.25, Position = UDim2.fromOffset((i - 1) * 252, 0),
			Size = UDim2.fromOffset(244, 46), Parent = page }, { round(6) })
		local hl = new("ImageLabel", { Name = "On", BackgroundTransparency = 1, Image = IMG.bar, ImageColor3 = ACCENT[id], ImageTransparency = 1, Size = UDim2.new(1, 8, 1, 6), Position = UDim2.fromOffset(-4, -3), Parent = b })
		local l = text({ Text = track(Guide[id].Name, 2), TextSize = 19, FontFace = kit.bold, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), ZIndex = 2, Parent = b })
		local ic = new("ImageLabel", { BackgroundTransparency = 1, Image = Config.ModeIcons[id], ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(72, 36), ZIndex = 2, Parent = b })
		picks[id] = { button = b, hl = hl, label = l, icon = ic }
	end
	-- left: the picture, then the key and what it does
	local frame = new("Frame", { Name = "Picture", BackgroundColor3 = INK.bg, BackgroundTransparency = 0.1, Position = UDim2.fromOffset(0, 58), Size = UDim2.fromOffset(W1, 224), ClipsDescendants = true, Parent = page })
	local mark = new("ImageLabel", { BackgroundTransparency = 1, Image = ENSO, ImageTransparency = 0.72, AnchorPoint = MID, Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(270, 270), Parent = frame })
	local stage = stageIn(frame, kit)
	local cap = new("Frame", { Name = "Key", Position = UDim2.fromOffset(0, 294), Size = UDim2.fromOffset(30, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = INK.bone, Parent = page }, {
		round(5), new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }) })
	local capStroke = new("UIStroke", { Thickness = 2, Parent = cap })
	local capText = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(0, 12, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextSize = 15, FontFace = kit.bold, TextColor3 = INK.bg, Text = "", Parent = cap })
	local title = text({ Text = "", TextSize = 21, FontFace = kit.bold, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(0, 308), Parent = page })
	local says = new("TextLabel", { Name = "Says", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 326), Size = UDim2.fromOffset(W1, 46), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, TextSize = 16, FontFace = kit.regular, TextColor3 = INK.bone, Text = "", Parent = page })
	-- right: when to pick it, the numbers, the moves
	local side = new("Frame", { Name = "Side", BackgroundTransparency = 1, Position = UDim2.fromOffset(W1 + 22, 58), Size = UDim2.fromOffset(748 - W1 - 22, 312), Parent = page })
	local pick = text({ Text = "", TextSize = 17, FontFace = kit.bold, Parent = side })
	local facts = {}
	for i = 1, 5 do
		facts[i] = { text({ Text = "", TextSize = 13, TextColor3 = INK.dim, Position = UDim2.fromOffset(0, 10 + i * 20), Parent = side }),
			text({ Text = "", TextSize = 15, FontFace = kit.bold, Position = UDim2.fromOffset(84, 9 + i * 20), Parent = side }) }
	end
	text({ Text = track("SEE IT", 2), TextSize = 13, TextColor3 = INK.dim, Position = UDim2.fromOffset(0, 139), Parent = side })
	for i = 1, 4 do
		local b = new("TextButton", { Name = "Move" .. i, Text = "", AutoButtonColor = false, BackgroundColor3 = INK.panel, BackgroundTransparency = 0.25, Position = UDim2.fromOffset(0, 160 + (i - 1) * 39),
			Size = UDim2.new(1, 0, 0, 34), Parent = side }, { round(5) })
		local tick = new("ImageLabel", { BackgroundTransparency = 1, Image = IMG.slash, ImageColor3 = INK.dim, Size = UDim2.fromOffset(9, 20), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Parent = b })
		local l = text({ Text = "", TextSize = 16, FontFace = kit.bold, TextColor3 = INK.dim, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 30, 0.5, 0), Parent = b })
		moveBtns[i] = { button = b, label = l, tick = tick }
	end

	local function touch(): boolean return UserInputService.PreferredInput == Enum.PreferredInput.Touch end
	local pressGen = 0
	local function press(hold: number?) -- the key lights up at the moment you would press it
		pressGen += 1
		local g = pressGen
		cap.BackgroundColor3, capText.TextColor3 = INK.crimson, INK.bone
		task.delay(hold or 0.2, function()
			if g ~= pressGen then return end
			tween(cap, 0.15, { BackgroundColor3 = INK.bone })
			tween(capText, 0.15, { TextColor3 = INK.bg })
		end)
	end
	local function placeTitle() title.Position = UDim2.fromOffset(cap.Visible and cap.AbsoluteSize.X / math.max(kit.scale(), 0.01) + 12 or 0, 308) end
	cap:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeTitle)
	local function words()
		local m = Guide[weapon].Moves[move]
		local key = m.Key
		if touch() then key = key == "LMB" and "TAP" or nil elseif key == "LMB" then key = "CLICK" elseif key then key = (m.Hold and "HOLD " or "") .. Keys.label(key) end
		cap.Visible = key ~= nil
		capText.Text = key or ""
		title.Text = track(m.Title, 1)
		says.Text = m.Text
		placeTitle()
	end
	local function setMove(i: number)
		move = i
		pressGen += 1
		cap.BackgroundColor3, capText.TextColor3 = INK.bone, INK.bg
		for n, b in ipairs(moveBtns) do
			local on = n == i
			tween(b.button, 0.2, { BackgroundColor3 = on and INK.bone or INK.panel, BackgroundTransparency = on and 0 or 0.25 })
			tween(b.label, 0.2, { TextColor3 = on and INK.bg or INK.dim, TextStrokeTransparency = on and 1 or 0.72 })
			tween(b.tick, 0.2, { ImageColor3 = on and INK.crimson or INK.dim })
		end
		words()
		stage.play(Guide[weapon].Moves[i].Id, press)
	end
	local function setWeapon(id: string)
		weapon = id
		local g = Guide[id]
		for n, p in pairs(picks) do
			local on = n == id
			tween(p.hl, 0.25, { ImageTransparency = on and 0.1 or 1 })
			tween(p.label, 0.2, { TextColor3 = on and INK.bone or INK.dim })
			tween(p.icon, 0.2, { ImageColor3 = on and INK.bone or INK.dim, ImageTransparency = on and 0 or 0.3 })
		end
		mark.ImageColor3, capStroke.Color = ACCENT[id], ACCENT[id]
		pick.Text = g.Pick
		for i, f in ipairs(facts) do
			local d = g.Facts[i]
			f[1].Text, f[2].Text = d and d[1] or "", d and d[2] or ""
		end
		for i, b in ipairs(moveBtns) do b.button.Visible = g.Moves[i] ~= nil; b.label.Text = g.Moves[i] and track(g.Moves[i].Title, 1) or "" end
		setMove(1)
	end
	for id, p in pairs(picks) do p.button.Activated:Connect(function() if id ~= weapon then setWeapon(id) end end) end
	for i, b in ipairs(moveBtns) do
		b.button.Activated:Connect(function() setMove(i) end)
		b.button.MouseEnter:Connect(function() if move ~= i then tween(b.label, 0.15, { TextColor3 = INK.bone }) end end)
		b.button.MouseLeave:Connect(function() if move ~= i then tween(b.label, 0.15, { TextColor3 = INK.dim }) end end)
	end
	Keys.Changed:Connect(words)

	local conn: RBXScriptConnection? = nil
	local Page = {}
	function Page.show(on: boolean)
		if on == (conn ~= nil) then return end
		if conn then
			conn:Disconnect()
			conn = nil
			return
		end
		stage.dress()
		local mode = player.Character and player.Character:GetAttribute("ApacheMode")
		setWeapon(mode and Guide[mode] and mode or weapon) -- opens on what you're holding
		conn = RunService.RenderStepped:Connect(stage.step)
	end
	return Page
end
