--!native
-- Which original effect is shown when (names and moments from 1.8.7: CCar::PlayLaunchEffects, Update, Respawn, IntegratePowerups, Spin360, CWheel::Integrate,
-- CBaseAbility::TriggerAbilityEffects with the names of char_*.xml and boss_*.xml, CSmackable, CFinishLineFireworks, ability_vfxlist.xml) and the effects that stand along a track (vfxlist.xml).
local Effects = require(script.Parent.Effects)
local TrackFx = require(script.Parent.Data.TrackFx)

local FEATHERS = {red = "red", yellow = "yellow", black = "black", blue = "blue", white = "white", green = "green", orange = "orange", pink = "pink", big_red = "red"}
local A = "abilities_fx/"
local POWER = {
	red = {A .. "red/red_ability_highest", dust = A .. "red/red_ability_dusttrail"},
	yellow = {A .. "chuck/chuck_ability_highest", dust = A .. "chuck/chuck_ability_dusttrail", stop = A .. "chuck/chuck_ability_end"},
	black = {A .. "bomb/black_ability_priming", stop = A .. "bomb/black_ability_highest"},
	big_red = {A .. "bigred/bigred_ability_highest"},
	blue = {A .. "blue/blue_ability_highest"},
	pink = {A .. "pink/pink_ability", stop = A .. "pink/pink_ability_pop"},
	orange = {A .. "bubbles/bubbles_ability", dust = A .. "bubbles/bubbles_ability_dust", stop = A .. "bubbles/bubbles_ability_scaledown"},
	king_pig = {A .. "king/kingpig_ability", stop = A .. "king/kingpig_abilityspawnout"},
	helmet_pig = {A .. "cpl/corporalpig_ability", stop = A .. "cpl/corporalpig_ablitiy_impact"},
	green = {A .. "hal/hal_ability_highest"},
	white = {A .. "white/white_ability_eggspawnin"},
	moustache_pig = {A .. "moustachepig/mpigability_tnt_spawnin"},
}
-- things that fly or lie on the road: {while it is there, when it breaks}
local D = "destructible/"
local THINGS = {
	egg = {A .. "white/white_ability_eggflight", A .. "white/white_ability_eggimpact"},
	stick = {A .. "moustachepig/mpigability_tnt_flight", A .. "moustachepig/mpigability_tnt_impact"},
	bomb = {A .. "bomb/black_bossbomb_spawnin", D .. "tnt_explosion"},
	bubble = {A .. "pink/pinkbossbubbletrail", A .. "pink/pinkbossbubbleimpact"},
	rock = {A .. "bigred/bigred_bossrocktrail", A .. "bigred/bigred_bossrockimpact"},
	minion = {A .. "king/kingpig_bossminionpigtrail", D .. "death_pig_v2"},
	rocket = {A .. "moustachepig/mpig_boss_rockettrail", D .. "tnt_explosion"},
	boomerang = {A .. "hal/hal_bossboomerangtrail", A .. "hal/halbossboomerang_impact"},
	tnt = {nil, D .. "tnt_explosion"}, j_tnt = {nil, D .. "tnt_explosion"}, crate_tnt = {nil, D .. "tnt_explosion"},
	crate_coins = {nil, D .. "coinbox_impact"}, crate_boost = {nil, D .. "coinbox_impact"},
}
local FRUIT = {banana = D .. "fruit_banana_destroyed", melon = D .. "fruit_melon_destroyed", strawberry = D .. "fruit_strawberry_destroyed",
	ice_cream = D .. "icecream_destroyed", ice_lolly = D .. "icelolly_destroyed", ice_wafer = D .. "icewafer_destroyed"}

local RaceFx = {}
RaceFx.__index = RaceFx

-- models: the module with the middles of the flying models; kartInfo: the model modules of the karts
function RaceFx.new(race, S, parent: Instance, props: Instance, models, kartInfo, track: string)
	local fx = Effects.new(parent, props, models)
	local self = setmetatable({race = race, S = S, fx = fx, karts = {}, things = {}, places = {}, look = 0, rockets = 0,
		dirt = "surface_fx/" .. (TrackFx[track] and TrackFx[track].Dirt or "kartcontact_dirt"), snow = "surface_fx/" .. (TrackFx[track] and TrackFx[track].Snow or "kartcontact_snow")}, RaceFx)
	self.snowy = string.find(track, "theme006", 1, true) ~= nil
	for i, k in race.karts do
		local q = {wheels = {}, fixed = {}, fired = k.fired or 0, gone = false}
		local info = kartInfo[k.name]
		for id in Effects.Data do -- smoke, bubbles, fire and wind that belong to a kart or one of its parts
			local part = string.match(id, "^kart_fx/" .. k.name .. "/(.+)$")
			local at = if part and part ~= "chassis" then info.Parts[part] and info.Parts[part][1] else {0, 0, 0}
			if part and at then table.insert(q.fixed, {fx = fx:Spawn(id, CFrame.identity), at = at, part = part}) end
		end
		self.karts[i] = q
	end
	local t = TrackFx[track]
	if t then
		self.fire = t.Fireworks
		for _, e in t.List do
			local at = if e.At then Vector3.new(e.At[1], e.At[2], e.At[3]) else Vector3.zero
			local frame
			if e.Fwd then
				local u, f = Vector3.new(e.Up[1], e.Up[2], e.Up[3]), Vector3.new(e.Fwd[1], e.Fwd[2], e.Fwd[3])
				frame = S.Frame(at, u:Cross(f), u, f)
			else frame = CFrame.new(S.Point(at)) end
			table.insert(self.places, {def = e, frame = frame, at = at})
		end
	end
	return self
