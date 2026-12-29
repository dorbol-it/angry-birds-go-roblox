-- Jenga (CGameModeJenga): the kart flies off the ramp into a tower. Four tries; won when no pig is left standing; points for everything that fell.
-- V18: the three towers, masses, friction, the TNT, what counts as fallen, slow motion, times, points per piece.
-- Ours (DERIVED): the pieces tumble with Roblox's own physics (the original uses its rigid bodies), and the camera during the flight.
local RunService = game:GetService("RunService")
local KartView = require(script.Parent.KartView)
local JengaSet = require(script.Parent.JengaSet)
local Towers = require(script.Parent.Data.JengaTowers)
local GRAVITY, WATER = 19.6, -8.91
local SLOW, RAMP, SLOW_FROM, CLOCK_FROM = 0.35, 0.1, 25, 10 -- slow motion from 25 in front of the tower, the clock from 10
local KINDS = { -- size, mass, friction, points
	j_stone_sq = {Vector3.new(3, 3, 3), 126.5625, 0.4, 500}, j_glass_sq = {Vector3.new(3, 3, 3), 42.1875, 0.2, 500}, j_wood_sq = {Vector3.new(3, 3, 3), 84.375, 0.7, 500},
	j_stone_h = {Vector3.new(3, 6, 3), 253.125, 0.4, 1000}, j_glass_h = {Vector3.new(3, 6, 3), 84.375, 0.2, 1000}, j_wood_h = {Vector3.new(3, 6, 3), 168.75, 0.7, 1000},
	j_stone_w = {Vector3.new(6, 3, 3), 253.125, 0.4, 1000}, j_glass_w = {Vector3.new(6, 3, 3), 84.375, 0.2, 1000}, j_wood_w = {Vector3.new(6, 3, 3), 168.75, 0.7, 1000},
	j_tnt = {Vector3.new(3, 3, 3), 84.375, 0.7, 8000}, j_pig1 = {Vector3.new(2.2, 2.6, 1.9), 50, 1, 5000}, j_pig2 = {Vector3.new(1.75, 1.85, 2), 50, 1, 5000},
}
local PIG_HP, TNT_PUSH = 600, 90
local FAR = 380 -- studs
-- Sounds (CSmackable::CollisionCallback and Update, CGameModeJenga::OnSmashedCallback). Ours: how much its speed has to change for a piece to be heard, and the pause between two of a kind
local BOUNCE, PAUSE, SPLASH = 2.5, 0.12, -7
local MADE_OF = {glass = "ice", wood = "wood", stone = "stone", pig = "minion"}

local Jenga = {}
Jenga.__index = Jenga

local function solid(p: BasePart)
	p.CanTouch, p.CanQuery, p.CastShadow, p.TopSurface, p.BottomSurface = true, false, false, Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return p
end

-- a flat triangle as two wedges
local function triangle(parent, a: Vector3, b: Vector3, c: Vector3)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then c, a = a, c elseif acd > bcd and acd > abd then a, b = b, a end
	ab, ac, bc = b - a, c - a, c - b
	if ac:Cross(ab).Magnitude < 1e-3 then return end
	local right, up, back = ac:Cross(ab).Unit, nil, bc.Unit
	up = bc:Cross(right).Unit
	local height = math.abs(ab:Dot(up))
	for i, q in {{ab, CFrame.fromMatrix((a + b) / 2, right, up, back)}, {ac, CFrame.fromMatrix((a + c) / 2, -right, up, -back)}} do
		local w = solid(Instance.new("WedgePart"))
		w.Anchored, w.Transparency, w.Size, w.CFrame, w.Parent = true, 1, Vector3.new(0.4, height, math.abs(q[1]:Dot(back))), q[2], parent
	end
end

