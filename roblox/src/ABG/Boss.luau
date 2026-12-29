--!native
-- What only the champion of Champion Chase does (CRaceAI::UpdateAbilityAI and UpdateRamAI, CObjectSpawnAbility, CStellaBossAbility of 1.8.7):
-- throws bombs or drops bubbles in front of the player, uses the bird's own power when the player is close, and rams.
-- Ours (DERIVED): the size of the tornado's pull, how long a boomerang flies, and that speed drops push whoever drives through them for a moment.
local Bosses = require(script.Parent.Data.Bosses)
local FIRST, RAM_WAIT, RAM_TIME, RAM_BEHIND, RAM_AHEAD = 4, 3, 1.5, 5, 2 -- debugtweakables.xml, BossBattle
local KIND = {bombs_bomb = "bomb", stellashieldbubble_smack = "bubble", boss_terencerocks = "rock", smck_dropped_tnt_box = "tnt", boss_kingsminion = "minion", boss_moustache_rocket = "rocket", boss_hal_boomerang = "boomerang",
	smck_dropped_glass_2x2 = "glass2", smck_dropped_wood_2x2 = "wood2", smck_dropped_stone_2x2 = "stone2", boss_bubbles_coins = "crate_coins", boss_bubbles_tnt = "crate_tnt", boss_bubbles_boost = "crate_boost"}
local BOMB_LIFE = 15 -- CObjectSpawnAbility: bombs go off by themselves this long after they were let go

local Boss = {}
Boss.__index = Boss
Boss.Defs = Bosses

function Boss.new(race, kart, def, rng: Random)
	local self = setmetatable({race = race, kart = kart, def = def, rng = rng, ramFor = 0}, Boss)
	self:Reset()
	return self
end

-- at the start and whenever the champion is put back on the track (CRaceAI::Reset)
function Boss:Reset()
	self.ownWait, self.dropWait, self.ramWait, self.ramFor, self.ramming = FIRST, FIRST, FIRST, 0, false
end

local function between(rng, a: number, b: number): number return if a < b then rng:NextNumber(a, b) else a end

function Boss:Update(dt: number)
	local race, kart, player, def, rng = self.race, self.kart, self.race.player, self.def, self.rng
	if kart.finished or not kart.launched then self.ramming = false return end
	local away = (player.car.pos - kart.car.pos).Magnitude
	local ahead = kart.dist - player.dist
	-- the bird's own power
	self.ownWait -= dt
	if self.ownWait < 0 and away < def.Range then
		kart.uses = 1 -- the champion never runs out
		race:UseAbility(kart)
		self.ownWait = between(rng, def.Wait[1], def.Wait[2])
	end
	-- bombs and bubbles: only while the player is behind, at the right distance
	self.dropWait -= dt
	if self.dropWait < 0 then
		for _, p in def.Powers do
			local kind = KIND[p.ObjectType]
			if ahead <= 0 or away < p.MinDistance or away >= p.MaxDistance then continue end
			if p.Type == "MatildaBossAbility" or p.Type == "ChuckBossAbility" then -- something that stays on the road: a tornado, a speed drop
				local spot = {pos = kart.car.pos - kart.car.fwd * (kart.car.halfLength + p.SpawnPositionBehind), left = p.TornadoDuration or p.PickupDuration, radius = p.Radius, power = p}
				table.insert(race.spots, spot)
				table.insert(race.blocks.news, {"spot", spot})
				self.dropWait = between(rng, p.MinCooldown, p.MaxCooldown)
				continue
			end
			if p.Type == "BlueBossAbility" then -- one of each kind in turn
				self.turn = (self.turn or 0) % 3 + 1
				kind = KIND[p["ObjectType" .. self.turn]]
			elseif p.Type == "BubblesBossAbility" then
				local roll = rng:NextNumber(0, p.Object1Weight + p.Object2Weight + p.Object3Weight)
				kind = KIND[p["ObjectType" .. (if roll < p.Object1Weight then 1 elseif roll < p.Object1Weight + p.Object2Weight then 2 else 3)]]
			end
			if kind then
				self.salvo = if p.MaxRocketsPerTrigger then rng:NextInteger(p.MinRocketsPerTrigger, p.MaxRocketsPerTrigger) - 1 else nil
				self.held = {left = p.ReleaseTime or 0.3, power = p, body = race.blocks:Drop(kind, kart, (p.ReleaseTime or 0.3) + (p.ObjectLife or (if p.Curvature then 4 else BOMB_LIFE)), p.InitialScale or 0, math.max(p.ScaleTime or 0.2, 0.05)),
					lateral = (player.car.pos - kart.car.pos):Dot(kart.car.right)}
				self:carry()
				self.held.body.weapon = p
				self.dropWait = between(rng, p.MinCooldown, p.MaxCooldown) + (p.ReleaseTime or 0.3)
			end
		end
	end
	self:ram(dt, ahead)
end

-- side by side with the player at about the same speed: steer into him
function Boss:ram(dt: number, ahead: number)
	local car, other = self.kart.car, self.race.player.car
	local rel = other.pos - car.pos
	if self.ramFor > 0 then
		self.ramFor -= dt
		self.ramming = self.ramFor > 0 and math.abs(rel:Dot(self.kart.side)) >= 0.5 and car.up.Y >= 0.7 and car.sinceBump >= 0.2
		if not self.ramming then self.ramFor = 0 end
		return
	end
	self.ramming = false
	self.ramWait -= dt
	if self.ramWait > 0 or ahead >= RAM_BEHIND or ahead <= -RAM_AHEAD then return end
	if math.abs(ahead - 0.3 * math.abs(rel:Dot(car.right))) < 0.25 and math.abs(other.speed - car.speed) < 1.5 then
		self.ramming, self.ramFor, self.ramWait = true, RAM_TIME, RAM_WAIT
	end
