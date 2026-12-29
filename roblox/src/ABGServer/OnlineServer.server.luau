-- Multiplayer (our choice, instead of the original's Party Mode). In the first place every server holds one player: here they are matched across all
-- servers (Matchmaker, kept in a memory store) and sent together to a server of the second place. There the race runs as Party Mode did: the server starts it for all
-- together, passes the karts' positions on and gathers the times. Bots are driven by the first player's device; when that player leaves, by the next one's.
-- In Studio everything happens in the one test server, with a plain table instead of the memory store.
local HttpService, MemoryStoreService = game:GetService("HttpService"), game:GetService("MemoryStoreService")
local Players, ReplicatedStorage, RunService = game:GetService("Players"), game:GetService("ReplicatedStorage"), game:GetService("RunService")
local ServerStorage, TeleportService = game:GetService("ServerStorage"), game:GetService("TeleportService")
local ABG = ReplicatedStorage:WaitForChild("ABG")
local Matchmaker, Places = require(ABG:WaitForChild("Matchmaker")), require(ABG:WaitForChild("Data"):WaitForChild("Places"))
local Progress = require(ABG:WaitForChild("Progress"))
local STUDIO = RunService:IsStudio()
local RACES = not STUDIO and game.PlaceId == Places.Race -- is this the place for the races?
local LOOK, RECORD = 2, 36 -- seconds between two looks at the list; bytes for one kart
local rng = Random.new()
ReplicatedStorage:SetAttribute("Races", RACES)

local function make(class: string, name: string) local r = Instance.new(class) r.Name = name r.Parent = ReplicatedStorage return r end
local news, move = make("RemoteEvent", "OnlineNews"), make("UnreliableRemoteEvent", "OnlineMove")
local keeper = ServerStorage:WaitForChild("Keeper") -- ProgressServer

-- ---- the lists all servers share
local shelf = {}
local map = if STUDIO then nil else MemoryStoreService:GetSortedMap("Online1")
local function change(key: string, f, keep: number): boolean
	if not map then
		local new = f(shelf[key])
		if new ~= nil then shelf[key] = new end
		return true
	end
	local ok, why = pcall(function() map:UpdateAsync(key, function(old) return f(old), 0 end, keep) end)
	if not ok then warn("Matchmaking: " .. tostring(why)) end
	return ok
end
local function read(key: string)
	if not map then return shelf[key] end
	local ok, got = pcall(function() return (map:GetAsync(key)) end)
	return if ok then got else nil
end

-- ---- the race
local matches, where = {}, {} -- id -> match; player -> match
local BOTS = {"red", "yellow", "black", "blue", "white", "green", "orange", "pink", "big_red", "king_pig", "moustache_pig", "helmet_pig"}

local function view(m) -- what the players may know
	local l = {}
	for i, q in m.members do l[i] = {id = q.id, name = q.name, kart = q.kart, bird = q.bird, time = q.time, bot = q.bot, owner = q.owner, here = q.player ~= nil or q.bot == true} end
	return {file = m.file, mode = m.mode, seed = m.seed, state = m.state, members = l}
end
local function tell(m, what: string, ...)
	local v = view(m)
	for _, q in m.members do if q.player then news:FireClient(q.player, what, v, ...) end end
end
local function send(players: {Player}, place: number, options: TeleportOptions): boolean
	for try = 1, 4 do
		local ok, why = pcall(function() TeleportService:TeleportAsync(place, players, options) end)
		if ok then return true end
		warn("Teleport: " .. tostring(why))
		task.wait(try)
	end
	return false
end
local function home(player: Player, none: boolean?)
	if not RACES then if none then news:FireClient(player, "none") end return end
	keeper:Invoke("save", player)
	local o = Instance.new("TeleportOptions")
	o:SetTeleportData({back = true, none = none})
	if not send({player}, Places.Main, o) then player:Kick("Please open the game again") end
end

-- what a finished race brings. Not at once: somebody with a better time may report a moment later
local function settle(m, q)
	local coins, player = q.prize, q.player
	if not coins or not player then return end
	q.prize = nil
	local place = 1
	for _, o in m.members do if o ~= q and o.time and o.time > 0 and o.time < q.time then place += 1 end end
	local won, gems = Matchmaker.Prize(m.mode, place, m.level)
	local got, double = keeper:Invoke("online", player, coins + won, place == 1, gems)
	gems = got or 0
	news:FireClient(player, "prize", {coins = (coins + won) * (double or 1), gems = gems, place = place})
end
local function go(m) if m.state == "loading" then m.state = "race" m.began = os.clock() tell(m, "go") end end
local function check(m)
	if m.state == "loading" then
		for _, q in m.members do if q.player and not q.loaded then return end end
		go(m)
	elseif m.state == "race" then
		for _, q in m.members do if not q.time then return end end
		m.state = "over"
		tell(m, "over")
	end
end
local function owner(m): number? for i, q in m.members do if q.player then return i end end return nil end
local function begin(m)
	if m.state ~= "arriving" then return end
	local here = {}
	for _, q in m.members do if q.player then table.insert(here, q) end end
	local rule = Matchmaker.Rules[m.mode]
	if #here < rule.least then -- somebody did not arrive
		matches[m.id] = nil
		for _, q in here do where[q.player] = nil task.spawn(home, q.player, true) end
		return
	end
	m.members = here
	if m.mode == "race" then -- bots take the free places
		local taken, birds, karts = {}, {}, {}
		for _, q in here do taken[q.bird] = true end
		for _, b in BOTS do if not taken[b] then table.insert(birds, b) end end
		rng:Shuffle(birds)
		for _, k in Progress.Data.Karts[m.kind] do if ABG.Models:FindFirstChild(k.Model .. "_model") then table.insert(karts, k.Model) end end
		while #m.members < rule.most do
			local bird = table.remove(birds) or "red"
			table.insert(m.members, {id = -1000 - #m.members, name = "", bird = bird, kart = karts[rng:NextInteger(1, #karts)], bot = true, owner = 1})
		end
	end
	m.state = "loading"
	tell(m, "start")
	task.delay(45, function() if matches[m.id] == m then go(m) end end) -- a slow player does not hold up the others for ever
end
local function arrive(player: Player, lobby)
	local m = matches[lobby.id]
	if not m then
		m = {id = lobby.id, mode = lobby.mode, file = lobby.file, seed = lobby.seed, kind = Progress.Data.Episodes[lobby.episode].Karts, level = require(ABG.Data.Events[lobby.file]).LevelIndex, state = "arriving", members = {}}
		for i, q in lobby.members do m.members[i] = {id = q.id, name = q.name, bird = q.bird, kart = q.karts[m.kind]} end
		matches[lobby.id] = m
		task.delay(40, begin, m)
	end
	local all, found = true, false
	for _, q in m.members do
		if q.id == player.UserId and m.state == "arriving" then q.player, where[player], found = player, m, true end
		if not q.player then all = false end
	end
	if not found then home(player) return end
	tell(m, "waiting")
	if all then begin(m) end
end
local function out(player: Player)
	local m = where[player]
	if not m then return end
	where[player] = nil
	for i, q in m.members do
		if q.player == player then
			settle(m, q)
			q.player = nil
			local next_ = owner(m)
			if m.mode == "race" and m.state ~= "arriving" and not q.time then q.bot, q.owner = true, i else q.time = q.time or 0 end -- a bot takes the wheel; in Versus the other one has won
			for _, b in m.members do if b.owner == i then b.owner = next_ end end
			break
		end
	end
	if not owner(m) then matches[m.id] = nil return end
	if m.state ~= "arriving" then tell(m, "list") check(m) end
end

-- ---- looking for others
local looking = {} -- player -> {key, mode, me}
local function stop(player: Player)
	local q = looking[player]
	if not q then return end
	looking[player] = nil
	task.spawn(change, q.key, function(list) return Matchmaker.Leave(list, player.UserId) end, 120)
end
local function off(player: Player, lobby) -- the lobby is complete: to the race
	change("match_" .. lobby.id, function(old) return old or lobby end, 600)
	news:FireClient(player, "found", {members = lobby.members})
	if STUDIO then task.wait(1) arrive(player, lobby) return end
	keeper:Invoke("save", player) -- before the other server reads it
	local o = Instance.new("TeleportOptions")
	o.ReservedServerId = lobby.id
	o:SetTeleportData({match = lobby.id})
	if not send({player}, Places.Race, o) then news:FireClient(player, "none") end
end
local function search(player: Player, key: string, mode: string, joinOnly: boolean?): boolean
	stop(player)
	local me = keeper:Invoke("who", player)
	if not me or #me.tracks == 0 then return false end
	me.id, me.name = player.UserId, player.DisplayName
	local q = {key = key, mode = mode, me = me}
	looking[player] = q
	task.spawn(function()
		local from, rule = os.clock(), Matchmaker.Rules[mode]
		while looking[player] == q and player.Parent do
			local got
			local id, seed = HttpService:GenerateGUID(false), rng:NextInteger(1, 1e6)
			change(key, function(list)
				if looking[player] ~= q then got = nil return nil end -- given up meanwhile
				list, got = Matchmaker.Step(list, me, os.time(), mode, id, seed, joinOnly)
				return list
			end, 120)
			if looking[player] ~= q then break end
			if got and got.go then looking[player] = nil off(player, got.go) return end
			if got and got.id then me.last = got.id end
			local count = if got and got.members then #got.members else 0
			local patience = if mode == "friend" then 600 else Matchmaker.Wait
			if (got and got.gone) or (count < rule.least and os.clock() - from > patience) then
				stop(player)
				news:FireClient(player, "none")
				return
			end
			if got and got.members then
				local l = {}
				for i, m in got.members do l[i] = {id = m.id, name = m.name, bird = m.bird} end
				news:FireClient(player, "search", {members = l, most = rule.most, left = got.start and math.max(got.start - os.time(), 0)})
			end
			task.wait(LOOK)
		end
	end)
	return true
end

local function friends(player: Player, id: number): boolean
	if STUDIO then return true end
	local ok, yes = pcall(function() return player:IsFriendsWithAsync(id) end)
	return ok and yes
end
local DO = {
	find = function(player, mode) return (mode == "race" or mode == "versus") and search(player, mode, mode) end,
	host = function(player) return search(player, "room_" .. player.UserId, "friend") end, -- waits for a friend
	join = function(player, id) return type(id) == "number" and id ~= player.UserId and friends(player, id) and search(player, "room_" .. id, "friend", true) end,
	rooms = function(player) -- friends who are waiting for somebody right now
		local l = {}
		if STUDIO then
			for _, p in Players:GetPlayers() do if p ~= player then table.insert(l, {id = p.UserId, name = p.DisplayName}) end end
		else
			local ok, list = pcall(function() return player:GetFriendsOnlineAsync(100) end)
			for _, f in if ok then list else {} do if f.PlaceId == Places.Main and #l < 20 then table.insert(l, {id = f.VisitorId, name = f.DisplayName or f.UserName}) end end
		end
		local rooms = {}
		for _, f in l do
			local room = read("room_" .. f.id)
			local host = room and room.open and room.open.members[1]
			if host and host.id == f.id and #room.open.members < 2 and os.time() - host.seen < 12 then table.insert(rooms, {id = f.id, name = f.name, bird = host.bird}) end
		end
		return rooms
	end,
	stop = function(player) stop(player) return true end,
	invited = function(player): number? -- came by a friend's invitation?
		for _ = 1, 6 do
			local ok, data = pcall(function() return HttpService:JSONDecode(player:GetJoinData().LaunchData) end)
			if ok and type(data) == "table" and type(data.versus) == "number" then return data.versus end
			task.wait(0.5)
		end
		return nil
	end,
	loaded = function(player)
		local m = where[player]
		if not m then return false end
		for _, q in m.members do if q.player == player then q.loaded = true end end
		check(m)
		return true
	end,
	finish = function(player, i, time, coins)
		local m = where[player]
		local q = m and m.members[i]
		if not q or m.state ~= "race" or q.time or type(time) ~= "number" or time ~= time or time < 5 or time > os.clock() - m.began + 5 then return false end
		if q.player ~= player and not (q.bot and m.members[q.owner] and m.members[q.owner].player == player) then return false end
		q.time = time
		if q.player == player then
			q.prize = if type(coins) == "number" and coins == coins then math.clamp(math.floor(coins), 0, 500) else 0
			task.delay(3, settle, m, q)
		end
		tell(m, "time", i, time)
		check(m)
		return true
	end,
	home = function(player)
		out(player)
		home(player)
		return true
	end,
}
local ask = Instance.new("RemoteFunction")
ask.Name = "Online"
ask.OnServerInvoke = function(player, what, ...)
	local f = DO[what]
	if f then return f(player, ...) end
	return false
end
ask.Parent = ReplicatedStorage

-- one or more karts: number, then where it is; only the player's own kart and the bots that are driven there
move.OnServerEvent:Connect(function(player, data)
	local m = where[player]
	if not m or m.state ~= "race" or typeof(data) ~= "buffer" then return end
	local n = buffer.len(data) / RECORD
	if n < 1 or n > 8 or n % 1 ~= 0 then return end
	for r = 0, n - 1 do
		local q = m.members[buffer.readu8(data, r * RECORD)]
		if not q or (q.player ~= player and not (q.bot and m.members[q.owner] and m.members[q.owner].player == player)) then return end
	end
	for _, q in m.members do if q.player and q.player ~= player then move:FireClient(q.player, data) end end
end)

Players.PlayerRemoving:Connect(function(player) stop(player) out(player) end)
if RACES then
	local function came(player: Player)
		local data = player:GetJoinData().TeleportData
		local id = if game.PrivateServerId ~= "" then game.PrivateServerId else type(data) == "table" and data.match
		for _ = 1, 10 do
			local lobby = id and read("match_" .. tostring(id))
			if lobby then arrive(player, lobby) return end
			task.wait(1)
		end
		home(player)
	end
	Players.PlayerAdded:Connect(came)
	for _, p in Players:GetPlayers() do task.spawn(came, p) end
end
if STUDIO then -- test aid: runs the client's Drive.Test for one player of a test with several
	make("RemoteFunction", "TestCall")
end
