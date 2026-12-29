-- Keeps what every player owns, changes it by the rules in ABG.Progress and saves it. The client only asks.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Progress = require(ReplicatedStorage:WaitForChild("ABG"):WaitForChild("Progress"))
local EVERY = 60 -- seconds between saves

local ok, store = pcall(function() return DataStoreService:GetDataStore("Progress1") end)
if not ok then store = nil end
local states, changed, readable, last = {}, {}, {}, {}
local okScores, scores = pcall(function() return DataStoreService:GetOrderedDataStore("Scores1") end) -- all players' points: points x 1000 + how much of the events is done in %
if not okScores then scores = nil end
local written = {}
-- Test aid: a purse that is never empty and all birds, for the players in this list ([UserId] = true). What they really own is kept in state.purse: without this entry it comes back
local ENDLESS, FULL = {} :: {[number]: boolean}, 999999
local BIRDS = {"red", "black", "pink", "big_red", "king_pig", "blue", "moustache_pig", "white", "orange", "helmet_pig", "yellow", "green"}
local function fill(player: Player)
	local s = states[player]
	if not s then return end
	if ENDLESS[player.UserId] then
		if not s.purse then s.purse = {coins = s.coins, gems = s.gems} end
		if not s.purse.birds then s.purse.birds = table.clone(s.birds) end
		s.coins, s.gems = FULL, FULL
		for _, bird in BIRDS do s.birds[bird] = true end
	elseif s.purse then
		s.coins, s.gems = s.purse.coins, s.purse.gems
		if s.purse.birds then -- and the birds whose champion was beaten meanwhile
			s.birds = s.purse.birds
			for e, ep in Progress.Data.Episodes do
				for t, tier in ep.Tiers do
					for i, ev in tier do if ev.Bird and Progress.Event(s, e, t, i).done then s.birds[ev.Bird] = true end end
				end
			end
			if not s.birds[s.bird] then s.bird = "red" end
		end
		s.purse = nil
	end
end
local function name(player: Player): string return "User_" .. player.UserId end

local function rank(player: Player) -- for the table of the best players
	local total, done = Progress.Totals(states[player])
	local value = math.floor(total) * 1000 + math.clamp(math.floor(done), 0, 100)
	if not scores or total <= 0 or written[player] == value then return end
	written[player] = value
	local ok, why = pcall(function() scores:SetAsync(tostring(player.UserId), value) end)
	if not ok then written[player] = nil warn("Points not saved: " .. tostring(why)) end
end
local function save(player: Player): boolean -- whether it is saved now
	local state = states[player]
	-- a state that could not be read must never overwrite the saved one
	if not state or not changed[player] or not readable[player] or not store then return false end
	changed[player], last[player] = nil, os.clock()
	task.spawn(rank, player)
	local done, why = pcall(function() store:SetAsync(name(player), state, {player.UserId}) end)
	if not done then
		changed[player] = true
		warn("Not saved: " .. tostring(why))
	end
	return done
end

-- ---- the shop: what is paid with Robux
local MarketplaceService = game:GetService("MarketplaceService")
local Store = require(ReplicatedStorage.ABG:WaitForChild("Data"):WaitForChild("Store"))
local bought = Instance.new("RemoteEvent") -- tells the client what has arrived
bought.Name = "Bought"
bought.Parent = ReplicatedStorage
local PASSES, PRODUCTS = {}, {}
for _, list in {Store.Offers, Store.Gems} do
	for _, o in list do if o.Pass then PASSES[o.Pass] = o else PRODUCTS[o.Product] = o end end
end
local function ready(player: Player)
	local waited = 0
	while not states[player] and player.Parent and waited < 20 do waited += task.wait(0.1) end
	return states[player]
end
local function handOut(player: Player, o, more: boolean?)
	local s = ready(player)
	local news = s and Progress.Pass(s, o)
	if not news then return end
	fill(player)
	changed[player] = true
	bought:FireClient(player, news)
	if not more then save(player) end -- not saved: the pass is still owned and is found again at the next visit
