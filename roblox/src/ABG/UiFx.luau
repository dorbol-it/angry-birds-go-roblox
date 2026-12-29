-- The original's flat menu effects (Data/Fx1.., fe_fx/...: a cake that is used up, coins that arrive, congratulations, the bomb of Time Boom) as pictures on the screen.
-- Letters of an emitter: see Effects. Ours (DERIVED): one stud of an effect is 0.08 of the screen's height (then the cupcake of EnergyPit_Depletion is as large as the one on the
-- board), added light becomes clearness, flying coins and gems are the pictures of the top bar.
local Effects = require(script.Parent.Effects)
local TEX = require(script.Parent.Data.FxTextures)
local Ui = require(script.Parent.Ui)
local UNIT, MOST = 0.08, 150
local SIZE = {vfx_explosionshockwave_flip = {512, 512}, vfx_smokeshockwave_flip = {512, 512}, vfx_cupcake_flip = {128, 64}} -- pictures with several phases; all others 128 x 128
local MODEL = {fx_coin = "topbar_currency_coin", fx_gem = "topbar_currency_gem"}
local rng = Random.new()

local UiFx = {}
UiFx.__index = UiFx

function UiFx.new(parent: Instance, z: number)
	local f = Instance.new("Frame")
	f.Name, f.BackgroundTransparency, f.Size, f.ZIndex = "Effects", 1, UDim2.fromScale(1, 1), z
	f.Parent = parent
	return setmetatable({frame = f, list = {}, bits = {}, free = {}}, UiFx)
end

-- x, y: in pixels. Returns the effect, for Stop
function UiFx:Play(id: string, x: number, y: number)
	local def = Effects.Data[id]
	if not def then return nil end
	local fx = {def = def, x = x, y = y, age = 0, run = {}}
	for i, e in def.List do fx.run[i] = {wait = e.d or 0, due = 0} end
	table.insert(self.list, fx)
	return fx
end
function UiFx:Stop(fx) local i = fx and table.find(self.list, fx) if i then table.remove(self.list, i) end end

