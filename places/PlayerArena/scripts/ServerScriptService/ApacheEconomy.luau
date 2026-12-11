-- Apache economy: coins, XP/levels, shop ownership + equips, weapon skins. Server only.
-- State lives on the Player as attributes (Coins, XP, Level, XPNext, Skin, Trail, Owned=JSON) so the UI can read it.
-- Persisted with DataStoreService; if the place has no API access (e.g. unpublished Studio test) it runs session-only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")

local Apache = ReplicatedStorage:WaitForChild("Apache")
local Config = require(Apache:WaitForChild("Config"))
local Remotes = Apache:WaitForChild("Remotes")
local Fx: RemoteEvent = Remotes:WaitForChild("Fx")
local ShopRemote: RemoteFunction = Remotes:WaitForChild("Shop")
local E = Config.Economy

local Economy = {}

type Profile = { Coins: number, XP: number, Level: number, Owned: { [string]: boolean }, Skin: string, Trail: string, Settings: { [string]: boolean },
	Stats: { [string]: number }, Missions: { { id: string, n: number } }, Receipts: { string } }
local SETTING_KEYS = { Hints = true, Tracker = true, BoldText = true } -- player-facing toggles (top-bar Settings), default on
local VOLUME_KEYS = { Master = 1, Music = 0.5 } -- sliders (Settings > Sound), 0..1, with their defaults
local profiles: { [Player]: Profile } = {}
local loaded: { [Player]: boolean } = {}
local xpRemainder: { [Player]: number } = {}

local store: DataStore? = nil
do
	local ok, res = pcall(function() return DataStoreService:GetDataStore(E.DataStore) end)
	if ok then store = res else warn("[ApacheEconomy] DataStore unavailable, progress is session-only:", res) end
end

local function defaultProfile(): Profile
	local owned = {}
	for _, it in ipairs(Config.Shop.Items) do if it.Price == 0 and Config.Equippable(it) and not it.CrateOnly then owned[it.Id] = true end end
	return { Coins = E.StartCoins, XP = 0, Level = 1, Owned = owned, Skin = Config.Shop.Defaults.Skins, Trail = Config.Shop.Defaults.Trails, Settings = {},
		Stats = {}, Missions = {}, Receipts = {} }
end

local function publish(player: Player)
	local p = profiles[player]
	if not p then return end
	player:SetAttribute("Coins", p.Coins)
	player:SetAttribute("XP", p.XP)
	player:SetAttribute("Level", p.Level)
	player:SetAttribute("XPNext", Config.XPToNext(p.Level))
	player:SetAttribute("Skin", p.Skin)
	player:SetAttribute("Trail", p.Trail)
	player:SetAttribute("Owned", HttpService:JSONEncode(p.Owned))
	for k in pairs(SETTING_KEYS) do player:SetAttribute("Setting" .. k, p.Settings[k] ~= false) end
	for k, d in pairs(VOLUME_KEYS) do
		local v = (p.Settings :: any)["Volume" .. k]
		player:SetAttribute("Volume" .. k, type(v) == "number" and v or d)
	end
	player:SetAttribute("Keybinds", HttpService:JSONEncode((p.Settings :: any).Keys or {}))
	player:SetAttribute("Stats", HttpService:JSONEncode(p.Stats))
	player:SetAttribute("Missions", HttpService:JSONEncode(p.Missions))
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		(ls :: any).Coins.Value = p.Coins;
		(ls :: any).Level.Value = p.Level
	end
end

------------------------------------------------------------------ skins
local PART_SLOT = { FrameMesh = "Frame", FrameDetailMesh = "Detail", HammerMesh = "Detail", TriggerMesh = "Detail",
	CylinderMesh = "Cylinder", KnucklesMesh = "Knuckles", BladeMesh = "Blade" }
local BASE_MAT = { Frame = Enum.Material.Metal, Detail = Enum.Material.Metal, Cylinder = Enum.Material.SmoothPlastic,
	Knuckles = Enum.Material.Metal, Blade = Enum.Material.Foil }

