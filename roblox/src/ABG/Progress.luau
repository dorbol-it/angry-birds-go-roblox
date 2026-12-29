-- What a player owns and has reached, and the rules for changing it (CPlayerInfo, CMetagameManager of 1.8.7). Only rules: no saving, no screens.
-- The server keeps the real state (ProgressServer); the client may use the same functions to show prices and what is open.
-- Ours (DERIVED): how the state is laid out, and Kart.Value of a kart that is partly upgraded is rounded down.
local Challenges = require(script.Parent.Challenges)
local P = require(script.Parent.Data.Progression)

local Progress = {}
Progress.Data = P
Progress.Cupcakes = false -- the cupcakes (energy) are switched off for now (user, 2026-12-29): every bird can always race. true brings all of it back as in 1.8.7

-- ---- prices
local function curve(list, x: number): number
	local best = 0
	for _, g in list do best = math.max(best, g[1] * x ^ g[3] + g[2]) end
	return math.floor(best)
end
local function cost(x: number): number return curve(P.UpgradeCurve, x) end
-- worth of a kart without upgrades (CalcKartCost)
local function worth(index: number): number
	local sum = 0
	for i = 1, index do sum += cost(i) end
	return sum
end

local karts, typeOf = {}, {}
for kind, list in P.Karts do
	for i, k in list do karts[k.Id], typeOf[k.Id] = k, kind end
end
Progress.Karts = karts
function Progress.TypeOf(id: string): string return typeOf[id] end

-- how often each of the four abilities of a kart can be improved: the last kart of a line not at all, special ones nine times
function Progress.MaxLevel(id: string): number
	local tier = karts[id].Tier
	return if tier == 3 then 0 elseif tier == 5 then 9 else 3
end

-- coins or gems for a kart in the showroom: only the first of a line and the special ones are sold. Without a price in the files it follows from its worth.
function Progress.KartPrice(id: string): (number, string)
	local k = karts[id]
	if k.Cost then return k.Cost, k.Currency end
	if k.Currency == "COINS" then return math.floor(P.KartCoins * worth(k.Value)), "COINS" end
	if k.Currency == "GEMS" then return math.floor(P.KartGems / P.CoinsPerGem * worth(k.Value)), "GEMS" end
	return 0, "COINS"
end

-- one step of top speed (1), acceleration (2), handling (3) or strength (4): four small steps of the curve, rounded up to 10 coins (CalcDisplayUpgradeCost)
local W = P.UpgradeWeights
local WEIGHTS = {{W.Drag}, {W.Acceleration}, {W.Tyre, W.Steering}, {W.Strength}}
local function stepCost(id: string, stat: number, level: number): number
	local sum = 0
	for _, w in WEIGHTS[stat] do
		for i = 1, 4 do sum += math.floor(cost(karts[id].Value + 4 * level + i) * w) end
	end
	return sum
end
function Progress.UpgradePrice(state, id: string, stat: number): number?
	local own = state.karts[id]
	if not own or own.up[stat] >= Progress.MaxLevel(id) then return nil end
	return math.ceil(stepCost(id, stat, own.up[stat]) / 10) * 10
end

-- The number events are measured against (CalcKartValueIndex): what the kart and its upgrades are worth together, on the scale of the curve
function Progress.KartValue(state, id: string): number
	local own = state.karts[id]
	local total = worth(karts[id].Value)
	if own then
		for stat = 1, 4 do for level = 0, own.up[stat] - 1 do total += stepCost(id, stat, level) end end
	end
	local index, sum = 1, 0
	while true do
		sum += cost(index + 1)
		if total < sum then return index end
		index += 1
	end
end

-- The "cc" shown for it: ten for every step of that scale, the way to the next one, and 30 (CalcDisplayKartValueIndex)
function Progress.KartCC(state, id: string): number
	local own = state.karts[id]
	local total = worth(karts[id].Value)
	if own then
		for stat = 1, 4 do for level = 0, own.up[stat] - 1 do total += stepCost(id, stat, level) end end
	end
	local index, sum = 1, 0
	while total >= sum + cost(index + 1) do
		index += 1
		sum += cost(index)
	end
	return 10 * index + 10 * (total - sum) // cost(index + 1) + 30
end

