-- Apache Revolver client: input (X/C/V/R/click), HUD, procedural animation for every character, and FX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Remotes = Apache:WaitForChild("Remotes")
local SetMode: RemoteEvent = Remotes:WaitForChild("SetMode")
local Attack: RemoteEvent = Remotes:WaitForChild("Attack")
local Reload: RemoteEvent = Remotes:WaitForChild("Reload")
local Fx: RemoteEvent = Remotes:WaitForChild("Fx")
local Sprint: RemoteEvent = Remotes:WaitForChild("Sprint")
local Defend: RemoteEvent = Remotes:WaitForChild("Defend")
local ST = Config.Stamina
pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Health, false) end) -- replaced by the Vitals panel
local flashStamina: () -> () = function() end -- defined in the HUD section
local UI: any = nil -- ApacheUI module, required in the HUD section
local MoveLayer = require(script.Parent:WaitForChild("ApacheMovement")) -- dash / vault + procedural locomotion layer
local blockHeld = false
local blockEndAt = 0 -- when the guard last came down (Config.Defense.BlockCooldown)
local floatText: (Vector3, string, Color3) -> ()

local rad = math.rad
local function euler(t) -- {pitch, yaw, roll} degrees -> CFrame (yaw applied last)
	if not t then return CFrame.identity end
	return CFrame.fromEulerAnglesYXZ(rad(t[1] or 0), rad(t[2] or 0), rad(t[3] or 0))
end

--------------------------------------------------------------------------- sounds
local function playSound(id: string, parent: Instance?, volume: number?, speed: number?)
	if not id or id == "" then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = (speed or 1) * (0.95 + math.random() * 0.1)
	s.RollOffMaxDistance = 120
	s.Parent = parent or workspace
	s:Play()
	Debris:AddItem(s, 4)
end

--------------------------------------------------------------------------- poses
-- Values are Motor6D.Transform rotations in degrees {pitch(+ = forward), yaw(+ = toward left), roll}.
local KNUCKLE_PRONATE = 0 -- the weapon turns in the hand instead (Config.KnuckleGrip); the fist stays upright
local POSES = {
	Gun = {
		RightShoulder = { 90, 8, 0 }, RightElbow = { 0, 0, 0 }, RightWrist = { 0, 0, 0 },
		LeftShoulder = { 82, -32, 0 }, LeftElbow = { 18, 0, 0 }, LeftWrist = { 0, 0, 0 },
		Waist = { 0, -12, 0 },
	},
	Knife = {
		RightShoulder = { 38, -6, 6 }, RightElbow = { 55, 0, 0 }, RightWrist = { -10, 0, 0 },
		LeftShoulder = { 50, -18, -10 }, LeftElbow = { 75, 0, 0 }, LeftWrist = { 0, 0, 0 },
		Waist = { 0, 14, 0 },
	},
	-- boxing guard; right wrist pronated (palm down) so the four rings lie across the knuckles and lead the punch,
	-- with the folded frame lying along the thumb side of the fist
	Knuckles = {
		RightShoulder = { 62, 20, 0 }, RightElbow = { 78, 0, 0 }, RightWrist = { 0, KNUCKLE_PRONATE, 0 },
		LeftShoulder = { 62, -24, 0 }, LeftElbow = { 110, 0, 0 }, LeftWrist = { 0, 0, 0 },
		Waist = { 0, 14, 0 },
	},
	-- hand down at the thigh holster (draw / holster)
	Holster = {
		RightShoulder = { -14, 0, 8 }, RightElbow = { 35, 0, 0 }, RightWrist = { 0, 0, 0 },
		LeftShoulder = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, LeftWrist = { 0, 0, 0 },
		Waist = { 0, -8, 0 },
	},
}
local JOINTS = { "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist", "Waist" }

-- Attack keyframes: each step = { duration, pose overrides (merged over the hold pose) }
local function merge(base, over)
	local r = table.clone(base)
	for k, v in pairs(over) do r[k] = v end
	return r
end
local ACTIONS = {
	Gun = {
		{ 0.05, { RightShoulder = { 112, 8, 0 }, RightElbow = { 22, 0, 0 }, RightWrist = { 18, 0, 0 }, Waist = { -6, -12, 0 } } }, -- recoil kick
		{ 0.14, {} },
	},
	Knife = {
		[1] = { -- forehand slash right -> left
			{ 0.07, { RightShoulder = { 80, -55, 10 }, RightElbow = { 40, 0, 0 }, Waist = { 0, -18, 0 } } },
			{ 0.09, { RightShoulder = { 86, 60, 0 }, RightElbow = { 5, 0, 0 }, RightWrist = { 0, 25, 0 }, Waist = { 0, 26, 0 } } },
			{ 0.14, {} },
		},
		[2] = { -- backhand slash left -> right
			{ 0.07, { RightShoulder = { 82, 62, 0 }, RightElbow = { 50, 0, 0 }, Waist = { 0, 24, 0 } } },
			{ 0.09, { RightShoulder = { 84, -58, -6 }, RightElbow = { 5, 0, 0 }, RightWrist = { 0, -25, 0 }, Waist = { 0, -20, 0 } } },
			{ 0.14, {} },
		},
		[3] = { -- thrust
			{ 0.08, { RightShoulder = { 55, 0, 0 }, RightElbow = { 95, 0, 0 }, Waist = { 0, -10, 0 } } },
			{ 0.08, { RightShoulder = { 96, 6, 0 }, RightElbow = { 0, 0, 0 }, Waist = { 0, 22, 0 } } },
			{ 0.16, {} },
		},
	},
	Knuckles = {
		[1] = { -- right straight
			{ 0.05, { RightShoulder = { 55, 22, 0 }, RightElbow = { 115, 0, 0 }, Waist = { 0, -8, 0 } } },
			{ 0.07, { RightShoulder = { 92, 10, 0 }, RightElbow = { 4, 0, 0 }, Waist = { 0, 24, 0 } } },
			{ 0.12, {} },
		},
		[2] = { -- left hook
			{ 0.05, { LeftShoulder = { 70, -45, 0 }, LeftElbow = { 95, 0, 0 }, Waist = { 0, 16, 0 } } },
			{ 0.08, { LeftShoulder = { 88, 30, -10 }, LeftElbow = { 70, 0, 0 }, Waist = { 0, -26, 0 } } },
			{ 0.12, {} },
		},
		[3] = { -- right uppercut finisher
			{ 0.09, { RightShoulder = { 18, 10, 0 }, RightElbow = { 120, 0, 0 }, Waist = { 10, -14, 0 } } },
			{ 0.09, { RightShoulder = { 150, 10, 0 }, RightElbow = { 55, 0, 0 }, Waist = { -14, 20, 0 } } },
			{ 0.2, {} },
		},
	},
}

