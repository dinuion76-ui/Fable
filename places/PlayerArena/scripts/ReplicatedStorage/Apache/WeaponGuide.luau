-- The words on the journal's WEAPONS page. Numbers come from Config, so they follow any balance change.
--   Pick  = when to reach for this weapon
--   Facts = { label, text }
--   Moves = { Id, Title, Key, Text }. Id = the little scene to play (StarterPlayerScripts.ApacheWeapons, SCENES).
--           Key = an action from Config.Keys, "LMB", or nil. Hold = the key is held, not tapped.
local Config = require(script.Parent:WaitForChild("Config"))
local G, K, N, D = Config.Modes.Gun, Config.Modes.Knife, Config.Modes.Knuckles, Config.Defense
local function n(x: number): string
	if x % 1 == 0 then return ("%d"):format(x) end
	return (("%.2f"):format(x):gsub("0+$", ""))
end
local function pct(x: number): string return n(math.floor(x * 100 + 0.5)) .. "%" end

local Guide = { Order = { "Gun", "Knife", "Knuckles" } } :: any

Guide.Gun = {
	Name = "REVOLVER",
	Pick = "Pick it to win from a distance.",
	Facts = {
		{ "DAMAGE", ("%s  ·  head %s"):format(n(G.Damage), n(math.floor(G.Damage * G.HeadshotMultiplier))) },
		{ "REACH", n(G.Range) .. " studs" },
		G.Falloff and { "FAR AWAY", ("less past %s, %s at %s"):format(n(G.Falloff.Start), n(math.floor(G.Damage * G.Falloff.Min)), n(G.Falloff.End)) } or nil,
		{ "SHOTS", ("%s, then a %s s reload"):format(n(G.ClipSize), n(G.ReloadTime)) },
		{ "ON A KILL", ("+%s health"):format(n(Config.Lifesteal.OnKill)) },
	},
	Moves = {
		{ Id = "Shoot", Title = "SHOOT", Key = "LMB", Text = "Stand still to shoot straight: sprinting, jumping and dashing throw your aim off." .. (G.Falloff and (" Past %s studs, shots hurt less."):format(n(G.Falloff.Start)) or "") },
		{ Id = "Head", Title = "HEADSHOT", Key = "LMB", Text = ("Aim for the head. It hurts %s times as much."):format(n(G.HeadshotMultiplier)) },
		{ Id = "Close", Title = "UP CLOSE", Text = ("Within %s studs of a rival the revolver locks. The blade or knuckles come out, whichever you used last, and you run faster."):format(n(Config.CloseQuarters.Range)) },
		{ Id = "Reload", Title = "RELOAD", Key = "Reload", Text = "Reload behind cover. You can't shoot until it's done." },
	},
}
Guide.Knife = {
	Name = "BLADE",
	Pick = "Pick it to hit from behind and get away.",
	Facts = {
		{ "DAMAGE", ("%s  ·  %s from behind"):format(n(K.Damage), n(K.Damage * K.BackstabMultiplier)) },
		{ "REACH", n(K.Range) .. " studs" },
		{ "SPEED", ("a slash every %s s"):format(n(K.Cooldown)) },
		{ "ON A KILL", ("+%s health"):format(n(Config.Lifesteal.OnKill)) .. (K.KillRush and (", faster for %s s"):format(n(K.KillRush.Time)) or "") },
	},
	Moves = {
		{ Id = "Slash", Title = "SLASH", Key = "LMB", Text = "Each slash carries you forward and outreaches a punch. From the front it's the weaker hit." },
		{ Id = "Backstab", Title = "BACKSTAB", Key = "LMB", Text = "Hit their back for double damage." .. (K.Bleed and (" They bleed for %s more over %s seconds and leave a trail."):format(n(K.Bleed.Damage), n(K.Bleed.Time)) or "") },
		{ Id = "Weave", Title = "WEAVE", Key = "Defend", Text = "Press it as they swing and the hit misses you." .. (K.RiposteTime and " Slash right after: it counts as a backstab and goes through a block." or "") },
		{ Id = "Rush", Title = "KILL RUSH", Key = "LMB", Text = K.KillRush and ("A blade kill makes you faster for %s seconds. Use it to get out."):format(n(K.KillRush.Time)) or "A blade kill gives some health back." },
	},
}
Guide.Knuckles = {
	Name = "KNUCKLES",
	Pick = "Pick them to stand your ground.",
	Facts = {
		{ "DAMAGE", ("%s  ·  third punch %s"):format(n(N.Damage), n(N.FinisherDamage)) },
		{ "REACH", n(N.Range) .. " studs" },
		{ "SPEED", ("a punch every %s s"):format(n(N.Cooldown)) },
		{ "ON A KILL", ("+%s health"):format(n(Config.Lifesteal.OnKill * (N.KillHeal or 1))) },
		N.Toughness and { "IN HAND", ("you take %s less damage"):format(pct(1 - N.Toughness)) } or nil,
	},
	Moves = {
		{ Id = "Combo", Title = "COMBO", Key = "LMB", Text = "Two punches hold them in place. The third throws them." },
		{ Id = "Slam", Title = "WALL SLAM", Key = "LMB", Text = N.WallSlam and ("Throw them into a wall and they're stunned for %s second%s."):format(n(N.WallSlam.Stun), N.WallSlam.Stun == 1 and "" or "s") or "Throw them into a wall." },
		{ Id = "Block", Title = "BLOCK", Key = "Defend", Hold = true, Text = ("Hold it, facing them. Melee hits do %s less, bullets %s less."):format(pct(1 - D.BlockMelee), pct(1 - D.BlockGun)) },
		{ Id = "Parry", Title = "PARRY", Key = "Defend", Text = "Tap it just before a melee hit lands. You take nothing, and they stagger." },
	},
}
return Guide
