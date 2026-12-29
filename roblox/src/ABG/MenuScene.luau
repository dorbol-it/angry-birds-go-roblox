-- The 3D scenery behind the menus: one landscape (frontend.xgm) with named cameras for the start screen, the map, the kart, the birds' tree and every track's
-- board, and the cave of the showroom (showroom.xgm). From CFEEnvManager and CFECamera::TransitionTo of 1.8.7.
-- Ours (DERIVED): how long a camera move takes, the angle of view, where the kart stands (under the aim of its camera), its slow turn in the showroom.
local Sound = require(script.Parent.Sound)
local KartView = require(script.Parent.KartView)
local BirdView = require(script.Parent.BirdView)
local Points = require(script.Parent.Data.MenuPoints)
local CarSim = require(script.Parent.CarSim)
local Effects = require(script.Parent.Effects)
local Loader = require(script.Parent.Loader)
local FOV = 40
local S = KartView.Scale({StudsPerUnit = 3, Origin = {0, 0, 0}})
local PLACE = Vector3.new(0, 0.11, 0) -- the platform, over its hole (CDisplayCarLoader::PlatformIntegrate: x and z are 0)
-- ours: how far the camera goes on the way between garage and showroom, as heights over its place at the kart. The original goes on to where there is only black (-5.2 and
-- +11.3); here one place is left while it still shows rock, and the other one begins where the cave fills the picture
local DOWN, TOP, DOWN_TIME, TOP_TIME = -3.9, 1.8, 0.8, 0.6
local DARK = Color3.fromRGB(4, 20, 48) -- like the rock
local SINK, SINK_TIME = 3.7, 0.7 -- how far and how fast the platform goes down and up (CDisplayCarLoader::PlatformIntegrate)
local LIGHT = {Ambient = Color3.fromRGB(170, 170, 170), OutdoorAmbient = Color3.fromRGB(170, 170, 170), ClockTime = 14, GlobalShadows = false}

local Scene = {}
Scene.__index = Scene

function Scene.new(props: Folder, models: Folder)
	return setmetatable({props = props, models = models, info = require(models:WaitForChild("menu_model")), birds = {}, clock = 0}, Scene)
end

-- the sky: a board with a picture of 1024 x 256 in the original; here it is made of four larger ones (tools/menu_sky.js). They stand side by side along the
-- board: how much of the picture lies at its left end, how much on all of it; every picture has 4 pixels of its neighbours around it
local SKY, SEA = {"rbxassetid://0", "rbxassetid://0", "rbxassetid://0", "rbxassetid://0"}, "rbxassetid://0"
local U0, U1, INNER, TALL = -0.371217251, 0.991507888, 1016, 623
local function sky(p: MeshPart, m: Model)
	local per = p.Size.Z / (U1 - U0) -- studs for the whole picture
	for n = math.floor(U0 * 4), math.ceil(U1 * 4) - 1 do
		local q = Instance.new("Part")
		q.Name, q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow = "sky", true, false, false, false, false
		q.Material, q.Color, q.Size = Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), Vector3.new(0.2, p.Size.Y, per / 4)
		q.CFrame = p.CFrame * CFrame.new(0, 0, p.Size.Z / 2 - ((n + 0.5) / 4 - U0) * per)
		for _, face in {Enum.NormalId.Right, Enum.NormalId.Left} do
			local t = Instance.new("Texture")
			t.Texture, t.Face = SKY[n % 4 + 1], face
			t.StudsPerTileU, t.StudsPerTileV = q.Size.Z * (INNER + 8) / INNER, q.Size.Y * (TALL + 8) / TALL
			t.OffsetStudsU, t.OffsetStudsV = q.Size.Z * 4 / INNER, q.Size.Y * 4 / TALL
			t.Parent = q
		end
		q.Parent = m
	end
