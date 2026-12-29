--!native
-- Which original sound is heard when in a race (1.8.7: ABKSound::CKartController, CVoiceController, CAbilityController, CGeneralController, CAmbienceController,
-- CMusicController and the places that call them).
-- Ours (DERIVED): how hard our bumps are on the original's scale of force, and that the sounds of a rival are made only near the player.
local Sound = require(script.Parent.Sound)
local KARTS = require(script.Parent.Data.Sounds).Karts

local MUSIC = {RACE = "ABY_music_Aerie_Peaks", VERSUS = "ABY_music_DLC_1", TIME_ATTACK = "ABY_music_Rocky_Road", SEED_RUSH = "ABY_music_Cobalt", BOSS_BATTLE = "ABY_music_Boss_Battle",
	BOSS_FRUIT_RUSH = "ABY_music_Boss_Battle", SLALOM = "ABY_music_Boss_Battle", INTRO = "ABY_music_FTUE", JENGA = "ABY_music_jenga"}
local FORCE = 20 -- a change of speed of 10 units a second counts as a hard hit (200 in sound.xml)
local HEAR = 20 * 20 -- units
local GAP = 1.5 -- a bird says at most one thing of the kind in this time
local SNOW, GRASS, WOOD = {[13] = true, [15] = true}, {[3] = true}, {[32] = true}
-- things that break or hit
local BREAK = {egg = "ABY_abilities_white_explosion_", stick = "tnt", bomb = "ABY_battle_bomb_explode", bubble = "ABY_battle_stella_pop", rock = "stone", minion = "ABY_jenga_breakables_minion_pop",
	rocket = "ABY_battle_moustache_rocket_explode", boomerang = "ABY_battle_hal_boomerang_disappear", tnt = "tnt", j_tnt = "tnt", crate_tnt = "tnt", crate_coins = "wood", crate_boost = "wood"}
-- when it appears over the kart (TriggerAbility) and when it is let go (OnCarUpdate, ThrowObject). A name that ends with _ goes on with Human or AI
local COME = {egg = "ABY_abilities_white_spawn_", bubble = "ABY_battle_stella_spawn", minion = "ABY_voice_minion_cheer", rocket = "ABY_battle_moustache_rocket", boomerang = "ABY_battle_hal_boomerang",
	crate_coins = "ABY_battle_bubbles_spawn", crate_tnt = "ABY_battle_bubbles_spawn", crate_boost = "ABY_battle_bubbles_spawn"}
local LAUNCH = {egg = "ABY_abilities_white_launch_", stick = "ABY_abilities_moustache_pig_throw_", bomb = "ABY_battle_bomb_launch", rock = "ABY_battle_bomb_launch", bubble = "ABY_battle_stella_launch", minion = "ABY_battle_king_launch",
	crate_coins = "ABY_battle_bubbles_launch", crate_tnt = "ABY_battle_bubbles_launch", crate_boost = "ABY_battle_bubbles_launch", tnt = "ABY_battle_launch", glass2 = "ABY_battle_launch", wood2 = "ABY_battle_launch", stone2 = "ABY_battle_launch"}
local CRATE = {crate_coins = "ABY_battle_bubbles_coins", crate_boost = "ABY_battle_bubbles_boost"} -- besides the sound of the surprise box
local function stuff(kind: string): string? -- what a block is made of
	return if string.find(kind, "glass") or string.find(kind, "ice") then "ice" elseif string.find(kind, "stone") then "stone" elseif string.find(kind, "wood") or string.find(kind, "crate") then "wood" else nil
end

local RaceSound = {}
RaceSound.__index = RaceSound
local rng = Random.new()

