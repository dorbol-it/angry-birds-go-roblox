--!native
-- What a kart can take (CCar::IntegrateVisualDamage, CheckDetachState, AddImpactDamage of 1.8.7).
-- Every body part, and the bird, hangs on springs. A jolt that pulls harder than a part can bear adds damage; past the first limit the part hangs
-- on one point only, past the second it falls off. Hard knocks from in front and from both sides together throw the bird out as well.
-- V18: masses, stiffness, damping, limits, how the force counts (up and down only a fifth), the zones and their limit, the health share.
-- 1.8.7 has two speeds: 120 steps a second, or 60 on slow devices. Ours are the 60, and there the springs pull with half a step (1/120) while the limit
-- counts for a whole one, so a part bears twice the jolt; a fifth of the difference in speed is taken away as well.
-- Ours (DERIVED): each part is one point on its springs, parts on the side that is hit take more (the original gets
-- that from parts that turn and touch things themselves), and how a loose part swings.
local Bodywork = require(script.Parent.Data.Bodywork)
local ZERO = Vector3.zero
local STEP, DT = 1 / 60, 1 / 120
local LEAST, KNOCK_OFF, ZONE_LIMIT = 0.49, 0.3, 10
local GRAVITY = Vector3.new(0, -19.6, 0)

local Damage = {}
Damage.__index = Damage

local function v3(t): Vector3 return Vector3.new(t[1], t[2], t[3]) end

-- kart: name; model: its model module; champion: his bird sits a little less firmly
function Damage.new(kart: string, model, fragility: number, champion: boolean, rng: Random)
	local self = setmetatable({parts = {}, fragility = fragility, rng = rng, champion = champion, ramp = 0, front = 0, rear = 0, left = 0, right = 0, events = {}}, Damage)
	for name, points in model.Parts do
		local spec = Bodywork.Karts[kart] and Bodywork.Karts[kart][name]
		if spec then
			local list, mid = {}, ZERO
			for i, p in points do list[i] = v3(p) mid += list[i] / #points end
			table.insert(self.parts, {name = name, spec = spec, points = list, mid = mid, centre = v3(model.Centres["Part_" .. name .. "_1"]), damage = 0, x = ZERO, swing = ZERO, turn = ZERO})
		end
	end
	table.sort(self.parts, function(a, b) return a.name < b.name end)
	local seat = v3(model.Seat[1])
	self.pilot = {name = "pilot", spec = if champion then Bodywork.Champion else Bodywork.Bird, points = {seat, seat, seat}, mid = seat, centre = seat + Vector3.new(0, 0.4, 0), damage = 0, x = ZERO, swing = ZERO, turn = ZERO}
	table.insert(self.parts, self.pilot)
	self.byName = {}
	for _, p in self.parts do self.byName[p.name] = p end
	return self
end

-- after being put back on the track: nothing is loose, the bird is back, what fell off stays off
function Damage:Restore()
	self.ramp, self.front, self.rear, self.left, self.right = 0, 0, 0, 0, 0
	self.pilot.off = nil
	for _, p in self.parts do p.damage, p.x, p.v, p.last, p.loose, p.swing, p.turn = 0, ZERO, nil, nil, nil, ZERO, ZERO end
end

function Damage:lose(p)
	p.off = true
	table.insert(self.events, {if p == self.pilot then "wreck" else "part", p})
end

-- a blast pushes the parts just like the kart (CSmackable::ApplyExplodeForce), so it does not tear at them
function Damage:Push(change: Vector3)
	for _, p in self.parts do if p.v then p.v += change p.last += change end end
end

-- a knock at one place: how much the speed of the kart changed, and where it was hit (every place counts by itself: CCar::CollisionCallback)
function Damage:Hit(car, change: Vector3, at: Vector3)
	if self.safe then return end
	local s = (change - car.up * (0.5 * change:Dot(car.up))).Magnitude * 0.5 * self.ramp
	if s > LEAST then self:Zone(car, s - KNOCK_OFF, at) end
end
function Damage:Zone(car, amount: number, at: Vector3)
	if self.safe or car.shield or car.safe then return end
	if car.helmets then amount = require(script.Parent.Powers).Wear(car, amount) end
	amount *= self.fragility
	local d = at - car.pos
	if d:Dot(car.fwd) > 0 then self.front += amount else self.rear += amount end
	if d:Dot(car.right) > 0 then self.right += amount else self.left += amount end
	if math.min(self.front, self.left, self.right) > ZONE_LIMIT and not self.pilot.off then self:lose(self.pilot) end
