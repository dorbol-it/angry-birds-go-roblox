--!native
--!optimize 2
-- The original car simulation, fixed 60 steps a second, in game units and game axes (x right, y up, z forward, left-handed).
-- Written from the Rust port of CCar / CWheel / CXGSRigidBody (2.9.1), then compared with the 1.8.7 libABK.so and corrected where that differs:
-- CCar::Update, CCar::Integrate, CCar::IntegrateSteering, CCar::DoBrakes, CWheel::Integrate and CXGSRigidBody::Integrate.
-- Body-against-wall response: read directly from 1.8.7 (CXGSRigidBody::ProcessWallHits, DoWallCollisionResponse).
-- Upgrades: 1.8.7 CCarSpec::CopyWithMods, where one ratio moves both grip and fragility.
local Surfaces = require(script.Parent.Data.Surfaces)
local Karts = require(script.Parent.Data.Karts)
local T = require(script.Parent.Data.Tweakables)
local TrackCollision = require(script.Parent.TrackCollision)

local STEP = 1 / 60
local HALF_PI = math.pi / 2
local floor, abs, min, max, sqrt, atan, clamp = math.floor, math.abs, math.min, math.max, math.sqrt, math.atan, math.clamp
local ZERO, UP = Vector3.zero, Vector3.yAxis

-- CCarSpec::SetDefault
local DEFAULTS = {m_iNumWheels = 4, m_iNumAntiRollBars = 0, m_fToeIn = 0, m_vCOMOffset_x = 0, m_vCOMOffset_y = 0, m_vCOMOffset_z = 0, m_fInertia = 0, m_fDrag = 0, m_fDownForce = 0,
	m_vDownForcePos_x = 0, m_vDownForcePos_y = 0, m_vDownForcePos_z = 0, m_fMass = 0, m_fSteeringSpeedScale = 0, m_fSoftSteeringScale = 0, m_fMaxSpeedSteerScale = 100,
	m_fSlidingTargetAngularAccel = 0, m_fSlidingTargetAngularVel = 1.4, m_fSteerAdjRate = 12, m_fCentreSteerAdjRate = 16, m_fAirborneSteerScale = 0, m_fAirborneRotation = 0,
	m_fAirborneLateralGrip = 0, m_fBelowMinSpeedThrust = 2000, m_fFragility = 1, m_iUpgradeLevel = 1}
local WHEEL_DEFAULTS = {fPeakGrip = 0.73, fGripAngAdd = 0, fWheelInertia = 3, fBrakeTorque = 2500, fMaxSteeringLock = 1.05, fSuspensionStiffness = 12000, fSuspensionDamping = 1500,
	fSuspensionExponent = 1, fSuspensionTravel = 1.2, fWheelRadius = 0.4, fOptimumLoad = 3400, fTyreExponent = 0.95, fWheelBearingResistance = 0}

-- PhysMaterial_GetBumpOffset: Perlin noise over the road. The original fills its tables with random numbers at every start (PhysMaterial_Setup), so
-- the exact bumps are never the same there either; the size and spacing per surface are the original ones.
local perm, grad = table.create(514), table.create(514)
do
	local r = Random.new(187)
	for i = 0, 255 do
		perm[i] = i
		grad[i] = Vector3.new(r:NextNumber(-1, 1), r:NextNumber(-1, 1), r:NextNumber(-1, 1)).Unit
	end
	for i = 255, 1, -1 do local j = r:NextInteger(0, 255) perm[i], perm[j] = perm[j], perm[i] end
	for i = 0, 257 do perm[256 + i], grad[256 + i] = perm[i], grad[i] end
end
local function bump(m, p: Vector3): number
	if m.BumpAmp <= 0 then return 0 end
	local q = p * m.BumpFreq
	local x0, y0, z0 = floor(q.X), floor(q.Y), floor(q.Z)
	local fx, fy, fz = q.X - x0, q.Y - y0, q.Z - z0
	local i, j, by, bz = perm[x0 % 256], perm[(x0 + 1) % 256], y0 % 256, z0 % 256
	local by1, bz1 = (by + 1) % 256, (bz + 1) % 256
	local b00, b10, b01, b11 = perm[i + by], perm[j + by], perm[i + by1], perm[j + by1]
	local sx, sy, sz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
	local function at(b, x, y, z) return grad[b]:Dot(Vector3.new(x, y, z)) end
	local function layer(bz_, z)
		local a, b = at(b00 + bz_, fx, fy, z), at(b01 + bz_, fx, fy - 1, z)
		a += sx * (at(b10 + bz_, fx - 1, fy, z) - a)
		b += sx * (at(b11 + bz_, fx - 1, fy - 1, z) - b)
		return a + sy * (b - a)
	end
	local a = layer(bz, fz)
	return m.BumpAmp * (a + sz * (layer(bz1, fz - 1) - a))
end

local CarSim = {}
CarSim.__index = CarSim
CarSim.Bump = bump
CarSim.STEP = STEP

local function fill(over)
	local s = table.clone(DEFAULTS)
	for k, v in over do if k ~= "Wheels" and k ~= "AntiRollBars" then s[k] = v end end
	s.Wheels, s.AntiRollBars = {}, over.AntiRollBars or {}
	for i = 1, 4 do
		local w = table.clone(WHEEL_DEFAULTS)
		for k, v in over.Wheels[i] or {} do w[k] = v end
		s.Wheels[i] = w
	end
	return s
