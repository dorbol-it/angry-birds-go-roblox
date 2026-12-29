--!native
-- The original race and slingshot cameras (CCamera::SetRearCam, SetSlingshotCam, DoSmoothing, DoCollisionCheck), in game units.
-- Ported from the Rust port; the constants and tweakables are the 1.8.7 ones.
local T = require(script.Parent.Data.Tweakables).Camera
local clamp, max = math.clamp, math.max
local FOV = 0.84823006

local ChaseCam = {}
ChaseCam.__index = ChaseCam

function ChaseCam.new(track)
	return setmetatable({track = track, mode = "Sling", time = 0, snap = true, frame = nil}, ChaseCam)
end

function ChaseCam:SetMode(mode: string)
	if mode == self.mode then return end
	self.handover = if self.mode == "Sling" and mode == "Race" then self.stored else nil
	self.mode, self.time, self.snap = mode, 0, false
end

function ChaseCam:Cut() self.snap, self.handover = true, nil end

local function race(car)
	local v = car.vel
	local height = clamp(T.Height_Speed_Scale * (car.speed - T.Height_Min_Speed), T.Height_Min_Dist, T.Height_Max_Dist) + T.Height_Lag_Scale * v:Dot(car.up)
	local behind = clamp(T.Behind_Speed_Scale * (car.speed - T.Behind_Min_Speed), T.Behind_Speed_Min_Dist, T.Behind_Speed_Max_Dist)
	behind += car.behind or 0
	local pos = Vector3.new(0, (1 - height) * T.Height + 0.8, (-4 + 2 * car.com.Z - behind) * T.Behind)
	local look = Vector3.new(0, 1.8, 2.5)
	local fov = FOV * T.FOV
	if T.Dynamic_FOV then fov *= clamp(T.Zoom_Min_Zoom + T.Zoom_Speed_Scale * (car.speed - T.Zoom_Min_Speed), T.Zoom_Min_Zoom, T.Zoom_Max_Zoom) end
	local right, up, fwd = car.right, car.up, car.fwd
	if car.spinning and v:Dot(v) > 1 then -- do not whirl around with a kart that spins out after a false start
		fwd = v.Unit
	elseif v:Dot(v) > 1 then
		local vd = v.Unit
		local side = Vector3.new(right:Dot(vd) * T.Lateral_Move_With_Slide, 0, 0)
		pos += side
		look += side
		local f = fwd + (vd - fwd) * T.Blend_To_Move_Dir
		fwd = if f:Dot(f) > 0.01 then f.Unit else vd
	end
	-- x follows y cross z in this frame, so the slide offset keeps its side
	if up:Dot(fwd) < 0.99 then right = up:Cross(fwd) end
	local function w(p) return right * p.X + up * p.Y + fwd * p.Z end
	return w(pos), w(look), up, fov
end

local function sling(self, car)
	-- looks along the slingshot, not along the kart (CCamera::SetSlingshotCam; its extra angles stay 0 in 1.8.7)
	-- From the slingshot, not from the kart (CCar::GetCamTargetPosition): the kart comes towards the camera when it is pulled back
	local s = self.frame
	local base = s.pos - car.pos
	return base + s.up - s.fwd * (10 + 7.4 * car.pull), base + s.fwd * 10, s.up, FOV * T.FOV
end

-- After the finish (CCamera::UpdateOutroCam): cuts to the front of the kart, 8 away, 25 degrees from above, and swings 45 degrees to each side in 12 s
local function finish(self, car)
	local f = -car.fwd
	local yaw = math.atan2(f.X, f.Z) + math.sin(self.time * math.pi / 6) * math.pi / 4
	local pitch = math.atan2(f.Y, math.sqrt(f.X * f.X + f.Z * f.Z)) - 0.4363323
	local ahead = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch))
	return ahead * -8, Vector3.new(0, 2, 0), Vector3.yAxis, FOV * T.FOV
