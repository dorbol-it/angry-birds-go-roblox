--!native
-- The original computer driver, read from 1.8.7: CRaceAI::CalcTargetSpeed, Process, AvoidCollisions (with _EvaluateCost) and AimAtPoint.
-- Set-up values: CGameModeManager::InitialiseCars. steer: positive = right.
-- Champions also ram and use powers (Boss). Every opponent keeps to its own line (chosen in Race) and makes for the hotspots of the event.
-- Not here yet: the powers of the other opponents (phase 6).
local Surfaces = require(script.Parent.Data.Surfaces)
local T = require(script.Parent.Data.Tweakables)
local clamp, min, max, abs, floor, sqrt = math.clamp, math.min, math.max, math.abs, math.floor, math.sqrt
local CELLS, FREE, CELL, MIDDLE = 40, 5, 0.7692308, 19
local GRAVITY = 9.8 * T.Gameplay.Gravity_Scale
local AIR_TURN, AIR_PUSH = 1.5, 0.3 -- ours, see Update: radians a second, share of the push
local THINK = 4 / 60 -- the original decides every fourth frame, each kart in its own turn

local RaceAI = {}
RaceAI.__index = RaceAI

-- Highest sensible speed at every point of a line (CRaceAI::CalcTargetSpeed): corner grip, less where a kart at 30 would leave the ground
-- behind a crest, then braking distance for what follows within 200.
local tables = setmetatable({}, {__mode = "k"})
function RaceAI.SpeedTable(path, spec)
	local grip = 0
	for _, w in spec.Wheels do grip += w.fPeakGrip / 4 end
	grip *= 5
	local known = tables[path.data] or {}
	tables[path.data] = known
	local key = `{path.name}/{grip}/{spec.m_fDownForce}/{spec.m_fMass}`
	if known[key] then return known[key] end
	local P, D, R, n = path.P, path.D, path:Radii(), #path.P
	local press = 900 * spec.m_fDownForce / spec.m_fMass
	local V = 30
	local out, cap = table.create(n, 220), table.create(n, 220)
	local function surface(i) local s = Surfaces[path.Mat[i]] return if s then s.Grip else 1 end
	local function seg(i) return if i < n then max(D[i + 1] - D[i], 1e-3) else 1 end
	local function dir(i) return (P[min(i + 1, n)] - P[min(i, n - 1)]).Unit end
	local function middle(i) return if i < n then (P[i] + P[i + 1]) / 2 else P[n] end
	local pos, vx, vz, vy, savedVy = middle(1), 0, 0, 0, 0
	local off, offPass = -1, -1
	for pass = 0, 2 do
		local i = 1
		while i <= n do
			local dt = seg(i) / V
			for _ = 1, 4 do
				local h = dt * 0.25
				vy -= GRAVITY * h
				pos += Vector3.new(vx * h, vy * h, vz * h)
			end
			local road = middle(i)
			local push = 0
			local again = off == i and offPass == pass
			local flying = pos.Y >= road.Y + 0.025 and not again
			if flying then
				local right = path.Upv[i]:Cross(dir(i)).Unit
				local side = (pos - road):Dot(right)
				if abs(side) > 2 and (side < 2 - path.Left[i] or side > path.Right[i] - 2) and cap[off] and cap[off] > V then
					-- flew off the road: no faster than this from the crest on, and try again
					cap[off] = V
					for k = off, i do cap[k], out[k] = min(cap[k], V), min(out[k], V) end
					vy, i = savedVy, off
					pos = Vector3.new(middle(off).X, -math.huge, middle(off).Z)
					continue
				end
			else
				local rise = if i < n then (P[i + 1].Y - P[i].Y) / seg(i) * V else 0
				push = GRAVITY
				if not again and rise > vy then push += (rise - vy) / dt end
				if not again then savedVy, off, offPass = vy, i, pass end
				pos, vy = road, rise
				local f = dir(i)
				vx, vz = f.X * V, f.Z * V
			end
			local v = sqrt(surface(i) * grip * clamp(push + press, 0.5, 20) * R[i])
			out[i] = if v < 30 then 30 else min(cap[i], v)
			i += 1
		end
	end
	for i = 2, n do -- brake in time
		local best, far, g = out[i] ^ 2, 0, surface(i) * grip * GRAVITY
		for k = i, n - 1 do
			far += seg(k)
			best = min(best, out[k + 1] ^ 2 + g * far)
			if far > 200 then break end
		end
		out[i - 1] = min(out[i - 1], sqrt(best))
	end
	known[key] = out
	return out
