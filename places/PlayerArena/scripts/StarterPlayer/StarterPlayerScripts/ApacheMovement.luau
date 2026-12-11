-- ApacheMovement: active movement + a procedural animation layer for R6.
--  Moves (local player): E dash (any direction you're moving; keys are rebindable), LeftControl slide while running, Space vault over
--  waist-high cover. The client moves the character; the server charges stamina (Remotes.Move) and tells every client
--  so other players see the same dash / slide / vault poses.
--  Layer (every character, applied by ApacheClient after its weapon posing): lean with speed, bank into turns,
--  sprint arm pump, air tuck, landing dip, head stabilisation, and the dash / slide / vault poses. All of it is
--  pre-multiplied onto the joints' current Transform, so it blends with the default walk/run animations and the
--  weapon holds instead of replacing them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Remotes = Apache:WaitForChild("Remotes")
local Move: RemoteEvent = Remotes:WaitForChild("Move")
local Fx: RemoteEvent = Remotes:WaitForChild("Fx")
local MV = Config.Movement
local ST = Config.Stamina
-- slides and dashes stop at walls (only solid ones: visual stair steps are non-collide over a walkable ramp)
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
-- while a move drives the body, the Humanoid may not trip or ragdoll (hitting things at slide speed used to tip players over)
local function guardStates(hum: Humanoid, on: boolean)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, not on)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, not on)
end
local rad = math.rad

local M = {}

local function playSound(id: string?, parent: Instance?, volume: number, speed: number?)
	if not id or id == "" then return end
	local s = Instance.new("Sound")
	s.SoundId = id; s.Volume = volume; s.PlaybackSpeed = (speed or 1) * (0.95 + math.random() * 0.1)
	s.RollOffMaxDistance = 90
	s.Parent = parent or workspace
	s:Play()
	Debris:AddItem(s, 3)
end
local function smooth(t: number): number t = math.clamp(t, 0, 1); return t * t * (3 - 2 * t) end
local function approach(cur: number, target: number, rate: number, dt: number): number
	return cur + (target - cur) * (1 - math.exp(-rate * dt))
end

--------------------------------------------------------------------------- per-character layer state
type Layer = {
	lean: number, bank: number, side: number, air: number, land: number, landT: number, pump: number, phase: number,
	prevYaw: number?, wasAir: boolean, minVy: number,
	move: string?, moveT0: number, moveDir: Vector3,
}
local layers: { [Model]: Layer } = {}
local function layerOf(char: Model): Layer
	local l = layers[char]
	if not l then
		l = { lean = 0, bank = 0, side = 0, air = 0, land = 0, landT = 0, pump = 0, phase = 0, prevYaw = nil, wasAir = false,
			minVy = 0, move = nil, moveT0 = 0, moveDir = Vector3.new(0, 0, -1) }
		layers[char] = l
		char.AncestryChanged:Connect(function(_, p) if not p then layers[char] = nil end end)
	end
	return l
end

local MOVE_LEN = { Dash = 0.32, Slide = MV.SlideTime + 0.18, Vault = 0.5, Dodge = 0.36 }
local function startMove(char: Model, kind: string, dirLocal: Vector3)
	local l = layerOf(char)
	l.move, l.moveT0, l.moveDir = kind, os.clock(), dirLocal
end

-- pre-multiply a rotation / offset given in the joint's Part0 space
local function pre(m: Motor6D?, r: CFrame)
	if not m then return end
	local c0r = m.C0.Rotation
	m.Transform = (c0r:Inverse() * r * c0r) * m.Transform
end

