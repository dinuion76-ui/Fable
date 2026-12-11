-- Training dummies: respawn after death; Dummy with Patrol attribute strafes so you can test moving targets.
local ServerStorage = game:GetService("ServerStorage")
local folder = workspace:WaitForChild("Dummies")
local templates = ServerStorage:WaitForChild("DummyTemplates")

local function setup(dummy: Model)
	local hum = dummy:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local home = dummy:GetPivot()
	hum.Died:Connect(function()
		task.wait(3)
		local t = templates:FindFirstChild(dummy.Name)
		dummy:Destroy()
		if t then
			local n = t:Clone()
			n:PivotTo(home)
			n.Parent = folder
			setup(n)
		end
	end)
	if dummy:GetAttribute("Patrol") then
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

for _, d in ipairs(folder:GetChildren()) do
	if d:IsA("Model") then setup(d) end
end