end

-- skill 0..1; catchup: helped or held back depending on the player; strength of that, 0..1
function RaceAI.new(kart, path, skill: number, catchup: boolean, strength: number, rng: Random, track: string?)
	local self = setmetatable({kart = kart, path = path, prefer = path, rng = rng, base = skill, skill = clamp(skill + rng:NextNumber(-0.02, 0.02), 0, 1), catchup = catchup, strength = strength}, RaceAI)
	self.snow = string.find(tostring(track), "theme006") ~= nil -- in Sub Zero they do not push in the air and look further ahead (CRaceAI::Process, episode 4)
	self.speeds = RaceAI.SpeedTable(path, kart.car.spec)
	self.cell, self.count, self.band, self.hit, self.lastSteer, self.stuck = -1, 0, 0, 0, 0, 0
	self.wait, self.lateral, self.near, self.target = (kart.id % 4) / 60, 0, 8, 0
	self.slingSide, self.slingUp, self.slingPull = rng:NextNumber(-0.25, 0.25), rng:NextNumber(-1.2, 0.5), (self.skill * 0.2 + 1) * 8.4
	local lo, hi, r = T.Gameplay.AISlingshotMinDelay, T.Gameplay.AISlingshotMaxDelay, T.Gameplay.AISlingshotMaxRandomOffset
	self.slingDelay = clamp(hi + (lo - hi) * self.skill + rng:NextNumber(-r, r), lo, hi)
	return self
end

-- Pull back as soon as the player touches the slingshot; let go shortly after "go". Returns true when the kart flies.
function RaceAI:Sling(dt: number, go: boolean): boolean
	local s = self.kart.car.sling
	local target = s.right * self.slingSide - s.fwd * self.slingPull + s.up * self.slingUp
	self.kart.car:UpdateSling(dt, s.offset + (target - s.offset) * min(dt * 3.5, 1))
	if not go then return false end
	self.slingDelay -= dt
	return self.slingDelay < 0
end

-- Steer towards a point (CRaceAI::AimAtPoint)
function RaceAI:aim(target: Vector3, sharp: number?): number
	local car = self.kart.car
	if car.spec.m_fAirborneSteerScale > 0 and car.airTime > 0.2 then -- a flying kart in the air: only sideways on the road counts, not how far below it is
		local dir, d = self.kart.ldir, target - car.pos
		local n = dir:Cross(Vector3.yAxis:Cross(dir)).Unit
		d -= n * d:Dot(n)
		local f, l = d:Dot(car.fwd), d:Dot(car.right)
		local a = if f > 1e-5 then math.atan(l / f) elseif l <= 0 then -math.pi / 2 else math.pi / 2
		if a * car.rot:VectorToObjectSpace(car.ang).Y > 0 then a *= if car.up.Y >= 0 then 2 * (car.up.Y - 0.5) else -1 end
		return clamp(a * 3, -1, 1) * (if sharp and sharp < 1 then sharp else 1)
	end
	local d = target - (car.pos + car.fwd * car.wheels[1].attach.Z)
	local f, l = d:Dot(car.fwd), d:Dot(car.right)
	local a = if f > 1e-5 then math.atan(l / f) elseif l <= 0 then -math.pi / 2 else math.pi / 2
	local yaw = car.rot:VectorToObjectSpace(car.ang).Y
	if a * yaw > 0 then a /= max(abs(yaw) - 2.2, 0) + 1 end
	return clamp((2 * a * car.speed / car.spec.m_fSteeringSpeedScale - yaw) * (sharp or 0.7), -1, 1)
end

