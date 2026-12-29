--!native
-- One event: the karts, their drivers, the items on the road, positions, score. No drawing here.
local Blocks = require(script.Parent.Blocks)
local Boss = require(script.Parent.Boss)
local CarSim = require(script.Parent.CarSim)
local Damage = require(script.Parent.Damage)
local RaceAI = require(script.Parent.RaceAI)
local Score = require(script.Parent.Score)
local Scoring = require(script.Parent.Data.Scoring)
local TrackPath = require(script.Parent.TrackPath)
local UP = Vector3.yAxis
local T = require(script.Parent.Data.Tweakables).Powerup
local Powers = require(script.Parent.Powers)
local Surfaces = require(script.Parent.Data.Surfaces)
local STEP = CarSim.STEP
local BOOST_TIME = 15 -- seconds of the power-up (SetPowerUpActiveForDuration)
local PICKUP = 2 -- added to an item's own radius (CEnvObjectManager::Update)

local Race = {}
Race.__index = Race

local BIRDS = {"red", "yellow", "black", "blue", "white", "green", "orange", "pink", "big_red", "king_pig", "moustache_pig", "helmet_pig"}
-- The original lets opponents drive any kart of the episode (all levels and specials, but always with the stats of a kart without upgrades).
-- These three are the ones that are in Roblox so far; the rest comes with phase 6.
local KARTS = {"kart_red_upgrade1", "kart_pink_upgrade1", "kart_black_upgrade1"}
Race.Karts = KARTS
local COUNT = {TIME_ATTACK = 1, VERSUS = 2, BOSS_BATTLE = 2, BOSS_FRUIT_RUSH = 2, SLALOM = 1, JENGA = 1, INTRO = 1} -- karts, where the event does not say
local MARKS = {pickup_special_item_marker = true} -- items of the event files that are only marks: gems and gifts come with phase 5b
local HOTSPOTS = {ai_hotspot_small = 25, ai_hotspot_medium = 35, ai_hotspot_large = 50, ai_hotspot_extralarge = 65} -- how far away opponents see them
-- road blocks: short name, half width, height, middle (from the models)
local BLOCKERS = {smck_blocker_seedway2 = {"blocker", 7.4, 16, 0}, smck_blocker_sml = {"blocker_sml", 7.4, 9, -0.3}, smck_route_blocker = {"route_blocker", 12.1, 9, -0.3},
	smck_blocker_snow_a = {"blocker_snow_a", 7.1, 9, -0.2}, smck_blocker_air1_a = {"blocker_air1_a", 9, 70, 11.5}, smck_blocker_air1_b = {"blocker_air1_b", 9, 70, 2.6}}
local TOKENS = {pickup_seedrushtoken = {"banana", "melon", "strawberry"}, pickup_seedrushtoken_large = {"banana", "melon", "strawberry"}, pickup_seedrushtoken_snow = {"ice_cream", "ice_lolly", "ice_wafer"}}

-- How good the opponents are (CGame::CalcDifficultyAdjustFloat): the event's difficulty plus a bit more for every level the player's kart is
-- behind the event's level, up to four. An event that was already completed always uses the middle value.
local function behind(ev, kartLevel: number, completed: boolean?): number return if completed then 3 else math.clamp(ev.LevelIndex - kartLevel, 0, 4) + 1 end
function Race.Skill(ev, kartLevel: number, completed: boolean?): number
	return math.clamp(ev.Difficulty + ev.Adjust[behind(ev, kartLevel, completed)], 0, 1)
end
-- The time of Time Boom and the target of Fruit Splat depend on the same difference (CGame::CalcDifficultyAdjustEnum). Some events leave the
-- harder ones at 0; ours: then the nearest one that is set.
local function pick(list, i: number): number
	for d = 0, 4 do
		if (list[i - d] or 0) > 0 then return list[i - d] end
		if (list[i + d] or 0) > 0 then return list[i + d] end
	end
	return 0
end

local function shuffle(rng, t)
	for i = #t, 2, -1 do local j = rng:NextInteger(1, i) t[i], t[j] = t[j], t[i] end
	return t
end

