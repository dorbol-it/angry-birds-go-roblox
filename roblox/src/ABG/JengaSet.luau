--!native
-- What lives beside the ramp of Jenga (CEnvObject, CEnvObjectCannon, CGameModeJenga of 1.8.7): two cannons that fire across it every 3 seconds, their pigs,
-- a boat, and the pigs of the tower, which move until the first kart comes near and are ordinary pieces from then on (ToggleAnimatedPigs).
-- V18: places, movements, when and how fast the cannons fire, gravity, camera shake, effects and sounds.
-- Ours: the barrel does not bulge (bones cannot stretch in Roblox); a ball that meets a kart bursts and only pushes it a little (in the original both are
-- bodies of 1000 and 285, so such a hit is worth far more; how hard it is there was not tried).
local EncodingService = game:GetService("EncodingService")
local PIGS, CANNON = require(script.Parent.Data.JengaPigs), require(script.Parent.Data.JengaCannon)
local Info = require(script.Parent.Models.jenga_model)
local TURN = CFrame.Angles(0, math.pi, 0)
local EVERY, SPEED, GRAVITY, SCALE, NEAR, SPLASH = 3, 75, 19.6, 0.61741495, 40, -7
local SHAKE, PUSH, BALL = {0.2, 0.6}, 4, 0.92
-- the points on the track: which mesh, which movement
local ACTORS = {gameplay_piratepig2_3m_5 = {"pirate2", "pirate2_5"}, gameplay_piratepig2_3m_6 = {"pirate2", "pirate2_6"}, gameplay_pig_3m = {"minion", "fireman"}, gameplay_pig_3m_1 = {"minion", "watchman"}}

local Set = {}
Set.__index = Set

local clips = {}
local function clip(name: string)
	local c = clips[name]
	if c then return c end
	local d = PIGS[name]
	local data, far, at, frames = EncodingService:Base64Decode(buffer.fromstring(d.Data)), d.Far / 32767, 0, table.create(d.Count + 1)
	local function read(): number at += 2 return buffer.readi16(data, at - 2) end
	for f = 1, d.Count + 1 do
		local p = Vector3.new(read(), read(), read()) * far
		local a, b, c2 = read() / 32767, read() / 32767, read() / 32767
		frames[f] = {p, CFrame.new(0, 0, 0, a, b, c2, math.sqrt(math.max(1 - a * a - b * b - c2 * c2, 0))), Vector3.new(read(), read(), read()) * (4 / 32767)}
	end
	c = {frames = frames, time = d.Time, count = d.Count}
	clips[name] = c
	return c
end
local cannon
local function recoil()
	if cannon then return cannon end
	local data, at, frames = EncodingService:Base64Decode(buffer.fromstring(CANNON.Data)), 4, table.create(CANNON.Count + 1) -- first three bytes: all three bones move
	for f = 1, CANNON.Count + 1 do
		local pose = {}
		for b = 1, #CANNON.Bones do
			local v = {}
			for k = 1, 6 do v[k] = buffer.readi16(data, at) / 32767 at += 2 end
			local far = CANNON.Far
			pose[b] = CFrame.new(v[1] * far, v[2] * far, v[3] * far, v[4], v[5], v[6], math.sqrt(math.max(1 - v[4] ^ 2 - v[5] ^ 2 - v[6] ^ 2, 0)))
		end
		frames[f] = pose
	end
	cannon = frames
	return frames
end

-- pigs: {{place in the tower, "pirate1" or "pirate2", movement}}
function Set.new(S, collision, props: Instance, helpers, parent: Instance, pigs)
	local self = setmetatable({S = S, collision = collision, time = 0, shot = 0, actors = {}, tower = {}, guns = {}, balls = {}, news = {}, parent = parent, props = props}, Set)
	local function make(mesh: string): BasePart
		local p = props:FindFirstChild(mesh, true):Clone()
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		return p
	end
	self.make = make
	local function actor(mesh: string, move: string, frame: CFrame, scale: number)
		local p = make(mesh .. "1")
		p.Parent = parent
		return {part = p, clip = clip(move), frame = frame, scale = scale, size = p.Size}
	end
	for _, h in helpers do
		local x, y, z, pos = Vector3.new(h[2], h[3], h[4]), Vector3.new(h[6], h[7], h[8]), Vector3.new(h[10], h[11], h[12]), Vector3.new(h[14], h[15], h[16])
		local name = string.lower(h[1])
		local a = ACTORS[name]
		if a then table.insert(self.actors, actor(a[1], a[2], S.Frame(pos, x.Unit, y.Unit, z.Unit), x.Magnitude))
		elseif name == "gameplay_cannon" then
			local p = make("cannon")
			local c = CANNON.Centre
			p.CFrame = S.Frame(pos, x.Unit, y.Unit, z.Unit) * CFrame.new(c[1], c[2], c[3]) * TURN
			local bones = {}
			for i, b in CANNON.Bones do bones[i] = p:FindFirstChild("cannon_" .. b, true) or false end
			p.Parent = parent
			table.insert(self.guns, {part = p, bones = bones, pos = pos, x = x.Unit, y = y.Unit, z = z.Unit})
		elseif name == "gameplay_boat_001" then
			local p = make("rowboat1")
			local c = Info.Centres.rowboat1
			p.CFrame = S.Frame(pos, x, y, z) * CFrame.new(c[1] * S.k, c[2] * S.k, -c[3] * S.k) * TURN
			p.Parent = parent
		end
	end
	for _, q in pigs do table.insert(self.tower, actor(q[2], q[3], CFrame.new(S.Point(q[1])), SCALE)) end
	return self
