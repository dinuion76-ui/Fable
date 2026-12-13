-- Apache Revolver: server authority for mode switching, outlines and combat.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Remotes = Apache:WaitForChild("Remotes")
local SetMode: RemoteEvent = Remotes:WaitForChild("SetMode")
local Attack: RemoteEvent = Remotes:WaitForChild("Attack")
local Reload: RemoteEvent = Remotes:WaitForChild("Reload")
local Fx: RemoteEvent = Remotes:WaitForChild("Fx")
local Sprint: RemoteEvent = Remotes:WaitForChild("Sprint")
local RunService = game:GetService("RunService")
local ST = Config.Stamina
local Economy = require(script.Parent:WaitForChild("ApacheEconomy"))
local Maps = require(script.Parent:WaitForChild("ApacheMaps")) -- map rotation
Maps.start()
Players.RespawnTime = 6 -- room for the death screen

-- server location for the stats line: the country only (e.g. "Poland"). Geolocates the machine the server
-- runs on: a Roblox datacentre in live games, your own connection in Studio.
-- Needs Game Settings > Security > Allow HTTP Requests.
task.spawn(function()
	local Http = game:GetService("HttpService")
	local function try(url: string, parse: (any) -> (string?, string?)): string?
		local ok, res = pcall(function() return Http:JSONDecode(Http:GetAsync(url)) end)
		if not ok or type(res) ~= "table" then return nil end
		local _, country = parse(res)
		if not country or country == "" then return nil end
		return country -- country only (e.g. "Poland")
	end
	local region
	for attempt = 1, 3 do
		region = try("http://ip-api.com/json/?fields=status,city,country", function(r)
			if r.status ~= "success" then return nil, nil end
			return r.city, r.country
		end) or try("https://ipwho.is/?fields=success,city,country", function(r)
			if r.success == false then return nil, nil end
			return r.city, r.country
		end)
		if region then break end
		task.wait(2 * attempt)
	end
	ReplicatedStorage:SetAttribute("ServerRegion", region or "Unknown")
end)

type State = {
	lastAttack: number,
	lastSwap: number,
	combo: number,
	lastComboTime: number,
	reloading: boolean,
	serverSetMode: boolean, -- true while the server itself is equipping/unequipping
	sprintHeld: boolean,
	lastSpend: number,
	exhausted: boolean,
}
local states: { [Player]: State } = {}

local function getState(player: Player): State
	local s = states[player]
	if not s then
		s = { lastAttack = 0, lastSwap = 0, combo = 0, lastComboTime = 0, reloading = false, serverSetMode = false,
			sprintHeld = false, lastSpend = 0, exhausted = false }
		states[player] = s
	end
	return s
end

local function getTool(player: Player): Tool?
	local char = player.Character
	local t = char and char:FindFirstChild(Config.ToolName)
	if t and t:IsA("Tool") then return t end
	local bp = player:FindFirstChild("Backpack")
	t = bp and bp:FindFirstChild(Config.ToolName)
	if t and t:IsA("Tool") then return t end
	return nil
end

local function aliveHumanoid(model: Instance?): Humanoid?
	if not model then return nil end
	local h = model:FindFirstChildOfClass("Humanoid")
	if h and h.Health > 0 then return h end
	return nil
end

------------------------------------------------------------------ stamina
-- Stored on the character as attributes so every client (HUD, viewmodel) can read it.
local function getStamina(char: Model): number
	return char:GetAttribute("Stamina") or ST.Max
end

local function setStamina(player: Player, char: Model, value: number)
	local s = getState(player)
	value = math.clamp(value, 0, char:GetAttribute("MaxStamina") or ST.Max)
	if value <= 0 and not s.exhausted then
		s.exhausted = true
		char:SetAttribute("Exhausted", true)
	elseif s.exhausted and value >= ST.ExhaustedRecover then
		s.exhausted = false
		char:SetAttribute("Exhausted", false)
	end
	char:SetAttribute("Stamina", value)
end

-- strict: refuse the action when there isn't enough stamina (tells the client so the bar can flash)
local function spend(player: Player, char: Model, amount: number, strict: boolean): boolean
	if amount <= 0 then return true end
	local cur = getStamina(char)
	if strict and cur < amount then
		Fx:FireClient(player, { kind = "NoStamina", need = amount })
		return false
	end
	setStamina(player, char, cur - amount)
	getState(player).lastSpend = os.clock()
	return true
end

Sprint.OnServerEvent:Connect(function(player, held)
	getState(player).sprintHeld = held == true
end)

-- one loop drives regen, sprint drain and the resulting walk speed (sprint / exhausted / stunned)
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = aliveHumanoid(char)
		if not (char and hum) then continue end
		local s = getState(player)
		local stamina = getStamina(char)
		local moving = hum.MoveDirection.Magnitude > 0.1
		local sprinting = s.sprintHeld and moving and not s.exhausted and stamina > 0
		if sprinting then
			setStamina(player, char, stamina - ST.SprintDrain * dt)
			s.lastSpend = now
		elseif now - s.lastSpend > ST.RegenDelay and stamina < (char:GetAttribute("MaxStamina") or ST.Max) then
			setStamina(player, char, stamina + ST.Regen * dt * (char:GetAttribute("Blocking") and (Config.Defense.BlockRegenMul or 1) or 1))
		end
		if char:GetAttribute("Sprinting") ~= sprinting then char:SetAttribute("Sprinting", sprinting) end
		local speed = sprinting and ST.SprintSpeed or ST.WalkSpeed
		if s.exhausted then speed *= ST.ExhaustedSpeedMul end
		if char:GetAttribute("CloseQuarters") then speed += Config.CloseQuarters.Haste end -- close-quarters haste
		if char:GetAttribute("Blocking") then speed *= Config.Defense.BlockSpeedMul end
		if ((s :: any).rushUntil or 0) > now then speed += Config.Modes.Knife.KillRush.Speed end -- after a blade kill
		if math.max(hum:GetAttribute("ApacheStunUntil") or 0, hum:GetAttribute("ApacheHoldUntil") or 0) > now then speed *= 0.35 end
		if math.abs(hum.WalkSpeed - speed) > 0.01 then hum.WalkSpeed = speed end
	end
end)

------------------------------------------------------------------ outline
local function setOutline(char: Model, mode: string?)
	local hl = char:FindFirstChild("ApacheOutline") :: Highlight?
	if not mode then
		if hl then hl:Destroy() end
		return
	end
	if not hl then
		hl = Instance.new("Highlight")
		hl.Name = "ApacheOutline"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded -- no wallhack for other players
		hl.FillTransparency = Config.HighlightFillTransparency
		hl.OutlineTransparency = Config.HighlightOutlineTransparency
		hl.Adornee = char
		hl.Parent = char
	end
	local c = Config.Modes[mode].Color
	hl.OutlineColor = c
	hl.FillColor = c
end

------------------------------------------------------------------ holster: the closed weapon strapped to the right thigh
-- A welded copy of the weapon meshes in the closed pose (blade, trigger and ring grip folded), plus a leather pouch,
-- leg strap and belt. Clients toggle the copy's visibility against the tool for the draw / holster animations.
local StarterPack = game:GetService("StarterPack")
local function buildHolster(char: Model, tool: Tool?)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local spec = hum.RigType == Enum.HumanoidRigType.R6 and Config.Holster.R6 or Config.Holster.R15
	local leg = char:FindFirstChild(spec.leg) :: BasePart?
	local beltPart = char:FindFirstChild(spec.belt) :: BasePart?
	local ref = StarterPack:FindFirstChild(Config.ToolName)
	local handle = ref and ref:FindFirstChild("Handle")
	if not (leg and handle) then return end
	local old = char:FindFirstChild("ApacheHolster")
	if old then old:Destroy() end
	local model = Instance.new("Model")
	model.Name = "ApacheHolster"
	local function attach(p: BasePart, to: BasePart, rel: CFrame)
		p.Anchored = false; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.Massless = true
		p.CFrame = to.CFrame * rel
		local w = Instance.new("Weld")
		w.Part0 = to; w.Part1 = p; w.C0 = rel
		w.Parent = p
		p.Parent = model
	end
	-- enemies get a lighter holster: the small Detail_* meshes are invisible at fighting distance
	local lite = Players:GetPlayerFromCharacter(char) == nil
	for _, mp in ipairs(ref:GetChildren()) do
		if mp:IsA("MeshPart") and not (lite and mp.Name:sub(1, 7) == "Detail_") then
			local wc = mp:FindFirstChildOfClass("WeldConstraint")
			local root = wc and wc.Part0
			if root then
				local rel = CFrame.identity
				if root ~= handle then
					local motor = handle:FindFirstChild(root.Name .. "Motor") :: Motor6D?
					local t = root.Name == "Knuckles" and Config.PartTransform("Rings", Config.RingFold) or Config.PartTransform(root.Name, Config.ClosedPose[root.Name] or 0)
					if motor then rel = motor.C0 * t * motor.C1:Inverse() end
				end
				local c = mp:Clone()
				for _, ch in ipairs(c:GetChildren()) do if not ch:IsA("SurfaceAppearance") then ch:Destroy() end end
				-- match the equipped skin (tinted textures)
				Config.SkinPart(c, Config.ShopItem(tool and tool:GetAttribute("Skin") or Config.Shop.Defaults.Skins))
				c:SetAttribute("HolsterGun", true)
				attach(c, leg, spec.gun * rel * root.CFrame:ToObjectSpace(mp.CFrame))
			end
		end
	end
	local function block(name: string, size: Vector3, to: BasePart, rel: CFrame, color: Color3, mat: Enum.Material?)
		local p = Instance.new("Part")
		p.Name = name; p.Size = size; p.Color = color; p.Material = mat or Enum.Material.Leather
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		attach(p, to, rel)
	end
	local leather, dark, brass = Color3.fromRGB(92, 58, 36), Color3.fromRGB(46, 32, 24), Color3.fromRGB(201, 162, 74)
	block("Pouch", Vector3.new(0.34, 0.72, 0.62), leg, spec.pouch, leather)
	block("LegStrap", Vector3.new(leg.Size.X + 0.06, 0.16, leg.Size.Z + 0.06), leg, CFrame.new(0, spec.strapY, 0), dark)
	block("Drop", Vector3.new(0.14, 0.6, 0.14), leg, CFrame.new(leg.Size.X / 2 + 0.05, spec.strapY + 0.57, 0), dark)
	if beltPart then
		block("Belt", Vector3.new(beltPart.Size.X + 0.06, 0.2, beltPart.Size.Z + 0.06), beltPart, CFrame.new(0, spec.beltY, 0), dark)
		block("Buckle", Vector3.new(0.34, 0.24, 0.06), beltPart, CFrame.new(0, spec.beltY, -beltPart.Size.Z / 2 - 0.05), brass, Enum.Material.Metal)
	end
	model.Parent = char
end

------------------------------------------------------------------ movement (dash / vault): client moves, server charges stamina
local Move = Remotes:FindFirstChild("Move") or Instance.new("RemoteEvent")
Move.Name = "Move"
Move.Parent = Remotes
local MV = Config.Movement
local moveCosts = { Dash = MV.DashCost, Vault = MV.VaultCost }
local moveCooldowns = { Dash = MV.DashCooldown * 0.8, Vault = 0.3 }
local lastMove: { [Player]: { [string]: number } } = {}
Move.OnServerEvent:Connect(function(player, kind)
	if typeof(kind) ~= "string" or not moveCosts[kind] then return end
	local char = player.Character
	if not char then return end
	if kind == "Dash" and char:GetAttribute("ApacheMode") == "Knife" then return end -- the knife weaves (F) instead of dashing
	local t = lastMove[player] or {}
	lastMove[player] = t
	local now = os.clock()
	if now - (t[kind] or 0) < moveCooldowns[kind] then return end
	t[kind] = now
	spend(player, char, moveCosts[kind], false)
	Fx:FireAllClients({ kind = "Move", char = char, move = kind })
end)
Players.PlayerRemoving:Connect(function(p) lastMove[p] = nil end)

