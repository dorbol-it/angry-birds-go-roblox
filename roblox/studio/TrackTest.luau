-- Whole races on many tracks without drawing: require(this:Clone())(game.ReplicatedStorage.ABG, {{episode, track, event}, ...}, {seed, blocks = false, birds = {..}, log = n})
return function(A, list, opts)
	opts = opts or {}
	local RS = game.ReplicatedStorage
	local C = A:Clone() C.Name = "Cmp2" C.Parent = game.ServerStorage
	local out = {}
	local ok, err = xpcall(function()
		local Race, TC, PI, P = require(C.Race), require(C.TrackCollision), require(C.PlayerInput), require(C.Progress)
		local models, radius = {}, {}
		for _, m in C.Models:GetChildren() do if m.Name:find("^kart_") then models[(m.Name:gsub("_model$", ""))] = require(m) end end
		for _, n in {"items_model", "blocks_model", "extras_model", "modes_model"} do for k, v in require(C.Models[n]).Radius or {} do radius[k] = v end end
		for n, q in list do
			local e, t = q[1], q[2]
			local worked, why = xpcall(function()
				local tier = P.Data.Episodes[e].Tiers[t][q[3] or 1]
				local ev = table.clone(require(C.Data.Events[tier.File .. (if tier.Stages > 0 then "0" .. (q[4] or 0) else "")]))
				if opts.blocks == false then ev.Items = {} end
				local df = RS.Tracks[ev.Track .. "_data"]
				local pool = {} for _, k in P.Data.Karts[P.Data.Episodes[e].Karts] do table.insert(pool, k.Model) end
				local first = nil for _, k in P.Data.Karts[P.Data.Episodes[e].Karts] do if k.Tier == 0 then first = k.Model break end end
				local race = Race.new({event = ev, data = require(df.data), collision = TC.new(df), models = models, itemRadius = radius, playerKart = opts.kart or first, playerBird = (opts.birds or {"red"})[(n - 1) % #(opts.birds or {"red"}) + 1], seed = opts.seed or 3, mods = opts.mods, kartLevel = opts.level, kartPool = pool})
				local p = race.player
				local st = PI.NewSteering(p.car.spec)
				if p.car.sling then p.car:UpdateSling(0, -p.car.sling.fwd * 8.4) race:Touch() while not race.go do race:Update(1/60, 0, 0) end race:Launch(p, 1) end
				local dmg = {}
				local bins, notes, count, mine, t0, f = {}, {}, 0, 0, os.clock(), 0
				while race.state ~= "Finished" and f < 7800 do
					local rd, rs = race.path, p.dist if p.on then rd, rs = p.on.path, p.on.dist end -- own road
					local aim = rd:At(rs + math.max(8, p.car.speed * 0.45)) - p.car.pos
					local up2 = p.dir:Cross(Vector3.yAxis:Cross(p.dir)).Unit aim -= up2 * aim:Dot(up2) -- level with the road
					local a = math.atan2(aim:Dot(p.car.right), aim:Dot(p.car.fwd))
					if opts.birds and f % 600 == 300 then race:UseAbility(p) end
					local before = {} for i, k in race.karts do before[i] = {k.dist, k.lateral, k.car.speed, k.car.airTime, k.noGround, k.car.slowTime, k.car.pos.Y} end
					for _, x in race:Update(1/60, st:Update(1/60, if a > 0.06 then 1 elseif a < -0.06 then -1 else 0, 0), 0) do
						if x[1] == "part" or x[1] == "loose" or x[1] == "wreck" then local w = x[2] == 1 and "me " or "" local key = w .. x[1] dmg[key] = (dmg[key] or 0) + 1 end -- loosen
						if x[1] == "respawn" then
							count += 1 if x[2] == 1 then mine += 1 end
							local b = before[x[2]]
							local bin = math.floor(b[1] / 50) * 50
							bins[bin] = (bins[bin] or 0) + 1
							if #notes < (opts.log or 0) then table.insert(notes, string.format("k%d d%.0f lat%.0f v%.0f air%.1f ng%.1f slow%.1f h%.0f", x[2], b[1], b[2], b[3], b[4], b[5], b[6], b[7] - race.path:At(b[1]).Y)) end
						end
					end
					f += 1 if opts.trace then opts.trace(race, f, out) end
					if f % 60 == 0 then task.wait() end
				end
				local times, l, s = {}, {}, {}
				for _, k in race.karts do table.insert(times, if k.finished then string.format("%.0f", k.finished) else "@" .. math.floor(k.dist)) end
				for d, c in bins do table.insert(l, {d, c}) end
				table.sort(l, function(x, y) return x[2] > y[2] end)
				for i = 1, math.min(#l, 5) do table.insert(s, l[i][1] .. ":" .. l[i][2]) end
				table.insert(out, string.format("%d/%d %s %s len %.0f | %s place %d won %s | put back %d, me %d (%s) | %s | parts off %d (me %d) loose %d birds out %d (me %d) | %.2f ms%s", e, t, string.sub(ev.Track, 6), race.mode, race.path.Total, race.state, p.position, tostring(race.won), count, mine, table.concat(s, " "), table.concat(times, " "), (dmg["part"] or 0) + (dmg["me part"] or 0), dmg["me part"] or 0, (dmg["loose"] or 0) + (dmg["me loose"] or 0), (dmg["wreck"] or 0) + (dmg["me wreck"] or 0), dmg["me wreck"] or 0, (os.clock() - t0) / f * 1000, if #notes > 0 then "\n   " .. table.concat(notes, "\n   ") else ""))
			end, function(x) return tostring(x) .. "\n" .. debug.traceback() end)
			if not worked then table.insert(out, e .. "/" .. t .. " FAILED " .. string.sub(why, 1, 600)) end
		end
	end, function(x) return tostring(x) .. debug.traceback() end)
	C:Destroy()
	if not ok then table.insert(out, err) end
	return table.concat(out, "\n")
end