-- Weapon part angles per mode (degrees about the hinge's X axis; cylinder is Z)
local PART_TARGETS = {
	Gun = { Blade = -178, Trigger = 0, Hammer = 28, Knuckles = 0 },
	Knife = { Blade = 0, Trigger = 80, Hammer = 0, Knuckles = 0 },
	-- everything folded shut (the rings too, see Rings.target): the frame sits in the palm, the rings over the knuckles
	Knuckles = { Blade = -178, Trigger = 80, Hammer = 0, Knuckles = 1 }, -- 1 = held by Config.KnuckleGrip instead of the pistol grip
	None = Config.ClosedPose, -- holstered / closed
}
-- Extra rotation applied to the RightGrip weld so the weapon sits correctly per mode
local GRIP_OFFSETS = {
	Gun = CFrame.identity,
	Knife = CFrame.identity,
	Knuckles = CFrame.identity, -- the wrist roll in POSES turns the weapon; the hand stays in the rings
	None = CFrame.identity,
}

--------------------------------------------------------------------------- R6 poses
-- R6 poses: in Apache.Poses (the journal's weapon scenes use the same ones)
local Poses = require(Apache:WaitForChild("Poses")) :: any
local R6_JOINTS = { RA = "Right Shoulder", LA = "Left Shoulder", Torso = "RootJoint", Neck = "Neck" }
local R6_POSES, R6_ACTIONS, R6_RELOAD, r6Arm = Poses.Hold, Poses.Actions, Poses.Reload, Poses.arm
-- holster / draw choreography for R6, sampled by the time since the swap started (smoothstep between keys)
-- holster: bring it in front (with a twirl on the finger), down to the thigh while glancing at it, seat it, let go
local HOLSTER_KEYS = {
	{ 0.00, nil }, -- nil = the hold of the mode being put away
	{ 0.13, { RA = { 66, 14, 6, 0 }, LA = { 22, -10, 0, 0 }, Torso = 4, Lean = 3 } },
	{ 0.29, { RA = { -6, 0, 16, 0 }, LA = { 8, 0, 0, 0 }, Torso = -10, Lean = 8 } },
	{ 0.43, { RA = { -26, 0, 12, 0 }, LA = { 6, 0, 0, 0 }, Torso = -12, Lean = 5 } },
	{ 0.76, { RA = { -6, 0, 6, 0 }, LA = { 4, 0, 0, 0 }, Torso = -2, Lean = 1 } },
}
-- draw: hand back to the holster, grip, pull it clear (then the mode's hold takes over)
local DRAW_KEYS = {
	{ 0.00, { RA = { -14, 0, 10, 0 }, LA = { 6, 0, 0, 0 }, Torso = -6, Lean = 3 } },
	{ 0.10, { RA = { -28, 0, 13, 0 }, LA = { 10, 0, 0, 0 }, Torso = -13, Lean = 6 } },
	{ 0.21, { RA = { 12, 4, 14, 0 }, LA = { 30, -10, 0, 0 }, Torso = -6, Lean = 4 } },
}
local function lerpArr(a, b, t)
	if not a then return b end
	if not b then return a end
	return { a[1] + (b[1] - a[1]) * t, (a[2] or 0) + ((b[2] or 0) - (a[2] or 0)) * t, (a[3] or 0) + ((b[3] or 0) - (a[3] or 0)) * t,
		(a[4] or 0) + ((b[4] or 0) - (a[4] or 0)) * t }
end
local function samplePose(keys, t: number, hold)
	local prev = keys[1][2] or hold
	for i = 2, #keys do
		local cur = keys[i][2] or hold
		if t <= keys[i][1] then
			local s = math.clamp((t - keys[i - 1][1]) / (keys[i][1] - keys[i - 1][1]), 0, 1)
			s = s * s * (3 - 2 * s)
			return { RA = lerpArr(prev.RA, cur.RA, s), LA = lerpArr(prev.LA, cur.LA, s),
				Torso = (prev.Torso or 0) + ((cur.Torso or 0) - (prev.Torso or 0)) * s, Lean = (prev.Lean or 0) + ((cur.Lean or 0) - (prev.Lean or 0)) * s }
		end
		prev = cur
	end
	return prev
end

--------------------------------------------------------------------------- weapon hand
-- Swapping shoulders (Config.Keys.Shoulder) also passes the weapon to the other hand. Poses are written for the right
-- hand; left-handed ones are their mirror image. The holster stays on the right thigh, so a weapon is always drawn and
-- put away with the right hand and passed across in front of the chest.
local Hand = { PASS = 0.1, BLEND = 0.14, MEET = { RA = { 84, 34, 0, 0 }, LA = { 84, -42, 0, 0 }, Torso = 0, Lean = 4 } }
-- the weapon mesh leans 27.8 deg about its barrel inside the Handle: rolling it back twice that gives the mirrored lean
Hand.LEAN = CFrame.Angles(0, 0, rad(-2 * 27.8))
function Hand.sideOf(char: Model): number -- 1 = right, -1 = left
	local p = Players:GetPlayerFromCharacter(char)
	if not p then return 1 end
	local side = p == player and p:GetAttribute("ApacheShoulder") or p:GetAttribute("GunHand")
	return side == -1 and -1 or 1
end
function Hand.mirror(cf: CFrame): CFrame -- reflected across the body's centre plane
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end
-- mirrored Handle frame for a weapon held at `grip` (Handle space)
function Hand.mirrorHandle(cf: CFrame, grip: Vector3): CFrame
	return Hand.mirror(cf) * CFrame.new(-grip.X, grip.Y, grip.Z) * Hand.LEAN * CFrame.new(-grip)
end
local function flipArm(a)
	return a and { a[1], -(a[2] or 0), -(a[3] or 0), -(a[4] or 0) } or nil
end
function Hand.flipPose(p)
	return { RA = flipArm(p.LA), LA = flipArm(p.RA), Torso = -(p.Torso or 0), Lean = p.Lean }
end
-- which hand holds the weapon right now (rig.hand); changes hands a moment after it's asked to, when the hands meet
function Hand.step(rig, char: Model, ready: boolean, now: number)
	local want = ready and Hand.sideOf(char) or 1
	if want ~= rig.handWant then rig.handWant, rig.handT = want, now end
	if rig.hand ~= want and now - rig.handT >= Hand.PASS then rig.hand = want end
	return ready and rig.hand ~= want
end
do
	local remote = Remotes:WaitForChild("GunHand") :: RemoteEvent -- tells the other players' screens
	player:GetAttributeChangedSignal("ApacheShoulder"):Connect(function()
		remote:FireServer(player:GetAttribute("ApacheShoulder") == -1)
	end)
end

--------------------------------------------------------------------------- rig tracking
type Spring = { x: number, v: number, target: number }
local function spring(x: number): Spring return { x = x, v = 0, target = x } end
local function stepSpring(s: Spring, dt: number, k: number, d: number)
	local a = (s.target - s.x) * k - s.v * d
	s.v += a * dt
	s.x += s.v * dt
end

local rigs = {} -- [Model] = rig

-- R15 joints are Motor6D on classic rigs, AnimationConstraint on upgraded avatar joints; both expose .Transform
local function isJoint(d: Instance): boolean
	return d:IsA("Motor6D") or d:IsA("AnimationConstraint")
end

local function getRig(char: Model)
	local rig = rigs[char]
	if rig then return rig end
	local motors = {}
	for _, d in ipairs(char:GetDescendants()) do
		if isJoint(d) and table.find(JOINTS, d.Name) then motors[d.Name] = d end
	end
	rig = {
		char = char, motors = motors, cur = {}, weight = 0,
		mode = char:GetAttribute("ApacheMode"),
		action = nil, actionStart = 0,
		parts = { Blade = spring(-178), Trigger = spring(80), Hammer = spring(0), Cylinder = spring(0), Knuckles = spring(0), Rings = spring(Config.RingFold) },
		grip = CFrame.identity, seenMode = char:GetAttribute("ApacheMode"),
		hand = 1, handWant = 1, handT = 0, weldHand = 1,
	}
	for _, j in ipairs(JOINTS) do rig.cur[j] = CFrame.identity end
	rigs[char] = rig
	char.AncestryChanged:Connect(function(_, parent) if not parent then rigs[char] = nil end end)
	char:GetAttributeChangedSignal("ApacheMode"):Connect(function() rig.mode = char:GetAttribute("ApacheMode") end)
	return rig
end

local function getTool(char: Model): Tool?
	local t = char:FindFirstChild(Config.ToolName)
	return (t and t:IsA("Tool")) and t or nil
end

local vmOnAction: ((string, number?) -> ())? = nil -- set by the first-person viewmodel section
local vmMuzzle: (() -> Attachment?)? = nil

local function playAction(char: Model, mode: string, combo: number?)
	if vmOnAction and char == player.Character then vmOnAction(mode, combo) end
	local rig = getRig(char)
	local seq = ACTIONS[mode]
	local seq6 = R6_ACTIONS[mode]
	if mode ~= "Gun" then
		local n = #seq
		seq = seq[((combo or 1) - 1) % n + 1]
		seq6 = seq6[((combo or 1) - 1) % #seq6 + 1]
	end
	rig.action = seq
	rig.action6 = seq6
	rig.actionScale = 1
	rig.actionMode = mode
	rig.actionStart = os.clock()
	if mode == "Gun" then rig.kickAt = rig.actionStart end -- the revolver flips up a touch in the hand
	-- knife trail during the swing
	if mode == "Knife" then
		local tool = getTool(char)
		local trail = tool and tool:FindFirstChild("ApacheTrail", true) :: Trail?
		if trail then
			trail.Enabled = true
			task.delay(0.22, function() trail.Enabled = false end)
		end
	end
end

-- trail colour comes from the owner's equipped shop trail (Ion = mode colour)
local function trailIdFor(tool: Instance): string
	local owner = Players:GetPlayerFromCharacter(tool.Parent) or (tool.Parent and Players:GetPlayerFromCharacter(tool.Parent.Parent))
	return owner and owner:GetAttribute("Trail") or "trail_ion"
end
local function ensureTrail(tool: Tool)
	local existing = tool:FindFirstChild("ApacheTrail", true) :: Trail?
	if existing then
		local id = trailIdFor(tool)
		if existing:GetAttribute("TrailId") ~= id then
			existing.Color = Config.TrailSequence(id, Config.Modes.Knife.Color)
			existing:SetAttribute("TrailId", id)
		end
		return
	end
	local blade = tool:FindFirstChild("Blade")
	local a0 = blade and blade:FindFirstChild("BladeTrailBase")
	local a1 = blade and blade:FindFirstChild("BladeTrailTip")
	if not (a0 and a1) then return end
	local tr = Instance.new("Trail")
	tr.Name = "ApacheTrail"
	tr.Attachment0 = a0; tr.Attachment1 = a1
	tr.Color = Config.TrailSequence(trailIdFor(tool), Config.Modes.Knife.Color)
	tr:SetAttribute("TrailId", trailIdFor(tool))
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	tr.Lifetime = 0.14; tr.LightEmission = 1; tr.FaceCamera = true; tr.Enabled = false
	tr.Parent = blade
end

-- aim pitch for the local player (others aim level)
local function localAimPitch(): number
	local look = camera.CFrame.LookVector
	return math.deg(math.asin(math.clamp(look.Y, -0.95, 0.95)))
end

-- R6 rigs: torso-space arm poses -> Motor6D.Transform (T = C0r^-1 * desired * C1r), smoothed in two stages
local function poseR6(rig, char: Model, mode: string?, dt: number, now: number, override)
	if mode then rig.lastMode = mode end
	local hold = override or R6_POSES[mode or rig.lastMode or "Gun"]
	local target, speed = hold, override and 22 or 16
	if rig.action6 and not override then
		local e = (now - rig.actionStart) / (rig.actionScale or 1)
		local acc, step = 0, nil
		for _, s in ipairs(rig.action6) do
			acc += s[1]
			if e <= acc then step = s; break end
		end
		if step and rig.actionMode == mode then
			target = merge(hold, step[2])
			speed = 42
		else
			rig.action6 = nil
		end
	end
	if rig.hand == -1 then target = Hand.flipPose(target) end
	local alpha = 1 - math.exp(-speed * dt)
	local pitch = (char == player.Character and mode == "Gun") and localAimPitch() or 0
	local yaw, lean = target.Torso or 0, target.Lean or 0
	local aim = CFrame.Angles(rad(pitch * 0.9), 0, 0)
	local desired = {
		RA = aim * r6Arm(target.RA),
		LA = aim * r6Arm(target.LA),
		Torso = CFrame.Angles(0, rad(yaw), 0) * CFrame.Angles(rad(-lean), 0, 0),
		Neck = CFrame.Angles(rad(lean + pitch * 0.5), 0, 0) * CFrame.Angles(0, rad(-yaw * 0.85), 0),
	}
	rig.cur6 = rig.cur6 or {}
	rig.mid6 = rig.mid6 or {}
	for key, jointName in pairs(R6_JOINTS) do
		local m = rig.motors[jointName]
		if not m or not m.Parent then
			local found = char:FindFirstChild(jointName, true)
			m = (found and isJoint(found)) and found or nil
			rig.motors[jointName] = m
		end
		if m then
			local t = m.C0.Rotation:Inverse() * desired[key] * m.C1.Rotation
			local cur = rig.cur6[key] or CFrame.identity
			rig.mid6[key] = (rig.mid6[key] or cur):Lerp(t, alpha)
			rig.cur6[key] = cur:Lerp(rig.mid6[key], alpha)
			m.Transform = m.Transform:Lerp(rig.cur6[key], rig.weight)
		end
	end
end

-- holster vs. in-hand visibility. The holstered copy (built by the server) is shown with Transparency; the tool in
-- hand with LocalTransparencyModifier (the first-person viewmodel manages the local tool itself).
local vmToolRef: Tool? = nil
local GUN_KICK = 7 -- deg the barrel flips up on a shot (third person)
local GUN_GRIP_YAW = 10 -- deg: points the barrel back down the aim line with the angled two-handed R6 hold
local function applyHolsterVisibility(rig, char: Model, tool: Tool?, holsterShown: boolean, toolHidden: boolean)
	rig.toolHidden = toolHidden
	local hm = char:FindFirstChild("ApacheHolster")
	if hm ~= rig.holsterModel or holsterShown ~= rig.holsterShown then
		rig.holsterModel, rig.holsterShown = hm, holsterShown
		if hm then
			for _, p in ipairs(hm:GetChildren()) do
				if p:IsA("BasePart") and p:GetAttribute("HolsterGun") then p.Transparency = holsterShown and 0 or 1 end
			end
		end
	end
	if tool and tool ~= vmToolRef then
		if rig.toolRef ~= tool then
			rig.toolRef, rig.toolParts, rig.toolHiddenApplied = tool, {}, nil
			for _, d in ipairs(tool:GetDescendants()) do if d:IsA("BasePart") then table.insert(rig.toolParts, d) end end
		end
		if rig.toolHiddenApplied ~= toolHidden then
			rig.toolHiddenApplied = toolHidden
			for _, p in ipairs(rig.toolParts) do p.LocalTransparencyModifier = toolHidden and 1 or 0 end
		end
	end
end

RunService.PreSimulation:Connect(function(dt)
	local now = os.clock()
	local camPos = camera.CFrame.Position
	for char, rig in pairs(rigs) do
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then continue end
		-- far-away fighters aren't worth posing every frame (their default animations still play)
		if char ~= player.Character then
			local r = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not r or (r.Position - camPos).Magnitude > 160 then continue end
		end
		local mode = rig.mode
		local tool = getTool(char)
		-- draw / holster timeline, detected from the mode itself so every client agrees
		if mode ~= rig.seenMode then
			if mode and not rig.seenMode then rig.drawStart, rig.holsterStart = now, nil
			elseif not mode and rig.seenMode then rig.holsterStart, rig.drawStart = now, nil; rig.lastMode = rig.seenMode end
			rig.seenMode = mode
		end
		local HS = Config.Holster
		local drawT = rig.drawStart and (now - rig.drawStart) or math.huge
		local holsterT = (mode == nil and rig.holsterStart) and (now - rig.holsterStart) or math.huge
		-- the holster window outlasts the server's unequip so the default tool animation has faded before we let go
		local holstering = holsterT < HS.HolsterTime + 0.35
		local reaching = drawT < HS.DrawSwap + 0.06 or holstering
		local active = (mode ~= nil and tool ~= nil) or holstering
		local holsterShown = tool == nil or drawT < HS.DrawSwap or (mode == nil and holsterT > HS.HolsterSwap)
		applyHolsterVisibility(rig, char, tool, holsterShown, tool ~= nil and holsterShown)

		-- blend weight in/out (~0.15s)
		local wTarget = active and 1 or 0
		rig.weight += (wTarget - rig.weight) * (1 - math.exp(-14 * dt))

		if hum.RigType == Enum.HumanoidRigType.R6 then
			local passing = Hand.step(rig, char, mode ~= nil and tool ~= nil and not reaching, now)
			-- while fading out after holstering, keep the arm low instead of drifting back toward the last guard
			local override
			if holstering then
				override = samplePose(HOLSTER_KEYS, holsterT, R6_POSES[rig.lastMode or "Gun"] or R6_POSES.Gun)
			elseif mode and drawT < HS.DrawSwap + 0.06 then
				override = samplePose(DRAW_KEYS, drawT, R6_POSES[mode])
			elseif not active then
				override = R6_POSES.Holster
			elseif char:GetAttribute("Blocking") and mode == "Knuckles" then
				override = R6_POSES.Block
			elseif passing then
				override = Hand.MEET
			end
			if rig.weight > 0.001 then poseR6(rig, char, mode, dt, now, override) end
		else
		-- target pose: hold pose, overridden by the current action step
		local hold = (reaching or not active) and POSES.Holster or POSES[mode or rig.lastMode or "Gun"]
		if mode then rig.lastMode = mode end
		local target = hold
		local speed = reaching and 22 or 16
		if rig.action and not reaching then
			local e = now - rig.actionStart
			local acc, step = 0, nil
			for _, s in ipairs(rig.action) do
				acc += s[1]
				if e <= acc then step = s; break end
			end
			if step and rig.actionMode == mode then
				target = merge(hold, step[2])
				speed = 42
			else
				rig.action = nil
			end
		end
		local alpha = 1 - math.exp(-speed * dt)
		local pitch = (char == player.Character and mode == "Gun") and localAimPitch() or 0

		if rig.weight > 0.001 then
			for _, j in ipairs(JOINTS) do
				local m = rig.motors[j]
				if not m or not m.Parent then
					-- characters stream in after CharacterAdded; resolve joints lazily
					local found = char:FindFirstChild(j, true)
					m = (found and isJoint(found)) and found or nil
					rig.motors[j] = m
				end
				if m then
					local t = euler(target[j])
					if pitch ~= 0 and (j == "RightShoulder" or j == "LeftShoulder") then
						t = CFrame.fromEulerAnglesYXZ(rad(pitch * 0.85), 0, 0) * t
					elseif pitch ~= 0 and j == "Waist" then
						t = CFrame.fromEulerAnglesYXZ(rad(pitch * 0.15), 0, 0) * t
					end
					-- two-stage smoothing (critically-damped feel): eases in and out instead of starting at full speed
					rig.mid = rig.mid or {}
					rig.mid[j] = (rig.mid[j] or rig.cur[j]):Lerp(t, alpha)
					rig.cur[j] = rig.cur[j]:Lerp(rig.mid[j], alpha)
					-- m.Transform currently holds this frame's animation; blend our pose over it
					m.Transform = m.Transform:Lerp(rig.cur[j], rig.weight)
				end
			end
		end

		end -- R15 / R6

		-- weapon moving parts
		if tool then
			ensureTrail(tool)
			-- closed while holstered and while it's coming out of the holster; opens in the hand
			local closed = mode == nil or drawT < HS.DrawSwap
			local pt = closed and PART_TARGETS.None or PART_TARGETS[mode]
			rig.parts.Blade.target = pt.Blade
			-- a shot squeezes the trigger back toward the grip (negative = rearward; positive folds it forward), then the
			-- spring lets it out again
			if rig.triggerPullUntil and now < rig.triggerPullUntil and mode == "Gun" then
				rig.parts.Trigger.target = -16
			else
				rig.parts.Trigger.target = pt.Trigger
			end
			rig.parts.Knuckles.target = pt.Knuckles or 0
			if not rig.hammerDropUntil or now > rig.hammerDropUntil then rig.parts.Hammer.target = pt.Hammer end
			stepSpring(rig.parts.Blade, dt, 320, 17) -- underdamped: snaps open with a little overshoot
			stepSpring(rig.parts.Trigger, dt, 400, 30)
			stepSpring(rig.parts.Hammer, dt, 900, 40)
			stepSpring(rig.parts.Cylinder, dt, 260, 26)
			stepSpring(rig.parts.Knuckles, dt, 300, 22)
			-- the ring grip: folded in the holster, snaps open into the hand, folds again during the twirl on the way back
			-- (as knuckles the weapon stays folded the whole time)
			rig.parts.Rings.target = (drawT < HS.DrawSwap or (mode == nil and holsterT > 0.14) or (mode or rig.lastMode) == "Knuckles") and Config.RingFold or 0
			stepSpring(rig.parts.Rings, dt, 900, 42)
			local handle = tool:FindFirstChild("Handle")
			if handle then
				local function setM(name, cf)
					local m = handle:FindFirstChild(name .. "Motor") :: Motor6D?
					if m then m.Transform = cf end
				end
				setM("Blade", Config.PartTransform("Blade", rig.parts.Blade.x))
				setM("Trigger", Config.PartTransform("Trigger", rig.parts.Trigger.x))
				setM("Hammer", Config.PartTransform("Hammer", rig.parts.Hammer.x))
				setM("Cylinder", Config.PartTransform("Cylinder", rig.parts.Cylinder.x))
				setM("Knuckles", Config.PartTransform("Rings", rig.parts.Rings.x) * Config.PartTransform("Knuckles", rig.parts.Knuckles.x))
			end
			-- grip orientation per mode (local visual only)
			local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
			local gripWeld = hand and hand:FindFirstChild("RightGrip") :: Weld?
			-- knuckles: the folded weapon turns in the hand, frame into the palm and rings out over the knuckles
			local kf = math.clamp(rig.parts.Knuckles.x, 0, 1)
			rig.gunYaw = (rig.gunYaw or 0) + (((mode == "Gun" and hum.RigType == Enum.HumanoidRigType.R6) and GUN_GRIP_YAW or 0) - (rig.gunYaw or 0)) * (1 - math.exp(-14 * dt))
			-- the hand holds the ring grip: while the rings fold or open (drawing, holstering) the frame swings round the hand,
			-- not the other way round. Both grips are kept relative to the rings.
			local kn = handle and handle:FindFirstChild("KnucklesMotor") :: Motor6D?
			local function ringTurn(deg: number): CFrame
				return kn and (kn.C0 * Config.PartTransform("Rings", deg) * kn.C0:Inverse()) or CFrame.identity
			end
			rig.gripCF = ringTurn(rig.parts.Rings.x) * tool.Grip:Lerp(ringTurn(Config.RingFold):Inverse() * Config.KnuckleGrip, kf)
			-- holster twirl: one spin on the finger as it comes off the aim
			local twirl = 0
			if mode == nil and rig.holsterStart then
				local s = math.clamp((now - rig.holsterStart - 0.03) / 0.24, 0, 1)
				if s < 1 then twirl = 360 * s * s * (3 - 2 * s) end
			end
			if gripWeld then
				local c1 = rig.gripCF * CFrame.Angles(0, rad(rig.gunYaw), 0) * CFrame.Angles(rad(twirl), 0, 0)
				if rig.kickAt and mode == "Gun" then -- recoil: the barrel kicks up about the hand, then settles
					local e = now - rig.kickAt
					if e < 0.4 then c1 *= CFrame.Angles(rad(-GUN_KICK * (e < 0.03 and e / 0.03 or math.exp(-(e - 0.03) * 16))), 0, 0) end
				end
				local arm = rig.hand == -1 and char:FindFirstChild("Left Arm") or hand
				if rig.hand == -1 then
					c1 = Hand.mirrorHandle(gripWeld.C0 * c1:Inverse(), c1.Position):Inverse() * gripWeld.C0
				end
				if rig.weldHand ~= rig.hand then -- changing hands: start from where the weapon is and settle into the new grip
					rig.weldHand, rig.weldT = rig.hand, now
					rig.weldFrom = handle.CFrame:Inverse() * arm.CFrame * gripWeld.C0
				end
				if gripWeld.Part0 ~= arm then gripWeld.Part0 = arm end
				if rig.weldFrom then
					local s = (now - rig.weldT) / Hand.BLEND
					if s < 1 then c1 = rig.weldFrom:Lerp(c1, s * s * (3 - 2 * s)) else rig.weldFrom = nil end
				end
				gripWeld.C1 = c1
			end
		end
		-- movement layer on top of the weapon pose (lean, bank, pump, air, landing, dash / vault)
		MoveLayer.apply(char, rig.weight, dt, now)
	end
end)

local function trackCharacter(char: Model?)
	if char then getRig(char) end
end
for _, p in ipairs(Players:GetPlayers()) do
	trackCharacter(p.Character)
	p.CharacterAdded:Connect(trackCharacter)
end
Players.PlayerAdded:Connect(function(p) p.CharacterAdded:Connect(trackCharacter) end)
-- Apache gang enemies get the same weapon poses, holster, movement layer and FX as players
local CollectionService = game:GetService("CollectionService")
for _, n in ipairs(CollectionService:GetTagged("ApacheNPC")) do trackCharacter(n) end
CollectionService:GetInstanceAddedSignal("ApacheNPC"):Connect(trackCharacter)

--------------------------------------------------------------------------- FX
local shake = 0
local function addShake(a: number) shake = math.min(shake + a, 1.2) end
RunService:BindToRenderStep("ApacheShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if shake > 0.001 then
		local s = shake * 0.6
		camera.CFrame *= CFrame.Angles(rad((math.random() - 0.5) * s), rad((math.random() - 0.5) * s), 0)
		shake *= math.exp(-14 * dt)
	end
end)

local function neon(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
	p.Material = Enum.Material.Neon; p.Color = color; p.Size = size; p.CFrame = cf
	p.Shape = shape or Enum.PartType.Block
	p.Parent = workspace
	return p
end

local function burstRing(pos: Vector3, color: Color3, size: number, life: number)
	local ring = neon(Vector3.new(0.1, 1, 1), CFrame.new(pos) * CFrame.Angles(0, 0, rad(90)), color, Enum.PartType.Cylinder)
	ring.Transparency = 0.2
	TweenService:Create(ring, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.05, size, size), Transparency = 1 }):Play()
	Debris:AddItem(ring, life)
end

local function sparks(pos: Vector3, normal: Vector3?, color: Color3, count: number)
	local a = Instance.new("Part")
	a.Anchored = true; a.CanCollide = false; a.CanQuery = false; a.Transparency = 1; a.Size = Vector3.one * 0.1
	a.CFrame = CFrame.lookAt(pos, pos + (normal or Vector3.yAxis))
	a.Parent = workspace
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.12, 0.25)
	pe.Speed = NumberRange.new(10, 22)
	pe.SpreadAngle = Vector2.new(55, 55)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Drag = 6
	pe.Enabled = false
	pe.Parent = a
	pe:Emit(count)
	Debris:AddItem(a, 0.6)
end

local function damageNumber(target: Instance?, pos: Vector3, amount: number, color: Color3, crit: boolean)
	local anchor = Instance.new("Part")
	anchor.Anchored = true; anchor.CanCollide = false; anchor.CanQuery = false; anchor.Transparency = 1; anchor.Size = Vector3.one * 0.1
	anchor.Position = pos + Vector3.new((math.random() - 0.5) * 1.2, 1.2, 0)
	anchor.Parent = workspace
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 50); bb.AlwaysOnTop = true; bb.LightInfluence = 0
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1; t.Size = UDim2.fromScale(1, 1)
	t.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
	t.Text = tostring(math.floor(amount)) .. (crit and "!" or "")
	t.TextColor3 = color; t.TextSize = crit and 34 or 24
	t.TextStrokeTransparency = 0.3
	t.Parent = bb
	local sc = Instance.new("UIScale"); sc.Scale = 1.6; sc.Parent = t
	TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(anchor, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = anchor.Position + Vector3.new(0, 2.2, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
	-- flash the target
	if target and target:IsA("Model") then
		local h = Instance.new("Highlight")
		h.FillColor = Color3.new(1, 1, 1); h.FillTransparency = 0.35; h.OutlineTransparency = 1
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = target
		TweenService:Create(h, TweenInfo.new(0.16), { FillTransparency = 1 }):Play()
		Debris:AddItem(h, 0.17)
	end
end

local function muzzleOf(char: Model): Attachment?
	if char == player.Character and vmMuzzle then
		local m = vmMuzzle()
		if m then return m end
	end
	local tool = getTool(char)
	local handle = tool and tool:FindFirstChild("Handle")
	return handle and handle:FindFirstChild("Muzzle") :: Attachment?
end

-- small floating word (BLOCK / PARRY / DODGE ...)
function floatText(pos: Vector3, txt: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency, anchor.Size, anchor.Position = 1, Vector3.one * 0.1, pos + Vector3.new(0, 1, 0)
	anchor.Parent = workspace
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 40); bb.AlwaysOnTop = true; bb.LightInfluence = 0; bb.MaxDistance = 90; bb.Adornee = anchor; bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.Text = txt; t.TextColor3 = color
	t.FontFace = Font.new("rbxasset://fonts/families/AccanthisADFStd.json", Enum.FontWeight.Bold); t.TextSize = 22
	t.TextStrokeTransparency = 0.4; t.TextStrokeColor3 = Color3.fromRGB(10, 10, 12)
	t.Parent = bb
	local sc = Instance.new("UIScale"); sc.Scale = 1.5; sc.Parent = t
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(anchor, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Position = anchor.Position + Vector3.new(0, 2, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.35), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
end

local function shotFx(char: Model, origin: Vector3, hitPos: Vector3, normal: Vector3?, hitChar: boolean)
	local color = Config.Modes.Gun.Color
	local m = muzzleOf(char)
	if m then origin = m.WorldPosition end
	local dist = (hitPos - origin).Magnitude
	local tracer = neon(Vector3.new(0.07, 0.07, dist), CFrame.lookAt(origin, hitPos) * CFrame.new(0, 0, -dist / 2), Color3.fromRGB(255, 214, 170))
	TweenService:Create(tracer, TweenInfo.new(0.09), { Transparency = 1, Size = Vector3.new(0.02, 0.02, dist) }):Play()
	Debris:AddItem(tracer, 0.1)
	local flash = neon(Vector3.one * 0.5, CFrame.new(origin), color, Enum.PartType.Ball)
	local light = Instance.new("PointLight"); light.Color = color; light.Range = 10; light.Brightness = 4; light.Parent = flash
	TweenService:Create(flash, TweenInfo.new(0.07), { Size = Vector3.one * 0.05, Transparency = 1 }):Play()
	Debris:AddItem(flash, 0.08)
	sparks(hitPos, normal, hitChar and color or Color3.fromRGB(255, 220, 160), hitChar and 14 or 8)
	playSound(Config.Sounds.Shot, m or workspace, 0.7)
	local mpart = m and m.Parent
	task.delay(0.16, function() playSound(Config.Sounds.Recock, mpart or workspace, 0.22, 1.25) end)
	-- the round carries the shooter's equipped trail: a ribbon streaks from the muzzle along the shot
	local owner = Players:GetPlayerFromCharacter(char)
	local seq = Config.TrailSequence(owner and owner:GetAttribute("Trail") or "trail_ion", color)
	tracer.Color = seq.Keypoints[#seq.Keypoints].Value:Lerp(Color3.new(1, 1, 1), 0.45)
	local dir = (hitPos - origin).Unit
	local bullet = Instance.new("Part")
	bullet.Anchored = true; bullet.CanCollide = false; bullet.CanQuery = false; bullet.CanTouch = false
	bullet.Transparency = 1; bullet.Size = Vector3.one * 0.1
	bullet.CFrame = CFrame.lookAt(origin, origin + dir)
	local a0 = Instance.new("Attachment"); a0.Position = Vector3.new(0, 0.08, 0); a0.Parent = bullet
	local a1 = Instance.new("Attachment"); a1.Position = Vector3.new(0, -0.08, 0); a1.Parent = bullet
	local tr = Instance.new("Trail")
	tr.Attachment0 = a0; tr.Attachment1 = a1
	tr.Color = seq; tr.LightEmission = 1; tr.FaceCamera = true; tr.Lifetime = 0.2; tr.MinLength = 0
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	tr.WidthScale = NumberSequence.new(1, 0.25)
	tr.Parent = bullet
	bullet.Parent = workspace
	TweenService:Create(bullet, TweenInfo.new(math.clamp(dist / 900, 0.03, 0.12), Enum.EasingStyle.Linear),
		{ CFrame = CFrame.lookAt(hitPos, hitPos + dir) }):Play()
	Debris:AddItem(bullet, 0.5)
	local rig = getRig(char)
	rig.parts.Cylinder.target += 60
	rig.parts.Hammer.x = -4; rig.parts.Hammer.target = -4
	rig.hammerDropUntil = os.clock() + 0.1
	-- trigger pulled at the same instant the hammer falls
	rig.parts.Trigger.x = -16; rig.parts.Trigger.target = -16
	rig.triggerPullUntil = os.clock() + 0.08
	if char == player.Character then addShake(0.55) end
end

Fx.OnClientEvent:Connect(function(data)
	local kind = data.kind
	local char = data.char
	if kind == "ModeChanged" then
		if not char then return end
		local rig = getRig(char)
		rig.mode = data.mode
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			if data.mode then burstRing(root.Position - Vector3.new(0, 2.6, 0), Config.Modes[data.mode].Color, 9, 0.35) end
			local S = Config.Sounds
			local modeSound = ({ Gun = S.GunCock, Knife = S.KnifeOpen, Knuckles = S.KnuckleGrip })[data.mode or ""]
			if data.mode and not data.prev then
				-- draw: leather grab, then the mechanism as it opens in the hand
				playSound(S.Draw, root, 0.55, 1.15)
				if modeSound then task.delay(Config.Holster.DrawSwap + 0.06, function() playSound(modeSound, root, 0.55) end) end
			elseif data.mode then
				if modeSound then playSound(modeSound, root, 0.55) end
			elseif data.prev then
				-- holster: fold click, then it slides into the leather
				playSound(S.ModeClick, root, 0.4, 0.9)
				task.delay(Config.Holster.HolsterSwap - 0.05, function() playSound(S.Holster, root, 0.5, 1.3) end)
			end
		end
	elseif kind == "Shot" then
		if char then shotFx(char, data.origin, data.hitPos, data.normal, data.hitCharacter) end
		if char and char ~= player.Character then playAction(char, "Gun") end
	elseif kind == "Swing" then
		if char and char ~= player.Character then playAction(char, data.mode, data.combo) end
		if char then
			local root = char:FindFirstChild("HumanoidRootPart")
			local S = Config.Sounds
			if data.mode == "Knife" then
				playSound(((data.combo or 1) % 2 == 0) and S.SlashAlt or S.Slash, root, 0.55, 1.2)
			else
				playSound(S.Punch, root, 0.6, (data.combo or 1) >= 3 and 0.85 or 1)
			end
		end
	elseif kind == "Hit" and data.dot then
		damageNumber(nil, data.pos, data.amount, Color3.fromRGB(210, 31, 60), false) -- bleeding: just the number (drops: ApacheMeleeFx)
	elseif kind == "Hit" then
		local cfg = Config.Modes[data.mode]
		damageNumber(data.target, data.pos, data.amount, cfg.Color, data.crit)
		if data.mode ~= "Gun" then
			sparks(data.pos, nil, cfg.Color, data.crit and 22 or 12)
			if data.mode == "Knuckles" then burstRing(data.pos, cfg.Color, data.crit and 6 or 3.5, 0.22) end
		end
		local S = Config.Sounds
		local hs = data.mode == "Knuckles" and (data.crit and S.Finisher or S.PunchHit) or (data.crit and S.Finisher or S.Hit)
		local tgt = data.target
		local at = (tgt and tgt:FindFirstChild("HumanoidRootPart")) or workspace
		playSound(hs, at, data.crit and 0.75 or 0.55)
		if data.attacker == player then
			addShake(data.mode == "Knuckles" and (data.crit and 0.95 or 0.4) or (data.crit and 0.5 or 0.25)) -- punches land heavier
			if UI then
				if data.killed and UI.killMarker then
					UI.killMarker()
					playSound(Config.Sounds.Finisher, at, 0.6)
				else
					UI.hitMarker(cfg.Color, data.crit)
				end
			end
		end
		local tgt = data.target
		if tgt and tgt == player.Character then
			addShake(0.4)
			-- point at whoever hit you
			local src = data.from or tgt:GetAttribute("LastHitFrom")
			if typeof(src) == "Vector3" and UI and UI.hitDirection then UI.hitDirection(src) end
		end
	elseif kind == "Reload" then
		if char then
			local rig = getRig(char)
			local root = char:FindFirstChild("HumanoidRootPart")
			-- the pose and clicks are authored for 1.6 s; stretch them to the real reload time
			local ks = (tonumber(data.time) or 1.6) / 1.6
			rig.action6, rig.action, rig.actionMode, rig.actionStart = R6_RELOAD, nil, "Gun", os.clock()
			rig.actionScale = ks
			rig.reloadGen = (rig.reloadGen or 0) + 1
			local gen = rig.reloadGen
			-- hammer to half-cock so the cylinder turns freely
			rig.parts.Hammer.target = 14
			rig.hammerDropUntil = os.clock() + 1.35 * ks
			playSound(Config.Sounds.Reload, root, 0.5)
			local function live() return rigs[char] == rig and rig.reloadGen == gen end
			-- one chamber per thumbed round, each with a click
			for k = 1, 3 do
				task.delay((0.34 + k * 0.24) * ks, function()
					if not live() then return end
					rig.parts.Cylinder.target += 60
					playSound(Config.Sounds.EmptyClick, root, 0.25)
				end)
			end
			-- snapped shut: a flourish spin and the re-cock
			task.delay(1.24 * ks, function()
				if not live() then return end
				rig.parts.Cylinder.target += 540
				playSound(Config.Sounds.Recock or Config.Sounds.GunCock, root, 0.5)
			end)
		end
	elseif kind == "ReloadCancel" then
		if char then
			local rig = getRig(char)
			rig.reloadGen = (rig.reloadGen or 0) + 1
			if rig.action6 == R6_RELOAD then rig.action6 = nil end
			rig.hammerDropUntil = nil
		end
	elseif kind == "NoStamina" then
		flashStamina()
	elseif kind == "GunLocked" then
		if UI and UI.flashGunLocked then UI.flashGunLocked() end
	elseif kind == "Defended" then
		local c = data.char
		local root = c and c:FindFirstChild("HumanoidRootPart")
		local S = Config.Sounds
		local mine = c == player.Character
		if data.how == "Block" then
			playSound(S.KnuckleGrip, root, 0.65, 1.45)
			sparks(data.pos, nil, Color3.fromRGB(232, 226, 210), 10)
			floatText(data.pos, "BLOCK", Color3.fromRGB(232, 226, 214))
		elseif data.how == "Parry" then
			playSound(S.Finisher, root, 0.75, 1.5)
			burstRing(data.pos, Color3.fromRGB(232, 226, 214), 6, 0.3)
			floatText(data.pos, "PARRY", Color3.fromRGB(255, 214, 120))
			if mine then addShake(0.3); UI.notify("Parry · they're staggered", Color3.fromRGB(201, 162, 74)) end
		elseif data.how == "Dodge" then
			playSound(S.Vault, root, 0.5, 1.6)
			floatText(data.pos, "DODGE", Color3.fromRGB(201, 208, 217))
		elseif data.how == "GuardBreak" then
			playSound(S.Finisher, root, 0.75, 0.75)
			floatText(data.pos, "GUARD BROKEN", Color3.fromRGB(210, 31, 60))
			if mine then addShake(0.5); flashStamina() end
		end
	elseif kind == "Lifesteal" then
		-- a thread of red drawn from the fallen to the killer
		local a = data.from and data.from:FindFirstChild("HumanoidRootPart")
		local b = data.char and data.char:FindFirstChild("HumanoidRootPart")
		if a and b then
			local p0, p1 = a.Position, b.Position
			local d = (p1 - p0).Magnitude
			local thread = neon(Vector3.new(0.12, 0.12, d), CFrame.lookAt(p0, p1) * CFrame.new(0, 0, -d / 2), Color3.fromRGB(210, 31, 60))
			TweenService:Create(thread, TweenInfo.new(0.5), { Transparency = 1, Size = Vector3.new(0.02, 0.02, d) }):Play()
			Debris:AddItem(thread, 0.55)
		end
		if data.char == player.Character then UI.notify("+" .. tostring(data.amount) .. " siphoned", Color3.fromRGB(210, 31, 60)) end
	elseif kind == "Momentum" then
		UI.notify("Momentum strike", Color3.fromRGB(201, 162, 74))
	elseif kind == "Stunned" then
		local head = char and char:FindFirstChild("Head")
		if head then floatText(head.Position + Vector3.new(0, 1.5, 0), "STAGGERED", Color3.fromRGB(255, 214, 120)) end
		if char == player.Character then UI.notify("Staggered", Color3.fromRGB(210, 31, 60)) end
	elseif kind == "Empty" then
		if char then playSound(Config.Sounds.EmptyClick, char:FindFirstChild("HumanoidRootPart"), 0.6) end
	end
end)

--------------------------------------------------------------------------- HUD (built by the ApacheUI module)
UI = require(script.Parent:WaitForChild("ApacheUI"))
local crosshair = UI.crosshair
local currentMode: string? = nil
local function refreshHud() UI.setMode(currentMode) end
local function refreshAmmo()
	local char = player.Character
	local tool = (char and getTool(char)) or player.Backpack:FindFirstChild(Config.ToolName)
	if tool then
		UI.setAmmo(tool:GetAttribute("Ammo") or Config.Modes.Gun.ClipSize, Config.Modes.Gun.ClipSize, tool:GetAttribute("Reloading") == true)
	end
end
local function startCooldown(mode: string, duration: number) UI.cooldown(mode, duration) end
flashStamina = function() UI.flashStamina() end
UI.onModeTapped = function(name: string) SetMode:FireServer(name) end

-- boss bar: the nearest engaged boss within 100 studs
do
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then return end
		acc = 0
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local best, bd = nil, 100
		if root then
			for _, n in ipairs(CollectionService:GetTagged("ApacheNPC")) do
				local h = n:FindFirstChildOfClass("Humanoid")
				local r = n:FindFirstChild("HumanoidRootPart") :: BasePart?
				if n:GetAttribute("Boss") and h and h.Health > 0 and r and n:GetAttribute("ApacheMode") then
					local d = (r.Position - root.Position).Magnitude
					if d < bd then best, bd = n, d end
				end
			end
		end
		UI.setBoss(best)
	end)
end

-- gameplay feedback: no jumping you can't pay for (the server charges it), sprint FOV kick
RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and hum) then return end
	local maxSt = char:GetAttribute("MaxStamina") or ST.Max
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, (char:GetAttribute("Stamina") or maxSt) >= ST.JumpCost)
	local fovGoal = (char:GetAttribute("Dashing") and 86) or (char:GetAttribute("Rush") and 80) or (char:GetAttribute("Sprinting") and 78) or 70
	camera.FieldOfView += (fovGoal - camera.FieldOfView) * (1 - math.exp(-8 * dt))
end)

--------------------------------------------------------------------------- local character
local lastAttack = 0
local heldAttack: ((boolean?) -> boolean)? = nil -- the current tool's attack, for hold-to-attack and the click buffer
local clickBufferedAt = -1
local function onCharacter(char: Model)
	getRig(char)
	currentMode = nil
	refreshHud()
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local function cqChanged()
		if UI and UI.setCloseQuarters then UI.setCloseQuarters(char:GetAttribute("CloseQuarters") == true, char:GetAttribute("CQReason")) end
	end
	char:GetAttributeChangedSignal("CloseQuarters"):Connect(cqChanged)
	char:GetAttributeChangedSignal("CQReason"):Connect(cqChanged)
	task.defer(cqChanged)
	-- death: the camera follows the falling body
	local humD = char:WaitForChild("Humanoid") :: Humanoid
	humD.Died:Connect(function()
		if player.Character ~= char then return end -- a late Died from the old body must not steal the new camera
		local head = char:FindFirstChild("Head")
		if head then camera.CameraSubject = head end
	end)
	char:GetAttributeChangedSignal("ApacheMode"):Connect(function()
		if blockHeld and char:GetAttribute("ApacheMode") ~= "Knuckles" then blockHeld = false; Defend:FireServer("Block", false) end
		local prevMode = currentMode
		currentMode = char:GetAttribute("ApacheMode")
		getRig(char).combo = 0
		if currentMode and currentMode ~= prevMode then -- no attacking until the draw has played out (the server checks it too)
			local lock = prevMode == nil and Config.Holster.DrawAttackLock or Config.Holster.SwapAttackLock
			getRig(char).attackLockUntil = os.clock() + lock
			startCooldown(currentMode, lock)
		end -- a new weapon starts a new combo (the server does the same)
		player:SetAttribute("ApacheCombo", 0)
		hum.AutoRotate = currentMode == nil
		refreshHud()
		refreshAmmo()
	end)
	local function hookTool(tool: Instance)
		if tool.Name ~= Config.ToolName or not tool:IsA("Tool") then return end
		-- the tool moves between hand and backpack on every draw / holster: hook it once, not on every move
		if not tool:GetAttribute("ApacheHooked") then
			tool:SetAttribute("ApacheHooked", true)
			tool:GetAttributeChangedSignal("Ammo"):Connect(refreshAmmo)
			tool:GetAttributeChangedSignal("Reloading"):Connect(refreshAmmo)
			-- returns true when an attack went out (false: on cooldown, out of stamina, reloading ...)
			local function doAttack(auto: boolean?): boolean
				local mode = char:GetAttribute("ApacheMode")
				local cfg = Config.Get(mode)
				if not cfg or (UI and UI.shopOpen) or tool.Parent ~= char then return false end
				local now = os.clock()
				local rigc = getRig(char)
				local nextCombo = (now - (rigc.lastSwing or 0) > (cfg.ComboWindow or 1)) and 1 or (rigc.combo or 0) + 1
				if now - lastAttack < Config.AttackCooldown(mode, nextCombo - 1) then return false end -- longer after a 3rd punch
				if now < (rigc.attackLockUntil or 0) then return false end -- still drawing it
				-- stamina gate (the server re-checks; this keeps the animation from playing when it would be refused)
				local fires = mode ~= "Gun" or (not tool:GetAttribute("Reloading") and (tool:GetAttribute("Ammo") or 0) > 0)
				if fires and (char:GetAttribute("Stamina") or ST.Max) < Config.AttackCost(mode, nextCombo) then
					if not auto then flashStamina() end
					return false
				end
				if mode == "Gun" and tool:GetAttribute("Reloading") then return false end
				if auto and mode == "Gun" and (tool:GetAttribute("Ammo") or 0) <= 0 then return false end -- holding fire on empty: no click spam
				lastAttack = now
				startCooldown(mode, Config.AttackCooldown(mode, nextCombo))
				local aim: Vector3? = nil
				if mode == "Gun" then
					local mp = UserInputService:GetMouseLocation()
					local ray = camera:ViewportPointToRay(mp.X, mp.Y)
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { char }
					local r = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
					aim = r and r.Position or (ray.Origin + ray.Direction * 500)
					if (tool:GetAttribute("Ammo") or 1) > 0 then playAction(char, "Gun") end
				else
					-- predict the combo index locally for instant animation
					local rig = getRig(char)
					if now - (rig.lastSwing or 0) > (cfg.ComboWindow or 1) then rig.combo = 0 end
					rig.combo = (rig.combo or 0) + 1
					rig.lastSwing = now
					if mode == "Knuckles" then -- for the counter (ApacheCombo)
						player:SetAttribute("ApacheComboAt", now)
						player:SetAttribute("ApacheCombo", rig.combo)
					end
					playAction(char, mode, rig.combo)
					local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
					-- assist: turn onto the nearest enemy just off-centre so the swing reads right (the server assists too)
					if root then
						local best, bd = nil, (cfg.Range or 5) + 2
						for c in pairs(rigs) do
							if c ~= char then
								local h = c:FindFirstChildOfClass("Humanoid")
								local r = c:FindFirstChild("HumanoidRootPart") :: BasePart?
								if h and h.Health > 0 and r then
									local flat = Vector3.new(r.Position.X - root.Position.X, 0, r.Position.Z - root.Position.Z)
									local d = flat.Magnitude
									if d < bd and d > 0.5 and flat.Unit:Dot(root.CFrame.LookVector) > math.cos(math.rad(60)) then best, bd = r, d end
								end
							end
						end
						if best then root.CFrame = CFrame.lookAt(root.Position, Vector3.new(best.Position.X, root.Position.Y, best.Position.Z)) end
					end
					if (mode == "Knife" or mode == "Knuckles") and cfg.Lunge and root then
						local look = root.CFrame.LookVector
						root.AssemblyLinearVelocity += Vector3.new(look.X, 0, look.Z).Unit * cfg.Lunge
					end
				end
				Attack:FireServer(aim)
				return true
			end
			tool.Activated:Connect(function()
				-- a click a moment early is kept and fires the instant the cooldown ends
				if not doAttack(false) then clickBufferedAt = os.clock() end
			end)
			heldAttack = doAttack
		end
		refreshAmmo()
	end
	char.ChildAdded:Connect(hookTool)
	player.Backpack.ChildAdded:Connect(hookTool)
	for _, t in ipairs(player.Backpack:GetChildren()) do hookTool(t) end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then onCharacter(player.Character) end

-- hold the mouse to keep swinging / firing; a click up to 0.18 s early is buffered instead of eaten by the cooldown
do
	local lmbHeld = false
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then lmbHeld = true end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then lmbHeld = false end
	end)
	RunService.Heartbeat:Connect(function()
		if not heldAttack then return end
		local buffered = os.clock() - clickBufferedAt < 0.18
		if (lmbHeld or buffered) and heldAttack(true) then clickBufferedAt = -1 end
	end)