------------------------------------------------------------------ mode switching
local doReload: (Player) -> (), cancelReload: (Player) -> () -- defined in the reload section below
local function applyMode(player: Player, mode: string?)
	local char = player.Character
	local hum = aliveHumanoid(char)
	if not char or not hum then return end
	local tool = getTool(player)
	if not tool then return end
	local s = getState(player)

	s.serverSetMode = true
	if mode then
		if tool.Parent ~= char then hum:EquipTool(tool) end
	end
	s.serverSetMode = false
	if not mode and tool.Parent == char then
		-- leave the weapon in hand while clients play the holster animation, then put it away
		task.delay(Config.Holster.HolsterTime, function()
			if char.Parent and char:GetAttribute("ApacheMode") == nil and tool.Parent == char then
				s.serverSetMode = true
				hum:UnequipTools()
				s.serverSetMode = false
			end
		end)
	end

	local prev = char:GetAttribute("ApacheMode")
	if mode == "Knife" or mode == "Knuckles" then (s :: any).lastMelee = mode end -- what comes out when the revolver locks
	if mode ~= "Gun" then cancelReload(player) end
	char:SetAttribute("ApacheMode", mode)
	-- drawing an empty revolver starts the reload straight away
	if mode == "Gun" and prev ~= "Gun" and (tool:GetAttribute("Ammo") or 1) <= 0 then task.delay(0.45, doReload, player) end
	setOutline(char, mode)
	s.combo = 0
	if mode and mode ~= prev then -- no attacking until the draw (or the change of weapon) has played out
		(s :: any).attackLockUntil = os.clock() + (prev == nil and Config.Holster.DrawAttackLock or Config.Holster.SwapAttackLock) * 0.8
	end
	if mode ~= prev then
		Fx:FireAllClients({ kind = "ModeChanged", char = char, mode = mode, prev = prev })
	end
end

SetMode.OnServerEvent:Connect(function(player, mode)
	if mode ~= nil and (typeof(mode) ~= "string" or not Config.Modes[mode]) then return end
	if player:GetAttribute("InMenu") then return end
	local s = getState(player)
	local now = os.clock()
	if now - s.lastSwap < Config.SwapCooldown * 0.8 then return end
	s.lastSwap = now
	local char = player.Character
	if char and mode ~= nil and char:GetAttribute("ApacheMode") == mode then
		mode = nil -- pressing the active mode's key again holsters the weapon
	end
	if mode == "Gun" and char and char:GetAttribute("CloseQuarters") then
		Fx:FireClient(player, { kind = "GunLocked", reason = char:GetAttribute("CQReason") })
		return
	end
	if char and mode ~= nil then spend(player, char, ST.Costs.Swap, false) end -- small cost, never blocks a swap
	applyMode(player, mode)
end)

------------------------------------------------------------------ damage helpers
------------------------------------------------------------------ defence (F): knuckles block / parry, knife dodge
local Defend = Remotes:FindFirstChild("Defend") or Instance.new("RemoteEvent")
Defend.Name = "Defend"
Defend.Parent = Remotes
local DEF = Config.Defense
local defense: { [Model]: any } = {}
local function defOf(char: Model)
	local d = defense[char]
	if not d then
		d = { blocking = false, blockStart = 0, dodgeUntil = 0, lastDodge = -10 }
		defense[char] = d
		char.AncestryChanged:Connect(function(_, p) if not p then defense[char] = nil end end)
	end
	return d
end
local function stunChar(char: Model, t: number)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	hum:SetAttribute("ApacheStunUntil", os.clock() + t)
	Fx:FireAllClients({ kind = "Stunned", char = char, time = t })
end
Defend.OnServerEvent:Connect(function(player, kind, held)
	local char = player.Character
	if not aliveHumanoid(char) then return end
	local d = defOf(char)
	local mode = char:GetAttribute("ApacheMode")
	local now = os.clock()
	if kind == "Block" then
		local on = held == true and mode == "Knuckles"
		if on and not d.blocking and now - (d.blockEnd or 0) < (DEF.BlockCooldown or 0) * 0.8 then return end -- too soon after the last guard
		if on and not d.blocking then d.blockStart = now end
		if not on and d.blocking then d.blockEnd = now end
		d.blocking = on
		char:SetAttribute("Blocking", on)
	elseif kind == "Dodge" and mode == "Knife" then
		if now - d.lastDodge < DEF.DodgeCooldown * 0.8 then return end
		if not spend(player, char, DEF.DodgeCost, true) then return end
		d.lastDodge, d.dodgeUntil = now, now + DEF.DodgeTime
		d.dodgeRefunded = false
		char:SetAttribute("Dodging", true)
		task.delay(DEF.DodgeTime, function() if char.Parent then char:SetAttribute("Dodging", false) end end)
	end
end)

-- returns "hit" | "blocked" | "parried" | "dodged" | "dead"
-- where on the duel map (Le Bief) a position is, for the place missions. The map is point-symmetric,
-- so Blue's half (+Z) is folded onto Red's (-Z) first. Nil off the duel map.
local function zoneAt(p: Vector3): string?
	if workspace:GetAttribute("MapRoot") ~= "LiegeDuel" then return nil end
	local x, z = p.X, p.Z
	if math.abs(x) <= 12 and math.abs(z) <= 8 then return "Perron Island" end
	if math.abs(z) < 9 then return "Canal" end
	if z > 0 then x, z = -x, -z end
	local function inside(x0, x1, z0, z1) return x >= x0 and x <= x1 and z >= z0 and z <= z1 end
	if inside(-52, -28, -70, -44) or inside(28, 44, -70, -40) then return "Indoors" end
	if inside(-64, -52, -104, -24) then return "Gunsmiths' Alley" end
	if inside(-28, 28, -80, -24) then return "Square" end
	if inside(44, 96, -109, -24) then return "Market" end
	if inside(-109, -66, -84, -36) then return "Apache Yard" end
	if inside(-28, 28, -109, -88) then return "Spawn Courtyard" end
	if z >= -24 then return "Quay" end
	return nil
end

