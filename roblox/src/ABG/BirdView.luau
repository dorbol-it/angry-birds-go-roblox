--!native
-- A bird (or pig) that moves: the original animations, played on the bones of its mesh.
-- What is played when: 1.8.7 CPilotAnimationHandler (in a race) and CAnimatedModelController (blending over 0.3 s).
-- The animations are in ReplicatedStorage.BirdAnims (tools/abgtool/src/bin/chars.rs): 15 poses a second, one CFrame for every bone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EncodingService = game:GetService("EncodingService")

local TURN = CFrame.Angles(0, math.pi, 0) -- Roblox's importer stores every mesh turned half round
local BLEND = 0.3
local rng = Random.new()

local Bird = {}
Bird.__index = Bird

-- ---- the data
local sets = {}
local function set(name: string)
	local known = sets[name]
	if known then return known end
	local folder = ReplicatedStorage:WaitForChild("BirdAnims")
	local info = require(folder:WaitForChild(name))
	local text = {}
	for i = 0, info.Parts - 1 do table.insert(text, require(folder:WaitForChild(`{name}_{i}`))) end
	known = {info = info, data = EncodingService:Base64Decode(buffer.fromstring(table.concat(text))), clips = {}}
	sets[name] = known
	return known
end
-- frames[f][b]: the pose of bone b in frame f; bones that keep still are the same in every frame
local function clip(s, name: string)
	local c = s.clips[name]
	if c then return c end
	local def = s.info.Clips[name]
	if not def then return nil end
	local data, far, bones, at = s.data, s.info.Far, #s.info.Bones, def.At
	local moves = table.create(bones, false)
	for b = 1, bones do moves[b] = buffer.readu8(data, at + b - 1) == 1 end
	at += bones + bones % 2
	local function read(): CFrame
		local x, y, z = buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)
		local a, b, c2 = buffer.readi16(data, at + 6) / 32767, buffer.readi16(data, at + 8) / 32767, buffer.readi16(data, at + 10) / 32767
		at += 12
		return CFrame.new(x * far / 32767, y * far / 32767, z * far / 32767, a, b, c2, math.sqrt(math.max(1 - a * a - b * b - c2 * c2, 0)))
	end
	local still = table.create(bones, false)
	for b = 1, bones do if not moves[b] then still[b] = read() end end
	local frames = table.create(def.Count + 1)
	for f = 1, def.Count + 1 do
		local pose = table.clone(still)
		for b = 1, bones do if moves[b] then pose[b] = read() end end
		frames[f] = pose
	end
	c = {frames = frames, moves = moves, time = def.Time, count = def.Count, sounds = def.Sounds}
	s.clips[name] = c
	return c
end

-- ---- one bird
-- part: its mesh with the bones. Sound: called with the name of a voice sound when an animation reaches it
function Bird.new(part: MeshPart, name: string)
	local s = set(name)
	local self = setmetatable({part = part, set = s, bones = {}, time = 0, rate = 1, blend = 0, state = 0, timer = 0, taunted = -10, clock = 0}, Bird)
	for i, b in s.info.Bones do self.bones[i] = part:FindFirstChild(name .. "_" .. b, true) or false end -- never rename the bones: the mesh knows them by name
	self:Reset()
	return self
end
-- where the mesh stands, seen from the seat (studs)
function Bird.Offset(name: string): CFrame
	local c = set(name).info.Centre
	return CFrame.new(c[1], c[2], c[3]) * TURN
end
function Bird.Has(name: string, anim: string): boolean return set(name).info.Clips[anim] ~= nil end

function Bird:Play(name: string, loop: boolean, cut: boolean?)
	local c = clip(self.set, name)
	if not c then return end
	if self.now and not cut then self.from, self.blend = self.now, BLEND else self.blend = 0 end
	self.anim, self.clip, self.loop, self.time, self.ended, self.said = name, c, loop, 0, false, 0
end
local function idle(self)
	self.state, self.timer = 1, rng:NextNumber(4, 8)
	self:Play("defaultloop", true)