end

function Damage:Step(car)
	if car:WheelsDown() > 0 then self.ramp = math.min(self.ramp + 0.5 * STEP, 1) end -- only grows on the road
	local safe = self.safe or car.shield ~= nil or car.safe or car.helmets ~= nil
	local up = car.up
	local shaken = 0
	for _, p in self.parts do
		if p.off then continue end
		local s = p.spec
		local point = car.vel + car.ang:Cross(car.rot:VectorToWorldSpace(p.mid))
		if not p.v then p.v = point end
		local jolt = point - (p.last or point)
		p.last = point
		-- before it hangs on one point the springs get softer the more it has taken (not the bird's)
		local n, k, c = if p.loose then 1 else 3, s.stiffness, s.damping
		if not p.loose and p ~= self.pilot then
			local r = math.clamp(p.damage / s.loose, 0, 1)
			k, c = k * (1 - 0.5 * r), c * (1 - 0.75 * r)
		end
		local side = 1
		if p ~= self.pilot and jolt.Magnitude > 2 then side = 1 - 0.35 * car.rot:VectorToWorldSpace(p.centre).Unit:Dot(jolt.Unit) + self.rng:NextNumber(-0.15, 0.15) end
		local hold = math.min(n * c * DT / s.mass, 1)
		local slip = point - p.v
		local force = p.x * (-n * k * DT) + slip * (n * c * DT)
		p.v += p.x * (-n * k * DT / s.mass) + slip * hold
		p.v += (point - p.v) * 0.2 + GRAVITY * STEP
		p.x += (p.v - point) * STEP
		if not safe then
			local pull = (force - up * (0.8 * force:Dot(up))).Magnitude * self.ramp * (if p == self.pilot then 2 * self.fragility else side)
			local more = math.max(pull - s.limit * STEP, 0)
			p.damage += more
			if more * 0.25 > 0.5 then shaken = math.max(shaken, more) end -- nuts and bolts fly (IntegrateVisualDamage)
		end
		if p.x.Magnitude > 0.4 then p.x = p.x.Unit * 0.4 end
		if p.loose then -- swings on its last point
			local arm = p.centre - p.points[p.loose]
			local kick = car.rot:VectorToObjectSpace(-jolt)
			p.turn += arm:Cross(kick) * 5 - p.swing * (90 * STEP) - p.turn * (3 * STEP)
			p.swing += p.turn * STEP
			if p.swing.Magnitude > 1.1 then p.swing, p.turn = p.swing.Unit * 1.1, p.turn * -0.3 end
		end
		if p.damage > s.off then self:lose(p)
		elseif p.damage > s.loose and not p.loose and p ~= self.pilot then
			p.loose = self.rng:NextInteger(1, #p.points)
			p.turn = self.rng:NextUnitVector() * 3
			table.insert(self.events, {"loose", p})
		end
	end
	if shaken > 0 then table.insert(self.events, {"shaken", self.parts[1], shaken}) end
end

-- The wheels (CCar::GetWheelState): a corner has taken as much as the lesser of its two sides. 0 fine, 1 worn, 2 damaged, 3 broken off. Not for champions.
-- (Left out: driving wears all four sides down by a trifle, 0.002 x speed x fragility a second.)
function Damage:Wheel(front: boolean, right: boolean): number
	if self.champion then return 0 end
	local d = math.min(if front then self.front else self.rear, if right then self.right else self.left)
	return if d <= 2 then 0 elseif d <= 10 then 1 elseif d <= 20 then 2 else 3
end
-- a damaged wheel pulls to its side; with both front wheels gone there is no steering (start of CCar::IntegrateSteering)
function Damage:Pull(steer: number): number
	if self.champion or math.max(self.front, self.rear) <= 10 then return steer end
	local fl, fr = self:Wheel(true, false), self:Wheel(true, true)
	steer += (if fr == 2 then 0.2 else 0) - (if fl == 2 then 0.2 else 0)
	if fl >= 2 and fr >= 2 then steer = 0 end
	return steer + (if self:Wheel(false, true) == 2 then 0.2 else 0) - (if self:Wheel(false, false) == 2 then 0.2 else 0)
end

-- 1 = everything there; a loose part counts half (CScoreCounterRemainingHealth)
function Damage:Health(): number
	local n = 0
	for _, p in self.parts do n += if p.off then 0 elseif p.loose then 0.5 else 1 end
	return n / #self.parts
end

return Damage
