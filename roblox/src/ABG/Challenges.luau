-- The challenges of 1.8.7 (CChallengeManager): an event that is finished gives three at a time; when all three are done a new round begins and
-- one gem is earned. What each one wants is in Data/Challenges; this file watches a race for it.
-- Ours (DERIVED), where the files only give the text: from when a miss counts as close, how long a push from a boost pad lasts, when a kart is
-- "heavily damaged" (half), and that being first "for the entire race" is checked from three seconds after the start.
local Data = require(script.Parent.Data.Challenges)

local Challenges = {}
Challenges.__index = Challenges
Challenges.List = Data.List

local CLOSE, PUSH, GRACE = 1.7, 1.5, 3
local POWER = {SpeedBooster = "PW03", KingSling = "PW01", AutoRepair = "PW02"}

-- ---- which ones are on (server and client)
function Challenges.For(file: string): {string}? return Data.Events[(string.gsub(file, "_stage$", ""))] end
-- the three of now: state of one event = {at, round, done = {}, save = {}}
function Challenges.Names(list, st): {string}
	local names = {}
	local i = st.at
	for n = 1, 3 do
		names[n] = list[i]
		i += 1
		if i > #list then i = table.find(list, list.loop) or 1 end
	end
	return names
end
function Challenges.Start() return {at = 1, round = 1, done = {false, false, false}, save = {0, 0, 0}} end
-- moves on when all three are done
function Challenges.Advance(list, st): boolean
	if not (st.done[1] and st.done[2] and st.done[3]) then return false end
	st.at += 3
	if st.at > #list then st.at = math.min((table.find(list, list.loop) or 1) + st.at - #list - 1, #list) end
	st.round, st.done, st.save = math.min(st.round + 1, 999), {false, false, false}, {0, 0, 0}
	return true
end
function Challenges.SkipPrice(skipped: number): number return math.floor(0.2 * skipped ^ 2 + 10 + 0.5) end

-- ---- during a race. info = {bird, kart (model name), best (own score before)}
function Challenges.new(race, list, st, info)
	local self = setmetatable({race = race, info = info, on = {}, news = {}}, Challenges)
	for n, name in Challenges.Names(list, st) do
		local c = Data.List[name]
		self.on[n] = {c = c, name = name, done = st.done[n] == true, n = if c.keep and type(st.save[n]) == "number" then st.save[n] else 0,
			set = if type(st.save[n]) == "table" then table.clone(st.save[n]) else {}, t = 0, stop = {}}
	end
	self.x = {pads = 0, abilities = 0, respawns = 0, bumps = 0, worst = 1, air = 0, drift = 0, coins = 0, trashed = 0, hit = 0, first = true, landed = false, fruit = {banana = 0, melon = 0, strawberry = 0}, all = 0, smashed = {}, bodies = {}, jump = 0, drifts = 0, streak = 0}
	return self
end

function Challenges:finish_(q) if not q.done then q.done, q.fresh = true, true table.insert(self.news, q.c.text) end end
function Challenges:add(q, by: number, goal: number)
	q.n += by
	if q.n >= goal then self:finish_(q) end
end
-- a list of different things (birds, karts, power-ups)
local function put(q, what: string): number
	if not table.find(q.set, what) then table.insert(q.set, what) end
	return #q.set
end

local function ofType(b, want: string?): boolean
	if not want then return true end
	want = string.lower(want)
	if string.find(want, "tnt") then return b.kind == "tnt" end
	local material = string.match(want, "^smck_block_(%a*)$")
	return material ~= nil and b.kind ~= "tnt" and string.find(b.kind, "^" .. (if material == "" then "%a" else material)) ~= nil and (string.find(b.kind, "^glass") or string.find(b.kind, "^wood") or string.find(b.kind, "^stone")) ~= nil
end
local function wanted(c): string? return c.SmackableType or (type(c.Smackable) == "table" and c.Smackable[1]) or c.Smackable end