end

-- the pigs of the tower are pieces from now on
function Set:Wake(): boolean
	if #self.tower == 0 then return false end
	for _, a in self.tower do a.part:Destroy() end
	self.tower = {}
	return true
end

local function burst(self, b, how: string)
	table.insert(self.news, {how, self.S.Point(b.pos)})
	b.part:Destroy()
	b.gone = true
end

-- share, eye: how much nearer to the camera the tower is drawn (Jenga:Show). kart: where the player's kart is; shoved(dir) pushes it
function Set:Update(dt: number, share: number, eye: Vector3, kart: Vector3?, shoved: ((Vector3) -> ())?)
	local S = self.S
	local parts, frames = {}, {}
	self.time += dt
	local function place(a, nearer: boolean)
		local c = a.clip
		local x = (self.time % c.time) / c.time * c.count
		local f = math.min(math.floor(x), c.count - 1)
		local p, q, k = c.frames[f + 1], c.frames[f + 2], x - f
		local cf = a.frame * CFrame.new(p[1]:Lerp(q[1], k) * (S.k * a.scale)) * p[2]:Lerp(q[2], k) * TURN
		local size = a.size * p[3]:Lerp(q[3], k) * a.scale
		if nearer and share < 1 then
			cf = cf.Rotation + (eye + (cf.Position - eye) * share)
			size *= share
		end
		if (a.part.Size - size).Magnitude > 0.002 then a.part.Size = size end
		table.insert(parts, a.part)
		table.insert(frames, cf)
	end
	for _, a in self.actors do place(a, false) end
	for _, a in self.tower do place(a, true) end
	-- cannons: both together
	self.shot += dt
	if self.shot > EVERY then
		self.shot -= EVERY
		for _, g in self.guns do
			local p = self.make("ball1")
			p.CFrame = CFrame.new(S.Point(g.pos))
			p.Parent = self.parent
			table.insert(self.balls, {part = p, pos = g.pos, vel = g.y * SPEED, left = 6})
			table.insert(self.news, {"fire", S.Point(g.pos), S.Frame(g.pos, -g.y, g.x, g.z)})
		end
		self.trembled = 0
	end
	local pose = recoil()
	local x = self.shot / CANNON.Time * CANNON.Count
	local f = math.min(math.floor(x), CANNON.Count - 1)
	for _, g in self.guns do
		for i, b in g.bones do if b then b.Transform = pose[f + 1][i]:Lerp(pose[f + 2][i], x - f) end end
	end
	for i = #self.balls, 1, -1 do
		local b = self.balls[i]
		b.left -= dt
		b.vel -= Vector3.new(0, GRAVITY * dt, 0)
		local step = b.vel * dt
		if kart then
			local d = kart + Vector3.new(0, 0.4, 0) - b.pos
			local along = if step.Magnitude > 0 then math.clamp(d:Dot(step.Unit), 0, step.Magnitude) else 0
			if (d - step.Unit * along).Magnitude < BALL + 1 then
				burst(self, b, "burst")
				if shoved then shoved(Vector3.new(b.vel.X, 0, b.vel.Z).Unit * PUSH) end
			end
		end
		if not b.gone then
			-- the first moments are inside its own cannon and the frame around it
			local hit = if b.left < 5.9 then self.collision:Any(b.pos, step + step.Unit * BALL) else nil
			b.pos += step
			if hit then burst(self, b, "burst")
			elseif b.pos.Y < SPLASH then burst(self, b, "splash")
			elseif b.left <= 0 then b.part:Destroy() b.gone = true end
		end
		if b.gone then table.remove(self.balls, i)
		else
			table.insert(parts, b.part)
			table.insert(frames, CFrame.new(S.Point(b.pos)))
		end
	end
	if #parts > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
	if self.trembled then
		self.trembled += dt
		if self.trembled > SHAKE[1] + SHAKE[2] then self.trembled = nil end
	end
end

-- how far the camera is moved to the side and up (units): CCamera::Shake(0.2, 0, 0.6), ApplyCameraShake
function Set:Shake(distance: number, fov: number): (number, number)
	local t = self.trembled
	if not t then return 0, 0 end
	local k
	if t < SHAKE[1] then k = t / SHAKE[1]
	else
		local third = SHAKE[2] / 3
		local s = t - SHAKE[1]
		if s <= third then k = 1 - 0.8 * s / third elseif s < 2 * third then k = 0.2 else k = 0.2 * math.max(1 - (s - 2 * third) / third, 0) end
	end
	k *= 4 * distance * math.tan(fov / 2)
	return k * 0.006 * math.sin(t * 2 * math.pi * 9), k * 0.008 * math.sin(t * 2 * math.pi * 8)
end

Set.Near = NEAR -- how far the kart has come when the tower's pigs stop moving and the camera begins to shake
return Set