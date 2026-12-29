-- Plays the original sounds by their original names (sound.xml of 1.8.7, CXGSSC): volume of the sound x of its group x 0.7, a random variant, a random pitch,
-- at most so many at once per group, near and far distances, sounds that change with a speed (blends) or a force (switches). Music and the menu's sounds (CMusicController, CUIController).
-- The short sounds lie one after another in a few long files (tools/sound_sheets.js), each player plays its own part of one.
local RunService, SoundService, ContentProvider = game:GetService("RunService"), game:GetService("SoundService"), game:GetService("ContentProvider")
local Data = require(script.Parent.Data.Sounds)

local MASTER, MOST = 0.7, 30
local UNIT = 3 -- studs per unit
local TINY = 0.1 -- ours: what is left of a sound at its farthest distance (the value of the original is set by code that was not found)

local Sound = {}
local rng = Random.new()
local root: Folder, output: AudioDeviceOutput
local free = {} -- file .. "2" or "3" -> resting voices
local active = {}
local muted, paused = false, false

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance, w.TargetInstance, w.Parent = from, to, from
end
local function begin()
	if root then return end
	root = Instance.new("Folder")
	root.Name, root.Parent = "ABGSound", SoundService
	output = Instance.new("AudioDeviceOutput")
	output.Parent = root
	local ear = Instance.new("AudioListener")
	ear.Parent = workspace.CurrentCamera
	wire(ear, output)
	RunService.Heartbeat:Connect(function(dt) Sound.Update(dt) end)
end

local curves = {}
-- CXGSSCAtom::CalculateAttenuationParams: full up to the near distance, near / (near + slope * more) after it
local function curve(near: number, far: number)
	local key = near .. "," .. far
	if not curves[key] then
		local c, slope = {[0] = 1}, (near / TINY - near) / (far - near)
		for i = 0, 8 do
			local d = near + (far - near) * i / 8
			c[d * UNIT] = near / (near + slope * (d - near))
		end
		c[(far + (far - near) * 0.5) * UNIT] = 0
		curves[key] = c
	end
	return curves[key]
end

local function voice(file: string, world: boolean)
	local key = file .. (if world then "3" else "2")
	free[key] = free[key] or {}
	local v = table.remove(free[key])
	if v then return v end
	local p = Instance.new("AudioPlayer")
	p.Name, p.AutoLoad = file, true
	p.Asset = "rbxassetid://" .. Data.Ids[file]
	p.Parent = root
	v = {player = p, key = key}
	if world then
		v.spot = Instance.new("Attachment")
		v.spot.Parent = workspace.Terrain
		v.emitter = Instance.new("AudioEmitter")
		v.emitter.Parent = v.spot
		wire(p, v.emitter)
	else wire(p, output) end
	return v
end

local Voice = {}
Voice.__index = Voice
local function loud(q) q.voice.player.Volume = if muted then 0 else q.base * q.volume * q.fade end
function Voice:Stop(fade: number?)
	if self.gone then return end
	if fade and fade > 0 then self.fading = fade return end
	self.gone = true
	self.voice.player:Stop()
	table.insert(free[self.voice.key], self.voice)
	local i = table.find(active, self)
	if i then table.remove(active, i) end
end
function Voice:Volume(v: number) if v ~= self.volume and not self.gone then self.volume = v loud(self) end end
function Voice:Pitch(semitones: number) if not self.gone then self.voice.player.PlaybackSpeed = 2 ^ ((self.pitch + semitones) / 12) end end
function Voice:Move(at: Vector3) if self.voice.spot and not self.gone then self.voice.spot.WorldPosition = at end end -- in the world, studs

