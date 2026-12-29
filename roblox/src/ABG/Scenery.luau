--!native
-- Scenery that moves by itself: cable cars, train, ferris wheel, merry-go-round, helicopters (animgeo_*.xga, stiff parts on recorded paths, 15 places a second).
-- And what the shaders of the original move (shaders.xmat): hopping crowds, signs and airships that rise and sink, water that runs (its picture slides).
-- Where: the points named animgeo_* in the track files. The points for two more trains have no recording in 1.8.7 or 2.9.2, so nothing stands there, as in the original.
local EncodingService, AssetService = game:GetService("EncodingService"), game:GetService("AssetService")
local TURN = CFrame.Angles(0, math.pi, 0)
local MOVING = require(script.Parent.Data.Moving)
-- height, turns per second, phase per alpha (radians); tethered: the height grows along the rope instead. The clock of the original goes round in 20 s.
local CLOUDS = require(script.Parent.Data.Clouds)
local KINDS = {Cloud = {20, 0.05, math.pi * 2}, Crowd = {5, 2, math.pi * 2}, Sign = {5, 0.2, 45}, Airship = {100, 0.05, 45}, Tethered = {18, 0.1, 0}}
-- water: how far the picture moves per second (texture coordinates); cloth: how far it swings along x, y, z (units), times the alpha of a point
local SHAKING = require(script.Parent.Data.Shaking)
local WATER = {Sea = Vector2.new(0.09, -0.04), Fall = Vector2.new(0, -0.6), Water = Vector2.new(-0.05, 0.1)}
local CLOTH = {Flag0 = Vector3.new(0.05, 0.5, 0.5), Flag45 = Vector3.new(0.2, 0.5, 0.5), Flag90 = Vector3.new(0.5, 0.5, 0.05), Flag315 = Vector3.new(0.5, 0.5, 0.2)}
local SWING, WAVE = 125.7 * 0.05, Vector3.new(1.667, 0.8333, 1.667)
local NEAR = 130 * 3 -- cloth farther away than this stays still (studs)
local PLACES = {
	theme006_run001 = {animgeo_cablecar01t006r001 = {1039.47, 758.12, 1100.69}, animgeo_cablecar02t006r001 = {581.18, 305.34, 1033.46},
		animgeo_cablecar03t006r001 = {115.88, -386.16, 414.44}, animgeo_cablecar04t006r001 = {26.28, -468.89, 524.39}},
	theme006_run002 = {animgeo_ferriswheelt006r002 = {-857.21, 399.42, 493.11}, animgeo_train01t006r002 = {-898.34, 300.08, 267.79},
		animgeo_merrygoroundt006r002 = {-938.66, 371.85, 378.45}},
	theme006_run003 = {animgeo_helicoptor01t006r003 = {-772.28, 679.22, 688.11}, animgeo_helicoptor02t006r003 = {14.46, -121.16, 695.38},
		animgeo_helicoptor03t006r003 = {-111.97, -710.8, -112.33}},
}

local Scenery = {}
Scenery.__index = Scenery

local paths = {}
local function path(name: string)
	if paths[name] then return paths[name] end
	for i = 1, 9 do
		local m = script.Parent.Data:FindFirstChild("Scenery" .. i)
		local d = m and require(m)[name]
		if d then
			local data = EncodingService:Base64Decode(buffer.fromstring(d.Data))
			local frames, at, far = table.create(d.Count + 1), 0, d.Far / 32767 * 3
			for f = 1, d.Count + 1 do
				local pose = table.create(d.Parts)
				for p = 1, d.Parts do
					local a, b, c = buffer.readi16(data, at + 6) / 32767, buffer.readi16(data, at + 8) / 32767, buffer.readi16(data, at + 10) / 32767
					pose[p] = CFrame.new(buffer.readi16(data, at) * far, buffer.readi16(data, at + 2) * far, buffer.readi16(data, at + 4) * far, a, b, c, math.sqrt(math.max(1 - a * a - b * b - c * c, 0)))
					at += 12
				end
				frames[f] = pose
			end
			paths[name] = {frames = frames, def = d}
			return paths[name]
		end
	end
	return nil
end

local made = {}

-- Water and cloth need "Allow Mesh / Image APIs" (Experience Settings, Security); without it they stay still.
-- one live picture for all water of a kind
local function water(self, parts: {MeshPart}, speed: Vector2)
	local ok, src, img = pcall(function()
		local src = AssetService:CreateEditableImageAsync(Content.fromUri(parts[1].TextureID))
		return src, AssetService:CreateEditableImage({Size = src.Size})
	end)
	if not ok or not img then return end
	ok = pcall(function()
		img:DrawImage(Vector2.zero, src, Enum.ImageCombineType.Overwrite)
		for _, p in parts do p.TextureContent = Content.fromObject(img) end
	end)
	if not ok then return end
	table.insert(self.waters, {img = img, src = src, speed = speed, at = Vector2.zero})
