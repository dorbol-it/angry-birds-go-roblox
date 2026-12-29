--!native
--!optimize 2
-- The original collision triangles of a track, in game units. Everything the kart and camera touch is tested here, not by Roblox physics.
-- Surface filters are from the 1.8.7 game code: wheels only touch what can be driven on (the ray callback of CCar::UpdateGroundInfo).
local EncodingService = game:GetService("EncodingService")
local Surfaces = require(script.Parent.Data.Surfaces)

-- A triangle's front is where its corners run round it: loops, corkscrews and wall rides have road that faces sideways or down.
local CELL = 8
local WHEEL_SKIPS, NO_SKIPS = {}, {}
for i, s in Surfaces do if not s.Drivable then WHEEL_SKIPS[i] = true end end
local BODY_SKIPS = {[8] = true, [29] = true, [30] = true, [33] = true, [37] = true, [38] = true} -- the second collision group: volumes, not walls
local CAMERA_SKIPS = {[29] = true, [30] = true, [33] = true, [37] = true, [38] = true}

local TrackCollision = {}
TrackCollision.__index = TrackCollision

local floor, abs, min, max = math.floor, math.abs, math.min, math.max

local function decode(folder, kind)
	local text, i = {}, 0
	while folder:FindFirstChild(`col_{kind}_{i}`) do
		table.insert(text, require(folder[`col_{kind}_{i}`]))
		i += 1
	end
	return EncodingService:Base64Decode(buffer.fromstring(table.concat(text)))
end

function TrackCollision.new(folder: Instance)
	local pos, idx, sur = decode(folder, "positions"), decode(folder, "indices"), decode(folder, "surfaces")
	local function v(i)
		return Vector3.new(buffer.readf32(pos, 12 * i), buffer.readf32(pos, 12 * i + 4), buffer.readf32(pos, 12 * i + 8))
	end
	local n = buffer.len(sur)
	local self = setmetatable({
		A = table.create(n), B = table.create(n), C = table.create(n), N = table.create(n), S = table.create(n),
		cells = {}, stamp = table.create(n, 0), tick = 0, lowest = math.huge,
	}, TrackCollision)
	for t = 0, n - 1 do
		local a, b, c = v(buffer.readu16(idx, 6 * t)), v(buffer.readu16(idx, 6 * t + 2)), v(buffer.readu16(idx, 6 * t + 4))
		local nn = (b - a):Cross(c - a)
		nn = if nn.Magnitude > 1e-9 then nn.Unit else Vector3.yAxis
		local k = t + 1
		self.A[k], self.B[k], self.C[k], self.N[k], self.S[k] = a, b, c, nn, buffer.readu8(sur, t)
		self.lowest = min(self.lowest, a.Y, b.Y, c.Y)
		for cx = floor(min(a.X, b.X, c.X) / CELL), floor(max(a.X, b.X, c.X) / CELL) do
			for cz = floor(min(a.Z, b.Z, c.Z) / CELL), floor(max(a.Z, b.Z, c.Z) / CELL) do
				local key = cx * 65536 + cz
				local list = self.cells[key]
				if not list then list = {} self.cells[key] = list end
				table.insert(list, k)
			end
		end
	end
	return self
end

-- A solid two-sided wall that is not part of the track (event items)
function TrackCollision:AddQuad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, surface: number)
	for _, t in {{a, b, c}, {a, c, d}} do
		local k = #self.S + 1
		self.both = self.both or {}
		self.both[k] = true
		self.A[k], self.B[k], self.C[k], self.N[k], self.S[k], self.stamp[k] = t[1], t[2], t[3], (t[2] - t[1]):Cross(t[3] - t[1]).Unit, surface, 0
		for cx = floor(min(t[1].X, t[2].X, t[3].X) / CELL), floor(max(t[1].X, t[2].X, t[3].X) / CELL) do
			for cz = floor(min(t[1].Z, t[2].Z, t[3].Z) / CELL), floor(max(t[1].Z, t[2].Z, t[3].Z) / CELL) do
				local key = cx * 65536 + cz
				if not self.cells[key] then self.cells[key] = {} end
				table.insert(self.cells[key], k)
			end
		end
	end
end