end

-- mods: ratios 0..1 between the kart's Min and Max file. A new first-tier kart has 0 everywhere (CGame::AddPlayerCar).
function CarSim.Spec(kart: string, mods)
	local k = assert(Karts[kart], "unknown kart " .. kart)
	local s, lo, hi = fill(k.Base), fill(k.Min), fill(k.Max)
	local function mix(key, t) s[key] = lo[key] + (hi[key] - lo[key]) * t end
	-- CCarSpec::CopyWithMods: handling also gives grip and makes the kart sturdier; strength does nothing here, in 1.8.7 it only raises the kart's value
	mix("m_fFragility", mods.Handling)
	mix("m_fBelowMinSpeedThrust", mods.Acceleration)
	mix("m_fDrag", mods.TopSpeed)
	mix("m_fSlidingTargetAngularVel", mods.Handling)
	for i = 1, 4 do s.Wheels[i].fPeakGrip = lo.Wheels[i].fPeakGrip + (hi.Wheels[i].fPeakGrip - lo.Wheels[i].fPeakGrip) * mods.Handling end
	return s
end

-- The speed where thrust and drag balance on flat ground
function CarSim.FlatTopSpeed(s)
	local v = 0
	for _ = 1, 20000 do v += (s.m_fBelowMinSpeedThrust * (if v < T.Controls.Minimum_Speed then clamp(T.Controls.Minimum_Speed - v, 0.01, 1) else 0) - s.m_fDrag * v * v) / s.m_fMass * STEP end
	return v
end

function CarSim.new(spec, model, track)
	local self = setmetatable({}, CarSim)
	self.spec, self.track = spec, track
	self.grip, self.rivals, self.ai, self.lifts = 1, {}, false, 0
	self.com = Vector3.new(spec.m_vCOMOffset_x, spec.m_vCOMOffset_y, spec.m_vCOMOffset_z)
	self.downPos = Vector3.new(spec.m_vDownForcePos_x, spec.m_vDownForcePos_y, spec.m_vDownForcePos_z)
	self.gravity = Vector3.new(0, -9.8 * T.Gameplay.Gravity_Scale, 0)
	self.invMass = 1 / spec.m_fMass
	self.invAng = 1 / (spec.m_fMass * spec.m_fInertia)
	self.hull = {}
	local low, reach = math.huge, 0
	for _, c in model.Hull do
		local v = Vector3.new(c[1], c[2], c[3])
		table.insert(self.hull, v)
		low, reach = min(low, v.Y), max(reach, v.Magnitude)
	end
	self.halfWidth, self.halfLength = 0, 0
	for _, v in self.hull do self.halfWidth, self.halfLength = max(self.halfWidth, v.X), max(self.halfLength, v.Z) end
	self.hullPlanes, self.hullReach = TrackCollision.HullPlanes(self.hull), reach + 0.05
	local f, r = model.FrontHub, model.RearHub
	-- order FL, FR, RR, RL; +x is right in the game's axes, and the file's "left" hub is stored at +x
	local hubs = {Vector3.new(f[1], f[2], f[3]), Vector3.new(-f[1], f[2], f[3]), Vector3.new(-r[1], r[2], r[3]), Vector3.new(r[1], r[2], r[3])}
	self.wheels = {}
	for i, w in spec.Wheels do
		local tab = table.create(256)
		for k = 0, 255 do tab[k + 1] = (max(k, 1) / 128) ^ w.fTyreExponent end
		self.wheels[i] = {
			spec = w, hub = hubs[i], attach = hubs[i] + self.com, steer = 0, len = w.fSuspensionTravel, rest = w.fSuspensionTravel, minLen = hubs[i].Y + self.com.Y - low,
			phase = 0, spin = 0, brake = 0, material = 0, load = 0, slip = 0, onGround = false, table = tab,
			kSpring = w.fSuspensionStiffness * STEP, invInertia = 1 / w.fWheelInertia, kBrake = STEP * w.fWheelRadius / w.fWheelInertia, kBearing = STEP * w.fWheelBearingResistance,
			loadUnit = STEP * w.fOptimumLoad, loadIndex = 128 / (STEP * w.fOptimumLoad),
		}
	end
	self:Place(ZERO, Vector3.zAxis, UP, 0)
	return self
end

function CarSim:setAxes()
	self.rot = CFrame.new(0, 0, 0, self.qx, self.qy, self.qz, self.qw)
	self.right, self.up, self.fwd = self.rot.XVector, self.rot.YVector, self.rot.ZVector
end

function CarSim:setRotation(r: Vector3, u: Vector3, f: Vector3)
	local axis, ang = CFrame.fromMatrix(ZERO, r, u, f):ToAxisAngle()
	local s = math.sin(ang / 2)
	self.qx, self.qy, self.qz, self.qw = axis.X * s, axis.Y * s, axis.Z * s, math.cos(ang / 2)
	self:setAxes()
end

