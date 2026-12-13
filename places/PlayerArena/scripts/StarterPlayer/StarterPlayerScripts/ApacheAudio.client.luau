--!strict
-- Volume + background music (client only).
--  Master: every Sound the client hears is routed through a local SoundGroup "ApacheMaster" (volume = player attribute
--  VolumeMaster, Settings > Sound). Music: a playlist in "ApacheMusic", nested under Master (attribute VolumeMusic).
--  Tracks are only from APMOfficial: Roblox's licensed APM Music library, cleared by Roblox for use in any experience.
--  (Don't add uploads by other accounts: their rights can't be checked from here.)
--  Settings > Sound: PREV / SKIP (player attributes MusicPrev / MusicSkip, local counters) and LOOP (SettingLoopSong, saved). The playing
--  song's name goes to the player attribute MusicNow, its Sound's name to MusicTrack (the UI reads time / length from it).
--  MusicPaused (local): true holds the song where it is; the player row in Settings shows play / pause.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local player = Players.LocalPlayer

-- the Apaches: knife-and-revolver street gangs in a gaslit city at night. Dark tango, noir, outlaw tension and a smoky
-- gypsy-jazz bar (earlier lists: slow orchestral strings, then western / blues guitar).
-- { id, loudness }: loudness as measured in Studio (Sound.PlaybackLoudness), used to play them all equally loud
local PLAYLIST = {
	{ "rbxassetid://1847303764", 177, "Tango After Dark" },
	{ "rbxassetid://1848323195", 131, "Outlaws" },
	{ "rbxassetid://1837484984", 104, "Tango La Morte" },
	{ "rbxassetid://1847303827", 156, "Tango After Dark (C)" },
	{ "rbxassetid://1847386562", 196, "Dramaturgy" },
}
local MUSIC_LEVEL = 0.32 -- volume of a track of loudness 110; the Music slider scales this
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
local levels: { [Sound]: number } = {}
local names: { [Sound]: string } = {}
for i, t in ipairs(order) do
	local s = Instance.new("Sound")
	s.Name = "Track" .. i
	s.SoundId = t[1] :: string
	levels[s] = MUSIC_LEVEL * math.clamp(110 / (t[2] :: number), 0.4, 1.4)
	names[s] = t[3] :: string
	s.Volume = 0
	s.SoundGroup = music
	s.Parent = music
	tracks[i] = s
end
task.spawn(function() pcall(function() ContentProvider:PreloadAsync({ tracks[1], tracks[2] }) end) end)

local function fade(s: Sound, to: number, t: number)
	TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Volume = to }):Play()
end

local jump = 0 -- 1 = SKIP was pressed, -1 = PREV
player:GetAttributeChangedSignal("MusicSkip"):Connect(function() jump = 1 end)
player:GetAttributeChangedSignal("MusicPrev"):Connect(function() jump = -1 end)
local function looping(): boolean return player:GetAttribute("SettingLoopSong") == true end
local function paused(): boolean return player:GetAttribute("MusicPaused") == true end

task.spawn(function()
	task.wait(2) -- let the world settle in first
	local i = 1
	while true do
		local s = tracks[i]
		local t0 = os.clock()
		while not s.IsLoaded and os.clock() - t0 < 12 do task.wait(0.25) end -- a track that won't load is skipped
		jump = 0
		local moved = 0
		if s.TimeLength > 5 then
			player:SetAttribute("MusicNow", names[s])
			player:SetAttribute("MusicTrack", s.Name)
			s.TimePosition = 0
			while paused() and jump == 0 do task.wait(0.1) end -- paused between songs: the next one waits at 0:00
			if jump == 0 then
			s:Play()
			fade(s, levels[s], FADE)
			-- play until a little before the end (fade out there), or until SKIP / PREV is pressed
			while jump == 0 and s.TimePosition < s.TimeLength - FADE - 0.5 do
				if paused() then
					fade(s, 0, 0.25)
					task.wait(0.25)
					if paused() then s:Pause() end
					while paused() and jump == 0 do task.wait(0.1) end
					if jump ~= 0 then break end
					if not s.IsPlaying then s:Resume() end
					fade(s, levels[s], 0.4)
				elseif not s.IsPlaying then
					break
				end
				task.wait(0.1)
			end
			end
			moved = jump
			if s.IsPlaying or s.IsPaused then
				local out = (moved ~= 0 or paused()) and 0.6 or FADE
				fade(s, 0, out)
				task.wait(out)
			end
			s:Stop()
			if moved == 0 then task.wait(looping() and 0.5 or 4) end -- a short breath of silence
		end
		if moved == -1 then
			i = (i - 2) % #tracks + 1 -- PREV: the song before
		elseif moved == 1 or not looping() or s.TimeLength <= 5 then
			i = i % #tracks + 1 -- LOOP keeps the same song; SKIP always moves on
		end
	end
end)