-- Where the solid items of the event stand along a line; the same for every kart
local function obstacles(race, path)
	race.obstacles = race.obstacles or {}
	if race.obstacles[path] then return race.obstacles[path] end
	local out, line = {}, path:Cursor()
	for _, it in race.items do
		if it.solid then
			local d = line:Track(it.pos, true)
			local at, _, up = path:At(d)
			local h = (it.pos - at):Dot(up)
			local lateral = path:Lateral(it.pos, d)
			local l, r = path:MinWidths(d, d) -- with several roads: only what stands on this one
			if h < 1.5 and h + 16 > -1 and (#race.lines < 2 or (lateral > -l - 3 and lateral < r + 3)) then table.insert(out, {item = it, dist = d, lateral = lateral, radius = it.radius - 2}) end
		end
	end
	race.obstacles[path] = out
	return out
end

local function cellOf(l: number): number return clamp(floor((l + 15) * 1.3), 0, CELLS - 1) end
-- half the room a kart takes across the road, depending on how it is turned
local function room(car, along: number): number return car.halfLength + (car.halfWidth - car.halfLength) * abs(along) end

-- Choose where across the road to drive: 40 lanes, each with the time until something is hit there (CRaceAI::AvoidCollisions)
function RaceAI:avoid(race)
	local kart, path = self.kart, self.path
	local car, d = kart.car, kart.ld
	local along = car.vel:Dot(kart.ldir)
	local main = path == race.path
	local ttc = table.create(CELLS, math.huge)
	local function block(l: number, half: number, t: number)
		for c = cellOf(l - half), cellOf(l + half) do if ttc[c + 1] > t then ttc[c + 1] = t end end
	end
	-- the other karts: where they will be when this one gets there
	local toRight, toLeft = CELLS, CELLS
	for _, o in race.karts do
		if o ~= kart and o.launched then
			local oc = o.car
			local rel = oc.pos - car.pos
			local apart = o.lane ~= kart.lane and abs(kart.llat + rel:Dot(kart.lside)) > 20 -- on another road
			if rel.Magnitude < 200 and abs(rel.Y) < 4 and rel:Dot(car.fwd) > -15 and not apart then
				local long, both = o.dist - kart.dist, car.halfLength + oc.halfLength
				local gap = long - both
				if gap >= -both then
					gap = max(gap, 0)
					local closing = along - oc.vel:Dot(o.dir)
					local t = if closing > 0 then min(gap / closing, FREE) else FREE
					local t2 = if closing + 1 > 0 then min(gap / (closing + 1), FREE) else FREE
					local l = clamp(if main then o.lateral + oc.vel:Dot(o.side) * t else kart.llat + rel:Dot(kart.lside) + (oc.vel - kart.ldir * oc.vel:Dot(kart.ldir)):Dot(kart.lside) * t, -15, 15)
					block(l, car.halfWidth + room(oc, oc.fwd:Dot(if main then o.dir else kart.ldir)), t2)
				end
				if abs(long) < both + 1 then -- beside this one: do not move into it
					local across = rel:Dot(car.right)
					local free = floor((abs(across) - room(oc, oc.fwd:Dot(car.fwd)) - car.halfWidth - 0.5) * 1.3) - 1
					if across > 0 then toRight = min(toRight, free) else toLeft = min(toLeft, free) end
				end
			end
		end
	end
	for _, o in obstacles(race, path) do
		if o.item.active and (o.item.pos - car.pos).Magnitude < 200 then
			local gap, both = o.dist - d, car.halfLength + o.radius
			if gap >= -both and along + 1 > 0 then block(o.lateral, car.halfWidth + 1 + o.radius, min(max(gap - both, 0) / (along + 1), FREE)) end
		end
	end
	-- the lanes that are road all the way for the next 50
	local left, right = path:MinWidths(d, d + 50)
	local half = room(car, car.fwd:Dot(kart.ldir))
	local a, b = max(half - left, -20), min(right - half, 20)
	a, b = if a <= 0 then a + 1 else 1, if b >= 0 then b - 1 else -1
	local lo, hi = MIDDLE, MIDDLE
	if a <= b then lo, hi = cellOf(a), cellOf(b) end
	local cur = clamp(clamp(floor((kart.llat + 15) * CELLS / 30), 0, CELLS - 1), lo, hi)
	local prev = clamp(self.cell, lo, hi)
	-- longer free is better; a little towards the middle of the line (more so later in the race) and towards the last choice
	local line = 0.07 * min(race.clock / 5, 1) * CELL
	local function t(c) return min(ttc[clamp(c, 0, CELLS - 1) + 1], FREE) end
	local function cost(c) return -(t(c) * 0.5 + t(c - 1) * 0.25 + t(c + 1) * 0.25) + line * abs(c - MIDDLE) + 0.05 * CELL * abs(c - prev) end
	local best, bestCost = cur, cost(cur)
	for k = 1, CELLS - 1 do
		if k <= toRight and cur + k <= hi then
			local v = cost(cur + k)
			if v < bestCost then best, bestCost = cur + k, v end
		end
		if k <= toLeft and cur - k >= lo then
			local v = cost(cur - k)
			if v < bestCost then best, bestCost = cur - k, v end
		end
	end
	if car:WheelsDown() == 0 then best = (cur + best) // 2 end
	self.cell, self.lateral = best, (best + 0.5) * CELL - 15
	self.count += 1
	if self.count > 75 then
		self.count = 0
		if best > MIDDLE then self.cell = best - 1 elseif best < MIDDLE then self.cell = best + 1 end
	end
	local soonest = FREE
	for c = min(cur, best), max(cur, best) do soonest = min(soonest, t(c)) end
	self.near = min(self.near, if soonest < 1 then 4 else max(car.speed * soonest, 4))
end

function RaceAI:think(race)
	local kart, path = self.kart, self.path
	local car, d = kart.car, kart.ld
	local i = path:Seg(d)
	local k = clamp((d - path.D[i]) / max(path.D[i + 1] - path.D[i], 1e-6), 0, 1)
	self.target = (self.speeds[i] + (self.speeds[i + 1] - self.speeds[i]) * k) * clamp((100 - abs(kart.llat)) * 0.01, 0.5, 1)
	local look = if self.snow then min(car.speed * 0.6 + 3, 50) else min(car.vel:Dot(kart.ldir) * 0.5 + 2, 40)
	local l, r = path:MinWidths(d, d + max(look, 0))
	look *= clamp(min(l, r) * 0.08 + 0.5, 0.6, 1)
	self.near = clamp(look, if race.clock < 4 then 26 - race.clock * 4 else 10, 120)
	if self.rng:NextInteger(0, 1000) == 0 then self.skill = clamp(self.base + self.rng:NextNumber(-0.02, 0.02), 0, 1) car.grip = 1 + 0.5 * self.skill end
	self:avoid(race)
end

-- Tracks with several roads (CRaceAI::Process): an opponent that has ended up on another road follows that one, and goes back to the line it prefers
-- where both run together. (The original waits 1.7 s off the road first; ours looks which line is nearer, as for the player.)
function RaceAI:lines(dt: number, race)
	local kart = self.kart
	local p = kart.car.pos
	self.look = (self.look or 0) - dt
	if self.look > 0 then return end
	self.look = 0.1
	local function gap(path) local d = path:Cursor():Track(p, true) return (p - path:At(d)).Magnitude end
	local own, to = gap(self.path), nil
	if self.path ~= self.prefer then
		if abs(gap(self.prefer) - own) < 0.2 then to = self.prefer end
	elseif own > 8 then
		for _, l in race.lines do
			if l ~= self.path and gap(l) < own - 5 then to = l break end
		end
	end
	if to then
		self.path, self.speeds, kart.lane = to, RaceAI.SpeedTable(to, kart.car.spec), to
		kart.line = if to ~= race.path then to:Cursor() else nil
		kart.on = nil
		if kart.line then kart.line:Track(p, true) end
		race:Place(kart)
	end
end

-- Marks on the road that opponents make for (CRaceAI::SetHotspotTarget): only when they need not turn much, for 2 s at most, then none for 1 s
function RaceAI:hotspot(dt: number, race): number?
	local kart, h = self.kart, self.spot
	local car = kart.car
	if h then
		self.spotTime -= dt
		if self.spotTime < 0 or (h.pos - car.pos).Magnitude < 1 or kart.ld > self.spotDist then self.spot, self.spotWait = nil, 1 return nil end
		return self:aim(h.pos, 1)
	end
	self.spotWait = (self.spotWait or 0) - dt
	if self.spotWait > 0 then return nil end
	for _, q in race.hotspots do
		if not q.taken and (q.pos - car.pos).Magnitude < q.radius + 2 then
			local d = q.pos - (car.pos + car.fwd * car.wheels[1].attach.Z)
			local f = d:Dot(car.fwd)
			local a = if f > 1e-5 then abs(math.atan(d:Dot(car.right) / f)) else math.pi / 2
			if a * car.speed < 30 then
				q.taken, self.spot, self.spotTime = true, q, 2
				self.spotDist = self.path:Cursor():Track(q.pos, true)
				return self:aim(q.pos, 1)
			end
		end
	end
	return nil
end

-- One frame of driving. Returns steer, brake; also pushes the kart like the original does.
function RaceAI:Update(dt: number, race): (number, number)
	local kart = self.kart
	if #race.lines > 1 and not kart.finished then self:lines(dt, race) end
	local path = self.path
	local car, player = kart.car, race.player
	local d = kart.ld
	if #race.hotspots > 0 then
		local s = self:hotspot(dt, race)
		if s then return s, 0 end
	end
	-- keep the race close (only some opponents, and not in the first seconds after the player's launch)
	self.band = 0
	if self.catchup and player and player ~= kart and race.bandOff <= 0 then
		local t = clamp(player.dist / race.path.Total, 0, 1)
		local a = self.strength * 30 + 5
		a += ((self.strength * 100 - 105) - a) * t
		local shift, sd = a + (player.dist - kart.dist), player.car.speed - car.speed
		local f = if sd < -40 then -80 elseif sd <= 20 then sd * 2 else 40
		self.band = clamp((shift + f * max(50 - abs(shift), 0) * 0.02) * 0.02, -0.8, 0.8)
	end
	local ramming = kart.boss and kart.boss.ramming
	if ramming then -- stay beside the player
		local gap = player.dist - kart.dist
		gap += 0.3 * abs((player.car.pos - car.pos):Dot(car.right))
		local shift, sd = gap + (if gap > 0 then 20 else -20), player.car.speed - car.speed
		local f = if sd < -40 then -80 elseif sd <= 20 then sd * 2 else 40
		self.band = clamp((shift + f * max(50 - abs(shift), 0) * 0.02) * 0.02, -0.4, 0.4)
	end
	self.wait -= dt
	if self.wait <= 0 then
		self.wait = max(self.wait + THINK, 0)
		self:think(race)
	end
	-- speed
	local brake, flies = 0, car.spec.m_fAirborneSteerScale > 0
	local function push(a) car:push(car.fwd * (a * car.spec.m_fMass * dt), car.pos - car.up * 0.1) end -- CCar::ApplyAcceleration
	if car.speed >= self.target then
		brake = if abs(car.steerAngle) < 0.2 then 1 else 0.6
		if self.band < 0 then brake = min(max(brake, -self.band), 1) end
	else
		local x = (self.skill + self.band - 0.5) * 2
		if x > 0 then if car.airTime < 0.1 then push(x * 45) elseif not self.snow then push(x * (if flies then 45 * AIR_PUSH else 45)) end elseif car.signed > 30 then push(x * 30) end
		if self.band > 0 and player and player.car.speed > car.speed then push(self.band * 12.5) end
	end
	-- OURS, not in the original (whose rules are all here, but with them every opponent fell two or three times a race on the sky tracks): in the air the flight of
	-- an opponent bends towards its line, as fast as before, and it is pushed less
	if flies and car.airTime > 0.2 and self.hit <= 0 then
		local to, v = path:At(d + self.near, self.lateral) - car.pos, car.vel
		if v.X * v.X + v.Z * v.Z > 25 and to.X * v.X + to.Z * v.Z > 0 then
			local a = clamp(math.atan2(to.X * v.Z - to.Z * v.X, to.X * v.X + to.Z * v.Z), -AIR_TURN * dt, AIR_TURN * dt)
			local c, s = math.cos(a), math.sin(a)
			car.vel = Vector3.new(v.X * c + v.Z * s, v.Y, v.Z * c - v.X * s)
		end
	end
	-- steering: not for half a second after the player bumped it
	if car.sinceBump < 0.05 and car.hitter == player.car and player ~= kart and self.hit <= 0 then self.hit = 0.5 end
	self.hit -= dt
	car.limp = self.hit > 0
	if ramming then self.lastSteer = self:aim(player.car.pos, 0.8) -- Ram_Sharpness
	elseif self.hit <= 0 then self.lastSteer = self:aim((path:At(d + self.near, self.lateral))) end
	self.stuck = if car.speed < 1 then self.stuck + dt else 0
	if self.stuck > 2.5 - self.skill * 0.25 then self.stuck = 0 car.respawn = true end
	return self.lastSteer, brake
end

return RaceAI
