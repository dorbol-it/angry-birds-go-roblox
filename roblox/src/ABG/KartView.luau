--!native
-- Places the original models in the world: kart, wheels, driver, slingshot and its rubber band.
-- The only place where game units and axes (left-handed, z forward) become studs and Roblox axes.
local BirdView = require(script.Parent.BirdView)
local TURN = CFrame.Angles(0, math.pi, 0) -- Roblox's importer stores every mesh turned half round

local KartView = {}
KartView.__index = KartView

function KartView.Scale(data)
	local k, o = data.StudsPerUnit, Vector3.new(data.Origin[1], data.Origin[2], data.Origin[3])
	local S = {k = k}
	function S.Point(p: Vector3) return Vector3.new((p.X - o.X) * k, (p.Y - o.Y) * k, -(p.Z - o.Z) * k) end
	function S.Back(p: Vector3) return Vector3.new(p.X / k + o.X, p.Y / k + o.Y, o.Z - p.Z / k) end -- from the world to game units
	function S.Dir(d: Vector3) return Vector3.new(d.X, d.Y, -d.Z) end
	-- a frame given by its game axes
	function S.Frame(p: Vector3, right: Vector3, up: Vector3, fwd: Vector3)
		return CFrame.fromMatrix(S.Point(p), S.Dir(right), S.Dir(up), -S.Dir(fwd))
	end
	return S
end

local function local3(S, c) return CFrame.new(c[1] * S.k, c[2] * S.k, -c[3] * S.k) end

function KartView.Offset(S, c) return local3(S, c) * TURN end

local function prepare(model: Instance)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		end
	end
end