-- Put the kart on the ground at p, facing dir (CCar::SpawnOnGround + CalcRestingHeight)
function CarSim:Place(p: Vector3, dir: Vector3, normal: Vector3, speed: number)
	local f = (dir - normal * dir:Dot(normal)).Unit
	self:setRotation(normal:Cross(f), normal, f)
	local st, tr, hub = 0, 0, 0
	for _, w in self.wheels do st += w.spec.fSuspensionStiffness tr += w.spec.fSuspensionTravel / 4 hub += w.hub.Y / 4 end
	self.pos = p + normal * (tr - self.spec.m_fMass * 9.8 / st - hub - self.com.Y)
	self.vel, self.ang = f * speed, ZERO
	self.steerInput, self.brake, self.steerAngle, self.signed, self.speed, self.airTime, self.groundDist2 = 0, 0, 0, speed, speed, 0, 0
	self.wind, self.accum, self.respawn, self.hits, self.lastImpact, self.boost = ZERO, 0, false, 0, 0, false
	self.trackDir, self.trackUp, self.guide, self.sling, self.pull = nil, nil, nil, nil, 0
	self.freeTime, self.slowTime, self.lieTime, self.sinceHit, self.sinceBump, self.sinceWall, self.ghost, self.limp, self.draft = 0, 0, 0, 1, 1, 1, 0, false, 0
	self.spin, self.hitter = nil, nil
	for _, w in self.wheels do w.alpha, w.ratio, w.peak = 0, 0, 0 w.steer, w.len, w.spin, w.load, w.onGround, w.material = 0, w.rest, speed, 0, false, 0 end
	self.lastPos, self.lastRot = self.pos, self.rot
end

function CarSim:WheelsDown(): number
	local n = 0
	for _, w in self.wheels do if w.onGround then n += 1 end end
	return n
end

function CarSim:push(f: Vector3, at: Vector3)
	self.vel += f * self.invMass
	self.ang += (at - self.pos):Cross(f) * self.invAng
end

-- 1.8.7 CCar::Update: how well this kart sits in the slipstream of another one, 0..1
function CarSim:drafting(): number
	local best = 0
	for _, o in self.rivals do
		if o ~= self and not o.sling and o.ghost <= 0 and o.speed > 5 then
			local d = o.pos - self.pos
			if abs(d.Y) < 5 then
				local dir = o.vel / o.speed
				local along, range = d:Dot(dir), o.speed * 1.5
				local x, side = max(along - 4, 0), abs(d.Y * dir.Y + d.X * dir.Z - dir.X * d.Z)
				if along > 0 and x < range and side < 5 then best = max(best, sqrt(1 - x / range) * sqrt(1 - side * 0.2)) end
			end
		end
	end
	return best
end

-- CCar::Update, once per frame: thrust below the minimum speed, then drag and downforce for the coming steps
function CarSim:frame(dt: number)
	local s = self.spec
	local want = T.Controls.Minimum_Speed
	if self.brake < 0.1 and want > self.signed and (not self.trackDir or self.trackDir:Dot(self.fwd) > 0) then
		self.vel += self.fwd * (dt * s.m_fBelowMinSpeedThrust * clamp(want - self.signed, 0.01, 1) * self.invMass)
	end
	self.wind = if self.track:InVolume(self.pos, 29) then Vector3.new(0, 50, 0) else ZERO
	self.draft = self:drafting()
	local drag = s.m_fDrag * (1 - 0.5 * self.draft) -- up to half the drag behind another kart
	if self.groundDist2 < 4 or s.m_fDownForce >= 0 then
		self.drag, self.downK, self.downCap = Vector3.one * drag, 0, math.huge
	else
		self.drag, self.downK, self.downCap = Vector3.new(drag, 2, drag), s.m_fDownForce, 30
	end
end