end

-- crosshair bloom: shows the extra spread the server applies while dashing / weaving / airborne / sprinting
do
	local vis = 0
	RunService.RenderStepped:Connect(function(dt)
		local c = player.Character
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (c and r and UI and UI.setSpread) then return end
		local MS = Config.MoveSpread
		local t = 0
		if c:GetAttribute("Dashing") then t = math.max(t, MS.Dash) end
		if c:GetAttribute("Dodging") then t = math.max(t, MS.Dodge) end
		-- off the ground only: walking up or down stairs isn't jumping
		local h = c:FindFirstChildOfClass("Humanoid")
		if h and h.FloorMaterial == Enum.Material.Air and math.abs(r.AssemblyLinearVelocity.Y) > 3 then t = math.max(t, MS.Air) end
		if c:GetAttribute("Sprinting") then t = math.max(t, MS.Sprint) end
		vis += (t - vis) * (1 - math.exp(-(t > vis and 20 or 5) * dt))
		UI.setSpread(vis)
	end)
end

-- face the cursor while a mode is active: turn toward the world point under the mouse (in first person or shift-lock
-- the mouse is centred, so this is simply the view direction)
local faceParams = RaycastParams.new()
faceParams.FilterType = Enum.RaycastFilterType.Exclude
RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if crosshair.Visible then
		local mp = UserInputService:GetMouseLocation()
		crosshair.Position = UDim2.fromOffset(mp.X, mp.Y)
	end
	if not (root and hum) or not currentMode or hum.Sit or hum.Health <= 0 or (UI and UI.shopOpen) then return end
	-- shift-locked (always the case with a mode drawn): face the camera's flat heading. Facing the ray's hit point fed
	-- back on itself when looking straight down (the shoulder offset turns with you, which moves the hit point, which
	-- turns you again...) and spun the character. Near-vertical views keep the current facing.
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		local look = camera.CFrame.LookVector
		if math.abs(look.Y) > 0.97 then return end
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 1e-3 then return end
		local goalL = CFrame.lookAt(root.Position, root.Position + flatLook)
		root.CFrame = root.CFrame:Lerp(goalL, 1 - math.exp(-30 * dt))
		return
	end
	local mp = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mp.X, mp.Y)
	faceParams.FilterDescendantsInstances = { char :: Model, camera }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 800, faceParams)
	local point: Vector3
	if hit then
		point = hit.Position
	elseif ray.Direction.Y < -0.02 then
		-- cursor over empty ground/void: use the plane at the character's height
		point = ray.Origin + ray.Direction * ((root.Position.Y - ray.Origin.Y) / ray.Direction.Y)
	else
		point = ray.Origin + ray.Direction * 800 -- sky: face along the cursor ray
	end
	-- measured from where the camera is centred, which turning can't move (while a shoulder offset is easing out, or a menu
	-- has freed the mouse from shift lock, that isn't the body)
	local centre = root.CFrame * hum.CameraOffset
	local flat = Vector3.new(point.X - centre.X, 0, point.Z - centre.Z)
	if flat.Magnitude < 0.75 then return end -- cursor on top of yourself: keep the current facing
	local goal = CFrame.lookAt(root.Position, root.Position + flat)
	root.CFrame = root.CFrame:Lerp(goal, 1 - math.exp(-22 * dt))
