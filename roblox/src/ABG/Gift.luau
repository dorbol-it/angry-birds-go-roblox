-- Opening the gift box of a race (CXGSFE_GiftsSubScreen): the box falls down, waits, and gives its content after a tap. It takes the place of a window in Notes.
-- Places of the bubble, the shine and the arrow, texts, sounds and the celebration are the original's. Ours (DERIVED): how the box moves (the original has a skinned
-- model for it) and where picture and words of the content stand.
local Sound = require(script.Parent.Sound)
local Ui = require(script.Parent.Ui)
local UiFx = require(script.Parent.UiFx)
local Words = require(script.Parent.Data.Text)

local PIC = {coins = "currency_coins", gems = "currency_gems", powerup_kingsling = "ico_kingslinghshot", powerup_repair = "ico_autorepair", powerup_boost = "ico_energyboost", powerup_partnercar = "ico_target",
	refill = "energy_pit_1", challenge_skip = "tick", ability = "gift_bird", upgrade_topspeed = "stat_0", upgrade_acceleration = "stat_0", upgrade_steering = "stat_0", upgrade_strength = "stat_0"}
local NAME = {coins = Words.GIFTBOX_REWARD_COINS, gems = Words.GIFTBOX_REWARD_GEMS, powerup_kingsling = Words.POWERUP_KINGSLING, powerup_repair = Words.POWERUP_AUTOREPAIR, powerup_boost = Words.POWERUP_BOOST,
	powerup_partnercar = Words.POWERUP_TARGETCAR, refill = Words.GIFTBOX_REWARD_REFILL, challenge_skip = Words.GIFTBOX_REWARD_CHALLENGE_SKIP, ability = Words.GIFTBOX_REWARD_ABILITY_USE,
	upgrade_topspeed = Words.GIFTBOX_REWARD_UPGRADE_TOPSPEED, upgrade_acceleration = Words.GIFTBOX_REWARD_UPGRADE_ACCELERATION, upgrade_steering = Words.GIFTBOX_REWARD_UPGRADE_HANDLING, upgrade_strength = Words.GIFTBOX_REWARD_UPGRADE_STRENGTH}
local FREE = {refill = true, challenge_skip = true, ability = true, upgrade_topspeed = true, upgrade_acceleration = true, upgrade_steering = true, upgrade_strength = true} -- "free" instead of a number
local FALL = 0.45

local Gift = {}
Gift.__index = Gift

-- list: {{what, how many}, ...}; box: the model of the box (a MeshPart); done: called when it is over
function Gift.new(parent: Instance, list, box: MeshPart?, done: () -> ())
	local f = Instance.new("TextButton")
	f.Name, f.Text, f.AutoButtonColor, f.BackgroundTransparency, f.Size = "Gift", "", false, 1, UDim2.fromScale(1, 1)
	f.Parent = parent
	local self = setmetatable({frame = f, el = {}, list = list, done = done, t = 0, turn = 0, hop = 0}, Gift)
	self.shine = Ui.Shine(f, 1, 1)
	self.fx = UiFx.new(f, 6)
	local v = Instance.new("ViewportFrame")
	v.BackgroundTransparency, v.ZIndex, v.Ambient, v.LightColor, v.LightDirection = 1, 3, Color3.new(1, 1, 1), Color3.fromRGB(120, 120, 120), Vector3.new(-1, -1.5, -1)
	v.Parent = f
	self.view = v
	if box then
		local b = box:Clone()
		b.Anchored, b.Parent = true, v
		self.paint = {0.08, 0.25, 0.9}
		self.box, self.size = b, b.Size
		local c = Instance.new("Camera")
		c.FieldOfView, c.CFrame, c.Parent = 30, CFrame.lookAt(Vector3.new(0, 9, 34), Vector3.new(0, 0.5, 0)), v
		v.CurrentCamera = c
	end
	self.bubble, self.tap = Ui.Sprite(f, "gift_bubble"), Ui.Text(f, Color3.fromHex("bd2a35"), nil, nil, "regular", true)
	self.bubble.ZIndex, self.tap.frame.ZIndex = 4, 5
	self.white = Instance.new("Frame")
	self.white.BackgroundColor3, self.white.BackgroundTransparency, self.white.BorderSizePixel, self.white.Size, self.white.ZIndex = Color3.new(1, 1, 1), 1, 0, UDim2.fromScale(1, 1), 9
	self.white.Parent = f
	self.items = {}
	for i, g in list do
		local q = {pic = Ui.Sprite(f, PIC[g[1]] or "box_gift"), many = Ui.Text(f, Color3.fromHex("e4f7ff")), name = Ui.Text(f), text = if FREE[g[1]] then Words.FREE_CAPS or Words.FREE else "+" .. g[2], words = NAME[g[1]] or ""}
		q.pic.ZIndex, q.many.frame.ZIndex, q.name.frame.ZIndex = 5, 6, 6
		self.items[i] = q
	end
	self.go, self.goPic = Ui.Sprite(f, "button_1", "ImageButton"), Ui.Sprite(f, "button_ffwd")
	self.go.ZIndex, self.goPic.ZIndex = 7, 8
	self.go.Activated:Connect(function() if self.open and self.open > 0.8 then Sound.Ui("forward") Sound.Ui("currency_transfer") done() end end)
	f.Activated:Connect(function()
		if not self.open and self.t > FALL + 0.3 then
			self.open = 0
			if self.idle then self.idle:Stop() self.idle = nil end
			Sound.Ui("result_gift_end")
		end
	end)
	Sound.Ui("result_gift_start")
	return self