end
local function owns(player: Player, id: number): boolean
	for try = 1, 3 do
		local ok, yes = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id) end)
		if ok then return yes end
		task.wait(try)
	end
	return false
end
-- passes that were bought outside the game, or whose hand-out was not saved
local function passes(player: Player)
	if player.UserId < 0 then return end
	local left = 0
	for id, o in PASSES do
		local s = states[player]
		if not s or (s.bought and s.bought[o.Word]) then continue end
		left += 1
		task.spawn(function()
			if owns(player, id) then handOut(player, o, true) end
			left -= 1
			if left == 0 then save(player) end
		end)
	end
end
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, paid)
	local o = PASSES[id]
	if o and (paid or owns(player, id)) then handOut(player, o) end
end)
-- Roblox asks again (also at a later visit) until the answer is "granted"; it only is when the gems are saved together with the number of the receipt
MarketplaceService.ProcessReceipt = function(info)
	local wait_ = Enum.ProductPurchaseDecision.NotProcessedYet
	local player, o = Players:GetPlayerByUserId(info.PlayerId), PRODUCTS[info.ProductId]
	if not player or not o then return wait_ end
	local s = ready(player)
	if not s or not readable[player] then return wait_ end
	local news = Progress.Receipt(s, info.PurchaseId, o)
	fill(player)
	if news then bought:FireClient(player, news) end
	changed[player] = true
	return if save(player) then Enum.ProductPurchaseDecision.PurchaseGranted else wait_
end

-- the five best of the whole game, or of the player's Roblox friends who play it; the player always, too
local boards = {} -- key -> {at, list}
local function board(player: Player, which: string)
	local key = if which == "friends" then player.UserId else 0
	local kept = boards[key]
	if kept and os.clock() - kept.at < 60 then return kept.list end
	local list = {}
	if scores then
		if which == "friends" then
			local ok, ids = pcall(function() return player:GetFriendsWhoPlayedAsync() end)
			local keys = {}
			for i, id in if ok then ids else {} do if i <= 100 then table.insert(keys, tostring(id)) end end
			if #keys > 0 then
				local fine, got = pcall(function() return scores:BatchGetAsync(keys) end)
				for k, v in if fine then got else {} do table.insert(list, {id = tonumber(k), value = v.value}) end
			end
			table.sort(list, function(a, b) return a.value > b.value end)
		else
			local ok, page = pcall(function() return scores:GetSortedAsync(false, 10):GetCurrentPage() end)
			for _, v in if ok then page else {} do table.insert(list, {id = tonumber(v.key), value = v.value}) end
		end
	end
	while #list > 10 do table.remove(list) end
	local ids, names = {}, {}
	for _, q in list do table.insert(ids, q.id) end
	if #ids > 0 then
		local ok, got = pcall(function() return game:GetService("UserService"):GetUserInfosByUserIdsAsync(ids) end)
		for _, u in if ok then got else {} do names[u.Id] = u.DisplayName end
	end
	for _, q in list do q.name, q.score, q.done = names[q.id] or "?", q.value // 1000, q.value % 1000 end
	boards[key] = {at = os.clock(), list = list}
	return list
end

-- what the other players on this server may see in the table of the best players
local function show(player: Player)
	local total, done = Progress.Totals(states[player])
	player:SetAttribute("Score", total)
	player:SetAttribute("Done", done)
end
local function load(player: Player)
	local state
	for try = 1, 3 do
		if not store or player.UserId < 0 then break end -- made-up players of a test keep nothing
		local done, got = pcall(function() return store:GetAsync(name(player)) end)
		if done then state, readable[player] = got, true break end
		if try == 3 then warn("Progress could not be read, this visit is not saved: " .. tostring(got)) else task.wait(try) end
	end
	if player.Parent then
		states[player] = Progress.Fix(state or Progress.New())
		fill(player)
		show(player)
		if readable[player] then task.spawn(rank, player) end
		task.spawn(passes, player)
	end