end)

-- blocked-shot indicator: the server fires from the head toward the cursor point. If something sits between the head
-- and that point (hugging a corner in third person), show an X on the crosshair and mark where the round would land.
local blockParams = RaycastParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Exclude
RunService.RenderStepped:Connect(function()
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if currentMode ~= "Gun" or not head or not UI or UI.shopOpen then
		if UI and UI.setBlocked then UI.setBlocked(false) end
		return
	end
	local mp = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mp.X, mp.Y)
	blockParams.FilterDescendantsInstances = { char :: Model, camera }
	local r = workspace:Raycast(ray.Origin, ray.Direction * 500, blockParams)
	local aim = r and r.Position or (ray.Origin + ray.Direction * 500)
	local dir = aim - head.Position
	local hit = dir.Magnitude > 0.5 and workspace:Raycast(head.Position, dir, blockParams) or nil
	local blocked, impact = false, nil
	if hit and hit.Distance < dir.Magnitude - 1.5 and (hit.Position - aim).Magnitude > 2 then
		blocked = true
		local sp, onScreen = camera:WorldToViewportPoint(hit.Position)
		if onScreen then impact = Vector2.new(sp.X, sp.Y) end
	end
	UI.setBlocked(blocked, impact)
end)

--------------------------------------------------------------------------- input
-- looked up at press time, so rebinding in Settings (Config.Keys, see Apache.Keybinds) applies at once
local KEY_TO_MODE = setmetatable({}, { __index = function(_, kc)
	for _, name in ipairs({ "Gun", "Knife", "Knuckles" }) do if Config.Keys[name] == kc then return name end end
	return nil
end })
-- F: knuckles = hold to block (tap it right as a hit lands to parry); knife = weave (A/D picks the side, else a back-step)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Config.Defense.Key then return end
	if UI and UI.shopOpen then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then return end
	if currentMode == "Knuckles" then
		if os.clock() - blockEndAt < Config.Defense.BlockCooldown then return end -- the guard needs a moment before it can go up again
		blockHeld = true
		Defend:FireServer("Block", true)
	elseif currentMode == "Knife" then
		local right = root.CFrame.RightVector
		local side = hum.MoveDirection:Dot(right)
		local dir = math.abs(side) > 0.3 and right * math.sign(side) or -root.CFrame.LookVector
		if MoveLayer.dodge(dir) then Defend:FireServer("Dodge") end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Config.Defense.Key and blockHeld then
		blockHeld = false
		blockEndAt = os.clock()
		player:SetAttribute("ApacheBlockReady", blockEndAt + Config.Defense.BlockCooldown) -- for the BLOCK chip (ApacheCooldowns)
		Defend:FireServer("Block", false)
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	local mode = KEY_TO_MODE[input.KeyCode]
	if mode then
		SetMode:FireServer(mode)
	elseif input.KeyCode == Config.Keys.Reload then
		Reload:FireServer()
	elseif input.KeyCode == Config.Keys.Sprint then
		Sprint:FireServer(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Config.Keys.Sprint then Sprint:FireServer(false) end
end)