-- blend a joint toward an absolute pose (given in the joint's Part0 space), replacing the animation underneath.
-- Used where an additive offset would fight the walk cycle (the slide).
local function over(m: Motor6D?, r: CFrame, w: number)
	if not m or w <= 0.001 then return end
	local c0r = m.C0.Rotation
	m.Transform = m.Transform:Lerp(c0r:Inverse() * r * c0r, math.min(w, 1))
end

local jointCache: { [Model]: { [string]: Motor6D } } = {}
local function joints(char: Model)
	local j = jointCache[char]
	if j and j.RootJoint and j.RootJoint.Parent then return j end
	j = {}
	for _, n in ipairs({ "RootJoint", "Neck", "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip" }) do
		local m = char:FindFirstChild(n, true)
		if m and m:IsA("Motor6D") then j[n] = m end
	end
	jointCache[char] = j
	return j
end

-- called by ApacheClient every PreSimulation after it has posed the weapon hold (armWeight = how much the weapon owns
-- the arms, 0..1)
function M.apply(char: Model, armWeight: number, dt: number, now: number)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root) or hum.RigType ~= Enum.HumanoidRigType.R6 then return end
	local j = joints(char)
	local l = layerOf(char)
	local free = 1 - math.clamp(armWeight, 0, 1)

	local vel = root.AssemblyLinearVelocity
	local lv = root.CFrame:VectorToObjectSpace(Vector3.new(vel.X, 0, vel.Z))
	local fwd, side = -lv.Z, lv.X
	local speed = math.sqrt(fwd * fwd + side * side)
	local state = hum:GetState()
	local inAir = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
	local sprinting = char:GetAttribute("Sprinting") == true and speed > 18

	-- yaw rate for banking
	local look = root.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local yawRate = 0
	if l.prevYaw then
		local d = (yaw - l.prevYaw + math.pi) % (2 * math.pi) - math.pi
		yawRate = d / math.max(dt, 1e-3)
	end
	l.prevYaw = yaw

	-- landing impulse from the fall speed
	if inAir then
		l.minVy = math.min(l.minVy, vel.Y)
	elseif l.wasAir then
		local impact = math.clamp((-l.minVy - 18) / 45, 0, 1)
		if impact > 0.05 then l.land, l.landT = impact, now end
		l.minVy = 0
	end
	l.wasAir = inAir

	-- smoothed locomotion terms
	l.lean = approach(l.lean, math.clamp(fwd / 24, -0.6, 1) * (sprinting and 14 or 7), 8, dt)
	l.side = approach(l.side, math.clamp(side / 20, -1, 1) * 6, 8, dt)
	l.bank = approach(l.bank, inAir and 0 or math.clamp(yawRate * speed * 0.012, -12, 12), 6, dt)
	l.air = approach(l.air, inAir and 1 or 0, inAir and 9 or 14, dt)
	l.pump = approach(l.pump, (sprinting and not inAir) and 1 or 0, 6, dt)
	l.phase += dt * speed * 0.38
	local landW = 0
	if l.land > 0 then
		local t = (now - l.landT) / 0.4
		if t >= 1 then l.land = 0 else landW = l.land * math.sin(math.min(t, 1) * math.pi) ^ 0.7 end
	end

	-- move poses (dash / slide / vault)
	local dashW, slideW, vaultW, dodgeW = 0, 0, 0, 0
	if l.move then
		local t = now - l.moveT0
		local len = MOVE_LEN[l.move] or 0.3
		if t > len then
			l.move = nil
		elseif l.move == "Dash" then
			dashW = math.sin(math.clamp(t / len, 0, 1) * math.pi) ^ 0.6
		elseif l.move == "Slide" then
			slideW = smooth(t / 0.12) * (1 - smooth((t - (len - 0.22)) / 0.22))
		elseif l.move == "Vault" then
			vaultW = math.sin(math.clamp(t / len, 0, 1) * math.pi)
		elseif l.move == "Dodge" then
			dodgeW = math.sin(math.clamp(t / len, 0, 1) * math.pi) ^ 0.5
		end
	end
	local dd = l.moveDir

	-- torso: lean forward (Rx negative), bank / strafe roll (Rz), slide leans back and drops
	local pitch = -l.lean - 6 * l.air - 12 * landW - 24 * dashW * math.max(-dd.Z, 0) + 14 * dashW * math.max(dd.Z, 0)
		- 26 * vaultW
	pitch += -10 * dodgeW + 10 * dodgeW * math.max(dd.Z, 0)
	local roll = l.bank - l.side - 18 * dashW * dd.X - 26 * dodgeW * dd.X
	local drop = -0.55 * landW + 0.2 * vaultW - 0.75 * dodgeW
	pre(j.RootJoint, CFrame.new(0, drop, 0) * CFrame.Angles(rad(pitch), 0, rad(roll)))
	-- head: keep the gaze level against most of the torso pitch / roll
	pre(j.Neck, CFrame.Angles(rad(-pitch * 0.7), 0, rad(-roll * 0.6)))

	-- legs (torso space; Rx positive swings a leg forward, Rz spreads it)
	local tuckR = 30 * l.air + 45 * vaultW + 25 * dashW
	local tuckL = -14 * l.air + 40 * vaultW - 30 * dashW
	pre(j["Right Hip"], CFrame.Angles(rad(tuckR + 18 * dodgeW), 0, rad(8 * landW + 14 * dodgeW)))
	pre(j["Left Hip"], CFrame.Angles(rad(tuckL - 10 * dodgeW), 0, rad(-8 * landW - 14 * dodgeW)))

	-- slide: a feet-first baseball slide that replaces the walk cycle instead of sitting on top of it.
	-- Torso leans back and sinks, the lead (right) leg stretches out ahead along the ground, the left leg folds
	-- out to the side, and a small scrape wobble fades as the slide loses speed.
	if slideW > 0.001 then
		local t = now - l.moveT0
		local spd = math.clamp(speed / 40, 0, 1)
		local wob = math.sin(t * 32) * 1.4 * spd
		local back = 46 + 6 * spd -- lean back harder while it's fast
		over(j.RootJoint, CFrame.new(0, -1.75, 0) * CFrame.Angles(rad(back), 0, rad(-6 + wob)), slideW)
		pre(j.Neck, CFrame.Angles(rad(-back * 0.8 * slideW), 0, rad(5 * slideW)))
		over(j["Right Hip"], CFrame.Angles(rad(back - 4), 0, rad(3)), slideW) -- out straight, heel on the ground
		over(j["Left Hip"], CFrame.Angles(rad(back - 30), 0, rad(-26)), slideW) -- folded out to the side
	end

	-- arms, only as far as the weapon isn't holding them: sprint pump, air balance, dash sweep, slide balance, vault reach
	if free > 0.01 then
		local s = math.sin(l.phase)
		local pumpR = l.pump * (12 + 38 * s)
		local pumpL = l.pump * (12 - 38 * s)
		local rArm = pumpR + 18 * l.air - 50 * dashW + 50 * slideW + 70 * vaultW -- slide: right arm forward for balance
		local lArm = pumpL + 18 * l.air - 50 * dashW - 42 * slideW + 70 * vaultW -- slide: left hand trails to the ground
		local spread = 14 * l.air + 10 * landW
		pre(j["Right Shoulder"], CFrame.Angles(rad(rArm * free), 0, rad((spread + 10 * slideW) * free)))
		pre(j["Left Shoulder"], CFrame.Angles(rad(lArm * free), 0, rad((-spread - 40 * slideW) * free)))
	end