local function damage(attacker: Player?, hum: Humanoid, amount: number, mode: string, pos: Vector3, crit: boolean, attackerChar: Model?, opts: { dot: boolean?, pierce: boolean? }?): string
	-- opts: dot = a tick of bleeding (nothing stops it), pierce = goes through a block (a slash after a weave)
	local dot, pierce = opts ~= nil and opts.dot == true, opts ~= nil and opts.pierce == true
	if hum.Health <= 0 then return "dead" end
	local tchar = hum.Parent :: Model
	if workspace:GetAttribute("MapChanging") then return "immune" end -- between maps
	do -- still on the title screen: can't be hurt, can't hurt anyone
		local victim = Players:GetPlayerFromCharacter(tchar)
		if (victim and victim:GetAttribute("InMenu")) or (attacker and attacker:GetAttribute("InMenu")) then return "immune" end
		if victim and victim:GetAttribute("InTutorial") then -- practice: no other player can touch them, and it never knocks them out
			if attacker then return "immune" end
			amount = math.min(amount, math.max(math.floor(hum.Health) - 1, 0))
		end
	end
	-- lobby: players can't hurt each other (workspace attribute NoPvP)
	if attacker and workspace:GetAttribute("NoPvP") and Players:GetPlayerFromCharacter(tchar) then return "immune" end
	-- team games: no friendly fire
	do
		local vp = Players:GetPlayerFromCharacter(tchar)
		if attacker and vp and vp ~= attacker and attacker.Team and attacker.Team == vp.Team then return "immune" end
	end
	-- enemy reflexes (Config.Enemies[kind].Defense, copied onto the model as attributes):
	--  Parry: starts a knuckle block the instant a melee hit lands, so the block code below counts it as a parry
	--  Weave: slips the hit with a knife dodge and a sidestep across the attacker's line
	if attackerChar and not Players:GetPlayerFromCharacter(tchar) then
		local react = tchar:GetAttribute("Defense")
		local nowR = os.clock()
		if react and (hum:GetAttribute("ApacheStunUntil") or 0) <= nowR then
			local dR = defOf(tchar)
			if react == "Parry" and mode ~= "Gun" and not dR.blocking and tchar:GetAttribute("ApacheMode") == "Knuckles"
				and nowR - (dR.lastParry or -10) > (tchar:GetAttribute("ParryCooldown") or 0.6)
				and math.random() < (tchar:GetAttribute("ParryChance") or 0.75) then
				dR.lastParry = nowR
				dR.blocking, dR.blockStart = true, nowR
				tchar:SetAttribute("Blocking", true)
				task.delay(0.4, function()
					if defense[tchar] == dR then dR.blocking = false end
					if tchar.Parent then tchar:SetAttribute("Blocking", false) end
				end)
			elseif react == "Weave" and tchar:GetAttribute("ApacheMode") == "Knife" and nowR - dR.lastDodge >= DEF.DodgeCooldown
				and math.random() < (mode == "Gun" and (tchar:GetAttribute("WeaveChanceGun") or 0.35) or (tchar:GetAttribute("WeaveChance") or 0.65)) then
				dR.lastDodge, dR.dodgeUntil = nowR, nowR + DEF.DodgeTime
				tchar:SetAttribute("Dodging", true)
				task.delay(DEF.DodgeTime, function() if tchar.Parent then tchar:SetAttribute("Dodging", false) end end)
				local tr = tchar:FindFirstChild("HumanoidRootPart") :: BasePart?
				local ar = attackerChar:FindFirstChild("HumanoidRootPart") :: BasePart?
				local att = tr and tr:FindFirstChild("RootAttachment") :: Attachment?
				if tr and ar and att then
					local away = Vector3.new(tr.Position.X - ar.Position.X, 0, tr.Position.Z - ar.Position.Z)
					if away.Magnitude > 0.1 then
						local side = Vector3.new(-away.Z, 0, away.X).Unit * (math.random() < 0.5 and -1 or 1)
						local lv = Instance.new("LinearVelocity")
						lv.Name = "NPCWeave"
						lv.Attachment0 = att
						lv.MaxForce = 60000
						lv.VectorVelocity = (side * 0.85 + away.Unit * 0.35).Unit * DEF.DodgeSpeed * 0.8
						lv.Parent = tr
						Debris:AddItem(lv, DEF.DodgeTime * 0.8)
					end
				end
				Fx:FireAllClients({ kind = "Move", char = tchar, move = "Dodge" })
			end
		end
	end
	local d = defense[tchar]
	local now = os.clock()
	local result = "hit"
	do -- when each side was last in a fight (the journal's REPLAY TUTORIAL waits for it to be over)
		local victim = Players:GetPlayerFromCharacter(tchar)
		if attacker then (getState(attacker) :: any).foughtAt = now end
		if victim then (getState(victim) :: any).foughtAt = now end
	end
	if d and not dot then
		if d.dodgeUntil > now then
			-- a dodge that actually slips a hit pays some of its stamina back (once per dodge)
			local dp = Players:GetPlayerFromCharacter(tchar)
			if dp and not d.dodgeRefunded then
				d.dodgeRefunded = true
				local maxSt = tchar:GetAttribute("MaxStamina") or ST.Max
				setStamina(dp, tchar, math.min(maxSt, getStamina(tchar) + (DEF.DodgeRefund or 8)))
			end
			-- riposte: the slash right after a weave counts as a backstab
			local window = Config.Modes.Knife.RiposteTime
			if dp and window then
				local untilT = now + window
				;(getState(dp) :: any).riposteUntil = untilT
				tchar:SetAttribute("Riposte", true)
				task.delay(window, function() if tchar.Parent and (getState(dp) :: any).riposteUntil == untilT then tchar:SetAttribute("Riposte", nil) end end)
			end
			Economy.track(dp, "Dodge")
			Fx:FireAllClients({ kind = "Defended", how = "Dodge", char = tchar, pos = pos })
			return "dodged"
		end
		if d.blocking and attackerChar and not pierce and tchar:GetAttribute("ApacheMode") == "Knuckles" then
			local troot = tchar:FindFirstChild("HumanoidRootPart") :: BasePart?
			local aroot = attackerChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if troot and aroot and troot.CFrame.LookVector:Dot((aroot.Position - troot.Position).Unit) > 0.15 then
				if mode ~= "Gun" and now - d.blockStart <= DEF.ParryWindow then
					stunChar(attackerChar, DEF.ParryStun)
					Economy.track(Players:GetPlayerFromCharacter(tchar), "Parry")
					Fx:FireAllClients({ kind = "Defended", how = "Parry", char = tchar, pos = pos })
					return "parried"
				end
				amount = math.floor(amount * (mode == "Gun" and DEF.BlockGun or DEF.BlockMelee))
				result = "blocked"
				local bp = Players:GetPlayerFromCharacter(tchar)
				if bp and not spend(bp, tchar, DEF.BlockCost, true) then
					d.blocking = false
					d.blockEnd = now
					tchar:SetAttribute("Blocking", false)
					stunChar(tchar, 0.5)
					Fx:FireAllClients({ kind = "Defended", how = "GuardBreak", char = tchar, pos = pos })
				else
					Economy.track(bp, "Block")
					Fx:FireAllClients({ kind = "Defended", how = "Block", char = tchar, pos = pos })
				end
				if amount <= 0 then return result end
			end
		end
	end
	-- knuckles in hand: tougher
	local tough = Config.Modes.Knuckles.Toughness
	if tough and not dot and tchar:GetAttribute("ApacheMode") == "Knuckles" and amount > 0 then amount = math.max(1, math.floor(amount * tough + 0.5)) end
	if attackerChar and attackerChar:FindFirstChild("HumanoidRootPart") then
		tchar:SetAttribute("LastHitFrom", (attackerChar.HumanoidRootPart :: BasePart).Position)
	end
	tchar:SetAttribute("LastHitMode", mode)
	-- tag the attacker before the damage lands, so HealthChanged listeners (NPC provocation) already see who it was
	do
		local pre = hum:FindFirstChild("creator") :: ObjectValue?
		if not pre then pre = Instance.new("ObjectValue"); pre.Name = "creator"; pre.Parent = hum end
		(pre :: ObjectValue).Value = attacker
	end
	hum:TakeDamage(amount)
	-- coins / XP: damage XP on every hit, bounty on the killing blow
	Economy.onDamage(attacker :: any, hum, amount, hum.Health <= 0, mode == "Gun" and crit)
	local tag = hum:FindFirstChild("creator") :: ObjectValue?
	if not tag then
		tag = Instance.new("ObjectValue")
		tag.Name = "creator"
		tag.Parent = hum
	end
	(tag :: ObjectValue).Value = attacker
	Debris:AddItem(tag, 4)
	Fx:FireAllClients({ kind = "Hit", pos = pos, amount = amount, mode = mode, crit = crit, target = tchar, attacker = attacker, blocked = result == "blocked", dot = dot or nil,
		killed = hum.Health <= 0, from = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart") and (attackerChar.HumanoidRootPart :: BasePart).Position or nil })
	-- stats + missions
	local killed = hum.Health <= 0
	local victimPlayer = Players:GetPlayerFromCharacter(tchar)
	if victimPlayer then Economy.track(victimPlayer, "DamageTaken", amount) end
	if attacker then
		Economy.track(attacker, "Damage", amount, { dot = dot })
		if mode == "Gun" then Economy.track(attacker, "ShotHit") end
		if crit and mode == "Knife" then Economy.track(attacker, "Backstab") end
		if crit and mode == "Knuckles" then Economy.track(attacker, "Finisher") end
		if killed then
			local aroot = attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local troot = tchar:FindFirstChild("HumanoidRootPart") :: BasePart?
			Economy.track(attacker, "Kill", 1, {
				kind = tchar:GetAttribute("Kind") or (victimPlayer and "Player") or "Other",
				mode = mode, boss = tchar:GetAttribute("Boss") == true,
				dist = (aroot and troot) and (aroot.Position - troot.Position).Magnitude or nil,
				hotspot = tchar:GetAttribute("Hotspot") or (troot and zoneAt(troot.Position)) or nil,
				headshot = mode == "Gun" and crit == true,
			})
		end
	end
	-- lifesteal: every kill siphons a little health back
	if hum.Health <= 0 and attacker and attacker.Character and not attacker:GetAttribute("InTutorial") then
		local ah = attacker.Character:FindFirstChildOfClass("Humanoid")
		if ah and ah.Health > 0 then
			local heal = tchar:GetAttribute("Boss") and Config.Lifesteal.BossKill or Config.Lifesteal.OnKill
			if mode == "Knuckles" then heal *= Config.Modes.Knuckles.KillHeal or 1 end -- stay in the fight
			local rush = mode == "Knife" and Config.Modes.Knife.KillRush or nil
			if rush then -- get away, or reach the next one
				local ac = attacker.Character :: Model
				local untilT = os.clock() + rush.Time
				;(getState(attacker) :: any).rushUntil = untilT
				ac:SetAttribute("Rush", true)
				task.delay(rush.Time, function() if ac.Parent and (getState(attacker) :: any).rushUntil == untilT then ac:SetAttribute("Rush", nil) end end)
				Fx:FireClient(attacker, { kind = "BladeRush" })
			end
			ah.Health = math.min(ah.MaxHealth, ah.Health + heal)
			Fx:FireAllClients({ kind = "Lifesteal", char = attacker.Character, from = tchar, amount = heal })
		end
	end
	return result
end

-- a backstab keeps hurting for a while. One at a time per victim: a new one starts the clock again.
local bleeding: { [Humanoid]: any } = setmetatable({}, { __mode = "k" }) :: any
local function bleed(attacker: Player, hum: Humanoid, tchar: Model)
	local B = Config.Modes.Knife.Bleed
	if not B or hum.Health <= 0 then return end
	local token = {}
	bleeding[hum] = token
	tchar:SetAttribute("Bleeding", true) -- clients draw the drops (ApacheMeleeFx)
	task.spawn(function()
		local ticks = math.max(math.floor(B.Time / B.Tick + 0.5), 1)
		for _ = 1, ticks do
			task.wait(B.Tick)
			local root = tchar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if bleeding[hum] ~= token or not tchar.Parent or not root or hum.Health <= 0 then break end
			damage(attacker.Parent and attacker or nil, hum, B.Damage / ticks, "Knife", root.Position, false, nil, { dot = true })
		end
		if bleeding[hum] == token then
			bleeding[hum] = nil
			if tchar.Parent then tchar:SetAttribute("Bleeding", nil) end
		end
	end)
end

-- 3rd punch: if the throw carries them into a wall close behind, they hit it and are stunned
local slamParams = RaycastParams.new()
slamParams.FilterType = Enum.RaycastFilterType.Exclude
slamParams.RespectCanCollide = true
local function wallSlam(player: Player, hum: Humanoid, model: Model, root: BasePart, dir: Vector3)
	local W = Config.Modes.Knuckles.WallSlam
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if not W or flat.Magnitude < 0.05 then return end
	local skip: { Instance } = { model }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(skip, p.Character) end end
	slamParams.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(root.Position, flat.Unit * W.Reach, slamParams)
	if not hit or math.abs(hit.Normal.Y) > 0.5 then return end
	-- a lamp post or a stall's leg isn't a wall: it has to be there on one side of them too
	local side = Vector3.new(-flat.Z, 0, flat.X).Unit * 1.1
	if not (workspace:Raycast(root.Position + side, flat.Unit * (W.Reach + 1), slamParams) or workspace:Raycast(root.Position - side, flat.Unit * (W.Reach + 1), slamParams)) then return end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.5 do
			if hum.Health <= 0 or not root.Parent then return end
			if (root.Position - hit.Position):Dot(hit.Normal) < 2.2 then
				stunChar(model, W.Stun)
				Fx:FireAllClients({ kind = "WallSlam", char = model, attacker = player, pos = hit.Position, normal = hit.Normal })
				return
			end
			task.wait(0.03)
		end
	end)
end

local function knockback(targetChar: Model, dir: Vector3, power: number, stun: number?)
	local root = targetChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = targetChar:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	local att = Instance.new("Attachment")
	att.Name = "ApacheKnockbackAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "ApacheKnockback"
	lv.Attachment0 = att
	lv.MaxForce = 60000
	lv.VectorVelocity = Vector3.new(dir.X, 0, dir.Z).Unit * power + Vector3.new(0, power * 0.25, 0)
	lv.Parent = root
	Debris:AddItem(lv, 0.14)
	Debris:AddItem(att, 0.14)
	if stun and stun > 0 and Players:GetPlayerFromCharacter(targetChar) then
		-- players: the stamina loop owns WalkSpeed and applies the slow while this is in the future
		hum:SetAttribute("ApacheStunUntil", os.clock() + stun)
	elseif stun and stun > 0 then
		local base = hum:GetAttribute("ApacheBaseSpeed") or hum.WalkSpeed
		hum:SetAttribute("ApacheBaseSpeed", base)
		local token = os.clock()
		hum:SetAttribute("ApacheStunToken", token)
		hum.WalkSpeed = base * 0.35
		task.delay(stun, function()
			if hum.Parent and hum:GetAttribute("ApacheStunToken") == token then
				hum.WalkSpeed = base
				hum:SetAttribute("ApacheBaseSpeed", nil)
			end
		end)
	end
end

------------------------------------------------------------------ ragdoll
-- joints become limited ball sockets; the body is thrown away from the last hit
local function ragdoll(char: Model)
	if char:GetAttribute("Ragdolled") then return end
	char:SetAttribute("Ragdolled", true)
	local tool = char:FindFirstChildOfClass("Tool")
	for _, m in ipairs(char:GetDescendants()) do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 and not (tool and m:IsDescendantOf(tool)) then
			local a0 = Instance.new("Attachment"); a0.Name = "RagA0"; a0.CFrame = m.C0; a0.Parent = m.Part0
			local a1 = Instance.new("Attachment"); a1.Name = "RagA1"; a1.CFrame = m.C1; a1.Parent = m.Part1
			local bs = Instance.new("BallSocketConstraint")
			bs.Attachment0, bs.Attachment1 = a0, a1
			bs.LimitsEnabled = true
			bs.UpperAngle = m.Name == "Neck" and 35 or 70
			bs.TwistLimitsEnabled = true
			bs.TwistLowerAngle, bs.TwistUpperAngle = -40, 40
			bs.Parent = m.Part0
			m.Enabled = false
		end
	end
	for _, n in ipairs({ "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
		local p = char:FindFirstChild(n)
		if p and p:IsA("BasePart") then p.CanCollide = true end
	end
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then root.CanCollide = false; root.Massless = true end
	local torso = char:FindFirstChild("Torso") :: BasePart?
	local from = char:GetAttribute("LastHitFrom")
	if torso and typeof(from) == "Vector3" then
		local dir = torso.Position - from
		dir = Vector3.new(dir.X, 0, dir.Z)
		local k = char:GetAttribute("LastHitMode") == "Knuckles" and 2.2 or 1 -- a knuckle kill sends them flying
		if dir.Magnitude > 0.1 then torso:ApplyImpulse((dir.Unit * 22 * k + Vector3.new(0, 12 * k, 0)) * torso.AssemblyMass) end
	end
end

-- all living humanoids (players + NPCs) within range and in a forward arc
local function meleeTargets(char: Model, range: number, arcDeg: number)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return {} end
	local look = root.CFrame.LookVector
	local cosHalf = math.cos(math.rad(arcDeg / 2))
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local seen, out = {}, {}
	for _, p in ipairs(workspace:GetPartBoundsInRadius(root.Position, range, params)) do
		local model = p:FindFirstAncestorOfClass("Model")
		local hum = aliveHumanoid(model)
		local noPvP = workspace:GetAttribute("NoPvP") and Players:GetPlayerFromCharacter(char) and Players:GetPlayerFromCharacter(model)
		if hum and model and not seen[model] and not noPvP then
			seen[model] = true
			local troot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if troot then
				local to = troot.Position - root.Position
				local flat = Vector3.new(to.X, 0, to.Z)
				local dist = flat.Magnitude
				if dist <= range and (dist < 1 or flat.Unit:Dot(look) >= cosHalf) then
					table.insert(out, { model = model, hum = hum, root = troot, dist = dist })
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.dist < b.dist end)
	return out
end

------------------------------------------------------------------ reload
-- reloading only happens with the revolver drawn; holstering or swapping mid-reload cancels it (no free rounds)
doReload = function(player: Player)
	local tool = getTool(player)
	local s = getState(player)
	local char = player.Character
	if not tool or s.reloading or not char or char:GetAttribute("ApacheMode") ~= "Gun" then return end
	local cfg = Config.Modes.Gun
	if (tool:GetAttribute("Ammo") or 0) >= cfg.ClipSize then return end
	s.reloading = true
	local token = os.clock()
	;(s :: any).reloadToken = token
	tool:SetAttribute("Reloading", true)
	Fx:FireAllClients({ kind = "Reload", char = char, time = cfg.ReloadTime })
	task.delay(cfg.ReloadTime, function()
		if (s :: any).reloadToken ~= token then return end -- cancelled
		if tool.Parent and char:GetAttribute("ApacheMode") == "Gun" then
			tool:SetAttribute("Ammo", cfg.ClipSize)
		end
		tool:SetAttribute("Reloading", false)
		s.reloading = false
	end)
end
cancelReload = function(player: Player)
	local s = getState(player)
	if not s.reloading then return end
	;(s :: any).reloadToken = nil
	s.reloading = false
	local tool = getTool(player)
	if tool then tool:SetAttribute("Reloading", false) end
	Fx:FireAllClients({ kind = "ReloadCancel", char = player.Character })
end
Reload.OnServerEvent:Connect(function(player)
	local char = player.Character
	if char and char:GetAttribute("ApacheMode") == "Gun" then doReload(player) end
end)

------------------------------------------------------------------ attacks
local rng = Random.new()

local function fireGun(player: Player, char: Model, tool: Tool, aim: Vector3?)
	local cfg = Config.Modes.Gun
	local s = getState(player)
	if s.reloading then return end
	local ammo = tool:GetAttribute("Ammo") or cfg.ClipSize
	if ammo <= 0 then
		Fx:FireAllClients({ kind = "Empty", char = char })
		doReload(player)
		return
	end
	tool:SetAttribute("Ammo", ammo - 1)
	Economy.track(player, "ShotFired")

	local handle = tool:FindFirstChild("Handle") :: BasePart?
	local muzzle = handle and handle:FindFirstChild("Muzzle") :: Attachment?
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then return end
	local origin = muzzle and muzzle.WorldPosition or head.Position
	-- aim from the head (camera-ish) so shots go where the crosshair is, then trace from muzzle for visuals
	local target = (typeof(aim) == "Vector3") and aim or (head.Position + head.CFrame.LookVector * cfg.Range)
	local dir = (target - head.Position)
	if dir.Magnitude < 0.1 then dir = head.CFrame.LookVector end
	dir = dir.Unit
	-- unsteady: dashing, vaulting, weaving, airborne or sprinting throws the shot off
	local MS = Config.MoveSpread
	local extra = 0
	local lm = lastMove[player] or {}
	local now = os.clock()
	for _, k in ipairs({ "Dash", "Vault" }) do
		if now - (lm[k] or -10) < MS.Window[k] then extra = math.max(extra, MS[k]) end
	end
	if char:GetAttribute("Dodging") then extra = math.max(extra, MS.Dodge) end
	local rootP = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- airborne = nothing under the feet (a ray, since the client owns the character's physics). Stairs and slopes aren't air.
	if rootP and math.abs(rootP.AssemblyLinearVelocity.Y) > 3 then
		local footParams = RaycastParams.new()
		footParams.FilterType = Enum.RaycastFilterType.Exclude
		footParams.FilterDescendantsInstances = { char }
		if not workspace:Raycast(rootP.Position, Vector3.new(0, -4.2, 0), footParams) then extra = math.max(extra, MS.Air) end
	end
	if char:GetAttribute("Sprinting") then extra = math.max(extra, MS.Sprint) end
	local spread = math.rad(cfg.SpreadDegrees + extra)
	dir = (CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(rng:NextNumber(-spread, spread), rng:NextNumber(-spread, spread), 0)).LookVector

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local result = workspace:Raycast(head.Position, dir * cfg.Range, params)
	local hitPos = result and result.Position or (head.Position + dir * cfg.Range)
	local hitHum: Humanoid? = nil
	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		hitHum = aliveHumanoid(model)
		if hitHum and workspace:GetAttribute("NoPvP") and Players:GetPlayerFromCharacter(hitHum.Parent) then hitHum = nil end
		if hitHum then
			local headshot = result.Instance.Name == "Head"
			damage(player, hitHum, math.floor(cfg.Damage * (headshot and cfg.HeadshotMultiplier or 1) * Config.GunFalloff((hitPos - head.Position).Magnitude)), "Gun", hitPos, headshot, char)
		end
	end
	Fx:FireAllClients({
		kind = "Shot", char = char, origin = origin, hitPos = hitPos,
		normal = result and result.Normal or nil, material = result and result.Material or nil,
		hitCharacter = hitHum ~= nil,
	})
	if (tool:GetAttribute("Ammo") or 0) <= 0 then
		task.delay(0.25, doReload, player)
	end
end

local function swingMelee(player: Player, char: Model, mode: string, mul: number?)
	mul = mul or 1
	local cfg = Config.Modes[mode]
	local s = getState(player)
	local now = os.clock()
	if now - s.lastComboTime > (cfg.ComboWindow or 1) then s.combo = 0 end
	s.combo += 1
	s.lastComboTime = now
	local combo = s.combo
	Fx:FireAllClients({ kind = "Swing", char = char, mode = mode, combo = combo })

	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local targets = meleeTargets(char, cfg.Range, cfg.ArcDegrees)
	if not targets[1] then
		-- assist: a swing that just misses the arc still connects with someone right beside you
		local wide = meleeTargets(char, cfg.Range * 0.8, 170)
		if wide[1] then targets = { wide[1] } end
	end
	local first = targets[1]
	if not first then return end
	local hitPos = first.root.Position + Vector3.new(0, 0.6, 0)
	if mode == "Knife" then
		-- backstab: attacker is behind the target (both facing roughly the same way)
		-- (or right after a weave: a riposte)
		local st = s :: any
		local riposte = st.riposteUntil ~= nil and now < st.riposteUntil
		if riposte then st.riposteUntil = nil; char:SetAttribute("Riposte", nil) end
		local back = riposte or first.root.CFrame.LookVector:Dot(root.CFrame.LookVector) > 0.55
		local res = damage(player, first.hum, math.floor(cfg.Damage * (back and cfg.BackstabMultiplier or 1) * mul), "Knife", hitPos, back, char, { pierce = riposte })
		if back and res == "hit" then bleed(player, first.hum, first.model) end
	else
		local finisher = combo % 3 == 0
		local res = damage(player, first.hum, math.floor((finisher and cfg.FinisherDamage or cfg.Damage) * mul), "Knuckles", hitPos, finisher, char)
		-- punches 1 and 2 hold them there, the 3rd throws them (and into a wall, stuns them)
		if res == "hit" then
			local dir = first.root.Position - root.Position
			knockback(first.model, dir, (finisher and cfg.FinisherKnockback or cfg.Knockback) * (mul > 1 and 1.2 or 1), finisher and cfg.StunTime or 0.12)
			if finisher then wallSlam(player, first.hum, first.model, first.root, dir) else first.hum:SetAttribute("ApacheHoldUntil", now + (cfg.HoldTime or 0)) end
		elseif res == "blocked" then
			knockback(first.model, first.root.Position - root.Position, cfg.BlockPush or 8, 0)
		end
	end
end

Attack.OnServerEvent:Connect(function(player, aim)
	local char = player.Character
	if not aliveHumanoid(char) then return end
	local mode = char:GetAttribute("ApacheMode")
	local cfg = Config.Get(mode)
	local tool = getTool(player)
	if not cfg or not tool or tool.Parent ~= char then return end
	if mode == "Gun" and char:GetAttribute("CloseQuarters") then return end -- blades only up close
	if os.clock() < ((getState(player) :: any).attackLockUntil or 0) then return end -- still drawing
	local hum0 = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	if (hum0:GetAttribute("ApacheStunUntil") or 0) > os.clock() or char:GetAttribute("Blocking") then return end
	local s = getState(player)
	local now = os.clock()
	if now - s.lastAttack < Config.AttackCooldown(mode, s.combo) * 0.85 then return end -- small tolerance for latency jitter
	-- stamina: knife and knuckles cost the most; shots only cost when a round actually fires
	local combo = (now - s.lastComboTime > (cfg.ComboWindow or 1)) and 1 or s.combo + 1
	local willFire = mode ~= "Gun" or (not s.reloading and (tool:GetAttribute("Ammo") or 0) > 0)
	if willFire and not spend(player, char :: Model, Config.AttackCost(mode, combo), true) then return end
	s.lastAttack = now
	if mode == "Gun" then
		fireGun(player, char, tool, aim)
	else
		-- momentum: a strike straight out of a dash hits harder
		local lm = lastMove[player]
		local recent = lm and lm.Dash or 0
		local mul = (now - recent <= Config.Momentum.Window) and Config.Momentum.Mul or 1
		if mul > 1 then Fx:FireClient(player, { kind = "Momentum" }); Economy.track(player, "Momentum") end
		swingMelee(player, char, mode, mul)
	end
end)

------------------------------------------------------------------ close quarters: proximity haste + blades only
local CollectionService = game:GetService("CollectionService")
local CQ = Config.CloseQuarters
local cqZones = CollectionService:GetTagged("CQBZone")
CollectionService:GetInstanceAddedSignal("CQBZone"):Connect(function() cqZones = CollectionService:GetTagged("CQBZone") end)
CollectionService:GetInstanceRemovedSignal("CQBZone"):Connect(function() cqZones = CollectionService:GetTagged("CQBZone") end)
local function zoneAt(pos: Vector3): string?
	for _, z in ipairs(cqZones) do
		if z:IsA("BasePart") and z:IsDescendantOf(workspace) then -- maps waiting in ServerStorage keep their tags
			local p = z.CFrame:PointToObjectSpace(pos)
			local h = z.Size / 2
			if math.abs(p.X) <= h.X and math.abs(p.Z) <= h.Z and p.Y <= h.Y + 4 and p.Y >= -h.Y - 2 then return z:GetAttribute("ZoneName") end
		end
	end
	return nil
end
local npcSetMode: (Model, string?) -> () -- defined with the enemies below
local cqAcc = 0
RunService.Heartbeat:Connect(function(dt)
	cqAcc += dt
	if cqAcc < 0.15 then return end
	cqAcc = 0
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if aliveHumanoid(c) and c:FindFirstChild("HumanoidRootPart") and not p:GetAttribute("InMenu") then table.insert(list, { char = c, player = p }) end
	end
	for _, n in ipairs(CollectionService:GetTagged("ApacheNPC")) do
		if aliveHumanoid(n) and n:FindFirstChild("HumanoidRootPart") then table.insert(list, { char = n }) end
	end
	for i, a in ipairs(list) do
		local pos = a.char.HumanoidRootPart.Position
		local reason = zoneAt(pos)
		if not reason then
			for j, b in ipairs(list) do
				-- any two fighters (enemies don't trigger each other)
				if i ~= j and (a.player or b.player) and (b.char.HumanoidRootPart.Position - pos).Magnitude <= CQ.Range then
					reason = "Engaged"
					break
				end
			end
		end
		local on = reason ~= nil
		if a.char:GetAttribute("CloseQuarters") ~= on then a.char:SetAttribute("CloseQuarters", on) end
		if a.char:GetAttribute("CQReason") ~= reason then a.char:SetAttribute("CQReason", reason) end
		-- a revolver drawn when the fighting closes in is swapped for the blade or the knuckles: whichever you used last
		if on and a.player and a.char:GetAttribute("ApacheMode") == "Gun" then applyMode(a.player, (getState(a.player) :: any).lastMelee or "Knife") end
	end
end)

------------------------------------------------------------------ Apache gang enemies
-- R6 NPCs carrying the same Apache (holster, modes, poses and FX all go through the normal client paths). They wake up
-- when a player is near, fight with their kind's mode (Pistoliers shoot at range and switch to the knife in close
-- quarters), path through the hotspot interiors, and respawn at their marker.
local PathfindingService = game:GetService("PathfindingService")
local StarterPackS = game:GetService("StarterPack")
local ENEMY = Config.Enemies
local R6ANIM = { idle = "rbxassetid://180435571", walk = "rbxassetid://180426354" }
local brains: { [Model]: any } = {}

npcSetMode = function(npc: Model, mode: string?)
	local prev = npc:GetAttribute("ApacheMode")
	if prev == mode then return end
	npc:SetAttribute("ApacheMode", mode)
	setOutline(npc, mode)
	Fx:FireAllClients({ kind = "ModeChanged", char = npc, mode = mode, prev = prev })
end

local function dress(npc: Model, def, kind: string?)
	-- every gang type reads differently at a glance (silhouette first, then colour)
	local head = npc:FindFirstChild("Head") :: BasePart?
	local torso = npc:FindFirstChild("Torso") :: BasePart?
	local la = npc:FindFirstChild("Left Arm") :: BasePart?
	local ra = npc:FindFirstChild("Right Arm") :: BasePart?
	local F, MT = Enum.Material.Fabric, Enum.Material.Metal
	local UP = CFrame.Angles(0, 0, math.pi / 2) -- cylinders run along X; this stands them up
	local function weldTo(p: BasePart, to: BasePart, rel: CFrame)
		p.Anchored = false; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.Massless = true; p.CastShadow = false
		p.CFrame = to.CFrame * rel
		local w = Instance.new("Weld"); w.Part0 = to; w.Part1 = p; w.C0 = rel; w.Parent = p
		p.Parent = npc
		return p
	end
	local function mk(to: BasePart?, size: Vector3, rel: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?)
		if not to then return nil end
		local p = Instance.new("Part")
		p.Size = size; p.Color = color; p.Material = mat or F
		if shape then p.Shape = shape end
		return weldTo(p, to, rel)
	end
	local function scarf(color: Color3)
		mk(torso, Vector3.new(1.3, 0.35, 1.1), CFrame.new(0, 1.05, 0), color)
		mk(torso, Vector3.new(0.5, 0.7, 0.2), CFrame.new(0.2, 0.7, -0.58) * CFrame.Angles(0, 0, 0.3), color)
	end
	local function moustache(color: Color3, w: number)
		mk(head, Vector3.new(w, 0.12, 0.08), CFrame.new(0, -0.14, -0.6), color)
		for _, sx in ipairs({ -1, 1 }) do
			mk(head, Vector3.new(0.18, 0.1, 0.08), CFrame.new(sx * (w / 2 + 0.05), -0.2, -0.6) * CFrame.Angles(0, 0, sx * 0.6), color)
		end
	end
	if kind == "Cutthroat" then
		-- lean street knife: marinière stripes, flat cap, red scarf
		for _, y in ipairs({ 0.55, 0.05, -0.45 }) do mk(torso, Vector3.new(2.02, 0.2, 1.02), CFrame.new(0, y, 0), Color3.fromRGB(222, 216, 204)) end
		for _, arm in ipairs({ la, ra }) do mk(arm, Vector3.new(1.02, 0.18, 1.02), CFrame.new(0, 0.55, 0), Color3.fromRGB(222, 216, 204)) end
		mk(head, Vector3.new(0.5, 1.5, 1.5), CFrame.new(0, 0.62, 0.05) * UP * CFrame.Angles(0.12, 0, 0), def.Pants, F, Enum.PartType.Cylinder)
		mk(head, Vector3.new(1.3, 0.12, 0.6), CFrame.new(0, 0.45, -0.75), def.Pants)
		scarf(def.Scarf)
	elseif kind == "Bruiser" then
		-- bald heavy: handlebar moustache, braces over a work shirt, leather wrist wraps
		moustache(Color3.fromRGB(44, 30, 22), 0.75)
		for _, sx in ipairs({ -0.5, 0.5 }) do mk(torso, Vector3.new(0.24, 2.04, 1.04), CFrame.new(sx, 0, 0), Color3.fromRGB(36, 30, 26), Enum.Material.Leather) end
		mk(torso, Vector3.new(2.04, 0.3, 1.04), CFrame.new(0, -0.9, 0), Color3.fromRGB(60, 42, 30), Enum.Material.Leather)
		for _, arm in ipairs({ la, ra }) do mk(arm, Vector3.new(1.04, 0.35, 1.04), CFrame.new(0, -0.62, 0), Color3.fromRGB(120, 86, 58), Enum.Material.Leather) end
		mk(torso, Vector3.new(0.7, 0.3, 0.12), CFrame.new(0, 0.95, -0.52), def.Scarf)
	elseif kind == "Pistolier" then
		-- the duellist: bowler hat, long coat with lapels and tails
		mk(head, Vector3.new(0.12, 1.75, 1.75), CFrame.new(0, 0.5, 0) * UP, Color3.fromRGB(28, 26, 26), F, Enum.PartType.Cylinder)
		mk(head, Vector3.new(0.5, 1.2, 1.2), CFrame.new(0, 0.78, 0) * UP, Color3.fromRGB(28, 26, 26), F, Enum.PartType.Cylinder)
		mk(head, Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 0.86, 0), Color3.fromRGB(28, 26, 26), F, Enum.PartType.Ball)
		mk(head, Vector3.new(0.08, 1.22, 1.22), CFrame.new(0, 0.6, 0) * UP, Color3.fromRGB(110, 30, 30), F, Enum.PartType.Cylinder)
		for _, sx in ipairs({ -1, 1 }) do
			mk(torso, Vector3.new(0.5, 1.6, 0.12), CFrame.new(sx * 0.55, 0.15, -0.55) * CFrame.Angles(0, 0, sx * 0.18), def.Shirt:Lerp(Color3.new(0, 0, 0), 0.35))
			mk(torso, Vector3.new(0.95, 1.5, 0.12), CFrame.new(sx * 0.53, -1.55, 0.5), def.Shirt) -- tails
		end
		mk(torso, Vector3.new(2.04, 1.5, 0.12), CFrame.new(0, -1.55, 0.53), def.Shirt)
		scarf(def.Scarf)
	elseif kind == "Chef" then
		-- the boss: tall top hat, frock coat with tails, crimson sash, gold epaulettes and watch chain
		local black, gold, crimson = Color3.fromRGB(18, 16, 18), Color3.fromRGB(206, 164, 72), Color3.fromRGB(150, 22, 34)
		mk(head, Vector3.new(0.12, 1.85, 1.85), CFrame.new(0, 0.52, 0) * UP, black, F, Enum.PartType.Cylinder)
		mk(head, Vector3.new(1.5, 1.2, 1.2), CFrame.new(0, 1.28, 0) * UP, black, F, Enum.PartType.Cylinder)
		mk(head, Vector3.new(0.22, 1.22, 1.22), CFrame.new(0, 0.7, 0) * UP, crimson, F, Enum.PartType.Cylinder)
		moustache(Color3.fromRGB(30, 24, 22), 0.9)
		mk(torso, Vector3.new(0.35, 2.6, 1.06), CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, 0.62), crimson) -- sash
		for _, sx in ipairs({ -1, 1 }) do
			mk(torso, Vector3.new(0.9, 0.22, 1.1), CFrame.new(sx * 1.05, 1.02, 0), gold, MT) -- epaulettes
			for k = 0, 3 do mk(torso, Vector3.new(0.08, 0.3, 0.08), CFrame.new(sx * (1.25 + k * 0.05), 0.82, -0.3 + k * 0.2), gold, MT) end
			mk(torso, Vector3.new(0.95, 1.9, 0.12), CFrame.new(sx * 0.53, -1.8, 0.5), black) -- long tails
			mk(torso, Vector3.new(0.45, 1.7, 0.12), CFrame.new(sx * 0.6, 0.1, -0.55) * CFrame.Angles(0, 0, sx * 0.15), black) -- lapels
		end
		mk(torso, Vector3.new(0.9, 0.06, 0.06), CFrame.new(-0.2, -0.35, -0.54) * CFrame.Angles(0, 0, -0.2), gold, MT) -- watch chain
		mk(torso, Vector3.new(0.22, 0.22, 0.08), CFrame.new(0.28, -0.45, -0.55), gold, MT)
		scarf(def.Scarf)
	else
		mk(head, Vector3.new(0.5, 1.5, 1.5), CFrame.new(0, 0.62, 0.05) * UP * CFrame.Angles(0.12, 0, 0), def.Pants, F, Enum.PartType.Cylinder)
		scarf(def.Scarf)
	end
end

local markerLive: { [BasePart]: Model } = {}
-- period character models (from the "1800s Liège" cloud session, ServerStorage.LiegeNPCs, R6). Each enemy type names
-- its model in Config.Enemies[...].Template; a random variant is cloned. Without the library we fall back to the
-- generated look (HumanoidDescription + dress()).
local NPCLib = game:GetService("ServerStorage"):FindFirstChild("LiegeNPCs")
local function npcTemplate(id: string?): Model?
	if not (id and NPCLib) then return nil end
	local list = {}
	for _, m in ipairs(NPCLib:GetDescendants()) do
		if m:IsA("Model") and m:GetAttribute("NPCId") == id then table.insert(list, m) end
	end
	return #list > 0 and list[math.random(1, #list)] or nil
end

local function spawnEnemy(marker: BasePart, liveFolder: Instance)
	local existing = markerLive[marker]
	if existing and existing.Parent and aliveHumanoid(existing) then return end
	local kind = marker:GetAttribute("Kind")
	local def = ENEMY[kind]
	if not def then return end
	local template = npcTemplate(def.Template)
	local npc: Model
	local baked = 1 -- scale already built into the template's geometry
	if template then
		npc = template:Clone()
		baked = npc:GetAttribute("Scale") or 1
		local props = npc:FindFirstChild("Props")
		if props then props:Destroy() end -- they carry the real Apache instead of a prop knife / knuckle-duster
		for _, d in ipairs(npc:GetDescendants()) do
			if d:IsA("ProximityPrompt") then d:Destroy() end
		end
	else
		local desc = Instance.new("HumanoidDescription")
		local skin = ({ Color3.fromRGB(234, 192, 160), Color3.fromRGB(204, 158, 124), Color3.fromRGB(176, 128, 96) })[math.random(1, 3)]
		desc.HeadColor = skin; desc.LeftArmColor = skin; desc.RightArmColor = skin
		desc.TorsoColor = def.Shirt; desc.LeftLegColor = def.Pants; desc.RightLegColor = def.Pants
		local ok, made = pcall(function() return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6) end)
		if not ok or not made then return end
		npc = made
	end
	npc.Name = def.Title
	local hum = npc:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.MaxHealth = def.Health; hum.Health = def.Health; hum.WalkSpeed = def.Speed
	hum.DisplayName = def.Title
	hum.NameDisplayDistance = 45; hum.HealthDisplayDistance = 45
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	local bounty = def.Bounty or { Coins = 15, XP = 30 }
	npc:SetAttribute("BountyCoins", bounty.Coins)
	npc:SetAttribute("BountyXP", bounty.XP)
	if def.Boss then npc:SetAttribute("Boss", true) end
	if def.Defense then
		npc:SetAttribute("Defense", def.Defense)
		for _, k in ipairs({ "ParryChance", "ParryCooldown", "WeaveChance", "WeaveChanceGun" }) do
			if def[k] then npc:SetAttribute(k, def[k]) end
		end
	end
	if marker:GetAttribute("ModSpawn") then
		-- spawned from the mod panel: no bounty (no coin farming), gone for good when it dies
		npc:SetAttribute("BountyCoins", 0)
		npc:SetAttribute("BountyXP", 0)
		npc:SetAttribute("ModSpawn", true)
	end
	for _, s in ipairs(npc:GetDescendants()) do if s:IsA("LocalScript") or s:IsA("Script") then s:Destroy() end end
	if not template then dress(npc, def, kind) end
	-- don't spawn inside furniture: take the first clear spot around the marker
	local clearParams = OverlapParams.new()
	clearParams.FilterType = Enum.RaycastFilterType.Exclude
	clearParams.FilterDescendantsInstances = { npc }
	local spot = marker.Position
	for _, o in ipairs({ { 0, 0 }, { 3.5, 0 }, { -3.5, 0 }, { 0, 3.5 }, { 0, -3.5 }, { 4, 4 }, { -4, -4 }, { 4, -4 }, { -4, 4 } }) do
		local p = marker.Position + Vector3.new(o[1], 0, o[2])
		if #workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 0.6, 0)), Vector3.new(2.4, 4.6, 2.4), clearParams) == 0 then spot = p break end
	end
	-- templates pivot at the feet (the marker sits 3 studs above the street); generated rigs pivot at the root
	local lift = template and (-3 + 0.1) or 0.5
	npc:PivotTo(CFrame.new(spot + Vector3.new(0, lift, 0)) * CFrame.Angles(0, marker:GetAttribute("Yaw") or math.random() * math.pi * 2, 0))
	npc:SetAttribute("Kind", kind)
	npc:SetAttribute("Hotspot", marker:GetAttribute("Hotspot"))
	npc.Parent = liveFolder
	local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart
	-- the weapon (always in hand; the holster copy shows while the mode is nil)
	local src = StarterPackS:FindFirstChild(Config.ToolName)
	local tool = src and src:Clone()
	if tool then
		for _, d in ipairs(tool:GetDescendants()) do if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end end
		-- performance: 40 enemies x 20 tiny detail meshes was ~800 extra physics/render parts for no visible gain
		for _, d in ipairs(tool:GetChildren()) do
			if d:IsA("BasePart") and d.Name:sub(1, 7) == "Detail_" then d:Destroy()
			elseif d:IsA("BasePart") then d.CanTouch = false; d.CanQuery = false; d.CastShadow = false end
		end
		tool:SetAttribute("Skin", def.Skin)
		for _, p in ipairs(tool:GetChildren()) do Config.SkinPart(p, Config.ShopItem(def.Skin)) end
		tool.Parent = npc
		hum:EquipTool(tool)
		buildHolster(npc, tool)
	end
	-- server owns the physics (set after the tool/holster welds, which reset ownership)
	task.defer(function() pcall(function() root:SetNetworkOwner(nil) end) end)
	-- turning toward a target is done by a constraint, so it never cancels the Humanoid's walk
	local att = root:FindFirstChild("RootAttachment") or Instance.new("Attachment", root)
	local align = Instance.new("AlignOrientation")
	align.Name = "FaceTarget"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.MaxTorque = 1e6
	align.Responsiveness = 35
	align.Enabled = false
	align.Parent = root
	-- size: def.Scale is the final size; templates already have `baked` built in, so only the rest is applied
	local extra = (def.Scale or 1) / baked
	if math.abs(extra - 1) > 0.03 then
		npc:ScaleTo(extra)
		if tool then tool.Grip = CFrame.new(tool.Grip.Position * extra) * tool.Grip.Rotation end
	end
	CollectionService:AddTag(npc, "ApacheNPC")
	-- locomotion animations (server-side Animator replicates to every client)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local function load(id)
		local a = Instance.new("Animation"); a.AnimationId = id
		local okA, tr = pcall(function() return animator:LoadAnimation(a) end)
		return okA and tr or nil
	end
	local b = {
		kind = kind, def = def, home = marker.Position, marker = marker, root = root, hum = hum, tool = tool,
		lastAttack = 0, lastSwing = 0, combo = 0, readyAt = 0, ammo = 6, strafe = 1, strafeAt = 0,
		path = nil, wp = 1, pathAt = 0, pathBusy = false, idle = load(R6ANIM.idle), walk = load(R6ANIM.walk),
		align = align, ownerAt = 0, flank = math.random() * math.pi * 2, dashAt = 0, reach = def.Boss and 1.6 or 0,
	}
	if b.idle then b.idle.Looped = true; b.idle:Play() end
	if b.walk then b.walk.Looped = true; b.walk:Play(0.1, 0.01, 1) end
	brains[npc] = b
	markerLive[marker] = npc
	-- getting hit always gets their attention, sight or not
	local lastHp = hum.Health
	hum.HealthChanged:Connect(function(h)
		if h < lastHp and h > 0 then
			b.engaged = true; b.lastSeen = os.clock()
			-- remember who did it: a shot from any range provokes them (beyond their aggro radius and leash)
			local tag = hum:FindFirstChild("creator") :: ObjectValue?
			local who = tag and tag.Value
			if who and who:IsA("Player") and who.Character then
				b.provoker, b.provokedUntil = who.Character, os.clock() + 15
			end
		end
		lastHp = h
	end)
	-- Died can fire more than once for a ragdolled R6 rig (the neck joint is gone), so handle it exactly once.
	-- Never force the Humanoid out of Dead here: leaving Dead re-triggers Died and used to queue a respawn per frame,
	-- which multiplied the gang into the hundreds and tanked the frame rate.
	local handled = false
	hum.Died:Connect(function()
		if handled then return end
		handled = true
		brains[npc] = nil
		npc:SetAttribute("ApacheMode", nil)
		setOutline(npc, nil)
		align.Enabled = false
		ragdoll(npc)
		task.delay(5, function() if npc.Parent then npc:Destroy() end end)
		if marker:GetAttribute("ModSpawn") then
			task.delay(5, function() if marker.Parent then marker:Destroy() end end) -- mod spawns don't come back
			return
		end
		task.delay(def.Respawn, function()
			-- one living enemy per marker, ever
			local cur = markerLive[marker]
			if cur and cur ~= npc and cur.Parent and aliveHumanoid(cur) then return end
			if marker.Parent then spawnEnemy(marker, liveFolder) end
		end)
	end)
end

local function nearestPlayer(pos: Vector3, maxDist: number): (Model?, number)
	local best, bd = nil, maxDist
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and aliveHumanoid(c) and not p:GetAttribute("InMenu") then
			local d = (r.Position - pos).Magnitude
			if d < bd then best, bd = c, d end
		end
	end
	return best, bd
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
local function canSee(npc: Model, from: Vector3, target: Model, to: Vector3): boolean
	losParams.FilterDescendantsInstances = { npc, target }
	return workspace:Raycast(from, to - from, losParams) == nil
end

local function pathTo(b, goal: Vector3)
	if b.pathBusy then return end
	b.pathBusy = true
	task.spawn(function()
		local path = PathfindingService:CreatePath({ AgentRadius = 2.2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(function() path:ComputeAsync(b.root.Position, goal) end)
		if ok and path.Status == Enum.PathStatus.Success then b.path, b.wp = path:GetWaypoints(), 2 else b.path = nil end
		b.pathAt = os.clock()
		b.pathBusy = false
	end)
end

local function npcShoot(npc: Model, b, target: Model)
	local head = npc:FindFirstChild("Head") :: BasePart?
	local thead = target:FindFirstChild("Head") :: BasePart?
	if not (head and thead and b.tool) then return end
	local muzzle = b.tool:FindFirstChild("Handle") and b.tool.Handle:FindFirstChild("Muzzle")
	local origin = muzzle and muzzle.WorldPosition or head.Position
	local dir = (thead.Position - Vector3.new(0, 0.7, 0) - head.Position).Unit
	local spread = math.rad(b.def.Spread or 3)
	dir = (CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(rng:NextNumber(-spread, spread), rng:NextNumber(-spread, spread), 0)).LookVector
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { npc }
	local res = workspace:Raycast(head.Position, dir * Config.Modes.Gun.Range, params)
	local hitPos = res and res.Position or (head.Position + dir * Config.Modes.Gun.Range)
	local hitHum = res and aliveHumanoid(res.Instance:FindFirstAncestorOfClass("Model"))
	if hitHum and Players:GetPlayerFromCharacter(hitHum.Parent) then
		damage(nil, hitHum, math.floor((b.def.GunDamage or 12) * Config.GunFalloff((hitPos - head.Position).Magnitude)), "Gun", hitPos, false, npc)
	else
		hitHum = nil
	end
	Fx:FireAllClients({ kind = "Shot", char = npc, origin = origin, hitPos = hitPos, normal = res and res.Normal or nil, hitCharacter = hitHum ~= nil })
	b.ammo -= 1
	if b.ammo <= 0 then
		b.ammo = 6
		b.readyAt = os.clock() + Config.Modes.Gun.ReloadTime + 0.3
		Fx:FireAllClients({ kind = "Reload", char = npc, time = Config.Modes.Gun.ReloadTime })
	end
end

local function npcSwing(npc: Model, b, mode: string)
	local cfg = Config.Modes[mode]
	local now = os.clock()
	b.combo = (now - b.lastSwing > (cfg.ComboWindow or 1)) and 1 or b.combo + 1
	b.lastSwing = now
	local combo = b.combo
	Fx:FireAllClients({ kind = "Swing", char = npc, mode = mode, combo = combo })
	if mode == "Knife" then b.root.AssemblyLinearVelocity += b.root.CFrame.LookVector * 14 end
	task.delay(0.12, function()
		if not npc.Parent or not aliveHumanoid(npc) then return end
		for _, t in ipairs(meleeTargets(npc, cfg.Range + 0.5 + (b.reach or 0), cfg.ArcDegrees)) do
			if Players:GetPlayerFromCharacter(t.model) then
				local hitPos = t.root.Position + Vector3.new(0, 0.6, 0)
				if mode == "Knuckles" then
					local fin = combo % 3 == 0
					local res = damage(nil, t.hum, math.floor((fin and cfg.FinisherDamage or cfg.Damage) * b.def.DamageMul), mode, hitPos, fin, npc)
					if res == "hit" then
						knockback(t.model, t.root.Position - b.root.Position, (fin and cfg.FinisherKnockback or cfg.Knockback) * 0.85, fin and 0.5 or 0.1)
					elseif res == "blocked" then
						knockback(t.model, t.root.Position - b.root.Position, (cfg.BlockPush or 8) * 0.85, 0)
					end
				else
					damage(nil, t.hum, math.floor(cfg.Damage * b.def.DamageMul), mode, hitPos, false, npc)
				end
				break
			end
		end
	end)
end

-- gap closer: a short dash toward where the target is heading
local function npcDash(npc: Model, b, dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.1 then return end
	local att = b.root:FindFirstChild("RootAttachment")
	if not att then return end
	local lv = Instance.new("LinearVelocity")
	lv.Name = "NPCDash"
	lv.Attachment0 = att
	lv.MaxForce = 60000
	lv.VectorVelocity = flat.Unit * 54
	lv.Parent = b.root
	Debris:AddItem(lv, 0.24)
	Fx:FireAllClients({ kind = "Move", char = npc, move = "Dash" })
end

-- wall clearance: every move order keeps the enemy a few studs off walls and furniture instead of grinding into them
local WALL_CLEAR = 3
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true -- invisible zone volumes and decals don't count
local PROBES: { Vector3 } = {}
for i = 0, 7 do
	local a = i * math.pi / 4
	table.insert(PROBES, Vector3.new(math.cos(a), 0, math.sin(a)))
end
local function isWall(r: RaycastResult?): boolean
	return r ~= nil and math.abs(r.Normal.Y) < 0.5
end
local function safeMove(npc: Model, b, goal: Vector3)
	local root = b.root
	local from = root.Position - Vector3.new(0, 0.6, 0) -- waist height: catches tables and counters too
	local filt: { Instance } = { npc }
	if npc.Parent then table.insert(filt, npc.Parent) end
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(filt, p.Character) end end
	wallParams.FilterDescendantsInstances = filt
	-- repel from anything closer than WALL_CLEAR
	local push = Vector3.zero
	for _, d in ipairs(PROBES) do
		local r = workspace:Raycast(from, d * WALL_CLEAR, wallParams)
		if r and isWall(r) then push += Vector3.new(r.Normal.X, 0, r.Normal.Z) * (WALL_CLEAR - r.Distance) end
	end
	-- never aim into a wall: stop short of it and slide along it
	local flat = Vector3.new(goal.X - from.X, 0, goal.Z - from.Z)
	if flat.Magnitude > 0.5 then
		local r = workspace:Raycast(from, flat + flat.Unit * WALL_CLEAR, wallParams)
		if r and isWall(r) and r.Distance < flat.Magnitude + WALL_CLEAR then
			local n = Vector3.new(r.Normal.X, 0, r.Normal.Z)
			local stop = math.max(r.Distance - WALL_CLEAR, 0)
			local along = flat - n * flat:Dot(n)
			local g = from + flat.Unit * stop
			if along.Magnitude > 0.5 then g += along.Unit * math.min(along.Magnitude, 6) end
			goal = Vector3.new(g.X, goal.Y, g.Z)
		end
	end
	goal += push * 1.5
	b.hum:MoveTo(goal)
end

local function think(npc: Model, b, now: number)
	local root, hum = b.root, b.hum
	if not root.Parent then return end
	local def = b.def
	local v = root.AssemblyLinearVelocity
	local sp = Vector3.new(v.X, 0, v.Z).Magnitude
	if b.walk then b.walk:AdjustWeight(math.clamp(sp / 6, 0.01, 1), 0.15); b.walk:AdjustSpeed(math.max(sp / 14, 0.4)) end
	if npc:GetAttribute("Drill") then return end -- the tutorial's sparring partner: ApacheTutorial moves him
	-- staggered (parried / guard broken)
	if (hum:GetAttribute("ApacheStunUntil") or 0) > now then hum:MoveTo(root.Position) return end
	-- the Guard never swings: guard up, facing the nearest fighter, shuffling in at blocking speed.
	-- Passive enemies (mod panel toggle) do the same without moving: they keep their weapon out and their reflexes,
	-- but never attack, so you can test hits on them in peace.
	if def.Defense == "Block" or npc:GetAttribute("Passive") then
		local target, dist = nearestPlayer(root.Position, math.max(def.Aggro, 60))
		local wantMode = def.Defense == "Block" and "Knuckles" or (target and def.Mode or nil)
		if npc:GetAttribute("ApacheMode") ~= wantMode then npcSetMode(npc, wantMode) end
		if def.Defense == "Block" then
			local dB = defOf(npc)
			if not dB.blocking then
				dB.blocking, dB.blockStart = true, now - 1 -- held, not freshly raised: hits are blocked, never parried
				npc:SetAttribute("Blocking", true)
			end
		end
		local troot = target and target:FindFirstChild("HumanoidRootPart") :: BasePart?
		if troot then
			local flat = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
			if flat.Magnitude > 0.1 then
				hum.AutoRotate = false
				b.align.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
				b.align.Enabled = true
			end
			if not npc:GetAttribute("Passive") and dist > 5 then
				hum.WalkSpeed = def.Speed * DEF.BlockSpeedMul
				safeMove(npc, b, troot.Position)
			else
				hum:MoveTo(root.Position)
			end
		else
			b.align.Enabled = false
			hum.AutoRotate = true
			hum:MoveTo(root.Position)
		end
		if now - b.ownerAt > 3 then
			b.ownerAt = now
			if root:GetNetworkOwner() ~= nil then pcall(function() root:SetNetworkOwner(nil) end) end
		end
		return
	end
	-- leashed: walk home and recover before taking another fight
	if b.returning then
		if (root.Position - b.home).Magnitude < 8 then b.returning = false; hum.Health = hum.MaxHealth
		else safeMove(npc, b, b.home) return end
	end
	local target, dist = nearestPlayer(root.Position, def.Aggro)
	-- provoked (shot at): hunt the shooter wherever they are
	local provoked = b.provokedUntil ~= nil and now < b.provokedUntil and b.provoker ~= nil and b.provoker.Parent ~= nil
		and aliveHumanoid(b.provoker) ~= nil and b.provoker:FindFirstChild("HumanoidRootPart") ~= nil
	if provoked then
		target = b.provoker
		dist = ((b.provoker :: any).HumanoidRootPart.Position - root.Position).Magnitude
		b.lastSeen = now -- keep the hunt going even before they regain sight
	end
	if not target then
		npcSetMode(npc, nil)
		b.align.Enabled = false
		hum.AutoRotate = true
		hum.WalkSpeed = def.Speed
		if (root.Position - b.home).Magnitude > 6 then safeMove(npc, b, b.home) end
		return
	end
	if b.engaged and not provoked and (root.Position - b.home).Magnitude > 110 and dist > 20 then
		-- dragged too far from their turf: give up instead of trailing the player across the city
		b.engaged, b.returning = false, true
		npcSetMode(npc, nil)
		b.align.Enabled = false
		hum.AutoRotate = true
		hum.WalkSpeed = def.Speed
		safeMove(npc, b, b.home)
		return
	end
	local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = npc:FindFirstChild("Head") :: BasePart
	local visible = canSee(npc, head.Position, target, troot.Position)
	local direct = visible and canSee(npc, root.Position - Vector3.new(0, 1.2, 0), target, troot.Position - Vector3.new(0, 1.2, 0))
	if now - (b.stuckCheck or 0) > 0.6 then
		local moved = b.lastPos and (root.Position - b.lastPos).Magnitude or 99
		if b.wantMove and moved < 0.6 then hum.Jump = true; b.path = nil; b.pathAt = 0 end
		b.lastPos, b.stuckCheck = root.Position, now
	end
	-- aggro needs line of sight: being near their building (or behind a wall) isn't enough. Out of sight and behind
	-- them you can sneak in for a backstab; within their view cone, or close enough to hear, they spot you.
	if visible then
		local toT = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
		local inCone = toT.Magnitude < 1e-3 or root.CFrame.LookVector:Dot(toT.Unit) > math.cos(math.rad(70))
		if inCone or dist < 8 or b.engaged then b.lastSeen = now end
	end
	if not b.engaged then
		if not (b.lastSeen and now - b.lastSeen < 0.2) then
			npcSetMode(npc, nil)
			if (root.Position - b.home).Magnitude > 6 then safeMove(npc, b, b.home) end
			return
		end
	elseif now - (b.lastSeen or 0) > 6 and dist > 18 then
		-- lost you for a while: give up and go back to their post
		b.engaged = false
		npcSetMode(npc, nil)
		b.align.Enabled = false
		hum.AutoRotate = true
		hum.WalkSpeed = def.Speed
		safeMove(npc, b, b.home)
		return
	end
	b.engaged = true
	local cq = npc:GetAttribute("CloseQuarters")
	local want = def.Mode
	if def.Boss then
		want = (dist > 16 and not cq) and "Gun" or (dist > 7.5 and "Knife" or "Knuckles")
	elseif want == "Gun" and (cq or dist < 11) then
		want = "Knife"
	end
	if npc:GetAttribute("ApacheMode") ~= want then
		local fromHolster = npc:GetAttribute("ApacheMode") == nil
		npcSetMode(npc, want)
		b.readyAt = now + (fromHolster and 0.65 or 0.3)
	end
	-- speed: pursuit sprint when the target runs, close-quarters haste, boss rage under half health
	local tv = troot.AssemblyLinearVelocity
	local flatTo = Vector3.new(troot.Position.X - root.Position.X, 0, troot.Position.Z - root.Position.Z)
	local dirTo = flatTo.Magnitude > 0.1 and flatTo.Unit or root.CFrame.LookVector
	local fleeing = Vector3.new(tv.X, 0, tv.Z):Dot(dirTo) > 6
	local rage = def.Boss and hum.Health < hum.MaxHealth * 0.5
	hum.WalkSpeed = def.Speed + ((fleeing and dist > 12) and 5 or 0) + (cq and Config.CloseQuarters.Haste or 0) + (rage and 4 or 0)
	if (hum:GetAttribute("ApacheHoldUntil") or 0) > now then hum.WalkSpeed *= 0.35 end -- just punched
	-- aim where the target is heading, fanned out per NPC so a group surrounds instead of queueing
	local lead = math.clamp(dist / math.max(hum.WalkSpeed, 1), 0, 0.7)
	local aimPt = troot.Position + Vector3.new(tv.X, 0, tv.Z) * lead
	if dist > 10 then aimPt += Vector3.new(math.cos(b.flank), 0, math.sin(b.flank)) * math.min(6, (dist - 10) * 0.5) end
	local function followPath(refresh: number)
		if b.path and b.path[b.wp] then
			local wp = b.path[b.wp]
			safeMove(npc, b, wp.Position)
			if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
			if (wp.Position - root.Position).Magnitude < 3.5 then b.wp += 1 end
			if now - b.pathAt > 1.5 then pathTo(b, troot.Position) end
		elseif now - b.pathAt > refresh then
			pathTo(b, troot.Position)
		end
	end
	if want == "Gun" then
		b.wantMove = true
		if not visible or dist > 36 then
			if direct then b.path = nil; safeMove(npc, b, aimPt) else followPath(1.0) end
		elseif dist < 18 then
			safeMove(npc, b, root.Position - dirTo * 8)
		else
			if now > b.strafeAt then b.strafe, b.strafeAt = -b.strafe, now + rng:NextNumber(1.2, 2.2) end
			safeMove(npc, b, root.Position + Vector3.new(-dirTo.Z, 0, dirTo.X) * 6 * b.strafe)
		end
	else
		b.wantMove = dist > Config.Modes[want].Range * 0.8
		if direct and dist > 9 and dist < 24 and now > (b.dashAt or 0) and now >= b.readyAt then
			b.dashAt = now + (def.Boss and rng:NextNumber(1.8, 2.8) or rng:NextNumber(2.6, 4.2))
			npcDash(npc, b, aimPt - root.Position)
		end
		if direct then
			b.path = nil
			if b.wantMove then safeMove(npc, b, aimPt) else safeMove(npc, b, root.Position) end
		else
			followPath(0.8)
		end
	end
	-- face the target while fighting (constraint-driven, so walking isn't interrupted)
	if dist < 18 or want == "Gun" then
		hum.AutoRotate = false
		b.align.CFrame = CFrame.lookAt(Vector3.zero, dirTo)
		b.align.Enabled = true
	else
		b.align.Enabled = false
		hum.AutoRotate = true
	end
	if now - b.ownerAt > 3 then
		b.ownerAt = now
		if root:GetNetworkOwner() ~= nil then pcall(function() root:SetNetworkOwner(nil) end) end
	end
	-- attack
	local cd = def.Cooldown * (rage and 0.75 or 1)
	if now >= b.readyAt and now - b.lastAttack >= cd then
		if want == "Gun" then
			if visible and dist <= 90 then b.lastAttack = now; npcShoot(npc, b, target) end
		elseif dist <= Config.Modes[want].Range + 0.8 + (b.reach or 0) then
			b.lastAttack = now
			npcSwing(npc, b, want)
		end
	end
end

-- spawn the gang at the map's markers, then run the brains at 10 Hz
task.defer(function()
	local liege = workspace:WaitForChild(workspace:GetAttribute("MapRoot") or "Liege", 10)
	local markers = liege and liege:FindFirstChild("Enemies")
	if not markers then return end
	local live = liege:FindFirstChild("EnemiesLive") or Instance.new("Folder")
	live.Name = "EnemiesLive"
	live.Parent = liege
	for _, m in ipairs(markers:GetChildren()) do
		if m:IsA("BasePart") then spawnEnemy(m, live) end
	end
end)
local thinkAcc = 0
RunService.Heartbeat:Connect(function(dt)
	thinkAcc += dt
	if thinkAcc < 0.1 then return end
	thinkAcc = 0
	local now = os.clock()
	for npc, b in pairs(brains) do
		-- sleep when nobody is around
		local near = nearestPlayer(b.root.Position, 140)
		if near or (b.provokedUntil and now < b.provokedUntil) then think(npc, b, now) elseif npc:GetAttribute("ApacheMode") then npcSetMode(npc, nil); b.engaged = false end
	end
end)

-- First-join tutorial: ApacheTutorial borrows the enemies and the maps from here
local Tutorial = require(script.Parent:WaitForChild("ApacheTutorial"))
Tutorial.init({
	spawn = function(marker: BasePart, folder: Instance)
		spawnEnemy(marker, folder)
		local npc = markerLive[marker]
		return npc, npc and brains[npc]
	end,
	drop = function(npc: Model, marker: BasePart) brains[npc], markerLive[marker] = nil, nil; npc:Destroy(); marker:Destroy() end,
	foughtAt = function(p: Player): number return (getState(p) :: any).foughtAt or -math.huge end,
	setMode = npcSetMode, swing = npcSwing, economy = Economy, maps = Maps,
})

-- Mod panel (Config.ModUserIds only): spawn any enemy kind or a training dummy in front of you, toggle passive
-- enemies, clear what you spawned. The panel UI (ServerStorage.ApacheModPanel) is only ever given to those accounts,
-- and every request is checked here again.
do
	local SS = game:GetService("ServerStorage")
	local function isMod(p: Player): boolean
		return table.find(Config.ModUserIds or {}, p.UserId) ~= nil
	end
	local remote = Remotes:FindFirstChild("ModAction") :: RemoteFunction?
	if not remote then
		remote = Instance.new("RemoteFunction")
		;(remote :: RemoteFunction).Name = "ModAction"
		;(remote :: RemoteFunction).Parent = Remotes
	end
	local spawned = workspace:FindFirstChild("ModSpawned") or Instance.new("Folder")
	spawned.Name = "ModSpawned"
	spawned.Parent = workspace
	local marks = spawned:FindFirstChild("Markers") or Instance.new("Folder")
	marks.Name = "Markers"
	marks.Parent = spawned
	local passive = false
	local DUMMIES = { { "Dummy1", "Training Dummy" }, { "Dummy2", "Moving Dummy" } }
	-- a floor point `dist` studs in front of the character, and the flat direction they face
	local function inFront(char: Model, dist: number): (Vector3?, Vector3?)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then return nil, nil end
		local lv = root.CFrame.LookVector
		local look = Vector3.new(lv.X, 0, lv.Z)
		look = look.Magnitude > 0.05 and look.Unit or Vector3.new(0, 0, -1)
		local p = root.Position + look * dist
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char, spawned }
		params.RespectCanCollide = true
		local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
		return Vector3.new(p.X, hit and hit.Position.Y or root.Position.Y - 3, p.Z), look
	end
	local function list()
		local enemies = {}
		for _, e in ipairs(Config.ModEnemies or {}) do
			local def = ENEMY[e[1]]
			if def then table.insert(enemies, { id = e[1], title = def.Title, note = e[2] }) end
		end
		local dummies = {}
		for _, d in ipairs(DUMMIES) do table.insert(dummies, { id = d[1], title = d[2] }) end
		return { enemies = enemies, dummies = dummies, passive = passive, maps = Maps.list() }
	end
	local function clear(): number
		local n = 0
		for _, c in ipairs(spawned:GetChildren()) do
			if c ~= marks then n += 1; c:Destroy() end
		end
		marks:ClearAllChildren()
		return n
	end
	Maps.onSwap = function() clear() end -- spawned enemies don't follow to the next map
	;(remote :: RemoteFunction).OnServerInvoke = function(player: Player, action: any, arg: any)
		if not isMod(player) then return false, "Not allowed" end
		if action == "List" then return true, list() end
		local char = player.Character
		if action == "Enemy" then
			local def = typeof(arg) == "string" and ENEMY[arg]
			if not def then return false, "Unknown enemy" end
			local pos, look = inFront(char, 12)
			if not pos or not look then return false, "Spawn yourself first" end
			local m = Instance.new("Part")
			m.Name = arg
			m.Anchored, m.CanCollide, m.CanQuery, m.CanTouch = true, false, false, false
			m.Transparency = 1
			m.Size = Vector3.one
			m.Position = pos + Vector3.new(0, 3, 0) -- markers sit 3 studs above the floor (spawnEnemy's lift)
			m:SetAttribute("Kind", arg)
			m:SetAttribute("ModSpawn", true)
			m:SetAttribute("Yaw", math.atan2(look.X, look.Z)) -- facing you
			m.Parent = marks
			spawnEnemy(m, spawned)
			local npc = markerLive[m]
			if not npc then m:Destroy() return false, "Couldn't spawn " .. def.Title end
			if passive then npc:SetAttribute("Passive", true) end
			return true, def.Title .. " spawned"
		elseif action == "Dummy" then
			local templates = SS:FindFirstChild("DummyTemplates")
			local t = templates and typeof(arg) == "string" and templates:FindFirstChild(arg)
			if not (t and t:IsA("Model")) then return false, "Unknown dummy" end
			local pos, look = inFront(char, 10)
			if not pos or not look then return false, "Spawn yourself first" end
			local dmy = t:Clone()
			local cf, size = t:GetBoundingBox()
			local above = t:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
			local at = pos + Vector3.new(0, above + 0.05, 0)
			dmy:PivotTo(CFrame.lookAt(at, at - look))
			dmy.Parent = spawned
			local hum = dmy:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Died:Connect(function() task.delay(3, function() if dmy.Parent then dmy:Destroy() end end) end)
				if dmy:GetAttribute("Patrol") then
					local home = dmy:GetPivot()
					task.spawn(function()
						local side = 1
						while hum.Parent and hum.Health > 0 do
							hum:MoveTo(home.Position + home.RightVector * 8 * side)
							side = -side
							task.wait(2.2)
						end
					end)
				end
			end
			return true, "Dummy spawned"
		elseif action == "Passive" then
			passive = arg == true
			for _, c in ipairs(spawned:GetChildren()) do
				if c:IsA("Model") and c:GetAttribute("Kind") then c:SetAttribute("Passive", passive or nil) end
			end
			return true, passive and "Spawned enemies won't attack" or "Spawned enemies fight back"
		elseif action == "Clear" then
			return true, ("Cleared %d"):format(clear())
		elseif action == "Map" then
			return Maps.change(arg)
		elseif action == "Tutorial" then
			-- "Start": play it now. "Reset": the title screen offers it again at your next join
			if arg == "Start" then
				if Tutorial.start(player) then return true, "Starting the tutorial" end
				return false, "Can't start the tutorial now"
			end
			Economy.setTutorialDone(player, false)
			return true, "You'll see TUTORIAL at your next join"
		end
		return false, "Bad action"
	end
	-- the panel itself only goes to mods
	local function give(p: Player)
		local panel = SS:FindFirstChild("ApacheModPanel")
		if not (panel and isMod(p)) then return end
		local pg = p:WaitForChild("PlayerGui", 30)
		if pg and not pg:FindFirstChild("ApacheModPanel") then panel:Clone().Parent = pg end
	end
	Players.PlayerAdded:Connect(give)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(give, p) end
end

------------------------------------------------------------------ title screen (ReplicatedFirst.ApacheIntro)
-- Everyone joins "InMenu": out of the fight until they press PLAY, which fires the EnterGame remote.
do
	local EnterGame = Remotes:WaitForChild("EnterGame") :: RemoteEvent
	local function join(p: Player) if p:GetAttribute("InMenu") == nil then p:SetAttribute("InMenu", true) end end
	Players.PlayerAdded:Connect(join)
	for _, p in ipairs(Players:GetPlayers()) do join(p) end
	-- choice: "Tutorial" (new players' big button), "Skip" (beside it) or nothing (PLAY)
	EnterGame.OnServerEvent:Connect(function(p, choice)
		if not p:GetAttribute("InMenu") then return end
		if p:GetAttribute("NewPlayer") then
			if choice == "Tutorial" then Tutorial.start(p) elseif choice == "Skip" then Economy.setTutorialDone(p, true) end
		end
		p:SetAttribute("InMenu", false)
	end)
end

------------------------------------------------------------------ weapon hand
-- a player swapped shoulders: which hand holds the weapon is only a look (shots start at the head), other clients read it
do
	local GunHand = Remotes:WaitForChild("GunHand") :: RemoteEvent
	GunHand.OnServerEvent:Connect(function(p, left)
		if type(left) == "boolean" then p:SetAttribute("GunHand", left and -1 or 1) end
	end)
end

------------------------------------------------------------------ lifecycle
local function onCharacter(player: Player, char: Model)
	local s = getState(player)
	s.reloading = false
	s.combo = 0
	s.exhausted = false
	s.sprintHeld = false
	char:SetAttribute("ApacheMode", nil)
	char:SetAttribute("MaxStamina", ST.Max)
	char:SetAttribute("Stamina", ST.Max)
	char:SetAttribute("Exhausted", false)
	char:SetAttribute("Sprinting", false)
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if hum then
		hum.BreakJointsOnDeath = false
		local diedOnce = false
		hum.Died:Connect(function()
			ragdoll(char)
			if not diedOnce then diedOnce = true; Economy.track(player, "Death") end -- Died can re-fire on a ragdoll
		end)
		hum.StateChanged:Connect(function(_, new)
			if new == Enum.HumanoidStateType.Jumping then spend(player, char, ST.JumpCost, false) end
		end)
	end
	-- tools are re-created from StarterPack on spawn; hook the new one
	task.defer(function()
		local tool = getTool(player) or player:WaitForChild("Backpack"):WaitForChild(Config.ToolName, 5)
		if not tool or not tool:IsA("Tool") then return end
		tool:SetAttribute("Ammo", Config.Modes.Gun.ClipSize)
		tool:SetAttribute("Reloading", false)
		Economy.applySkin(player)
		buildHolster(char, tool)
		local skinConn = player:GetAttributeChangedSignal("Skin"):Connect(function()
			task.defer(function() if char.Parent then buildHolster(char, tool) end end)
		end)
		char.AncestryChanged:Connect(function(_, parent) if not parent then skinConn:Disconnect() end end)
		tool.Equipped:Connect(function()
			-- equipped from the backpack bar (not via X/C/V): default to gun
			if not s.serverSetMode and char:GetAttribute("ApacheMode") == nil then applyMode(player, "Gun") end
		end)
		tool.Unequipped:Connect(function()
			if not s.serverSetMode and char.Parent then
				cancelReload(player)
				char:SetAttribute("ApacheMode", nil)
				setOutline(char, nil)
				Fx:FireAllClients({ kind = "ModeChanged", char = char, mode = nil })
			end
		end)
	end)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(char) onCharacter(player, char) end)
	if player.Character then onCharacter(player, player.Character) end
end)
for _, p in ipairs(Players:GetPlayers()) do
	p.CharacterAdded:Connect(function(char) onCharacter(p, char) end)
	if p.Character then onCharacter(p, p.Character) end
end
Players.PlayerRemoving:Connect(function(player) states[player] = nil end)