--------------------------------------------------------------------------- first-person viewmodel
-- When the camera is zoomed into first person, the world tool is hidden for the local player and an anchored copy of
-- the weapon plus the player's own arms is drawn in front of the camera. It reads the same mode, springs (blade,
-- trigger, hammer, cylinder), combo and reload state as the third-person rig, so every mechanic matches.
local V3 = Vector3.new
local function eul(v: Vector3?): CFrame
	if not v then return CFrame.identity end
	return CFrame.fromEulerAnglesYXZ(rad(v.X), rad(v.Y), rad(v.Z))
end

-- weapon pose (Handle = cylinder axis) relative to the camera; rot = {pitch, yaw, roll} degrees
local VM_POSE = {
	Gun = { pos = V3(0.78, -0.55, -2.35), rot = V3(3, 11, -4) },
	Knife = { pos = V3(1.0, -0.85, -2.2), rot = V3(20, 30, -32) }, -- canted so the blade reads against the sky
	Knuckles = nil :: any, -- below
}
do -- the fist goes here, palm-down and tipped up so the rings read from above; the weapon sits in it the same way as in third person (Config.KnuckleGrip)
	local cf = CFrame.new(0.62, -0.66, -2) * eul(V3(46, 8, 78)) * Config.KnuckleGrip:Inverse()
	local x, y, z = cf:ToEulerAnglesYXZ()
	VM_POSE.Knuckles = { pos = cf.Position, rot = V3(math.deg(x), math.deg(y), math.deg(z)) }