-- CCar::IntegrateSteering
function CarSim:steering()
	local s, W = self.spec, self.wheels
	local down = self:WheelsDown()
	local input = clamp(if self.damage then self.damage:Pull(self.steerInput) else self.steerInput, -1, 1)
	if self.signed < 0 then input = -input end
	local beta = atan(self.vel:Dot(self.right) / max(abs(self.signed), 0.1))
	local lock, soft, angle, n = 0, 0, 0, 0
	for _, w in W do
		if w.spec.fMaxSteeringLock > 0 then
			lock = max(lock, w.spec.fMaxSteeringLock)
			if w.material ~= 0 then
				local m = Surfaces[w.material]
				soft += m.Softness angle += m.PeakAngle n += 1
			end
		end
	end
	if n > 0 then soft /= n angle /= n else soft, angle = 0, 12 end
	if self.signed < 0.1 and lock > 1 then lock = 1 end
	local limit = lock
	if self.speed > 0.1 then
		limit = min(lock, s.m_fSteeringSpeedScale * (min(soft * 6.6666665, 1) * s.m_fSoftSteeringScale + 1) * (angle / 12) / min(self.speed, s.m_fMaxSpeedSteerScale))
	end
	local target, reverse
	if input < 0 then
		target = -input * max(min(beta, -limit), -lock)
		reverse = self.speed < 4 or beta >= -0.12
	else
		target = input * min(max(beta, limit), lock)
		reverse = self.speed < 4 or beta <= 0.12
	end
	if reverse and self.signed < 0 then target = clamp(input * limit * 1.5, -lock, lock) end
	if s.m_fAirborneLateralGrip > 0 then
		local vl, st = self.vel:Dot(self.right), s.m_fAirborneLateralGrip * STEP
		self.vel += self.right * (math.sign(vl) * max(abs(vl) - st, 0) - vl)
	end
	if abs(input) < 0.2 then target = 0 end
	local cur = self.steerAngle
	target = clamp(clamp(target, cur - STEP * 3.25, cur + STEP * 3.25), -HALF_PI, HALF_PI)
	self.steerAngle = target
	W[1].steer, W[2].steer = target + s.m_fToeIn, target - s.m_fToeIn
	-- arcade turning: the body's yaw rate is pulled halfway to the target every step
	local count = if s.m_fAirborneRotation > 0 then 4 else down
	if count > 1 or s.m_fAirborneSteerScale > 0 then -- the karts made for flying also turn without a wheel on the ground
		local yaw = (if self.signed < 0 then -input else input) * s.m_fSlidingTargetAngularVel
		if s.m_fAirborneSteerScale > 0 and self.downK >= 0 then yaw *= 0.5 end
		if down < 2 and s.m_fAirborneRotation > 0 then yaw *= s.m_fAirborneRotation end
		if s.m_fAirborneSteerScale > 0 and count < 3 then yaw *= s.m_fAirborneSteerScale end
		yaw *= min(self.speed * 0.1, 1) * T.Controls.Steer_Rate
		local l = self.rot:VectorToObjectSpace(self.ang)
		-- 1.8.7: only a tenth of that for 0.05 s after touching a wall; a computer kart that was bumped does not turn at all for a moment
		local pullIn = if self.limp then 0 elseif self.sinceHit < 0.05 or (self.bossRace and self.sinceBump < 0.05) then 0.05 else 0.5
		self.ang = self.rot:VectorToWorldSpace(Vector3.new(l.X, l.Y + (yaw - l.Y) * pullIn, l.Z))
		if s.m_fAirborneSteerScale > 0 and not self.spin then -- the karts made for flying lean into the turn in the air
			if count < 3 then self:turn(self.fwd * clamp((l.Y + (yaw - l.Y) * pullIn) * -0.6108652 / 62.83186, -0.6108652, 0.6108652)) end
			local rel, k = self.vel - self.wind * 0.05, min(STEP * min(self.speed * 0.1, 1), 1)
			self.vel -= self.right * (rel:Dot(self.right) * k) + self.up * (rel:Dot(self.up) * k)
		end
	end
	if self.spin then -- spinning out after a false start (end of CCar::IntegrateSteering)
		local p = self.spin
		local l = self.rot:VectorToObjectSpace(self.ang)
		self.ang = self.rot:VectorToWorldSpace(Vector3.new(l.X, (p.left / p.time) ^ 2 * p.turns * 3 * 2 * math.pi / p.time, l.Z))
		p.left -= STEP
		if p.left <= 0 then self.spin = nil end
	end
end

local function sensitivity(w, load: number): number
	local x = max(load, 0) * w.loadIndex
	local i = min(floor(x), 255)
	local a = w.table[i + 1]
	return a + (w.table[min(i + 1, 255) + 1] - a) * (x - i)
end

-- CWheel::Integrate
function CarSim:wheel(w)
	local s = w.spec
	w.onGround, w.slip, w.alpha, w.ratio, w.peak = false, 0, 0, 0, 0
	local origin = self.pos + self.up * w.attach.Y + self.right * w.attach.X + self.fwd * w.attach.Z
	local hit, normal, surface = self.track:Ray(origin, self.up * -(s.fSuspensionTravel + 0.2))
	if hit and self.damage and self.damage:Wheel(w.attach.Z > 0, w.attach.X > 0) == 3 then hit, surface = nil, nil end -- broken off (CCar::UpdateGroundInfo)
	local prev = w.len
	w.len, w.material = w.rest, surface or 0
	if hit then
		hit += self.up * bump(Surfaces[surface], hit)
		local len = self.up:Dot(origin - hit)
		if len < w.rest then
			w.onGround = true
			len = max(len, w.minLen)
			local comp = (w.rest - len) * w.kSpring
			if abs(s.fSuspensionExponent - 1) > 0.001 then comp = comp ^ s.fSuspensionExponent end
			local damp = (len - prev) * s.fSuspensionDamping
			if damp > 0 then damp *= 0.5 end
			local load = (comp - damp + w.load) * clamp(0.6 + (self.up:Dot(normal) - 0.6) * 1.25, 0, 1)
			w.load, w.len = load, len
			if load > 0 then
				local m = Surfaces[surface]
				local contact = self.vel + self.ang:Cross(hit - self.pos)
				local force = self.up * load - contact * (m.Damping * load * STEP)
				local heading = self.right * math.sin(w.steer) + self.fwd * math.cos(w.steer)
				local lat = heading:Cross(normal)
				local long = normal:Cross(lat)
				local vl, vt = contact:Dot(long), contact:Dot(lat)
				local slip = vl - w.spin
				local denom = max(abs(vl), 1e-5)
				local ratio = if abs(slip) >= STEP * 4 then slip / denom else 0
				local alpha = atan(vt / denom)
				if self.speed < 1 and self.brake > 0.1 and abs(vt) < STEP * 4 then alpha = 0 end
				w.alpha, w.ratio, w.peak = alpha, ratio, m.PeakRatio
				local an, rn = alpha / ((m.PeakAngle + s.fGripAngAdd) * 0.0175), ratio / m.PeakRatio
				local mu = sqrt(1e-5 + an * an + rn * rn)
				if mu > 1 and (abs(slip) > 0.5 or abs(vt) > 0.5) then w.slip = mu - 1 end
				local fr = -s.fPeakGrip * sensitivity(w, load) * w.loadUnit * m.Grip / mu * self.grip
				local curve = min(mu, 1)
				local fLong, fLat = (sqrt(abs(slip)) * m.Softness + curve) * rn * fr, (sqrt(abs(vt)) * m.Softness + curve) * an * fr
				local spin = w.spin - fLong * w.invInertia
				if (slip > 0 and spin > vl) or (slip < 0 and spin < vl) then
					fLong += (spin - vl) * s.fWheelInertia
					spin = vl
				end
				local bt = w.brake * w.kBrake
				w.spin = if spin > 0 then max(spin - bt, 0) else min(spin + bt, 0)
				self:push(force + long * fLong + lat * fLat, hit)
			end
		end
	end
	w.spin -= w.spin * w.kBearing
	w.phase = (w.phase + STEP * w.spin / s.fWheelRadius) % (40 * math.pi) -- so far round, because the wobble of KartView is slower than the wheel
