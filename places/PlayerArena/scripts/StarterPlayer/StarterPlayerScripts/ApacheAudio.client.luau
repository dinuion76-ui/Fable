--!strict
-- Volume + background music (client only).
--  Master: every Sound the client hears is routed through a local SoundGroup "ApacheMaster" (volume = player attribute
--  VolumeMaster, Settings > Sound). Music: a playlist in "ApacheMusic", nested under Master (attribute VolumeMusic).
--  Tracks are from Roblox's licensed music library (APM Music via APMOfficial), cleared for use in experiences.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local player = Players.LocalPlayer

-- dusk duel in 1860s Liege: tense strings, a western edge, nothing upbeat
local PLAYLIST = {
	"rbxassetid://9045146376", -- Judgment Call (strings only, underscore)
	"rbxassetid://1844331299", -- Western
	"rbxassetid://1835133798", -- Reflections (orchestra only)
	"rbxassetid://1835239194", -- Uncertain Outcome
	"rbxassetid://1836015672", -- Mysterious Occasion (alt 2)
}
local MUSIC_LEVEL = 0.32 -- each track's own volume; the Music slider scales this
local FADE = 3

local master = Instance.new("SoundGroup")
master.Name = "ApacheMaster"
master.Parent = SoundService
local music = Instance.new("SoundGroup")
music.Name = "ApacheMusic"
music.Parent = master -- nested: music volume x master volume

local function applyVolumes()
	local m = player:GetAttribute("VolumeMaster")
	local mu = player:GetAttribute("VolumeMusic")
	master.Volume = type(m) == "number" and m or 1
	music.Volume = type(mu) == "number" and mu or 0.5
end
player:GetAttributeChangedSignal("VolumeMaster"):Connect(applyVolumes)
player:GetAttributeChangedSignal("VolumeMusic"):Connect(applyVolumes)
applyVolumes()

-- route every other sound through Master (local change only; nothing replicates)
local function route(d: Instance)
	if d:IsA("Sound") and d.SoundGroup == nil then d.SoundGroup = master end
end
for _, root in ipairs({ workspace, SoundService, player:WaitForChild("PlayerGui") :: Instance }) do
	for _, d in ipairs(root:GetDescendants()) do route(d) end
	root.DescendantAdded:Connect(route)
end

-- playlist: shuffled, one track at a time, crossfaded
local order = table.clone(PLAYLIST)
local rng = Random.new()
for i = #order, 2, -1 do
	local j = rng:NextInteger(1, i)
	order[i], order[j] = order[j], order[i]
end
local tracks: { Sound } = {}
for i, id in ipairs(order) do
	local s = Instance.new("Sound")
	s.Name = "Track" .. i
	s.SoundId = id
	s.Volume = 0
	s.SoundGroup = music
	s.Parent = music
	tracks[i] = s
end
task.spawn(function() pcall(function() ContentProvider:PreloadAsync({ tracks[1], tracks[2] }) end) end)

local function fade(s: Sound, to: number, t: number)
	TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Volume = to }):Play()
end

task.spawn(function()
	task.wait(2) -- let the world settle in first
	local i = 1
	while true do
		local s = tracks[i]
		local t0 = os.clock()
		while not s.IsLoaded and os.clock() - t0 < 12 do task.wait(0.25) end -- a track that won't load is skipped
		if s.TimeLength > 5 then
			s.TimePosition = 0
			s:Play()
			fade(s, MUSIC_LEVEL, FADE)
			-- fade out a little before the end, then a short breath of silence
			task.wait(math.max(s.TimeLength - FADE - 0.5, 1))
			fade(s, 0, FADE)
			task.wait(FADE)
			s:Stop()
			task.wait(4)
		end
		i = i % #tracks + 1
	end
end)