end
-- left hand: Gun = support hand relative to the right hand; others = camera-space position + roll
local VM_LEFT = {
	Gun = CFrame.new(-0.12, -0.12, 0.18) * CFrame.fromEulerAnglesYXZ(0, rad(-10), rad(25)),
	Knife = { pos = V3(-1.25, -1.5, -1.8), roll = 20 },
	Knuckles = { pos = V3(-1.0, -1.0, -2.0), roll = -90 },
}
-- attack keyframes: { duration, rightPos, rightRot, leftPos, leftRot } (offsets from the hold, camera axes)
local VM_ACTIONS = {
	Knife = {
		{ { 0.07, V3(0.35, 0.18, 0.1), V3(5, -40, -25) }, { 0.09, V3(-0.8, -0.08, -0.35), V3(-8, 55, -55) }, { 0.14 } },
		{ { 0.07, V3(-0.45, 0.12, 0.1), V3(5, 40, 25) }, { 0.09, V3(0.55, -0.12, -0.35), V3(-8, -55, 55) }, { 0.14 } },
		{ { 0.08, V3(0.05, 0, 0.35), V3(-5, 0, 0) }, { 0.08, V3(-0.25, 0.08, -0.95), V3(2, 8, 0) }, { 0.16 } },
	},
	Knuckles = {
		{ { 0.05, V3(0, -0.05, 0.22), V3(5, 0, 0) }, { 0.07, V3(-0.42, 0.3, -1.3), V3(-38, 6, 0) }, { 0.12 } },
		{ { 0.05, V3(0, 0, 0.05), nil, V3(-0.3, 0, 0.12), V3(0, -15, 0) },
			{ 0.08, V3(0, -0.05, 0.15), nil, V3(0.75, 0.32, -1.0), V3(-20, -40, 0) }, { 0.12 } },
		{ { 0.09, V3(0.1, -0.45, 0.1), V3(-20, 0, 0) }, { 0.09, V3(-0.35, 0.55, -0.95), V3(15, 10, 0) }, { 0.2 } },
	},
}

local vm = {
	model = nil :: Model?, tool = nil :: Tool?, built = nil :: any,
	action = nil :: any, actionMode = nil :: string?, actionStart = 0,
	recoil = spring(0), equip = spring(1), reload = spring(0), swayX = spring(0), swayY = spring(0),
	bobT = 0, lastMode = nil :: string?, visible = false, hidden = {} :: { BasePart },
	hand = 1, handWant = 1, handAt = 0, cross = 0, handPos = {} :: { [string]: Vector3 }, -- weapon hand (see Hand)
}

local VM_HAND_SCALE = V3(0.55, 0.7, 0.55)
local VM_ARM_SCALE = V3(0.6, 1, 0.6)
local VM_R6_SCALE = V3(0.55, 1.5, 0.55) -- R6 block arms: slimmer, and longer so the far end never shows on screen
local ARM_PARTS = { "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" }
local function attPos(part: Instance, name: string): Vector3
	local a = part:FindFirstChild(name)
	return (a and a:IsA("Attachment")) and a.Position or Vector3.zero
end

local function vmDestroy()
	if vm.model then vm.model:Destroy() end
	vm.model, vm.tool, vm.built, vm.visible = nil, nil, nil, false
end