end
function Bird:Reset()
	self.state, self.timer, self.rate = 1, rng:NextNumber(4, 8), 1
	self:Play("defaultloop", true, true)
	self.time = rng:NextNumber(0, self.clip.time) -- not all in step
end

-- CPilotAnimationHandler::SetAnimState. 1 driving, 2 steering right, 3 left, 4 taunt, 5 dizzy after a crash, 6 thrown out, 7 waiting at the start,
-- 8 the slingshot is being pulled, 9 won, 10 lost, 11 using the power
function Bird:State(n: number)
	local s = self.state
	if s == n or (s == 6 and n ~= 1) then return end
	if n == 1 then
		if s ~= 2 and s ~= 3 and s ~= 7 and s ~= 8 then return end
		self:Play("defaultloop", true)
	elseif n == 2 then
		if s ~= 1 and s ~= 3 then return end
		self:Play("steerright", true)
	elseif n == 3 then
		if s ~= 1 and s ~= 2 then return end
		self:Play("steerleft", true)
	elseif n == 4 then
		if self.clock - self.taunted <= 3 then return end
		self.taunted = self.clock
		self:Play("taunt", false)
	elseif n == 5 then
		self.timer = rng:NextNumber(2, 4)
		self:Play("dizzy", true)
	elseif n == 6 then self:Play("dizzy", true)
	elseif n == 7 then
		self.timer = rng:NextNumber(2, 4)
		self:Play("defaultloop", true)
	elseif n == 8 then self:Play("defaultloop", true)
	elseif n == 9 then self:Play("raceoutrowin", false)
	elseif n == 10 then self:Play("raceoutrolose", false)
	elseif n == 11 then self:Play("abilityused", false) end
	self.state = n
end

local function ended(self) -- CPilotAnimationHandler::OnAnimationEnd
	local s = self.state
	if s == 1 then self:Play("defaultloop", true)
	elseif s == 4 or s == 11 then idle(self)
	elseif s == 7 then
		self.timer = rng:NextNumber(2, 4)
		self:Play("defaultloop", true)
	end
end
local function think(self, dt: number) -- CPilotAnimationHandler::Update
	local s = self.state
	if s == 1 and self.anim == "defaultloop" then
		self.timer -= dt
		if self.timer < 0 then
			self.timer = rng:NextNumber(4, 8)
			local pick = rng:NextInteger(0, 2)
			if pick > 0 then self:Play(if pick == 1 then "raceidle1" else "raceidle2", false) end
		end
	elseif s == 5 then
		self.timer -= dt
		if self.timer < 0 then idle(self) end
	elseif s == 7 and self.timer > 0 then
		self.timer -= dt
		if self.timer <= 0 then self:Play(if rng:NextInteger(0, 1) == 0 then "raceintro2" else "raceintro", false) end
	end
end

-- free: only the clip is played, nothing is decided here (menus)
function Bird:Update(dt: number, free: boolean?)
	self.clock += dt
	if not free then think(self, dt) end
	local c = self.clip
	local before = self.time
	self.time += dt * self.rate
	if self.Sound then
		for i, s in c.sounds do if i > self.said and self.time >= s[1] then self.said = i self.Sound(s[2], self) end end
	end
	if self.time >= c.time then
		if self.loop then self.time %= c.time self.said = 0
		else
			self.time = c.time
			if not self.ended and before < c.time then
				self.ended = true
				if self.Ended then self.Ended(self) elseif not free then ended(self) end
				c = self.clip
			end
		end
	end
	if not self.part.Parent then return end
	local x = self.time / c.time * c.count
	local f = math.min(math.floor(x), c.count - 1)
	local k = x - f
	local a, b = c.frames[f + 1], c.frames[f + 2]
	local pose = table.create(#self.bones)
	local from, mix = self.from, 1
	if self.blend > 0 then
		self.blend = math.max(self.blend - dt, 0)
		mix = 1 - self.blend / BLEND
	end
	for i, bone in self.bones do
		local p = if c.moves[i] then a[i]:Lerp(b[i], k) else a[i]
		if mix < 1 then p = from[i]:Lerp(p, mix) end
		pose[i] = p
		if bone then bone.Transform = p end
	end
	self.now = pose
end

return Bird