end

-- Until it is let go it grows in the air, above and behind the kart. Then it falls: a bomb goes off where it lands, a bubble stays on the road.
local BEHIND = 2.5 -- CObjectSpawnAbility::OnCarUpdate, on top of the distance in the set-up
function Boss:carry()
	local h, car = self.held, self.kart.car
	local p = h.power
	h.body.pos = car.pos + car.up * (p.SpawnPositionAbove or 1.5) - car.fwd * ((p.SpawnPositionBehind or 0) + car.halfLength + BEHIND)
	h.body.rot = car.rot
	h.body.vel, h.body.ang = Vector3.zero, Vector3.zero
end

-- What the champion has thrown and left behind (called by the race every step)
function Boss.Things(race, dt: number, events)
	local me = race.player
	local car = me.car
	for _, b in race.blocks.awake do
		local p = b.weapon
		if not p or not b.active or b.held then continue end
		if p.RocketForcePerSec then -- flies at the player
			local to = car.pos + car.vel * 0.2 - b.pos
			if to.Magnitude > 0.5 then
				b.vel += to.Unit * (p.RocketForcePerSec / 10 * dt) + Vector3.new(0, 9.81 * dt, 0)
				if b.vel.Magnitude > 0.1 then b.rot = CFrame.lookAlong(Vector3.zero, -b.vel.Unit) end
			end
			if to.Magnitude < 2.5 then b.damage = math.huge end
		elseif p.Curvature then -- a boomerang: flies in a bow over the road, spins whoever it meets
			b.vel += (car.right * (if b.id % 2 == 0 then 1 else -1) * p.Curvature * 0.25 + Vector3.new(0, 9.81, 0)) * dt
			b.vel -= Vector3.new(0, b.vel.Y * 3 * dt, 0)
			b.ang = Vector3.new(0, 18, 0)
			if (car.pos - b.pos).Magnitude < 2.6 and not car.shield and not car.safe and car.ghost <= 0 then
				car:Spin(p.NumSpins or 1, 1.5)
				b.active = false
				table.insert(events, {"whirled", me.id})
				table.insert(events, {"smash", b})
			end
		elseif p.MinPigStickTime and (car.pos - b.pos).Magnitude < 2.6 and not car.shield and not car.safe then -- a pig jumps on and makes steering hard
			b.active = false
			me.stuck = {left = p.MinPigStickTime, steer = p.MinSteeringMultiplier}
			table.insert(events, {"pig", me.id, b})
		end
	end
	if me.stuck then
		me.stuck.left -= dt
		if me.stuck.left <= 0 then me.stuck = nil table.insert(events, {"pig off", me.id}) end
	end
	for i = #race.spots, 1, -1 do
		local s = race.spots[i]
		s.left -= dt
		if s.left <= 0 then table.remove(race.spots, i) continue end
		for _, k in race.karts do
			local d = s.pos - k.car.pos
			if not k.launched or k.car.ghost > 0 or d.Magnitude > s.radius then continue end
			if s.power.SpinForce then -- the tornado turns the kart and holds it back
				if k == me and not k.car.shield and not k.car.safe then
					k.car.ang += Vector3.new(0, s.power.SpinForce * k.car.invMass * dt * 1.5, 0)
					k.car.vel -= k.car.vel * (0.8 * dt)
				end
			else k.car.vel += k.car.fwd * (s.power.BoostForce * k.car.invMass * dt) end
		end
	end
	-- the crates of Bubbles
	for _, e in race.blocks.events do
		local b = e[2]
		if b.by == me.id and not b.opened then
			b.opened = true
			if b.kind == "crate_coins" then
				me.coins += b.weapon.CoinsPerCrate
				for _ = 1, b.weapon.CoinsPerCrate do race.score:Coin() end
				table.insert(events, {"coin", 0})
			elseif b.kind == "crate_boost" then car.vel += car.fwd * (b.weapon.BoostForce * 0.25) end
		end
	end
end

function Boss:Step(dt: number)
	local h = self.held
	if not h then return end
	if not h.body.active then self.held = nil return end -- somebody drove into it
	h.left -= dt
	if h.left > 0 then self:carry() return end
	local p, car, rng = h.power, self.kart.car, self.rng
	local n = if p.Type == "BlueBossAbility" then tostring(self.turn or 1) else ""
	local function v(key: string, other: number): number return p[key .. n] or p[key] or other end
	local side = between(rng, -v("MaxLeftSpeed", 5), v("MaxRightSpeed", 5)) + (p.TargetingLateralSpeed or 0) * h.lateral
	h.body.vel = car.vel * between(rng, v("MinForwardSpeedFactor", 0.3), v("MaxForwardSpeedFactor", 0.3)) + Vector3.new(0, between(rng, v("MinUpwardSpeed", 0), v("MaxUpwardSpeed", 0)), 0) + car.right * side
	h.body.ang = rng:NextUnitVector()
	h.body.held = false
	table.insert(self.race.blocks.news, {"throw", h.body})
	self.held = nil
	if self.salvo and self.salvo > 0 then -- the next rocket of the same salvo
		self.salvo -= 1
		self.held = {left = p.LaunchDelayPerExtraRocket or 0.33, power = p, body = self.race.blocks:Drop("rocket", self.kart, BOMB_LIFE, 0, 0.2), lateral = h.lateral}
		self.held.body.weapon = p
		self:carry()
	end
end

return Boss