function Economy.skinTool(tool: Instance, skinId: string?)
	local skin = Config.ShopItem(skinId) or Config.ShopItem(Config.Shop.Defaults.Skins)
	if not skin or not skin.Colors then return end
	-- PBR weapon: every mesh carries a Slot attribute; the skin tints its SurfaceAppearance (Config.SkinPart)
	for _, part in ipairs(tool:GetChildren()) do
		Config.SkinPart(part, skin)
	end
	tool:SetAttribute("Skin", skin.Id)
end

function Economy.applySkin(player: Player)
	local p = profiles[player]
	local skin = p and p.Skin or Config.Shop.Defaults.Skins
	for _, container in ipairs({ player.Character, player:FindFirstChild("Backpack") }) do
		local t = container and container:FindFirstChild(Config.ToolName)
		if t then Economy.skinTool(t, skin) end
	end
end

------------------------------------------------------------------ rewards
local function addXP(player: Player, amount: number)
	local p = profiles[player]
	if not p or amount <= 0 then return end
	p.XP += amount
	while p.XP >= Config.XPToNext(p.Level) do
		p.XP -= Config.XPToNext(p.Level)
		p.Level += 1
		p.Coins += E.LevelUpCoins
		Fx:FireClient(player, { kind = "LevelUp", level = p.Level, coins = E.LevelUpCoins })
	end
end

function Economy.reward(player: Player, coins: number, xp: number, reason: string?)
	local p = profiles[player]
	if not p then return end
	p.Coins += coins
	p.Stats.CoinsEarned = (p.Stats.CoinsEarned or 0) + coins
	addXP(player, xp)
	publish(player)
	Fx:FireClient(player, { kind = "Reward", coins = coins, xp = xp, reason = reason })
end

-- called by ApacheServer for every hit; handles damage XP and kill bounties
function Economy.onDamage(attacker: Player, victim: Humanoid, amount: number, killed: boolean, headshot: boolean)
	if not profiles[attacker] then return end
	local acc = (xpRemainder[attacker] or 0) + amount * E.XPPerDamage
	local whole = math.floor(acc)
	xpRemainder[attacker] = acc - whole
	if killed then
		local isPlayer = Players:GetPlayerFromCharacter(victim.Parent) ~= nil
		local bounty = isPlayer and E.KillPlayer or E.KillNPC
		local reason = isPlayer and "Elimination" or "Dummy down"
		-- gang members carry their own bounty (bosses pay more)
		local m = victim.Parent
		if not isPlayer and m and m:GetAttribute("BountyCoins") then
			bounty = { Coins = m:GetAttribute("BountyCoins"), XP = m:GetAttribute("BountyXP") or bounty.XP }
			reason = m:GetAttribute("Boss") and "Boss slain" or "Apache down"
		end
		Economy.reward(attacker, bounty.Coins + (headshot and E.HeadshotKillBonus or 0), bounty.XP + whole, reason)
	elseif whole > 0 then
		addXP(attacker, whole)
		publish(attacker)
	end
end

------------------------------------------------------------------ stats + missions
local streaks: { [Player]: number } = {} -- kills since the last death (session only)
local publishQueued: { [Player]: boolean } = {}
local function queuePublish(player: Player)
	-- many events can land in one frame (a finisher kill is Damage + Finisher + Kill): publish once
	if publishQueued[player] then return end
	publishQueued[player] = true
	task.defer(function() publishQueued[player] = nil; publish(player) end)
end
local function drawMission(p: Profile): string?
	local active = {}
	for _, m in ipairs(p.Missions) do active[m.id] = true end
	local choices = {}
	for _, t in ipairs(Config.Missions.Pool) do if not active[t.Id] then table.insert(choices, t.Id) end end
	return #choices > 0 and choices[math.random(1, #choices)] or nil
end
local function fillMissions(p: Profile)
	-- drop missions that no longer exist in the pool, then top up to the slot count
	for i = #p.Missions, 1, -1 do if not Config.MissionById(p.Missions[i].id) then table.remove(p.Missions, i) end end
	while #p.Missions < Config.Missions.Slots do
		local id = drawMission(p)
		if not id then break end
		table.insert(p.Missions, { id = id, n = 0 })
	end
