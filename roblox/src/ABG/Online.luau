-- Multiplayer, the player's side: the screens (Race or Versus, looking for players, a friend's room), the karts of the other players and the list at the end.
-- RECREATED for Roblox by our choice in the look of the game: its papers, buttons and pictures, its texts of the "Quick Multiplayer Race".
-- From Party Mode of 1.8.7: the list at the end (CXGSFE_LMPResultsScreen, CLMPPlayerRow). DERIVED: how the other karts are smoothed.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local Screen = require(script.Parent.Screen)
local Matchmaker = require(script.Parent.Matchmaker)
local Words = require(script.Parent.Data.Text)
local ask, news, move = ReplicatedStorage:WaitForChild("Online"), ReplicatedStorage:WaitForChild("OnlineNews"), ReplicatedStorage:WaitForChild("OnlineMove")
local RATE, SIZE = 1 / 20, 36
local HINTS = {"The track is random. You drive the kart you have equipped for it!", "QUICK_RACE_MATCHMAKING_HELP_TEXT_1", "QUICK_RACE_MATCHMAKING_HELP_TEXT_2", "QUICK_RACE_MATCHMAKING_HINT_1", "QUICK_RACE_MATCHMAKING_HINT_2", "QUICK_RACE_MATCHMAKING_HINT_3"}
local NONE = "No players found"
local MID = -0.013 -- the middle of the paper
local PAPER = Rect.new(60, 40, 330, 100) -- the strip of paper of the short messages: what may be stretched of it

local Online = {}
Online.__index = Online

-- deps: front (the menus), start(info) begins a race, over() ends it, bird(id) its name
function Online.new(gui: Instance, deps)
	local self = setmetatable({gui = gui, deps = deps, heard = {}, sent = 0, look = 0, races = ReplicatedStorage:GetAttribute("Races") == true}, Online)
	news.OnClientEvent:Connect(function(what, info, a, b) self:News(what, info, a, b) end)
	move.OnClientEvent:Connect(function(d)
		for r = 0, buffer.len(d) / SIZE - 1 do self.heard[buffer.readu8(d, r * SIZE)] = {d, r * SIZE + 1} end
	end)
	return self
end
local function back(s, pressed) -- the arrow at the lower left
	s:Add({id = "arrow_back", s = "arrow_back", x = {0.0944, -0.5}, y = 0.4125, w = 0.15169, h = 0.13802, z = 0.1}, 900)
	s:Click("arrow_back", nil, pressed)
end
function Online:show(s)
	if self.screen then self.screen:Destroy() end
	self.screen = s
	if s then s.frame.ZIndex = 40 end
end
-- the paper of the other windows over the start screen
function Online:paper(kind: string, title: string, header: string?)
	local front = self.deps.front()
	if front.name ~= "landing" then front:Go("landing") end
	front.screens.landing:Visible(false)
	local s = Screen.new(self.gui, "leaders", "^popup_high")
	self:show(s)
	self.kind = kind
	s:Add({id = "title", text = title, x = MID, y = -0.35, k = 0.075, font = 2, c = 0x000000, rot = -2.57831, z = 0.1}, 114)
	s:Set("title", {fit = 0.95})
	if header then
		s:Add({id = "header", text = header, x = MID, y = -0.262, k = 0.042, font = 2, c = 0x323232, z = 0.1}, 114)
		s:Set("header", {fit = 1.05})
	end
	return s
end
local function button(s, id: string, pic: string, text: string, x: number, y: number, w: number, h: number, pressed)
	s:Add({id = id, s = pic, x = x, y = y, w = w, h = h, z = 0.1, shade = true}, 122)
	s:Add({id = id .. "text", text = text, x = x, y = y, k = 0.048, font = 0, c = 0xffffff, z = 0.1}, 124)
	s:Set(id .. "text", {fit = w * 0.84})
	s:Click(id, {id .. "text"}, pressed)
end

