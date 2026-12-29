-- The original racing line of a track: where a kart is along it, where it starts, and where the start and finish lines are. Game units.
local TrackPath = {}
TrackPath.__index = TrackPath

function TrackPath.new(data, name: string?)
	local raw = data.Splines[name or "race_001"]
	local self = setmetatable({P = {}, Upv = {}, Left = {}, Right = {}, D = {0}, Mat = {}, index = 1, data = data, name = name or "race_001"}, TrackPath)
	for i, p in raw do
		self.P[i], self.Upv[i] = Vector3.new(p[1], p[2], p[3]), Vector3.new(p[4], p[5], p[6])
		self.Left[i], self.Right[i], self.Mat[i] = p[8], p[9], p[10]
		if i > 1 then self.D[i] = self.D[i - 1] + (self.P[i] - self.P[i - 1]).Magnitude end
	end
	self.Total = self.D[#self.D]
	return self
end

function TrackPath:Helper(name: string): Vector3?
	for _, h in self.data.Helpers do if h[1] == name then return Vector3.new(h[14], h[15], h[16]) end end
	return nil
end

-- Position, direction and up at a distance along the line; side > 0 is to the right
function TrackPath:At(d: number, side: number?)
	d = math.clamp(d, 0, self.Total)
	local i = 1
	while i < #self.P - 1 and self.D[i + 1] < d do i += 1 end
	local t = (d - self.D[i]) / math.max(self.D[i + 1] - self.D[i], 1e-6)
	local dir = (self.P[i + 1] - self.P[i]).Unit
	local up = self.Upv[i]:Lerp(self.Upv[i + 1], t).Unit
	return self.P[i]:Lerp(self.P[i + 1], t) + up:Cross(dir).Unit * (side or 0), dir, up
end

-- Follow a kart: only looks near the last known place, so crossing roads are not mixed up. Returns distance and direction.
function TrackPath:Track(p: Vector3, everywhere: boolean?)
	local best, bi, bt = math.huge, self.index, 0
	local lo, hi = math.max(self.index - 4, 1), math.min(self.index + 24, #self.P - 1)
	if everywhere then lo, hi = 1, #self.P - 1 end
	for i = lo, hi do
		local a, ab = self.P[i], self.P[i + 1] - self.P[i]
		local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
		local d = (a + ab * t - p).Magnitude
		if d < best then best, bi, bt = d, i, t end
	end
	self.index = bi
	return self.D[bi] + (self.D[bi + 1] - self.D[bi]) * bt, (self.P[bi + 1] - self.P[bi]).Unit, best
end

-- A separate place marker on the same line, one per kart
function TrackPath:Cursor() return setmetatable({index = 1}, {__index = self}) end

function TrackPath:Seg(d: number): number
	local lo, hi = 1, #self.P - 1
	while lo < hi do
		local m = (lo + hi + 1) // 2
		if self.D[m] <= d then lo = m else hi = m - 1 end
	end
	return lo
end

function TrackPath:Lateral(p: Vector3, d: number): number
	local i = self:Seg(d)
	local dir = (self.P[i + 1] - self.P[i]).Unit
	return (p - self:At(d)):Dot(self.Upv[i]:Cross(dir).Unit)
end

-- narrowest half widths (left, right) between two distances
function TrackPath:MinWidths(a: number, b: number): (number, number)
	local l, r = math.huge, math.huge
	for i = self:Seg(a), math.min(self:Seg(b) + 1, #self.P) do l, r = math.min(l, self.Left[i]), math.min(r, self.Right[i]) end
	return l, r
end

-- corner radius at every point: length over turned angle within 15 to each side (1.8.7 CSpline::CalcSharpness, GetRadiusOfCurvatureOverDist)
function TrackPath:Radii()
	if self.R then return self.R end
	local P, D, n = self.P, self.D, #self.P
	local function seg(i) return if i < n then D[i + 1] - D[i] else 0 end
	local function dir(i) return (P[math.min(i + 1, n)] - P[math.min(i, n - 1)]).Unit end
	local turn, R = table.create(n, 0), table.create(n)
	for i = 2, n do -- how far the line turns at a point, seen on the road surface
		local before, f = dir(i - 1), dir(i)
		turn[i] = math.atan2(before:Dot(f), before:Dot(self.Upv[i]:Cross(f).Unit)) - math.pi / 2
	end
	for i = 1, n do
		local last = seg(i)
		local length, sum, left, k = last, turn[i], 15 - last, i
		while left > 0 and k < n do
			k += 1
			last = seg(k)
			length += last
			sum += turn[k]
			left -= last
		end
		length -= last / 2
		k = i - 1
		last = if k >= 1 then seg(k) else 0
		left = 15 - last
		length += last
		while left > 0 and k > 1 do
			sum += turn[k]
			k -= 1
			last = seg(k)
			left -= last
			length += last
		end
		length -= last / 2
		R[i] = if sum == 0 then 50000 else math.min(length / math.abs(sum), 50000)
	end
	self.R = R
	return R
end

-- Place of an event item: fraction along the points of the line (or a distance when 1 or more), lateral as a share of the half width
-- (CEnvObjectManager::GenerateHelperAtSplineRelativePosition)
function TrackPath:ItemPoint(fraction: number, lateral: number, along: number, across: number)
	local n = #self.P
	local t = (if fraction >= 1 then fraction / self.Total * n else fraction * n) + along * n / self.Total
	local i = math.clamp(math.floor(t) + 1, 1, n - 1)
	local f = math.clamp(t + 1 - i, 0, 1)
	local dir = (self.P[i + 1] - self.P[i]).Unit
	local right = self.Upv[i]:Cross(dir).Unit
	local w = if lateral > 0 then math.min(self.Right[i], self.Right[i + 1]) else math.min(self.Left[i], self.Left[i + 1])
	return self.P[i]:Lerp(self.P[i + 1], f) + right * (lateral * w + (if lateral > 0 then across else -across)), dir
end

-- Player start: the racing line at the start line (CEnvObjectManager::CreateSlingshots, player 1)
function TrackPath:Start()
	local d = self:Track(self:Helper("spline_startline") or self.P[1], true)
	return d, self:At(d)
end

return TrackPath