end
function Gift:Move() end
function Gift:Set() end
function Gift:Destroy()
	if self.idle then self.idle:Stop() self.idle = nil end
	self.frame:Destroy()
end

function Gift:Update(dt: number, W: number, H: number)
	self.t += dt
	local t, place = self.t, Ui.Place
	local cx, cy = W / 2, H / 2
	if self.open then self.open += dt end
	local o = self.open
	-- the box: it falls, is pressed flat for a moment, then rocks and hops while it waits; opened it swells and bursts
	local side = 0.95 * H
	place(self.view, cx - side / 2, cy - side / 2, side, side)
	if self.box and self.paint[1] and t > self.paint[1] then -- in a ViewportFrame a picture only shows when it is set once the part has been drawn without it
		table.remove(self.paint, 1)
		local id = self.box.TextureID
		self.box.TextureID = ""
		self.box.TextureID = id
	end
	if self.box then
		local y, flat, tilt = 0, 1, 0
		if t < FALL then y = 26 * (1 - (t / FALL) ^ 2)
		else
			local u = t - FALL
			flat = 1 - 0.35 * math.exp(-7 * u) * math.cos(16 * u)
			if not o then
				local beat = u % 1.6
				if beat < 0.5 and u > 1 then tilt, y = math.sin(beat / 0.5 * math.pi * 4) * 0.09, math.abs(math.sin(beat / 0.5 * math.pi * 2)) * 0.8 end
				if not self.idle then self.idle = Sound.Ui("result_gift_loop") end
			end
		end
		local big = if o then 1 + 0.35 * math.min(o / 0.18, 1) else 1
		self.box.Size = Vector3.new(self.size.X * (2 - flat) * big, self.size.Y * flat * big, self.size.Z * (2 - flat) * big)
		self.box.CFrame = CFrame.new(0, y - 1 - (1 - flat) * self.size.Y / 2, 0) * CFrame.Angles(0, 0.6, tilt)
		self.view.Visible = not o or o < 0.18
	end
	if o and o >= 0.18 and not self.burst then
		self.burst = true
		self.fx:Play("fe_fx/giftboxcelebration", cx, cy)
	end
	self.white.BackgroundTransparency = if o then math.clamp(math.abs(o - 0.18) / 0.22, 0, 1) else 1
	self.shine:Update(dt, t > FALL, cx, cy, 0.5 * H * (if o and o > 0.18 then 1.25 else 1))
	-- the bubble with "Tap to open!"
	local ask = not o and t > FALL + 0.6
	self.bubble.Visible = ask
	self.tap:Show(ask)
	if ask then
		local k = 1 + 0.03 * math.sin(t * 5)
		place(self.bubble, cx + (0.3165 - 0.129 * k) * H, cy - (0.0625 + 0.1 * k) * H, 0.258 * k * H, 0.2 * k * H)
		local lines = Ui.Wrap(Words.GIFTBOX_REWARD_TOUCHME, 0.18 * H, 0.06 * H, "regular")
		self.tap:Set(lines[1], cx + 0.3216 * H, cy - (0.0625 + 0.03 * (#lines - 1)) * H, 0.06 * H)
		if lines[2] then
			self.tap2 = self.tap2 or Ui.Text(self.frame, Color3.fromHex("bd2a35"), nil, nil, "regular", true)
			self.tap2.frame.ZIndex = 5
			self.tap2:Show(true)
			self.tap2:Set(lines[2], cx + 0.3216 * H, cy - 0.0325 * H, 0.06 * H)
		end
	elseif self.tap2 then self.tap2:Show(false) end
	-- what was in it
	local shown = o ~= nil and o > 0.18
	local n = #self.items
	for i, q in self.items do
		q.pic.Visible = shown
		q.many:Show(shown)
		q.name:Show(shown)
		if shown then
			local u = math.clamp((o - 0.18) / 0.3, 0, 1)
			local k = u + 0.25 * math.sin(u * math.pi)
			local x = cx + (i - (n + 1) / 2) * 0.5 * H
			local iw, ih = q.pic.ImageRectSize.X, q.pic.ImageRectSize.Y
			local h = 0.25 * H * k
			local w = h * iw / ih
			place(q.pic, x - w / 2, cy - 0.06 * H - h / 2, w, h)
			q.many:Set(q.text, x, cy + 0.13 * H, 0.12 * H * k)
			q.name:Set(q.words, x, cy + 0.235 * H, math.min(0.065 * H, 0.065 * H * 0.48 * H / math.max(Ui.TextWidth(q.words, 0.065 * H), 1)) * k)
		end
	end
	local ready = o ~= nil and o > 0.8
	self.go.Visible, self.goPic.Visible = ready, ready
	place(self.go, W - (0.19 + 0.1435) * H, cy + (0.3586 - 0.095) * H, 0.287 * H, 0.19 * H)
	place(self.goPic, W - (0.19 + 0.051) * H, cy + (0.3586 - 0.0615) * H, 0.102 * H, 0.123 * H)
	self.fx:Update(dt, H)
end

return Gift