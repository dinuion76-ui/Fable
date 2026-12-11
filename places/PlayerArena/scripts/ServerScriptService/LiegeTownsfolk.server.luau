--!nocheck
--[[
	The people of Liège, from the "1800s Liège" cloud session: period models (ServerStorage.LiegeNPCs, R6) standing at
	the map's own character markers (workspace.Liege.NPCMarkers.Spawns), with dialogue from its NPCCatalog.
	  * named characters everywhere: Louis Dolne (his workshop) opens the Armory, Commissaire Hallet (Place du Marché)
	    opens the missions journal, the others just talk
	  * townsfolk within AMBIENT_RADIUS of the main spawn; they speak a catalogue line when a player walks past (client)
	Hostile markers are the gang's (ApacheServer spawns those). Everyone here is anchored (idle animation only) and
	CanQuery = false, so no weapon can target them.
]]
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local lib = ServerStorage:FindFirstChild("LiegeNPCs")
local map = workspace:WaitForChild(workspace:GetAttribute("MapRoot") or "Liege", 30)
local markers = map and map:FindFirstChild("NPCMarkers")
if not (lib and markers) then return end
local catalog = require(lib:WaitForChild("NPCCatalog"))
local Fx: RemoteEvent = ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Remotes"):WaitForChild("Fx")

local IDLE = "rbxassetid://180435571"

-- English names and dialogue (the catalogue mixes in French; players should never need to understand a foreign line)
local EN = {
	LouisDolne = { "Louis Dolne", { "Welcome to my workshop. Knife, knuckle-duster and six shots in one frame. Clever, no?",
		"The Paris gangs love it. I only make it; what they do with it is their business.", "Every barrel is tested at the Proof House. Look for the stamp." } },
	Commissaire = { "Commissioner Hallet", { "Three bodies on the quay since Sunday, all with Dolne's little toy beside them.",
		"The Apaches have a chief now. Find out where he holds court.", "Officially, you work for no one. Unofficially, the city is grateful." } },
	Bourgmestre = { "The Mayor", { "Liège does not bow. Not to bishops, not to kings, and certainly not to gangsters.",
		"The Council will not hear of 'Apaches' in my city. Make sure there is nothing to hear.", "The Perron stands for our freedom. Do try not to shoot it." } },
	AbbeSaintPaul = { "Father Lambrecht", { "Even the Apache Chief was baptised in this font, you know.",
		"Confession is at six. Whatever you have done, it can wait until six.", "The poor of Outremeuse have no one. Perhaps they have you." } },
	Patronne = { "Mrs Gilson", { "Sit, drink, pay. In that order.",
		"The Apaches drink here too. Everybody drinks here. That's how I hear things.", "You want their chief? Try the coal yard after dark. You didn't hear it from me." } },
	ProofMaster = { "The Proof Master", { "No gun leaves Liège without our stamp. That's the law.",
		"Double charge, double ball. If it bursts here, it doesn't burst in your hand.", "Someone has been stealing tested barrels from the racks. Find them, and we will talk." } },
	ChefDeGare = { "The Station Master", { "The Brussels express is on time. It is never on time. Something is wrong.",
		"Crates marked 'machine parts' go out every Thursday. They clank like rifles.", "Tickets at the window. I only blow the whistle." } },
	MarketVendor = { "Market Vendor", { "Apples, pears, lovely carrots!", "Fresh from the farms this morning, sir.", "Two pennies, not a penny less." } },
	MarketWoman = { "Flower Seller", { "Violets, two pennies a bunch!", "For your lady, sir?", "The riverside market? Sunday, like always." } },
	Botteresse = { "Basket Porter", { "Make way for the basket!", "Forty kilos of coal up the hill steps, and they pay me in pennies.", "Good day, love." } },
	Newsboy = { "Newsboy", { "Extra! Extra! Read all about it!", "Another strike at the steelworks, one penny!", "Morning paper, hot off the press!" } },
	Gentleman = { "Gentleman", { "Good day. Mind the horse droppings.", "The stock exchange fell again, they say.", "Have you seen the new arcade? Gaslight indoors, imagine." } },
	Lady = { "Lady", { "Such dreadful smoke from the steelworks today.", "We are going to the theatre tonight.", "Do not touch the gloves, they are from Brussels." } },
	Lamplighter = { "Lamplighter", { "Dusk already. Forty lamps to go.", "Mind the pole, miss.", "The gasworks says the price is going up again." } },
	Urchin = { "Street Urchin", { "Got a penny?", "I didn't take nothing!", "The Apaches pay me to watch the corner." } },
	Beggar = { "Beggar", { "Spare a coin, for pity's sake...", "Twenty years at the ironworks. Now look at me.", "Just a penny. Only a penny." } },
	Student = { "Student", { "Electricity will run the world one day, my professor says.", "Got twenty pennies for a pint?", "Long live the University!" } },
	Nun = { "Nun", { "God keep you, my child.", "The orphans need bread more than prayers today.", "Walk softly, this is a holy street." } },
	Coachman = { "Coachman", { "Omnibus to the station, leaving when it leaves.", "Thirty pennies. The horses don't eat promises.", "Giddy up!" } },
	Bargeman = { "Bargeman", { "Down to Maastricht and back by Friday, if the locks behave.", "Coal down, cheese up. That's the river trade.", "Watch your step on the plank, landlubber." } },
	Barmaid = { "Barmaid", { "Gin or a pint?", "No credit, not after last time.", "The landlady doesn't like trouble. Neither do I." } },
	CoalHeaver = { "Coal Heaver", { "Longdoz coal, the best in the valley.", "Black from my hat to my soul, me.", "Out of the way, the barge leaves at six." } },
	FoundryWorker = { "Foundry Worker", { "Stand back from the pit!", "Twelve hours at the furnace. My eyebrows went last year.", "The master wants another casting tonight. He always does." } },
	GunsmithJourneyman = { "Gunsmith's Apprentice", { "Another forty frames for Dolne by Saturday.", "Every piece is tested at the Proof House before it leaves.", "Liège barrels shoot straight, sir. Ask any Apache." } },
	Hiercheuse = { "Coal Pusher", { "Down the pit at twelve. Twenty now. Still pushing.", "Trousers? Try pushing a coal cart in a skirt.", "The lamp stays lit or we don't come up." } },
	Laundress = { "Laundress", { "Soap costs more than bread this winter.", "Don't touch the sheets, they're for the Town Hall.", "The river is brown again. Lovely for whites." } },
	RailwayPorter = { "Railway Porter", { "Train for Namur on platform one!", "Your trunk, madam? Ten pennies.", "The 6:40 from Maastricht is late. It is always late." } },
	PoliceAgent = { "Policeman", { "Move along, nothing to see here.", "I have my eye on you, lad.", "Apaches in Outremeuse again. Keep to the lit streets." } },
	Gendarme = { "Gendarme", { "The palace is closed to the public after five.", "Justice is slow, but she has long arms.", "Keep your hands where I can see them." } },
	Soldier = { "Soldier", { "Halt! Who goes there?", "Nothing to see. Move along.", "The commander forbids civilians on the ramparts." } },
	Officer = { "Officer", { "You there! Papers.", "The Citadel has held since 1650. It will hold against your sort.", "Sergeant, double the gate tonight." } },
}
local AMBIENT_RADIUS = 300
local OPENS = { LouisDolne = "Shop", Commissaire = "Journal" }