-- Shares of the way from the weakest to the strongest set-up of the car, for CarSim.Spec (CGame::AddPlayerCar): the kart's place in its line gives
-- 0, 0.2, 0.4 or 0.6, every upgrade 1/15 more, so a kart starts exactly where the last one ended. Special ones start at 0 and gain 1/45 each time.
function Progress.Mods(state, id: string)
	local own, k = state.karts[id], karts[id]
	local base, step = if k.Tier == 5 then 0 else k.Tier / 5, 4 / (5 * k.Levels)
	local up = if own then own.up else {0, 0, 0, 0}
	return {TopSpeed = base + up[1] * step, Acceleration = base + up[2] * step, Handling = base + up[3] * step, Strength = base + up[4] * step}
end

-- ---- the state
function Progress.New()
	return {
		version = 1, coins = P.StartCoins, gems = P.StartGems, karts = {}, birds = {red = true}, energy = {}, events = {}, current = {}, bird = "red",
		powerups = {PW01 = 1, PW02 = 1, PW03 = 1, PW05 = 1}, abilities = 1, races = 0, seen = {},
		ftue = 1, -- first-time steps (EFTUEStage): 1-3 the intro races, 4 choose a kart, 5-9 the first race of each kind, 10 the first champion, 11 beaten, 12 done
	}
end
-- a state from an older version of the game gets what it lacks
function Progress.Fix(state)
	if state.ftue == nil and next(state.karts) then state.ftue = 12 end
	for k, v in Progress.New() do if state[k] == nil then state[k] = v end end
	return state
end

local function pay(state, amount: number, currency: string): boolean
	local purse = if currency == "GEMS" then "gems" else "coins"
	if state[purse] < amount then return false end
	state[purse] -= amount
	return true
end

function Progress.BuyKart(state, id: string): (boolean, string?)
	local k = karts[id]
	if not k or state.karts[id] or (k.Tier ~= 0 and k.Tier ~= 5) then return false, "not for sale" end
	local amount, currency = Progress.KartPrice(id)
	if currency ~= "COINS" and currency ~= "GEMS" then return false, "not for sale" end
	if not pay(state, amount, currency) then return false, currency end
	state.karts[id] = {up = {0, 0, 0, 0}}
	state.current[typeOf[id]] = id
	if state.ftue == 4 then state.ftue = 5 end
	return true
end

-- ---- bought with Robux (Data.Store; ProgressServer makes sure that it was paid)
-- the purse of the maker is filled up again and again; what is bought goes into the real one behind it, too
local function gain(state, coins: number, gems: number)
	for _, purse in {state, state.purse} do
		purse.coins += coins
		purse.gems += gems
	end
end
-- a game pass, once for ever. Gives what to tell the player, nothing when it was handed out before.
-- Ours (DERIVED): whoever has the kart already gets its price in gems instead
function Progress.Pass(state, o)
	state.bought = state.bought or {}
	if state.bought[o.Word] then return nil end
	state.bought[o.Word] = true
	if o.Doubler then state.doubler = true return {kind = "doubler"} end
	local had, id = false, o.Kart
	while id do had, id = had or state.karts[id] ~= nil, karts[id].Next end
	local gems = o.Gems
	if had then gems += (Progress.KartPrice(o.Kart))
	else
		state.karts[o.Kart] = {up = {0, 0, 0, 0}}
		state.current[typeOf[o.Kart]] = o.Kart
		if state.ftue == 4 then state.ftue = 5 end
	end
	gain(state, o.Coins, gems)
	return {kind = "offer", word = o.Word, pic = o.Pic, had = had, coins = o.Coins, gems = gems}
end
-- a pack of gems; every receipt counts once
function Progress.Receipt(state, receipt: string, o)
	state.receipts = state.receipts or {}
	if table.find(state.receipts, receipt) then return nil end
	table.insert(state.receipts, receipt)
	if #state.receipts > 100 then table.remove(state.receipts, 1) end
	gain(state, 0, o.Gems)
	return {kind = "gems", word = o.Word, gems = o.Gems}
end

-- Returns true and, when that was the last step, the kart it has turned into (CKartStatsPanel::LevelUpKart)
function Progress.Upgrade(state, id: string, stat: number): (boolean, string?)
	local price = Progress.UpgradePrice(state, id, stat)
	if not price then return false, "full" end
	if not pay(state, price, "COINS") then return false, "COINS" end
	local own = state.karts[id]
	own.up[stat] += 1
	local top, next_ = Progress.MaxLevel(id), karts[id].Next
	if next_ and own.up[1] >= top and own.up[2] >= top and own.up[3] >= top and own.up[4] >= top then
		state.karts[next_] = {up = {0, 0, 0, 0}}
		state.current[typeOf[id]] = next_
		return true, next_
	end
	return true
end