-- a player is shown with his Roblox picture, a bot with its bird
local function face(s, i: number, m)
	local real = m ~= nil and m.id ~= nil and m.id > 0
	if real then s.el["face" .. i].img.Image = "rbxthumb://type=AvatarHeadShot&id=" .. m.id .. "&w=150&h=150" end
	s:Set("face" .. i, {show = real})
	s:Set("bird" .. i, {show = m ~= nil and not real, s = if m then "character_" .. m.bird else nil})
end
-- the coins and gems of the player, at the foot of the paper
function Online:purse(s)
	local st = self.deps.front().state
	for i, q in {{"currency_coins", 0.0466, 0.0521, st and st.coins or 0}, {"currency_gems", 0.0326, 0.0521, st and st.gems or 0}} do
		local x = MID - 0.42 + (i - 1) * 0.29
		s:Add({id = "purse" .. i, s = q[1], x = x, y = 0.252, w = q[2], h = q[3], z = 0.1}, 122)
		s:Add({id = "pursetext" .. i, text = tostring(q[4]), x = x + 0.035, y = 0.252, k = 0.045, font = 2, align = 0, c = 0x000000, z = 0.1}, 124)
		s:Set("pursetext" .. i, {fit = 0.2})
	end
end

-- ---- the first screen: Race, Versus or the garage
function Online:Open(message: string?)
	local front = self.deps.front()
	local s = self:paper("open", Words.QUICK_RACE_MATCHMAKING_TITLE, message or Words.MULTIPLAYER_RACE_AGAINST_REAL)
	if message then s:Set("header", {c = 0xb02a12, k = 0.05}) end
	for i, q in {{"race", "events_race", Words.MODE_RACE, "3 to 8 players", 0.3164, 0.29}, {"versus", "events_vs", Words.MODE_VERSUS, "One against one", 0.3164, 0.29}, {"garage", "kart", "Garage", "Equip and upgrade", 0.34, 0.2127}} do
		local x = MID + (i - 2) * 0.355
		s:Add({id = q[1], s = q[2], x = x, y = -0.06, w = q[5], h = q[6], z = 0.1, shade = true}, 122)
		s:Add({id = q[1] .. "name", text = q[3], x = x, y = 0.128, k = 0.065, font = 2, c = 0x000000, z = 0.1}, 124)
		s:Add({id = q[1] .. "what", text = q[4], x = x, y = 0.18, k = 0.036, font = 2, c = 0x323232, z = 0.1}, 124)
	end
	s:Click("race", {"racename", "racewhat"}, function() self:Find("race") end)
	s:Click("versus", {"versusname", "versuswhat"}, function() self:Versus() end)
	s:Click("garage", {"garagename", "garagewhat"}, function()
		self:show(nil)
		self.kind = nil
		front:Go("multi")
	end)
	local wins = front.state and front.state.online and front.state.online.wins or 0
	self:purse(s)
	s:Add({id = "cup", s = "trophy_gold", x = MID + 0.27, y = 0.252, w = 0.055, h = 0.057, z = 0.1}, 122)
	s:Add({id = "wins", text = Words.MULTIPLAYER_PROFILE_WINS .. " " .. wins, x = MID + 0.31, y = 0.252, k = 0.045, font = 2, align = 0, c = 0x000000, z = 0.1}, 124)
	back(s, function() self:Close() end)
end

