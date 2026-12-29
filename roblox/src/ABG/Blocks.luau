--!native
-- Things on the road that can be pushed and broken: glass, wood and stone blocks, TNT, the bombs and bubbles of champions (CSmackable, CSmackableManager of 1.8.7).
-- V18: masses, strengths, drag, the shapes of the structures, breaking when the hits of one step pass the strength, the TNT's push.
-- Ours (DERIVED): how loose blocks fall and roll (the original has a full rigid body engine), and that they do not hit walls.
local CarSim = require(script.Parent.CarSim)
local TrackCollision = require(script.Parent.TrackCollision)
local T = require(script.Parent.Data.Tweakables)
local STEP = CarSim.STEP
local G = Vector3.new(0, -9.8 * T.Gameplay.Gravity_Scale, 0)
local ZERO, UP = Vector3.zero, Vector3.yAxis
local BOUNCE, HIT_BOUNCE = 1.2, 1.05 * 1.05 -- on the road (ours); against karts and each other as for karts
local LEAST = 10 -- a blast pushes with its strength divided by the distance (at least 2), only where the square of that is above 10

local Blocks = {}
Blocks.__index = Blocks

-- half size, mass, strength, friction, drag, radius of the model
local function kind(x, y, z, mass, strength, friction, drag, radius)
	local half, corners = Vector3.new(x, y, z), {}
	for _, i in {-1, 1} do for _, j in {-1, 1} do for _, k in {-1, 1} do table.insert(corners, Vector3.new(x * i, y * j, z * k)) end end end
	return {half = half, hull = corners, hullPlanes = TrackCollision.HullPlanes(corners), hullReach = half.Magnitude, mass = mass, strength = strength, friction = friction, drag = drag,
		invMass = 1 / mass, invAng = 1 / (mass * (2 * radius) ^ 2 * 2 / 12)}
end
local KINDS = {
	glass2 = kind(1, 1, 1, 25, 96, 0.2, 1, 1.754), glass6 = kind(3, 1, 1, 75, 288, 0.2, 3, 3.353), glass4 = kind(2, 2, 1, 100, 384, 0.2, 4, 3.027),
	wood2 = kind(1, 1, 1, 50, 384, 0.7, 1, 1.737), wood6 = kind(3, 1, 1, 150, 1152, 0.7, 3, 3.326), wood4 = kind(2, 2, 1, 200, 1536, 0.7, 4, 3.012),
	stone2 = kind(1, 1, 1, 75, 576, 0.4, 1, 1.752), stone6 = kind(3, 1, 1, 225, 1728, 0.4, 3, 3.307), stone4 = kind(2, 2, 1, 300, 2304, 0.4, 4, 3.004),
	tnt = kind(1.5, 1.5, 1.5, 84.375, 240, 0.7, 0, 2.574),
	bomb = kind(0.412, 0.412, 0.412, 80, 60, 0.7, 0, 1.058),
	bubble = kind(1.507, 1.507, 1.507, 25, 6, 0.7, 0, 4.38),
}
for _, k in {"post_blue_left", "post_blue_right", "post_red_left", "post_red_right"} do KINDS[k] = kind(0.5, 4.6, 0.5, 25, 96, 0.7, 0, 5) end
KINDS.j_tnt = kind(1.485, 1.485, 1.485, 80, 900, 0.7, 0, 2.574)
KINDS.j_tnt.blast, KINDS.j_tnt.dropped = 80, true
KINDS.tnt.blast, KINDS.bomb.blast, KINDS.bubble.blast = 90, 40, 90
-- thrown by the birds (Powers): Matilda's egg and the Moustache Pig's dynamite
KINDS.egg, KINDS.stick = kind(0.59, 0.72, 0.59, 60, 40, 0.7, 0, 1.1), kind(0.4, 0.43, 0.73, 60, 40, 0.7, 0, 0.94)
KINDS.egg.blast, KINDS.stick.blast = 120, 40 -- 600 and 200 there, against 300 for Bomb, whose 60 is known
-- the champions' things (Boss)
KINDS.rock = kind(1.8, 1.35, 1.6, 400, 1e9, 0.8, 0, 2.8)
KINDS.minion, KINDS.rocket, KINDS.boomerang = kind(0.75, 0.63, 0.68, 40, 1e9, 0.7, 0, 1.2), kind(0.27, 0.24, 0.49, 30, 20, 0.5, 0, 0.7), kind(0.86, 0.1, 0.36, 10, 1e9, 0.5, 0, 0.95)
KINDS.rocket.blast = 60
for _, k in {"crate_coins", "crate_tnt", "crate_boost"} do KINDS[k] = kind(1.43, 1.43, 1.43, 40, 10, 0.7, 0, 2.5) end
KINDS.crate_tnt.blast = 90
KINDS.bubble.playerOnly = true -- only the player's hits count
for name, r in {bomb = 0.714, bubble = 2.61} do -- balls: the corners of a cube and a tip over each of its faces
	local b = KINDS[name]
	for _, t in {Vector3.xAxis, Vector3.yAxis, Vector3.zAxis} do table.insert(b.hull, t * r) table.insert(b.hull, t * -r) end
	b.hullPlanes, b.hullReach, b.ball = TrackCollision.HullPlanes(b.hull), r, r
