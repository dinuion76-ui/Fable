--!strict
-- Combat camera: shift lock switches on by itself whenever an Apache mode is out (gun, knife or knuckles) and off
-- when it's holstered. Q (rebindable: Config.Keys.Shoulder) swaps which shoulder the camera sits over (right by default, like Roblox's shift lock).
-- (Roblox's own shift lock is disabled in StarterPlayer so Shift stays free for sprinting.)
-- Alt (rebindable: Config.Keys.ShiftLock) toggles the lock: with the blade or knuckles out (attribute "ApacheMeleeLock",
-- on by default) and with nothing drawn ("ApacheIdleLock", off by default). The revolver always aims locked.
-- ApacheClient owns Humanoid.CameraOffset and reads the player attribute "ApacheShoulder" (1 = right, -1 = left).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Apache"):WaitForChild("Config"))
local LOCK_CURSOR = "rbxasset://textures/MouseLockedCursor.png"

local player = Players.LocalPlayer
player:SetAttribute("ApacheShoulder", 1)
if player:GetAttribute("ApacheMeleeLock") == nil then player:SetAttribute("ApacheMeleeLock", true) end
if player:GetAttribute("ApacheIdleLock") == nil then player:SetAttribute("ApacheIdleLock", false) end
local wasLocked = false

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Shoulder then
		player:SetAttribute("ApacheShoulder", -((player:GetAttribute("ApacheShoulder") :: number?) or 1))
	elseif input.KeyCode == Config.Keys.ShiftLock then
		local char = player.Character
		local mode = char and char:GetAttribute("ApacheMode")
		if mode == "Knife" or mode == "Knuckles" then
			player:SetAttribute("ApacheMeleeLock", player:GetAttribute("ApacheMeleeLock") == false)
		elseif mode == nil then
			player:SetAttribute("ApacheIdleLock", player:GetAttribute("ApacheIdleLock") ~= true)
		end
	end
end)

local function menuOpen(): boolean
	local shop = player.PlayerGui:FindFirstChild("ApacheShop") :: ScreenGui?
	local map = player.PlayerGui:FindFirstChild("ApacheMap") :: ScreenGui?
	return (shop ~= nil and shop.Enabled) or (map ~= nil and map.Enabled) or player:GetAttribute("ApacheMenuOpen") == true
		or player:GetAttribute("ApacheJournalOpen") == true or player:GetAttribute("ApacheModOpen") == true
end

RunService:BindToRenderStep("ApacheShiftLock", Enum.RenderPriority.Camera.Value + 5, function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local mode = char and char:GetAttribute("ApacheMode")
	local alive = hum ~= nil and hum.Health > 0
	-- revolver: always locked. Blade / knuckles: on unless toggled off. Nothing drawn: off unless toggled on.
	local wantLock
	if mode == nil then
		wantLock = alive and player:GetAttribute("ApacheIdleLock") == true
	else
		wantLock = alive and (mode == "Gun" or player:GetAttribute("ApacheMeleeLock") ~= false)
	end
	local locked = wantLock and not menuOpen()
	player:SetAttribute("ApacheShiftLock", wantLock)
	-- unarmed + locked: the body turns with the camera like Roblox's shift lock (armed modes are turned by ApacheClient)
	if mode == nil and hum and alive then
		hum.AutoRotate = not locked
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if locked and root then
			local look = workspace.CurrentCamera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.05 then root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit) end
		end
	end
	if locked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		if UserInputService.MouseIcon ~= LOCK_CURSOR then UserInputService.MouseIcon = LOCK_CURSOR end
	elseif wasLocked then
		-- release once on the way out; don't fight the default camera's right-click look while unarmed
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIcon = ""
	end
	wasLocked = locked
end)