-- ---- Versus: a random player or a friend; friends who are waiting stand below
local ROWS = {0.04, 0.147}
function Online:Versus(message: string?)
	local s = self:paper("versus", Words.MODE_VERSUS, message or "Race one against one")
	if message then s:Set("header", {c = 0xb02a12, k = 0.05}) end
	self.look = 0
	button(s, "random", "button_0_green_2", "Random player", MID - 0.27, -0.13, 0.4, 0.13, function() self:Find("versus") end)
	button(s, "friend", "button_4_orange", "Invite a friend", MID + 0.27, -0.13, 0.4, 0.13, function() self:Host() end)
	s:Add({id = "waiting", text = "Friends waiting for you", x = MID, y = -0.035, k = 0.04, font = 2, c = 0x323232, z = 0.1}, 124)
	s:Add({id = "nobody", text = "No friend is waiting right now", x = MID, y = 0.09, k = 0.04, font = 2, c = 0x7a7a70, z = 0.1, off = true}, 124)
	for i, y in ROWS do
		s:Add({id = "row" .. i, s = "no_funds_box", slice = PAPER, x = MID, y = y, w = 0.97656, h = 0.1, z = 0.1, off = true}, 116)
		s:Add({id = "face" .. i, image = "", x = MID - 0.42, y = y, w = 0.074, h = 0.074, z = 0.1, off = true}, 119)
		s:Add({id = "frame" .. i, s = "avatar_frame", x = MID - 0.42, y = y, w = 0.088, h = 0.088, z = 0.1, off = true}, 118)
		s:Add({id = "bird" .. i, s = "character_red", x = MID - 0.42, y = y, w = 0.068, h = 0.068, z = 0.1, off = true}, 119)
		s:Add({id = "name" .. i, text = "", x = MID - 0.34, y = y, k = 0.046, font = 2, align = 0, c = 0x000000, z = 0.1, off = true}, 120)
		s:Add({id = "join" .. i, s = "button_4_orange", x = MID + 0.38, y = y, w = 0.17, h = 0.075, z = 0.1, off = true, shade = true}, 122)
		s:Add({id = "jointext" .. i, text = Words.JOIN, x = MID + 0.38, y = y, k = 0.045, font = 0, c = 0xffffff, z = 0.1, off = true}, 124)
		s:Click("join" .. i, {"jointext" .. i}, function() if self.list and self.list[i] then self:Join(self.list[i].id) end end)
	end
	self:purse(s)
	back(s, function() self:Open() end)