end
Blocks.Kinds = KINDS
-- CEventDefinitionManager::LayoutStructure: size, across, up; "end" = standing on its end
local SHAPES = {
	smallblock = {{2, 0, 0}}, longblock = {{6, 0, 0}}, bigblock = {{4, 0, 1}}, upright = {{6, -1, 2, "end"}},
	smallsquare4 = {{2, 1, 0}, {2, -1, 0}, {2, 1, 2}, {2, -1, 2}},
	smalltriangle = {{2, -1, 0}, {2, 1, 0}, {2, 0, 2}},
	triangle = {{6, 0, 0}, {2, -1, 2}, {2, 1, 2}, {2, 0, 4}},
	smalltower1 = {{2, 0, 0}, {2, 0.5, 2}},
	smalltower2 = {{2, 0, 0}, {2, 0.5, 2}, {2, 0, 4}},
	tower = {{2, 0, 0}, {2, 0.5, 2}, {6, 0.5, 4}},
	longtower = {{6, 0, 0}, {6, 0.5, 2}, {6, 0, 4}},
	arch1 = {{2, 2, 0}, {2, -2, 0}, {2, 1.5, 2}, {2, -1.5, 2}, {6, 0, 4}},
	arch2 = {{2, -5, 0}, {2, 0, 0}, {2, 5, 0}, {2, -4.5, 2}, {2, 0, 2}, {2, 4.5, 2}, {6, -3, 4}, {6, 3, 4}},
}
-- a material that is not given is drawn by lot: shares of glass, wood, stone out of 100 for every tenth of the difficulty
local LOT = {{100, 0, 0}, {100, 0, 0}, {50, 50, 0}, {50, 50, 0}, {30, 70, 0}, {30, 70, 0}, {45, 45, 10}, {45, 45, 10}, {35, 35, 30}, {35, 35, 30}, {10, 40, 50}}

function Blocks.new(track, difficulty: number, rng: Random)
	return setmetatable({track = track, rng = rng, lot = LOT[math.clamp(math.floor(difficulty * 10), 0, 10) + 1], list = {}, groups = {}, awake = {}, events = {}, news = {}}, Blocks)
end