end
local function matches(t, ctx): boolean
	if t.Kind and ctx.kind ~= t.Kind then return false end
	if t.Mode and ctx.mode ~= t.Mode then return false end
	if t.Slide and not ctx.slide then return false end
	if t.MinDist and (ctx.dist or 0) < t.MinDist then return false end
	if t.Hotspot and ctx.hotspot ~= t.Hotspot then return false end
	if t.Headshot and not ctx.headshot then return false end
	return true
end
local STAT_FOR = { Dodge = "Dodges", Parry = "Parries", Block = "Blocks", Backstab = "Backstabs", Finisher = "Finishers",
	Momentum = "Momentum", ShotFired = "ShotsFired", ShotHit = "ShotsHit", Damage = "DamageDealt", DamageTaken = "DamageTaken" }

-- the one entry point: ApacheServer reports what happened, this keeps stats and moves missions along.
-- ev: Kill | Death | Dodge | Parry | Block | Backstab | Finisher | Momentum | ShotFired | ShotHit | Damage | DamageTaken
function Economy.track(player: Player?, ev: string, amount: number?, ctx: { [string]: any }?)
	local p = player and profiles[player]
	if not (player and p) then return end
	local pl = player :: Player
	local n = amount or 1
	local c = ctx or {}
	local S = p.Stats
	local function add(k: string, v: number) S[k] = (S[k] or 0) + v end
	if ev == "Kill" then
		add("Kills", 1)
		if c.kind then add("Kills_" .. c.kind, 1) end
		if c.mode then add(c.mode .. "Kills", 1) end
		if c.slide then add("SlideKills", 1) end
		if c.boss then add("BossKills", 1) end
		if c.headshot then add("Headshots", 1) end
		if c.dist then S.LongestKill = math.max(S.LongestKill or 0, math.floor(c.dist)) end
		streaks[pl] = (streaks[pl] or 0) + 1
		S.BestStreak = math.max(S.BestStreak or 0, streaks[pl])
	elseif ev == "Death" then
		add("Deaths", 1)
		streaks[pl] = 0
	elseif STAT_FOR[ev] then
		add(STAT_FOR[ev], math.floor(n + 0.5))
	end
	-- missions
	for i, m in ipairs(p.Missions) do
		local t = Config.MissionById(m.id)
		if t then
			if t.Streak then
				if ev == "Death" then m.n = 0 elseif ev == "Kill" then m.n = math.min(t.Goal, streaks[pl] or 0) end
			elseif t.Ev == ev and matches(t, c) then
				m.n = math.min(t.Goal, m.n + n)
			end
			if m.n >= t.Goal then
				add("MissionsDone", 1)
				local nextId = drawMission(p)
				p.Missions[i] = nextId and { id = nextId, n = 0 } or m
				if not nextId then m.n = 0 end
				Fx:FireClient(pl, { kind = "Mission", text = t.Text, coins = t.Coins, xp = t.XP, nextId = nextId })
				Economy.reward(pl, t.Coins, t.XP, "Mission complete")
			end
		end
	end
	queuePublish(pl)
end

