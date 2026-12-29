--!native
-- The picture of a track as in 1.8.7: sky (CSkyBox with its AlternativeFog colour), distance fog, glow, dark edges and speed lines
-- (CPostProcess_Vignette), sun flares (CLensFlare), lamps, kart shadows (CShadowHull) and tyre marks (CSkidmarks).
local Lighting = game:GetService("Lighting")
local Data = script.Parent.Data
local LOOK, LIGHTS, PICS, SHADOWS = require(Data.Look), require(Data.Lights), require(Data.LookTextures), require(Data.Shadows)

-- The scenery and kart shaders of 1.8.7 multiply the painted vertex colours by 1.2; Roblox cannot go above 1 there, so the whole picture is exposed that much more
-- (1.2 on the screen = 1.2 ^ 2.2 in light) and the fog colour, which the original adds afterwards, is lowered by as much.
local BRIGHT = 1.2

local Look = {}
Look.__index = Look

local function pic(name: string): string return "rbxassetid://" .. (PICS[name] or 0) end
local function effect(class: string, name: string)
	local e = Lighting:FindFirstChild(name)
	if not e then e = Instance.new(class) e.Name = name e.Parent = Lighting end
	return e
end

-- the sky alone (menus, too): "002_skybox"
function Look.Sky(name: string)
	local s = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
	for _, side in {"Bk", "Dn", "Ft", "Lf", "Rt", "Up"} do s["Skybox" .. side] = pic(name .. "_" .. side) end
	s.CelestialBodiesShown = false
	Lighting.ExposureCompensation = math.log(BRIGHT ^ 2.2, 2)
	s.Parent = Lighting
end

function Look.new(track: string, S, gui: Instance, world: Instance, props: Instance, race)
	local def = LOOK[track] or LOOK.theme002_run003
	local self = setmetatable({def = def, S = S, race = race, world = world, edge = 0, lines = 0, flares = {}, shadows = {}, skids = {}, clock = 0}, Look)
	Look.Sky(def.Sky)
	-- fog with distance; Roblox's goes up to full cover, the original's stops at a share: same strength at the original's end
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then air.Parent = nil end
	local f = def.Fog
	Lighting.FogStart, Lighting.FogEnd = if f then f[1] * S.k else 1e6, if f then (f[1] + (f[3] - f[1]) / f[2]) * S.k else 1e6 + 1
	if f then Lighting.FogColor = Color3.new(math.clamp(f[5], 0, 1) / BRIGHT, math.clamp(f[6], 0, 1) / BRIGHT, math.clamp(f[7], 0, 1) / BRIGHT) end
	local bloom = effect("BloomEffect", "Bloom")
	bloom.Enabled = def.Bloom ~= nil
	if def.Bloom then bloom.Threshold, bloom.Intensity, bloom.Size = def.Bloom[1], def.Bloom[2] * 0.35, 16 end -- Roblox's glow is far stronger than the original's
	local blur = effect("DepthOfFieldEffect", "DepthOfField")
	blur.Enabled = def.Blur ~= nil
	if def.Blur then blur.FocusDistance, blur.InFocusRadius, blur.FarIntensity, blur.NearIntensity = def.Blur[1] * S.k, def.Blur[2] * S.k * 4, def.Blur[3] * 0.12, 0 end
	-- everything that lies over the picture but under the race screen
	local over = Instance.new("ScreenGui")
	over.Name, over.IgnoreGuiInset, over.DisplayOrder, over.ResetOnSpawn = "Look", true, -10, false
	self.over = over
	local function image(name: string, z: number)
		local i = Instance.new("ImageLabel")
		i.BackgroundTransparency, i.Image, i.ZIndex, i.ImageTransparency = 1, pic(name), z, 1
		i.AnchorPoint, i.Position, i.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
		i.Parent = over
		return i
	end
	self.edgePic, self.linePic = image("edges", 3), image("lines", 4)
	over.Parent = gui
	local lights = LIGHTS[track] or {Lamps = {}, Flares = {}}
	for _, f in lights.Flares do
		local q = {def = f, at = Vector3.new(f.At[1], f.At[2], f.At[3]), near = Vector3.new(f.Near[1], f.Near[2], f.Near[3]), parts = {}, clear = false, wait = math.random() * 0.2}
		for i, p in f do if type(i) == "number" then table.insert(q.parts, {pic = image(p[1], 2), max = p[2], size = p[3], off = p[4], now = 0}) end end
		for _, p in q.parts do p.pic.SizeConstraint = Enum.SizeConstraint.RelativeYY p.pic.Visible = false end
		table.insert(self.flares, q)
	end
	self.lamps = {}
	for _, l in lights.Lamps do
		local at = Instance.new("Part")
		at.Name, at.Transparency, at.Size, at.Anchored, at.CanCollide, at.CanQuery, at.CanTouch = "Lamp", 1, Vector3.one * 0.1, true, false, false, false
		at.Position = S.Point(Vector3.new(l[1][1], l[1][2], l[1][3]))
		local b = Instance.new("BillboardGui")
		b.LightInfluence, b.MaxDistance, b.Size, b.ClipsDescendants = 0, 1500, UDim2.fromScale(l[5] * S.k * 0.5, l[5] * S.k * 0.5), false
		local i = Instance.new("ImageLabel")
		i.BackgroundTransparency, i.Size, i.Image, i.ImageColor3 = 1, UDim2.fromScale(1, 1), pic(l[2]), Color3.fromRGB(l[3][1], l[3][2], l[3][3])
		i.Parent = b
		b.Parent = at
		at.Parent = world
		if l[4] ~= l[5] then table.insert(self.lamps, {gui = b, at = at.Position, near = l[4], far = l[5], dist = math.max(l[6], 1) * S.k}) end
	end
	-- shadows: the flat shape from the kart's own file on the ground below it
	local shapes = props:FindFirstChild("shadows")
	for i, k in race.karts do
		local src = shapes and shapes:FindFirstChild("shadow_" .. k.name)
		if src then
			local p = src:Clone()
			p.Color, p.Material, p.Transparency = Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, 0.5
			p.Parent = world
			local c = SHADOWS[k.name]
			self.shadows[i] = {part = p, mid = Vector3.new(c[1] * S.k, 0, -c[2] * S.k), size = p.Size}
		end
	end
	return self