local function vmBuild(char: Model, tool: Tool): boolean
	vmDestroy()
	vmToolRef = tool
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	local charHum = char:FindFirstChildOfClass("Humanoid")
	local r6 = charHum ~= nil and charHum.RigType == Enum.HumanoidRigType.R6
	local hand = char:FindFirstChild(r6 and "Right Arm" or "RightHand")
	if not (handle and hand) then return false end
	local model = Instance.new("Model")
	model.Name = "ApacheViewmodel"
	local function prep(p: BasePart)
		p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
		p.LocalTransparencyModifier = 0
	end
	local b = { roots = {}, meshes = {}, arms = {} }
	-- weapon: handle, hinge roots and meshes copied as anchored parts, posed by hand every frame
	local h = handle:Clone()
	for _, c in ipairs(h:GetChildren()) do if not c:IsA("Attachment") then c:Destroy() end end
	prep(h); h.Transparency = 1; h.Parent = model
	b.handle = h
	for _, name in ipairs({ "Cylinder", "Hammer", "Trigger", "Knuckles", "Blade" }) do
		local src = tool:FindFirstChild(name) :: BasePart?
		local motor = handle:FindFirstChild(name .. "Motor") :: Motor6D?
		if src and motor then
			local r = src:Clone()
			for _, c in ipairs(r:GetChildren()) do
				if not (c:IsA("Attachment") or c:IsA("Trail")) then c:Destroy() end
			end
			prep(r); r.Parent = model
			b.roots[name] = { part = r, c0 = motor.C0, c1inv = motor.C1:Inverse() }
		end
	end
	for _, src in ipairs(tool:GetChildren()) do
		if src:IsA("MeshPart") then
			local weld = src:FindFirstChildOfClass("WeldConstraint")
			local p0 = weld and weld.Part0
			if p0 then
				local m = src:Clone()
				for _, c in ipairs(m:GetChildren()) do if not c:IsA("SurfaceAppearance") then c:Destroy() end end
				prep(m); m.Parent = model
				table.insert(b.meshes, { part = m, root = p0.Name, offset = p0.CFrame:ToObjectSpace(src.CFrame) })
			end
		end
	end
	local bladeRoot = b.roots.Blade and b.roots.Blade.part
	if bladeRoot and not bladeRoot:FindFirstChildOfClass("Trail") then
		local a0, a1 = bladeRoot:FindFirstChild("BladeTrailBase"), bladeRoot:FindFirstChild("BladeTrailTip")
		if a0 and a1 then
			local tr = Instance.new("Trail")
			tr.Attachment0 = a0; tr.Attachment1 = a1
			tr.Color = Config.TrailSequence(player:GetAttribute("Trail"), Config.Modes.Knife.Color)
			tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
			tr.Lifetime = 0.12; tr.LightEmission = 1; tr.FaceCamera = true
			tr.Parent = bladeRoot
		end
	end
	local trail = bladeRoot and bladeRoot:FindFirstChildOfClass("Trail")
	if trail then trail.Enabled = false end
	b.trail = trail
	b.muzzle = h:FindFirstChild("Muzzle")
	-- arms: copies of the player's own arm parts (so skin tone, meshes and shirt carry over)
	local hum = Instance.new("Humanoid")
	-- classic Shirt/Pants only composite onto the copied parts when the rig type matches the avatar's
	hum.RigType = r6 and Enum.HumanoidRigType.R6 or Enum.HumanoidRigType.R15
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.RequiresNeck = false
	hum.Parent = model
	if r6 then
		-- R6: two block arms, posed from the grip point back to an off-screen shoulder
		for _, name in ipairs({ "Right Arm", "Left Arm" }) do
			local src = char:FindFirstChild(name) :: BasePart?
			if not src then model:Destroy(); return false end
			local p = src:Clone()
			p.Size = src.Size * VM_R6_SCALE
			for _, c in ipairs(p:GetChildren()) do
				if not (c:IsA("SurfaceAppearance") or c:IsA("SpecialMesh")) then c:Destroy() end
			end
			prep(p); p.Transparency = 0; p.Massless = true
			p.Parent = model
			b.arms[name] = { part = p, half = p.Size.Y / 2 }
		end
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Shirt") or c:IsA("BodyColors") then c:Clone().Parent = model end
		end
		b.r6 = true
	else
	for _, name in ipairs(ARM_PARTS) do
		local src = char:FindFirstChild(name) :: BasePart?
		if not src then vmDestroy(); model:Destroy(); return false end
		local side = name:sub(1, 4) == "Left" and "Left" or "Right"
		-- slimmer than the avatar so blocky hands don't cover the weapon (lengths are kept)
		local sc = name:find("Hand") and VM_HAND_SCALE or VM_ARM_SCALE
		local info = {
			shoulder = attPos(src, side .. "ShoulderRigAttachment") * sc,
			elbow = attPos(src, side .. "ElbowRigAttachment") * sc,
			wrist = attPos(src, side .. "WristRigAttachment") * sc,
			grip = (src:FindFirstChild(side .. "GripAttachment") :: Attachment?),
		}
		if info.grip then info.grip = CFrame.new(info.grip.Position * sc) * info.grip.CFrame.Rotation end
		local p = src:Clone()
		p.Size = src.Size * sc
		for _, c in ipairs(p:GetChildren()) do
			if not (c:IsA("SurfaceAppearance") or c:IsA("SpecialMesh")) then c:Destroy() end
		end
		prep(p); p.Transparency = 0; p.Massless = true
		p.Parent = model
		info.part = p
		b.arms[name] = info
	end
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Shirt") or c:IsA("BodyColors") then c:Clone().Parent = model end
	end
	local ru, rl = b.arms.RightUpperArm, b.arms.RightLowerArm
	local lu, ll = b.arms.LeftUpperArm, b.arms.LeftLowerArm
	b.lenR = { (ru.shoulder - ru.elbow).Magnitude, (rl.elbow - rl.wrist).Magnitude }
	b.lenL = { (lu.shoulder - lu.elbow).Magnitude, (ll.elbow - ll.wrist).Magnitude }
	b.gripInv = (b.arms.RightHand.grip or CFrame.new(0, -0.15, 0) * CFrame.Angles(-math.pi / 2, 0, 0)):Inverse()
	end -- R6 / R15 arms
	-- outline in the mode colour, like the character outline
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1; hl.OutlineTransparency = 0.3
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = model
	b.highlight = hl
	model.Parent = camera
	vm.model, vm.tool, vm.built = model, tool, b
	vm.hidden = {}
	for _, d in ipairs(tool:GetDescendants()) do if d:IsA("BasePart") then table.insert(vm.hidden, d) end end
	return true
end