type Options = {ai: boolean?, at: Vector3?, volume: number?, force: number?, music: boolean?}
-- at: only with ai, or for a sound that has a place; the player's own sounds are always full
function Sound.Play(name: string, o: Options?)
	o = o or {}
	local id = string.lower(name)
	local sw = Data.Switches[id]
	if sw then
		id = sw[1][2]
		for _, s in sw do if (o.force or 0) >= s[1] then id = s[2] end end
	end
	local a = Data.Atoms[id]
	if not a or #a == 0 then return nil end
	begin()
	local who = if o.ai and a.a then a.a else a.h
	local group = Data.Groups[a.g] or {1, 8}
	-- room in the group, else the least important one has to go
	local same, worst = 0, nil
	for _, q in active do
		if q.group == a.g then
			same += 1
			if not worst or q.rank >= worst.rank and not (q.rank == worst.rank and q.born > worst.born) then worst = q end
		end
	end
	if group[2] == 0 then return nil end
	if same >= group[2] or #active >= MOST then
		if not worst or worst.rank < who[2] or (a.l and worst.loop and worst.rank == who[2]) then return nil end -- running loops do not push out their equals: karts side by side cut off each other's wheels all the time
		worst:Stop()
	end
	local s = a[rng:NextInteger(1, #a)]
	local world = o.at ~= nil and a.p == true
	local v = voice(s[1], world)
	local q = setmetatable({voice = v, name = id, group = a.g, rank = who[2], born = os.clock(), base = who[1] * group[1] * MASTER, volume = o.volume or 1, fade = 1, loop = a.l == true,
		pitch = if a.t then rng:NextNumber(a.t[1], a.t[2]) else 0, music = a.g == 8}, Voice)
	local p = v.player
	if s[2] then
		p.PlaybackRegion, p.LoopRegion = NumberRange.new(s[2], s[3]), NumberRange.new(s[2], s[3])
		p.TimePosition = s[2]
	else p.TimePosition = 0 end
	p.Looping, p.PlaybackSpeed = q.loop, 2 ^ (q.pitch / 12)
	if world then
		local d = a.d or {10, 15}
		v.emitter:SetDistanceAttenuation(curve(d[1], d[2]))
		v.spot.WorldPosition = o.at
	end
	loud(q)
	table.insert(active, q)
	q.wait = true -- begins as soon as its file is there; a short sound that comes too late is left out
	if p.IsReady and not paused then p:Play() q.wait = false end
	return q
end

-- a sound that follows a speed: name, handle -> fades and pitches it
function Sound.Blend(name: string, o: Options?)
	local b = Data.Blends[string.lower(name)]
	if not b then return nil end
	local q = Sound.Play(b[1], o)
	if not q then return nil end
	q:Volume(0)
	function q.Follow(_, speed: number)
		q:Volume(math.clamp((speed - b[2]) / (b[3] - b[2]), 0, 1))
		q:Pitch(b[4] + (b[5] - b[4]) * math.clamp((speed - b[6]) / (b[7] - b[6]), 0, 1))
	end
	return q
end
function Sound.Has(name: string): boolean return Data.Atoms[string.lower(name)] ~= nil end

function Sound.Update(dt: number)
	if paused then return end
	for i = #active, 1, -1 do
		local q = active[i]
		if not q then continue end
		local p = q.voice.player
		if q.wait then
			if p.IsReady then p:Play() q.wait = false
			elseif not q.loop and not q.music and os.clock() - q.born > 0.7 then q:Stop() end
			continue
		end
		if q.fading then
			q.fade -= dt / q.fading
			if q.fade <= 0 then q:Stop() continue end
			loud(q)
		end
		if not q.loop and not p.IsPlaying and os.clock() - q.born > 0.15 then q:Stop() end
	end
end

function Sound.Mute(on: boolean) muted = on for _, q in active do loud(q) end end
-- everything but the music rests (CController::OnPause)
function Sound.Pause(on: boolean)
	paused = on
	for _, q in active do
		if q.music or q.menu or q.wait then continue end
		if on then q.voice.player:Stop() else q.voice.player:Play() end
	end
end
function Sound.StopAll(but: string?) for i = #active, 1, -1 do local q = active[i] if q and not q.music then q:Stop() end end end

-- the main menu's music is the file of 2.9.2 (the same recording), uploaded by us
local song, songName
function Sound.Music(name: string?)
	local id = name and string.lower(name)
	if id == songName and song and not song.gone then return end
	if song then song:Stop() song = nil end
	songName = id
	if id then song = Sound.Play(id) end
end
function Sound.Song(): string? return songName end
function Sound.Tempo(k: number) if song and not song.gone then song.voice.player.PlaybackSpeed = k end end

-- menu sounds: they go on while the race rests
function Sound.Ui(name: string)
	local q = Sound.Play("ABY_ui_" .. name)
	if q then
		q.menu = true
		if q.wait == true and q.voice.player.IsReady then q.voice.player:Play() q.wait = false end
	end
	return q
end

-- fetch the files before they are needed
function Sound.Load()
	begin()
	task.spawn(function()
		for file, id in Data.Ids do
			if string.find(file, "sheet") then
				local v = voice(file, false)
				table.insert(free[v.key], v)
				pcall(function() ContentProvider:PreloadAsync({v.player}) end)
			end
		end
	end)
end
function Sound.State(): string
	local l = {}
	for _, q in active do table.insert(l, `{q.name} v{math.round(q.voice.player.Volume * 100) / 100}{if q.wait then " waiting" elseif q.voice.player.IsPlaying then "" else " still"}`) end
	return table.concat(l, ", ")
end

return Sound