-- driver: the bird's mesh with its bones; self.bird moves it
function KartView.new(S, template: Model, info, spec, parent: Instance, driver: MeshPart?)
	local self = setmetatable({S = S, parts = {}, offsets = {}, names = {}, wheels = {}, info = info}, KartView)
	local model = Instance.new("Model")
	model.Name = "Kart"
	self.model = model
	local wheelRadius = {spec.Wheels[1].fWheelRadius, spec.Wheels[2].fWheelRadius, spec.Wheels[3].fWheelRadius, spec.Wheels[4].fWheelRadius}
	for _, src in template:GetDescendants() do
		if src:IsA("BasePart") then
			local c = info.Centres[src.Name]
			if string.find(src.Name, "^Wheel") then
				local front = string.find(src.Name, "Front") ~= nil
				for _, w in if front then {1, 2} else {3, 4} do
					local p = src:Clone()
					p.Name = src.Name .. "_" .. w
					p.Size = src.Size * (2 * wheelRadius[w]) -- wheel models are one unit across
					p.Parent = model
					-- a wheel and its outline have their middles in different places: seen from the turned mesh, in studs
					local m = if c then Vector3.new(-c[1], c[2], c[3]) * (S.k * 2 * wheelRadius[w]) else Vector3.zero
					table.insert(self.wheels, {part = p, index = w, middle = CFrame.new(m)})
				end
			elseif c then
				local p = src:Clone()
				p.Parent = model
				table.insert(self.parts, p)
				table.insert(self.offsets, local3(S, c) * TURN)
				self.names[#self.parts] = string.match(src.Name, "^Part_(.+)_%w+$")
			end
		end
	end
	if driver then
		local p, seat = driver:Clone(), info.Seat
		p.Parent = model
		local function v(t) return Vector3.new(t[1], t[2], -t[3]) end
		local frame = CFrame.fromMatrix(v(seat[1]) * S.k, v(seat[2]).Unit, v(seat[3]).Unit, -v(seat[4]).Unit)
		table.insert(self.parts, p)
		table.insert(self.offsets, frame * BirdView.Offset(driver.Name))
		self.names[#self.parts] = "pilot"
		self.bird = BirdView.new(p, driver.Name)
	end
	prepare(model)
	model.Parent = parent
	return self
end

-- where a body part is: it shakes on its springs, and swings on one point when it is loose
function KartView:shift(p, rot): CFrame?
	if not p or p.off then return nil end
	if not p.loose and p.x.Magnitude < 0.003 then return nil end
	local S, x = self.S, rot:VectorToObjectSpace(p.x)
	local move = CFrame.new(x.X * S.k, x.Y * S.k, -x.Z * S.k)
	local a = p.swing.Magnitude
	if p.loose and a > 1e-3 then
		local h = p.points[p.loose]
		local hinge = CFrame.new(h.X * S.k, h.Y * S.k, -h.Z * S.k)
		return move * hinge * CFrame.fromAxisAngle(Vector3.new(-p.swing.X, -p.swing.Y, p.swing.Z) / a, a) * hinge:Inverse()
	end
	return move
end

-- a part (or the bird: "pilot") is gone: gives copies of its meshes and their places; Attach brings the bird back
function KartView:Detach(name: string)
	local out = {}
	for i, p in self.parts do
		if self.names[i] == name and p.Parent then
			local copy = p:Clone()
			table.insert(out, {part = copy, cframe = p.CFrame})
			p.Parent = nil
		end
	end
	return out
end
function KartView:Attach(name: string)
	for i, p in self.parts do if self.names[i] == name then p.Parent = self.model end end
end

-- damage: the kart's Damage, nil = nothing moves
function KartView:Update(car, view, damage)
	local S = self.S
	local body = S.Frame(view.pos, view.right, view.up, view.fwd)
	local list, frames = {}, {}
	for i, p in self.parts do
		local name = self.names[i]
		local shift = if name and damage then self:shift(damage.byName[name], car.rot) else nil
		list[i], frames[i] = p, if shift then body * shift * self.offsets[i] else body * self.offsets[i]
	end
	for _, w in self.wheels do
		local s = car.wheels[w.index]
		local hub = s.attach
		-- the wheel hangs its suspension length below the attach point, less the radius it stands on
		local y = s.attach.Y - s.len + s.spec.fWheelRadius
		local side = if hub.X > 0 then 1 else -1
		-- CWheel::Render: a wheel always wobbles a little, a worn one more, a damaged one hangs crooked, a broken one is gone. DERIVED: to which side it hangs
		local state = if damage then damage:Wheel(hub.Z > 0, hub.X > 0) else 0
		local yaw, lean = -s.steer, 0
		if state == 2 then yaw, lean = side * (if hub.Z > 0 then -0.5 else 0.5), side * 0.4
		elseif damage then
			yaw += math.sin(s.phase * 0.2) * (if state == 1 then 0.04 else 0.015)
			lean = math.sin(s.phase * 0.15) * (if state == 1 then 0.06 else 0.025)
		end
		if (state == 3) ~= (w.gone == true) then
			w.gone = state == 3
			w.part.Transparency = if w.gone then 1 else 0
		end
		local cf = body * CFrame.new(hub.X * S.k, y * S.k, -hub.Z * S.k) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, lean) * CFrame.Angles(-s.phase, 0, 0)
		if side < 0 then cf *= TURN end -- the same wheel, facing the other side
		table.insert(list, w.part)
		table.insert(frames, cf * w.middle)
	end
	workspace:BulkMoveTo(list, frames, Enum.BulkMoveMode.FireCFrameChanged)
	self.body = body
end

-- The slingshot itself, standing in its frame (from CarSim:EnterSling). Its model points backwards (row 3 of the original matrix is -forward).
local Sling = {}
Sling.__index = Sling
-- only: the name of its mesh, when the template holds other things too
function KartView.NewSling(S, template: Model, info, frame, parent: Instance, only: string?)
	local self = setmetatable({S = S, frame = frame, parts = {}}, Sling)
	local model = Instance.new("Model")
	model.Name = "Slingshot"
	self.model = model
	local base = S.Frame(frame.pos - frame.up * 3.2, -frame.right, frame.up, -frame.fwd)
	for _, src in template:GetDescendants() do
		if src:IsA("BasePart") and info.Centres[src.Name] and (not only or src.Name == only) then
			local p = src:Clone()
			p.CFrame = base * local3(S, info.Centres[src.Name]) * TURN
			p.Parent = model
		end
	end
	for i = 1, 4 do -- the band: fork, kart side, kart back, kart side, fork (CCar::RenderSlingshot)
		local p = Instance.new("Part")
		p.Name, p.Color, p.Material, p.TopSurface, p.BottomSurface = "Band" .. i, Color3.fromRGB(58, 28, 20), Enum.Material.SmoothPlastic, Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		self.parts[i] = p
	end
	prepare(model)
	model.Parent = parent
	return self
end

-- view: the kart while it is held; nil = the band hangs straight between the forks
function Sling:Update(view)
	local S, f = self.S, self.frame
	local function fork(x) return f.pos - f.right * x + f.up * 0.5 - f.fwd * 0.1 end
	local pts
	if view then
		local function k(x, z) return view.pos + view.right * x + view.fwd * z end
		pts = {fork(1.5), k(-0.55, -0.5), k(0, -0.8), k(0.55, -0.5), fork(-1.5)}
	else
		local a, b = fork(1.5), fork(-1.5)
		pts = {a, a:Lerp(b, 0.25), a:Lerp(b, 0.5), a:Lerp(b, 0.75), b}
	end
	for i, p in self.parts do
		local a, b = S.Point(pts[i]), S.Point(pts[i + 1])
		p.Size = Vector3.new(0.12, 0.1 * S.k, (b - a).Magnitude + 0.06)
		p.CFrame = CFrame.lookAt((a + b) / 2, b, S.Dir(f.up))
	end
end

return KartView