end
function Online:refresh()
	task.spawn(function()
		local l = ask:InvokeServer("rooms")
		if self.kind ~= "versus" or type(l) ~= "table" then return end
		self.list = l
		local s = self.screen
		for i in ROWS do
			local q = l[i]
			for _, id in {"row", "frame", "name", "join", "jointext"} do s:Set(id .. i, {show = q ~= nil}) end
			face(s, i, q)
			if q then s:Set("name" .. i, {text = q.name, fit = 0.58}) end
		end
		s:Set("nobody", {show = #l == 0})
	end)
end

-- ---- looking for players
local STATUS = 0.205
function Online:Look(mode: string, text: string)
	local rule = Matchmaker.Rules[mode]
	local s = self:paper("search", text)
	self.mode, self.hint, self.hintAt, self.left, self.dots = mode, #HINTS, 0, nil, 0
	for i = 1, rule.most do
		local x, y, k
		if rule.most == 2 then x, y, k = MID + (if i == 1 then -0.3 else 0.3), -0.04, 1.7 else x, y, k = MID - 0.405 + ((i - 1) % 4) * 0.27, -0.165 + ((i - 1) // 4) * 0.205, 1 end
		s:Add({id = "frame" .. i, s = "avatar_frame", x = x, y = y, w = 0.125 * k, h = 0.125 * k, z = 0.1}, 118)
		s:Add({id = "bird" .. i, s = "character_red", x = x, y = y, w = 0.097 * k, h = 0.097 * k, z = 0.1, off = true}, 119)
		s:Add({id = "face" .. i, image = "", x = x, y = y, w = 0.106 * k, h = 0.106 * k, z = 0.1, off = true}, 119)
		s:Add({id = "free" .. i, text = "?", x = x, y = y, k = 0.075 * k, font = 0, c = 0xffffff, z = 0.1}, 119)
		s:Add({id = "name" .. i, text = "", x = x, y = y + 0.083 * k, k = 0.032 + 0.012 * (k - 1), font = 2, c = 0x000000, z = 0.1}, 120)
	end
	if rule.most == 2 then s:Add({id = "vs", s = "vs_multi", x = MID, y = -0.04, w = 0.2, h = 0.16, z = 0.1}, 121) end
	s:Add({id = "status", text = "", x = MID, y = STATUS, k = 0.048, font = 2, c = 0x000000, z = 0.1}, 124)
	s:Add({id = "tip", text = "", x = MID, y = 0.272, k = 0.032, font = 2, c = 0x55554c, z = 0.1}, 124)
	self:Fill({})
	return s
end
function Online:Fill(members, left: number?)
	local s = self.screen
	if self.kind ~= "search" or not s then return end
	local most, least = Matchmaker.Rules[self.mode].most, Matchmaker.Rules[self.mode].least
	for i = 1, most do
		local m = members[i]
		face(s, i, m)
		s:Set("free" .. i, {show = m == nil})
		s:Set("name" .. i, {text = if m then m.name else "", fit = if most == 2 then 0.4 else 0.25})
	end
	self.count, self.left = #members, left
	if left then self.leftAt = os.clock() end
	self.need = math.max(least - #members, 0)
end
function Online:leaveSearch(mode: string)
	task.spawn(function() ask:InvokeServer("stop") end)
	if mode == "race" then self:Open() else self:Versus() end
end
function Online:Find(mode: string)
	local s = self:Look(mode, Words.QUICK_RACE_MATCHMAKING_FINDING_OPPONENTS)
	back(s, function() self:leaveSearch(mode) end)
	if not ask:InvokeServer("find", mode) and self.screen == s then self:none() end
end
function Online:Join(id: number)
	local s = self:Look("friend", Words.MODE_VERSUS)
	back(s, function() self:leaveSearch("versus") end)
	if not ask:InvokeServer("join", id) and self.screen == s then self:none() end
end
-- a room for one friend; Roblox's own window sends the invitation
function Online:Invite()
	local me = Players.LocalPlayer
	task.spawn(function()
		local ok, can = pcall(function() return SocialService:CanSendGameInviteAsync(me) end)
		if not (ok and can) then self.deps.front():Say("Invitations are not possible here") return end
		local o = Instance.new("ExperienceInviteOptions")
		o.PromptMessage = "Race one against one!"
		o.LaunchData = HttpService:JSONEncode({versus = me.UserId})
		pcall(function() SocialService:PromptGameInvite(me, o) end)
	end)
end
function Online:Host()
	local s = self:Look("friend", "Waiting for a friend")
	s:Set("tip", {show = false})
	button(s, "invite", "button_0_green_2", Words.INVITE, MID, 0.262, 0.22, 0.085, function() self:Invite() end)
	s:Set("status", {dy = -0.015})
	back(s, function() self:leaveSearch("versus") end)
	if not ask:InvokeServer("host") and self.screen == s then self:none() return end
	self:Invite()
end
function Online:none()
	local mode = self.mode
	if mode == "race" then self:Open(NONE) else self:Versus(NONE) end
end
-- when the game starts: in the place for the races, or back from it, or invited by a friend. Gives true when it shows something
function Online:Arrive(data): boolean
	if self.races then
		local s = self:Look("race", "Get ready!")
		s:Set("status", {text = "Waiting for the other players"})
		return true
	end
	if type(data) == "table" and data.back then
		self:Open(if data.none then NONE else nil)
		return true
	end
	task.spawn(function()
		local host = ask:InvokeServer("invited")
		if host and self.kind == nil and self.deps.front().name == "landing" then self:Join(host) end
	end)
	return false
end

-- ---- news from the server
function Online:News(what: string, info, a, b)
	if what == "search" then self:Fill(info.members, info.left) return end
	if what == "found" then
		self:Fill(info.members)
		self.found = true
		if self.screen then self.screen:Show("^arrow_back", false) self.screen:Show("^invite", false) end
		return
	end
	if what == "none" then self.found = nil self:none() return end
	if what == "prize" then self.prize = info if self.kind == "race" then self:rows() end return end
	if what == "waiting" then
		if self.kind == "search" then
			local l = {}
			for _, m in info.members do if m.here then table.insert(l, m) end end
			if self.races then
				if self.mode ~= info.mode then self:Look(info.mode, "Get ready!") end
				self:Fill(l)
			end
			self.found = true
		end
		return
	end
	self.info = info
	for _, m in info.members do if m.bot and m.name == "" then m.name = self.deps.bird(m.bird) end end
	if what == "list" then
		if self.kind == "race" then self:owners() self:rows() end
	elseif what == "start" then
		self.kind, self.heard, self.times, self.found, self.prize = "race", {}, nil, nil, nil
		self:show(nil)
		self.deps.front():Go("loading")
		local me, guests = nil, {}
		for i, m in info.members do if m.id == Players.LocalPlayer.UserId then me = i end end
		for i, m in info.members do if i ~= me then table.insert(guests, {index = i, name = m.name, kart = m.kart, bird = m.bird, mine = m.bot and m.owner == me}) end end
		self.me, self.go = me, false
		self.deps.start({file = info.file, party = self, guests = guests, index = me, seed = info.seed, kartModel = info.members[me].kart})
	elseif what == "go" then self.go = true
	elseif what == "time" then
		self.times = self.times or {}
		table.insert(self.times, {a, b})
		if self.kind == "race" then self:rows() end
	elseif what == "over" then self:rows() end
end
-- the bots of a player who has left are driven on here
function Online:owners()
	if not self.race then return end
	for i, m in self.info.members do
		local k = self.byIndex[i]
		if m.bot and m.owner == self.me and k and k.guest and not m.time then self.race:Adopt(k, i)
		elseif not m.here and k and k.guest and not k.finished then self.race:Adopt(k, nil) end -- Versus: it only drives on for the eye
	end
end

-- called by the race: ready to begin; every picture; finished
function Online:Loaded(race)
	self.race, self.done = race, nil
	self.byIndex = {}
	for _, k in race.karts do if k.guest then self.byIndex[k.guest.index] = k elseif k.remote then self.byIndex[k.remote] = k end end
	self:owners() -- somebody may have left while the track was loading
	task.spawn(function() ask:InvokeServer("loaded") end)
end
local function write(d, at: number, i: number, k, steer: number)
	local c = k.car
	buffer.writeu8(d, at, i)
	at += 1
	for n, v in {c.pos.X, c.pos.Y, c.pos.Z, c.vel.X, c.vel.Y, c.vel.Z} do buffer.writef32(d, at + (n - 1) * 4, v) end
	local axis, angle = c.rot:ToAxisAngle()
	local w = math.sin(angle / 2)
	for n, v in {axis.X * w, axis.Y * w, axis.Z * w, math.cos(angle / 2)} do buffer.writei16(d, at + 22 + n * 2, math.clamp(math.round(v * 32767), -32767, 32767)) end
	buffer.writei8(d, at + 32, math.clamp(math.round(steer * 127), -127, 127))
	buffer.writeu8(d, at + 33, 1)
	buffer.writeu8(d, at + 34, math.clamp(k.uses, 0, 255))
end
function Online:Frame(dt: number, steer: number)
	local race = self.race
	if not race then return end
	if self.go and not race.touched then race:Go() end
	for i, q in self.heard do
		local k, d, at = self.byIndex[i], q[1], q[2]
		self.heard[i] = nil
		if k and k.guest then
			local n = 32767
			k.guest.last = {at = os.clock(), pos = Vector3.new(buffer.readf32(d, at), buffer.readf32(d, at + 4), buffer.readf32(d, at + 8)), vel = Vector3.new(buffer.readf32(d, at + 12), buffer.readf32(d, at + 16), buffer.readf32(d, at + 20)),
				rot = CFrame.new(0, 0, 0, buffer.readi16(d, at + 24) / n, buffer.readi16(d, at + 26) / n, buffer.readi16(d, at + 28) / n, buffer.readi16(d, at + 30) / n), steer = buffer.readi8(d, at + 32) / 127, uses = buffer.readu8(d, at + 34)}
		end
	end
	for _, q in self.times or {} do
		local k = self.byIndex[q[1]]
		if k and k.guest and not q.told then q.told = true race:GuestDone(k, q[2]) end
	end
	self.sent += dt
	if self.sent >= RATE then
		self.sent = 0
		local mine = {}
		if race.player.launched then table.insert(mine, {self.me, race.player, steer}) end
		for i, k in self.byIndex do if k.remote and k.launched then table.insert(mine, {i, k, k.steer or 0}) end end
		if #mine > 0 then
			local d = buffer.create(#mine * SIZE)
			for n, q in mine do write(d, (n - 1) * SIZE, q[1], q[2], q[3]) end
			move:FireServer(d)
		end
	end
	for i, k in self.byIndex do
		if k.remote and k.finished and not k.reported then
			k.reported = true
			task.spawn(function() ask:InvokeServer("finish", i, k.finished) end)
		end
	end
	local k = race.player
	if k.finished and not self.done then
		self.done = true
		local time, coins = k.finished, k.coins
		task.spawn(function() ask:InvokeServer("finish", self.me, time, coins) end)
		task.delay(2.5, function() if self.race == race then self:rows() end end)
	end
end

-- the end: everybody's place, name and time
function Online:rows()
	if not self.done or not self.info then return end
	local s = Screen.new(self.gui)
	self:show(s)
	s:Add({id = "dark", fill = true, x = 0, y = 0, w = 1.1, h = 1.2, c = 0x000000, a = 0.7, z = 0.1}, 8)
	local l = {}
	for i, m in self.info.members do table.insert(l, {m = m, me = i == self.me}) end
	table.sort(l, function(a, b)
		local x, y = a.m.time, b.m.time
		x, y = if x and x > 0 then x else math.huge, if y and y > 0 then y else math.huge
		return if x == y then a.m.id > b.m.id else x < y
	end)
	local title = Words.QUICK_RACE_MESSAGE_RACE_FINISHED or "Race Finished!"
	if self.info.mode ~= "race" and l[1].m.time and l[1].m.time > 0 then title = if l[1].me then Words.MULTIPLAYER_YOU_WON else Words.MULTIPLAYER_YOU_LOST end
	s:Add({id = "title", text = title, x = 0, y = -0.42, k = 0.1, font = 0, c = 0xffffff, z = 0.1}, 10)
	for n, q in l do
		local y = -0.29 + (n - 1) * 0.083
		local done = q.m.time and q.m.time > 0
		s:Add({id = "bg" .. n, s = "no_funds_box", slice = PAPER, x = 0.045, y = y, w = 0.87, h = 0.077, c = if q.me then 0xffd46a else nil, z = 0.1}, 12)
		s:Add({id = "place" .. n, text = if done then n .. (Words[if n == 1 then "ORDINAL_SUFFIX_ST" elseif n == 2 then "ORDINAL_SUFFIX_ND" elseif n == 3 then "ORDINAL_SUFFIX_RD" else "ORDINAL_SUFFIX_TH"] or "") else "-", x = -0.455, y = y, k = 0.05, font = 0, c = 0xffffff, z = 0.1}, 14)
		s:Add({id = "frame" .. n, s = "avatar_frame", x = -0.335, y = y, w = 0.066, h = 0.066, z = 0.1}, 14)
		s:Add({id = "bird" .. n, s = "character_" .. q.m.bird, x = -0.335, y = y, w = 0.051, h = 0.051, z = 0.1}, 15)
		s:Add({id = "face" .. n, image = "", x = -0.335, y = y, w = 0.056, h = 0.056, z = 0.1, off = true}, 15)
		face(s, n, q.m)
		s:Add({id = "name" .. n, text = q.m.name, x = 0, y = y, k = 0.042, font = 2, c = if q.m.bot then 0x7a7a70 else 0x000000, z = 0.1}, 14)
		s:Set("name" .. n, {fit = 0.42})
		s:Add({id = "time" .. n, text = if done then string.format("%d:%05.2f", q.m.time // 60, q.m.time % 60) else "...", x = 0.35, y = y, k = 0.042, font = 2, c = 0x000000, z = 0.1}, 14)
	end
	-- first what was picked up on the road; the prize for the place comes a moment later
	local coins = if self.prize then self.prize.coins else self.race and self.race.player.coins or 0
	s:Add({id = "coin", s = "currency_coins", x = -0.44, y = 0.41, w = 0.06, h = 0.06, z = 0.1}, 14)
	s:Add({id = "coins", text = "+" .. coins, x = -0.395, y = 0.41, k = 0.055, font = 0, align = 0, c = 0xffffff, z = 0.1}, 14)
	if self.prize and self.prize.gems > 0 then
		s:Add({id = "gem", s = "currency_gems", x = -0.17, y = 0.41, w = 0.0375, h = 0.06, z = 0.1}, 14)
		s:Add({id = "gems", text = "+" .. self.prize.gems, x = -0.135, y = 0.41, k = 0.055, font = 0, align = 0, c = 0xffffff, z = 0.1}, 14)
	end
	s:Add({id = "next", s = "button_1", x = {-0.125, 0.5}, y = 0.42, w = 0.2, h = 0.1325, z = 0.1, shade = true}, 20)
	s:Add({id = "nextpic", s = "button_ffwd", x = {-0.125, 0.5}, y = 0.42, w = 0.071, h = 0.0859, z = 0.1}, 22)
	s:Click("next", {"nextpic"}, function() self:Leave() end)
end

-- out of a race, finished or given up
function Online:Leave()
	self.race, self.info, self.times, self.done, self.go, self.kind = nil, nil, nil, nil, nil, nil
	self:show(nil)
	self.deps.over()
	if self.races then -- back to the first place; the picture stays until Roblox's own loading screen comes
		self:Look("race", "See you soon!")
		self.screen:Show("^frame", false)
		self.screen:Show("^free", false)
		self.found = true
		task.spawn(function() ask:InvokeServer("home") end)
		return
	end
	task.spawn(function()
		ask:InvokeServer("home")
		self.deps.front():Ask("get")
		if self.kind == nil then self:Open() end
	end)
end
function Online:Close()
	self:show(nil)
	self.kind = nil
	self.deps.front():Go("landing")
end

function Online:Update(dt: number, W: number, H: number)
	local s = self.screen
	if not s then return end
	if self.kind == "versus" then
		self.look -= dt
		if self.look <= 0 then self.look = 4 self:refresh() end
	elseif self.kind == "search" then
		self.dots += dt
		self.hintAt -= dt
		if self.hintAt <= 0 then
			self.hintAt, self.hint = 6, self.hint % #HINTS + 1
			s:Set("tip", {text = Words[HINTS[self.hint]] or HINTS[self.hint], fit = 1.05})
		end
		local dots = string.rep(".", math.floor(self.dots * 2) % 4)
		local text
		if self.found then text = if self.races then "Waiting for the other players" .. dots else "Players found! Off to the race" .. dots
		elseif self.left then text = "The race starts in " .. math.max(math.ceil(self.left - (os.clock() - self.leftAt)), 0)
		elseif self.count == 0 then text = "Searching" .. dots
		else text = "Waiting for " .. self.need .. " more " .. (if self.need == 1 then "player" else "players") .. dots end
		s:Set("status", {text = text, fit = 1})
	end
	local wide = 1.42 -- the paper and its arrow: smaller on narrow screens
	if self.kind ~= "race" then s:Move(0, 0, math.min(1, W / H / wide)) end
	s:Update(dt, W, H)
end

return Online