end

-- a cloth: its points once, with their own phase; false when nothing of it swings
local function cloth(S, part: MeshPart, high: Vector3)
	local ok, mesh = pcall(function() return AssetService:CreateEditableMeshAsync(Content.fromUri(part.MeshId)) end)
	if not ok or not mesh then error("no EditableMesh") end
	local alpha = {}
	for _, f in mesh:GetFaces() do
		local v, c = mesh:GetFaceVertices(f), mesh:GetFaceColors(f)
		for i, id in v do if c[i] and c[i] ~= 0 then alpha[id] = mesh:GetColorAlpha(c[i]) end end
	end
	local scale = part.Size / part.MeshSize
	local points = {}
	for id, w in alpha do
		if w and w > 0.01 then
			local p = mesh:GetPosition(id)
			local g = S.Back(part.CFrame * (p * scale))
			table.insert(points, {id, p, Vector3.new(g.Z, g.X, g.Y) * WAVE, part.CFrame:VectorToObjectSpace(Vector3.new(high.X, high.Y, -high.Z) * 3 * w) / scale})
		end
	end
	if #points == 0 then mesh:Destroy() return false end
	local live = AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
	part:ApplyMesh(live)
	return {mesh = mesh, points = points}
end

function Scenery.new(track: string, S, world: Instance, props: Instance, info, model: Instance)
	local self = setmetatable({list = {}, clock = 0, bobs = {}, parts = {}, frames = {}, ropes = {}, waters = {}, cloths = {}, S = S, turn = 0}, Scenery)
	-- the track stays loaded for the next race, and with it its water and cloth
	local kinds = SHAKING[track]
	if made.model ~= model then -- the last track is gone: give its live pictures and meshes back at once, phones allow only little memory for them
		for _, q in made.waters or {} do q.img:Destroy() q.src:Destroy() end
		for _, q in made.cloths or {} do if type(q.live) == "table" then q.live.mesh:Destroy() end end
		made = {}
	end
	if made.model == model then self.waters, self.cloths = made.waters, made.cloths
	elseif kinds then
		made = {model = model, waters = self.waters, cloths = self.cloths}
		local sets = {}
		for _, p in model:GetDescendants() do
			local k = p:IsA("MeshPart") and kinds[string.match(p.Name, "_m(%d%d%d)_p%d+$") or ""]
			if k and WATER[k] then sets[k] = sets[k] or {} table.insert(sets[k], p)
			elseif k then table.insert(self.cloths, {part = p, high = CLOTH[k], half = p.Size.Magnitude / 2}) end
		end
		for k, parts in sets do task.spawn(water, self, parts, WATER[k]) end
	end
	local set = props:FindFirstChild("moving") and props.moving:FindFirstChild(track)
	local pieces = {} -- the track arrives with every piece in a model of its own
	if set then for _, p in model:GetDescendants() do if p:IsA("MeshPart") then pieces[p.Name] = p end end end
	for name, q in if set then MOVING[track] or {} else {} do
		local src = set:FindFirstChild(name)
		if not src then continue end
		-- the still piece of the track makes room (a track stays loaded for the next race, so it may be gone already)
		local still = string.gsub(name, "_w%d+_p%d+$", "_p")
		for i = 0, 9 do local p = pieces[still .. i] if p then p:Destroy() pieces[still .. i] = nil elseif i > 2 then break end end
		local p = src:Clone()
		local at = CFrame.new(q[1], q[2], q[3]) * TURN
		p.CFrame, p.Parent = at, world
		local k = KINDS[q[4]]
		if q[6] then table.insert(self.ropes, {part = p, at = at, size = p.Size, a = q[5], b = q[6], k = k})
		else
			table.insert(self.parts, p)
			table.insert(self.frames, at)
			table.insert(self.bobs, {at = at, kind = q[4], k = k, w = q[5]})
		end
	end
	-- far clouds: pieces of the track itself (it stays loaded, so they remember where they belong)
	local high = CLOUDS[track]
	if high then
		for _, p in model:GetDescendants() do
			local w = p:IsA("MeshPart") and high[string.match(p.Name, "^(.+)_p%d+$") or ""]
			if w then
				local at = p:GetAttribute("At") or p.CFrame
				p:SetAttribute("At", at)
				table.insert(self.parts, p)
				table.insert(self.frames, at)
				table.insert(self.bobs, {at = at, kind = "Cloud", k = KINDS.Cloud, w = w})
			end
		end
	end
	local models = props:FindFirstChild("scenery")
	for name, at in PLACES[track] or {} do
		local p = path(name)
		if not p or not models then continue end
		local parts, which, offs = {}, {}, {}
		for i = 1, p.def.Parts do
			local whole, n -- a mesh can have several pictures: then it is several parts that keep their places
			for k = 1, 4 do
				local id = `{p.def.Model}_{i}_{k}`
				local src = models:FindFirstChild(id)
				if not src then break end
				local c = info.Centres[id]
				local mid = Vector3.new(c[1], c[2], -c[3]) * 3
				if not whole then whole, n = {lo = mid - src.Size / 2, hi = mid + src.Size / 2}, {} else whole.lo, whole.hi = whole.lo:Min(mid - src.Size / 2), whole.hi:Max(mid + src.Size / 2) end
				table.insert(n, {src, mid})
			end
			for _, q in n or {} do
				local part = q[1]:Clone()
				part.Parent = world
				table.insert(parts, part)
				table.insert(which, i)
				table.insert(offs, CFrame.new(q[2] - (whole.lo + whole.hi) / 2) * TURN)
			end
		end
		table.insert(self.list, {path = p, base = CFrame.new(S.Point(Vector3.new(at[1], at[2], at[3]))), parts = parts, which = which, offs = offs, frames = table.create(#parts)})
	end
	return self
end

function Scenery:Update(dt: number, eye: Vector3)
	self.clock += dt
	for _, q in self.waters do
		local size = q.src.Size
		local at = -q.speed * self.clock * size
		at = Vector2.new(math.floor(at.X % size.X), math.floor(at.Y % size.Y))
		if at ~= q.at then
			q.at = at
			for _, x in if at.X > 0 then {0, size.X} else {0} do for _, y in if at.Y > 0 then {0, size.Y} else {0} do
				q.img:DrawImage(at - Vector2.new(x, y), q.src, Enum.ImageCombineType.Overwrite)
			end end
		end
	end
	-- cloth: only near the camera, at most four pieces per picture
	local left, t = 4, self.clock * SWING
	for _ = 1, #self.cloths do
		self.turn = self.turn % #self.cloths + 1
		local q = self.cloths[self.turn]
		if q.live == false or (q.part.Position - eye).Magnitude - q.half > NEAR then continue end
		if made.no then return end
		if q.live == nil then
			q.live = 0
			local mine = made
			task.spawn(function()
				local ok, r = pcall(cloth, self.S, q.part, q.high)
				if mine ~= made then if ok and r then r.mesh:Destroy() end return end -- the track was left meanwhile
				q.live = if ok then r else false
				if not ok then mine.no = true end
			end)
		elseif q.live ~= 0 then
			local mesh = q.live.mesh
			for _, p in q.live.points do
				local a, h = p[3], p[4]
				-- the three directions swing apart from each other; the part is only ever turned half round, so x and z stay x and z
				mesh:SetPosition(p[1], p[2] + Vector3.new(math.sin(t + a.X) * h.X, math.sin(t + a.Y) * h.Y, math.sin(t + a.Z) * h.Z))
			end
		end
		left -= 1
		if left == 0 then break end
	end
	for i, q in self.bobs do
		local k = q.k
		local s = math.sin(self.clock * k[2] * math.pi * 2 + q.w * k[3])
		self.frames[i] = q.at + Vector3.yAxis * (3 * k[1] * (if q.kind == "Crowd" then s * 0.5 + 0.5 elseif q.kind == "Tethered" then s * q.w else s))
	end
	if #self.parts > 0 then workspace:BulkMoveTo(self.parts, self.frames, Enum.BulkMoveMode.FireCFrameChanged) end
	for _, q in self.ropes do
		local s = math.sin(self.clock * q.k[2] * math.pi * 2) * q.k[1] * 3
		q.part.Size = q.size + Vector3.yAxis * (s * (q.b - q.a))
		q.part.CFrame = q.at + Vector3.yAxis * (s * (q.a + q.b) / 2)
	end
	for _, q in self.list do
		local d = q.path.def
		local x = (self.clock % d.Time) / d.Time * d.Count
		local f = math.min(math.floor(x), d.Count - 1)
		local a, b, k = q.path.frames[f + 1], q.path.frames[f + 2], x - f
		for i, w in q.which do q.frames[i] = q.base * a[w]:Lerp(b[w], k) * q.offs[i] end
		if #q.parts > 0 then workspace:BulkMoveTo(q.parts, q.frames, Enum.BulkMoveMode.FireCFrameChanged) end
	end
end

return Scenery