-- something happened to the player; kind: coin, fruit, pad, bump, block, smash, gate, ability, respawn, jump, drift, launch, land, overtake, trash, wreck, pass
function Challenges:tell(kind: string, a: any?, b: any?)
	local x = self.x
	for _, q in self.on do
		if q.done then continue end
		local c, k = q.c, q.c.kind
		if k == "CollectCoins" and kind == "coin" then
			if c.DoNotPick or c.Maximum or c.Less then continue end
			if (not c.InAir or x.inAir) and (not c.Drifting or x.drifting) then self:add(q, 1, c.Amount) end
		elseif k == "CollectFruit" then
			if kind == "fruit" then
				local mine = not c.Fruit or string.lower(c.Fruit) == a
				if c.NearlyMiss or c.Less or c.Maximum or c.Percentage or c.MaxFruit or c.FullFruitBar then continue end
				if c.InRow and not mine then q.n = 0 continue end
				if not mine or (c.InAir and not x.inAir) or ((c.Drifting or c.SingleDrift) and not x.drifting) or (c.Boosting and not x.boosting) or (c.UseAbility and not x.ability) or ((c.NoSteering or c.SingleNoSteering) and not x.straight) then continue end
				if c.Timer then
					table.insert(q.stop, self.race.clock)
					while q.stop[1] and self.race.clock - q.stop[1] > c.Timer do table.remove(q.stop, 1) end
					if #q.stop >= c.Amount then self:finish_(q) end
				else self:add(q, 1, c.Amount) end
			elseif kind == "missed" then -- a fruit left hanging
				if c.NearlyMiss and b < CLOSE + 1 then self:add(q, 1, c.Amount)
				elseif c.InRow and b < CLOSE + 1 then q.n = 0 end
			elseif (kind == "turn" and c.SingleNoSteering) or (kind == "drift" and (c.SingleDrift or (c.Drifting and not c.keep and c.Amount <= 4))) then q.n = 0 end
		elseif k == "Hit" then
			local count = (c.Hits or c.BodiesToHit)
			if kind == "bump" and not wanted(c) then
				if (c.UseAbility and not x.ability) or (c.InAir and not x.inAir) or (c.LaunchHit and x.landed) then continue end
				if c.BodiesToHit then if put(q, tostring(a)) >= count then self:finish_(q) end else self:add(q, 1, count) end
			elseif kind == "block" and wanted(c) and ofType(a, wanted(c)) then
				if c.FinishFirst then q.n += 1 else self:add(q, 1, count) end
			end
		elseif k == "Jump" and kind == "land" then
			if c.Length and a > c.Length then self:finish_(q) elseif c.Count then self:add(q, 1, c.Count) end
		elseif k == "UseBoostPad" and kind == "pad" then
			if c.Count and not c.ExactCount and not c.MaximumLimit then self:add(q, 1, c.Count) elseif c.Overtake and not c.keep then q.n = 0 end
		elseif k == "Drift" and kind == "drift" then
			if c.Count then self:add(q, 1, c.Count) end
		elseif k == "Launch" then
			if kind == "launch" and c.Position == 1 and not c.TestLandingPosition then
				if a then self:add(q, 1, c.Count or 1) elseif c.keep then q.n = 0 end
			elseif kind == "first landing" then
				if c.Distance and a >= c.Distance then self:finish_(q)
				elseif c.TestLandingPosition and self.race.player.position == 1 then self:finish_(q)
				elseif c.LandBehindOpponent and b then self:finish_(q) end
			end
		elseif k == "Destroy" then
			if kind == "trash" and not wanted(c) and not c.OneHit then self:add(q, 1, c.ObjectsDestroyed)
			elseif kind == "wreck" and c.OneHit and a then self:finish_(q)
			elseif kind == "smash" and wanted(c) and not c.Percent and ofType(a, wanted(c)) then
				if (c.InAir and not x.inAir) or (c.Drifting and not x.drifting) then continue end
				if c.TimeLimit then
					table.insert(q.stop, self.race.clock)
					while q.stop[1] and self.race.clock - q.stop[1] > c.TimeLimit do table.remove(q.stop, 1) end
					if #q.stop >= c.ObjectsDestroyed then self:finish_(q) end
				else self:add(q, 1, c.ObjectsDestroyed) end
			end
		elseif k == "UseAbility" and kind == "ability" then
			if not c.DoNotUse and not c.UseDifferent then self:add(q, 1, c.Count) end
		elseif k == "Overtake" or (k == "UseBoostPad" and c.Overtake) then
			if kind == "overtake" then
				if (c.InAir and not x.inAir) or ((c.UseBoost or c.Overtake) and not x.boosting) or (c.NoTurning and not x.straight) then continue end
				self:add(q, 1, c.Count or c.Overtake)
			elseif kind == "turn" and c.NoTurning then q.n = 0 end
		elseif k == "AvoidObstacles" then
			if c.Percent then continue end
			if kind == "pass" and ofType(a, c.SmackableType) then
				if (c.Drifting and not x.drifting) or (c.NoTurning and not x.straight) then continue end
				if not c.First or x.first then self:add(q, 1, c.NumObstacles) end
			elseif kind == "block" and ofType(a, c.SmackableType) then
				if c.InRow or c.First then q.n = 0 end
			elseif kind == "turn" and c.NoTurning then q.n = 0 end
		elseif k == "NearlyMissObstacles" then
			if c.GoThrough then
				if kind == "gate" then
					if c.Time then
						table.insert(q.stop, self.race.clock)
						while q.stop[1] and self.race.clock - q.stop[1] > c.Time do table.remove(q.stop, 1) end
						if #q.stop >= c.NumObstacles then self:finish_(q) end
					else self:add(q, 1, c.NumObstacles) end
				end
			elseif kind == "pass" and ofType(a, wanted(c)) then
				if c.JumpOver then if x.inAir and b.over then self:add(q, 1, c.NumObstacles) end
				elseif b.gap < CLOSE and (not c.Drifting or x.drifting) then self:add(q, 1, c.NumObstacles) end
			end
		end
	end
