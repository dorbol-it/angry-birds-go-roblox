-- Who races whom. Pure rules without any service, so that they can be tested; OnlineServer keeps the lists in a place all servers can reach.
-- Our rules: a race needs at least 3 real players and has 8 karts, Versus is one against one. Waiting times are ours.
-- One list (for each mode, and for each friend's room) = {open = lobby or nil, closed = {lobbies that are on their way to the race}}
-- lobby = {id, seed, start (when it goes off), members = {{id, name, bird, karts = {type = model}, tracks = {"e:t"}, seen}}, episode, file}
local Progress = require(script.Parent.Progress)
local Scoring = require(script.Parent.Data.Scoring)
local P = Progress.Data

local M = {}
M.Rules = {
	race = {least = 3, most = 8, gather = 10}, -- gather: seconds for more players to come once there are enough
	versus = {least = 2, most = 2, gather = 0},
	friend = {least = 2, most = 2, gather = 0},
}
M.Wait = 45 -- seconds until "no players found"
local GONE, KEEP = 12, 60 -- a player who was not heard of for so long is out; closed lobbies stay that long

-- What a place brings (our choice; ours). Coins like in the single-player races (CMetagameManager::CalcEarnings: by place and the level of the event), gems for the
-- first three of a race and for winning Versus against a random player; against a friend only coins, and at most so many gems a day, so that nobody wins them by arrangement.
M.GemsADay = 200
function M.Prize(mode: string, place: number, level: number): (number, number)
	local e = Scoring.Earnings
	local total = e.m * level ^ e.t + e.c
	local share = if mode ~= "race" then (if place == 1 then 0.2 else 0.05) elseif place == 1 then e.Win else e.Second + (e.Last - e.Second) * (math.min(place, 8) - 2) / 6
	local gems = if mode == "race" then ({40, 30, 20})[place] or 0 elseif mode == "versus" and place == 1 then 10 else 0 -- our numbers
	return math.ceil(math.floor(total * share) / 10) * 10, gems
end

-- the first race of a track
function M.RaceOf(e: number, t: number): string?
	local list = P.Episodes[e] and P.Episodes[e].Tiers[t] or {}
	for _, ev in list do if ev.Mode == "RACE" and ev.Stages == 0 then return ev.File end end
	for _, ev in list do if ev.Mode == "RACE" then return ev.File .. "00" end end
	return nil
end

-- "Race real opponents on tracks you've unlocked in Single Player" (QUICK_RACE_MATCHMAKING_HELP_TEXT_1), with a kart made for them
function M.Who(state)
	local karts, tracks = {}, {}
	for e, ep in P.Episodes do
		if e > 5 then break end -- the sixth is Jenga
		local id = state.current[ep.Karts]
		local own = id and Progress.Karts[id]
		if not own then continue end
		karts[ep.Karts] = own.Model
		for t = 1, 3 do if M.RaceOf(e, t) and Progress.TrackOpen(state, e, t) then table.insert(tracks, `{e}:{t}`) end end
	end
	return {bird = state.bird, karts = karts, tracks = tracks}
end

local function common(members): {string}
	local count, list = {}, {}
	for _, m in members do for _, t in m.tracks do count[t] = (count[t] or 0) + 1 end end
	for t, n in count do if n == #members then table.insert(list, t) end end
	table.sort(list)
	return list
end
local function mine(lobby, id: number): number?
	for i, m in lobby.members do if m.id == id then return i end end
	return nil
end

-- One look at the list by one player. joinOnly: do not open a new lobby (a friend's room that is gone).
-- Gives the new list and {go = lobby} (off to the race), {gone = true} or {members, start}
function M.Step(list, me, now: number, mode: string, id: string, seed: number, joinOnly: boolean?)
	local rule = M.Rules[mode]
	list = list or {}
	local closed = {}
	for _, l in list.closed or {} do if now - l.start < KEEP then table.insert(closed, l) end end
	list.closed = closed
	for _, l in closed do if l.id == me.last and mine(l, me.id) then return list, {go = l} end end
	local open = list.open
	if open then
		local stay = {}
		for _, m in open.members do if m.id == me.id or now - m.seen < GONE then table.insert(stay, m) end end
		open.members = stay
		if #stay == 0 then open = nil end
	end
	if not open then
		if joinOnly then list.open = nil return list, {gone = true} end
		open = {id = id, seed = seed, members = {}}
	end
	list.open = open
	local at = mine(open, me.id)
	if at then open.members[at].seen = now
	elseif #open.members < rule.most then
		local with = table.clone(open.members)
		table.insert(with, me)
		if #common(with) == 0 then return list, {members = {me}} end -- nothing they could race on together: waits for the next lobby
		table.insert(open.members, {id = me.id, name = me.name, bird = me.bird, karts = me.karts, tracks = me.tracks, seen = now})
	end
	if joinOnly and #open.members < 2 then list.open = nil return list, {gone = true} end -- the friend has left
	if #open.members < rule.least then open.start = nil elseif not open.start then open.start = now + rule.gather end
	if open.start and (now >= open.start or #open.members >= rule.most) then
		local tracks = common(open.members)
		local e, t = string.match(tracks[seed % #tracks + 1], "(%d+):(%d+)")
		open.episode, open.file, open.mode, open.start = tonumber(e), M.RaceOf(tonumber(e), tonumber(t)), mode, now
		for _, m in open.members do m.tracks, m.seen = nil, nil end
		table.insert(closed, open)
		list.open = nil
		return list, {go = open}
	end
	return list, {id = open.id, members = open.members, start = open.start}
end
function M.Leave(list, id: number)
	if not list or not list.open then return list end
	local at = mine(list.open, id)
	if at then table.remove(list.open.members, at) end
	if #list.open.members < 1 then list.open = nil end
	return list
end

return M