-- opts: {event, data (track data module), collision, models (kart name -> model module), itemRadius, seed, playerKart, playerBird, mods,
--        kartLevel (value level of the player's kart: 1 = starter kart without upgrades), completed (event done before)}
function Race.new(opts)
	local self = setmetatable({karts = {}, items = {}, clock = 0, accum = 0, state = "Sling", collision = opts.collision, event = opts.event, mode = opts.event.Mode, fruit = 0}, Race)
	local rng = Random.new(opts.seed or os.clock() * 1e6)
	local ev = opts.event
	-- the lines of the track. The first one that is in use is the measure for everybody's place in the race; every opponent keeps to one of them, drawn
	-- by lot with the weights of the event (CGame::SetupEnvironmentSplines, CRaceAI::Process). An event that names none uses all of them alike.
	local weights = {}
	for _, l in ev.Lines do if opts.data.Splines[l[1]] then table.insert(weights, l) end end
	if #weights == 0 then
		local names = {}
		for n in opts.data.Splines do if string.find(n, "^race_") then table.insert(names, n) end end
		table.sort(names)
		for _, n in names do table.insert(weights, {n, 1, 1}) end
	end
	local open = {}
	for _, l in weights do if l[2] > 0 or l[3] > 0 then table.insert(open, l) end end
	if #open == 0 then open = {weights[1]} end
	local paths = {}
	local function line(n: string) paths[n] = paths[n] or TrackPath.new(opts.data, n) return paths[n] end
	self.path = line(open[1][1])
	self.lines = {}
	for _, l in open do table.insert(self.lines, line(l[1])) end
	self.hotspots, self.gates, self.spots, self.boss = {}, {}, {}, false
	self.startDist, self.startPos, self.startDir = self.path:Start()
	self.finishDist = self.path:Track(self.path:Helper("spline_finishline") or self.path.P[#self.path.P], true)
	-- ours: where the road behind the finish ends. The line goes on over nothing on some tracks (second stunt track: 60 further)
	self.roadEnd = self.path.Total
	while self.roadEnd > self.finishDist + 5 do
		local hit, _, surface = self.collision:Any(self.path:At(self.roadEnd) + UP * 4, UP * -14)
		if hit and Surfaces[surface].Drivable then break end
		self.roadEnd -= 5
	end
	self.path.index = 1
	local level = behind(ev, opts.kartLevel or 1, opts.completed)
	self.total, self.target = pick(ev.Timers, level), pick(ev.Fruit, level)
	self.left = self.total
	self.blocks = Blocks.new(self.collision, ev.Difficulty, rng)
	-- items
	local lines, lastFruit = {}, nil
	for _, it in ev.Items do
		local kind, name = it[1], it[2]
		if MARKS[kind] then continue end
		if not opts.data.Splines[name] then continue end
		lines[name] = lines[name] or TrackPath.new(opts.data, name)
		for i = 0, it[7] - 1 do
			local stripe, bar = it[6] == "stripe", it[6] == "bar"
			local p, dir = lines[name]:ItemPoint(it[3], it[4], if stripe then i * it[8] else 0, if bar then i * it[8] else 0)
			local hit, n = self.collision:Ray(p, UP * -20)
			if not hit then hit, n = self.collision:Ray(p + UP * 10, UP * -20) end
			n = n or UP
			local right = n:Cross(dir).Unit
			local pos = (hit or p) + UP * (it[5] + (if it[6] == "tower" then i * it[8] else 0))
			if HOTSPOTS[kind] then
				table.insert(self.hotspots, {pos = pos, radius = HOTSPOTS[kind]})
				continue
			end
			if kind == "slalom_gate" then
				local colour, half, fwd = if #self.gates % 2 == 0 then "blue" else "red", it[9] / 2, right:Cross(n)
				local gate = {left = pos - right * half, right = pos + right * half, penalty = it[10], cols = it[11], rows = it[12], colGap = it[13], rowGap = it[14], coins = {}}
				gate.dist = self.path:Track((gate.left + gate.right) / 2, true)
				table.insert(self.gates, gate)
				self.blocks:Post("post_" .. colour .. "_left", gate.left + n * 4.6, right, n, fwd)
				self.blocks:Post("post_" .. colour .. "_right", gate.right + n * 4.6, right, n, fwd)
				continue
			end
			if kind == "structure" or kind == "tower" or kind == "smck_tnt_box_large" then
				local fwd, first = right:Cross(n), #self.blocks.list + 1
				if kind == "smck_tnt_box_large" then self.blocks:Tnt(pos, right, n, fwd) else self.blocks:Structure(it[9], it[10], pos, right, n, fwd) end
				for b = first, #self.blocks.list do -- the opponents drive round them
					local block = self.blocks.list[b]
					block.item = {kind = "block", pos = block.pos, solid = true, radius = block.half.X + PICKUP, active = true}
					table.insert(self.items, block.item)
				end
				continue
			end
			if TOKENS[kind] then
				local kinds = TOKENS[kind]
				local f = kinds[rng:NextInteger(1, 3)]
				while f == lastFruit do f = kinds[rng:NextInteger(1, 3)] end
				lastFruit = f
				table.insert(self.items, {kind = f, fruit = true, pos = pos, right = right, up = n, fwd = right:Cross(n), radius = (opts.itemRadius[f] or 0) + PICKUP, active = true})
				continue
			end
			local short = if kind == "pickup_coin" then "coin" elseif kind == "boost_pad" then "boost_pad" else assert(BLOCKERS[kind], "unknown item " .. kind)[1]
			local wall = BLOCKERS[kind]
			if short == "coin" and #self.gates > 0 then table.insert(self.gates[#self.gates].coins, #self.items + 1) end
			table.insert(self.items, {kind = short, pos = pos, right = right, up = n, fwd = right:Cross(n), solid = wall ~= nil, radius = (opts.itemRadius[short] or 0) + PICKUP, active = true})
			if wall then -- a wall that cannot be broken
				local f, w, h = right:Cross(n), wall[2], wall[3]
				for _, z in {-0.9, 0.9} do
					local c = pos + f * z + right * wall[4]
					self.collision:AddQuad(c - right * w, c + right * w, c + right * w + n * h, c - right * w + n * h, 9)
				end
			end
		end
	end
	-- gems, and now and then a gift box, lie where a coin would (CGame::SetupEnvironmentMarkup)
	self.gems, self.gift, self.powers = 0, false, {}
	if opts.finds then
		local coins = {}
		for i, it in self.items do if it.kind == "coin" then table.insert(coins, i) end end
		local function swap(kind: string)
			if #coins == 0 then return end
			local it = self.items[table.remove(coins, rng:NextInteger(1, #coins))]
			it.kind, it.radius = kind, (opts.itemRadius[kind] or 1) + PICKUP
		end
		for _ = 1, opts.finds.gems do swap("gem") end
		if opts.finds.gift then swap("gift") end
	end
	self.path.index = 1
	table.sort(self.gates, function(a, b) return a.dist < b.dist end)
	-- karts: the player in the middle, opponents alternating left and right
	local def = Boss.Defs[ev.Boss]
	if not (def and (ev.Mode == "BOSS_BATTLE" or ev.Mode == "BOSS_FRUIT_RUSH")) then def = nil end
	local kinds, birds = shuffle(rng, table.clone(opts.kartPool or KARTS)), {}
	for _, b in BIRDS do if b ~= opts.playerBird then table.insert(birds, b) end end
	shuffle(rng, birds)
	if ev.Intro == 3 then table.insert(birds, 1, table.remove(birds, table.find(birds, "helmet_pig"))) end -- the first opponent is the minion pig (CGameModeIntro3::GetAICharacter)
	if def then kinds, birds = {def.Kart}, {def.Bird} end -- the champion in his own kart
	local guests = opts.guests -- Multiplayer: the other karts belong to players on other devices
	self.party = guests ~= nil
	local count = if guests then #guests + 1 else opts.count or (if ev.KartCount > 0 then ev.KartCount else COUNT[ev.Mode]) or 8
	self.skill, self.difficulty = Race.Skill(ev, opts.kartLevel or 1, opts.completed), opts.difficulty
	if opts.difficulty then -- Versus: easy, medium or hard is chosen before. DERIVED: they are the event's own steps 2 to 4, and the winnings go by the player's kart
		self.skill, self.level = math.clamp(ev.Difficulty + ev.Adjust[opts.difficulty + 1], 0, 1), opts.kartLevel or 1
	end
	local side, sign = 0, 1
	for i = 1, count do
		local isPlayer = i == 1
		local guest = if guests and not isPlayer then guests[i - 1] else nil
		local bot = if guest and guest.mine then guest else nil -- a bot that is driven on this device (Online)
		local name = if isPlayer then opts.playerKart elseif guest then guest.kart else kinds[(i - 2) % #kinds + 1]
		local spec = CarSim.Spec(name, if isPlayer and opts.mods then opts.mods else {Strength = 0, Acceleration = 0, TopSpeed = 0, Handling = 0})
		local kart = {id = i, name = name, guest = if bot then nil else guest, remote = if bot then bot.index else nil, bird = if isPlayer then opts.playerBird elseif guest then guest.bird else birds[i - 1], car = CarSim.new(spec, opts.models[name], self.collision), path = self.path:Cursor(),
			lateral = 0, dist = self.startDist, dir = self.startDir, position = i, place = side * sign, coins = 0, uses = 1, noGround = 0, onPad = false,
			stats = {bumped = 0}}
		kart.car.bossRace = isPlayer and def ~= nil -- against a champion a bump takes the steering away for a moment (CCar::Integrate)
		if guests then -- everybody sees the same row at the start
			local n = if guest then guest.index else opts.index or 1
			kart.place = (n // 2) * 4 * (if n % 2 == 0 then -1 else 1)
		end
		if isPlayer then self.player = kart elseif not guest or bot then
			local n = i - 1 -- CGameModeManager::InitialiseCars
			local skill = math.clamp(self.skill + (1 - 2 * n / 8) * (if ev.Mode == "SEED_RUSH" then 0.1 else 0.2), 0, 1)
			local s = 1 - math.clamp(math.max(n - 3, 0) / 5 - rng:NextNumber(0, 0.2), 0, 1)
			-- a single opponent is only held back or helped when the player's kart is more than two levels behind the event
			local own = self.path
			if #open > 1 then
				local sum = 0
				for _, l in open do sum += l[2] + (l[3] - l[2]) * skill end
				local r = rng:NextNumber(0, sum)
				for _, l in open do
					r -= l[2] + (l[3] - l[2]) * skill
					if r <= 0 then own = line(l[1]) break end
				end
			end
			if own ~= self.path then kart.line = own:Cursor() end
			kart.lane = own
			kart.ai = RaceAI.new(kart, own, skill, (n > 3 and ev.Mode ~= "SEED_RUSH") or (count == 2 and level > 3 and not def and ev.Mode ~= "SEED_RUSH"), s, rng, ev.Track)
			if def then
				kart.boss = Boss.new(self, kart, def, rng)
				kart.ai.slingDelay = 0 -- Catapult_Min_Delay, Catapult_Max_Delay
			end
			kart.car.ai, kart.car.grip = true, 1 + 0.5 * kart.ai.skill -- 1.8.7 CCar::Integrate: better drivers have more grip
		end
		kart.uses = Powers.Uses(kart.bird)
		kart.damage = Damage.new(name, opts.models[name], spec.m_fFragility, not isPlayer and def ~= nil, rng)
		kart.car.damage = kart.damage
		if i == 1 then side += 4 elseif sign > 0 then side += 4 end
		sign = -sign
		if i == 1 then sign = -1 end
		self.karts[i] = kart
	end
	-- the row at the start fits between the edges of the road (ours: the new tracks are narrower there)
	do
		local l, r = self.path:MinWidths(self.startDist, self.startDist + 12)
		for _, k in self.karts do k.place *= math.min(1, math.max((if k.place < 0 then l else r) - 2.5, 5) / 16) end
	end
	local cars = {}
	for i, k in self.karts do cars[i] = k.car end
	for _, c in cars do c.rivals = cars end
	self.rng, self.score = rng, Score.new(ev)
	self.player.sides = {}
	for _, l in weights do if l[1] ~= self.path.name then table.insert(self.player.sides, {path = TrackPath.new(opts.data, l[1])}) end end
	self.tries = 4 -- Jenga
	self:ToStart()
	return self
end

-- where a kart is along its own line
local function onLine(k)
	if k.line then
		k.ld, k.ldir = k.line:Track(k.car.pos)
		k.llat = k.line:Lateral(k.car.pos, k.ld)
		k.lside = k.line.Upv[k.line.index]:Cross(k.ldir).Unit
		k.on = {path = k.line, dist = k.ld}
	else k.ld, k.ldir, k.llat, k.lside = k.dist, k.dir, k.lateral, k.side end
end

function Race:Place(k) onLine(k) end

-- On another road of the track the distance comes from there: all roads of a track have the same number of points, and points with the same number belong
-- together. Without this a kart on a side road would seem to stand still, and would never finish where the roads meet again far ahead.
function Race:alongside(k, line, dist: number)
	local main, i = self.path, line.index
	if #line.P ~= #main.P or (k.car.pos - line:At(dist)).Magnitude > (k.car.pos - main:At(k.dist)).Magnitude - 3 then return end
	local t = math.clamp((dist - line.D[i]) / math.max(line.D[i + 1] - line.D[i], 1e-6), 0, 1)
	k.dist, k.path.index = main.D[i] + (main.D[i + 1] - main.D[i]) * t, i
	k.lateral = main:Lateral(k.car.pos, k.dist)
end

function Race:ToStart()
	-- the start (CXGSFE_InGameScreen::Process): touching the slingshot starts a countdown from 2 to -1, 1.3 a second
	self.count, self.touched, self.go, self.bandOff = 2, false, false, 0
	for _, k in self.karts do
		k.car:EnterSling(self.startPos, self.startDir, k.place)
		k.side = UP:Cross(self.startDir).Unit
		k.launched, k.finished, k.ability, k.wrecked = false, nil, nil, nil
		k.damage:Restore()
		k.path.index = 1
		k.dist, k.dir = self.startDist, self.startDir
		k.ld, k.ldir, k.llat, k.lside, k.on = k.dist, k.dir, 0, k.side, nil
		if k.line then k.line.index = 1 end
	end
	self.flying = nil
	if self.mode == "INTRO" then -- no slingshot: the kart simply rolls off (CGameModeIntro::Update)
		local k, hit, n = self.player, self.collision:Ray(self.startPos + UP * 2, UP * -12)
		k.car.sling = nil
		k.car:Place(hit or self.startPos, self.startDir, n or UP, 1)
		k.launched, self.touched, self.go, self.count, self.state = true, true, true, -1, "Race"
	end
end

function Race:Touch() if not self.party then self.touched = true end end
function Race:Go() self.touched = true end -- Multiplayer: the server starts the countdown for all

-- a guest's kart: driven here as well, and pulled gently to where its player says it is
function Race:follow(k, dt: number): number
	local m, car = k.guest.last, k.car
	if not m then return 0 end
	local to = m.pos + m.vel * math.min(os.clock() - m.at, 0.3)
	local off = to - car.pos
	if off.Magnitude > 12 then
		car.pos, car.rot, car.vel = to, m.rot, m.vel
		car.lastPos, car.lastRot = car.pos, car.rot
	else
		car.pos += off * math.min(7 * dt, 1)
		car.vel = car.vel:Lerp(m.vel, math.min(9 * dt, 1))
		car.rot = car.rot:Lerp(m.rot, math.min(9 * dt, 1))
	end
	car:setAxes()
	if m.uses < k.uses and not k.ability then Powers.Use(self, k) end
	k.uses = m.uses
	return m.steer
end
-- a bot of a player who has left goes on here
function Race:Adopt(k, index: number?)
	k.guest, k.remote, k.line, k.lane = nil, index, nil, self.path
	k.ai = RaceAI.new(k, self.path, self.skill, false, 0.5, self.rng, self.event.Track)
	k.car.ai, k.car.grip = true, 1 + 0.5 * k.ai.skill
end
function Race:GuestDone(k, time: number)
	if k.finished then return end
	k.finished = math.max(time, 0.01)
	self.done = (self.done or 0) + 1
	k.position = self.done
end

-- the King Sling throws further
function Race:SlingForce(kart): number return if kart == self.player and self.powers.PW01 then T.King_Sling_Force_Multiplier else 1 end
-- Letting go before "go" (CCar::SetInSlingshot): the kart spins out, starts with 0.8 of the force, and the race begins for everybody
function Race:Launch(kart, power: number)
	local king = kart == self.player and self.powers.PW01
	kart.car:Launch(power, (if kart == self.player and not self.go then 0.8 else 1) * self:SlingForce(kart))
	kart.launched = true
	if kart == self.player then
		if not self.go then
			local early = math.floor(self.count + 1)
			kart.car:Spin(2 + early, 2 + early)
			self.early, self.count, self.go, self.touched = true, -1, true, true
		end
		self.state, self.bandOff = "Race", if king then T.King_Sling_Catchup_Disabled_Time else 5
		if self.powers.PW03 then self.boostLeft, kart.car.boost = BOOST_TIME, true end
	end
end

-- a power-up chosen at the slingshot: PW01 King Sling, PW02 repair, PW03 boost
function Race:Power(id: string) self.powers[id] = true end
-- repair (CCar::UpdatePowerups): every 2 s it looks for damage; with more than one part gone the whole kart is mended a second later
function Race:powerups(dt: number, events)
	local k = self.player
	if self.boostLeft then
		self.boostLeft -= dt
		if self.boostLeft <= 0 or k.finished then self.boostLeft, k.car.boost = nil, false end
	end
	if self.powers.PW02 and k.launched and not k.finished then
		if self.mending then
			self.mending -= dt
			if self.mending <= 0 then
				self.mending, self.look = nil, 0
				for _, p in k.damage.parts do p.off = nil end
				k.damage:Restore()
				table.insert(events, {"repair", k.id})
			end
		else
			self.look = (self.look or 0) + dt
			if self.look > T.Autorepair_Start_Delay then
				self.look = 0
				local gone = 0
				for _, p in k.damage.parts do if p.off then gone += 1 end end
				if gone > T.Autorepair_Damaged_Pieces then self.mending = T.Autorepair_VFX_Delay end
			end
		end
	end
end

-- does a road block stand on this line a little way ahead?
function Race:closed(path, d: number): boolean
	for _, it in self.items do
		if it.solid and it.kind ~= "block" then
			local at = path:Cursor():Track(it.pos, true)
			if at > d - 10 and at < d + 80 and (path:At(at) - it.pos).Magnitude < 10 then return true end
		end
	end
	return false
end

function Race:Respawn(kart)
	local path, d = self.path, kart.dist
	if kart.on and not self:closed(kart.on.path, kart.on.dist) then path, d = kart.on.path, kart.on.dist end
	-- ours: put back a second time at nearly the same place means it cannot get away from there, so every further time 25 more ahead
	kart.again = if kart.backAt and math.abs(kart.dist - kart.backAt) < 60 then kart.again + 1 else 0
	kart.backAt = kart.dist
	kart.backs = (kart.backs or 0) + 1
	-- karts made for flying start again 50 before the place and faster (CCar::Respawn)
	local flies = kart.car.spec.m_fAirborneSteerScale > 0
	if flies and kart.again == 0 then d = math.max(d - 50, 0) end
	if kart.again > 1 then d = math.min(d + 25 * (kart.again - 1), path.Total - 12) end
	for _ = 1, 10 do -- not inside a road block
		local at, free = path:At(d), true
		for _, it in self.items do if it.solid and it.kind ~= "block" and (it.pos - at).Magnitude < 9 then free = false end end
		if free then break end
		d -= 3
	end
	-- not over a gap, on a boost pad or in a loop: on along the line until there is ordinary road under it, and 5 further (CSpline::GetSafePos; not for flying karts)
	local moved = false
	local function ground(at: number)
		local q, _, up = path:At(at)
		local hit, n, surface = self.collision:Ray(q + up * 2, up * -40)
		return if hit and Surfaces[surface].PutBack then hit else nil, n
	end
	while not flies and d < path.Total - 12 and not ground(d) do
		d += 2
		moved = true
	end
	if moved and ground(d + 5) then d += 5 end
	local p, dir = path:At(d)
	local hit, n = ground(d)
	kart.car:Place(hit or p, dir, n or UP, if flies then 30 else 20)
	kart.noGround, kart.car.respawn, kart.respawned, kart.wrecked = 0, false, true, nil
	kart.damage:Restore()
	if kart.boss then kart.boss:Reset() end
	kart.car.ghost = 2 -- cannot touch the others for 2 s (CCar::Respawn)
	if kart == self.player then self.score:Break() end
end

-- The player may take a side route (the other race lines of the track). On it, the direction of the road and the place to be put back come from
-- that line (CCar::GetSpline: the nearest one); how far along the race the kart is still comes from the main line.
function Race:sideRoute(k, dt: number)
	k.on, k.look = nil, (k.look or 0) - dt
	local gap = (k.car.pos - self.path:At(k.dist)).Magnitude
	for _, s in k.sides do
		s.dist, s.dir = s.path:Track(k.car.pos, k.look < 0)
		local g = (k.car.pos - s.path:At(s.dist)).Magnitude
		if g < gap - 3 then k.on, gap = s, g end
	end
	if k.look < 0 then k.look = 0.5 end
	if k.on then k.dir = k.on.dir end
end

-- The bird's special power (Powers)
function Race:CanUseAbility(kart) return Powers.Can(kart) end
function Race:Charges(kart): number return Powers.Uses(kart.bird) end
function Race:UseAbility(kart): boolean
	if not Powers.Can(kart) then return false end
	Powers.Use(self, kart)
	return true
end
-- 1 = ready, falls to 0 while in use
function Race:AbilityCharge(kart): number
	local a = kart.ability
	if a and not (a.def.again and kart.uses > 0 and a.time >= a.def.again) then return math.max(1 - a.time / a.def.time, 0) end
	return if Powers.Defs[kart.bird] and kart.uses > 0 then 1 else 0
end

-- Whoever touches Stella's bubble is hurled away (CStellaDefenceShield::ShieldCollision, ApplyBounceAwayForce)
function Race:shield(k)
	local def = k.ability and k.ability.def
	if not def then return end
	local centre = k.car.pos + k.car.up * (def.float or 0)
	for _, o in self.karts do
		if o ~= k and o.launched and o.car.ghost <= 0 then
			local d = o.car.pos - centre
			if d.Magnitude < def.shield + o.car.halfWidth then
				local away = (o.car.pos - k.car.pos)
				o.car.vel += (if away.Magnitude > 0.1 then away.Unit else k.side) * (def.bounce * STEP)
				o.car.sinceBump, o.car.hitter = 0, k.car
			end
		end
	end
end

-- parts coming loose or off, and the bird thrown out (CheckDetachState): points for damage done by the player
function Race:broken(k, events)
	local mine = k ~= self.player and k.car.hitter == self.player.car
	for _, e in k.damage.events do
		if e[1] == "part" and mine and k.car.sinceBump <= 2 * STEP then self.score:Damage(1 / #k.damage.parts) end
		if e[1] == "wreck" then
			k.wrecked, k.ability, k.boosted, k.held = 2, nil, nil, nil
			k.car.shield, k.car.gravityShare, k.car.downShare, k.car.safe, k.car.helmets = nil, nil, nil, nil, nil
			if mine and k.car.sinceBump <= 5 then self.score:Destroy() self.trashed = (self.trashed or 0) + 1 end
			if k.boss then self.score:Champion() end
		end
		table.insert(events, {e[1], k.id, e[2], e[3]})
	end
	k.damage.events = {}
end

function Race:items_(kart, events)
	local car, pad = kart.car, false
	for i, it in self.items do
		if it.active and it.radius > 0 then
			local d = it.pos - car.pos
			if math.abs(d.X) < it.radius and math.abs(d.Z) < it.radius and d.Magnitude < it.radius then
				if it.kind == "boost_pad" then pad = true
				elseif it.fruit and not kart.finished then -- opponents take fruit away; it only counts for the player
					it.active, it.takenBy = false, kart
					if kart == self.player then
						local coin = self.fruit >= self.target -- past the target they are coins (CPickupSeedRushToken::ShowCoins)
						if coin then
							kart.coins += 1
							self.score:Coin()
						end
						self.fruit += 1
						table.insert(events, {if coin then "coin" else "fruit", i})
						if self.fruit == self.target then table.insert(events, {"swap"}) end
					else table.insert(events, {"lost fruit", kart.id}) end
				elseif (it.kind == "gem" or it.kind == "gift") and kart == self.player and not kart.finished then
					it.active, it.takenBy = false, kart
					if it.kind == "gem" then self.gems += 1 else self.gift = true end
					table.insert(events, {it.kind, i})
				elseif it.kind == "coin" and kart == self.player and not kart.finished then -- only players collect coins
					it.active, it.takenBy = false, kart
					kart.coins += 1
					self.score:Coin()
					table.insert(events, {"coin", i})
				end
			end
		end
	end
	if pad and not kart.onPad then
		if kart == self.player and not kart.finished then self.score:Pad() end
		table.insert(events, {"pad", kart.id})
	end
	kart.onPad, car.padBoost = pad, pad
end

-- Slalom (CGameModeSlalom::Update): past a gate but not between its posts costs time, takes its coins away and drops TNT on the road ahead
function Race:checkGates(k, events)
	for _, g in self.gates do
		if g.done or k.dist <= g.dist then continue end
		g.done = true
		local across, p = g.right - g.left, k.car.pos
		if across:Dot(p - g.left) >= 0 and -across:Dot(p - g.right) >= 0 then
			self.passed = (self.passed or 0) + 1
			table.insert(events, {"gate", true})
			continue
		end
		self.missed = (self.missed or 0) + 1
		self.left -= g.penalty
		for _, i in g.coins do self.items[i].active, self.items[i].gone = false, true end
		table.insert(events, {"gate", false, g})
		local d = math.min(k.dist + k.car.speed * 1.5, self.path.Total - 5)
		local l, r = self.path:MinWidths(d, d)
		local spread = g.rows / 2 * g.rowGap
		local lateral = math.clamp(k.lateral, math.min(spread - l, 0), math.max(r - spread, 0))
		for c = 0, g.cols - 1 do
			for i = 0, g.rows - 1 do
				local at, dir, up = self.path:At(d + (c - g.cols / 2) * g.colGap, lateral + (i - g.rows / 2) * g.rowGap)
				local hit, n = self.collision:Ray(at + up * 6, up * -30)
				n = n or up
				local side = n:Cross(dir).Unit
				self.blocks:Box((hit or at) + UP * 6.5, side, n, side:Cross(n))
			end
		end
	end
end

-- steer, brake: the player's input. Returns a list of things that happened, for sound and effects.
function Race:Update(dt: number, steer: number, brake: number)
	dt = math.min(dt, 0.1)
	-- Chuck: the world runs at 1/2.5, his kart three times as fast in it (CSpeedAbility)
	local fast = self.player.ability and self.player.ability.def.fast and self.player.ability.def
	self.slow = if fast then fast.slow else 1
	dt /= self.slow
	local events = {}
	if not self.touched or self.flying then return events end
	if not self.go then
		self.count -= 1.3 * dt
		self.go = self.count <= -1
	else
		self.clock += dt
		if not self.player.finished then self.left -= dt end
	end
	self.bandOff = math.max(self.bandOff - dt, 0)
	self:powerups(dt, events)
	for _, k in self.karts do
		local car = k.car
		k.respawned = false
		if not k.launched then
			if k.guest then
				if k.guest.last then
					self:Launch(k, 1)
					k.car.pos = k.guest.last.pos + Vector3.new(0, 20, 0) -- far enough off to be put in its place at once
				end
			elseif k.ai and k.ai:Sling(dt, self.go) then self:Launch(k, math.min(car.sling.offset.Magnitude / 8.4, 1)) end
		else
			k.dist, k.dir = k.path:Track(car.pos)
			k.lateral = self.path:Lateral(car.pos, k.dist)
			if k.sides and #k.sides > 0 and not k.finished then
				self:sideRoute(k, dt)
				if k.on then self:alongside(k, k.on.path, k.on.dist) end
			elseif k.ai and k ~= self.player and k.line then
				self:alongside(k, k.line, (k.line:Track(car.pos)))
			end
			k.side = self.path.Upv[k.path.index]:Cross(k.dir).Unit
			if k.ai and k ~= self.player then onLine(k) else k.ld, k.ldir, k.llat, k.lside = k.dist, k.dir, k.lateral, k.side end
			car.trackDir, car.trackUp = k.ldir, if k.on then k.on.path.Upv[k.on.path.index] else self.path.Upv[k.path.index]
			local s, b = steer, brake
			if k.guest then s, b = self:follow(k, dt), 0
			elseif k.finished and k.finishBrake then s, b = if k.lateral > 0 then 1 else -1, 1
			elseif k.wrecked then -- nobody at the wheel; after 2 s the kart is put back
				s, b = 0, 0
				k.wrecked -= dt
				if k.wrecked <= 0 then car.respawn = true end
			elseif k.ai then
				s, b = k.ai:Update(dt, self)
				if k ~= self.player and self.event.Intro ~= 1 and Powers.Wants(self, k, dt) then Powers.Use(self, k) end
			end
			if k.calm then k.calm -= dt if k.calm <= 0 then k.calm = nil end end
			k.damage.safe = k.guest ~= nil or k.finished ~= nil or k.calm ~= nil or self.event.Intro == 1 -- nothing breaks in the first two intro races
			car.push2, car.camBehind = nil, (car.camBehind or 0) * (if k.ability and k.ability.def.far then 1 else math.max(1 - 4 * dt, 0))
			if k.ability then
				k.ability.time += dt
				local def = k.ability.def
				if k.ability.time >= def.time then
					if def.boost > def.time then k.boosted = {left = def.boost - def.time, force = def.force} end
					Powers.End(self, k, events)
				else
					Powers.Update(self, k, dt, events)
					if k.ability.time < def.boost then car.push2 = def.force end
					s *= def.steer
					car.camBehind += (def.cam - car.camBehind) * math.min(4 * dt, 1)
				end
			elseif k.boosted then
				k.boosted.left -= dt
				car.push2 = k.boosted.force
				if k.boosted.left <= 0 then k.boosted = nil end
			end
			if k.boss and not k.wrecked then k.boss:Update(dt) self.boss = true end
			if k.stuck then s *= k.stuck.steer end
			k.steer = s
			-- flying past the soft walls of a sky track: the kart turns back towards the road by itself (CCar::IntegrateSteering, surface 30)
			if k == self.player and not k.finished and car.airTime > 0.1 and self.collision:SoftWall(self.path:At(k.dist), car.pos) then
				local to = self.path:At(math.min(k.dist + 50, self.path.Total - 1)) - car.pos
				to -= car.trackDir:Cross(UP:Cross(car.trackDir)).Unit * to:Dot(car.trackDir:Cross(UP:Cross(car.trackDir)).Unit)
				local f, r = to:Dot(car.fwd), to:Dot(car.right)
				local low, _, below = self.collision:Any(car.pos, UP * -400)
				local share = if low and Surfaces[below].Drivable then math.min((car.pos.Y - low.Y - 5) * 0.2, 1) else 1
				s = math.clamp(s + (if f > 1e-5 then math.atan(r / f) elseif r <= 0 then -math.pi / 2 else math.pi / 2) * share * 5, -1, 1)
			end
			car:Frame(dt, s, b)
			self:items_(k, events)
			if k == self.player and not k.finished then
				self.score:Update(car)
				if #self.gates > 0 then self:checkGates(k, events) end
			end
		end
	end
	self.accum += dt
	self.blocks.events = {}
	while self.accum >= STEP do
		self.accum -= STEP
		for _, k in self.karts do
			if k.launched then
				local a = k.ability and k.ability.def
				if a and a.fast then
					local from, turn = k.car.pos, k.car.rot
					local n = if k == self.player then a.fast else 1
					k.extra = if k == self.player then 0 else (k.extra or 0) + a.fast / a.slow - 1
					if k.extra >= 1 then n, k.extra = 2, k.extra - 1 end
					for _ = 1, n do k.car:Step() end
					k.car.lastPos, k.car.lastRot = from, turn -- drawn between where the step began and ended
				else k.car:Step() end
				Powers.Step(self, k)
				k.damage:Step(k.car)
				if #k.damage.events > 0 then self:broken(k, events) end
			end
		end
		for _, k in self.karts do
			if k.boss then k.boss:Step(STEP) end
			if k.car.shield then self:shield(k) end
		end
		self.blocks:Step(self.karts)
		if self.boss then Boss.Things(self, STEP, events) end
		for i = 1, #self.karts do
			local a = self.karts[i]
			if a.launched then
				for j = i + 1, #self.karts do
					local b = self.karts[j]
					if b.launched and CarSim.Collide(a.car, b.car) then
						table.insert(events, {"bump", a.id, b.id})
					end
				end
			end
		end
	end
	for _, e in self.blocks.news do table.insert(events, e) end
	self.blocks.news = {}
	for _, e in self.blocks.events do
		if e[2].item then e[2].item.active = false end
		if e[1] == "boom" and e[2].power then Powers.Blast(self, e[2], events) end
		table.insert(events, e)
	end
	for _, k in self.karts do
		local car = k.car
		car.accum = self.accum
		if k.launched then
			k.noGround = if car.groundDist2 == 1000 then k.noGround + dt else 0 -- 1000 stands for nothing at all below; the sky tracks have long jumps over nothing
			if k.guest then car.respawn = false
			elseif car.respawn or (k.noGround > 6 and (car.pos - self.path:At(k.dist)).Magnitude > 60) then self:Respawn(k) table.insert(events, {"respawn", k.id}) end
			if self.mode == "JENGA" then
				if k.dist >= self.path.Total - 2 and not self.flying then -- off the ramp: from here on it is up to Jenga
					self.flying = true
					table.insert(events, {"fly"})
				end
			elseif not k.finished and not k.guest and k.dist >= self.finishDist - 0.5 then
				k.finished = self.clock
				self.done = (self.done or 0) + 1
				k.position = self.done
				table.insert(events, {"finish", k.id})
				if k == self.player then -- the computer drives on (as in the original)
					self.state, self.finishClock = "Finished", self.clock
					local gap = 0
					if k.position == 1 and #self.karts > 1 then
						gap = math.huge
						for _, o in self.karts do if o ~= k then gap = math.min(gap, k.dist - o.dist) end end
						gap = math.clamp(gap, 0, 1000)
					end
					self.won = if self.mode == "TIME_ATTACK" or self.mode == "SLALOM" then self.left >= 0 elseif self.mode == "SEED_RUSH" then self.fruit >= self.target elseif self.mode == "VERSUS" or self.mode == "BOSS_BATTLE" then k.position == 1 elseif self.mode == "BOSS_FRUIT_RUSH" then k.position == 1 and self.fruit >= self.target else k.position <= (if self.event.Intro == 3 then 1 else 3) -- the third intro race must be won
					self.score:Finish(self, k.position, gap)
					k.ai = RaceAI.new(k, self.path, 0.5, false, 0, self.rng, self.event.Track)
				end
			end
			if k.finished and k.dist > self.roadEnd - 60 then k.finishBrake = true end
			if k.finished and car:WheelsDown() > 0 then -- ours: slow enough to stop before the road ends (the fast karts of the stunt tracks drove off it)
				local most = math.sqrt(90 * math.max(self.roadEnd - 20 - k.dist, 0))
				if car.vel.Magnitude > most then car.vel *= most / car.vel.Magnitude end
			end
		end
	end
	-- positions (CGame::CalculateRacePositions): finished karts keep theirs, the rest by distance
	local order = {}
	for _, k in self.karts do if not k.finished then table.insert(order, k) end end
	table.sort(order, function(a, b) return if a.dist == b.dist then a.id < b.id else a.dist > b.dist end)
	for i, k in order do k.position = (self.done or 0) + i end
	return events
end

-- Jenga is decided after the flight: points for what has fallen, won when no pig is left
function Race:JengaDone(points: number, pigs: number)
	local k = self.player
	self.points, self.pigs, self.won = points, pigs, pigs == 0
	k.finished, k.position, self.state, self.finishClock = self.clock, 1, "Finished", self.clock
end

-- Score, stars and coins at the end (playerscoresystem.xml, the event's star limits, CMetagameManager::CalcEarnings)
function Race:Result()
	local p, parts = self.player, self.score:Parts()
	local score = math.floor((self.score:Total() + (self.score.final or 0)) / 10 + 0.5) * 10
	local stars = 0
	for i, limit in self.event.Stars do if score >= limit then stars = i end end
	-- the winnings go by place; time and fruit are turned into one of eight places (CMetagameManager::CalcEarnings)
	local e, n, place, extra = Scoring.Earnings, #self.karts, p.position, 0
	local missed = if self.mode == "TIME_ATTACK" or self.mode == "SLALOM" then -self.left / self.total elseif self.mode == "SEED_RUSH" then 1 - self.fruit / self.target else nil
	if missed then n, place = 8, if missed <= 0 then 1 else math.clamp(math.floor(1 + 7 * missed) + 1, 1, 8) end
	if self.mode == "TIME_ATTACK" or self.mode == "SLALOM" then extra = math.max(math.floor(self.left), 0) * 10 end -- 10 coins for every second left
	local total = e.m * (self.level or self.event.LevelIndex) ^ e.t + e.c
	local share = if place == 1 then e.Win else e.Second + (e.Last - e.Second) * (place - 2) / math.max(n - 2, 1)
	if self.mode == "VERSUS" then share = if self.won then ({0.15, 0.2, 0.25})[self.difficulty or 1] else 0.05 end -- economy.xml: VersusWinningsProportion...
	if self.mode == "JENGA" then
		score, place, stars = self.points or 0, if self.won then 1 else 8, 0
		for i, limit in self.event.Stars do if score >= limit then stars = i end end
		share = if self.won then e.Win else e.Last
	end
	return {missed = self.missed or 0, pigs = self.pigs or 0, mode = if self.mode == "BOSS_FRUIT_RUSH" then "BOSS_BATTLE" else self.mode, won = self.won, left = self.left, share = if self.target > 0 then self.fruit / self.target else 0, position = p.position, score = score, stars = stars, limits = self.event.Stars, coins = p.coins, winnings = math.ceil(math.floor(total * share) / 10) * 10 + extra, time = p.finished, parts = parts}
end

return Race
