--[[
	The combat core is built for R6. This game's avatar setting is still R15, so StarterPlayer.StarterCharacter (a plain
	R6 rig) forces R6 for everyone, and this script puts each player's own clothes, accessories, face and skin colour
	back onto it.
	Once Game Settings > Avatar is set to R6, you can delete both StarterPlayer.StarterCharacter and this script.
]]
local Players = game:GetService("Players")
local cache: { [number]: HumanoidDescription } = {}

local function apply(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then return end
	local desc = cache[player.UserId]
	if not desc then
		local ok, d = pcall(function() return Players:GetHumanoidDescriptionFromUserId(math.max(player.UserId, 1)) end)
		if not ok or not d then return end
		desc = d
		cache[player.UserId] = d
	end
	pcall(function() hum:ApplyDescription(desc:Clone()) end)
end

local function hook(player: Player)
	player.CharacterAdded:Connect(function(char) apply(player, char) end)
	if player.Character then task.spawn(apply, player, player.Character) end
end
Players.PlayerAdded:Connect(hook)
for _, p in ipairs(Players:GetPlayers()) do hook(p) end
Players.PlayerRemoving:Connect(function(p) cache[p.UserId] = nil end)