end

-- a tyre mark: a band between two points under the wheel
local function band(self, wide: number, snow: boolean)
	local p = Instance.new("Part")
	p.Name, p.Transparency, p.Size, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = "Skid", 1, Vector3.one * 0.05, true, false, false, false
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position, b.Position, a.Parent, b.Parent = Vector3.new(-wide / 2, 0, 0), Vector3.new(wide / 2, 0, 0), p, p
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1, t.Texture, t.TextureMode, t.TextureLength = a, b, pic(if snow then "skid_snow" else "skid"), Enum.TextureMode.Wrap, 6
	t.FaceCamera, t.Lifetime, t.MinLength, t.LightInfluence, t.Enabled = false, 6, 0.3, 0, false
	t.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.7, 0.35), NumberSequenceKeypoint.new(1, 1)})
	t.Parent = p
	p.Parent = self.world
	return {part = p, trail = t, snow = snow}
end

local GRIPPY = {[29] = true, [30] = true, [37] = true, [38] = true}
-- views: where every kart is drawn; camera: Camera
function Look:Update(dt: number, camera: Camera, views)
	self.clock += dt
	local race, S = self.race, self.S
	local eye = camera.CFrame
	for i, k in race.karts do
		local car = k.car
		local v = views and views[i] or car
		local s = self.shadows[i]
		local near = (S.Point(car.pos) - eye.Position).Magnitude < 420
		if s then
			local hit, n
			if near then hit, n = car.track:Ray(v.pos + v.up * 0.3, Vector3.new(0, -60, 0)) end
			if hit then
				local f = (v.fwd - n * v.fwd:Dot(n))
				f = if f.Magnitude > 0.05 then f.Unit else v.up
				local high = (v.pos - hit).Magnitude
				local frame = S.Frame(hit + n * 0.05, n:Cross(f), n, f)
				s.part.CFrame = frame * CFrame.new(s.mid) * CFrame.Angles(0, math.pi, 0)
				s.part.Transparency = math.clamp(0.5 + high * 0.02, 0.5, 0.95)
			else s.part.Transparency = 1 end
		end
		for w, wheel in car.wheels do
			local key = i * 10 + w
			local q = self.skids[key]
			local m = wheel.material
			local on = near and wheel.onGround and (wheel.slip or 0) >= 0.5 and car.speed > 4 and not GRIPPY[m]
			if on or q then
				local snow = m == 13 or m == 14 or m == 15 or m == 17
				if on and (not q or (q.snow ~= snow and wheel.onGround)) then
					if q then q.trail.Enabled = false game:GetService("Debris"):AddItem(q.part, 7) end
					q = band(self, 0.22 * S.k, snow)
					self.skids[key] = q
				end
				local a = wheel.attach
				q.part.CFrame = S.Frame(car.pos, car.right, car.up, car.fwd) * CFrame.new(a.X * S.k, (a.Y - wheel.len) * S.k + 0.12, -a.Z * S.k)
				if q.trail.Enabled ~= on then q.trail.Enabled = on end
			end
		end
	end
	-- CPostProcess_Vignette::Update
	local d = self.def
	local speed = if race.state == "Race" then race.player.car.speed else 0
	self.edge = math.clamp(self.edge + (math.clamp(speed / d.Edge[1], 0, 1) - self.edge) * math.min(d.Edge[2] * dt, 1), 0, 1)
	self.lines = math.clamp(self.lines + (if self.edge > d.Lines[1] then dt else -2 * dt) * d.Lines[3], 0, 1)
	self.edgePic.ImageTransparency = 1 - self.edge
	self.linePic.ImageTransparency = 1 - self.lines
	if self.lines > 0 then
		self.linePic.Rotation = (math.random() * 2 - 1) * d.Lines[2]
		local z = 0.95 + math.random() * 0.25
		self.linePic.Size = UDim2.fromScale(z * 1.1, z * 1.1)
	end
	-- CLensFlare::Update and Render: every picture lies between the middle of the screen and the sun
	local view, high = camera.ViewportSize, math.tan(math.rad(camera.FieldOfView / 2))
	local wide = high * view.X / math.max(view.Y, 1)
	for _, f in self.flares do
		local def = f.def
		local sun, trigger = S.Point(f.at), S.Point(f.near)
		local inside = (trigger - eye.Position).Magnitude < def.Radius * S.k
		local dir = (sun - eye.Position).Unit
		local ahead = dir:Dot(eye.LookVector)
		if inside and ahead > 0.25 then
			f.wait -= dt
			if f.wait <= 0 then -- is anything in front of the sun? (the original looks every frame)
				f.wait = 0.2
				local from = S.Back(eye.Position)
				local to = f.at - from
				if to.Magnitude > 400 then to = to.Unit * 400 end
				f.clear = race.player.car.track:CameraRay(from, to) == nil
			end
		end
		local base = if inside and f.clear and ahead > 0.25 then (ahead - 0.25) / 0.75 else 0
		for _, p in f.parts do
			local want = math.min(p.max, base * p.max)
			if p.now < want then p.now = math.min(p.now + def.In * 0.1 * dt, want) elseif p.now > want then p.now = math.max(p.now - def.Out * 0.1 * dt, want) end
			p.pic.Visible = p.now > 0.005
			if p.pic.Visible then
				local at = eye:VectorToObjectSpace((eye.LookVector * 1000 + dir * p.off).Unit)
				local z = math.max(-at.Z, 0.05)
				p.pic.Position = UDim2.fromScale(0.5 + at.X / z / wide / 2, 0.5 - at.Y / z / high / 2)
				p.pic.Size = UDim2.fromScale(p.size / high / 2, p.size / high / 2)
				p.pic.ImageTransparency = 1 - p.now * 0.45 -- the original adds this light; a screen picture covers instead, so it must be weaker
			end
		end
	end
	for _, l in self.lamps do
		local size = l.near + (l.far - l.near) * math.clamp((l.at - eye.Position).Magnitude / l.dist, 0, 1)
		l.gui.Size = UDim2.fromScale(size * S.k * 0.5, size * S.k * 0.5)
	end
end

function Look:Destroy()
	self.over:Destroy()
	Lighting.FogStart, Lighting.FogEnd = 1e6, 1e6 + 1
	for _, n in {"Bloom", "DepthOfField"} do local e = Lighting:FindFirstChild(n) if e then e.Enabled = false end end
end

return Look