end
Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do task.spawn(load, p) end
Players.PlayerRemoving:Connect(function(player)
	save(player)
	states[player], changed[player], readable[player], last[player], written[player] = nil, nil, nil, nil, nil
end)
game:BindToClose(function()
	for _, p in Players:GetPlayers() do task.spawn(save, p) end
	task.wait(if RunService:IsStudio() then 1 else 3)
end)
task.spawn(function()
	while true do
		task.wait(EVERY)
		for _, p in Players:GetPlayers() do save(p) end
	end
end)

local function whole(x): boolean return type(x) == "number" and x == x and x % 1 == 0 end
local function event(e, t, i): boolean
	local ep = whole(e) and Progress.Data.Episodes[e]
	local tier = ep and whole(t) and ep.Tiers[t]
	return tier ~= nil and tier ~= false and whole(i) and tier[i] ~= nil
end
local racing = {} -- the event a player has paid his cupcake for
local DO = {
	get = function() return true end,
	buyKart = function(s, _, id) if type(id) ~= "string" then return false end return Progress.BuyKart(s, id) end,
	upgrade = function(s, _, id, stat) if type(id) ~= "string" or not Progress.Karts[id] or not whole(stat) or stat < 1 or stat > 4 then return false end return Progress.Upgrade(s, id, stat) end,
	kart = function(s, _, id)
		if type(id) ~= "string" or not s.karts[id] then return false end
		s.current[Progress.TypeOf(id)] = id
		return true
	end,
	bird = function(s, _, bird)
		if type(bird) ~= "string" or not s.birds[bird] then return false end
		s.bird = bird
		if s.ftue == 11 then s.ftue = 12 end
		return true
	end,
	refill = function(s, _, bird) if type(bird) ~= "string" or not s.birds[bird] then return false end return Progress.Refill(s, bird, os.time()) end,
	woken = function(s, _, bird) -- the player was told that all cakes are back
		if type(bird) ~= "string" or not s.birds[bird] or Progress.Energy(s, bird, os.time()) < Progress.Data.Energy.Max then return false end
		s.energy[bird] = nil
		return true
	end,
	tired = function(s) -- first-time step 11: Red has no cakes left (CXGSFE_GarageScreen::LayoutBird)
		if s.ftue ~= 11 or not Progress.Cupcakes then return false end
		s.energy.red = {n = 0, t = os.time()}
		return true
	end,
	start = function(s, player, e, t, i)
		if not event(e, t, i) or not Progress.TrackOpen(s, e, t) or Progress.EventLocked(s, e, t, i) then return false, "closed" end
		if Progress.Data.Episodes[e].Tiers[t][i].Mode ~= "JENGA" and not Progress.Spend(s, s.bird, os.time()) then return false, "energy" end
		-- what lies on the track this time (GetNumOfFreeGemsInRace); only after the first races, as in the original
		local gems, roll = 0, math.random()
		for n, chance in Progress.Data.GemChances do
			roll -= chance
			if roll < 0 then gems = n - 1 break end
		end
		local later = s.ftue > 4 and Progress.Data.Episodes[e].Tiers[t][i].Mode ~= "VERSUS" and Progress.Data.Episodes[e].Tiers[t][i].Mode ~= "JENGA"
		local finds = {gems = if later then gems else 0, gift = later and math.random() < Progress.Data.GiftChance}
		if s.luck then finds = {gems = 3, gift = true} end -- test aid
		racing[player] = {e, t, i, finds = finds, powers = {}, abilities = 0}
		return true, finds
	end,
	finish = function(s, player, result, found)
		local r = racing[player]
		racing[player] = nil
		if not r or type(result) ~= "table" then return false end
		for _, k in {"coins", "winnings", "score", "stars"} do if type(result[k]) ~= "number" or result[k] ~= result[k] then return false end end
		result.coins, result.winnings = math.clamp(result.coins, 0, 500), math.clamp(result.winnings, 0, 20000)
		found = if type(found) == "table" then found else {}
		local gems = if whole(found.gems) then math.clamp(found.gems, 0, r.finds.gems) else 0
		local had = Progress.Event(s, r[1], r[2], r[3]).done -- challenges count from the race after an event is finished
		local news = Progress.Finish(s, r[1], r[2], r[3], result, {gems = gems})
		if had then Progress.ChallengesDone(s, r[1], r[2], r[3], found.marks, news) end
		if gems > 0 then table.insert(news, 1, {"found", gems}) end
		if found.gift == true and r.finds.gift then table.insert(news, 1, {"gift", Progress.Gift(s, r[1], math.random())}) end
		return true, news
	end,
	power = function(s, player, id) -- chosen at the slingshot
		local r = racing[player]
		if not r or type(id) ~= "string" or r.powers[id] or not Progress.PowersOpen(s) then return false end
		local worked, why = Progress.Power(s, id)
		if worked then r.powers[id] = true end
		return worked, why
	end,
	ability = function(s, player) -- the special power once more
		local r = racing[player]
		if not r or r.abilities >= Progress.Data.Ability.Max or not Progress.AgainOpen(s) then return false, "enough" end
		local worked, why = Progress.Ability(s)
		if worked then r.abilities += 1 end
		return worked, why
	end,
	skip = function(s, _, e, t, i, n)
		if not event(e, t, i) or not whole(n) then return false end
		return Progress.SkipChallenge(s, e, t, i, n)
	end,
	intro = function(s, _, stage) return whole(stage) and Progress.Intro(s, stage) end,
	board = function(_, player, which) return true, board(player, if which == "friends" then "friends" else "top") end,
	seen = function(s, _, what)
		if type(what) ~= "string" or #what > 40 then return false end
		s.seen[what] = true
		return true
	end,
}
if RunService:IsStudio() then -- test aid: a fresh start, or a purse to try things with
	DO.reset = function(_, player) states[player] = Progress.New() return true end
	DO.luck = function(s) s.luck, s.ftue = true, 12 return true end
	DO.done = function(s, _, e, t, i) s.events[`{e}:{t}:{i}`] = {stage = 10, done = true, score = 0, stars = 0} return true end
	DO.ftue = function(s, _, n) s.ftue = n return true end
	DO.give = function(s, _, coins, gems) s.coins += coins s.gems += gems return true end