vmOnAction = function(mode: string, combo: number?)
	if mode == "Gun" then
		vm.recoil.v += 16
		return
	end
	local seqs = VM_ACTIONS[mode]
	if not seqs then return end
	vm.action = seqs[((combo or 1) - 1) % #seqs + 1]
	vm.actionMode = mode
	vm.actionStart = os.clock()
	local b = vm.built
	if mode == "Knife" and b and b.trail then
		b.trail.Enabled = true
		task.delay(0.22, function() if b.trail then b.trail.Enabled = false end end)
	end
end
vmMuzzle = function()
	return (vm.visible and vm.built) and vm.built.muzzle or nil
end

local function isFirstPerson(): boolean
	if player.CameraMode == Enum.CameraMode.LockFirstPerson then return true end
	return (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1.1
end

-- two-bone IK: elbow position for a shoulder -> wrist chain bending toward pole
local function solveElbow(sh: Vector3, wrist: Vector3, l1: number, l2: number, pole: Vector3): Vector3
	local d = wrist - sh
	local dist = math.clamp(d.Magnitude, 0.05, l1 + l2 - 0.001)
	local n = d.Magnitude > 1e-4 and d.Unit or -Vector3.zAxis
	local a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
	local hgt = math.sqrt(math.max(l1 * l1 - a * a, 0))
	local p = pole - n * pole:Dot(n)
	p = p.Magnitude > 1e-4 and p.Unit or Vector3.yAxis
	return sh + n * a + p * hgt
end

-- place a limb part so its two joint attachments sit on top/bot
local function placeSegment(part: BasePart, topAtt: Vector3, botAtt: Vector3, top: Vector3, bot: Vector3, xHint: Vector3)
	local up = top - bot
	if up.Magnitude < 1e-4 then return end
	up = up.Unit
	local x = xHint - up * xHint:Dot(up)
	x = x.Magnitude > 1e-4 and x.Unit or up:Cross(Vector3.zAxis).Unit
	local rot = CFrame.fromMatrix(Vector3.zero, x, up, x:Cross(up))
	part.CFrame = rot + ((top + bot) / 2 - rot:VectorToWorldSpace((topAtt + botAtt) / 2))
end

local function poseArm(b, side: string, shoulder: Vector3, handCF: CFrame, pole: Vector3)
	local up, low, hand = b.arms[side .. "UpperArm"], b.arms[side .. "LowerArm"], b.arms[side .. "Hand"]
	local len = side == "Right" and b.lenR or b.lenL
	hand.part.CFrame = handCF
	local wrist = handCF * hand.wrist
	-- the hands sit further from the camera than the arms can reach; slide the (off-screen) shoulder along the
	-- shoulder->wrist line so the chain always reaches with a slight bend. This keeps hand, forearm and upper arm joined.
	local reach = (len[1] + len[2]) * 0.93
	local toShoulder = shoulder - wrist
	if toShoulder.Magnitude > reach then shoulder = wrist + toShoulder.Unit * reach end
	local elbow = solveElbow(shoulder, wrist, len[1], len[2], pole)
	placeSegment(low.part, low.elbow, low.wrist, elbow, wrist, handCF.XVector)
	placeSegment(up.part, up.shoulder, up.elbow, shoulder, elbow, handCF.XVector)
end

-- sample the current attack keyframes -> right/left offsets
local function sampleAction(now: number)
	local seq = vm.action
	if not seq then return nil end
	local e = now - vm.actionStart
	local acc = 0
	local prev = {}
	for _, k in ipairs(seq) do
		if e <= acc + k[1] then
			local p = (e - acc) / k[1]
			p = p * p * (3 - 2 * p) -- smoothstep: no velocity jumps at keyframes
			local function mix(i) return (prev[i] or Vector3.zero):Lerp(k[i] or Vector3.zero, p) end
			return mix(2), mix(3), mix(4), mix(5)
		end
		acc += k[1]
		prev = k
	end
	vm.action = nil
	return nil
end

-- R6 viewmodel arms: each block arm runs from its hand end back toward an off-screen shoulder anchor (classic R6
-- style). The weapon keeps its own angle at the end of the arm, which reads as a hidden wrist.
local VM_LEFT_R6 = {
	Gun = V3(-0.3, -0.78, 0.66), -- handle space: support hand cupping under the rings
	Knife = V3(-1.15, -1.3, -1.9), -- camera space: low guard
	Knuckles = V3(-0.8, -0.62, -2.2), -- camera space: left fist up in guard
}
local VM_SHOULDER_R6 = { Right = V3(1.3, -2.2, 0.5), Left = V3(-1.3, -2.2, 0.5) }
local function placeBlockArm(arm, handPos: Vector3, shoulder: Vector3, xHint: Vector3)
	local up = shoulder - handPos
	if up.Magnitude < 1e-3 then return end
	up = up.Unit
	local x = xHint - up * xHint:Dot(up)
	x = x.Magnitude > 1e-3 and x.Unit or up:Cross(Vector3.zAxis).Unit
	local rot = CFrame.fromMatrix(Vector3.zero, x, up, x:Cross(up))
	arm.part.CFrame = rot + (handPos + up * arm.half) -- the arm's bottom face sits on the hand point
end
-- `held` is the weapon's camera-space pose as if held in the right hand; handleCF is where it really is
local function poseR6Viewmodel(b, camCF: CFrame, held: CFrame, handleCF: CFrame, grip: CFrame, mode: string, aPosL: Vector3?, bob: Vector3, eq: number, dt: number)
	local left = vm.hand == -1
	local main, off = left and "Left" or "Right", left and "Right" or "Left"
	local hp = vm.handPos
	-- the fist sits on the ring grip; just after changing hands it slides over from where it was
	local gripPoint = camCF:PointToObjectSpace((handleCF * grip).Position)
	local k = math.clamp((os.clock() - vm.handAt) / Hand.BLEND, 0, 1)
	hp[main] = (k < 1 and hp[main]) and hp[main]:Lerp(gripPoint, k) or gripPoint
	placeBlockArm(b.arms[main .. " Arm"], camCF * hp[main], camCF * VM_SHOULDER_R6[main], camCF:VectorToWorldSpace((left and Hand.mirror(held * grip) or held * grip).XVector))
	local target: Vector3
	if mode == "Gun" then
		target = held * VM_LEFT_R6.Gun
		-- reloading: the support hand goes to the cylinder and works the rounds in
		local rl = vm.reload.x
		if rl > 0.01 then
			local t = os.clock()
			local cyl = held * V3(-0.46, 0.1 + math.sin(t * 15) * 0.07, -0.08 + math.cos(t * 15) * 0.05)
			target = target:Lerp(cyl, math.clamp(rl, 0, 1))
		end
	else
		target = VM_LEFT_R6[mode] + (aPosL or Vector3.zero) + bob * 0.8 + V3(0, -0.9 * eq, 0)
	end
	if left then target = V3(-target.X, target.Y, target.Z) end
	-- ease the support hand between holds in camera space (turning the camera never lags it)
	hp[off] = hp[off] and hp[off]:Lerp(target, 1 - math.exp(-16 * dt)) or target
	placeBlockArm(b.arms[off .. " Arm"], camCF * hp[off], camCF * VM_SHOULDER_R6[off], camCF.XVector)
end

RunService:BindToRenderStep("ApacheViewmodel", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local tool = char and getTool(char)
	local fp = isFirstPerson()
	-- keep drawing the viewmodel for a moment after holstering so it can drop away instead of vanishing
	local rigL = char and getRig(char)
	local holsteringL = rigL ~= nil and currentMode == nil and rigL.holsterStart ~= nil
		and (os.clock() - rigL.holsterStart) < Config.Holster.HolsterSwap
	local mode = currentMode or (holsteringL and rigL.lastMode) or nil
	local want = fp and mode ~= nil and tool ~= nil and hum ~= nil and hum.Health > 0 and root ~= nil

	-- over-the-shoulder offset only makes sense in third person
	if hum then
		-- shift lock = over a shoulder (Q swaps sides); the gun sits a touch higher and wider. Unlocked, the camera stays centred:
		-- the offset turns with the body, so facing the cursor moved the cursor's point, which turned the body again (it spun)
		local goal = Vector3.zero
		if player:GetAttribute("ApacheShiftLock") and not fp then
			local base = mode == "Gun" and Config.GunCameraOffset or Vector3.new(1.75, 0.2, 0)
			local side = (player:GetAttribute("ApacheShoulder") :: number?) or 1
			goal = Vector3.new(base.X * side, base.Y, base.Z)
		end
		hum.CameraOffset = hum.CameraOffset:Lerp(goal, 1 - math.exp(-12 * dt))
	end

	if tool and vm.tool == tool then
		local hideTool = want or (rigL ~= nil and rigL.toolHidden == true)
		for _, p in ipairs(vm.hidden) do p.LocalTransparencyModifier = hideTool and 1 or 0 end
	end
	if not want then
		if vm.model and vm.model.Parent then vm.model.Parent = nil end
		vm.visible = false
		return
	end
	local skinKey = tostring((tool :: Tool):GetAttribute("Skin")) .. "/" .. tostring(player:GetAttribute("Trail"))
	if vm.tool ~= tool or not vm.built or vm.skinKey ~= skinKey then
		vm.skinKey = skinKey
		if not vmBuild(char :: Model, tool :: Tool) then return end
		vm.lastMode = nil
	end
	local b = vm.built
	if vm.model and vm.model.Parent ~= camera then vm.model.Parent = camera end
	if not vm.visible then vm.equip.x = 1; vm.equip.v = 0 end
	vm.visible = true
	if vm.lastMode ~= mode then
		vm.swapAt = os.clock() -- start a soft dip; the spring carries it, no teleport
		vm.lastMode = mode
		vm.action = nil
		b.highlight.OutlineColor = Config.Modes[mode].Color
	end

	-- springs
	-- mode swap: dip briefly while the pose blends across, then rise back (spring-driven)
	vm.equip.target = holsteringL and 1.3 or ((os.clock() - (vm.swapAt or 0) < 0.12) and 0.5 or 0)
	vm.reload.target = (mode == "Gun" and tool:GetAttribute("Reloading")) and 1 or 0
	stepSpring(vm.equip, dt, 140, 22)
	stepSpring(vm.recoil, dt, 260, 22)
	stepSpring(vm.reload, dt, 90, 16)
	local md = UserInputService:GetMouseDelta()
	vm.swayX.target = math.clamp(-md.X * 0.12, -5, 5)
	vm.swayY.target = math.clamp(-md.Y * 0.12, -5, 5)
	stepSpring(vm.swayX, dt, 140, 16)
	stepSpring(vm.swayY, dt, 140, 16)
	-- knuckles guard (F held): both fists come up high and in front of the face
	vm.block = vm.block or { x = 0, v = 0, target = 0 }
	vm.block.target = (mode == "Knuckles" and (blockHeld or (char :: Model):GetAttribute("Blocking") == true)) and 1 or 0
	stepSpring(vm.block, dt, 260, 26)
	local bw = math.max(vm.block.x, 0)
	local vel = (root :: BasePart).AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	vm.bobT += dt * math.min(speed, 24) * 0.75
	local bobAmt = math.min(speed / 16, 1)
	local bob = V3(math.sin(vm.bobT) * 0.035, -math.abs(math.cos(vm.bobT)) * 0.03, 0) * bobAmt

	-- right hand / weapon
	-- blend between mode holds instead of jumping to the new pose
	local tgt = VM_POSE[mode]
	local kp = 1 - math.exp(-10 * dt)
	vm.pp = vm.pp and vm.pp:Lerp(tgt.pos, kp) or tgt.pos
	vm.pr = vm.pr and vm.pr:Lerp(tgt.rot, kp) or tgt.rot
	local pose = { pos = vm.pp, rot = vm.pr }
	local aPosR, aRotR, aPosL, aRotL = sampleAction(os.clock())
	if vm.actionMode ~= mode then aPosR, aRotR, aPosL, aRotL = nil, nil, nil, nil end
	-- springs on top of the keyframes so swings ease in, overshoot a touch and settle instead of snapping
	vm.sm = vm.sm or { pR = { x = Vector3.zero, v = Vector3.zero }, rR = { x = Vector3.zero, v = Vector3.zero },
		pL = { x = Vector3.zero, v = Vector3.zero }, rL = { x = Vector3.zero, v = Vector3.zero } }
	local function vstep(s, target: Vector3?, k: number, d: number): Vector3
		local a = ((target or Vector3.zero) - s.x) * k - s.v * d
		s.v += a * dt
		s.x += s.v * dt
		return s.x
	end
	aPosR = vstep(vm.sm.pR, aPosR, 560, 40)
	aRotR = vstep(vm.sm.rR, aRotR, 520, 38)
	aPosL = vstep(vm.sm.pL, aPosL, 520, 38) + V3(0.3, 0.62, 0.55) * bw
	aRotL = vstep(vm.sm.rL, aRotL, 480, 36)
	local breathe = V3(math.sin(os.clock() * 1.7) * 0.006, math.sin(os.clock() * 1.3) * 0.012, 0) -- idle sway
	local eq, rc, rl = vm.equip.x, vm.recoil.x, vm.reload.x
	-- eq: 1 = down at the hip (draw / holster), 0 = up in the hold. Coming up it sweeps in from the lower right and rolls level
	local posR = pose.pos + (aPosR or Vector3.zero) + bob * (1 - 0.6 * bw) + breathe + V3(0.35 * eq, -0.9 * eq, 0.2 * eq) + V3(-0.12 * rl, 0.12 * rl, 0.08 * rc + 0.1 * rl)
		+ V3(-0.1, 0.55, 0.3) * bw
	-- weapon hand: cross = 0 right, 1 left; the arms trade places halfway across
	local side = b.r6 and Hand.sideOf(char :: Model) or 1
	if side ~= vm.handWant then vm.handWant, vm.swapAt, vm.crossAt = side, os.clock(), os.clock() end
	if vm.hand ~= side and os.clock() - (vm.crossAt or 0) > Hand.PASS then vm.hand, vm.handAt = side, os.clock() end
	local cg = side == -1 and 1 or 0
	vm.cross += (cg - vm.cross) * (1 - math.exp(-16 * dt))
	if math.abs(cg - vm.cross) < 0.002 then vm.cross = cg end
	local extra = (aRotR or Vector3.zero) + V3(-40 * eq + 9 * rc + 18 * rl + vm.swayY.x, vm.swayX.x * (1 - 2 * vm.cross) + 14 * rl - 10 * eq, 50 * rl + 35 * eq)
		+ V3(22, 6, 8) * bw
	local camCF = camera.CFrame
	local grip = (rigL :: any).gripCF or (tool :: Tool).Grip
	local held = CFrame.new(posR) * eul(extra) * eul(pose.rot)
	local handleCF = camCF * (vm.cross == 0 and held or held:Lerp(Hand.mirrorHandle(held, grip.Position), vm.cross))

	b.handle.CFrame = handleCF
	local rig = getRig(char :: Model)
	local angles = {
		Blade = Config.PartTransform("Blade", rig.parts.Blade.x), Trigger = Config.PartTransform("Trigger", rig.parts.Trigger.x),
		Hammer = Config.PartTransform("Hammer", rig.parts.Hammer.x), Cylinder = Config.PartTransform("Cylinder", rig.parts.Cylinder.x),
		Knuckles = Config.PartTransform("Rings", rig.parts.Rings.x) * Config.PartTransform("Knuckles", rig.parts.Knuckles.x),
	}
	local placed = { Handle = handleCF }
	for name, r in pairs(b.roots) do
		local cf = handleCF * r.c0 * angles[name] * r.c1inv
		r.part.CFrame = cf
		placed[name] = cf
	end
	for _, m in ipairs(b.meshes) do
		local base = placed[m.root]
		if base then m.part.CFrame = base * m.offset end
	end

	if b.r6 then
		poseR6Viewmodel(b, camCF, held, handleCF, grip, mode, aPosL, bob, eq, dt)
		return
	end
	local handR = handleCF * (rig.gripCF or (tool :: Tool).Grip) * b.gripInv
	poseArm(b, "Right", camCF * V3(1.1, -1.6, 0.2), handR, camCF:VectorToWorldSpace(V3(0.7, -1, 0.1)))

	-- left hand
	local handL: CFrame
	local shoulderL = camCF * V3(-1.1, -1.6, 0.2)
	if mode == "Gun" then
		handL = handR * VM_LEFT.Gun
	else
		local l = VM_LEFT[mode]
		local pos = camCF * (l.pos + (aPosL or Vector3.zero) + bob * 0.8 + V3(0, -0.9 * eq, 0))
		local yAxis = (shoulderL - pos).Unit
		local xAxis = camCF.XVector - yAxis * camCF.XVector:Dot(yAxis)
		xAxis = xAxis.Unit
		handL = CFrame.fromMatrix(pos, xAxis, yAxis, xAxis:Cross(yAxis)) * CFrame.Angles(0, rad(l.roll), 0)
		if aRotL then handL = CFrame.new(handL.Position) * eul(aRotL) * handL.Rotation end
	end
	-- left hand eases between holds (in camera space, so turning the camera never lags it)
	local lCam = camCF:ToObjectSpace(handL)
	vm.hl = vm.hl and vm.hl:Lerp(lCam, 1 - math.exp(-16 * dt)) or lCam
	handL = camCF * vm.hl
	poseArm(b, "Left", shoulderL, handL, camCF:VectorToWorldSpace(V3(-0.7, -1, 0.1)))
end)