function RaceSound.new(race, S, track: string)
	local theme = tonumber(string.match(track, "^theme(%d+)")) - 1
	local self = setmetatable({race = race, S = S, karts = {}, theme = theme, clock = 0, chatter = rng:NextNumber(3, 8), count = "", spots = {}, shot = {every = 6, from = 2, spread = 5}, wind = {every = 16, from = 7, spread = 15}}, RaceSound)
	for i, k in race.karts do self.karts[i] = {spec = KARTS[k.name] or KARTS.kart_base, said = -10, uses = k.uses, fired = k.fired or 0, shot = rng:NextNumber(4, 10), hit = -1, air = 0, horn = rng:NextNumber(0, 15)} end
	local place = if race.mode == "JENGA" then "ABY_ambience_jenga" else "ABY_ambience_ep_0" .. theme
	self.place = place
	self.around = Sound.Play(place .. "_loop")
	Sound.Music(if race.mode == "INTRO" then MUSIC.INTRO elseif race.mode == "JENGA" then MUSIC.JENGA else "ABY_music_race_intro")
	return self
end

function RaceSound:who(k)
	if k == self.race.player then return {} end
	local d = k.car.pos - self.race.player.car.pos
	if d:Dot(d) > HEAR then return nil end
	return {ai = true, at = self.S.Point(k.car.pos)}
end
function RaceSound:play(k, name: string, more)
	local o = self:who(k)
	if not o then return nil end
	for a, b in more or {} do o[a] = b end
	return Sound.Play(name, o)
end
-- what a bird calls out: ABY_voice_<bird>_<what>
function RaceSound:Voice(k, what: string, always: boolean?)
	local q = self.karts[k.id]
	if not always and self.clock - q.said < GAP then return end
	if self:play(k, `ABY_voice_{k.bird}_{what}`) then q.said = self.clock end
end
function RaceSound:own(k, what: string): boolean -- the festive karts have sounds of their own
	local own = self.karts[k.id].spec.own
	if not own or own[what] == "" then return false end
	self:play(k, own[what])
	return true
end
local function power(self, k, what: string)
	local base = `ABY_abilities_{k.bird}{what}`
	return self:play(k, base .. (if k == self.race.player then "_Human" else "_AI"))
end

local function hit(self, k, change: number)
	local q = self.karts[k.id]
	if self.clock - q.hit < 0.5 or change < 1.5 then return end
	q.hit = self.clock
	local m = k.car.wheels[1].material
	self:play(k, if SNOW[m] and q.wall then "Kart_Hit_Snow" else "Kart_Hit_" .. q.spec.body, {force = change * FORCE})
	if self.clock - q.said >= GAP then
		if not self:own(k, "collision") then self:Voice(k, if rng:NextNumber() < 0.5 then "collision" else "jump_short") end
	end
end

-- the flying kart of Jenga: it hits something; it goes to pieces and throws the bird out
function RaceSound:Crash(k, change: number) hit(self, k, change) end
function RaceSound:Smash(k)
	local spec = self.karts[k.id].spec
	self:play(k, `ABY_kart_crash_{if spec.body == "wood" then "wood" else "metal"}_upgrade{if string.find(k.name, "upgrade[12]$") then 1 else 2}`)
	self:Voice(k, "crash", true)
end

function RaceSound:bolts(k) -- at most once a second (CKartController::OnSpawnNutsAndBolts)
	local q = self.karts[k.id]
	if self.clock - (q.nuts or -1) < 1 then return end
	q.nuts = self.clock
	self:play(k, "ABY_kart_debris_bolts_01")
end

