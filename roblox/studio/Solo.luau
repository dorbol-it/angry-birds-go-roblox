-- One kart alone on a track, following the racing line, with a log: require(this:Clone())(ABG, eventFile, kart, {from, to, every, bird, mods})
return function(A, evname, kart, o)
	o = o or {}
	local C = A:Clone() C.Name = "Cmp3" C.Parent = game.ServerStorage
	local out = {}
	local ok, err = xpcall(function()
		local TC, TP, Sim, PI = require(C.TrackCollision), require(C.TrackPath), require(C.CarSim), require(C.PlayerInput)
		if o.patch then o.patch(C, Sim, TC, TP) end
		local ev = require(C.Data.Events[evname])
		local df = game.ReplicatedStorage.Tracks[ev.Track .. "_data"]
		local data = require(df.data)
		local tc, path = TC.new(df), TP.new(data)
		local car = Sim.new(Sim.Spec(kart, o.mods or {Handling = 0, Acceleration = 0, TopSpeed = 0}), require(C.Models[kart .. "_model"]), tc)
		local d0 = path:Start()
		local at, dir = path:At(o.start or d0)
		if o.start then car:Place(at, dir, Vector3.yAxis, o.speed or 40) path:Track(at, true) else
			car:EnterSling(at, dir) car:UpdateSling(0, -car.sling.fwd * 8.4) car:Launch(1) end
		local st = PI.NewSteering(car.spec)
		local d, resp, last, maxv, f, wreck = o.start or d0, 0, -1, 0, 0, {}
		while f < 60 * (o.time or 200) and d < path.Total - 5 do
			local dirn d, dirn = path:Track(car.pos)
			car.trackDir = dirn
			if o.each then o.each(car, path, d) end
			local aim = path:At(d + math.max(8, car.speed * (o.look or 0.45))) - car.pos
			local a = math.atan2(aim:Dot(car.right), aim:Dot(car.fwd))
			car:Update(1 / 60, st:Update(1 / 60, if o.free then 0 elseif a > 0.06 then 1 elseif a < -0.06 then -1 else 0, 0), 0)
			maxv = math.max(maxv, car.speed)
			f += 1
			if d >= (o.from or 0) and d <= (o.to or -1) and f % (o.every or 15) == 0 then
				local h = path:At(d)
				local g, _, s = tc:Ray(car.pos + Vector3.new(0, 1, 0), Vector3.new(0, -500, 0))
				table.insert(out, string.format("t%.2f d%.0f v%.0f (up %.0f) lat%.1f over line %.1f over ground %s s%s wheels %d pitch %.0f hits %d", f / 60, d, car.speed, car.vel.Y, path:Lateral(car.pos, d), car.pos.Y - h.Y, if g then string.format("%.1f", car.pos.Y - g.Y) else "-", tostring(s), car:WheelsDown(), math.deg(math.asin(car.fwd.Y)), car.hits))
			end
			if car.respawn then
				resp += 1
				table.insert(out, string.format("RESPAWN d%.0f v%.0f lat%.1f h%.1f air%.1f", d, car.speed, path:Lateral(car.pos, d), car.pos.Y - path:At(d).Y, car.airTime))
				local back = math.max(d - 20, 0)
				for _ = 1, 60 do local p = path:At(back) if tc:Ray(p + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0)) then break end back -= 5 end
				local p, dd = path:At(back) car:Place(p, dd, Vector3.yAxis, 30) path:Track(p, true) d = back
				if resp > (o.max or 30) then break end
			end
			if car.pos.Y - path:At(d).Y < -60 then car.respawn = true end
			if f % 120 == 0 then task.wait() end
		end
		table.insert(out, string.format("%s %s: %.1f s, d %.0f of %.0f, respawns %d, top %.0f", evname, kart, f / 60, d, path.Total, resp, maxv))
	end, function(x) return tostring(x) .. debug.traceback() end)
	C:Destroy()
	if not ok then table.insert(out, err) end
	return table.concat(out, "\n")
end