end
local SKIP = {frontend17 = true} -- the racing seat of Senna, a guest of a promotion who is not in this game: it would hang empty in the tree
local function build(self, part: string): Model
	local m = Instance.new("Model")
	m.Name = part
	for _, src in self.props:WaitForChild("menu"):GetDescendants() do
		local c = src:IsA("MeshPart") and self.info.Centres[src.Name]
		if c and string.match(src.Name, "^%a+") == part and not SKIP[src.Name] then
			local p = src:Clone()
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.CFrame = CFrame.new(0, 0, 0) * KartView.Offset(S, c)
			if src.Name == "frontend18" then sky(p, m) p:Destroy() continue elseif src.Name == "frontend19" then p.TextureID = SEA end
			p.Parent = m
		end
	end
	return m
end

-- ours: how far the perch of each bird lies below its place in the scene (measured on the original models). Placed as they are, all of them hang in the air
local SIT = {mechanic_pig = 0.41, red = 0.39, black = 0.42, pink = 0.33, big_red = 0.65, king_pig = 0.405, blue = 0.55, moustache_pig = 0.45, white = 0.52, orange = 0.313, helmet_pig = 0.38, yellow = 0.3, green = 0.21}
local BACK = {green = 0.42} -- the crate of Hal stands further back than his place
local function place(self, name: string, nest: Vector3, look: Vector3, parent: Instance)
	nest += Vector3.new(BACK[name] or 0, -(SIT[name] or 0.4), 0)
	local p = self.props:WaitForChild("birds"):FindFirstChild(name):Clone()
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	local fwd = Vector3.new(look.X - nest.X, 0, look.Z - nest.Z)
	fwd = if fwd.Magnitude > 0.05 then fwd.Unit else Vector3.new(-1, 0, 0)
	p.CFrame = S.Frame(nest, Vector3.yAxis:Cross(fwd), Vector3.yAxis, fwd) * BirdView.Offset(name)
	p.Parent = parent
	return BirdView.new(p, name)