end

function RaceFx:frame(car, lift: Vector3?): CFrame return self.S.Frame(car.pos + (lift or Vector3.zero), car.right, car.up, car.fwd) end
function RaceFx:at(p: Vector3): CFrame return CFrame.new(self.S.Point(p)) end
function RaceFx:Play(id: string?, frame: CFrame) return if id then self.fx:Spawn(id, frame) else nil end

-- an effect that goes with a kart as long as on is true
local function follow(self, q, slot: string, id: string, on: boolean, frame: CFrame)
	local h = q[slot]
	if on then
		if h and h.id ~= id then h:Stop() h = nil end
		if not h or h.gone then h = self.fx:Spawn(id, frame) q[slot] = h end
		if h then h:Move(frame) end
	elseif h then h:Stop() q[slot] = nil end
end

-- the things that happened in this step (Race:Update)
function RaceFx:Events(happened)
	local race = self.race
	for _, e in happened do
		local what = e[1]
		if what == "respawn" then self:Play("kart_fx/kartrespawn", self:frame(race.karts[e[2]].car))
		elseif what == "wreck" then
			local k = race.karts[e[2]]
			self:Play(D .. "kart_destroyed", self:frame(k.car))
			self:Play(D .. "death_" .. (if string.find(k.bird, "pig", 1, true) then "pig_v2" else FEATHERS[k.bird] or "red"), self:frame(k.car))
		elseif what == "part" or what == "loose" or what == "shaken" then -- ours: from one kart at most every 0.3 s
			local q, car = self.karts[e[2]], race.karts[e[2]].car
			if race.clock - (q.nuts or -1) > 0.3 then
				q.nuts = race.clock
				self:Play(D .. "kart_damaged", self:frame(car))
			end
		elseif what == "repair" then
			local q = self.karts[e[2]]
			q.repair = self:Play("consumables/autorepair", self:frame(race.karts[e[2]].car))
		elseif what == "bump" then
			local a, b = race.karts[e[2]].car, race.karts[e[3]].car
			if (a.vel - b.vel).Magnitude > 4 and race.clock - (self.lastBump or -1) > 0.15 then
				self.lastBump = race.clock
				self:Play("surface_fx/kartcontact_kart", self:at((a.pos + b.pos) / 2))
			end
		elseif what == "shock" then self:Play(A .. "bigred/bigred_ability_spawnout", self:frame(race.karts[e[2]].car)) -- a kart struck by Terence's lightning
		elseif what == "smash" or what == "boom" then
			local b = e[2]
			local def = THINGS[b.kind]
			local id = if def then def[2] else nil
			if not id then
				local m = string.match(b.kind, "glass") or string.match(b.kind, "wood") or string.match(b.kind, "stone")
				if m then id = D .. m .. "_2msquare_destroyed" elseif string.find(b.kind, "^post") then id = D .. "wood_impact" elseif string.find(b.kind, "pig") then id = D .. "death_pig" end
			end
			self:Play(id, self:at(b.pos))
			if self.things[b] then self.things[b]:Stop() self.things[b] = nil end
		elseif what == "fruit" then
			local it = race.items[e[2]]
			local id = it and FRUIT[it.kind]
			self:Play(id, self:at(it.pos))
		elseif what == "spot" then
			local s = e[2]
			if s.power and s.power.SpinForce then s.fx = self:Play(A .. "white/white_boss_tornado", self:at(s.pos)) else s.fx = self:Play(A .. "chuck/bosschuckspeeddrop", self:at(s.pos)) end
		elseif what == "finish" and race.karts[e[2]] == race.player then self.rockets, self.next = #(self.fire or {}), 0 end
	end
end