local function value(list, t: number, i: number): number
	if type(list) == "number" then return list end
	for q = 2, #list do
		if t <= list[q][1] then
			local a, b = list[q - 1], list[q]
			return a[i] + (b[i] - a[i]) * (if b[1] > a[1] then (t - a[1]) / (b[1] - a[1]) else 1)
		end
	end
	return list[#list][i]
end

function UiFx:bit(fx, e)
	if #self.bits >= MOST or (e.m and not MODEL[e.m]) or math.abs(e.p[1]) > 10 then return end
	local img = table.remove(self.free)
	if not img then
		img = Instance.new("ImageLabel")
		img.BackgroundTransparency, img.BorderSizePixel, img.AnchorPoint = 1, 0, Vector2.new(0.5, 0.5)
		img.Parent = self.frame
	end
	if e.m then Ui.SetSprite(img, MODEL[e.m])
	else img.Image, img.ImageRectOffset, img.ImageRectSize = "rbxassetid://" .. (e.add and e.add > 0.5 and TEX[e.t .. "_g"] or TEX[e.t] or 0), Vector2.zero, Vector2.zero end
	local function any(n: number): number return (rng:NextNumber() * 2 - 1) * n end
	local x, y, vx, vy = e.p[1], e.p[2], 0, 0
	if e.box then x += any(e.box[1] / 2) y += any(e.box[2] / 2) end
	if e.pd then x += any(e.pd[1]) y += any(e.pd[2]) end
	if e.v then vx, vy = e.v[1], e.v[2] end
	if e.vd then vx += any(e.vd[1]) vy += any(e.vd[2]) end
	if e.s then
		local dir = if e.dir then math.atan2(e.dir[2], e.dir[1]) else math.pi / 2
		local a, speed = dir + math.rad(any(math.min(e.sp or 0, 180))), rng:NextNumber(math.min(e.s[1], e.s[2]), math.max(e.s[1], e.s[2]))
		vx += math.cos(a) * speed
		vy += math.sin(a) * speed
	end
	local life = if e.m then e.life[1] / (1 + any(e.life[2])) else rng:NextNumber(math.min(e.life[1], e.life[2]), math.max(e.life[1], e.life[2]))
	table.insert(self.bits, {e = e, fx = fx, img = img, x = x, y = y, vx = vx, vy = vy, age = 0, life = life, more = any(e.zd or 0), turn = if e.ro then rng:NextNumber(e.ro[1], e.ro[2]) else 0, spin = if e.ms then any(360) else 0})
end

function UiFx:Update(dt: number, H: number)
	for i = #self.list, 1, -1 do
		local fx = self.list[i]
		fx.age += dt
		local busy = false
		for q, e in fx.def.List do
			local r = fx.run[q]
			if r.done then continue end
			busy = true
			r.wait -= dt
			if r.wait > 0 then continue end
			if e.n then
				for _ = 1, e.n do self:bit(fx, e) end
				if e.every then r.wait = rng:NextNumber(e.every[1], math.max(e.every[1], e.every[2])) else r.done = true end
			else
				r.due += dt * (e.r or 0)
				while r.due >= 1 do r.due -= 1 self:bit(fx, e) end
			end
		end
		if not busy or (fx.def.Life and fx.age > fx.def.Life) then table.remove(self.list, i) end
	end
	local unit, kept = UNIT * H, {}
	for _, b in self.bits do
		local e = b.e
		b.age += dt
		local t = b.age / b.life
		if t >= 1 then b.img.Visible = false table.insert(self.free, b.img) continue end
		if e.a then b.vx += e.a[1] * dt b.vy += e.a[2] * dt end
		if e.k then local keep = math.max(1 - e.k * dt, 0) b.vx *= keep b.vy *= keep end
		b.x += b.vx * dt
		b.y += b.vy * dt
		b.turn += b.spin * dt
		local img, size = b.img, math.max(value(e.z, t, 2) + b.more, 0) * unit
		local red, green, blue = value(e.c, t, 3), value(e.c, t, 4), value(e.c, t, 5)
		local clear = value(e.c, t, 2)
		if e.add and e.add > 0.5 then -- light: its brightness is how solid it is
			local most = math.max(red, green, blue, 1)
			clear = 1 - (1 - clear) * most / 255
			red, green, blue = red * 255 / most, green * 255 / most, blue * 255 / most
		end
		img.ImageColor3, img.ImageTransparency = Color3.fromRGB(red, green, blue), clear
		local w, h = size, size
		if e.q then local q = value(e.q, t, 2) w, h = size * 2 ^ -q, size * 2 ^ q end
		if e.m then w = size * (0.35 + 0.65 * math.abs(math.cos(math.rad(b.turn)))) end
		img.Position, img.Size, img.Visible = UDim2.fromOffset(b.fx.x + b.x * unit, b.fx.y - b.y * unit), UDim2.fromOffset(w, h), true
		img.Rotation = if e.o == 1 then math.deg(math.atan2(b.vx, b.vy)) elseif e.m then b.turn * 0.3 else b.turn
		if e.f and not e.m then
			local s, n = SIZE[e.t] or {128, 128}, e.f[1] * e.f[2]
			local at = if e.f[3] == 0 then math.min(math.floor(t * n), n - 1) else math.floor(b.age * e.f[3]) % n
			local fw, fh = s[1] / e.f[1], s[2] / e.f[2]
			img.ImageRectSize, img.ImageRectOffset = Vector2.new(fw, fh), Vector2.new(at % e.f[1] * fw, at // e.f[1] * fh)
		end
		table.insert(kept, b)
	end
	self.bits = kept
end
function UiFx:Clear()
	for _, b in self.bits do b.img.Visible = false table.insert(self.free, b.img) end
	self.list, self.bits = {}, {}
end

return UiFx