end

--------------------------------------------------------------------------- local player: dash / slide / vault
local UI = nil
task.defer(function() UI = require(script.Parent:WaitForChild("ApacheUI")) end)
local me = { dashT0 = -10, dashDir = Vector3.zero, lastDash = -10, slideT0 = -10, slideDir = Vector3.zero, slideSpeed = 0,
	lastSlide = -10, sliding = false, dashing = false, lastVault = -10 }

local function charParts()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (char and hum and root) or hum.Health <= 0 then return nil end
	return char, hum, root
end
local function canAfford(char: Model, cost: number): boolean
	if (char:GetAttribute("Stamina") or ST.Max) >= cost and not char:GetAttribute("Exhausted") then return true end
	if UI and UI.flashStamina then UI.flashStamina() end
	return false
end
local function flatDir(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.05 then f = Vector3.new(fallback.X, 0, fallback.Z) end
	return f.Magnitude > 1e-3 and f.Unit or Vector3.new(0, 0, -1)
end

local function dash()
	local char, hum, root = charParts()
	if not char then return end
	local now = os.clock()
	if now - me.lastDash < MV.DashCooldown or me.sliding or (UI and UI.shopOpen) then return end
	if char:GetAttribute("ApacheMode") == "Knife" then return end -- the knife weaves (F) instead of dashing
	if not canAfford(char, MV.DashCost) then return end
	me.lastDash, me.dashT0, me.dashing = now, now, true
	player:SetAttribute("ApacheDashReady", now + MV.DashCooldown) -- cooldown HUD (ApacheCooldowns)
	guardStates(hum, true)
	me.guardUntil = now + MV.DashTime + 0.5
	me.dashDir = flatDir(hum.MoveDirection, root.CFrame.LookVector)
	char:SetAttribute("Dashing", true)
	startMove(char, "Dash", root.CFrame:VectorToObjectSpace(me.dashDir))
	playSound(Config.Sounds.Dash, root, 0.45, 1.5)
	Move:FireServer("Dash")
end

local function slide()
	local char, hum, root = charParts()
	if not char then return end
	local now = os.clock()
	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if me.sliding or not grounded or flat.Magnitude < MV.SlideMinSpeed or now - me.lastSlide < MV.SlideCooldown then return end
	if UI and UI.shopOpen then return end
	if not canAfford(char, MV.SlideCost) then return end
	me.sliding, me.lastSlide, me.slideT0 = true, now, now
	player:SetAttribute("ApacheSlideReady", now + MV.SlideCooldown)
	guardStates(hum, true)
	me.guardUntil = now + MV.SlideTime + 0.5
	me.slideDir = flat.Unit
	me.slideSpeed = math.max(flat.Magnitude * 1.25, MV.SlideSpeed)
	char:SetAttribute("Sliding", true)
	startMove(char, "Slide", root.CFrame:VectorToObjectSpace(me.slideDir))
	playSound(Config.Sounds.Slide, root, 0.5, 0.8)
	Move:FireServer("Slide")
end

local function endSlide(char: Model?)
	me.sliding = false
	if char then char:SetAttribute("Sliding", false); char:SetAttribute("MoveCamDrop", 0) end
end

-- vault: waist-high cover in front + clear space on top
local vaultParams = RaycastParams.new()
vaultParams.FilterType = Enum.RaycastFilterType.Exclude
local function tryVault(): boolean
	local char, hum, root = charParts()
	if not char then return false end
	local now = os.clock()
	if now - me.lastVault < 0.6 or hum.FloorMaterial == Enum.Material.Air then return false end
	local fwd = flatDir(hum.MoveDirection, root.CFrame.LookVector)
	if hum.MoveDirection.Magnitude < 0.3 then return false end
	vaultParams.FilterDescendantsInstances = { char, workspace.CurrentCamera }
	local feet = root.Position.Y - 3
	local low = workspace:Raycast(Vector3.new(root.Position.X, feet + 1.1, root.Position.Z), fwd * 3.2, vaultParams)
	if not low then return false end
	-- find the top of the obstacle just past its face
	local probe = low.Position + fwd * 0.7 + Vector3.new(0, MV.VaultMaxHeight + 1.5, 0)
	local top = workspace:Raycast(probe, Vector3.new(0, -(MV.VaultMaxHeight + 1.5), 0), vaultParams)
	if not top then return false end
	local h = top.Position.Y - feet
	if h < MV.VaultMinHeight or h > MV.VaultMaxHeight then return false end
	-- headroom over the top
	if workspace:Raycast(top.Position + Vector3.new(0, 0.2, 0), Vector3.new(0, 4.5, 0), vaultParams) then return false end
	if not canAfford(char, MV.VaultCost) then return false end
	me.lastVault = now
	root.AssemblyLinearVelocity = fwd * MV.VaultForward + Vector3.new(0, MV.VaultUp * math.clamp(h / 3.2, 0.75, 1.25), 0)
	startMove(char, "Vault", root.CFrame:VectorToObjectSpace(fwd))
	playSound(Config.Sounds.Vault, root, 0.5, 0.9)
	Move:FireServer("Vault")
	return true
end

-- knife weave: a quick low side-step (i-frames are granted by the server), called by ApacheClient on F
function M.dodge(dir: Vector3): boolean
	local char, _, root = charParts()
	if not char then return false end
	local D = Config.Defense
	local now = os.clock()
	if now - (me.lastDodge or -10) < D.DodgeCooldown or me.sliding or me.dashing or me.dodging then return false end
	if not canAfford(char, D.DodgeCost) then return false end
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.1 then return false end
	me.lastDodge, me.dodgeT0, me.dodging, me.dodgeDir = now, now, true, flat.Unit
	startMove(char, "Dodge", root.CFrame:VectorToObjectSpace(me.dodgeDir))
	playSound(Config.Sounds.Vault, root, 0.45, 1.45)
	return true
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == MV.DashKey then dash()
	elseif input.KeyCode == MV.SlideKey then slide() end
end)
UserInputService.JumpRequest:Connect(function()
	local char, _, root = charParts()
	if not char then return end
	if me.sliding then
		-- slide-jump: keep the momentum
		endSlide(char)
		task.defer(function()
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, 0), v.Z) + me.slideDir * 6
		end)
		return
	end
	tryVault()
