--!strict
-- Apache Revolver: shared tuning + design tokens.
-- Colors match the Figma HUD ("Apache Revolver – Mode HUD") and drive the player outline.
local Config = {}

Config.ToolName = "ApacheRevolver"

Config.Order = { "Gun", "Knife", "Knuckles" }

Config.Modes = {
	Gun = {
		Label = "GUN",
		Line = "Long range · locks up close",
		Key = Enum.KeyCode.X,
		KeyText = "X",
		Color = Color3.fromHex("#FF4F6D"),
		Color2 = Color3.fromHex("#FF9F43"), -- UI gradient end
		Icon = "rbxassetid://124779627573520", -- Icon_Gun.png
		Damage = 24,
		HeadshotMultiplier = 1.6,
		Range = 120,
		Cooldown = 0.32,
		SpreadDegrees = 2.3, -- was 2, first 1.2: standing still, a body-aimed shot stays on target to about 50 studs
		-- damage by distance: full up to Start (studs), then falls evenly to Min (share of the damage) at End. nil = no drop-off
		Falloff = { Start = 40, End = 120, Min = 0.5 },
		ClipSize = 6,
		ReloadTime = 2.0, -- 25% slower than the original 1.6 (the client stretches the animation to fit)
	},
	Knife = {
		Label = "KNIFE",
		Key = Enum.KeyCode.C,
		KeyText = "C",
		Color = Color3.fromHex("#2FE6FF"),
		Color2 = Color3.fromHex("#6C5CFF"),
		Icon = "rbxassetid://82646157425071", -- Icon_Knife.png
		Line = "Fast · bleeds · deadly from behind", -- under the name in the arms list
		Damage = 16, -- was 20: the blade is weak from the front
		BackstabMultiplier = 2,
		Range = 8, -- was 6.5: outreaches the knuckles
		ArcDegrees = 110,
		Cooldown = 0.42,
		Lunge = 18, -- forward velocity burst on each slash
		-- "hit and leave" (2026-12-13). Set any of these to nil to switch that part off.
		Bleed = { Damage = 12, Time = 3, Tick = 0.5 }, -- a backstab keeps hurting; doesn't stack, a new one restarts it
		RiposteTime = 1.5, -- s after a weave that slipped a hit: the next slash counts as a backstab and goes through a block
		KillRush = { Speed = 6, Time = 3 }, -- extra speed after a blade kill
	},
	Knuckles = {
		Label = "KNUCKLES",
		Key = Enum.KeyCode.V,
		KeyText = "V",
		Color = Color3.fromHex("#FFC21A"),
		Color2 = Color3.fromHex("#FF6B00"),
		Icon = "rbxassetid://113206407880464", -- Icon_Knuckles.png
		Line = "Tough · blocks · throws into walls",
		Damage = 13,
		FinisherDamage = 26, -- every 3rd punch in a combo
		Range = 5.5, -- was 6.5: shorter than the blade, but punches 1 and 2 no longer push the rival out of reach
		ArcDegrees = 96,
		Lunge = 11, -- forward step on each punch (smaller than the knife's)
		Cooldown = 0.3,
		ComboWindow = 0.9,
		-- "stay and break" (2026-12-13). Set WallSlam / Toughness / KillHeal to nil to switch that part off.
		Knockback = 0, -- was 22. 0 = the punch pins them for a moment instead of shoving them away
		HoldTime = 0.35, -- s they're slowed by a normal punch (they can still hit, weave, block or dash)
		BlockPush = 8, -- shove on a punch that was blocked
		FinisherKnockback = 55, -- was 30: only the 3rd punch throws
		FinisherRecovery = 0.6, -- s before the next punch after a 3rd one, so a slam isn't a free kill
		StunTime = 0.45,
		WallSlam = { Reach = 9, Stun = 1 }, -- 3rd punch into a wall this close (studs): stunned this long (s)
		Toughness = 0.8, -- damage taken while the knuckles are in hand
		KillHeal = 2, -- health siphoned by a knuckle kill, times Config.Lifesteal
	},
}

Config.SwapCooldown = 0.22

-- Stamina (server-authoritative, stored as character attributes Stamina / MaxStamina).
-- Melee costs more than shooting; knife slashes (with their lunge) cost the most.
Config.Stamina = {
	Max = 100,
	Regen = 24, -- per second
	RegenDelay = 0.75, -- seconds after the last spend before regen starts
	ExhaustedRecover = 30, -- after hitting 0 you can't sprint again until back to this
	WalkSpeed = 16,
	SprintSpeed = 25,
	SprintDrain = 12.8, -- per second while sprinting and moving (was 16)
	ExhaustedSpeedMul = 0.8,
	JumpCost = 6.12,
	-- action costs: 90% of their first values, then 85% of that (2026-12-11). Sprint drain is not an action.
	Costs = {
		Gun = 3.06,
		Knife = 10.71,
		Knuckles = 7.65,
		KnucklesFinisher = 13.77, -- every 3rd punch
		Swap = 1.53,
	},
}

-- Vitals HUD colours (v3 "neon glass": every bar is a two-stop gradient)
Config.Vitals = {
	Health = Color3.fromHex("#3CFF8F"),
	Health2 = Color3.fromHex("#00E5D1"),
	HealthLow = Color3.fromHex("#FF3D5A"),
	Stamina = Color3.fromHex("#B26BFF"),
	Stamina2 = Color3.fromHex("#FF5CD6"),
	StaminaEmpty = Color3.fromHex("#FF3D5A"),
}

-- UI v3 tokens
Config.UI = {
	Glass = Color3.fromHex("#0A0C18"),
	Ink = Color3.fromHex("#F4F6FF"),
	Coin = Color3.fromHex("#FFD23F"),
	Coin2 = Color3.fromHex("#FF9F1C"),
	XP = Color3.fromHex("#4DA8FF"),
	XP2 = Color3.fromHex("#7DF9FF"),
	Font = "rbxasset://fonts/families/Montserrat.json",
	ShopKey = Enum.KeyCode.B,
}

------------------------------------------------------------------ economy
Config.Economy = {
	StartCoins = 100,
	KillPlayer = { Coins = 30, XP = 60 },
	KillNPC = { Coins = 10, XP = 25 },
	HeadshotKillBonus = 5, -- extra coins
	XPPerDamage = 0.5,
	LevelUpCoins = 50,
	DataStore = "ApacheProfile_v1",
}
function Config.XPToNext(level: number): number
	return 100 + (level - 1) * 60
end

Config.Rarity = {
	Common = Color3.fromHex("#A9B4C2"),
	Rare = Color3.fromHex("#3FA9FF"),
	Epic = Color3.fromHex("#B26BFF"),
	Legendary = Color3.fromHex("#FFB020"),
}

-- Shop catalogue. Skins recolour the weapon parts; trails recolour the knife trail (nil = mode colour).
local function c(h: string) return Color3.fromHex(h) end
Config.Shop = {
	Categories = { "Skins", "Trails", "Crates", "Coins" },
	Items = {
		{ Id = "classic", Category = "Skins", Name = "Classic Brass", Price = 0, Level = 1, Rarity = "Common",
			Colors = { Frame = c("#D6A24A"), Knuckles = c("#D6A24A"), Cylinder = c("#1E222C"), Detail = c("#9699A0"), Blade = c("#CCCFD4") } },
		{ Id = "gunmetal", Category = "Skins", Name = "Gunmetal", Price = 150, Level = 1, Rarity = "Common",
			Colors = { Frame = c("#484C56"), Knuckles = c("#3C3F48"), Cylinder = c("#181A1E"), Detail = c("#8C9098"), Blade = c("#BEC2C8") } },
		{ Id = "royal", Category = "Skins", Name = "Royal Gold", Price = 400, Level = 3, Rarity = "Rare",
			Colors = { Frame = c("#FFD34D"), Knuckles = c("#FFC21A"), Cylinder = c("#1A1A1A"), Detail = c("#FFFFFF"), Blade = c("#FFF3C4") },
			Materials = { Frame = Enum.Material.Foil, Knuckles = Enum.Material.Foil } },
		{ Id = "frost", Category = "Skins", Name = "Frostbite", Price = 600, Level = 4, Rarity = "Rare",
			Colors = { Frame = c("#CFE9FF"), Knuckles = c("#9BD7FF"), Cylinder = c("#2B4A6B"), Detail = c("#FFFFFF"), Blade = c("#E6F7FF") },
			Materials = { Frame = Enum.Material.Ice, Knuckles = Enum.Material.Glass } },
		{ Id = "cyber", Category = "Skins", Name = "Neon Cyber", Price = 900, Level = 6, Rarity = "Epic",
			Colors = { Frame = c("#15161F"), Knuckles = c("#2FE6FF"), Cylinder = c("#0C0D14"), Detail = c("#FF4FD8"), Blade = c("#7DF9FF") },
			Materials = { Knuckles = Enum.Material.Neon, Detail = Enum.Material.Neon } },
		{ Id = "inferno", Category = "Skins", Name = "Inferno", Price = 1500, Level = 10, Rarity = "Legendary",
			Colors = { Frame = c("#2A0E0A"), Knuckles = c("#FF6B00"), Cylinder = c("#140606"), Detail = c("#FFC21A"), Blade = c("#FF3D2E") },
			Materials = { Knuckles = Enum.Material.Neon, Blade = Enum.Material.Neon } },
		{ Id = "trail_ion", Category = "Trails", Name = "Ion", Price = 0, Level = 1, Rarity = "Common", Trail = nil },
		{ Id = "trail_ember", Category = "Trails", Name = "Ember", Price = 120, Level = 1, Rarity = "Common", Trail = { "#FFB020", "#FF3D2E" } },
		{ Id = "trail_toxic", Category = "Trails", Name = "Toxic", Price = 250, Level = 2, Rarity = "Rare", Trail = { "#B6FF3B", "#00E58F" } },
		{ Id = "trail_void", Category = "Trails", Name = "Void", Price = 500, Level = 5, Rarity = "Epic", Trail = { "#B26BFF", "#3A1CFF" } },
		{ Id = "trail_prism", Category = "Trails", Name = "Prism", Price = 1000, Level = 8, Rarity = "Legendary",
			Trail = { "#FF4F6D", "#FFC21A", "#3CFF8F", "#2FE6FF", "#B26BFF" } },
		-- crate-only drops (CrateOnly: can't be bought, only won)
		{ Id = "obsidian", Category = "Skins", Name = "Obsidian", Price = 0, Level = 1, Rarity = "Epic", CrateOnly = true,
			Colors = { Frame = c("#141418"), Knuckles = c("#2A2A33"), Cylinder = c("#0A0A0C"), Detail = c("#8B6BFF"), Blade = c("#3B3B46") },
			Materials = { Detail = Enum.Material.Neon } },
		{ Id = "bloodmoon", Category = "Skins", Name = "Blood Moon", Price = 0, Level = 1, Rarity = "Legendary", CrateOnly = true,
			Colors = { Frame = c("#3A0A0E"), Knuckles = c("#B3121F"), Cylinder = c("#12070A"), Detail = c("#FF2E3F"), Blade = c("#FF5A5A") },
			Materials = { Knuckles = Enum.Material.Neon, Blade = Enum.Material.Neon } },
		{ Id = "trail_aurora", Category = "Trails", Name = "Aurora", Price = 0, Level = 1, Rarity = "Epic", CrateOnly = true,
			Trail = { "#4DFFC3", "#3CA0FF", "#B26BFF" } },
		{ Id = "trail_phantom", Category = "Trails", Name = "Phantom", Price = 0, Level = 1, Rarity = "Legendary", CrateOnly = true,
			Trail = { "#FFFFFF", "#9AA4B8", "#1A1C22" } },
		-- crates: paid with coins, roll one item from Pool (weights are the shown % odds and add up to 100).
		-- A duplicate pays back part of the price by its rarity (Config.CrateRefund). Coins can be bought with Robux, so crates follow the paid-random-item rules:
		-- odds are shown before opening and players whose policy restricts paid random items can't open them.
		{ Id = "crate_gunsmith", Category = "Crates", Name = "Gunsmith's Crate", Price = 300, Level = 1, Rarity = "Rare",
			Pool = { { "gunmetal", 32 }, { "royal", 22 }, { "frost", 18 }, { "obsidian", 14 }, { "cyber", 8 }, { "inferno", 4 }, { "bloodmoon", 2 } } },
		{ Id = "crate_smoke", Category = "Crates", Name = "Smoke Crate", Price = 200, Level = 1, Rarity = "Rare",
			Pool = { { "trail_ember", 34 }, { "trail_toxic", 26 }, { "trail_aurora", 16 }, { "trail_void", 14 }, { "trail_prism", 7 }, { "trail_phantom", 3 } } },
		-- coin packs for Robux: ProductId = the developer product's id (0 = not created yet). Products belong to one universe:
		-- these are the RELEASE universe's (10784513232); Untitled Experience has its own 37428666xx ids.
		{ Id = "coins_pouch", Category = "Coins", Name = "Pouch of Coin", Price = 0, Level = 1, Rarity = "Common", Coins = 500, Robux = 49, ProductId = 3742917104 },
		{ Id = "coins_purse", Category = "Coins", Name = "Heavy Purse", Price = 0, Level = 1, Rarity = "Rare", Coins = 1200, Robux = 99, ProductId = 3742917142 },
		{ Id = "coins_strongbox", Category = "Coins", Name = "Strongbox", Price = 0, Level = 1, Rarity = "Epic", Coins = 3000, Robux = 229, ProductId = 3742917146 },
		{ Id = "coins_vault", Category = "Coins", Name = "Bank Vault", Price = 0, Level = 1, Rarity = "Legendary", Coins = 7000, Robux = 449, ProductId = 3742917150 },
	},
	Defaults = { Skins = "classic", Trails = "trail_ion" },
}
-- a duplicate from a crate pays back this share of the crate's price, by the rarity of what came out (rounded to 10)
Config.DuplicateRefund = { Common = 0.4, Rare = 0.7, Epic = 1, Legendary = 1.5 }
function Config.CrateRefund(crate: any, wonId: string): number
	local won = Config.ShopItem(wonId)
	local share = (won and Config.DuplicateRefund[won.Rarity]) or Config.DuplicateRefund.Common
	return math.floor(crate.Price * share / 10 + 0.5) * 10
end
-- the least a duplicate from this crate can pay back
function Config.CrateMinRefund(crate: any): number
	local least = math.huge
	for _, e in ipairs(crate.Pool or {}) do least = math.min(least, Config.CrateRefund(crate, e[1])) end
	return least == math.huge and 0 or least
end
function Config.ShopItem(id: string?)
	for _, it in ipairs(Config.Shop.Items) do
		if it.Id == id then return it end
	end
	return nil
end
-- an item you can own and equip (not a crate or coin pack)
function Config.Equippable(it: any): boolean
	return it ~= nil and (it.Category == "Skins" or it.Category == "Trails")
end
function Config.CoinPackByProduct(productId: number)
	for _, it in ipairs(Config.Shop.Items) do
		if it.Category == "Coins" and it.ProductId == productId and productId ~= 0 then return it end
	end
	return nil
end
function Config.TrailSequence(id: string?, fallback: Color3): ColorSequence
	local it = Config.ShopItem(id)
	local list = it and it.Trail
	if not list then return ColorSequence.new(fallback) end
	local kps = {}
	for i, h in ipairs(list) do
		table.insert(kps, ColorSequenceKeypoint.new((i - 1) / math.max(#list - 1, 1), Color3.fromHex(h)))
	end
	if #kps == 1 then return ColorSequence.new(kps[1].Value) end
	return ColorSequence.new(kps)
end

-- stamina cost of the next attack in a mode (combo = the swing number it will be)
function Config.AttackCost(mode: string?, combo: number?): number
	local c = Config.Stamina.Costs
	if mode == "Knuckles" and combo and combo % 3 == 0 then return c.KnucklesFinisher end
	return (mode and (c :: any)[mode]) or 0
end
Config.GunCameraOffset = Vector3.new(1.8, 0.4, 0) -- over-the-shoulder while aiming
Config.HighlightFillTransparency = 0.94
Config.HighlightOutlineTransparency = 0

-- Sound ids (filled from Creator Store search; empty = silent)
-- Creator Store audio (all verified to load). Pro Sound Effects foley where possible, no stock Roblox sounds.
Config.Sounds = {
	Shot = "rbxassetid://120771468205926", -- "Revolver Gunshot"
	EmptyClick = "rbxassetid://117629133235583", -- "Dry Fire"
	Reload = "rbxassetid://139717586861911", -- "revolver-reload"
	Recock = "rbxassetid://101762788296811", -- "gun_pistol_cock_06" (quiet, after each shot)
	GunCock = "rbxassetid://101762788296811", -- switch to gun
	KnifeOpen = "rbxassetid://9116320625", -- "Locking Wrench 1 (SFX)" mechanical snap: blade locks open
	KnuckleGrip = "rbxassetid://9116321025", -- "Locking Wrench 5 (SFX)" lower snap: fingers into the rings
	ModeClick = "rbxassetid://9116321026", -- "Locking Wrench 7 (SFX)"
	Draw = "rbxassetid://9113578180", -- "Box Slide Cardboard Rub 3 (SFX)" quick grab out of the holster
	Holster = "rbxassetid://9119196598", -- "Slide By ... Soft Hissing Scrape (SFX)"
	Slash = "rbxassetid://86260983935758", -- fast blade swing
	SlashAlt = "rbxassetid://77455801864283", -- metallic blade sing (combo 2)
	Punch = "rbxassetid://137832890763917", -- "Swoosh Punch"
	PunchHit = "rbxassetid://133222621872339", -- knuckle impact
	Finisher = "rbxassetid://80082905136506", -- heavy takedown hit (crits / finisher)
	Hit = "rbxassetid://138382448405483", -- bullet / blade impact
	Dash = "rbxassetid://101252896391536", -- wind gust
	Vault = "rbxassetid://134677020800886", -- short swoosh
	Unfold = "rbxassetid://9116320625",
}

-- Close quarters: inside a hotspot building, or within Range of any opponent, everyone involved gets a haste boost and
-- the revolver is locked (blades and knuckles only; a drawn gun is swapped for the knife).
Config.CloseQuarters = { Range = 14, Haste = 5 }

-- every kill siphons a little health back
Config.Lifesteal = { OnKill = 18, BossKill = 45 }

-- missions: three active at a time; finishing one pays out and draws a new one. Ev = the tracked event; optional
-- filters: Kind (enemy type), Mode (weapon), MinDist (studs), Map (Apache.Maps Id: only counts while that map is up).
-- Streak = progress is the current kill streak (resets on death).
Config.Missions = {
	Slots = 3,
	-- duel missions. Kind "Player" = a kill on another player
	Pool = {
		{ Id = "duel_win5", Text = "Defeat 5 rivals", Ev = "Kill", Kind = "Player", Goal = 5, Coins = 90, XP = 140 },
		{ Id = "duel_win12", Text = "Defeat 12 rivals", Ev = "Kill", Kind = "Player", Goal = 12, Coins = 180, XP = 280 },
		{ Id = "duel_gun5", Text = "Get 5 revolver kills", Ev = "Kill", Kind = "Player", Mode = "Gun", Goal = 5, Coins = 90, XP = 140 },
		{ Id = "duel_knife3", Text = "Get 3 knife kills", Ev = "Kill", Kind = "Player", Mode = "Knife", Goal = 3, Coins = 100, XP = 150 },
		{ Id = "duel_knuck3", Text = "Get 3 knuckle kills", Ev = "Kill", Kind = "Player", Mode = "Knuckles", Goal = 3, Coins = 100, XP = 150 },
		{ Id = "duel_head3", Text = "Get 3 headshot kills", Ev = "Kill", Kind = "Player", Headshot = true, Goal = 3, Coins = 120, XP = 180 },
		{ Id = "duel_long2", Text = "Get 2 revolver kills from 40+ studs", Ev = "Kill", Kind = "Player", Mode = "Gun", MinDist = 40, Goal = 2, Coins = 120, XP = 180 },
		{ Id = "duel_streak3", Text = "Get 3 kills without dying", Ev = "Kill", Streak = true, Goal = 3, Coins = 130, XP = 200 },
		{ Id = "duel_streak5", Text = "Get 5 kills without dying", Ev = "Kill", Streak = true, Goal = 5, Coins = 200, XP = 300 },
		{ Id = "map_bief5", Text = "Win 5 fights on Le Bief", Ev = "Kill", Kind = "Player", Map = "LiegeDuel", Goal = 5, Coins = 110, XP = 160 },
		{ Id = "map_foundry5", Text = "Win 5 fights in The Foundry", Ev = "Kill", Kind = "Player", Map = "Foundry", Goal = 5, Coins = 110, XP = 160 },
		{ Id = "map_bief_gun3", Text = "Get 3 revolver kills on Le Bief", Ev = "Kill", Kind = "Player", Mode = "Gun", Map = "LiegeDuel", Goal = 3, Coins = 120, XP = 180 },
		{ Id = "map_foundry_melee3", Text = "Get 3 knife or knuckle kills in The Foundry", Ev = "Kill", Kind = "Player", Melee = true, Map = "Foundry", Goal = 3, Coins = 120, XP = 180 },
		{ Id = "duel_parry6", Text = "Parry 6 attacks", Ev = "Parry", Goal = 6, Coins = 100, XP = 150 },
		{ Id = "duel_dodge10", Text = "Weave past 10 hits with the knife", Ev = "Dodge", Goal = 10, Coins = 100, XP = 150 },
		{ Id = "duel_block15", Text = "Block 15 hits with the knuckles", Ev = "Block", Goal = 15, Coins = 90, XP = 130 },
		{ Id = "duel_back3", Text = "Land 3 backstabs", Ev = "Backstab", Goal = 3, Coins = 110, XP = 160 },
		{ Id = "duel_fin5", Text = "Land 5 knuckle finishers", Ev = "Finisher", Goal = 5, Coins = 100, XP = 150 },
		{ Id = "duel_mom8", Text = "Hit 8 strikes straight out of a dash", Ev = "Momentum", Goal = 8, Coins = 90, XP = 130 },
		{ Id = "duel_dmg1000", Text = "Deal 1,000 damage", Ev = "Damage", Goal = 1000, Coins = 90, XP = 140 },
	},
}
function Config.MissionById(id: string?)
	for _, m in ipairs(Config.Missions.Pool) do if m.Id == id then return m end end
	return nil
end

-- lifetime stats shown in the journal, in order. Kind "ratio" / "pct" are computed from two counters.
Config.StatList = {
	{ Key = "Kills", Label = "Kills" }, { Key = "Deaths", Label = "Deaths" }, { Key = "KD", Label = "K / D", Kind = "ratio", A = "Kills", B = "Deaths" },
	{ Key = "BestStreak", Label = "Best streak" }, { Key = "Kills_Player", Label = "Rivals defeated" }, { Key = "Headshots", Label = "Headshot kills" },
	{ Key = "GunKills", Label = "Revolver kills" }, { Key = "KnifeKills", Label = "Knife kills" }, { Key = "KnucklesKills", Label = "Knuckle kills" },
	{ Key = "LongestKill", Label = "Longest kill (studs)" },
	{ Key = "ShotsFired", Label = "Shots fired" }, { Key = "ShotsHit", Label = "Shots hit" }, { Key = "Accuracy", Label = "Accuracy", Kind = "pct", A = "ShotsHit", B = "ShotsFired" },
	{ Key = "Dodges", Label = "Hits weaved" }, { Key = "Parries", Label = "Parries" }, { Key = "Blocks", Label = "Hits blocked" },
	{ Key = "Backstabs", Label = "Backstabs" }, { Key = "Finishers", Label = "Knuckle finishers" }, { Key = "Momentum", Label = "Momentum strikes" },
	{ Key = "DamageDealt", Label = "Damage dealt" }, { Key = "DamageTaken", Label = "Damage taken" },
	{ Key = "MissionsDone", Label = "Missions completed" }, { Key = "CoinsEarned", Label = "Coins earned" },
}

-- extra revolver spread (degrees) while moving in ways nobody could shoot straight through. The largest applies.
Config.MoveSpread = {
	Dash = 11, Vault = 9, Dodge = 9, -- during and just after the move
	Air = 9, -- jumping / falling (off the ground: stairs and slopes don't count)
	Sprint = 3.5,
	Window = { Dash = 0.4, Vault = 0.6 }, -- seconds after the move starts
}

-- 2D arms-list icons (W:/Apache Revolver/icons). Empty = fall back to the 3D viewport render.
Config.ModeIcons = { Gun = "rbxassetid://96877776423512", Knife = "rbxassetid://123536492324114", Knuckles = "rbxassetid://115001459450642" }
-- F: knuckles = hold to block (perfect block in the first ParryWindow parries), knife = weave / dodge with i-frames
Config.Defense = {
	Key = Enum.KeyCode.F,
	BlockMelee = 0.25, BlockGun = 0.6, BlockCost = 5.36, BlockSpeedMul = 0.55, ParryWindow = 0.22, ParryStun = 0.8,
	BlockCooldown = 0.45, -- s after letting go before the guard can go up again (no tap-spamming parries)
	BlockRegenMul = 0.35, -- stamina comes back this much slower while the guard is up
	
	DodgeTime = 0.32, DodgeSpeed = 52, DodgeCooldown = 0.75, DodgeCost = 9.18, DodgeRefund = 8,
}
-- a melee strike thrown straight out of a dash hits harder
Config.Momentum = { Window = 0.4, Mul = 1.3 }

-- Apache gang enemies (spawned at the map's hotspot markers)
Config.Enemies = {
	-- Template = period model in ServerStorage.LiegeNPCs (from the "1800s Liège" cloud session)
	-- the lookout (scarf over the face) fights like a cutthroat
	Lookout = { Title = "Apache Lookout", Template = "ApacheLookout", Mode = "Knife", Health = 80, Speed = 18, DamageMul = 0.5, Cooldown = 1.0, Aggro = 80,
		Skin = "gunmetal", Shirt = Color3.fromRGB(48, 44, 40), Pants = Color3.fromRGB(38, 38, 42), Scarf = Color3.fromRGB(150, 30, 34), Respawn = 30 },
	Cutthroat = { Title = "Apache Cutthroat", Template = "ApacheKnife", Mode = "Knife", Health = 80, Speed = 18, DamageMul = 0.5, Cooldown = 1.0, Aggro = 70,
		Skin = "gunmetal", Shirt = Color3.fromRGB(34, 42, 72), Pants = Color3.fromRGB(38, 38, 42), Scarf = Color3.fromRGB(150, 30, 34), Respawn = 30 }, -- navy marinière
	Bruiser = { Title = "Apache Bruiser", Template = "ApacheBrawler", Mode = "Knuckles", Scale = 1.12, Health = 160, Speed = 14, DamageMul = 0.6, Cooldown = 1.2, Aggro = 60,
		Skin = "classic", Shirt = Color3.fromRGB(164, 146, 116), Pants = Color3.fromRGB(58, 48, 40), Scarf = Color3.fromRGB(120, 24, 28), Respawn = 35 }, -- work shirt under braces
	Chef = { Title = "The Apache Chief", Template = "BossApacheKing", Mode = "Knuckles", Boss = true, Scale = 1.35, Health = 650, Speed = 16, DamageMul = 0.85,
		GunDamage = 11, Spread = 3, Cooldown = 0.9, Aggro = 95, Skin = "royal", Shirt = Color3.fromRGB(34, 30, 30),
		Pants = Color3.fromRGB(26, 24, 24), Scarf = Color3.fromRGB(196, 150, 60), Respawn = 120, Bounty = { Coins = 150, XP = 300 } },
	Pistolier = { Title = "Apache Pistolier", Template = "ApacheGunman", Mode = "Gun", Health = 90, Speed = 15, DamageMul = 0.5, GunDamage = 9, Spread = 4,
		Cooldown = 1.35, Aggro = 90, Skin = "gunmetal", Shirt = Color3.fromRGB(86, 70, 52), Pants = Color3.fromRGB(44, 40, 36),
		Scarf = Color3.fromRGB(170, 40, 40), Respawn = 30 },
	-- defensive kinds (Defense = the reflex ApacheServer gives them):
	--  Block: never swings, keeps the knuckle guard up and shuffles in (hits from the front: 25% melee / 60% gun)
	--  Parry: a brawler that turns ParryChance of your melee hits from the front into parries (you're staggered)
	--  Weave: a knife fighter that slips WeaveChance of melee hits (WeaveChanceGun of shots) with a sidestep
	Guard = { Title = "Apache Guard", Template = "ApacheBrawler", Mode = "Knuckles", Defense = "Block", Scale = 1.08, Health = 150, Speed = 13,
		DamageMul = 0.5, Cooldown = 1.2, Aggro = 70, Skin = "gunmetal", Shirt = Color3.fromRGB(70, 74, 82), Pants = Color3.fromRGB(40, 40, 44),
		Scarf = Color3.fromRGB(150, 30, 34), Respawn = 30 },
	Duelist = { Title = "Apache Duelist", Template = "ApacheBrawler", Mode = "Knuckles", Defense = "Parry", ParryChance = 0.75, ParryCooldown = 0.6,
		Health = 130, Speed = 15, DamageMul = 0.55, Cooldown = 1.1, Aggro = 70, Skin = "classic", Shirt = Color3.fromRGB(120, 96, 70),
		Pants = Color3.fromRGB(50, 42, 36), Scarf = Color3.fromRGB(196, 150, 60), Respawn = 30 },
	Weaver = { Title = "Apache Weaver", Template = "ApacheKnife", Mode = "Knife", Defense = "Weave", WeaveChance = 0.65, WeaveChanceGun = 0.35,
		Health = 85, Speed = 19, DamageMul = 0.5, Cooldown = 1.0, Aggro = 75, Skin = "gunmetal", Shirt = Color3.fromRGB(30, 30, 36),
		Pants = Color3.fromRGB(30, 30, 34), Scarf = Color3.fromRGB(60, 120, 170), Respawn = 30 },
}
-- the mod panel (spawn enemies / dummies in front of you) only exists for these accounts; the server checks it on every action
Config.ModUserIds = { 446191639 }
-- panel order + one-line notes
Config.ModEnemies = {
	{ "Lookout", "Knife, scarf over the face" }, { "Cutthroat", "Knife, lunges" }, { "Bruiser", "Knuckles, knockback, finisher" },
	{ "Pistolier", "Revolver, keeps range, knife up close" }, { "Chef", "Boss: switches all three modes" },
	{ "Guard", "Always holds the block" }, { "Duelist", "Parries your melee hits" }, { "Weaver", "Weaves through hits with the knife" },
}

-- movement system (ApacheMovement): E dash, Space vault over waist-high cover
Config.Movement = {
	DashKey = Enum.KeyCode.E,
	DashSpeed = 64, DashTime = 0.22, DashCooldown = 1.25, DashCost = 10.71,
	VaultUp = 24, VaultForward = 26, VaultCost = 4.59, VaultMaxHeight = 4.6, VaultMinHeight = 1.4,
}

-- seconds until the next attack; last = the combo number of the swing just made (0 = none running)
function Config.AttackCooldown(mode: string?, last: number?): number
	local m = mode and (Config.Modes :: any)[mode]
	if not m then return 0 end
	if m.FinisherRecovery and last and last > 0 and last % 3 == 0 then return m.FinisherRecovery end
	return m.Cooldown
end

-- share of the revolver's damage left at this distance (studs)
function Config.GunFalloff(dist: number): number
	local f = (Config.Modes.Gun :: any).Falloff
	if not f then return 1 end
	return 1 - (1 - f.Min) * math.clamp((dist - f.Start) / (f.End - f.Start), 0, 1)
end

function Config.Get(mode: string?)
	return mode and Config.Modes[mode] or nil
end

-- Weapon hinges, shared by the server (holster copy) and the client (rig + viewmodel). Degrees about each hinge.
-- Knuckles: the ring grip swings forward under the barrel (+90) for the punching hold and when holstered ("closed");
-- it drops slightly as it folds so it clears the folded blade.
-- Knuckles hinge value is 0..1 = how far the hand has turned over inside the rings (palm grip). On this model the
-- ring grip itself is fixed (KnuckleFold = 0 deg per unit); raise it to make the rings swing as well.
Config.ClosedPose = { Blade = -178, Trigger = 80, Hammer = 0, Knuckles = 0, Cylinder = 0 }
Config.KnuckleFold = 0
-- The ring grip folds under the frame (over the folded blade) while the weapon is holstered; it snaps open in the hand.
Config.RingFold = 112
-- The weapon was modelled lying over: 27.8 deg about the barrel and nose-down 6.5 deg in the handle's space. Every hinge and
-- the cylinder turn about the weapon's own axes, so parts fold flat against the frame and the cylinder spins true.
-- TriggerPin = the trigger's screw, measured from its motor (which sits a little off it).
Config.WeaponAxis = CFrame.Angles(0, 0, math.rad(27.8)) * CFrame.Angles(math.rad(-6.5), 0, 0)
Config.TriggerPin = Vector3.new(-0.052, -0.0411, 0.0298)
-- The knuckles hold: the weapon is folded shut with the frame and cylinder in the palm and the rings out over the knuckles
-- (hammer by the thumb, barrel end by the little finger). This is the hand's place on the weapon, in the Handle's space.
-- The Vector3 is the front of the fist: Y = how deep the frame sits in the hand (higher = weapon further out), Z = along the barrel.
Config.KnuckleGrip = Config.WeaponAxis * CFrame.fromMatrix(Vector3.new(0, -0.08, 0.05), -Vector3.xAxis, Vector3.zAxis, Vector3.yAxis)
function Config.PartTransform(name: string, deg: number): CFrame
	if name == "Knuckles" then deg *= Config.KnuckleFold end
	local turn = name == "Cylinder" and CFrame.Angles(0, 0, math.rad(deg)) or CFrame.Angles(math.rad(deg), 0, 0)
	local t = Config.WeaponAxis * turn * Config.WeaponAxis:Inverse()
	if name == "Trigger" then t = CFrame.new(Config.TriggerPin) * t * CFrame.new(-Config.TriggerPin) end
	return t
end

-- skins on the PBR weapon: tint each mesh's SurfaceAppearance by its slot colour (Classic = untinted texture)
Config.MeshSlot = { FrameMesh = "Frame", CylinderMesh = "Cylinder", KnucklesMesh = "Knuckles", BladeMesh = "Blade",
	HammerMesh = "Detail", TriggerMesh = "Detail" }
function Config.SkinPart(part: Instance, skin: any)
	if not part:IsA("MeshPart") then return end
	local slot = part:GetAttribute("Slot") or Config.MeshSlot[part.Name]
	if not slot then return end
	local col = skin and skin.Colors and skin.Colors[slot]
	local tint = Color3.new(1, 1, 1)
	if col and skin.Id ~= "classic" then tint = Color3.new(1, 1, 1):Lerp(col, slot == "Detail" and 0.35 or 0.8) end
	local sa = part:FindFirstChildOfClass("SurfaceAppearance")
	if sa then pcall(function() (sa :: any).Color = tint end) else part.Color = col or part.Color end
end
-- holster on the outside of the right thigh (R6 "Right Leg" / R15 "RightUpperLeg"): handle CFrame relative to the leg
Config.Holster = {
	-- (WeaponAxis:Inverse() stands the modelled lean upright, so the folded weapon lies flat along the thigh)
	R6 = { leg = "Right Leg", gun = CFrame.new(0.68, 0.42, -0.08) * CFrame.Angles(math.rad(-84), 0, 0) * Config.WeaponAxis:Inverse(),
		pouch = CFrame.new(0.66, -0.05, -0.12) * CFrame.Angles(math.rad(6), 0, 0), strapY = 0.05, belt = "Torso", beltY = -0.9 },
	R15 = { leg = "RightUpperLeg", gun = CFrame.new(0.52, 0.05, -0.08) * CFrame.Angles(math.rad(-84), 0, 0) * Config.WeaponAxis:Inverse(),
		pouch = CFrame.new(0.5, -0.4, -0.12) * CFrame.Angles(math.rad(6), 0, 0), strapY = -0.25, belt = "LowerTorso", beltY = 0 },
	DrawSwap = 0.2, -- s into a draw when the weapon leaves the holster
	DrawAttackLock = 0.35, -- s after drawing from the holster before the first attack (the draw has played out)
	SwapAttackLock = 0.2, -- the same after changing straight from one weapon to another
	HolsterSwap = 0.3, -- s into holstering when it goes back in
	HolsterTime = 0.42, -- server unequips the tool after this
}

-- every rebindable key: these are the defaults. Players rebind them in Settings (L); ReplicatedStorage.Apache.Keybinds
-- rewrites this table on the client with the player's choices, so read Config.Keys.<Action> at the moment you need it.
-- shift lock: one toggle (Config.Keys.ShiftLock) for unarmed, blade and knuckles, shown as a chip under stamina.
-- GunForced = the drawn revolver is always locked, whatever the toggle says; set it to false to let the toggle rule it too.
Config.ShiftLock = { Default = false, GunForced = true }

Config.Keys = {
	Gun = Enum.KeyCode.X, Knife = Enum.KeyCode.C, Knuckles = Enum.KeyCode.V,
	Defend = Enum.KeyCode.F, Reload = Enum.KeyCode.R,
	Dash = Enum.KeyCode.E, Sprint = Enum.KeyCode.LeftShift,
	Shoulder = Enum.KeyCode.Q, ShiftLock = Enum.KeyCode.LeftAlt,
	Armory = Enum.KeyCode.B, Map = Enum.KeyCode.M, Journal = Enum.KeyCode.J, Settings = Enum.KeyCode.L,
}
-- the order and names shown in Settings > Controls
Config.KeyActions = {
	{ Id = "Gun", Label = "Draw revolver" }, { Id = "Knife", Label = "Draw blade" }, { Id = "Knuckles", Label = "Draw knuckles" },
	{ Id = "Defend", Label = "Block / weave" }, { Id = "Reload", Label = "Reload" },
	{ Id = "Dash", Label = "Dash" }, { Id = "Sprint", Label = "Sprint" },
	{ Id = "Shoulder", Label = "Swap shoulder + hand" }, { Id = "ShiftLock", Label = "Shift lock" },
	{ Id = "Armory", Label = "Armory" }, { Id = "Map", Label = "Map" }, { Id = "Journal", Label = "Journal" }, { Id = "Settings", Label = "Settings" },
}

return Config