function RaceSound:Events(happened)
	local race = self.race
	for _, e in happened do
		local what = e[1]
		local k = if type(e[2]) == "number" then race.karts[e[2]] else nil
		local function whose(name: string, b): string return if string.sub(name, -1) ~= "_" then name elseif b.owner == nil or b.owner == race.player then name .. "Human" else name .. "AI" end
		if what == "respawn" then
			if k == race.player then Sound.Play("ABY_general_respawn_human") else self:play(k, "ABY_general_respawn_ai") end
		elseif what == "wreck" then
			local spec = self.karts[k.id].spec
			local level = if string.find(k.name, "upgrade[12]$") then 1 else 2
			self:play(k, `ABY_kart_crash_{if spec.body == "wood" then "wood" else "metal"}_upgrade{level}`)
			self:Voice(k, "crash", true)
			self:play(k, if string.find(k.bird, "pig") then "ABY_general_pig_pop" else "ABY_general_bird_pop")
		elseif what == "part" then
			self:play(k, `ABY_kart_debris_{if self.karts[k.id].spec.body == "wood" then "wood" else "metal"}_01`)
			self:bolts(k)
		elseif what == "loose" or (what == "shaken" and (e[4] or 0) * 0.25 > 5) then self:bolts(k)
		elseif what == "repair" then self:play(k, "ABY_powerup_autorepair")
		elseif what == "bump" then
			for q = 2, 3 do
				local o = race.karts[e[q]]
				local mind = self.karts[o.id]
				if mind.vel then hit(self, o, (o.car.vel - mind.vel).Magnitude) end
			end
		elseif what == "pad" then
			if k == race.player then Sound.Play("ABY_general_boost") Sound.Play(`ABY_voice_{k.bird}_accelerate_human`) end
		elseif what == "coin" then Sound.Play("ABY_general_coin_pickup")
		elseif what == "gem" then Sound.Play("ABY_general_gem_pickup")
		elseif what == "gift" then Sound.Play("ABY_general_gift_pickup")
		elseif what == "lost fruit" then self:play(k, "ABY_general_fruit_pickup_ai")
		elseif what == "fruit" then Sound.Play("ABY_general_fruit_pickup_human")
		elseif what == "swap" then Sound.Ui("fruit_coins_swap")
		elseif what == "gate" then
			Sound.Play(if e[2] then "ABY_general_gate_hit" else "ABY_general_gate_miss")
			Sound.Play(`ABY_voice_{race.player.bird}_{if e[2] then "success" else "failed"}`)
			if not e[2] then Sound.Play("ABY_general_spawn_tnt") end
		elseif what == "smash" or what == "boom" then
			local b = e[2]
			local name = BREAK[b.kind]
			if not name then name = if string.find(b.kind, "glass") or string.find(b.kind, "ice") then "ice" elseif string.find(b.kind, "stone") then "stone" elseif string.find(b.kind, "pig") then "pig" else "wood" end
			local o = {ai = false, at = self.S.Point(b.pos)}
			if CRATE[b.kind] then Sound.Play("ABY_breakables_mystery", o) Sound.Play(CRATE[b.kind], o) continue end
			if name == "tnt" then Sound.Play("ABY_breakables_tnt_smash", o) Sound.Play("ABY_breakables_tnt_debris", o)
			elseif name == "pig" then Sound.Play("ABY_jenga_breakables_minion_pop", o) Sound.Play("ABY_voice_minion_crowd_cheers", o)
			elseif string.find(name, "^ABY") then Sound.Play(whose(name, b), o)
			else Sound.Play(`ABY_breakables_{name}_smash`, o) Sound.Play(`ABY_breakables_{name}_debris`, o) end
		elseif what == "drop" then
			local b = e[2]
			local name, o = COME[b.kind], {ai = true, at = self.S.Point(b.pos)}
			if b.owner and b.owner.boss then Sound.Play("ABY_battle_puff", o) end -- CCar::TriggerBossAbility
			if name then Sound.Play(whose(name, b), o) end
		elseif what == "throw" then
			local b = e[2]
			if LAUNCH[b.kind] then Sound.Play(whose(LAUNCH[b.kind], b), {ai = true, at = self.S.Point(b.pos)}) end
		elseif what == "bounce" then
			local b = e[2]
			local m, o = stuff(b.kind), {ai = true, at = self.S.Point(b.pos), volume = math.clamp(e[3] / 12, 0.25, 1)}
			if b.kind == "minion" then Sound.Play("ABY_voice_minion_bounce", o) Sound.Play("ABY_jenga_breakables_minion_bounce", o)
			elseif b.kind == "bubble" then Sound.Play("ABY_battle_stella_hit", o)
			elseif m then Sound.Play(`ABY_breakables_{m}_bounce`, o) end
		elseif what == "whirled" then self:play(k, "ABY_battle_hal_spinning")
		elseif what == "spot" then
			local s, o = e[2], {ai = true, at = self.S.Point(e[2].pos)}
			if s.power.SpinForce then
				Sound.Play("ABY_battle_puff", o)
				table.insert(self.spots, {spot = s, sound = Sound.Play("ABY_battle_matilda_tornado_loop", o)})
			else Sound.Play("ABY_battle_chuck_boost", o) end
		elseif what == "pig" then self:play(k, "ABY_battle_king_launch")
		elseif what == "helmet" then self:play(k, "ABY_abilities_helmet_pig_loop_01" .. (if k == race.player then "_Human" else "_AI"))
		elseif what == "shock" then self:play(k, "ABY_abilities_big_red_hit" .. (if k == race.player then "_Human" else "_AI"))
		elseif what == "finish" and k == race.player then
			if race.mode ~= "JENGA" and race.mode ~= "INTRO" then Sound.Music(if race.won then "ABY_music_win_race" else "ABY_music_lose_race") end
			for _, q in self.karts do self:quiet(q) end
		end
	end
