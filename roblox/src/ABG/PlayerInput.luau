-- The original player controls: steering ramp (CPlayer::ProcessInput) and slingshot pull (CPlayer::UpdateSlingshotLaunch, the launch itself is in CarSim).
-- The pull curve, 8.4 pull length, 0.27 launch threshold and launch speeds were found unchanged in the 1.8.7 libABK.so.
local T = require(script.Parent.Data.Tweakables)
local clamp, min, max = math.clamp, math.min, math.max

local PlayerInput = {}

local Steering = {}
Steering.__index = Steering
function PlayerInput.NewSteering(spec)
	return setmetatable({v = 0, rate = spec.m_fSteerAdjRate, centre = spec.m_fCentreSteerAdjRate}, Steering)
end
-- dir: -1 left, 0, 1 right (buttons); axis: analogue stick. Returns -1..1, positive = right.
function Steering:Update(dt: number, dir: number, axis: number): number
	local v = self.v
	if dir > 0 then v = min(v + (1 - v) * dt * self.rate, 1)
	elseif dir < 0 then v = max(v + (-1 - v) * dt * self.rate, -1)
	elseif v < 0 then v = 0 -- 1.8.7 clamps to 0..1 here: letting go after steering left centres at once, after right it eases back
	else v = v - v * min(dt * self.centre, 1) end
	if axis < 0 then v = min(v, -((-axis) ^ 1.5)) elseif axis > 0 then v = max(v, axis ^ 1.5) end
	self.v = v
	return clamp(math.sign(v) * math.abs(v) ^ T.Controls.Steer_Exponent, -1, 1)
end

local CURVE = {{0.17, 0.13}, {0.23, 0.18}, {0.28, 0.24}, {0.32, 0.30}, {0.37, 0.40}, {0.46, 0.50}, {0.71, 0.70}, {0.96, 1}}
local function curve(v)
	if v < CURVE[1][1] then return CURVE[1][2] end
	for i = 2, #CURVE do
		local a, b = CURVE[i - 1], CURVE[i]
		if v < b[1] then return a[2] + (b[2] - a[2]) * (v - a[1]) / (b[1] - a[1]) end
	end
	return 1
end

PlayerInput.PULL_LENGTH = 8.4
PlayerInput.LAUNCH_MIN = 0.27

-- dy: how far the finger was dragged down, as a share of the screen height; x: finger position across the screen, 0..1.
-- eye, look, up: the camera in game space. Returns the linear pull 0..1, the launch power 0..1 and the pull offset of the kart.
function PlayerInput.Pull(dy: number, x: number, eye: Vector3, look: Vector3, up: Vector3)
	local ratio = clamp(dy / 0.2, 0, 1)
	local theta = (clamp(x, 0, 1) - 0.5) * 0.25 * math.pi
	local l = ratio * PlayerInput.PULL_LENGTH
	local b = -(ratio * (1 + 0.5 * clamp((dy - 0.2) / 0.3, 0, 1) * math.pi))
	local f = (look - eye).Unit
	local r = up:Cross(f)
	return ratio, curve(2 * dy), f:Cross(r) * b + r * (l * math.sin(theta)) - f * (l * math.cos(theta))
end

return PlayerInput
