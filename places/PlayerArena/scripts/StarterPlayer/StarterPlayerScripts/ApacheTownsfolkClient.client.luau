--!strict
-- Townsfolk on the Place du Marché (see ServerScriptService.LiegeTownsfolk):
--   * walk past one and they say a line from the period catalogue (chat bubble, once every ~25 s each)
--   * talking to Louis Dolne opens the Armory; the Commissaire opens the journal (ApacheJournal handles that)
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Fx: RemoteEvent = ReplicatedStorage:WaitForChild("Apache"):WaitForChild("Remotes"):WaitForChild("Fx")
local UI = require(script.Parent:WaitForChild("ApacheUI"))

local RANGE = 11
local COOLDOWN = 25
local lastSaid: { [Model]: number } = {}

local function say(m: Model, line: string?)
	local head = m:FindFirstChild("Head")
	if not (head and line and line ~= "") then return end
	pcall(function() TextChatService:DisplayBubble(head :: BasePart, line :: string) end)
end
local function randomLine(m: Model): string?
	local ok, lines = pcall(function() return HttpService:JSONDecode(m:GetAttribute("Lines") or "[]") end)
	if not ok or type(lines) ~= "table" or #lines == 0 then return nil end
	return lines[math.random(1, #lines)]
end

task.spawn(function()
	while true do
		task.wait(0.5)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local now = os.clock()
			for _, m in ipairs(CollectionService:GetTagged("LiegeTownsfolk")) do
				local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and (r.Position - root.Position).Magnitude < RANGE and now - (lastSaid[m] or -99) > COOLDOWN then
					lastSaid[m] = now
					say(m, randomLine(m))
				end
			end
		end
	end
end)

Fx.OnClientEvent:Connect(function(d)
	if typeof(d) ~= "table" or d.kind ~= "Talk" then return end
	if d.npc then
		lastSaid[d.npc] = os.clock()
		say(d.npc, d.line)
	end
	if d.open == "Shop" and UI.setShop then
		task.delay(0.6, function() UI.setShop(true) end)
	end
end)