local spawnPoint = workspace:FindFirstChild("SpawnLocation")
local home = spawnPoint and spawnPoint.Position or Vector3.zero

local variants: { [string]: { Model } } = {}
for _, m in ipairs(lib:GetDescendants()) do
	local id = m:IsA("Model") and m:GetAttribute("NPCId")
	if id then variants[id] = variants[id] or {}; table.insert(variants[id], m) end
end

local folder = workspace:FindFirstChild("Townsfolk") or Instance.new("Folder")
folder.Name = "Townsfolk"
folder:ClearAllChildren()
folder.Parent = workspace

local function place(id: string, cf: CFrame)
	local list, info = variants[id], catalog[id]
	if not (list and info) then return end
	local en = EN[id]
	local displayName = en and en[1] or info.DisplayName or id
	local lines = en and en[2] or info.Lines or {}
	local m = list[math.random(1, #list)]:Clone()
	m:PivotTo(cf)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then d.CanQuery = false; d.CanTouch = false end
	end
	local root = m:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	local named = info.Category == "Named"
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayName = displayName
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		hum.NameDisplayDistance = named and 40 or 0
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	m:SetAttribute("Lines", HttpService:JSONEncode(lines))
	CollectionService:AddTag(m, "LiegeTownsfolk")
	m.Parent = folder
	local animator = hum and (hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum))
	if animator then
		local a = Instance.new("Animation"); a.AnimationId = IDLE
		local ok, track = pcall(function() return animator:LoadAnimation(a) end)
		if ok and track then track.Looped = true; track:Play(0, 1, 0.8 + math.random() * 0.4) end
	end
	if named then
		local opens = OPENS[id]
		local prompt = m:FindFirstChildWhichIsA("ProximityPrompt", true)
		if not prompt then prompt = Instance.new("ProximityPrompt"); prompt.Parent = root end
		prompt.ActionText = opens == "Shop" and "Armory" or opens == "Journal" and "Missions" or "Talk"
		prompt.ObjectText = displayName
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function(player)
			Fx:FireClient(player, { kind = "Talk", npc = m, line = lines[math.random(1, math.max(#lines, 1))], open = opens })
		end)
	end
	return named
end

local namedCount, ambientCount = 0, 0
for _, s in ipairs(markers.Spawns:GetChildren()) do
	local id, behaviour = s:GetAttribute("NPCType"), s:GetAttribute("Behaviour")
	local info = id and catalog[id]
	if info and behaviour ~= "Hostile" and info.Category ~= "Boss" then
		local named = info.Category == "Named"
		if named or (s.Position - home).Magnitude <= AMBIENT_RADIUS then
			-- markers sit 0.1 above the floor and face where the character should look
			place(id, s.CFrame * CFrame.new(0, -0.1, 0))
			if named then namedCount += 1 else ambientCount += 1 end
		end
	end
end
print(string.format("[LiegeTownsfolk] %d named characters, %d townsfolk", namedCount, ambientCount))