-- the karts of a kind that are shown: of every line the best one the player has, else its first; and the special ones (ShouldShowInShowroom)
function Progress.Showroom(state, kind: string): {string}
	local list = {}
	for _, k in P.Karts[kind] do
		local show
		if state.karts[k.Id] then show = not (k.Next and state.karts[k.Next]) else show = k.Tier == 0 or k.Tier == 5 end
		if show and k.Tier == 0 and not state.karts[k.Id] then -- a later kart of the line may be there already
			local n = k.Next
			while n do if state.karts[n] then show = false end n = karts[n].Next end
		end
		if show then table.insert(list, k.Id) end
	end
	return list
end

-- ---- challenges: every event that is finished has its own (not the champions, Versus and Jenga)
local function challenges(state, e: number, t: number, i: number)
	local ev = P.Episodes[e].Tiers[t][i]
	local list = ev and Challenges.For(ev.File)
	if not list or not Progress.Event(state, e, t, i).done then return nil end
	state.challenges = state.challenges or {}
	local k = `{e}:{t}:{i}`
	state.challenges[k] = state.challenges[k] or Challenges.Start()
	return list, state.challenges[k]
end
Progress.Challenges = challenges
local function round(state, list, st, news) -- a full round is worth a gem (GetGemsRewardForRound: half a gem for each round so far, at most one)
	if Challenges.Advance(list, st) then
		state.gems += 1
		state.rounds = (state.rounds or 0) + 1
		table.insert(news, {"round", st.round - 1, 1})
	end