local FAR = 260 * 260 -- karts further from the camera than this many units get no dust
function RaceFx:Update(dt: number, camera: Vector3) -- camera: in game units
	local race, S = self.race, self.S
	for i, k in race.karts do
		local q, c = self.karts[i], k.car
		local v = k.view -- where the kart is drawn: between two steps of the simulation. Without it everything fixed to the kart trembles
		local frame = if v then S.Frame(v.pos, v.right, v.up, v.fwd) else self:frame(c, k.lift)
		if k.launched and not q.launched then
			q.launched = true
			if c.sling == nil or k.car.speed > 5 then
				local pig = string.find(k.bird, "pig", 1, true)
				q.feathers = self:Play("char_fx/" .. (if pig then "pig" else FEATHERS[k.bird] or "red") .. "_feathers", frame)
				if k == race.player then q.boostfx = self:Play("char_fx/kart_launchboost", frame) end
			end
		end
		if not k.launched then q.launched = false end
		for _, h in {q.feathers or false, q.boostfx or false, q.repair or false, q.power or false, q.stopped or false} do if h and not h.dead then h:Move(frame) end end -- also when it puts out nothing new any more: the ball of Bubbles is one single piece
		local away = c.pos - camera
		local near = away:Dot(away) < FAR
		-- dust: only loose ground and snow make any in the original
		for w, wheel in c.wheels do
			local m = wheel.material
			local id = if near and wheel.onGround and c.speed > 3 then (if m == 5 then self.dirt elseif m == 13 or m == 15 then self.snow else nil) else nil
			local slot = "dust" .. w
			if id or q[slot] then
				local p = wheel.attach
				follow(self, q, slot, id or q[slot].id, id ~= nil, frame * CFrame.new(p.X * S.k, (p.Y - wheel.len) * S.k, -p.Z * S.k))
			end
		end
		follow(self, q, "stream", "kart_fx/slipstream", near and k.launched and not k.finished and (c.draft or 0) > 0.5, frame)
		follow(self, q, "speed", "consumables/speedboost_unbranded", c.boost and true or false, frame)
		follow(self, q, "daze", "char_fx/daze_fx", c.spin ~= nil or (c.dizzy or 0) > 0, frame)
		-- powers
		local p = POWER[k.bird]
		if p then
			if (k.fired or 0) > q.fired then
				if q.power then q.power:Stop() end
				q.power = self:Play(p[1], frame)
				q.whirl = k.bird == "green"
			end
			if p.dust then follow(self, q, "trail", if self.snowy and Effects.Data[p.dust .. "_snow"] then p.dust .. "_snow" else p.dust, k.ability ~= nil, frame) end
			if q.active and not k.ability then
				if q.power then q.power:Stop() q.power = nil end
				q.stopped = self:Play(p.stop, frame)
			end
			q.active = k.ability ~= nil
			if q.whirl and k.ability and k.ability.twister and q.power and not q.power.dead then q.power:Move(self:at(k.ability.twister.pos)) end -- Hal's whirlwind runs ahead
		end
		q.fired = k.fired or 0
		for _, f in q.fixed do
			if near then
				f.fx:Start()
				f.fx:Move(frame * CFrame.new(f.at[1] * S.k, f.at[2] * S.k, -f.at[3] * S.k))
			else f.fx:Pause() end
		end
	end
	-- thrown and dropped things
	for _, b in race.blocks.awake do
		local def = THINGS[b.kind]
		if def and def[1] and b.active then
			local h = self.things[b]
			local frame = S.Frame(b.pos, b.rot.XVector, b.rot.YVector, b.rot.ZVector)
			if not h then self.things[b] = self:Play(def[1], frame) else h:Move(frame) end
		end
	end
	for b, h in self.things do if not b.active then h:Stop() self.things[b] = nil end end
	-- fireworks at the finish, one after the other
	if self.rockets > 0 then
		self.next -= dt
		if self.next <= 0 then
			local f = self.fire[self.rockets]
			self:Play("env_fx/winfireworks", self:at(Vector3.new(f[1], f[2], f[3])))
			self.rockets -= 1
			self.next = 0.35
		end
	end
	-- what stands along the track: on when the camera is near, or the player between two places of the race line
	self.look -= dt
	if self.look <= 0 then
		self.look = 0.25
		local d = race.player.dist
		for _, q in self.places do
			local e = q.def
			local on
			if e.Camera then on = true
			elseif e.From then on = d >= e.From - 60 and d <= e.To + 60
			else on = (q.at - camera).Magnitude < (e.Radius or 200) end
			if on then
				if not q.fx then q.fx = self.fx:Spawn(e.Fx, q.frame, true) end
				if q.fx then q.fx:Start() end
				q.off = 0
			elseif q.fx then
				q.fx:Pause()
				q.off += 0.25
				if q.off > 15 then q.fx:Stop() q.fx = nil end
			end
		end
	end
	for _, q in self.places do if q.def.Camera and q.fx then q.fx:Move(self.eye or CFrame.new(S.Point(camera))) end end
	self.fx:Update(dt)
end

function RaceFx:Clear() self.fx:Clear() end

return RaceFx