-- Nearest crossing of the segment origin -> origin + vec. Returns fraction, triangle. oneSided: only hits from the upper side.
local function cast(self, origin: Vector3, vec: Vector3, skips, oneSided: boolean)
	local e = origin + vec
	local A, B, C, N, S, stamp = self.A, self.B, self.C, self.N, self.S, self.stamp
	self.tick += 1
	local tick = self.tick
	local best, hit = math.huge, nil
	for cx = floor(min(origin.X, e.X) / CELL), floor(max(origin.X, e.X) / CELL) do
		for cz = floor(min(origin.Z, e.Z) / CELL), floor(max(origin.Z, e.Z) / CELL) do
			local list = self.cells[cx * 65536 + cz]
			if list then
				for _, i in list do
					if stamp[i] ~= tick then
						stamp[i] = tick
						if not skips[S[i]] and not (oneSided and N[i]:Dot(vec) >= 0) then
							local a = A[i]
							local e1, e2 = B[i] - a, C[i] - a
							local p = vec:Cross(e2)
							local det = e1:Dot(p)
							if abs(det) > 1e-9 then
								local inv = 1 / det
								local s = origin - a
								local u = s:Dot(p) * inv
								if u >= 0 and u <= 1 then
									local q = s:Cross(e1)
									local w = vec:Dot(q) * inv
									if w >= 0 and u + w <= 1 then
										local t = e2:Dot(q) * inv
										if t >= 0 and t <= 1 and t < best then best, hit = t, i end
									end
								end
							end
						end
					end
				end
			end
		end
	end
	return best, hit
end

-- Wheel ray: point, normal, surface id
function TrackCollision:Ray(origin: Vector3, vec: Vector3)
	local t, i = cast(self, origin, vec, WHEEL_SKIPS, true)
	if i then return origin + vec * t, self.N[i], self.S[i] end
	return nil
end

-- The first thing of any kind that faces the ray, also volumes and unseen walls (what CCar::Integrate looks at below a kart in the air)
function TrackCollision:Any(origin: Vector3, vec: Vector3)
	local t, i = cast(self, origin, vec, NO_SKIPS, true)
	if i then return origin + vec * t, self.N[i], self.S[i] end
	return nil
end

function TrackCollision:CameraRay(origin: Vector3, vec: Vector3)
	local t, i = cast(self, origin, vec, CAMERA_SKIPS, false)
	if i then return origin + vec * t end
	return nil
end

local function closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3): Vector3
	local ab, ac, ap = b - a, c - a, p - a
	local d1, d2 = ab:Dot(ap), ac:Dot(ap)
	if d1 <= 0 and d2 <= 0 then return a end
	local bp = p - b
	local d3, d4 = ab:Dot(bp), ac:Dot(bp)
	if d3 >= 0 and d4 <= d3 then return b end
	local vc = d1 * d4 - d3 * d2
	if vc <= 0 and d1 >= 0 and d3 <= 0 then return a + ab * (d1 / (d1 - d3)) end
	local cp = p - c
	local d5, d6 = ab:Dot(cp), ac:Dot(cp)
	if d6 >= 0 and d5 <= d6 then return c end
	local vb = d5 * d2 - d1 * d6
	if vb <= 0 and d2 >= 0 and d6 <= 0 then return a + ac * (d2 / (d2 - d6)) end
	local va = d3 * d6 - d5 * d4
	if va <= 0 and d4 - d3 >= 0 and d5 - d6 >= 0 then return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))) end
	local k = 1 / (va + vb + vc)
	return a + ab * (vb * k) + ac * (vc * k)
end

function TrackCollision:CameraSphere(centre: Vector3, radius: number)
	local best, point, normal = radius, nil, nil
	for cx = floor((centre.X - radius) / CELL), floor((centre.X + radius) / CELL) do
		for cz = floor((centre.Z - radius) / CELL), floor((centre.Z + radius) / CELL) do
			local list = self.cells[cx * 65536 + cz]
			if list then
				for _, i in list do
					if not CAMERA_SKIPS[self.S[i]] then
						local q = closest(centre, self.A[i], self.B[i], self.C[i])
						local d = (centre - q).Magnitude
						if d < best then
							best, point = d, q
							normal = if d > 1e-5 then (centre - q) / d else self.N[i]
						end
					end
				end
			end
		end
	end
	return point, normal
end

-- Does the way from a to b cross a soft wall (surface 30, only on the sky tracks)?
function TrackCollision:SoftWall(a: Vector3, b: Vector3): boolean
	if not self.soft then
		self.soft = {}
		for i, s in self.S do if s == 30 then table.insert(self.soft, i) end end
	end
	local dir = b - a
	for _, i in self.soft do
		local n, p = self.N[i], self.A[i]
		local den = n:Dot(dir)
		if math.abs(den) > 1e-6 then
			local t = n:Dot(p - a) / den
			if t > 0 and t < 1 then
				local at, q, r = a + dir * t, self.B[i], self.C[i]
				local u, v, w = (q - p):Cross(at - p):Dot(n), (r - q):Cross(at - q):Dot(n), (p - r):Cross(at - r):Dot(n)
				if (u >= 0 and v >= 0 and w >= 0) or (u <= 0 and v <= 0 and w <= 0) then return true end
			end
		end
	end
	return false
