--!native
-- The birds' special powers (char_001.xml to char_012.xml and the C...Ability classes of 1.8.7).
-- force for `boost` seconds pushes the kart; `time`: how long the power lasts; steer: share of the steering left; cam: how far the camera moves back;
-- uses, again: how often one charge can be used and the pause in between; radius, damage, turns, turnTime: what happens to others.
-- Ours (DERIVED): how King Pig's kart turns while it floats, that Hal's twister follows the driving line, and Chuck in the hands of an opponent (no slow
-- motion then: the kart just gains what the player would gain).
local CarSim = require(script.Parent.CarSim)
local STEP, UP, ZERO = CarSim.STEP, Vector3.new(0, 1, 0), Vector3.zero

local Powers = {}
Powers.Defs = {
	red = {force = 5500, time = 1.66, boost = 1.66, steer = 0.75, cam = 5},
	blue = {force = 1833, time = 1, boost = 1, steer = 0.75, cam = 5, uses = 3, again = 0.9},
	yellow = {time = 1, boost = 0, steer = 1, cam = 1, fast = 3, slow = 2.5},
	black = {force = 2200, time = 0.5, boost = 2, steer = 1, cam = 0, radius = 15, turns = 1, turnTime = 2, damage = 7.5, near = 15},
	big_red = {force = 2200, time = 1, boost = 2, steer = 1, cam = 0, radius = 12, turns = 1, turnTime = 2, damage = 15, shock = true, near = 12},
	pink = {force = 1250, time = 4, boost = 4, steer = 1, cam = 4, shield = 4.5, bounce = 2000, float = 3, floatTime = 0.52, gravity = 0.75, downforce = 0.5, near = 8},
	orange = {force = 5500, time = 3, boost = 1.66, steer = 1, cam = 6, far = true, shield = 5, bounce = 2000}, -- far: the camera stays all the way back while he is a ball (CBubblesInflateAbility::OnCarCamBehindMod)
	king_pig = {time = 4, boost = 0, steer = 0, cam = 4, height = 10, ahead = 20, pull = 2000, speed = 1.15, gravity = 0, downforce = 0, safe = true},
	helmet_pig = {force = 1500, time = 15, boost = 2, steer = 1, cam = 1.5, uses = 3, again = 0.7, helmets = 3, health = 11.25, around = 2.3, above = 0.49, whirl = 600, harm = 1, wear = 6, turns = 1, turnTime = 2, near = 5},
	green = {force = 2200, time = 3, boost = 2, steer = 1, cam = 0, twister = 8, damage = 8, plus = 20, fall = 10, turns = 1, turnTime = 2},
	white = {force = 2200, time = 1, boost = 2, steer = 1, cam = 0, throw = "egg", radius = 15, damage = 15, turns = 3, turnTime = 3, forward = 20, upward = 9.05, above = 3.2, delay = 0.5},
	moustache_pig = {force = 2200, time = 1, boost = 2, steer = 1, cam = 0, throw = "stick", radius = 15, damage = 5, turns = 1, turnTime = 2, uses = 3, again = 0.5, forward = 15, upward = 8.72, above = 3, delay = 0.7},
}
local Defs = Powers.Defs

function Powers.Uses(bird: string): number return Defs[bird] and Defs[bird].uses or 1 end

local function open(k): boolean return k.launched and k.car.ghost <= 0 and not k.car.shield and not k.car.safe end
local function strike(race, k, o, def, at: Vector3, damage: number?)
	o.car:Spin(def.turns, def.turnTime)
	o.car.hitter, o.car.sinceBump = k.car, 0
	o.damage:Zone(o.car, damage or def.damage, at)
end

function Powers.Can(k): boolean
	local def = Defs[k.bird]
	return def ~= nil and k.uses > 0 and (not k.ability or (def.again ~= nil and k.ability.time >= def.again)) and k.launched and not k.finished and not k.wrecked
end
function Powers.Use(race, k)
	k.uses -= 1
	k.fired = (k.fired or 0) + 1 -- what is seen and heard goes by this: a use that has just been bought does not change k.uses
	local def, car = Defs[k.bird], k.car
	local a = {time = 0, def = def}
	k.ability = a
	car.shield, car.gravityShare, car.downShare, car.safe = def.shield, def.gravity, def.downforce, def.safe
	if def.height then a.speed = car.speed * def.speed end
	if def.helmets then car.helmets = {left = def.helmets, health = def.health, def = def, turn = 0, rest = {}} end
	if def.twister then
		local l, r = race.path:MinWidths(k.dist, k.dist)
		local pos = race.path:At(k.dist, 0)
		a.twister = {dist = k.dist, share = if k.lateral > 0 then k.lateral / math.max(r, 0.1) else k.lateral / math.max(l, 0.1), speed = car.speed + def.plus, height = math.max(car.pos.Y - pos.Y, 0), pos = car.pos, hit = {}}
	end
	if def.throw then
		local b = race.blocks:Drop(def.throw, k, 15, 0.01, 0.2)
		b.power, b.pos = def, car.pos + car.up * def.above
		k.held = {body = b, left = def.delay, def = def}
	end
end

-- after the power's time
function Powers.End(race, k, events)
	local def, car = k.ability.def, k.car
	k.ability, car.shield, car.gravityShare, car.downShare, car.safe = nil, nil, nil, nil, nil
	if def.helmets then car.helmets = nil end
	if def.height then k.calm = 1.5 end -- ours: the landing breaks nothing
	if def.radius and not def.throw then
		for _, o in race.karts do
			if o ~= k and open(o) and (o.car.pos - car.pos).Magnitude <= def.radius then
				strike(race, k, o, def, car.pos)
				if def.shock then table.insert(events, {"shock", o.id}) end
			end
		end
		table.insert(events, {if def.shock then "thunder" else "bang", k.id, def.radius})
	end
