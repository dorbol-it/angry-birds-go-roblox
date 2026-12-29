--!native
-- Plays the original effects (Data/Fx1.., made by tools/gen_fx.js from xml/effects) with Roblox's particles, and their flying models with parts.
-- Letters of an emitter: n burst of so many, r so many a second, d delay, every: seconds between bursts, life, p place, box size of the place it comes from,
-- a acceleration, k share of the speed lost per second, lock: particles move with the owner, c {time, transparency, r, g, b}, add: share of it that is added as light (1 all, 0 it covers), top: in front,
-- z size, zd its spread, dir s sp: direction, speed, angle, q squash, ro rv: angle and spin, f {columns, rows, pictures a second or 0 = once},
-- o 1 along the flight, 2 flat on the ground, t picture. Models: m name, v vd speed and spread, pd spread of the place, mr mrd ms msd: turn, its spread, spin, its spread.
-- Studs and Roblox axes, seen from the effect's own frame (-z is forward).
local TEX = require(script.Parent.Data.FxTextures)
local TURN = CFrame.Angles(0, math.pi, 0)

local DATA = {}
for i = 1, 9 do
	local m = script.Parent.Data:FindFirstChild("Fx" .. i)
	if m then for k, v in require(m) do DATA[k] = v end end
end

local Effects = {}
Effects.__index = Effects
Effects.Data = DATA

local rng = Random.new()
local SHADE = 0.62 -- of a coloured flying model: it is lit here, and the light of the tracks would wash its picture out (by eye)
local BRIGHT = 0.5 -- more for light than for smoke: under the light settings of ABG/Look added light comes out too weak, while smoke would start to glow

function Effects.new(parent: Instance, props: Instance, models)
	return setmetatable({parent = parent, props = props:FindFirstChild("fx"), blocks = props:FindFirstChild("blocks"), models = models, list = {}, bits = {}, templates = {}}, Effects)
end

local function seq(list, spread: number?)
	if type(list) == "number" then return NumberSequence.new(list) end
	local keys = {}
	for _, q in list do table.insert(keys, NumberSequenceKeypoint.new(q[1], q[2], if spread then math.min(spread, math.abs(q[2])) else 0)) end
	return NumberSequence.new(keys)
end
local function range(q) return NumberRange.new(math.min(q[1], q[2]), math.max(q[1], q[2])) end

-- one part with one emitter for every kind of particle
local function build(e)
	local part = Instance.new("Part")
	part.Name, part.Transparency = "Fx", 1
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Size = if e.box then Vector3.new(math.max(e.box[1], 0.05), math.max(e.box[2], 0.05), math.max(e.box[3], 0.05)) else Vector3.new(0.05, 0.05, 0.05)
	local p = Instance.new("ParticleEmitter")
	p.Enabled = false
	p.Texture = "rbxassetid://" .. (TEX[e.t] or 0)
	p.Lifetime = range(e.life)
	p.Rate = e.r or 0
	p.Size = seq(e.z, e.zd)
	if e.q then p.Squash = seq(e.q) end
	local tr, col = {}, {}
	for _, q in e.c do
		table.insert(tr, NumberSequenceKeypoint.new(q[1], q[2]))
		table.insert(col, ColorSequenceKeypoint.new(q[1], Color3.fromRGB(q[3], q[4], q[5])))
	end
	p.Transparency, p.Color = NumberSequence.new(tr), ColorSequence.new(col)
	p.LightEmission, p.LightInfluence, p.Brightness = e.add or 0, 0, 1 + BRIGHT * (e.add or 0)
	if e.top then p.ZOffset = 3 end
	p.Speed = if e.s then range(e.s) else NumberRange.new(if e.o then 0.02 else 0)
	local spread = e.sp or 0
	p.SpreadAngle = Vector2.new(spread, spread)
	p.EmissionDirection = Enum.NormalId.Top
	if e.a then p.Acceleration = Vector3.new(e.a[1], e.a[2], e.a[3]) end
	p.Drag = (e.k or 0) * 1.4427 -- Roblox counts how often the speed halves in a second
	p.LockedToPart = e.lock or false
	p.VelocityInheritance = 0
	p.Rotation = if e.ro then range(e.ro) else NumberRange.new(0)
	p.RotSpeed = if e.rv then range(e.rv) else NumberRange.new(0)
	if e.o == 1 then p.Orientation = Enum.ParticleOrientation.VelocityParallel
	elseif e.o == 2 then p.Orientation = Enum.ParticleOrientation.VelocityPerpendicular end
	if e.f then
		p.FlipbookLayout = Enum.ParticleFlipbookLayout.Custom
		p.FlipbookSizeX, p.FlipbookSizeY = e.f[1], e.f[2]
		if e.f[3] == 0 then p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		else p.FlipbookMode = Enum.ParticleFlipbookMode.Loop p.FlipbookFramerate = NumberRange.new(e.f[3]) end
	end
	p.Parent = part
	-- the part's top looks where the particles go; a wide box keeps its place and uses its nearest side
	local turn = CFrame.identity
	if e.dir then
		local d = Vector3.new(e.dir[1], e.dir[2], e.dir[3]).Unit
		local best, side = 0.82, nil
		if e.box then
			for name, v in {Top = Vector3.yAxis, Bottom = -Vector3.yAxis, Front = -Vector3.zAxis, Back = Vector3.zAxis, Right = Vector3.xAxis, Left = -Vector3.xAxis} do
				if d:Dot(v) > best then best, side = d:Dot(v), name end
			end
		end
		if side then p.EmissionDirection = Enum.NormalId[side]
		elseif d.Y < -0.999 then turn = CFrame.Angles(math.pi, 0, 0)
		elseif d.Y < 0.999 then turn = CFrame.fromMatrix(Vector3.zero, d:Cross(Vector3.yAxis).Unit, d) end
	end
	return part, CFrame.new(e.p[1], e.p[2], e.p[3]) * turn
