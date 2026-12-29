-- TrackTest, but no loop can hang: every loop of the race code looks at the clock and stops the race with the line it was in.
-- require(this:Clone())(list, opts, seconds for one race, seconds for all). list: {{name, {episode, track, event, stage}, kart?, seed}}
return function(list, birds, one, all)
	local SS = game.ServerStorage
	local A = game.ReplicatedStorage.ABG:Clone() A.Name = "Guard" A.Parent = SS
	local T = SS.TrackTest:Clone() T.Name = "GuardTest"
	local tick = Instance.new("ModuleScript") tick.Name = "TICK"
	tick.Source = "local s = {n = 0, stop = math.huge}\nfunction s.go() s.n += 1 if s.n % 500 == 0 and os.clock() > s.stop then error('HANG') end end\nreturn s"
	tick.Parent = SS
	local function guard(src)
		local out = {}
		for line in (src .. "\n"):gmatch("(.-)\n") do
			local code = line:match("^(.-)%-%-") or line
			if (code:find("%f[%w]while%f[%W]") or code:find("%f[%w]for%f[%W]")) then line = line:gsub("%f[%w]do%f[%W]", "do TICK() ") end
			table.insert(out, line)
		end
		return "local TICK = require(game.ServerStorage.TICK).go " .. table.concat(out, "\n") -- without --!native: Studio froze after about 15 fresh copies of native code
	end
	for _, n in {"Race", "CarSim", "RaceAI", "TrackCollision", "TrackPath", "Powers", "Blocks", "Boss", "Score", "Damage"} do local c = A:FindFirstChild(n) if c then c.Source = guard(c.Source) end end
	T.Source = guard(T.Source)
	T.Parent = SS
	local s, out, t0 = require(tick), {}, os.clock()
	for i, q in list do
		if os.clock() - t0 > all then table.insert(out, "NEXT " .. i) break end
		local t = os.clock()
		s.stop = t + one
		local ok, r = pcall(function() return require(T:Clone())(A, {q[2]}, {seed = q[4] or 4, birds = birds, kart = q[3]}) end)
		table.insert(out, string.format("%s s%d [%.1f s] %s", q[1], q[4] or 4, os.clock() - t, string.sub(tostring(r), 1, 1100)))
		task.wait()
	end
	A:Destroy() T:Destroy() tick:Destroy()
	local c = SS:FindFirstChild("Cmp2") if c then c:Destroy() end
	return table.concat(out, "\n")
end
