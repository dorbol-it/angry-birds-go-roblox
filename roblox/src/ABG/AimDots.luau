-- The white dots that show where the kart will fly while the slingshot is pulled (1.8.7: CRenderManager::RenderVFX and RenderBallisticCurve).
-- Twenty flat discs that face the camera, radius 0.12, along the flight of the next 1.75 s; they run forward and fade along the way (V18).
-- Ours: discs as BillboardGuis.
local DOTS, RADIUS, TIME = 20, 0.12, 1.75 -- the constructor, CreateBallisticCurveRender, debug float 57
local AHEAD, ABOVE = 0.75, 1.2 -- where it begins, seen from the kart
local SHOWS = 0.5 -- the square of how far the kart must be pulled, measured on the ground

local AimDots = {}
AimDots.__index = AimDots

function AimDots.new(S, parent: Instance)
	local holder = Instance.new("Part")
	holder.Name, holder.Transparency, holder.Size, holder.Anchored = "AimDots", 1, Vector3.one * 0.1, true
	holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = false, false, false, false
	local self = setmetatable({S = S, dots = {}, phase = 0, on = false}, AimDots)
	for i = 1, DOTS do
		local at = Instance.new("Attachment")
		at.Parent = holder
		local b = Instance.new("BillboardGui")
		b.Size, b.LightInfluence, b.Enabled, b.ResetOnSpawn = UDim2.fromScale(RADIUS * 2 * S.k, RADIUS * 2 * S.k), 0, false, false
		b.Adornee = at
		local f = Instance.new("Frame")
		f.Size, f.BorderSizePixel, f.BackgroundColor3 = UDim2.fromScale(1, 1), 0, Color3.new(1, 1, 1)
		f.BackgroundTransparency = (i / DOTS) ^ 2
		local c = Instance.new("UICorner")
		c.CornerRadius, c.Parent = UDim.new(0.5, 0), f
		f.Parent = b
		b.Parent = at
		self.dots[i] = {at = at, gui = b}
	end
	holder.Parent = parent
	return self
end

-- car: in the slingshot; velocity: with which it would fly off now, or nil: nothing is shown
function AimDots:Update(dt: number, car, velocity: Vector3?)
	local o = car.sling and car.sling.offset
	local on = velocity ~= nil and o ~= nil and velocity.Magnitude > 0.001 and o.X * o.X + o.Z * o.Z > SHOWS
	if on ~= self.on then
		self.on = on
		for _, d in self.dots do d.gui.Enabled = on end
	end
	if not on then return end
	self.phase = (self.phase + 2 * dt) % 1
	local v, step = velocity, TIME / DOTS
	local p = car.pos + v.Unit * AHEAD + Vector3.yAxis * ABOVE
	for _, d in self.dots do
		v += car.gravity * step
		local q = p + v * step
		d.at.WorldPosition = self.S.Point(p:Lerp(q, self.phase))
		p = q
	end
end

return AimDots