------------------------------------------------------------------ shop
ShopRemote.OnServerInvoke = function(player: Player, action: any, id: any, value: any)
	local p = profiles[player]
	if not p then return false, "Loading..." end
	if typeof(action) ~= "string" or typeof(id) ~= "string" then return false, "Bad request" end
	if action == "Setting" then
		if not SETTING_KEYS[id] or typeof(value) ~= "boolean" then return false, "Unknown setting" end
		p.Settings[id] = value
		publish(player)
		return true, "Saved"
	end
	if action == "Volume" then
		if VOLUME_KEYS[id] == nil or typeof(value) ~= "number" or value ~= value then return false, "Bad volume" end
		;(p.Settings :: any)["Volume" .. id] = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
		publish(player)
		return true, "Saved"
	end
	if action == "Keybinds" then
		-- the client's own rebinds (Settings > Controls): JSON { [action] = KeyCode name }, only keys that differ from default
		local Keybinds = require(ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Keybinds"))
		if typeof(value) ~= "string" or #value > 2000 then return false, "Bad keys" end
		local okJ, raw = pcall(function() return HttpService:JSONDecode(value) end)
		local clean, err = Keybinds.sanitize(okJ and raw or nil)
		if not clean then publish(player) return false, err end -- publish puts the saved keys back on the client
		;(p.Settings :: any).Keys = clean
		publish(player)
		return true, "Saved"
	end
	local item = Config.ShopItem(id)
	if not item then return false, "Unknown item" end
	if action == "Open" then
		-- crate: pay coins, roll one item by the listed odds; a duplicate pays some coins back
		if item.Category ~= "Crates" then return false, "Not a crate" end
		if player:GetAttribute("CratesRestricted") ~= false then return false, "Crates aren't available for your account" end
		if p.Coins < item.Price then return false, "Not enough coins" end
		local total = 0
		for _, e in ipairs(item.Pool) do total += e[2] end
		local roll = Random.new():NextNumber() * total
		local won = item.Pool[#item.Pool][1]
		for _, e in ipairs(item.Pool) do
			roll -= e[2]
			if roll <= 0 then won = e[1] break end
		end
		p.Coins -= item.Price
		local dup = p.Owned[won] == true
		if dup then p.Coins += item.Refund or 0 else p.Owned[won] = true end
		p.Stats.CratesOpened = (p.Stats.CratesOpened or 0) + 1
		publish(player)
		return true, { item = won, dup = dup, refund = dup and (item.Refund or 0) or 0 }
	end
	if not Config.Equippable(item) then return false, "Bad action" end
	if action == "Buy" then
		if p.Owned[id] then return false, "Already owned" end
		if item.CrateOnly then return false, "Only found in crates" end
		if p.Level < item.Level then return false, ("Reach level %d"):format(item.Level) end
		if p.Coins < item.Price then return false, "Not enough coins" end
		p.Coins -= item.Price
		p.Owned[id] = true
		action = "Equip" -- buying equips straight away
	end
	if action == "Equip" then
		if not p.Owned[id] then return false, "Not owned" end
		if item.Category == "Skins" then p.Skin = id else p.Trail = id end
		publish(player)
		Economy.applySkin(player)
		return true, "Equipped"
	end
	return false, "Bad action"
end

------------------------------------------------------------------ persistence
local function load(player: Player)
	local data: any = nil
	if store then
		for attempt = 1, 3 do
			local ok, res = pcall(function() return (store :: DataStore):GetAsync("u_" .. player.UserId) end)
			if ok then data = res; break end
			warn("[ApacheEconomy] load failed (attempt " .. attempt .. "):", res)
			if tostring(res):find("Studio access") then
				warn("[ApacheEconomy] Enable Game Settings > Security > 'Enable Studio Access to API Services' to save in Studio. Running session-only.")
				store = nil -- don't retry or try to save this session
				break
			end
			task.wait(1)
		end
	end
	local p = defaultProfile()
	if type(data) == "table" then
		p.Coins = tonumber(data.Coins) or p.Coins
		p.XP = tonumber(data.XP) or 0
		p.Level = math.max(1, tonumber(data.Level) or 1)
		if type(data.Owned) == "table" then for k, v in pairs(data.Owned) do if v and Config.ShopItem(k) then p.Owned[k] = true end end end
		if data.Skin and p.Owned[data.Skin] then p.Skin = data.Skin end
		if data.Trail and p.Owned[data.Trail] then p.Trail = data.Trail end
		if type(data.Stats) == "table" then
			for k, v in pairs(data.Stats) do if type(k) == "string" and type(v) == "number" then p.Stats[k] = v end end
		end
		if type(data.Missions) == "table" then
			for _, m in ipairs(data.Missions) do
				if type(m) == "table" and type(m.id) == "string" and Config.MissionById(m.id) then table.insert(p.Missions, { id = m.id, n = tonumber(m.n) or 0 }) end
			end
		end
		if type(data.Settings) == "table" then
			for k in pairs(SETTING_KEYS) do if type(data.Settings[k]) == "boolean" then p.Settings[k] = data.Settings[k] end end
			for k in pairs(VOLUME_KEYS) do
				local v = data.Settings["Volume" .. k]
				if type(v) == "number" and v == v then (p.Settings :: any)["Volume" .. k] = math.clamp(v, 0, 1) end
			end
			if type(data.Settings.Keys) == "table" then
				local Keybinds = require(ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Keybinds"))
				;(p.Settings :: any).Keys = Keybinds.sanitize(data.Settings.Keys) or {}
			end
		end
	end
	if type(data) == "table" and type(data.Receipts) == "table" then
		for _, r in ipairs(data.Receipts) do if type(r) == "string" then table.insert(p.Receipts, r) end end
	end
	fillMissions(p)
	profiles[player] = p
	loaded[player] = true
	publish(player)
	Economy.applySkin(player)
end

local function save(player: Player): boolean
	local p = profiles[player]
	if not (store and p and loaded[player]) then return store == nil end -- session-only counts as saved
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync("u_" .. player.UserId, { Coins = p.Coins, XP = p.XP, Level = p.Level, Owned = p.Owned, Skin = p.Skin, Trail = p.Trail, Settings = p.Settings,
			Stats = p.Stats, Missions = p.Missions, Receipts = p.Receipts }, { player.UserId })
	end)
	if not ok then warn("[ApacheEconomy] save failed:", err) end
	return ok
end

-- paid random items: crates are only offered where the player's policy allows them (checked per player, default closed)
local function checkPolicy(player: Player)
	for _ = 1, 3 do
		local ok, info = pcall(function() return PolicyService:GetPolicyInfoForPlayerAsync(player) end)
		if ok and type(info) == "table" then
			player:SetAttribute("CratesRestricted", info.ArePaidRandomItemsRestricted == true)
			return
		end
		task.wait(2)
	end
	player:SetAttribute("CratesRestricted", true)
end

-- Robux coin packs (developer products, Config.Shop Coins items). Each purchase id is granted once and saved before
-- Roblox is told it went through; if the save fails Roblox retries the receipt later.
MarketplaceService.ProcessReceipt = function(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local p = player and profiles[player]
	if not (player and p and loaded[player]) then return Enum.ProductPurchaseDecision.NotProcessedYet end
	if table.find(p.Receipts, receipt.PurchaseId) then return Enum.ProductPurchaseDecision.PurchaseGranted end
	local pack = Config.CoinPackByProduct(receipt.ProductId)
	if not pack then
		warn("[ApacheEconomy] receipt for an unknown product:", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	p.Coins += pack.Coins
	table.insert(p.Receipts, receipt.PurchaseId)
	while #p.Receipts > 100 do table.remove(p.Receipts, 1) end
	if not save(player) then
		p.Coins -= pack.Coins
		table.remove(p.Receipts, table.find(p.Receipts, receipt.PurchaseId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	publish(player)
	Fx:FireClient(player, { kind = "CoinPack", coins = pack.Coins })
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function onPlayer(player: Player)
	local ls = Instance.new("Folder"); ls.Name = "leaderstats"
	local lv = Instance.new("IntValue"); lv.Name = "Level"; lv.Value = 1; lv.Parent = ls
	local co = Instance.new("IntValue"); co.Name = "Coins"; co.Value = 0; co.Parent = ls
	ls.Parent = player
	task.spawn(checkPolicy, player)
	load(player)
	player.CharacterAdded:Connect(function(char)
		-- the tool is recreated from StarterPack on each spawn
		local bp = player:WaitForChild("Backpack")
		local t = bp:WaitForChild(Config.ToolName, 5)
		if t then Economy.skinTool(t, profiles[player] and profiles[player].Skin) end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, pl in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, pl) end
Players.PlayerRemoving:Connect(function(player)
	save(player)
	profiles[player] = nil; loaded[player] = nil; xpRemainder[player] = nil; streaks[player] = nil
end)
game:BindToClose(function()
	for _, pl in ipairs(Players:GetPlayers()) do task.spawn(save, pl) end
	task.wait(2)
end)
task.spawn(function()
	while true do
		task.wait(120)
		for _, pl in ipairs(Players:GetPlayers()) do task.spawn(save, pl) end
	end
end)

function Economy.getProfile(player: Player) return profiles[player] end

return Economy
