-- Photos taken in a race and the window that shows them (CPhotoCapture, CXGSFE_PhotoSelectionScreen of 1.8.7): when the kart passes a marked place, a camera
-- 5 units from it, on the side of that place's camera point, looks at the kart. At most three in a race; not for champions, Jenga and the first races.
-- A Roblox game cannot draw a second camera into a picture, so a photo (ours) keeps the karts and things as they were and shows them, with the track, in a small 3D window.
-- Without the share button (we want nothing of social media). Ours: the size of the paper frame on the screen, the place of the little camera sign during the race.
local Sound = require(script.Parent.Sound)
local Screen = require(script.Parent.Screen)
local Ui = require(script.Parent.Ui)
local POINTS = require(script.Parent.Data.PhotoPoints)
local MODES = {RACE = true, VERSUS = true, TIME_ATTACK = true, SEED_RUSH = true, SLALOM = true}
local MOST, AWAY, NEAR, FAR = 3, 5, 45 * 3, 220 * 3
-- On the results (CXGSFE_ResultsScreen::LayoutScreen, ProcessAnim): one photo after the other lies down on the screen, then they fly into the camera button.
-- For one, two and three of them: place (shares of half the screen), turn (radians). For two of them the sides are ours.
local LIE = {{{0, 0, 0.1}}, {{0.35, -0.35, 0.15}, {-0.35, 0.1, -0.1}}, {{-0.35, -0.4, -0.15}, {0.35, -0.35, 0.1}, {0, 0.5, -0.1}}}
local EACH, FLY, LATER, WIDE = 0.4, 0.6, 0.05, 0.4 -- seconds for each, for the flight, one after the other; width of the paper (share of the screen's)
-- the paper frame round a picture of 0.6991 x 0.5241: middle and size of its parts, measured from the middle of the whole
local PAPER = {{"snapshot_top", 0.0088, -0.287, 0.8074, 0.05}, {"snapshot_left", -0.37225, 0, 0.0454, 0.5241}, {"snapshot_right", 0.38105, 0, 0.063, 0.5241}, {"snapshot_bottom", 0.0088, 0.4129, 0.8074, 0.3019}, {"snapshot_logo", 0.27455, -0.192, 0.1185, 0.1028}}

local Photos = {}
Photos.__index = Photos

function Photos.new(gui: Instance, race, S, track: string, model: Model, world: Instance)
	local self = setmetatable({gui = gui, race = race, S = S, model = model, world = world, shots = {}, places = {}, sign = 0}, Photos)
	if MODES[race.mode] then
		for _, p in POINTS[track] or {} do
			local d = race.path:Track(Vector3.new(p[1][1], p[1][2], p[1][3]), true)
			if d > race.startDist + 5 then table.insert(self.places, {dist = d, from = Vector3.new(p[2][1], p[2][2], p[2][3])}) end
		end
		table.sort(self.places, function(a, b) return a.dist < b.dist end)
	end
	self.badge = Screen.new(gui)
	self.badge.frame.ZIndex = 7
	self.badge:Add({id = "cam", s = "camera", x = {-0.09, 0.5}, y = -0.3, w = 0.12, h = 0.084, z = 0.1}, 10)
	self.badge:Add({id = "n", text = "", x = {-0.09, 0.5}, y = -0.225, k = 0.06, font = 1, c = 0xffffff, z = 0.1}, 12)
	self.badge:Visible(false)
	return self
end

local function snap(self, from: Vector3, fov: number)
	local S, car = self.S, self.race.player.car
	local look = car.pos + car.up * 0.4
	local eye = look + (from - look).Unit * AWAY
	local shot = {eye = S.Point(eye), look = S.Point(look), fov = fov, things = {}}
	for _, p in self.world:GetDescendants() do
		if p:IsA("MeshPart") and p.Transparency < 1 and (p.Position - shot.look).Magnitude < NEAR then table.insert(shot.things, p:Clone()) end
	end
	table.insert(self.shots, shot)
	self.sign = 2
	self.badge:Set("n", {text = tostring(#self.shots)})
	Sound.Play("ABY_general_camera_shot")
end

function Photos:Update(dt: number, W: number, H: number, fov: number)
	local race = self.race
	if race.state == "Race" and #self.shots < MOST then
		for _, p in self.places do
			if not p.done and race.player.dist > p.dist then
				p.done = true
				if not race.player.wrecked then snap(self, p.from, fov) end
				break
			end
		end
	end
	self.sign = math.max(self.sign - dt, 0)
	self.badge:Visible(self.sign > 0 and race.state == "Race")
	if self.sign > 0 then self.badge:Update(dt, W, H) end
	if self.window then
		self.window:Update(dt, W, H)
		local k = H * 1
		self.view.Size, self.view.Position = UDim2.fromOffset(0.6991 * k, 0.5241 * k), UDim2.fromOffset(W / 2, H / 2 - 0.0454 * k)
	end
end

-- the picture itself
local function fill(self, view: ViewportFrame, n: number)
	local shot = self.shots[n]
	view:ClearAllChildren()
	local w = Instance.new("WorldModel")
	for _, p in shot.things do p:Clone().Parent = w end
	local dir = (shot.look - shot.eye).Unit
	for _, p in self.model:GetDescendants() do
		if p:IsA("MeshPart") then
			local to, r = p.Position - shot.eye, p.Size.Magnitude / 2
			if to.Magnitude - r < FAR and to:Dot(dir) > -r then p:Clone().Parent = w end
		end
	end
	local cam = Instance.new("Camera")
	cam.CFrame, cam.FieldOfView = CFrame.lookAt(shot.eye, shot.look), shot.fov
	cam.Parent = view
	w.Parent = view
	view.CurrentCamera = cam
end
local function newView(parent: Instance): ViewportFrame
	local v = Instance.new("ViewportFrame")
	v.Name, v.AnchorPoint, v.BorderSizePixel, v.ZIndex = "Photo", Vector2.new(0.5, 0.5), 0, 5
	v.BackgroundColor3 = game:GetService("Lighting").FogColor:Lerp(Color3.fromRGB(150, 205, 255), 0.4)
	v.Ambient, v.LightColor = Color3.new(1, 1, 1), Color3.new()
	v.Parent = parent
	return v
end
local function draw(self, n: number) -- in the window: the same frame shows them all
	fill(self, self.view, n)
	self.at = n
	self.window:Show("^arrow", #self.shots > 1)
end

-- how long the results wait until all of them lie there
function Photos:Hold(): number return #self.shots * EACH end
-- t: seconds since the panel of the results has arrived (less than 0: before; the pictures are made then, one by one). button: middle of the camera button (pixels)
function Photos:Present(parent: Instance, t: number, W: number, H: number, button: Vector2)
	local count = #self.shots
	if count == 0 or self.lain then return end
	if not self.cards then self.cards = {} end
	for n = 1, count do
		if not self.cards[n] and (t > -1.6 + 0.4 * n or t >= 0) then
			local f = Instance.new("Frame")
			f.Name, f.BackgroundTransparency, f.AnchorPoint, f.ZIndex, f.Visible = "Photo" .. n, 1, Vector2.new(0.5, 0.5), 40 + n, false
			f.Parent = parent
			local c = {frame = f, view = newView(f), paper = {}}
			for i, q in PAPER do
				c.paper[i] = Ui.Sprite(f, q[1])
				c.paper[i].ZIndex = if i == 5 then 7 else 6
			end
			fill(self, c.view, n)
			self.cards[n] = c
			if t < 0 then return end -- one in a picture is enough
		end
	end
	if t < 0 then return end
	local gone = count * EACH
	local left = 0
	for n, c in self.cards do
		if c.done then continue end
		left += 1
		if t < (n - 1) * EACH then continue end
		if not c.seen then c.seen = true Sound.Ui("result_photo_appear_" .. n) end
		local lie = LIE[count][n]
		local x, y, k = lie[1] * W / 2, lie[2] * H / 2, 1
		local s = (t - gone - (n - 1) * LATER) / FLY
		if s > 0 then
			if not c.off then c.off = true Sound.Ui("result_photo_disappear") end
			if s >= 1 then
				c.done = true
				c.frame:Destroy()
				continue
			end
			s = 0.5 - 0.5 * math.cos(s * math.pi)
			local bx = if count == 3 then (n - 2) * 0.1 * W elseif count == 2 then (if n == 1 then 0.01 else -0.01) * W else 0
			local a, b = 2 * (1 - s) * s, s * s
			x, y, k = x + a * bx + b * (button.X - W / 2 - x), y - a * 0.1 * H + b * (button.Y - H / 2 - y), 1 - b
		end
		local z = WIDE * W / 0.8074 -- the size the parts are measured in
		c.frame.Visible, c.frame.Rotation = true, math.deg(lie[3])
		c.frame.Position, c.frame.Size = UDim2.fromOffset(W / 2 + x, H / 2 + y), UDim2.fromOffset(2, 2)
		z *= k
		local mid = 0.0806 -- the picture lies above the middle of the whole
		c.view.Position, c.view.Size = UDim2.fromOffset(1, 1 - mid * z), UDim2.fromOffset(0.6991 * z, 0.5241 * z)
		for i, q in PAPER do Ui.Place(c.paper[i], 1 + (q[2] - q[4] / 2) * z, 1 + (q[3] - mid - q[5] / 2) * z, q[4] * z, q[5] * z) end
	end
	if left == 0 then self.lain = true end
end
function Photos:Lain(): boolean return self.lain == true or #self.shots == 0 end
function Photos:Open()
	if self.window or #self.shots == 0 then return end
	local s = Screen.new(self.gui)
	self.window = s
	s.frame.ZIndex, s.frame.BackgroundTransparency, s.frame.BackgroundColor3, s.frame.Active = 30, 0.35, Color3.new(), true
	self.view = newView(s.frame)
	local x, y = 0.6991 / 2, 0.0454
	s:Add({id = "top", s = "snapshot_top", x = 0.0088, y = -y - 0.262 - 0.025, w = 0.8074, h = 0.05, z = 0.1}, 20)
	s:Add({id = "left", s = "snapshot_left", x = -x - 0.0227, y = -y, w = 0.0454, h = 0.5241, z = 0.1}, 20)
	s:Add({id = "right", s = "snapshot_right", x = x + 0.0315, y = -y, w = 0.063, h = 0.5241, z = 0.1}, 20)
	s:Add({id = "bottom", s = "snapshot_bottom", x = 0.0088, y = -y + 0.262 + 0.1509, w = 0.8074, h = 0.3019, z = 0.1}, 20)
	s:Add({id = "logo", s = "snapshot_logo", x = x - 0.075, y = -y - 0.262 + 0.07, w = 0.1185, h = 0.1028, z = 0.1}, 22)
	s:Add({id = "button_cancel", s = "button_cancel", x = 0.4444, y = -0.31, w = 0.1225, h = 0.1051, z = 0.1, shade = true}, 30)
	s:Add({id = "arrow_prev", s = "arrow_small_white", x = -0.52, y = -y, w = 0.09, h = 0.13, z = 0.1, fx = true}, 30)
	s:Add({id = "arrow_next", s = "arrow_small_white", x = 0.54, y = -y, w = 0.09, h = 0.13, z = 0.1}, 30)
	s:Click("button_cancel", nil, function() self:Close() end)
	s:Click("arrow_prev", nil, function() Sound.Ui("result_photo_browse") draw(self, (self.at - 2) % #self.shots + 1) end)
	s:Click("arrow_next", nil, function() Sound.Ui("result_photo_browse") draw(self, self.at % #self.shots + 1) end)
	draw(self, 1)
end
function Photos:Close()
	if self.window then self.window:Destroy() self.window, self.view = nil, nil end
end
function Photos:Destroy()
	self:Close()
	self.badge:Destroy()
	for _, c in self.cards or {} do c.frame:Destroy() end
	for _, s in self.shots do for _, p in s.things do p:Destroy() end end
	self.shots = {}
end

return Photos