end

-- car: a CarSim. Afterwards Eye, Look, Up (game space) and Fov (radians, vertical) are current.
function ChaseCam:Update(dt: number, car)
	self.time += dt
	local pos, look, up, fov
	if self.mode == "Sling" then
		pos, look, up, fov = sling(self, car)
		self.stored = {pos = pos + car.pos, look = look + car.pos, fov = fov}
	elseif self.mode == "Finish" then
		pos, look, up, fov = finish(self, car)
	else
		pos, look, up, fov = race(car)
		local blended = false
		if self.handover then
			local x = max((self.time - 0.25) * 1.1111112, 0)
			if x < 1 then
				local k, h = x * x * (3 - 2 * x), self.handover
				pos = pos * k + (h.pos - car.pos + Vector3.new(0, x * 5, 0)) * (1 - k)
				look = look * k + (h.look - car.pos) * (1 - k)
				fov = fov * k + h.fov * (1 - k)
				blended = true
			else
				self.handover = nil
			end
		end
		if not blended and not self.snap and self.prev then
			local p = self.prev
			local function mix(new, old, rate) local k = rate / 60 / max(dt, 1e-5) return (new + old * k) / (1 + k) end
			pos, look = mix(pos, p.pos, T.Smooth_Cam_Pos), mix(look, p.look, T.Smooth_Look_Pos)
			up = mix(up, p.up, T.Smooth_Cam_Up).Unit
			fov = p.fov + (fov - p.fov) * math.min(3 * dt, 1)
		end
	end
	self.snap = false
	self.prev = {pos = pos, look = look, up = up, fov = fov}
	if pos.Magnitude < 8 and self.mode ~= "Sling" then pos = pos.Unit * 8 end
	if math.abs(up:Dot((look - pos).Unit)) > 0.92 then up = (up + car.up * 0.015).Unit end
	local eye, at = pos + car.pos, look + car.pos
	if self.mode == "Finish" then -- ours: not through walls or the road
		local hit = self.track:CameraRay(at, eye - at)
		if hit then eye = hit + (at - hit).Unit * 0.5 end
		local contact, n = self.track:CameraSphere(eye, 0.75)
		if contact then eye = contact + n * 0.75 end
	elseif self.mode == "Sling" then -- ours: where the ground rises behind the slingshot (Jenga's jetty), up until the kart is in sight
		local from, lift = car.pos + up * 1.5, 0
		self.Aim = eye -- the pull is measured from here: from the raised place camera and kart would push each other to and fro
		local function hidden(h) return self.track:CameraRay(from, eye + up * (h - 1) - from) end
		while lift < 12 and hidden(lift) do lift += 0.25 end
		if lift >= 12 then lift = 0
		elseif lift > 0 then -- the exact height: steps would show as a tremble
			local low = lift - 0.25
			for _ = 1, 5 do
				local mid = (low + lift) / 2
				if hidden(mid) then low = mid else lift = mid end
			end
		end
		self.lift = (self.lift or 0) + (lift - (self.lift or 0)) * math.min((if lift > (self.lift or 0) then 14 else 3) * dt, 1) -- glides, quickly up and slowly down
		if self.lift > 0.01 then
			eye += up * self.lift
			self.stored.pos = eye
		end
	elseif self.mode == "Race" then
		local probe, raise = eye, 0
		local hit = self.track:CameraRay(at, eye - at)
		if hit then
			local to = hit - eye
			local d = to.Magnitude
			if d > 0.0001 and d < (eye - car.pos).Magnitude then probe, raise = hit + to / d * 0.1, d * 0.25 end
		end
		local contact, n = self.track:CameraSphere(probe, 0.75)
		if contact then eye = contact + n * 0.75 end
		eye += Vector3.new(0, raise, 0)
	end
	self.Eye, self.Look, self.Up, self.Fov = eye, at, up, fov
end

return ChaseCam