end
function Scene:Open()
	if self.root then return end
	local root = Instance.new("Folder")
	root.Name = "Menu"
	self.root = root
	self.front, self.cave, self.platform = build(self, "frontend"), build(self, "showroom"), build(self, "platform")
	self.front.Parent, self.platform.Parent = root, root
	root.Parent = workspace
	self.steps = {}
	for _, p in self.platform:GetChildren() do
		p.CFrame += S.Point(Vector3.new(PLACE.X, 0, PLACE.Z))
		self.steps[p] = p.CFrame
	end
	self.sink, self.sunk, self.route, self.rise = 0, 0, nil, nil
	-- ours: darkness round the cave, whose walls are open at the top; the original draws no sky there
	for i = 1, 6 do
		local q = Instance.new("Part")
		local axis = ({Vector3.xAxis, Vector3.yAxis, Vector3.zAxis})[(i - 1) // 2 + 1] * (if i % 2 == 0 then 1 else -1)
		q.Name, q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow = "dark", true, false, false, false, false
		q.Material, q.Color, q.Size = Enum.Material.SmoothPlastic, DARK, Vector3.one * 600 - Vector3.new(math.abs(axis.X), math.abs(axis.Y), math.abs(axis.Z)) * 599
		q.Position = axis * 300
		q.Parent = self.cave
	end
	if self.kartId then
		local id, bird = self.kartId, self.kartBird
		self.kartId = nil
		self:Kart(id, bird)
	end
	self.birds = {}
	if self.birdList then self:Birds(self.birdList) end
	self.pigs = {}
	for part, set in {front = Points.Frontend, cave = Points.Showroom} do
		if not set.Nest_Mechanic_Pig then continue end
		local eye = set.Lookat_Mechanic_Pig or set["Camera_Kart_Position"]
		local b = place(self, "mechanic_pig", set.Nest_Mechanic_Pig, eye, self[part])
		b:Play("defaultloop", true, true)
		b.wait = 5
		b.Ended = function() b:Play("defaultloop", true) end
		table.insert(self.pigs, b)
	end
	self.view = nil
end
-- an effect of the menus (effects/xml/fe_fx) at the kart on its platform
function Scene:Fx(id: string)
	if not self.root then return end
	if not self.fx or self.fxRoot ~= self.root then self.fx, self.fxRoot = Effects.new(self.root, self.props, require(self.models:WaitForChild("fxmesh_model"))), self.root end
	self.fx:Spawn("fe_fx/" .. id, CFrame.new(S.Point(PLACE + Vector3.new(0, 0.3, 0))))
end
function Scene:Close()
	if self.fx then self.fx:Clear() self.fx = nil end
	if self.root then self.root:Destroy() end
	self.root, self.kart, self.birds, self.pigs = nil, nil, {}, {}
end

function Scene:side(cave: boolean) -- the cave or the landscape: only one of them is there
	self.cave.Parent, self.front.Parent = if cave then self.root else nil, if cave then nil else self.root
end

-- point: "Landing", "Episode", "Kart", "Showroom", "Character01", "Character02", "Track01"... time nil: cut
function Scene:Look(point: string, time: number?)
	local cave, before = point == "Showroom", self.point
	self.point = point
	self.route, self.rise = nil, if self.route or self.rise then 0 else nil
	if point == "Episode" or point == "Landing" then self.greeted, self.said = nil, {} end
	local set = if cave then Points.Showroom else Points.Frontend
	local name = if cave then "Kart" else point
	local to = {eye = set["Camera_" .. name .. "_Position"], aim = set["Camera_" .. name .. "_Aim"]}
	if self.root and cave ~= (self.cave.Parent ~= nil) then
		if self.view and (if cave then before == "Kart" else point == "Kart" and time ~= nil) then
			-- between garage and showroom: down through the floor with the platform, then in at the top of the cave; back the same way (CXGSFE_GarageScreen, CXGSFE_ShowroomScreen)
			local function at(points, y: number) return {eye = points.Camera_Kart_Position + Vector3.new(0, y, 0), aim = points.Camera_Kart_Aim + Vector3.new(0, y, 0)} end
			local up, down = at(Points.Frontend, DOWN), at(Points.Showroom, TOP)
			self.from, self.to, self.t, self.time = {eye = self.view.eye, aim = self.view.aim}, if cave then up else down, 0, if cave then DOWN_TIME else TOP_TIME
			self.route = {turn = self.turn, cave = cave, from = if cave then down else up, to = to, time = if cave then TOP_TIME else DOWN_TIME}
			return
		end
		self:side(cave)
		time = nil
	end
	self.from, self.to, self.t, self.time = if self.view and time then {eye = self.view.eye, aim = self.view.aim} else to, to, 0, time or 0
end
function Scene:Busy(): boolean return self.route ~= nil or (self.t ~= nil and self.t < self.time) end

function Scene:Kart(model: string, bird: string?)
	if self.route then self.route.kart = {model, bird} return end -- changed below, where nobody sees it
	if self.kartId == model and self.kartBird == bird then return end
	self.kartId, self.kartBird = model, bird
	if not self.root then return end
	if self.kart then self.kart.model:Destroy() self.kart = nil end
	local template, info = self.props:FindFirstChild(model), self.models:FindFirstChild(model .. "_model")
	if not template or not info then return end -- karts of the other episodes come with phase 6
	local spec = CarSim.Spec(model, {Strength = 0, Acceleration = 0, TopSpeed = 0, Handling = 0})
	local I = require(info)
	self.kart = KartView.new(S, template, I, spec, self.root, bird and self.props:WaitForChild("birds"):FindFirstChild(bird))
	if not Loader.Has(template) then -- not here yet: it comes when it is complete, never grey
		local k = self.kart
		k.model.Parent = nil
		task.spawn(function()
			Loader.Get({template}, 4)
			if self.kart == k and self.root then k.model.Parent = self.root end
		end)
	end
	local f, r = I.FrontHub, I.RearHub
	local hubs, wheels = {Vector3.new(f[1], f[2], f[3]), Vector3.new(-f[1], f[2], f[3]), Vector3.new(-r[1], r[2], r[3]), Vector3.new(r[1], r[2], r[3])}, {}
	-- it stands on its springs as in a race (CalcRestingHeight): pressed together by its weight
	local stiff, com = 0, Vector3.new(spec.m_vCOMOffset_x or 0, spec.m_vCOMOffset_y or 0, spec.m_vCOMOffset_z or 0)
	for _, w in spec.Wheels do stiff += w.fSuspensionStiffness end
	local sag = spec.m_fMass * 9.8 / stiff
	self.height = 0
	for i, w in spec.Wheels do
		wheels[i] = {attach = hubs[i] + com, len = w.fSuspensionTravel - sag, spec = w, steer = 0, phase = 0}
		self.height += (wheels[i].len - wheels[i].attach.Y) / 4
	end
	for _, w in wheels do w.len = self.height + w.attach.Y end -- all four on the platform
	local pilot = self.kart.bird
	if pilot then -- CDisplayCarLoader: calm, and every 5 to 8 seconds one of his two garage numbers in turn
		pilot.Sound = function(call) -- ours: once for every visit of the garage, the original repeats it every few seconds
			if self.point ~= "Kart" or self.greeted then return end
			self.greeted = true
			Sound.Play(call)
		end
		pilot:Play("calmloop", true, true)
		pilot.wait, pilot.turn = 5, false
		pilot.Ended = function() pilot:Play("calmloop", true) end
	end
	self.stand = {wheels = wheels, rot = CFrame.identity}
	self.drop = 0.35
end

-- birds in their nests: list of {name, cupcakes left}. Asleep without cupcakes, tired with one or two, otherwise eager
-- (CFEEnvManager::UpdateCharacterAnimationStateTrigger). The mechanic pig stands beside the kart; in the cave, too.
function Scene:Birds(list: {any})
	self.birdList = list
	if not self.root then return end
	for _, b in self.birds do b.part:Destroy() end
	self.birds = {}
	for _, q in list do
		local name, left, nest, eye = q[1], q[2], nil, nil
		for k, v in Points.Frontend do
			if string.lower(k) == "nest_" .. name then nest = v elseif string.lower(k) == "lookat_" .. name then eye = v end
		end
		if nest and eye then
			local b = place(self, name, nest, eye, self.front)
			b.Sound = function(call) -- ours: only while the tree is looked at, and once each; the original repeats them all the time
				self.said = self.said or {}
				if not string.find(self.point or "", "^Character") or self.said[name] then return end
				self.said[name] = true
				Sound.Play(call, {ai = true, at = b.part.Position})
			end
			b:Play(if left <= 0 then "sleeping" elseif left <= 2 then "tired" else "readytorace", true, true)
			b.time = math.random() * b.clip.time
			self.birds[name] = b
		end
	end
end
-- the mechanic pig: talks while he has something to say, otherwise looks around (states 23 and 24 of CFECharacterAnimationHandler)
function Scene:Pig(anim: string, time: number?)
	self.pigStop = time
	for _, b in self.pigs or {} do b:Play(anim, time ~= nil) end
end
function Scene:Nest(bird: string): Vector3?
	for k, v in Points.Frontend do if string.lower(k) == "nest_" .. bird then return S.Point(v) end end
	return nil
end

local function ease(t: number): number return t * t * (3 - 2 * t) end
-- zoom: 1 as in the original, less = smaller; x, y: moved to the right and down, in heights of the screen
function Scene:Frame(zoom: number, x: number, y: number) self.frameTo = {zoom, x, y} end
function Scene:Update(dt: number, camera: Camera)
	if not self.root or not self.to then return end
	self.clock += dt
	self.t = math.min(self.t + dt, math.max(self.time, 1e-6))
	if self.route then self.sink = 0.5 - 0.5 * math.cos(math.min(self.t / SINK_TIME, 1) * math.pi)
	elseif self.rise then
		self.rise += dt
		self.sink = math.min(self.sink, 0.5 + 0.5 * math.cos(math.min(self.rise / SINK_TIME, 1) * math.pi))
		if self.rise >= SINK_TIME then self.rise, self.sink = nil, 0 end
	end
	if self.sink ~= self.sunk then
		self.sunk = self.sink
		for p, at in self.steps do p.CFrame = at - Vector3.new(0, self.sink * SINK * S.k, 0) end
	end
	if self.route and self.t >= self.time then
		local r = self.route
		self.route, self.rise = nil, 0
		self:side(r.cave)
		self.from, self.to, self.t, self.time = r.from, r.to, 0, r.time
		if r.kart then self:Kart(r.kart[1], r.kart[2]) self.drop = 0 end
	end
	local k = if self.time <= 0 then 1 else ease(self.t / self.time)
	local v = {eye = self.from.eye:Lerp(self.to.eye, k), aim = self.from.aim:Lerp(self.to.aim, k)}
	self.view = v
	-- ours: Frame() makes the picture smaller and moves it, for narrow screens and to keep things clear of the panels
	local f, g = self.frame or {1, 0, 0}, self.frameTo or {1, 0, 0}
	local q = if self.frame then math.min(dt * 9, 1) else 1
	f = {f[1] + (g[1] - f[1]) * q, f[2] + (g[2] - f[2]) * q, f[3] + (g[3] - f[3]) * q}
	self.frame = f
	local wide = math.tan(math.rad(FOV / 2)) / f[1]
	camera.CameraType, camera.FieldOfView = Enum.CameraType.Scriptable, math.deg(math.atan(wide)) * 2
	local eye, aim = S.Point(v.eye), S.Point(v.aim)
	local unit = (aim - eye).Magnitude * wide * 2 -- the height of the picture at the place it looks at
	camera.CFrame = CFrame.lookAt(eye, aim) * CFrame.new(-f[2] * unit, f[3] * unit, 0)
	if self.fx then self.fx:Update(dt) end
	for _, b in self.birds do b:Update(dt, true) end
	if self.pigStop then
		self.pigStop -= dt
		if self.pigStop <= 0 then self:Pig("defaultloop", math.huge) end
	end
	for _, b in self.pigs do
		if b.anim == "defaultloop" then
			b.wait -= dt
			if b.wait < 0 then b.wait = 4 + math.random() * 4 b:Play(if math.random() < 0.5 then "bored" else "attention", false) end
		end
		b:Update(dt, true)
	end
	local pilot = self.kart and self.kart.bird
	if pilot then
		if pilot.anim == "calmloop" then
			pilot.wait -= dt
			if pilot.wait < 0 then
				pilot.wait, pilot.turn = 5 + math.random() * 3, not pilot.turn
				pilot:Play(if pilot.turn then "garage1" else "garage2", false)
			end
		end
		pilot:Update(dt, true)
	end
	if self.kart then
		self.drop = math.max((self.drop or 0) - dt * 1.6, 0)
		local turn = self.turn
		if self.route then turn = self.route.turn end
		local a = if turn then self.clock * 0.5 else 0
		-- the kart looks at the camera, a little to the side
		local fwd = Vector3.new(-math.cos(a + 0.55), 0, -math.sin(a + 0.55))
		self.kart:Update(self.stand, {pos = PLACE + Vector3.new(0, (self.height or 0.36) + self.drop - self.sink * SINK, 0), up = Vector3.yAxis, fwd = fwd, right = Vector3.yAxis:Cross(fwd)}, nil)
	end
end

return Scene