-- find(folder, name): a mesh of Props; props: all of them; setup: 1 to 3, nil = by lot
function Jenga.new(race, S, collision, find, info, parent: Instance, props: Instance, setup: number?)
	local self = setmetatable({race = race, S = S, find = find, info = info, slow = 1, phase = "wait", pieces = {}, news = {}, heard = {}, life = 0, talk = 2}, Jenga)
	self.folder = Instance.new("Folder")
	self.folder.Name = "Jenga"
	self.folder.Parent = parent
	local slots, lo, hi = {}, nil, nil
	for _, h in race.path.data.Helpers do
		local p = Vector3.new(h[14], h[15], h[16])
		slots[h[1]] = p
		if string.find(h[1], "^trophy_helper") then lo, hi = if lo then lo:Min(p) else p, if hi then hi:Max(p) else p end
	end
	self.lo, self.hi, self.mid = lo, hi, (lo + hi) / 2 -- a piece has fallen when it does not reach into this box any more
	self.tower = Towers[setup or math.random(1, #Towers)]
	self.slots = slots
	-- the ground around it
	for k = 1, #collision.S do
		local a, b, c = collision.A[k], collision.B[k], collision.C[k]
		local most, least = a:Max(b):Max(c), a:Min(b):Min(c)
		if most.X > lo.X - 12 and least.X < hi.X + 12 and most.Z > lo.Z - 15 and least.Z < hi.Z + 42 then triangle(self.folder, S.Point(a), S.Point(b), S.Point(c)) end
	end
	local pigs, n = {}, 0 -- until the first kart comes near, the pigs of the tower are others, which move (JengaSet)
	for _, t in self.tower do
		local p = self:piece(t[2], slots[t[1]])
		if t[2] == "j_pig1" then table.insert(pigs, {slots[t[1]], "pirate1", "pirate1"})
		elseif t[2] == "j_pig2" then
			n = n % 4 + 1
			table.insert(pigs, {slots[t[1]], "pirate2", "pirate2_" .. n})
		end
		if p.pig then p.mesh.Transparency = 1 end
	end
	self.set = JengaSet.new(S, collision, props:WaitForChild("jenga"), race.path.data.Helpers, self.folder, pigs)
	self.gravity = workspace.Gravity
	return self
end

function Jenga:piece(kind: string, at: Vector3)
	local K, S = KINDS[kind], self.S
	local k = S.k
	local tall = if K[1].Y == 6 then 1.5 elseif K[4] == 5000 then (K[1].Y - 3) / 2 else 0
	local box = solid(Instance.new("Part"))
	box.Name, box.Transparency, box.Size, box.Anchored = kind, 1, (K[1] - Vector3.new(0.02, 0.02, 0.02)) * k, true
	box.CFrame = CFrame.new(S.Point(at + Vector3.new(0, tall, 0)))
	box.CustomPhysicalProperties = PhysicalProperties.new(math.max(K[2] / (box.Size.X * box.Size.Y * box.Size.Z), 0.01), K[3], 0.05)
	box.Parent = self.folder
	local mesh = self.find("modes", kind .. "1"):Clone()
	mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch, mesh.CastShadow = true, false, false, false, false
	mesh.CFrame = box.CFrame * CFrame.Angles(0, math.pi, 0)
	mesh.Parent = box
	local p = {kind = kind, box = box, mesh = mesh, size = mesh.Size, mass = K[2], points = K[4], pig = K[4] == 5000, radius = K[1].Magnitude / 2}
	table.insert(self.pieces, p)
	if kind == "j_tnt" then
		box.Touched:Connect(function(o) if o == self.kart then self:explode(p) end end)
	end
	return p
end

-- Puts the pictures of the pieces where their bodies are. Small things more than about 500 studs away are not drawn on weak devices, so from far
-- away they are drawn nearer to the camera and smaller by the same share, which looks exactly the same.
function Jenga:Show(eye: Vector3)
	local f = math.min(FAR / (self.S.Point(self.mid) - eye).Magnitude, 1)
	local resize = math.abs(f - (self.share or 1)) > 0.004 or (f == 1 and (self.share or 1) ~= 1)
	if resize then self.share = f end
	f = self.share or 1
	local parts, frames = {}, {}
	for _, p in self.pieces do
		if p.smashed then continue end
		local cf = p.box.CFrame
		if resize then p.mesh.Size = p.size * f end
		if f < 1 then cf = cf.Rotation + (eye + (cf.Position - eye) * f) end
		table.insert(parts, p.mesh)
		table.insert(frames, cf * CFrame.Angles(0, math.pi, 0))
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- every frame, also before the kart flies: cannons, their balls and the pigs beside the ramp. What happened is in self.set.news
function Jenga:Live(dt: number, eye: Vector3)
	local car = self.race.player.car
	if self.race.player.dist > JengaSet.Near and self.set:Wake() then
		for _, p in self.pieces do if p.pig and not p.smashed then p.mesh.Transparency = 0 end end
	end
	local flying = self.kart ~= nil
	self.set:Update(dt * (if flying then self.slow else 1), self.share or 1, eye, if self.race.state == "Race" then car.pos else nil, function(push: Vector3)
		if flying then self.kart.AssemblyLinearVelocity += self.S.Dir(push) * self.S.k * self.slow else car.vel += push end
	end)
end

function Jenga:gameSpot(p: Vector3): Vector3
	local o, k = self.S.Point(Vector3.zero), self.S.k
	return Vector3.new((p.X - o.X) / k, (p.Y - o.Y) / k, -(p.Z - o.Z) / k)
end

function Jenga:gone(p) p.smashed = true p.box:Destroy() end
-- something is heard or seen: {what, where in the world, how hard}
function Jenga:tell(what: string, at: Vector3, force: number?)
	if string.find(what, "^ABY") then
		if self.life - (self.heard[what] or -1) < PAUSE then return end
		self.heard[what] = self.life
	end
	table.insert(self.news, {what, at, force})
end
-- now and then one of the pigs says something (CEnvObject::Update); ours: how often. Gives its place
function Jenga:Chatter(dt: number): Vector3?
	self.talk -= dt
	if self.talk > 0 then return nil end
	self.talk = 3 + math.random() * 5
	local pigs = {}
	for _, p in self.pieces do if p.pig and not p.smashed then table.insert(pigs, p) end end
	return if #pigs > 0 then pigs[math.random(#pigs)].box.Position else nil
end

function Jenga:explode(p)
	if p.smashed then return end
	local at = p.box.Position
	self:gone(p)
	local function push(q: BasePart)
		local d = (q.Position - at) / self.S.k
		local f = d * (TNT_PUSH / math.max(d:Dot(d), 4))
		if f:Dot(f) > 10 then q.AssemblyLinearVelocity += f * self.S.k * self.slow end
	end
	for _, o in self.pieces do if not o.smashed and not o.box.Anchored then push(o.box) end end
	if self.kart then push(self.kart) end
	self.boom = at
	self:tell("ABY_breakables_tnt_smash", at)
	self:tell("ABY_breakables_tnt_debris", at)
end

-- the kart has left the ramp: from now on it is a loose body, too
function Jenga:Fly(car)
	local S = self.S
	local k = S.k
	local b = solid(Instance.new("Part"))
	b.Name, b.Transparency = "FlyingKart", 1
	b.Size = Vector3.new(car.halfWidth * 2, 0.9, car.halfLength * 2) * k
	b.CFrame = S.Frame(car.pos + car.up * 0.35, car.right, car.up, car.fwd)
	b.CustomPhysicalProperties = PhysicalProperties.new(math.min(car.spec.m_fMass / (b.Size.X * b.Size.Y * b.Size.Z), 100), 0.5, 0.1)
	b.Parent = self.folder
	b.AssemblyLinearVelocity = S.Dir(car.vel) * k
	workspace.Gravity = GRAVITY * k
	self.kart, self.car, self.phase, self.time, self.clock = b, car, "fly", 0, nil
	b.Touched:Connect(function(o) if o.Parent == self.folder and not o:IsA("WedgePart") then self.hit = true end end)
	for _, p in self.pieces do if not p.smashed then p.box.Anchored = false p.speed = nil end end
end

function Jenga:setSlow(s: number)
	local f = s / self.slow
	if f == 1 then return end
	self.slow = s
	workspace.Gravity = GRAVITY * self.S.k * s * s
	local function change(b) b.AssemblyLinearVelocity *= f b.AssemblyAngularVelocity *= f end
	for _, p in self.pieces do if not p.smashed then change(p.box) p.speed = nil end end
	if self.kart then change(self.kart) end
end

function Jenga:fallen(p): boolean
	if p.smashed then return true end
	local c = self:gameSpot(p.box.Position)
	local near = Vector3.new(math.clamp(c.X, self.lo.X, self.hi.X), math.clamp(c.Y, self.lo.Y, self.hi.Y), math.clamp(c.Z, self.lo.Z, self.hi.Z))
	return (c - near).Magnitude >= p.radius
end
function Jenga:count(): (number, number)
	local points, pigs = 0, 0
	for _, p in self.pieces do if self:fallen(p) then points += p.points elseif p.pig then pigs += 1 end end
	return points, pigs
end
function Jenga:steady(): boolean
	for _, p in self.pieces do
		if not p.smashed and not self:fallen(p) and (p.box.AssemblyLinearVelocity.Magnitude > 0.6 * self.S.k * self.slow) then return false end
	end
	return true
end

-- Every frame of the flight. Moves the race's kart with the body; returns "again" (next try), "done" or nil.
function Jenga:Update(dt: number): string?
	if self.phase ~= "fly" then return nil end
	local S, car, b = self.S, self.car, self.kart
	local k = S.k
	self.time += dt
	self.life += dt
	-- the race's own kart follows, for the picture
	local cf = b.CFrame
	local up = Vector3.new(cf.UpVector.X, cf.UpVector.Y, -cf.UpVector.Z)
	car.pos = self:gameSpot(cf.Position) - up * 0.35
	car:setRotation(Vector3.new(cf.RightVector.X, cf.RightVector.Y, -cf.RightVector.Z), up, Vector3.new(cf.LookVector.X, cf.LookVector.Y, -cf.LookVector.Z))
	car.lastPos, car.lastRot = car.pos, car.rot
	local speed = b.AssemblyLinearVelocity / (k * self.slow)
	if self.kartSpeed and (speed - self.kartSpeed).Magnitude > BOUNCE then self:tell("kart", cf.Position, (speed - self.kartSpeed).Magnitude) end
	self.kartSpeed = speed
	if car.pos.Y < SPLASH and not self.wet then
		self.wet = true
		self:tell("ABY_jenga_breakables_splash", cf.Position)
		self:tell("pop", cf.Position)
	end
	local z = car.pos.Z - self.lo.Z
	if not self.slowed and z < SLOW_FROM then self.slowed = true self.want = SLOW end
	if not self.clock and z < CLOCK_FROM then self.clock = 0 end
	if self.clock then
		self.clock += dt
		if self.clock >= 0.5 then self.want = 1 end
	end
	if self.want then
		local step = (1 - SLOW) / RAMP * dt
		self:setSlow(if self.want < self.slow then math.max(self.slow - step, self.want) else math.min(self.slow + step, self.want))
	end
	for _, p in self.pieces do
		if p.smashed then continue end
		local v = p.box.AssemblyLinearVelocity / (k * self.slow)
		if p.pig and p.speed and (v - p.speed).Magnitude * p.mass > PIG_HP then -- popped
			self:tell("pig", p.box.Position)
			self:gone(p)
			continue
		end
		if p.speed and (v - p.speed).Magnitude > BOUNCE then
			local of = MADE_OF[string.match(p.kind, "^j_(%a+)")]
			if of then self:tell("ABY_jenga_breakables_" .. of .. "_bounce", p.box.Position) end
		end
		p.speed = v
		if not p.wet and self:gameSpot(p.box.Position).Y < SPLASH then
			p.wet = true
			self:tell("ABY_jenga_breakables_splash", p.box.Position)
		end
		if self:gameSpot(p.box.Position).Y < WATER then self:gone(p) end
	end
	-- 2 s after the kart arrived and when everything rests, at the latest after 9 s; also when it missed the tower altogether
	local late = self.time > 12 or car.pos.Y < WATER - 3
	if (self.clock and ((self.clock > 2 and self:steady()) or self.clock > 9)) or (late and (not self.clock or self.clock > 2)) then
		self:setSlow(1)
		self.phase = "wait"
		local points, pigs = self:count()
		self.race.tries -= 1
		self.kart:Destroy()
		self.kart, self.slowed, self.want, self.hit, self.kartSpeed, self.wet = nil, nil, nil, nil, nil, nil
		for _, p in self.pieces do if not p.smashed then p.box.Anchored = true end end
		if pigs == 0 or self.race.tries <= 0 then
			self.race:JengaDone(points, pigs)
			return "done"
		end
		return "again"
	end
	return nil
end

function Jenga:Destroy()
	workspace.Gravity = self.gravity
	self.folder:Destroy()
end

return Jenga
