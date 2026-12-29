-- The player's score during a race (CScoreSystem and the CScoreCounter classes of 1.8.7). The original also shows on the screen what the
-- points were for; we did not want that.
local S = require(script.Parent.Data.Scoring)
local C = S.Counters
local KMPH = 3.6

local Score = {}
Score.__index = Score

local KINDS = {"air", "speed", "drift", "draft", "pads", "grind", "coins", "damage", "destroy", "champion"}

function Score.new(event)
	local self = setmetatable({counters = {}, peak = 0}, Score)
	for _, k in KINDS do self.counters[k] = {points = 0, on = false} end
	-- place, time and fruit points are worth less in the early stages of an event
	self.factor = (if event.Mode == "BOSS_BATTLE" or event.Mode == "BOSS_FRUIT_RUSH" then S.BossStage else S.Stage)[event.Stage] or 1
	return self
end

-- points for a distance: straight from where it began to where the kart is now
function Score:stretch(kind: string, active: boolean, pos: Vector3, perMetre: number, least: number)
	local c = self.counters[kind]
	if not active and not c.on then return end
	if not c.on then c.on, c.from, c.start = true, pos, c.points end
	c.on = active
	local d = (pos - c.from).Magnitude
	if d >= least then c.points = c.start + d * perMetre end
end

function Score:Coin() self.counters.coins.points += C.CollectedObject.ScoreCoin end
function Score:Pad() self.counters.pads.points += C.HitBoostPad.Score end

-- parts knocked off others by the player (share: one part of all), a kart broken down by him, a champion broken down
function Score:Damage(share: number) self.counters.damage.points += share * 100 * C.DamageCaused.ScorePerHealthPercent end
function Score:Destroy() self.counters.destroy.points += C.AIDestroy.Score end
function Score:Champion() self.counters.champion.points = 10000 end -- CGameModeBossBattle::Update

-- the kart was put back on the track: that is not a distance it drove
function Score:Break() for _, c in self.counters do c.on = false end self.drifting = false end

function Score:Update(car)
	local pos, speed = car.pos, car.speed
	self:stretch("air", car.airTime > 0, pos, C.InAir.ScorePerMeter, C.InAir.MinDistance)
	-- a drift starts above speed 15 at an angle over 0.2; it ends below that angle, below speed 5 or when the kart suddenly loses a quarter of its speed
	local angle = math.abs(math.atan2(car.vel:Dot(car.right), car.vel:Dot(car.fwd)))
	if self.drifting then self.drifting = angle >= 0.2 and speed >= 5 and speed >= 0.75 * self.lastSpeed and car.airTime == 0
	else self.drifting = angle > 0.2 and speed > 15 and car.airTime == 0 end
	self.lastSpeed = speed
	self:stretch("drift", self.drifting, pos, C.Drift.ScorePerMeter, 1)
	self:stretch("draft", car.draft > 0.5, pos, C.Drafting.ScorePerMeter, 0)
	self:stretch("grind", car.sinceWall <= C.Grind.Lenience, pos, C.Grind.ScorePerMeter, 0)
	self.peak = math.max(self.peak, speed)
	self.counters.speed.points = self.peak * KMPH * C.TopSpeed.ScorePerKMPH
end

-- without the points of the finish, which only the results show
function Score:Total(): number
	local n = 0
	for _, c in self.counters do n += math.floor(c.points) end
	return n
end

-- crossing the line: place, or time (over: share of the time given that was too much) or fruit (share of the target), lead over the second
-- (winner only) and the state of the kart
function Score:Finish(race, position: number, gap: number)
	local points = C.FinishingPosition[math.clamp(position, 1, 8)]
	if race.mode == "TIME_ATTACK" or race.mode == "SLALOM" then
		local F = C.FinishingTime
		local over = math.clamp(-race.left / race.total, F.PercentOverForMaxScore, F.PercentOverForMinScore) / F.PercentOverForMinScore
		points = F.MaxTimeScore + (F.MinTimeScore - F.MaxTimeScore) * over
	elseif race.mode == "SEED_RUSH" then
		local F = C.FinishingFruit
		local share = math.clamp((race.fruit / race.target - F.PercentForMinScore) / (F.PercentForMaxScore - F.PercentForMinScore), 0, 1)
		points = F.MinFruitScore + (F.MaxFruitScore - F.MinFruitScore) * share
	end
	self.place = points * self.factor
	self.gap = gap * C.WinGap.ScorePerMetre
	self.health = 100 * race.player.damage:Health() * C.RemainingHealth.ScorePerHealthPercent
	self.final = self.place + self.gap + self.health
end

function Score:Parts()
	local parts = {position = self.place, gap = self.gap, health = self.health}
	for k, c in self.counters do parts[k] = c.points end
	return parts
end

return Score