end)

-- a horizontal LinearVelocity drives dashes and slides (setting the velocity directly gets braked by the Humanoid)
local function mover(root: BasePart): LinearVelocity
	local lvc = root:FindFirstChild("ApacheMover") :: LinearVelocity?
	if lvc then return lvc end
	local att = root:FindFirstChild("RootAttachment") :: Attachment?
	if not att then att = Instance.new("Attachment"); att.Name = "RootAttachment"; att.Parent = root end
	local l = Instance.new("LinearVelocity")
	l.Name = "ApacheMover"
	l.Attachment0 = att
	l.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	l.PrimaryTangentAxis = Vector3.xAxis
	l.SecondaryTangentAxis = Vector3.zAxis
	l.RelativeTo = Enum.ActuatorRelativeTo.World
	l.MaxForce = 60000
	l.Enabled = false
	l.Parent = root
	return l
end

RunService.PreSimulation:Connect(function()
	local char, hum, root = charParts()
	if not char then return end
	local now = os.clock()
	local lvc = mover(root :: BasePart)
	local drive: Vector3? = nil
	-- ran into a wall mid-move: stop right there instead of shoving the body into it
	if me.dashing or me.sliding then
		local dir = me.sliding and me.slideDir or me.dashDir
		wallParams.FilterDescendantsInstances = { char }
		local hit = dir and workspace:Raycast((root :: BasePart).Position - Vector3.new(0, 1, 0), dir * 2.8, wallParams)
		if hit and hit.Normal.Y < 0.55 then
			if me.sliding then endSlide(char) end
			if me.dashing then me.dashing = false; char:SetAttribute("Dashing", false) end
			local v = (root :: BasePart).AssemblyLinearVelocity
			;(root :: BasePart).AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
		end
	end
	if me.guardUntil and now > me.guardUntil and not me.sliding and not me.dashing then
		me.guardUntil = nil
		guardStates(hum, false)
	end
	if me.dashing then
		local t = (now - me.dashT0) / MV.DashTime
		if t >= 1 then
			me.dashing = false
			char:SetAttribute("Dashing", false)
			-- hand the speed back without an icy glide
			local v = root.AssemblyLinearVelocity
			local keep = me.dashDir * hum.WalkSpeed * 1.1
			root.AssemblyLinearVelocity = Vector3.new(keep.X, v.Y, keep.Z)
		else
			drive = me.dashDir * (MV.DashSpeed * (1 - 0.65 * t * t))
		end
	end
	if me.sliding then
		local t = (now - me.slideT0) / MV.SlideTime
		if t >= 1 or (hum.FloorMaterial == Enum.Material.Air and t > 0.25) then
			endSlide(char)
		else
			drive = me.slideDir * (me.slideSpeed * (1 - t) ^ 0.8 + 6)
			char:SetAttribute("MoveCamDrop", 1.7 * smooth(t / 0.15) * (1 - smooth((t - 0.8) / 0.2)))
		end
	end
	if me.dodging then
		local t = (now - me.dodgeT0) / Config.Defense.DodgeTime
		if t >= 1 then me.dodging = false else drive = me.dodgeDir * Config.Defense.DodgeSpeed * (1 - 0.6 * t) end
	end
	if drive then
		lvc.PlaneVelocity = Vector2.new(drive.X, drive.Z)
		lvc.Enabled = true
	elseif lvc.Enabled then
		lvc.Enabled = false
	end
end)
player.CharacterAdded:Connect(function()
	me.sliding, me.dashing = false, false
end)

-- other players' moves: pose + sound
Fx.OnClientEvent:Connect(function(data)
	if data.kind ~= "Move" or not data.char or data.char == player.Character then return end
	local root = data.char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local v = root.AssemblyLinearVelocity
	local dirLocal = root.CFrame:VectorToObjectSpace(flatDir(v, root.CFrame.LookVector))
	startMove(data.char, data.move, dirLocal)
	local S = Config.Sounds
	playSound(({ Dash = S.Dash, Slide = S.Slide, Vault = S.Vault })[data.move], root, 0.45, data.move == "Slide" and 0.8 or 1.4)
end)

return M