end

-- every frame
function Powers.Update(race, k, dt: number, events)
	local a, car = k.ability, k.car
	local def = a.def
	local t = a.twister
	if t then -- runs ahead along the road and sinks to it
		t.dist = math.min(t.dist + t.speed * dt, race.path.Total - 1)
		t.height = math.max(t.height - def.fall * dt, 0)
		local l, r = race.path:MinWidths(t.dist, t.dist)
		t.pos = race.path:At(t.dist, t.share * (if t.share > 0 then r else l)) + UP * t.height
		for _, o in race.karts do
			if o ~= k and not t.hit[o] and open(o) and (o.car.pos - t.pos).Magnitude <= def.twister then
				t.hit[o] = true
				strike(race, k, o, def, t.pos)
			end
		end
	end
	local h = car.helmets
	if h then -- three helmets turn around the kart; whoever touches one spins
		h.turn += math.rad(def.whirl) * dt
		if h.left <= 0 then car.helmets, a.time = nil, math.max(a.time, def.time) -- the last one is gone, and its smoke and stars with it (CheckAndKillShields)
		else
			for _, o in race.karts do
				h.rest[o] = math.max((h.rest[o] or 0) - dt, 0)
				if o ~= k and h.rest[o] <= 0 and open(o) and (not o.car.spin or o.car.spin.left < 0.5) and (o.car.pos - car.pos).Magnitude < def.around + o.car.halfWidth then
					h.rest[o] = 1
					strike(race, k, o, def, car.pos, def.harm)
					Powers.Wear(car, def.wear)
					table.insert(events, {"helmet", k.id})
				end
			end
		end
	end
end
-- takes strength from the helmets; gives what goes through to the kart (CMinionDefenceAbility::OnCarImpactDamage)
function Powers.Wear(car, amount: number): number
	local h = car.helmets
	if not h or h.left <= 0 then return amount end
	h.health -= amount
	h.left = math.max(math.ceil(h.health / (h.def.health / h.def.helmets)), 0)
	return if h.health < 0 then -h.health else 0
end

-- every step of the simulation: things in the air, King Pig floating
function Powers.Step(race, k)
	local car, held = k.car, k.held
	if held then
		local b = held.body
		if not b.active then k.held = nil
		else
			held.left -= STEP
			b.pos, b.rot, b.vel = car.pos + car.up * held.def.above, car.rot, ZERO
			if held.left <= 0 then
				b.vel, b.ang, b.held = car.vel + car.fwd * held.def.forward + car.up * held.def.upward, car.right * 6, false
				table.insert(race.blocks.news, {"throw", b})
				k.held = nil
			end
		end
	end
	local def = k.ability and k.ability.def
	if def and def.height then -- pulled towards a point above the road ahead, at a steady speed
		local at, _, up = race.path:At(math.min(k.dist + def.ahead, race.path.Total - 1), 0)
		-- ours: under bridges and in tunnels he floats lower, the original flies into them
		local want = def.height
		for _, d in {4, def.ahead * 0.6, def.ahead, def.ahead * 1.7} do
			local p, _, u = race.path:At(math.min(k.dist + d, race.path.Total - 1), 0)
			local roof = race.collision:CameraRay(p + u, u * (def.height + 4))
			if roof then want = math.min(want, math.max((roof - p):Dot(u) - 5, 1.5)) end
		end
		local a = k.ability
		a.high = (a.high or want) + (want - (a.high or want)) * math.min((if want < (a.high or want) then 9 else 3) * STEP, 1)
		car.vel += (at + up * a.high - car.pos) * (def.pull * car.invMass * STEP)
		local speed = math.max(k.ability.speed, 15)
		if car.vel.Magnitude > 0.1 then car.vel = car.vel.Unit * speed end
		local f = car.fwd:Lerp(car.vel.Unit, math.min(4 * STEP, 1)).Unit
		local r = UP:Cross(f)
		if r.Magnitude > 0.1 then
			r = r.Unit
			car:setRotation(r, f:Cross(r), f)
			car.ang = ZERO
		end
		if k.ability.time > 0.7 and car.sinceWall <= STEP then k.ability.time = def.time end
	end
end

-- an egg or a stick of dynamite has gone off
function Powers.Blast(race, b, events)
	local def, k = b.power, b.owner
	for _, o in race.karts do
		if o ~= k and open(o) and (o.car.pos - b.pos).Magnitude <= def.radius then strike(race, k, o, def, b.pos) end
	end
end

-- when opponents use theirs (CRaceAI::ShouldTriggerBirdAbility): those that can hit somebody the more likely, the more they would hit and the nearer the
-- finish is; the others once in half a minute on average
function Powers.Wants(race, k, dt: number): boolean
	local def = Defs[k.bird]
	if not def or k.boss or not Powers.Can(k) then return false end
	local rng, near = race.rng, 0
	if not (def.near or def.throw or def.twister) then return race.clock > 10 and rng:NextNumber(0, 30) < dt end
	local spot = if def.throw then k.car.pos + k.car.fwd * (def.forward * 2 * def.upward / 19.6) else k.car.pos
	for _, o in race.karts do
		if o ~= k and o.launched and o.car.ghost <= 0 then
			if def.twister then
				if o.dist > k.dist + 1 and o.dist < k.dist + 0.9 * def.time * (k.car.speed + def.plus) then near += 1 end
			elseif (o.car.pos - spot).Magnitude < (def.near or def.radius) and (o.dist > k.dist or def.helmets or def.shield) then near += 1 end
		end
	end
	return rng:NextNumber() < math.clamp(k.dist / race.path.Total, 0, 1) * 3 * dt * near / math.max(#race.karts - 1, 1) * k.uses
end

return Powers