end

function Effects:template(id: string)
	local t = self.templates[id]
	if t then return t end
	local def = DATA[id]
	if not def then return nil end
	t = {def = def, parts = {}, long = 0}
	for i, e in def.List do
		if e.m then t.long = math.max(t.long, if e.life[2] >= 1 then e.life[1] * 3 else e.life[1] / (1 - e.life[2]))
		else
			local part, off = build(e)
			t.parts[i] = {part, off}
			t.long = math.max(t.long, e.life[2])
		end
	end
	self.templates[id] = t
	return t
end

local Fx = {}
Fx.__index = Fx

-- frame: where it stands (world, -z forward). Returns a handle: Move(frame), Stop(), or nil when there is no such effect.
-- quiet: emitters are not started yet (Start)
function Effects:Spawn(id: string, frame: CFrame, quiet: boolean?)
	local t = self:template(id)
	if not t then return nil end
	local fx = setmetatable({owner = self, id = id, def = t.def, frame = frame, parts = {}, offs = {}, age = 0, run = {}, long = t.long, on = false, flying = 0}, Fx) -- flying: its models in the air; dead: nothing of it is left
	for i, q in t.parts do
		local p = q[1]:Clone()
		p.CFrame = frame * q[2]
		p.Parent = self.parent
		fx.parts[i], fx.offs[i] = p, q[2]
	end
	table.insert(self.list, fx)
	if not quiet then fx:Start() end
	return fx
end

function Fx:Start()
	if self.on or self.gone then return end
	self.on, self.age = true, 0
	for i, e in self.def.List do self.run[i] = {wait = e.d or 0, due = 0} end
end
function Fx:Move(frame: CFrame)
	self.frame = frame
	for i, p in self.parts do p.CFrame = frame * self.offs[i] end
end
-- no new particles; the parts go when the last ones are gone. now: at once
-- of itself: the effect has simply run out; otherwise it is taken away, and the parts marked rm go with it (RemoveWhenEmitterRemoved)
function Fx:Stop(now: boolean?, ofItself: boolean?)
	if not ofItself and not self.taken then
		self.taken = true
		for i, e in self.def.List do if e.rm and self.parts[i] then self.parts[i].ParticleEmitter:Clear() end end
	end
	if self.gone then return end
	self.on, self.gone, self.left = false, true, if now then 0 else math.min(self.long, 20)
	for _, p in self.parts do p.ParticleEmitter.Enabled = false if now then p.ParticleEmitter:Clear() end end
	self.kill = now
end
function Fx:Pause()
	if not self.on then return end
	self.on = false
	for _, p in self.parts do p.ParticleEmitter.Enabled = false end
end

local function around(v, n: number): Vector3
	return if v then Vector3.new(v[1] * (rng:NextNumber() * 2 - 1), v[2] * (rng:NextNumber() * 2 - 1), v[3] * (rng:NextNumber() * 2 - 1)) * n else Vector3.zero
end
local function vec(v): Vector3 return if v then Vector3.new(v[1], v[2], v[3]) else Vector3.zero end