end

-- every frame, after Race:Update
function Challenges:Update(dt: number, steer: number, events)
	local race, x = self.race, self.x
	local k = race.player
	local car = k.car
	if not k.launched or x.over then return end
	if not x.launched then
		x.launched, x.from, x.pos = true, car.pos, k.position
		local before = 0
		for _, o in race.karts do if o ~= k and o.launched then before += 1 end end
		x.delay = race.clock
		self:tell("launch", before == 0)
	end
	x.straight = steer == 0
	if not x.straight and x.was then self:tell("turn") end
	x.was = x.straight
	if car.padBoost then x.push = PUSH else x.push = math.max((x.push or 0) - dt, 0) end
	x.boosting = x.push > 0 or race.boostLeft ~= nil
	if k.ability and not x.ability then x.abilities += 1 self:tell("ability") end
	x.ability = k.ability ~= nil
	if car.spin then x.spun = true end
	-- in the air
	local air = car.airTime > 0
	if air then
		if not x.inAir then x.up = car.pos end
		x.air += dt
	elseif x.inAir and x.up then
		local d = (car.pos - x.up).Magnitude
		if d >= 5 then self:tell("land", d) end
		if not x.landed then
			local close = false
			for _, o in race.karts do if o ~= k and o.launched and o.dist > k.dist and o.dist - k.dist < 8 then close = true end end
			x.landed, x.after = true, k.position
			self:tell("first landing", (car.pos - x.from).Magnitude, close)
		end
	end
	x.inAir = air
	-- drifting
	if race.score.drifting then
		if not x.drifting then x.slide = car.pos end
		x.drift += dt
		local d = (car.pos - x.slide).Magnitude
		for _, q in self.on do if not q.done and q.c.kind == "Drift" and q.c.Distance and d >= q.c.Distance then self:finish_(q) end end
	elseif x.drifting then self:tell("drift") end
	x.drifting = race.score.drifting
	-- places
	if k.position < x.pos then for _ = k.position, x.pos - 1 do self:tell("overtake") end end
	x.pos = k.position
	if race.clock > GRACE then x.worst = math.max(x.worst, k.position) end
	if k.position == #race.karts then x.last = race.clock end
	if k.position >= 3 then x.third = race.clock end
	-- what lies on the road: passed, or hit
	for _, b in race.blocks.list do
		if b.told then continue end
		local rel = b.pos - car.pos
		if b.by == k.id then
			b.told = true
			x.hit += 1
			self:tell("block", b)
			x.first = false
		elseif rel.Magnitude < 30 then
			local f = rel:Dot(k.dir)
			if f > 0 then b.ahead = true
				local side = rel - k.dir * f
				b.near = {gap = (rel - car.up * rel:Dot(car.up) - k.dir * f).Magnitude - b.half.X - 0.8, over = rel:Dot(car.up) < -b.half.Y and side.Magnitude < b.half.X + b.half.Y + 3}
			elseif f < -b.half.Z - 1 and b.ahead then
				b.told = true
				self:tell("pass", b, b.near)
			end
		end
	end
	for _, it in race.items do
		if it.fruit and it.active and not it.told then
			local rel = it.pos - car.pos
			if rel.Magnitude < 25 then
				local f = rel:Dot(k.dir)
				if f > 0 then it.ahead = (rel - k.dir * f).Magnitude elseif it.ahead then it.told = true self:tell("missed", nil, it.ahead - it.radius) end
			end
		end
	end
	for _, e in events do
		local w = e[1]
		if w == "coin" then x.coins += 1 self:tell("coin")
		elseif w == "fruit" then
			local kind = race.items[e[2]].kind
			x.fruit[kind] = (x.fruit[kind] or 0) + 1
			x.all += 1
			self:tell("fruit", kind)
		elseif w == "pad" and e[2] == k.id then x.pads += 1 self:tell("pad")
		elseif w == "bump" and (e[2] == k.id or e[3] == k.id) then
			if race.clock - (x.bumped or -9) > 0.5 then x.bumps += 1 self:tell("bump", if e[2] == k.id then e[3] else e[2]) end
			x.bumped = race.clock
		elseif w == "gate" and e[2] then self:tell("gate")
		elseif w == "respawn" and e[2] == k.id then x.respawns += 1 for _, q in self.on do q.run = nil end
		elseif w == "wreck" and e[2] == k.id then self:tell("wreck", (x.health or 1) > 0.8)
		elseif (w == "smash" or w == "boom") and e[2].by == k.id then
			table.insert(x.smashed, e[2])
			self:tell("smash", e[2])
		end
	end
	x.health = k.damage:Health()
	if (race.trashed or 0) > x.trashed then x.trashed += 1 self:tell("trash") end
	-- distances and times
	local l, r = race.path:MinWidths(k.dist, k.dist)
	for _, q in self.on do
		if q.done then continue end
		local c = q.c
		if c.kind == "TravelDistance" then
			local ok = if c.TrackSideOnly then k.lateral < -l - 0.5 or k.lateral > r + 0.5 elseif c.NoTurning then x.straight elseif c.NoJumping then not air
				elseif c.DoNotPick then x.all == (q.seen or 0) elseif c.Backward then car.vel:Dot(car.fwd) < -1 or car.fwd:Dot(k.dir) < 0 else false
			q.seen = x.all
			if ok then
				q.run = (q.run or 0) + car.speed * dt
				if q.run >= c.Distance then self:finish_(q) end
			elseif not c.TrackSideOnly then q.run = 0 end
		elseif c.kind == "PositionInTime" then
			if c.StartPosition == 1 then
				q.t = if k.position == 1 then q.t + dt else 0
				if q.t >= c.Time then self:finish_(q) end
			else
				local from = if c.StartPosition then x.third else x.last
				if k.position == 1 and from and race.clock - from <= c.Time then self:finish_(q) end
			end
		elseif c.kind == "Jump" and c.Duration then if air then self:add(q, dt, c.Duration) end
		elseif c.kind == "Slipstream" then
			if car.draft > 0.5 then
				q.t += dt
				if q.t >= c.Time then self:finish_(q) end
			end
		elseif c.FullFruitBar and race.target > 0 and race.fruit >= race.target and race.clock <= c.Timer then self:finish_(q) end
	end
	if k.finished then
		x.over = true
		x.end_ = {air = air, drift = x.drifting, ability = k.ability ~= nil, back = car.fwd:Dot(k.dir) < 0, bare = k.wrecked ~= nil and k.wrecked ~= false}
	end