end
-- marks: what Challenges:Finish gives
function Progress.ChallengesDone(state, e: number, t: number, i: number, marks, news)
	local list, st = challenges(state, e, t, i)
	if not list or type(marks) ~= "table" or type(marks.done) ~= "table" or type(marks.save) ~= "table" then return end
	for n = 1, 3 do
		st.done[n] = st.done[n] or marks.done[n] == true
		local v = marks.save[n]
		if type(v) == "number" and v == v then st.save[n] = math.clamp(v, 0, 1e5)
		elseif type(v) == "table" then
			st.save[n] = {}
			for q = 1, math.min(#v, 8) do if type(v[q]) == "string" and #v[q] < 40 then table.insert(st.save[n], v[q]) end end
		else st.save[n] = 0 end
	end
	round(state, list, st, news)
end
function Progress.SkipChallenge(state, e: number, t: number, i: number, n: number): (boolean, any?)
	local list, st = challenges(state, e, t, i)
	if not list or n < 1 or n > 3 or n % 1 ~= 0 or st.done[n] then return false end
	if (state.skips or 0) > 0 then state.skips -= 1
	else
		if not pay(state, Challenges.SkipPrice(state.skipped or 0), "GEMS") then return false, "GEMS" end
		state.skipped = (state.skipped or 0) + 1
	end
	st.done[n] = true
	local news = {}
	round(state, list, st, news)
	return true, news
end

-- ---- first-time steps
-- after an intro race
function Progress.Intro(state, stage: number): boolean
	if stage > 3 or state.ftue ~= stage then return false end
	state.ftue += 1
	return true
end
local function key(e: number, t: number, i: number): string return `{e}:{t}:{i}` end
local function isBoss(ev): boolean return ev.Mode == "BOSS_BATTLE" or ev.Mode == "BOSS_FRUIT_RUSH" or ev.Mode == "SLALOM" end
Progress.IsBoss = isBoss
function Progress.Event(state, e: number, t: number, i: number) return state.events[key(e, t, i)] or {stage = 0, done = false, score = 0, stars = 0} end
-- in the beginning the events of the first track open one after the other (IsEventFTUELocked)
function Progress.EventLocked(state, e: number, t: number, i: number): boolean
	if e == 1 and t == 1 and state.ftue >= 5 and state.ftue <= 9 then return i > state.ftue - 4 end
	return isBoss(P.Episodes[e].Tiers[t][i]) and #Progress.BossNeeds(state, e, t) > 0
end
-- power-ups come with the second race against the first champion, using the power again with the first (CXGSFE_InGameScreen)
local function champion(state): number
	local now = state.ftue < 10 and -1 or (state.events["1:1:5"] or {stage = 0}).stage
	return if state.ftue >= 11 then 3 else now
end
function Progress.PowersOpen(state): boolean return champion(state) >= 1 end
function Progress.AgainOpen(state): boolean return champion(state) >= 0 or state.ftue == 9 end
local STEP = {[5] = "RACE", [6] = "TIME_ATTACK", [7] = "SEED_RUSH", [8] = "VERSUS"}

-- ---- power-ups and the special power
-- a power-up for one race: one that was given for free first, then for gems
function Progress.Power(state, id: string): (boolean, string?)
	for _, p in P.PowerUps do
		if p.Id == id then
			if (state.powerups[id] or 0) > 0 then state.powerups[id] -= 1 return true end
			if not pay(state, p.Gems, "GEMS") then return false, "GEMS" end
			return true
		end
	end
	return false
end
function Progress.PowerPrice(state, id: string): (number, number) -- gems, and how many are left for free
	for _, p in P.PowerUps do if p.Id == id then return p.Gems, state.powerups[id] or 0 end end
	return 0, 0
end
-- the special power once more in the same race: an extra use, then 3 gems (GetBirdAbilityCostInRace)
function Progress.Ability(state): (boolean, string?)
	if state.abilities > 0 then state.abilities -= 1 return true end
	if not pay(state, P.Ability.Before, "GEMS") then return false, "GEMS" end
	return true
end
-- what is in a gift box (CalculateGiftBoxReward). The first one ever holds 15 gems
local GIFT = {"Seedway", "Rocky", "Air", "Stunt", "Snow"}
local POWER = {powerup_kingsling = "PW01", powerup_repair = "PW02", powerup_boost = "PW03", powerup_partnercar = "PW05"}
local STAT = {upgrade_topspeed = 1, upgrade_acceleration = 2, upgrade_steering = 3, upgrade_strength = 4}
function Progress.Gift(state, e: number, roll: number)
	local list = if state.gifts then P.Gifts[GIFT[e]] else P.Gifts.FirstTrack
	state.gifts = (state.gifts or 0) + 1
	local pick = list[#list]
	for _, g in list do
		roll -= g[1]
		if roll < 0 then pick = g break end
	end
	local got = {}
	for i = 2, #pick do
		local what, n = pick[i][1], pick[i][2]
		if what == "refill" and not Progress.Cupcakes then what, n = "gems", 3 end -- ours: nothing to refill
		if what == "coins" or what == "gems" then state[what] += n
		elseif POWER[what] then state.powerups[POWER[what]] = (state.powerups[POWER[what]] or 0) + n
		elseif what == "ability" then state.abilities += n
		elseif what == "refill" then state.energy[state.bird] = nil
		elseif what == "challenge_skip" then state.skips = (state.skips or 0) + n
		elseif STAT[what] then -- a free upgrade for the kart that is used now; ours: 3 gems when it has none left
			local id = state.current[P.Episodes[e].Karts]
			local own = id and state.karts[id]
			if own and own.up[STAT[what]] < Progress.MaxLevel(id) then own.up[STAT[what]] += 1 else what, n = "gems", 3 state.gems += 3 end
		end
		table.insert(got, {what, n})
	end
	return got
end

-- ---- cupcakes: every bird has his own
local function pipTime(state): number
	local birds = 0
	for _ in (state.purse and state.purse.birds) or state.birds do birds += 1 end -- birds that were only given (ProgressServer: ENDLESS) do not make the cakes slower
	return P.Energy.Seconds + math.floor(P.Energy.Seconds * P.Energy.PerBird) * math.max(birds - 1, 0)
end
-- how many, and seconds until the next one (nil when full)
function Progress.Energy(state, bird: string, now: number): (number, number?)
	local e = Progress.Cupcakes and state.energy[bird]
	if not e then return P.Energy.Max, nil end
	local pip = pipTime(state)
	local n = math.min(e.n + math.max(now - e.t, 0) // pip, P.Energy.Max)
	if n >= P.Energy.Max then return P.Energy.Max, nil end
	return n, pip - (now - e.t) % pip
end
function Progress.Spend(state, bird: string, now: number): boolean
	if not Progress.Cupcakes then return true end
	local n, wait = Progress.Energy(state, bird, now)
	if n < 1 then return false end
	-- the time that has already passed for the next one is kept
	state.energy[bird] = {n = n - 1, t = if wait then now - (pipTime(state) - wait) else now}
	return true
end
function Progress.Refill(state, bird: string, now: number): (boolean, string?)
	if Progress.Energy(state, bird, now) >= P.Energy.Max then return false, "full" end
	if not pay(state, P.Energy.Refill, "GEMS") then return false, "GEMS" end
	state.energy[bird] = nil
	return true
end

-- ---- events: "episode:track:event", counted from 1
-- all points, and how much of the events is done (for the table of the best players)
function Progress.Totals(state): (number, number)
	local total, done, all = 0, 0, 0
	for e, ep in P.Episodes do
		for t, tier in ep.Tiers do
			for i, ev in tier do
				if ev.Mode == "VERSUS" then continue end
				local now = Progress.Event(state, e, t, i)
				total += now.score
				if ev.Mode == "JENGA" then continue end
				all += 1
				if now.done then done += 1 end
			end
		end
	end
	return total, math.floor(100 * done / math.max(all, 1))
end

local function bossDone(state, e: number, t: number): boolean
	for i, ev in P.Episodes[e].Tiers[t] do if isBoss(ev) then return Progress.Event(state, e, t, i).done end end
	return false
end
-- The first track of an episode is open with the episode; every champion beaten three times opens one more (ProcessEventsUnlock)
function Progress.TrackOpen(state, e: number, t: number): boolean
	if not Progress.EpisodeOpen(state, e) then return false end
	local beaten = 0
	for k = 1, #P.Episodes[e].Tiers do if bossDone(state, e, k) then beaten += 1 end end
	return t <= beaten + 1
end
-- The champion of the last track of Seedway opens all episodes (economy.xml: UnlockAll; ProcessEpisodesUnlock)
function Progress.EpisodeOpen(state, e: number): boolean
	if e == 1 then return true end
	if string.find(P.Episodes[e].Name, "jenga") then return true end -- ours: open to everybody, in the original it was bought or unlocked with a code
	return bossDone(state, 1, #P.Episodes[1].Tiers)
end
-- What still has to be done on a track before its champion can be raced: every other event won once, Versus (and all of the very first track) driven once. 1.8.7 itself only asks for this on
-- the first track, while the game is being explained (IsEventFTUELocked); for all tracks since 2026-12-29, our choice.
function Progress.BossNeeds(state, e: number, t: number): {number}
	local out = {}
	for i, ev in P.Episodes[e].Tiers[t] do
		local now = Progress.Event(state, e, t, i)
		if isBoss(ev) then if now.stage > 0 or now.done then return {} end
		elseif not (now.done or now.stage > 0 or ((ev.Mode == "VERSUS" or (e == 1 and t == 1)) and now.score > 0)) then table.insert(out, i) end
	end
	return out
end
-- the file of the stage that is next. Five wins take an event from stage 0 to 10, two at a time; a champion has three.
function Progress.File(state, e: number, t: number, i: number): string
	local ev = P.Episodes[e].Tiers[t][i]
	if ev.Stages == 0 then return ev.File end
	return string.format("%s%02d", ev.File, math.min(Progress.Event(state, e, t, i).stage, ev.Stages - 1))
end

-- After a race. result: what Race:Result gives; found: {gems}. Returns what is new: {{"bird", name}, {"track", e, t}, {"episodes"}, {"done"}, {"gems", n}}
function Progress.Finish(state, e: number, t: number, i: number, result, found)
	local ev, news = P.Episodes[e].Tiers[t][i], {}
	state.races += 1
	state.coins += (math.max(math.floor(result.coins), 0) + math.max(math.floor(result.winnings), 0)) * (if state.doubler then 2 else 1) -- the coin doubler: collected and won
	state.gems += math.clamp(found and found.gems or 0, 0, 3)
	local now = Progress.Event(state, e, t, i)
	now.score, now.stars = math.max(now.score, result.score), math.max(now.stars, result.stars)
	state.events[key(e, t, i)] = now
	if STEP[state.ftue] == ev.Mode or (state.ftue == 9 and isBoss(ev)) then state.ftue += 1 -- HandleFTUEProgress
	elseif state.ftue == 11 then state.ftue = 12 end
	if not result.won or now.done or ev.Mode == "VERSUS" or ev.Mode == "JENGA" then return news end
	if isBoss(ev) then -- AddCurrentEventStarCompletion
		local gems = P.BossGems[now.stage + 1]
		state.gems += gems
		table.insert(news, {"gems", gems})
		now.stage += 1
		if now.stage > 2 then
			now.stage, now.done = 2, true
			if state.ftue == 10 then state.ftue = 11 end
			table.insert(news, {"done"})
			if ev.Bird and not state.birds[ev.Bird] then
				state.birds[ev.Bird] = true
				table.insert(news, {"bird", ev.Bird})
			end
			if P.Episodes[e].Tiers[t + 1] then table.insert(news, {"track", e, t + 1}) elseif e == 1 then table.insert(news, {"episodes"}) end
		end
	else
		now.stage += 2
		if now.stage > 9 then
			now.stage, now.done = 10, true
			table.insert(news, {"done"})
		end
	end
	return news
end

return Progress