end

-- CCar::Integrate
function CarSim:car()
	local s, W = self.spec, self.wheels
	if self.guide then
		local f, at = self.guide[1], self.guide[2] / self.guide[3]
		if f.Magnitude > 1000 then f = f.Unit * 1000 end
		self.ang += (at - self.pos):Cross(f) * self.invAng
		self.guide = nil
	end
	local before = self:WheelsDown()
	self:steering()
	self.airTime = if before == 0 then self.airTime + STEP else 0
	-- when the original puts a kart back on the track (CCar::Integrate): stopped without braking, or lying on its body
	self.freeTime = if self.brake < 0.1 then self.freeTime + STEP else 0
	self.slowTime = if self.speed <= 10 then self.slowTime + STEP else 0
	self.lieTime = if self.sinceHit < 0.05 then self.lieTime + STEP else 0
	self.sinceHit += STEP
	self.sinceBump += STEP
	self.sinceWall += STEP
	self.ghost -= STEP
	if (self.freeTime > 2 and self.slowTime > 0.2) or (self.airTime > 5 and self.lieTime > 2) or self.pos.Y < self.track.lowest then self.respawn = true end
	if before > 0 then
		for _, w in W do
			if w.onGround and Surfaces[w.material] and Surfaces[w.material].Respawn then self.respawn = true end -- a wheel on it is enough (CGame::Process)
			if self.padBoost or (w.onGround and (w.material == 24 or w.material == 34)) then -- boost pads
				self.vel += (self.trackDir or self.fwd) * (STEP * 36000 * self.invMass)
				break
			end
		end
	end
	for _, w in W do
		local t = w.spec.fBrakeTorque * self.brake
		if self.ai then -- CCar::DoBrakes: the computer's wheels do not lock
			if not w.onGround then t = 0 elseif self.speed > 2 then
				local a = abs(w.alpha) / HALF_PI
				local allowed = if a < 1 then w.peak * (1 - a) else 0
				if allowed < w.ratio then t = min(t, t * allowed / w.ratio) elseif w.ratio < -allowed then t = min(t, t * -allowed / w.ratio) end
			end
		end
		w.brake, w.load = t, 0
	end
	for i = 1, min(s.m_iNumAntiRollBars, #s.AntiRollBars) do
		local bar = s.AntiRollBars[i]
		local l, r = W[bar[1] + 1], W[bar[2] + 1]
		if l and r and r.len < r.rest and l.len < l.rest then
			local d = (r.len - l.len) * bar[3] * STEP
			l.load += d r.load -= d
		end
	end
	for _, w in W do self:wheel(w) end
	if self.push2 then self.vel += self.fwd * (STEP * self.push2 * self.invMass) end -- a bird's speed ability
	if self.boost then
		self:push(self.fwd * (STEP * T.Powerup.Boost_Push_Factor * clamp(1 - self.airTime, 0, 1) * s.m_fMass), self.pos - self.up * 0.1)
	end
	self.signed, self.speed = self.vel:Dot(self.fwd), self.vel.Magnitude
	local l = self.rot:VectorToObjectSpace(self.ang)
	if self.speed < 1 and self.brake > 0.1 then
		local a, b, v = STEP * 3.5, STEP * 0.6, self.vel
		self.vel = v - Vector3.new(clamp(v.X, -a, a), clamp(v.Y, -a, a), clamp(v.Z, -a, a))
		l -= Vector3.new(clamp(l.X, -b, b), clamp(l.Y, -b, b), clamp(l.Z, -b, b))
	end
	if self.airTime > 0.1 then l *= 1 - min(STEP * 3, 1) end
	self.groundDist2 = 0
	if before < 3 then
		local hit, normal = self.track:Any(self.pos, Vector3.new(0, -400, 0))
		local k
		if hit then
			local d2 = (hit - self.pos):Dot(hit - self.pos)
			self.groundDist2 = d2
			k = if d2 >= 0.11 then (if d2 > 1.1 then 3.5 else (d2 - 0.1) * 3.5) else 0.035
		else
			self.groundDist2, k, normal = 1000, 3.5, UP
		end
		local f = 1 - STEP * k
		self.ang = self.rot:VectorToWorldSpace(Vector3.new(l.X * f, l.Y, l.Z * f))
		local d = normal - self.up
		if d:Dot(d) > 0.01 then -- turn the kart level with the ground below
			local mag = STEP * STEP * (if self.groundDist2 < 6.25 then 15 else 7) * s.m_fMass * 120
			self.ang += self.up:Cross(d.Unit * mag) * self.invAng
		end
	else
		self.ang = self.rot:VectorToWorldSpace(l)
	end
end

-- CXGSRigidBody::Integrate, first the speed, then the position. The original handles walls in between.
function CarSim:forces()
	local rel = self.vel - self.wind
	local da, dc, db = rel:Dot(self.up), rel:Dot(self.right), rel:Dot(self.fwd)
	if self.downK ~= 0 then
		local flat = rel - self.up * da
		local down = -(STEP * min(flat:Dot(flat), self.downCap * self.downCap) * self.downK * (self.downShare or 1))
		self.ang += self.rot:VectorToWorldSpace(Vector3.new(-down * self.downPos.Z, 0, down * self.downPos.X)) * self.invAng
		self.vel += self.up * (down * self.invMass)
	end
	local d, k = self.drag, STEP * self.invMass
	self.vel += self.gravity * (STEP * (self.gravityShare or 1)) - self.up * (da * abs(da) * d.Y * k) - self.right * (dc * abs(dc) * d.X * k) - self.fwd * (db * abs(db) * d.Z * k)
end

function CarSim:turn(w: Vector3)
	local x, y, z, q = self.qx, self.qy, self.qz, self.qw
	x, y, z, q = x + 0.5 * (w.X * q + w.Y * z - w.Z * y), y + 0.5 * (-w.X * z + w.Y * q + w.Z * x), z + 0.5 * (w.X * y - w.Y * x + w.Z * q), q - 0.5 * (w.X * x + w.Y * y + w.Z * z)
	local n = 1 / sqrt(x * x + y * y + z * z + q * q)
	self.qx, self.qy, self.qz, self.qw = x * n, y * n, z * n, q * n
	self:setAxes()
end
function CarSim:move()
	self.pos += self.vel * STEP
	self:turn(self.ang * STEP)
end

-- 1.8.7 CXGSRigidBody::ProcessWallHits + DoWallCollisionResponse
local CAR_FRICTION, WALL_TURN = 0.5, 0.2 -- rigid body friction; share of the turning effect a wall hit has on a kart
function CarSim:walls()
	local hits = self.track:HullHits(self.pos, self.rot, self.hull, self.hullPlanes, self.hullReach)
	local ahead, reach = self.speed * STEP, self.hullReach * 0.8
	if #hits == 0 and ahead > reach then -- so fast that it could jump through a wall: look along the way in smaller steps (CXGSRigidBody::DoCollision)
		local way = self.vel / self.speed * reach
		for i = 1, floor(ahead / reach) + 1 do
			hits = self.track:HullHits(self.pos + way * i, self.rot, self.hull, self.hullPlanes, self.hullReach)
			if #hits > 0 then break end
		end
	end
	self.hits = #hits
	if #hits == 0 then return end
	self.sinceHit = 0
	local function depth(p, n)
		local low = math.huge
		for _, c in self.hull do low = min(low, n:Dot(self.pos + self.rot:VectorToWorldSpace(c))) end
		return n:Dot(p) - low
	end
	local mid, sum = ZERO, ZERO
	for _, h in hits do
		mid += h.point / #hits
		sum += h.normal
		if h.normal:Dot(self.up) < 0.7 then self.sinceWall = 0 end -- not the road itself
	end
	local best, normal = math.huge, UP
	for _, h in hits do
		local d = depth(mid, h.normal)
		if d < best then best, normal = d, h.normal end
	end
	local at, weight = ZERO, 0
	for _, h in hits do
		local k = normal:Dot(h.normal)
		if k > 0 then at += h.point * k weight += k end
	end
	local push = clamp(depth(if weight > 0 then at / weight else mid, normal), 0, 0.2) * 50
	local share = if sum:Dot(sum) > 1 then 1 / sum.Magnitude else 1 / #hits
	local start = self.vel
	for _, h in hits do
		local m, n = Surfaces[h.surface] or Surfaces[1], h.normal
		if m.Respawn then self.respawn = true end
		local r = h.point - self.pos
		local v = self.vel + self.ang:Cross(r)
		local vn = v:Dot(n)
		local want = push - m.Bounce * vn
		if want > 0 then
			local j = want / (self.invMass + n:Dot((r:Cross(n) * self.invAng):Cross(r))) * share
			local imp, vt = n * j, v - n * vn
			local t2 = vt:Dot(vt)
			if t2 > 0.0004 then
				local t = vt / sqrt(t2)
				local jt = max(v:Dot(t) / (self.invMass + t:Dot((r:Cross(t) * self.invAng):Cross(r))), 0)
				imp -= t * min(jt, j * max(m.Friction, CAR_FRICTION))
			end
			self.vel += imp * self.invMass
			self.ang += r:Cross(imp) * (self.invAng * WALL_TURN)
			if self.damage then self.damage:Hit(self, imp * self.invMass, h.point) end
			if h.surface == 9 and self.trackDir then -- the unseen walls beside the road turn the kart along the track (CCar::CollisionCallback)
				local along = imp:Cross(self.up)
				if along:Dot(self.trackDir) < 0 then along = -along end
				local g = self.guide or {ZERO, ZERO, 0}
				self.guide = {g[1] + along, g[2] + h.point, g[3] + 1}
			end
		end
	end
	self.lastImpact = (self.vel - start).Magnitude
	-- on its head: put back at once
	if self.trackUp and self:WheelsDown() == 0 and self.up:Dot(self.trackUp) < -0.9 then
		for _, h in hits do if (h.point - self.pos):Dot(self.up) > 0.2 then self.respawn = true end end
	end
end

-- Safety net (not original): the engine sweeps fast bodies so they cannot pass through the road; here a hub that ends up under it is lifted back.
function CarSim:unsink()
	local lift, normal = 0, nil
	for _, w in self.wheels do
		local hub = self.pos + self.up * w.attach.Y + self.right * w.attach.X + self.fwd * w.attach.Z
		local hit, n = self.track:Ray(hub + self.up * 1.5, self.up * -1.5) -- the kart's own up: the road may stand on end or hang over it
		if hit and (hit - hub):Dot(self.up) > lift then lift, normal = (hit - hub):Dot(self.up), n end
	end
	if lift > 0 then
		self.lifts += 1
		self.pos += self.up * lift
		local vn = self.vel:Dot(normal)
		if vn < 0 then self.vel -= normal * vn end
	end
end

-- ---- slingshot (1.8.7 CCar::SetSlingshotOffset, the slingshot part of CCar::Integrate, SetInSlingshot, GetLaunchVelocity)
local SLING_HEIGHT, SPRING, SPRING_DAMP = 3.2, 500, 0.9 -- CEnvObjectManager::CreateSlingshots; CCar::Integrate
local PITCH_MIN, PITCH_MAX, YAW_MAX = math.rad(-21), math.rad(25), math.rad(15) -- debug floats 46, 47, 48 (CDebugManager::SetDefaults)
CarSim.PULL_LENGTH = 8.4

-- p: the racing line at the start line; dir: its direction there; side: metres to the right. The starting places lie on an arc of 100
-- around a point ahead, 4 apart (debug floats 49 and 50); the player stands in the middle.
function CarSim:EnterSling(p: Vector3, dir: Vector3, side: number?)
	if side and side ~= 0 then
		local a = side / 100
		local turned = dir * math.cos(a) - UP:Cross(dir).Unit * math.sin(a)
		p, dir = p + (dir - turned) * 100, turned
	end
	local hit = self.track:Ray(p, UP * -20) or self.track:Ray(p + UP * 20, UP * -40)
	local ground = if hit then hit else p
	local right = UP:Cross(dir).Unit
	local up = dir:Cross(right).Unit
	self:Place(ground, dir, UP, 0)
	self.sling = {pos = ground + up * SLING_HEIGHT, right = right, up = up, fwd = dir.Unit, offset = ZERO, vel = ZERO}
	self:UpdateSling(0, nil)
end

-- offset: where the finger wants the kart (from PlayerInput.Pull), nil = not held, springs back
function CarSim:UpdateSling(dt: number, offset: Vector3?)
	local s = self.sling
	if offset then
		local len = offset.Magnitude
		if len > 1e-4 then
			local x, y, z = offset:Dot(s.right), offset:Dot(s.up), -offset:Dot(s.fwd)
			local pitch, yaw = math.atan2(y, sqrt(x * x + z * z)), clamp(math.atan2(x, z), -YAW_MAX, YAW_MAX)
			pitch = clamp(pitch, PITCH_MIN + (math.rad(45) - (YAW_MAX - abs(yaw))) / 4.5, PITCH_MAX)
			local flat = len * math.cos(pitch)
			offset = s.right * (flat * math.sin(yaw)) + s.up * (len * math.sin(pitch)) - s.fwd * (flat * math.cos(yaw))
		end
		local hit = self.track:Ray(s.pos + offset + s.up * 3.6, s.up * -4) -- keep the kart above the road
		if hit then offset = hit - s.pos + s.up * 0.4 end
		s.offset, s.vel = offset, ZERO
	else
		self.accum = min(self.accum + dt, 0.1)
		while self.accum >= STEP do
			self.accum -= STEP
			s.vel = (s.vel - s.offset * (SPRING * STEP)) * SPRING_DAMP
			s.offset += s.vel * STEP
		end
	end
	self.pos = s.pos + s.offset
	self.pull = min(s.offset.Magnitude / CarSim.PULL_LENGTH, 1)
	-- the further it is pulled, the more the kart points where it will fly
	local aim = s.fwd
	if s.offset.Magnitude > 0.1 then aim = s.fwd:Lerp(-s.offset.Unit, min((s.offset:Dot(s.offset) - 0.01) / 70.56, 1)).Unit end
	local r = s.up:Cross(aim).Unit
	self:setRotation(r, aim:Cross(r), aim)
	self.lastPos, self.lastRot = self.pos, self.rot
end

-- Turn around `turns` times within `time` seconds, fast at first (CCar::Spin360)
function CarSim:Spin(turns: number, time: number) self.spin = {turns = turns, time = time, left = time} end

-- power: 0..1 from the pull curve; force: less after a false start
function CarSim:LaunchVelocity(power: number, force: number?): Vector3
	local s = self.sling
	local dir = if s.offset.Magnitude > 0.001 then -s.offset.Unit else ZERO
	local v = dir * ((30 + 20 * power + (1 - power) * 7) * (force or 1))
	local rise = v:Dot(s.up)
	return if rise < 5 then v + s.up * (5 - rise) else v
end
function CarSim:Launch(power: number, force: number?)
	local v = self:LaunchVelocity(power, force)
	self.vel, self.ang, self.sling, self.pull, self.accum, self.airTime = v, ZERO, nil, 0, 0, 0
	self.speed, self.signed = v.Magnitude, v:Dot(self.fwd)
	for _, w in self.wheels do w.spin = self.signed end
	self:frame(0)
end

-- Position and axes between the last two steps, for drawing
function CarSim:View()
	local k = if self.sling then 1 else clamp(self.accum / STEP, 0, 1)
	local pos = if self.lastPos then self.lastPos:Lerp(self.pos, k) else self.pos
	local rot = if self.lastRot then self.lastRot:Lerp(self.rot, k) else self.rot
	return {behind = self.camBehind, spinning = self.spin ~= nil, pos = pos, right = rot.XVector, up = rot.YVector, fwd = rot.ZVector, vel = self.vel, speed = self.speed, com = self.com, pull = self.pull or 0}
end

-- Frame once per rendered frame, then Step as often as fits (a race steps all its karts together)
function CarSim:Frame(dt: number, steer: number, brake: number)
	self.steerInput, self.brake = steer, brake
	self:frame(dt)
end
function CarSim:Step()
	self.lastPos, self.lastRot = self.pos, self.rot
	self:car()
	self:forces()
	self:walls()
	self:move()
	self:unsink()
end

-- One kart on its own
function CarSim:Update(dt: number, steer: number, brake: number)
	dt = min(dt, 0.1)
	self:Frame(dt, steer, brake)
	self.accum += dt
	while self.accum >= STEP do
		self.accum -= STEP
		self:Step()
	end
end

-- Two karts touching. Response: 1.8.7 CXGSRigidBody::DoObjectCollisionResponse. Contact points: the corners of each hull inside the other (ours).
local OBJ_TURN = T.Car.Player_Car_CollisionInertiaScale
-- Two convex bodies (pos, rot, hull, hullPlanes, hullReach): how deep they are in each other, the direction from b to a, the place
function CarSim.Contact(a, b): (number?, Vector3?, Vector3?)
	local function corners(c)
		local out = table.create(#c.hull)
		for i, v in c.hull do out[i] = c.pos + c.rot:VectorToWorldSpace(v) end
		return out
	end
	local ca, cb = corners(a), corners(b)
	local best, normal = math.huge, nil
	for _, pair in {{a, cb, 1}, {b, ca, -1}} do
		local own, others, sign = pair[1], pair[2], pair[3]
		for _, p in own.hullPlanes do
			local n = own.rot:VectorToWorldSpace(p.n)
			local d, low = p.d + n:Dot(own.pos), math.huge
			for _, c in others do low = min(low, n:Dot(c)) end
			if low >= d then return nil end
			if d - low < best then best, normal = d - low, n * -sign end -- points from b towards a
		end
	end
	local sum, n = ZERO, 0
	for _, pair in {{a, cb}, {b, ca}} do
		local own = pair[1]
		for _, c in pair[2] do
			local l, inside = own.rot:VectorToObjectSpace(c - own.pos), true
			for _, p in own.hullPlanes do if p.n:Dot(l) > p.d then inside = false break end end
			if inside then sum += c n += 1 end
		end
	end
	return best, normal, if n > 0 then sum / n else (a.pos + b.pos) / 2
end

function CarSim.Collide(a, b)
	if a.ghost > 0 or b.ghost > 0 then return false end -- just put back on the track
	local gap = b.pos - a.pos
	if gap:Dot(gap) > (a.hullReach + b.hullReach) ^ 2 then return false end
	local best, normal, at = CarSim.Contact(a, b)
	if not best then return false end
	a.sinceBump, b.sinceBump, a.hitter, b.hitter = 0, 0, b, a
	local ra, rb = at - a.pos, at - b.pos
	local v = (a.vel + a.ang:Cross(ra)) - (b.vel + b.ang:Cross(rb))
	local vn = v:Dot(normal)
	local want = min(best, 0.2) * 50 - 1.05 * 1.05 * vn
	if want <= 0 then return true end
	local j = want / (a.invMass + b.invMass + normal:Dot((ra:Cross(normal) * a.invAng):Cross(ra)) + normal:Dot((rb:Cross(normal) * b.invAng):Cross(rb)))
	local imp, slide = normal * j, v - normal * vn
	if slide.Magnitude > 0.02 and vn < 0 then imp -= slide.Unit * (j * CAR_FRICTION * 0.3) end
	a.vel += imp * a.invMass a.ang += ra:Cross(imp) * (a.invAng * OBJ_TURN)
	b.vel -= imp * b.invMass b.ang -= rb:Cross(imp) * (b.invAng * OBJ_TURN)
	if a.damage then a.damage:Hit(a, imp * a.invMass, at) end
	if b.damage then b.damage:Hit(b, imp * -b.invMass, at) end
	return true
end

return CarSim
