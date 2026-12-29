-- What stands in the place of the race bar in the other modes: the burning fuse of Time Boom (CXGSFE_TimerDisplay,
-- CXGSFE_TimeAttackTimerDisplay) and the fruit of Fruit Splat (CXGSFE_FruitBar). Sizes are shares of the screen height.
-- The bomb goes off with the original's TimeAttackExplosion.
local Ui = require(script.Parent.Ui)
local UiFx = require(script.Parent.UiFx)
local FRUITS = 12

local ModeBar = {}
ModeBar.__index = ModeBar

local function clipFrame(root)
	local f = Instance.new("Frame")
	f.Name, f.BackgroundTransparency, f.ClipsDescendants, f.ZIndex = "Clip", 1, true, 3
	f.Parent = root
	return f
end

function ModeBar.new(root: Instance, race)
	local self = setmetatable({race = race, clip = clipFrame(root), pieces = {}, time = 0, shown = 0}, ModeBar)
	if race.mode == "TIME_ATTACK" or race.mode == "SLALOM" then -- Slalom: the same with a clock (CXGSFE_SlalomTimerDisplay)
		local slalom = race.mode == "SLALOM"
		self.wick, self.end_ = if slalom then "slalom_fuse" else "timetrial_wick_left", if slalom then "slalom_clock" else "timetrial_bomb"
		self.bomb, self.spark, self.flash = Ui.Sprite(root, self.end_), Ui.Sprite(root, if slalom then "fruit_particle_sparkle" else "timetrial_spark"), UiFx.new(root, 6)
		self.glow = if slalom then "fruit_particle_sparkle" else "timetrial_spark"
		if slalom then self.oops, self.oopsTime, self.oopsSeen = {Ui.Text(root), Ui.Text(root)}, 0, 0 end
		self.bomb.ZIndex, self.spark.ZIndex = 4, 5
	end
	return self
end

-- x, y: left end and middle of the bar; w: its length
function ModeBar:Update(dt: number, x: number, y: number, w: number, H: number)
	self.time += dt
	local race, place = self.race, Ui.Place
	if self.bomb then
		local left = math.max(race.left, 0)
		-- the bomb, 0.12 high, at the right end; it throbs for the last 10 s, twice as fast for the last 5
		local throb = 1
		if race.left <= 10 and race.go and race.state ~= "Finished" then
			local beat = if race.left > 5 then 1 else 0.5
			throb = 1 + 0.2 * (1 - math.abs(2 * (self.time / beat % 1) - 1))
		end
		local bw0, bh0 = Ui.Size(self.end_)
		local bh = 0.12 * H
		local bw = bh * bw0 / bh0
		local cx, cy = x + w - 0.1 * bw, y - 0.1 * bh
		place(self.bomb, cx - bw * throb / 2, cy - bh * throb / 2, bw * throb, bh * throb)
		-- the fuse is laid in pieces 0.03 high and burns from the left end to the bomb
		local from = cx - bw / 2
		local at = from + (if race.total > 0 then left / race.total else 0) * (x - from)
		local ww0, wh0 = Ui.Size(self.wick)
		local wh = 0.03 * H
		local ww = wh * ww0 / wh0
		local n = math.ceil(w / ww)
		for i = 1, n do
			self.pieces[i] = self.pieces[i] or Ui.Sprite(self.clip, self.wick)
			place(self.pieces[i], (i - 1) * ww - (at - x), 0, ww, wh)
		end
		place(self.clip, at, y - wh / 2, math.max(x + w - at, 0), wh)
		local sw0, sh0 = Ui.Size(self.glow)
		local sh = 0.12 * H * (0.9 + 0.1 * math.sin(self.time * 25))
		place(self.spark, at - sh * sw0 / sh0 / 2, y - sh / 2, sh * sw0 / sh0, sh)
		self.spark.Rotation = self.time * 200 % 360
		local gone = race.left < 0
		self.bomb.Visible, self.clip.Visible, self.spark.Visible = not gone, not gone, not gone
		if gone and not self.burst then self.burst = true self.flash:Play("fe_fx/timeattackexplosion", cx, cy) end
		self.flash:Update(dt, H)
		if self.oops then -- "Gate Missed!" for a second, under the place the fuse burns at
			if (race.missed or 0) > self.oopsSeen then self.oopsSeen, self.oopsTime = race.missed, 1 end
			self.oopsTime -= dt
			local a = math.clamp(math.min(1 - self.oopsTime, self.oopsTime) / 0.1, 0, 1)
			for i, text in self.oops do
				text:Show(self.oopsTime > 0)
				if self.oopsTime > 0 then text:Set(if i == 1 then "Gate" else "Missed!", math.clamp(at, 0.1 * H, x + w), y + (0.05 + 0.05 * i) * H, 0.06 * H) text:Alpha(a) end
			end
		end
		return
	end
	-- twelve pictures of fruit side by side; they fill up at a fifth of the bar a second at most
	local goal = math.min(race.fruit / race.target, 1)
	self.shown = math.min(self.shown + 0.2 * dt, goal)
	local fw0, fh0 = Ui.Size("fruit_fruits")
	local fw = 1.5 * w / FRUITS / 0.8
	local fh = fw * fh0 / fw0
	local x0 = x - 0.1 * fw
	for i = 1, FRUITS do
		if not self.pieces[i] then
			self.pieces[i] = Ui.Sprite(self.clip, "fruit_fruits")
			if i % 3 == 0 then -- some of them mirrored, as in the original
				self.pieces[i].ImageRectOffset += Vector2.new(self.pieces[i].ImageRectSize.X, 0)
				self.pieces[i].ImageRectSize *= Vector2.new(-1, 1)
			end
		end
		place(self.pieces[i], (w - 0.7 * fw) * (i - 1) / (FRUITS - 1), 0, fw, fh)
	end
	place(self.clip, x0, y - fh / 2, (w + 0.3 * fw) * self.shown, fh)
end

return ModeBar