-- splinters of the breakable blocks have the same models as in the blocks' own file
local SPLINTER = {smck_glass_frag = "fragglass", smck_wood_frag = "fragwood", smck_stone_frag = "fragstone", smck_tnt_frag01 = "fragwood"}
function Effects:bit(fx, e) -- a flying model
	if #self.bits > 160 then return end
	local tinted = false
	for _, q in e.c do if math.min(q[3], q[4], q[5]) < 240 and q[2] < 1 then tinted = true break end end
	local meshes = {}
	if SPLINTER[e.m] then
		local src = self.blocks and self.blocks:FindFirstChild(SPLINTER[e.m] .. "1", true)
		if not src then return end
		local p = src:Clone()
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = self.parent
		meshes[1] = {p, src.Size, {0, 0, 0}}
	end
	for i = 1, 2 do
		local src = self.props and self.props:FindFirstChild(e.m .. i)
		if src then
			local p, tint = nil, nil
			if tinted and not e.add and not e.solid then -- a MeshPart does not take a colour over its picture, a SpecialMesh does
				p = Instance.new("Part")
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Material = true, false, false, false, false, Enum.Material.SmoothPlastic
				tint = Instance.new("SpecialMesh")
				tint.MeshType, tint.MeshId, tint.TextureId = Enum.MeshType.FileMesh, src.MeshId, src.TextureID
				tint.Parent = p
			else
				p = src:Clone()
				if e.add then p.Material = Enum.Material.Neon end
			end
			p.Parent = self.parent
			table.insert(meshes, {p, src.Size, self.models.Centres[e.m .. i], tint, src.MeshSize})
		end
	end
	if not meshes[1] then return end
	local frame = fx.frame
	fx.flying += 1
	table.insert(self.bits, {e = e, fx = fx, meshes = meshes, age = 0, rate = 1 + e.life[2] * (rng:NextNumber() * 2 - 1),
		pos = frame * (vec(e.p) + around(e.pd, 1)), vel = frame:VectorToWorldSpace(vec(e.v) + around(e.vd, 1)), at = frame,
		turn = vec(e.mr) + around(e.mrd, 1), spin = vec(e.ms) + around(e.msd, 1), size = (e.zd or 0) * (rng:NextNumber() * 2 - 1), rot = frame.Rotation})
end

local function value(list, t: number, i: number): number
	for q = 2, #list do
		if t <= list[q][1] then
			local a, b = list[q - 1], list[q]
			return a[i] + (b[i] - a[i]) * (if b[1] > a[1] then (t - a[1]) / (b[1] - a[1]) else 1)
		end
	end
	return list[#list][i]
end

function Effects:Update(dt: number)
	local kept = {}
	for _, fx in self.list do
		if fx.gone then
			fx.left -= dt
			if fx.left <= 0 then
				for _, p in fx.parts do p:Destroy() end
				fx.parts = {}
				if fx.flying <= 0 then fx.dead = true continue end
			end
		elseif fx.on then
			fx.age += dt
			local ending = fx.def.Life and fx.age > fx.def.Life
			local busy = false
			for i, e in fx.def.List do
				local r = fx.run[i]
				if r.done then continue end
				r.wait -= dt
				busy = true
				if r.wait > 0 then continue end
				local part = fx.parts[i]
				if e.n then
					if part then part.ParticleEmitter:Emit(e.n) else for _ = 1, e.n do self:bit(fx, e) end end
					if e.every then r.wait = rng:NextNumber(e.every[1], math.max(e.every[1], e.every[2])) else r.done = true end
				elseif part then
					if not part.ParticleEmitter.Enabled then part.ParticleEmitter.Enabled = true end
				else
					r.due += dt * e.r
					while r.due >= 1 do r.due -= 1 self:bit(fx, e) end
				end
			end
			if ending or not busy then fx:Stop(nil, true) end
		end
		table.insert(kept, fx)
	end
	self.list = kept
	local bits = {}
	for _, b in self.bits do
		local e = b.e
		local d = dt * b.rate
		b.age += d
		local t = b.age / e.life[1]
		if t >= 1 or b.fx.kill or (e.rm and b.fx.taken) then for _, m in b.meshes do m[1]:Destroy() end b.fx.flying -= 1 continue end
		if e.a then b.vel += vec(e.a) * d end
		b.pos += b.vel * d
		if e.k then b.vel *= math.max(1 - e.k * d, 0) end
		if e.lock then -- goes with its owner
			local move = b.fx.frame * b.at:Inverse()
			b.pos, b.vel, b.rot, b.at = move * b.pos, move:VectorToWorldSpace(b.vel), b.fx.frame.Rotation, b.fx.frame
		end
		b.turn += b.spin * d
		local size = math.max(value(e.z, t, 2) + b.size, 0.001)
		local clear = math.clamp(value(e.c, t, 2), if e.solid then 0 else 0.02, 1) -- at 0 Roblox would draw the clear parts of the picture as solid
		local cf = CFrame.new(b.pos) * b.rot * CFrame.fromEulerAnglesYXZ(math.rad(b.turn.X), math.rad(b.turn.Y), math.rad(b.turn.Z))
		for _, m in b.meshes do
			local p, full, c = m[1], m[2], m[3]
			p.Transparency = clear
			if m[4] then
				p.Size, m[4].Scale = Vector3.one, full * size / m[5]
				m[4].VertexColor = Vector3.new(value(e.c, t, 3), value(e.c, t, 4), value(e.c, t, 5)) / 255 * SHADE
			else p.Size = full * size end
			p.CFrame = cf * CFrame.new(c[1] * 3 * size, c[2] * 3 * size, -c[3] * 3 * size) * TURN
		end
		table.insert(bits, b)
	end
	self.bits = bits
end

function Effects:Clear()
	for _, fx in self.list do fx.dead = true for _, p in fx.parts do p:Destroy() end end
	for _, b in self.bits do for _, m in b.meshes do m[1]:Destroy() end end
	self.list, self.bits = {}, {}
end

return Effects