local function add(self, group, name: string, pos: Vector3, rot: CFrame)
	local K = KINDS[name]
	local b = setmetatable({kind = name, group = group, pos = pos, rot = rot, vel = ZERO, ang = ZERO, active = true, asleep = true, damage = 0, still = 0, id = #self.list + 1}, {__index = K})
	table.insert(self.list, b)
	table.insert(group.list, b)
	group.radius = math.max(group.radius, (pos - group.pos).Magnitude + K.hullReach)
	return b
end

-- pos: on the road; right, up, fwd: the axes there
function Blocks:Structure(shape: string, material: string?, pos: Vector3, right: Vector3, up: Vector3, fwd: Vector3)
	local S = SHAPES[shape]
	if not S then return end -- the event files also name shapes that do not exist; the game leaves them out too
	local group = {pos = pos + up * 3, radius = 0, list = {}}
	local rot = CFrame.fromMatrix(ZERO, right, up, fwd)
	for _, p in S do
		local m = material
		if not m or not KINDS[m .. "2"] then
			local n = self.rng:NextInteger(1, 100)
			m = if n <= self.lot[1] then "glass" elseif n <= self.lot[1] + self.lot[2] then "wood" else "stone"
		end
		add(self, group, m .. p[1], pos + right * p[2] + up * (p[3] + 1), if p[4] then rot * CFrame.Angles(0, 0, math.pi / 2) else rot)
	end
	-- what stands on what: a block falls when one below it is gone
	for _, b in group.list do
		b.on = {}
		for _, o in group.list do
			local d = rot:VectorToObjectSpace(b.pos - o.pos)
			if o ~= b and d.Y > 0.5 and d.Y < b.half.Y + o.half.Y + 0.1 and math.abs(d.X) < b.half.X + o.half.X - 0.05 then table.insert(b.on, o) end
		end
	end
	table.insert(self.groups, group)
end

function Blocks:Tnt(pos: Vector3, right: Vector3, up: Vector3, fwd: Vector3)
	local group = {pos = pos + up * 1.5, radius = 0, list = {}}
	add(self, group, "tnt", pos + up * 1.5, CFrame.fromMatrix(ZERO, right, up, fwd)).on = {}
	table.insert(self.groups, group)
	return group.list[1]
end

-- a post of a slalom gate; pos: its middle
function Blocks:Post(name: string, pos: Vector3, right: Vector3, up: Vector3, fwd: Vector3)
	local group = {pos = pos, radius = 0, list = {}}
	add(self, group, name, pos, CFrame.fromMatrix(ZERO, right, up, fwd)).on = {}
	table.insert(self.groups, group)
end
-- a box of TNT that falls on the road (CGameModeSlalom::Update)
function Blocks:Box(pos: Vector3, right: Vector3, up: Vector3, fwd: Vector3)
	local group = {pos = pos, radius = 0, list = {}}
	local b = add(self, group, "j_tnt", pos, CFrame.fromMatrix(ZERO, right, up, fwd))
	b.on = {}
	table.insert(self.groups, group)
	self:wake(b)
	table.insert(self.news, {"drop", b})
	return b
end

-- A champion's bomb or bubble. It hangs behind its owner (held) until he lets it go, grows from `scale` to full size, and bursts after `life` seconds.
function Blocks:Drop(name: string, owner, life: number, scale: number, scaleTime: number)
	local group = {pos = owner.car.pos, radius = 0, list = {}}
	local b = add(self, group, name, owner.car.pos, CFrame.identity)
	b.on, b.owner, b.held, b.life, b.asleep = {}, owner, true, life, false
	b.scale, b.grow = scale, (1 - scale) / scaleTime
	table.insert(self.groups, group)
	table.insert(self.awake, b)
	table.insert(self.news, {"drop", b})
	return b
end

function Blocks:wake(b)
	if not b.asleep then return end
	b.asleep, b.still = false, 0
	table.insert(self.awake, b)
end

-- a hits b (CXGSRigidBody::DoObjectCollisionResponse); fixed: b does not give way
local function respond(a, b, depth: number, normal: Vector3, at: Vector3, turnA: number, fixed: boolean): number
	local ra, rb = at - a.pos, at - b.pos
	local v = (a.vel + a.ang:Cross(ra)) - (b.vel + b.ang:Cross(rb))
	local vn = v:Dot(normal)
	local want = math.min(depth, 0.2) * 50 - HIT_BOUNCE * vn
	if want <= 0 then return 0 end
	local mb, ib = if fixed then 0 else b.invMass, if fixed then 0 else b.invAng
	local j = want / (a.invMass + mb + normal:Dot((ra:Cross(normal) * a.invAng):Cross(ra)) + normal:Dot((rb:Cross(normal) * ib):Cross(rb)))
	local imp, slide = normal * j, v - normal * vn
	if slide.Magnitude > 0.02 and vn < 0 then imp -= slide.Unit * (j * 0.5 * b.friction) end
	a.vel += imp * a.invMass
	a.ang += ra:Cross(imp) * (a.invAng * turnA)
	b.vel -= imp * mb
	b.ang -= rb:Cross(imp) * ib
	return if vn < -1 then j else 0
end

function Blocks:kart(k, b)
	local car = k.car
	if b.owner == k or (b.playerOnly and k.ai) then return end
	if (car.pos - b.pos).Magnitude > car.hullReach + b.hullReach then return end
	local depth, normal, at = CarSim.Contact(car, b)
	if not depth then return end
	local before = car.vel
	b.damage += respond(car, b, depth, normal, at, T.Car.Player_Car_CollisionInertiaScale, false)
	if car.damage then car.damage:Hit(car, car.vel - before, at) end
	b.by = k.id
	self:wake(b)
end

function Blocks:explode(b, karts)
	local function push(pos: Vector3): Vector3?
		local d = pos - b.pos
		local f = d * (b.blast / math.max(d:Dot(d), 4))
		return if f:Dot(f) > LEAST then f else nil
	end
	for _, k in karts do
		local f = k.launched and k.car.ghost <= 0 and not k.car.shield and not k.car.safe and k ~= (b.power and b.owner) and push(k.car.pos)
		if f then
			k.car.vel += f
			if k.car.damage then k.car.damage:Push(f) end
		end
	end
	for _, o in self.list do
		local f = o.active and o ~= b and push(o.pos)
		if f then self:wake(o) o.vel += f end
	end
	table.insert(self.events, {"boom", b})
end

local BALL = {ZERO} -- a ball touches the road in one place
function Blocks:loose(b)
	-- the road below, looked up every third step
	b.look = (b.look or b.id % 3) - 1
	if b.look < 0 then
		b.look = 2
		b.roadAt, b.roadUp = self.track:Ray(b.pos + UP, UP * -12)
	end
	b.vel += G * STEP - b.vel * (b.vel.Magnitude * b.drag * STEP * b.invMass)
	if b.roadAt then
		local n, sum, deep, count = b.roadUp, ZERO, 0, 0
		for _, c in if b.ball then BALL else b.hull do
			local p = if b.ball then b.pos - n * b.ball else b.pos + b.rot:VectorToWorldSpace(c)
			local d = n:Dot(b.roadAt - p)
			if d > 0 then sum += p count += 1 deep = math.max(deep, d) end
		end
		if count > 0 then
			local r = sum / count - b.pos
			local v = b.vel + b.ang:Cross(r)
			local vn = v:Dot(n)
			if vn < -2.5 and #self.news < 40 then -- heard (RaceSound): at most three times a second
				local now = os.clock()
				if now - (b.rang or 0) > 0.33 then b.rang = now table.insert(self.news, {"bounce", b, -vn}) end
			end
			local want = math.min(deep, 0.2) * 20 - BOUNCE * vn
			if want > 0 then
				local j = want / (b.invMass + n:Dot((r:Cross(n) * b.invAng):Cross(r)))
				local slide = v - n * vn
				local imp = n * j
				if slide.Magnitude > 0.05 then imp -= slide.Unit * math.min(j * b.friction, slide.Magnitude / b.invMass * 0.5) end
				b.vel += imp * b.invMass
				b.ang = (b.ang + r:Cross(imp) * b.invAng) * 0.98
				if vn < (if b.dropped then -20 else -1) and not b.playerOnly then b.damage += j end -- (DERIVED: falling TNT survives its landing)
			end
		end
	end
	local spin = b.ang.Magnitude
	if spin > 0.01 then b.rot = CFrame.fromAxisAngle(b.ang / spin, spin * STEP) * b.rot end
	b.pos += b.vel * STEP
	b.still = if b.vel.Magnitude < 0.8 and spin < 0.8 then b.still + STEP else 0
end

function Blocks:Step(karts)
	if #self.list == 0 then return end
	for _, k in karts do
		local car = k.car
		if k.launched and car.ghost <= 0 then
			for _, g in self.groups do
				if (car.pos - g.pos).Magnitude < g.radius + car.hullReach then
					for _, b in g.list do if b.active and b.asleep then self:kart(k, b) end end
				end
			end
			for i = 1, #self.awake do if self.awake[i].active then self:kart(k, self.awake[i]) end end
		end
	end
	if #self.awake == 0 then return end
	for i = 1, #self.awake do
		local b = self.awake[i]
		if b.scale and b.scale < 1 then b.scale = math.min(b.scale + b.grow * STEP, 1) end
		if b.life then
			b.life -= STEP
			if b.life <= 0 then b.damage = math.huge end
		end
		if b.active and not b.held then
			self:loose(b)
			for _, o in b.group.list do -- the others of the same structure
				if o ~= b and o.active and (o.asleep or o.id > b.id) and (o.pos - b.pos).Magnitude < b.hullReach + o.hullReach then
					local depth, normal, at = CarSim.Contact(b, o)
					if depth then
						local hard = o.asleep and (b.vel - o.vel):Dot(normal) > -3
						local j = respond(b, o, depth, normal, at, 1, hard)
						b.damage += j
						if not hard then o.damage += j self:wake(o) end
					end
				end
			end
		end
	end
	-- too much at once: it breaks
	local kept = table.create(#self.awake)
	for i = 1, #self.awake do
		local b = self.awake[i]
		if b.active and b.damage > b.strength then
			b.active = false
			if b.blast then self:explode(b, karts) else table.insert(self.events, {"smash", b}) end
		elseif b.active and b.pos.Y < self.track.lowest then b.active = false end
		b.damage = 0
		if b.active then
			if b.still > 0.5 and not b.life then
				b.asleep, b.vel, b.ang, b.moved = true, ZERO, ZERO, true
				b.group.radius = math.max(b.group.radius, (b.pos - b.group.pos).Magnitude + b.hullReach) -- it may have rolled away
			else table.insert(kept, b) end
		end
	end
	for i = #self.awake, 1, -1 do -- woken by an explosion just now
		local b = self.awake[i]
		if b.active and not b.asleep and not table.find(kept, b) then table.insert(kept, b) end
	end
	self.awake = kept
	-- nothing below any more
	for i = 1, #kept do
		for _, o in kept[i].group.list do if o.active and o.asleep and not o.moved and table.find(o.on, kept[i]) then self:wake(o) end end
	end
	for _, e in self.events do
		for _, o in e[2].group.list do if o.active and o.asleep and not o.moved and table.find(o.on, e[2]) then self:wake(o) end end
	end
end

return Blocks