end

-- Is p inside a closed volume of this surface (thermals)? Straight up from p, the first face of the volume must be a back face.
function TrackCollision:InVolume(p: Vector3, surface: number): boolean
	if not self.hasVolumes then
		if self.hasVolumes == nil then
			self.hasVolumes = false
			for _, s in self.S do if Surfaces[s] and Surfaces[s].Thermal then self.hasVolumes = true break end end
		end
		if not self.hasVolumes then return false end
	end
	local list, n = self.cells[floor(p.X / CELL) * 65536 + floor(p.Z / CELL)], 0
	for _, i in list or {} do
		if self.S[i] == surface then
			local a, b, c = self.A[i], self.B[i], self.C[i]
			local x0, z0, x1, z1 = b.X - a.X, b.Z - a.Z, c.X - a.X, c.Z - a.Z
			local det = x0 * z1 - x1 * z0
			if abs(det) > 1e-9 then
				local x, z = p.X - a.X, p.Z - a.Z
				local u, w = (x * z1 - x1 * z) / det, (x0 * z - x * z0) / det
				if u >= 0 and w >= 0 and u + w <= 1 and a.Y + u * (b.Y - a.Y) + w * (c.Y - a.Y) > p.Y then n += 1 end
			end
		end
	end
	return n % 2 == 1
end

-- Convex hull helper: the outward planes of a small set of corners
function TrackCollision.HullPlanes(corners: {Vector3})
	local centre = Vector3.zero
	for _, c in corners do centre += c / #corners end
	local planes = {}
	for i = 1, #corners do
		for j = i + 1, #corners do
			for k = j + 1, #corners do
				local n = (corners[j] - corners[i]):Cross(corners[k] - corners[i])
				if n.Magnitude > 1e-6 then
					n = n.Unit
					if n:Dot(corners[i] - centre) < 0 then n = -n end
					local d, outer = n:Dot(corners[i]), true
					for _, c in corners do if n:Dot(c) > d + 2e-3 then outer = false break end end
					if outer then
						local new = true
						for _, p in planes do if p.n:Dot(n) > 0.9995 then new = false break end end
						if new then table.insert(planes, {n = n, d = d}) end
					end
				end
			end
		end
	end
	return planes
end

-- Triangles that reach inside the hull. Each hit: point (middle of the part inside), normal (towards the kart), surface id.
-- The original finds these with CXGSHull::FindHits; this does the same job by clipping each triangle against the hull.
function TrackCollision:HullHits(centre: Vector3, rot: CFrame, corners: {Vector3}, planes, radius: number)
	local hits = {}
	local wp
	self.tick += 1
	local tick, stamp = self.tick, self.stamp
	for cx = floor((centre.X - radius) / CELL), floor((centre.X + radius) / CELL) do
		for cz = floor((centre.Z - radius) / CELL), floor((centre.Z + radius) / CELL) do
			local list = self.cells[cx * 65536 + cz]
			if list then
				for _, i in list do
					if stamp[i] ~= tick then
						stamp[i] = tick
						local a, n = self.A[i], self.N[i]
						local side = n:Dot(centre - a)
						if abs(side) < radius and not BODY_SKIPS[self.S[i]] then
							if not wp then -- hull planes in the world, made only when something is near
								wp = table.create(#planes)
								for k, p in planes do
									local wn = rot:VectorToWorldSpace(p.n)
									wp[k] = {wn, p.d + wn:Dot(centre)}
								end
							end
							local poly = {a, self.B[i], self.C[i]}
							for _, p in wp do
								local pn, pd = p[1], p[2]
								local out, m = {}, #poly
								for k = 1, m do
									local u, w = poly[k], poly[k % m + 1]
									local du, dw = pn:Dot(u) - pd, pn:Dot(w) - pd
									if du <= 0 then table.insert(out, u) end
									if (du < 0 and dw > 0) or (du > 0 and dw < 0) then table.insert(out, u + (w - u) * (du / (du - dw))) end
								end
								poly = out
								if #poly == 0 then break end
							end
							if #poly > 0 then
								local mid = Vector3.zero
								for _, q in poly do mid += q / #poly end
								table.insert(hits, {point = mid, normal = if side < 0 and self.both and self.both[i] then -n else n, surface = self.S[i]})
							end
						end
					end
				end
			end
		end
	end
	return hits
end

return TrackCollision