end

local ask = Instance.new("RemoteFunction")
ask.Name = "Progress"
-- Returns: worked, answer, the state as it is now, the server's clock
ask.OnServerInvoke = function(player, what, ...)
	local waited = 0
	while not states[player] and waited < 20 do waited += task.wait(0.1) end
	local s, f = states[player], DO[what]
	if not s or not f then return false end
	local worked, answer = f(s, player, ...)
	fill(player)
	if worked and what ~= "get" and what ~= "board" then changed[player] = true end
	if worked and states[player] and (what == "finish" or what == "reset" or what == "done") then show(player) end
	-- Roblox wants 6 s between two saves of one player; what is left out here is saved with the next round, or on leaving
	if (what == "finish" or what == "buyKart") and os.clock() - (last[player] or 0) > 7 then task.spawn(save, player) end
	return worked, answer, states[player], os.time()
end
ask.Parent = ReplicatedStorage

-- for OnlineServer: who a player is for the others, saving before he changes the server, what an online race brought (the coins from the road, and a win)
local Matchmaker = require(ReplicatedStorage.ABG:WaitForChild("Matchmaker"))
local keeper = Instance.new("BindableFunction")
keeper.Name = "Keeper"
keeper.OnInvoke = function(what: string, player: Player, coins: number?, won: boolean?, gems: number?)
	local waited = 0
	while not states[player] and player.Parent and waited < 20 do waited += task.wait(0.1) end
	local s = states[player]
	if not s then return nil end
	if what == "who" then return Matchmaker.Who(s) end
	if what == "save" then save(player) return true end
	local double = if s.doubler then 2 else 1
	s.coins += (coins or 0) * double
	s.online = s.online or {races = 0, wins = 0}
	s.online.races += 1
	if won then s.online.wins += 1 end
	local today = os.time() // 86400
	if s.online.day ~= today then s.online.day, s.online.gems = today, 0 end
	local got = math.clamp(gems or 0, 0, math.max(Matchmaker.GemsADay - s.online.gems, 0))
	s.online.gems += got
	s.gems += got
	fill(player)
	changed[player] = true
	return got, double
end
keeper.Parent = game:GetService("ServerStorage")