end

-- state of a bird's animation changed (CVoiceController::OnAnimationStart)
function RaceSound:Bird(k, state: number)
	if state == 2 or state == 3 then if rng:NextInteger(1, 10) == 1 then self:Voice(k, "steer") end
	elseif state == 4 then if not self:own(k, "taunt") then self:Voice(k, "taunt") end
	elseif state == 5 then self:Voice(k, if k == self.race.player then "dizzy_loop_2D" else "dizzy_loop_3D") end
end

function RaceSound:quiet(q)
	for _, n in {"roll", "drift", "fly", "pull", "band", "loop", "effect", "wind"} do if q[n] then q[n]:Stop(0.2) q[n] = nil end end
	q.ground = nil
end

-- pull: how far the player's band is drawn, 0 to 1
function RaceSound:Update(dt: number, pull: number)
	local race, S = self.race, self.S
	local me = race.player
	self.clock += dt
	local king = race.powers ~= nil and race.powers.PW01
	-- the numbers at the start (CXGSFE_InGameScreen::Process)
	local count = if not race.touched or race.mode == "INTRO" or race.mode == "JENGA" then "" elseif race.go then "go" elseif race.count > 1 then "3" elseif race.count > 0 then "2" else "1"
	if count ~= self.count then
		self.count = count
		if count ~= "" and not race.early then Sound.Ui("countdown_" .. count) end
	end
	-- the last seconds of Time Boom
	local last = race.left ~= nil and race.left <= 10 and race.go and race.state ~= "Finished" and (race.mode == "TIME_ATTACK" or race.mode == "SLALOM")
	if last and not self.fuse then self.fuse = Sound.Ui("timeboom_countdown") elseif self.fuse and not last then
		self.fuse:Stop() self.fuse = nil
		if race.left <= 0 then Sound.Ui("timeboom_explosion") end
	end
	-- the boost power-up (CCar::IntegratePowerups)
	if me.car.boost and not self.boost then
		Sound.Play("ABY_powerup_boost_start")
		self.boost = Sound.Play("ABY_powerup_boost_loop")
	elseif self.boost and not me.car.boost then
		self.boost:Stop(0.1)
		self.boost = nil
		Sound.Play("ABY_powerup_boost_stop")
	end
	for i = #self.spots, 1, -1 do -- Matilda's tornado dies down
		local s = self.spots[i]
		if s.spot.left <= 0 then
			if s.sound then s.sound:Stop(0.2) end
			Sound.Play("ABY_battle_matilda_tornado_stop", {ai = true, at = S.Point(s.spot.pos)})
			table.remove(self.spots, i)
		end
	end
	for i, k in race.karts do
		local q, c = self.karts[i], k.car
		local mine = k == me
		local o = self:who(k)
		local at = o and o.at
		if q.horn and race.mode ~= "INTRO" and race.mode ~= "JENGA" then -- they sound their horns while waiting in the slingshots, each at its own moment (PlayRaceReadyHorn, RandomiseHorns)
			q.horn -= dt
			if k.launched then q.horn = nil
			elseif q.horn <= 0 then
				q.horn = nil
				if q.spec.own and q.spec.own.horn then self:own(k, "horn") else self:play(k, `ABY_voice_{k.bird}_horn`) end
			end
		end
		-- slingshot
		if not k.launched then
			if q.away then self:quiet(q) q.away = nil end
			local drawn = if mine then pull else 0
			if mine and drawn > 0.02 then
				if not q.pull then
					q.pull = Sound.Play(if king then "ABY_general_king_slingshot_pull" else "ABY_general_slingshot_pull")
					if race.mode ~= "INTRO" and race.mode ~= "JENGA" then Sound.Music("ABY_music_pullback") end
				end
				-- the band creaks while the kart moves in it, the louder the faster (CKartController::Update: 5 times the square of the way in a thirtieth of a second)
				if not q.band or q.band.gone then q.band = Sound.Play(if king then "ABY_general_king_slingshot_loop" else "ABY_general_slingshot_loop") end
				if q.band and q.seat then
					local way = (c.pos - q.seat).Magnitude / math.max(dt * 30, 1e-3)
					q.creak = (q.creak or 0) + (math.min(way * way * 5, 1) - (q.creak or 0)) * math.min(dt * 20, 1)
					q.band:Volume(q.creak)
				end
			elseif mine and q.pull then
				q.pull:Stop(0.1) q.pull = nil
				if q.band then q.band:Stop(0.1) q.band = nil end
				if race.mode ~= "INTRO" and race.mode ~= "JENGA" then Sound.Music("ABY_music_race_intro") end
			end
			if not mine and not q.drew and c.sling and c.pull > 0.05 then q.drew = true self:play(k, "ABY_general_slingshot_pull_AI") end
			q.drawn, q.vel, q.seat = drawn, c.vel, c.pos
			continue
		elseif not q.away then
			q.away = true
			if q.pull then q.pull:Stop() q.pull = nil end
			if q.band then q.band:Stop() q.band = nil end
			q.drew = nil
			if c.speed > 5 then
				if race.mode ~= "INTRO" then self:play(k, if mine and king then "ABY_general_king_slingshot_fire" else "ABY_general_slingshot_fire") self:play(k, "ABY_kart_rolling_air_start") end
				if mine then
					self:Voice(k, "fly", true)
					Sound.Music(MUSIC[race.mode] or MUSIC.RACE)
				end
			end
		end
		-- powers
		if (k.fired or 0) > q.fired then
			q.power = true
			if not power(self, k, "_start") then power(self, k, "") end
			self:Voice(k, "ability", true)
		elseif k.uses > q.uses and mine and race.clock > 1 then self:Voice(k, "ability_ready", true) end
		q.uses, q.fired = k.uses, k.fired or 0
		if k.ability and o then
			if not q.loop or q.loop.gone then
				q.loop = power(self, k, "_loop") or q.loop
			elseif at then q.loop:Move(at) end
		elseif q.loop then q.loop:Stop(0.1) q.loop = nil end
		if q.power and not k.ability then
			q.power = nil
			power(self, k, "_stop")
		end
		if not o or (k.finished and mine) or c.speed == nil then
			if q.roll or q.drift or q.effect then self:quiet(q) end
			q.vel = c.vel
			continue
		end
		-- hits against walls and blocks
		if q.vel and c.sinceWall < dt and c.lastImpact > 1.5 then q.wall = true hit(self, k, c.lastImpact) q.wall = nil end
		if c.spin and not q.spin then
			if not self:own(k, "spin") then self:play(k, "ABY_kart_spinning") end
			self:Voice(k, "collision")
		end
		q.spin = c.spin ~= nil
		-- wheels
		local ground, slip, on = 0, 0, 0
		for _, w in c.wheels do if w.onGround then on += 1 ground = w.material slip = math.max(slip, math.abs(w.slip or 0)) end end
		if on > 0 then
			if q.air > 0.45 then
				if not (q.air > 1 and self:own(k, "jump")) then self:play(k, `ABY_kart_landing_{if q.spec.body == "wood" then "wood" else "metal"}`) end
				if q.air > 1 then self:Voice(k, "landing") end
			end
			q.air = 0
			if q.fly then q.fly:Stop(0.15) q.fly = nil end
			local kind = if SNOW[ground] then "snow" elseif GRASS[ground] then "grass" elseif WOOD[ground] then "bridge" else "road"
			if kind ~= q.ground or not q.roll or q.roll.gone then
				if q.ground and q.ground ~= kind then
					self:play(k, `ABY_kart_rolling_{q.ground}_stop`)
					self:play(k, `ABY_kart_rolling_{kind}_start`)
				end
				q.ground = kind
				if q.roll then q.roll:Stop(0.1) end
				q.roll = Sound.Blend(if kind == "snow" then "Wheels_On_Snow" elseif kind == "grass" then "Wheels_On_Grass" elseif kind == "bridge" then "Wheels_On_Wood" else q.spec.roll, {ai = not mine, at = at})
			end
			if q.roll then q.roll:Follow(c.speed) end
			q.shot -= dt
			if q.shot <= 0 then
				q.shot = rng:NextNumber(4, 10)
				local name = q.spec.shots[rng:NextInteger(1, 2)]
				if name ~= "" and c.speed > 5 then self:play(k, name) end
			end
			local drift = slip >= 0.5 and c.speed > 5
			q.slip = if drift then (q.slip or 0) + dt else 0
			if drift and q.slip > 0.1 and not q.drift then
				local d = if kind == "snow" then "snow" elseif kind == "grass" then "grass" else q.spec.wheel
				self:play(k, `ABY_kart_drift_{d}_start`)
				q.drift = self:play(k, `ABY_kart_drift_{d}_loop`)
			end
			if not drift and q.drift then q.drift:Stop(0.2) q.drift = nil end
		else
			q.air += dt
			if q.roll then q.roll:Follow(0) end
			if q.drift then q.drift:Stop(0.1) q.drift = nil end
			if q.air > 0.35 and c.speed > 30 and not q.fly then
				q.fly = self:play(k, "ABY_kart_rolling_air_loop")
				if self.theme == 3 then self:Voice(k, "fly") end
			end
		end
		-- the wind of the stunt tracks, engines, bubbles and rockets on a kart
		if self.theme == 4 then
			if not q.wind or q.wind.gone then q.wind = Sound.Blend("Stunt_Air_Loop", {ai = not mine, at = at}) end
			if q.wind then q.wind:Follow(c.speed) end
		end
		if q.spec.effect ~= "" and (not q.effect or q.effect.gone) then q.effect = self:play(k, q.spec.effect) end
		if at then for _, n in {"roll", "drift", "fly", "effect", "wind"} do if q[n] then q[n]:Move(at) end end end
		q.vel = c.vel
	end
	-- chatter: 7 to 15 seconds apart, whoever is near
	self.chatter -= dt
	if self.chatter <= 0 and race.state == "Race" then
		self.chatter = rng:NextNumber(7, 15)
		local near = {}
		for _, k in race.karts do if k.launched and not k.finished and self:who(k) then table.insert(near, k) end end
		if #near > 0 then self:Voice(near[rng:NextInteger(1, #near)], "chatter") end
	end
	-- the surroundings (CAmbienceController::Update): one single sound in every 6 seconds, at the third to fifth; the wind of the first world once in 16
	for name, w in {_oneshot = self.shot, _wind = if self.theme == 1 or race.mode == "JENGA" then self.wind else nil} do
		local round, at = self.clock // w.every, math.floor(self.clock % w.every)
		if round ~= w.round then w.round, w.at = round, w.from + rng:NextInteger(0, w.spread) // 2 end
		if w.at and at > w.at then
			w.at = nil
			Sound.Play(self.place .. name)
		end
	end
end

function RaceSound:Destroy()
	for _, q in self.karts do self:quiet(q) end
	Sound.StopAll()
	self.around, self.fuse, self.boost, self.spots = nil, nil, nil, {}
end

return RaceSound