end

-- after the race. r: Race:Result. Gives {done = {..}, save = {..}, fresh = {..}} for the server
function Challenges:Finish(r)
	local race, x, info = self.race, self.x, self.info
	local e = x.end_ or {}
	local powers = 0
	for _ in race.powers do powers += 1 end
	local time = race.player.finished or race.clock
	local badly = race.player.damage:Health() < 0.5
	local total = {glass = 0, wood = 0, stone = 0, all = 0}
	local fruits = 0
	for _, b in race.blocks.list do
		local m = string.match(b.kind, "^%a+")
		if total[m] then total[m] += 1 total.all += 1 end
	end
	for _, it in race.items do if it.fruit then fruits += 1 end end
	for _, q in self.on do
		if q.done then continue end
		local c, k = q.c, q.c.kind
		local function count(ok: boolean, goal: number, row: boolean?)
			if ok then self:add(q, 1, goal) elseif row then q.n = 0 end
		end
		if k == "RacePosition" then
			local ok = r.position <= c.Position and (not c.DoNotUseBoost or x.pads == 0) and (not c.DoNotUseAbility or x.abilities == 0) and (not c.DoNotUsePowerUp or powers == 0)
				and (not c.LaunchDelay or (x.delay or 0) >= c.LaunchDelay) and (not c.DoNotBeHit or x.bumps == 0) and (not c.MaxPosition or x.worst <= c.MaxPosition)
				and (not (c.HeavilyDamaged or c.NoDamage) or badly) and (not c.Reversed or e.back) and (not c.LaunchedPosition or (x.after or 0) >= math.min(c.LaunchedPosition, #race.karts))
				and (not c.UseAbilityInFinish or e.ability) and (not c.Detached or e.bare) and (not c.Respawned or x.respawns > 0) and (not c.DoNotRespawn or x.respawns == 0)
				and (not c.NumPowerUpUsed or powers >= c.NumPowerUpUsed) and (not c.InAir or e.air) and (not c.MostlyDrifting or x.drift > time / 2)
			if c.UniqueCharacters then if ok and put(q, info.bird) >= c.UniqueCharacters then self:finish_(q) end
			else count(ok, c.Counter or 1, c.InSequence) end
		elseif k == "CollectCoins" then
			if (c.DoNotPick and x.coins == 0) or (c.Maximum and x.coins <= c.Amount) or (c.Less and x.coins < c.Amount) then self:finish_(q) end
		elseif k == "Hit" then if c.FinishFirst and r.position == 1 and q.n >= c.BodiesToHit then self:finish_(q) end
		elseif k == "Score" then if r.score >= c.Score then self:finish_(q) end
		elseif k == "Jump" then if c.MostlyInAir and x.air > time / 2 then self:finish_(q) end
		elseif k == "UseBoostPad" then if (c.ExactCount and x.pads == c.Count) or (c.MaximumLimit and x.pads <= c.Count) then self:finish_(q) end
		elseif k == "RaceTime" then if (c.CountTimeLeft and r.left >= c.Time) or (not c.CountTimeLeft and time < c.Time) then self:finish_(q) end
		elseif k == "Drift" then if (c.FinishLineDrift and e.drift) or (c.MostlyDrifting and x.drift > time / 2) then self:finish_(q) end
		elseif k == "Destroy" then
			if c.Percent then
				local m = string.match(c.SmackableType, "^smck_block_(%a+)")
				local n = 0
				for _, b in x.smashed do if ofType(b, c.SmackableType) then n += 1 end end
				if (total[m] or 0) > 0 and 100 * n / total[m] > c.Percent then self:finish_(q) end
			end
		elseif k == "UseAbility" then if (c.DoNotUse and x.pads == 0) or (c.UseDifferent and powers >= c.Count) then self:finish_(q) end
		elseif k == "UsePowerUp" then
			if c.Ability then count(race.powers[POWER[c.Ability]] == true, c.Count, c.UseInRow)
			elseif c.UseInRow or c.UseAllDiffRaces then
				if powers == 0 and c.UseInRow then q.set = {} end
				for id in race.powers do put(q, id) end
				if #q.set >= c.Count then self:finish_(q) end
			elseif powers >= c.Count then self:finish_(q) end
		elseif k == "Get3Stars" then
			local ok = r.stars == 3 and (not c.NoSpecialAbility or x.abilities == 0) and (not c.NoPowerUp or powers == 0) and (not c.HeavilyDamaged or badly) and (not c.Respawns or x.respawns >= c.Respawns)
				and (not c.WithKart or self:kartIs(c.KartName))
			if ok and c.NumKarts then if put(q, info.kart) >= c.NumKarts then self:finish_(q) end
			elseif ok and c.NumCharacters then if put(q, info.bird) >= c.NumCharacters then self:finish_(q) end
			elseif not c.NumKarts and not c.NumCharacters then count(ok, c.Count or 1, c.Row) end
		elseif k == "AvoidObstacles" then
			if c.Percent then
				local m = c.SmackableType and string.match(c.SmackableType, "^smck_block_(%a+)")
				local n, hit = total[m or "all"], 0
				for _, b in race.blocks.list do if b.by == race.player.id and ofType(b, c.SmackableType) then hit += 1 end end
				if n > 0 and 100 * (n - hit) / n >= c.Percent then self:finish_(q) end
			end
		elseif k == "CollectFruit" then
			local n = if c.Fruit then x.fruit[string.lower(c.Fruit)] or 0 else x.all
			if (c.Less and n < c.Amount) or (c.Maximum and n <= c.Amount) or (c.Percentage and fruits > 0 and 100 * n / fruits >= c.Amount) then self:finish_(q)
			elseif c.MaxFruit then
				local mine, best = x.fruit[string.lower(c.MaxFruit)] or 0, true
				for kind, m in x.fruit do if kind ~= string.lower(c.MaxFruit) and m >= mine then best = false end end
				if best then self:finish_(q) end
			end
		elseif k == "WinWithDifferentKarts" then
			if (if c.Stars then r.stars >= c.Stars else r.won) and put(q, info.kart) >= c.NumKarts then self:finish_(q) end
		elseif k == "BeatScore" then count(r.score > (info.best or 0), c.NumTimes or 1)
		elseif k == "SpinAndWin" then if x.spun and (if c.Stars then r.stars >= c.Stars else r.position == 1) then self:finish_(q) end
		elseif k == "WinWithKart" then count(self:kartIs(c.Kart) and (if c.Stars then r.stars >= c.Stars else r.won), c.Count or 1) end
	end
	local out = {done = {}, save = {}, fresh = {}}
	for n, q in self.on do
		out.done[n], out.fresh[n] = q.done, q.fresh == true
		out.save[n] = if q.done then 0 elseif #q.set > 0 and q.c.keep then q.set elseif q.c.keep then q.n else 0
	end
	return out
end
-- KART_WHITE_2 -> kart_white_upgrade2
function Challenges:kartIs(name: string): boolean
	local bird, n = string.match(string.lower(name), "^kart_(.+)_(%d+)$")
	return bird ~= nil and self.info.kart == "kart_" .. bird .. "_upgrade" .. n
end

return Challenges
