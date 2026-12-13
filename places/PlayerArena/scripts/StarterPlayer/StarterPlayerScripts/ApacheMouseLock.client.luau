--!strict
-- Combat camera: shift lock. Q (rebindable: Config.Keys.Shoulder) swaps which shoulder the camera sits over (right by default, like Roblox's shift lock).
-- (Roblox's own shift lock is disabled in StarterPlayer so Shift stays free for sprinting.)
-- Alt (rebindable: Config.Keys.ShiftLock) is one toggle for unarmed, blade and knuckles (player attribute "ApacheLockOn",
-- shown as a chip by ApacheCooldowns). With the revolver out the lock is always on (Config.ShiftLock.GunForced).
-- "ApacheShiftLock" = whether the lock applies right now.
-- ApacheClient owns Humanoid.CameraOffset and reads the player attribute "ApacheShoulder" (1 = right, -1 = left).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Apache"):WaitForChild("Config"))
local LOCK_CURSOR = "rbxasset://textures/MouseLockedCursor.png"

local player = Players.LocalPlayer
player:SetAttribute("ApacheShoulder", 1)
if player:GetAttribute("ApacheLockOn") == nil then player:SetAttribute("ApacheLockOn", Config.ShiftLock.Default) end
local wasLocked = false

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Config.Keys.Shoulder then
		player:SetAttribute("ApacheShoulder", -((player:GetAttribute("ApacheShoulder") :: number?) or 1))
	elseif input.KeyCode == Config.Keys.ShiftLock then
		local char = player.Character
		-- nothing to toggle while the revolver holds it on: the chip's padlock rattles instead (ApacheCooldowns)
		if Config.ShiftLock.GunForced and char and char:GetAttribute("ApacheMode") == "Gun" then
			player:SetAttribute("ApacheLockDenied", os.clock())
			return
		end
		player:SetAttribute("ApacheLockOn", player:GetAttribute("ApacheLockOn") ~= true)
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
	local wantLock = alive and (player:GetAttribute("ApacheLockOn") == true or (Config.ShiftLock.GunForced and mode == "Gun"))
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
