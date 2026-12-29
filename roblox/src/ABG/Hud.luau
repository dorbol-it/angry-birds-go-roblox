-- The race HUD. Sizes and places are shares of the screen height from the 1.8.7 layout code (CXGSFE_HUDPlayerElements, CHUDBarBG,
-- CXGSFE_CompetitorProgressBar, CAbilityButton; the pictures of the ability button are the 2.9.2 ones); where that was unclear, from the Rust port's reading of 2.9.2. See SOURCES.md.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ModeBar = require(script.Parent.ModeBar)
local Ui = require(script.Parent.Ui)
local GREEN, DARK = Color3.fromHex("b2d234"), Color3.fromHex("3f770d")
local SUFFIX = {"st", "nd", "rd"}

local Hud = {}
Hud.__index = Hud

function Hud.new(gui: ScreenGui, race)
	local root = Instance.new("Frame")
	root.Name, root.BackgroundTransparency, root.Size = "Hud", 1, UDim2.fromScale(1, 1)
	root.Parent = gui
	local self = setmetatable({root = root, race = race, markers = {}, big = {}, shown = {}}, Hud)
	self.board = Ui.Sprite(root, "topbar_currency_board")
	self.coin = Ui.Sprite(root, "topbar_currency_coin")
	self.coins = Ui.Text(root, Color3.fromHex("ffed61"))
	self.gem, self.gemText = Ui.Sprite(root, "topbar_currency_gem"), Ui.Text(root, Color3.fromHex("e4f7ff")) -- our choice: the gems, too
	self.left, self.right = Ui.Sprite(root, "arrow"), Ui.Sprite(root, "arrow")
	self.left.Rotation = 180
	-- ability button
	self.button = Ui.Sprite(root, "trigger_4", "ImageButton")
	self.button.Name = "Ability"
	self.button.ZIndex = 2
	self.shine = Ui.Shine(root, 0.5, 1)
	self.pause = Ui.Sprite(root, "pause_button", "ImageButton")
	self.pause.Name = "PauseButton"
	self.pauseIcon = Ui.Sprite(self.pause, "pause_off")
	self.score, self.time = Ui.Text(root), 0
	self.pull = Ui.Text(root)
	self.score.frame.ZIndex = 3
	local clip = Instance.new("Frame")
	clip.Name, clip.BackgroundTransparency, clip.ClipsDescendants = "Charge", 1, true
	clip.Parent = self.button
	self.clip, self.full = clip, Ui.Sprite(clip, "trigger_0")
	self.power = Ui.Sprite(self.button, "trigger_" .. race.player.bird)
	self.power.ZIndex = 3
	-- progress bar
	self.capL, self.middle, self.flag = Ui.Sprite(root, "vs_bar_left"), Ui.Sprite(root, "vs_bar_middle"), Ui.Sprite(root, "vs_bar_flag")
	-- stretched very wide, so only its inner columns: at the picture's edge the empty pixels beside it would smear in as dark ends
	self.middle.ImageRectOffset += Vector2.new(5, 0)
	self.middle.ImageRectSize -= Vector2.new(10, 0)
	self.middle.ZIndex = 2 -- over the join with the cap
	self.flag.ZIndex = 3 -- the bar runs on to the pole behind it (tools/sheets.js takes the flag's own bit of bar away)
	if race.mode == "TIME_ATTACK" or race.mode == "SLALOM" or race.mode == "SEED_RUSH" then -- a fuse or fruit instead of the karts and the flag
		self.bar, self.capR = ModeBar.new(root, race), Ui.Sprite(root, "vs_bar_right")
		self.flag.Visible = false
	elseif race.mode == "BOSS_FRUIT_RUSH" then self.fruit = ModeBar.new(root, race) end -- the race bar and, below it (ours), the fruit; no event of 1.8.7 uses this mode
	for i = 1, if self.bar then 0 else #race.karts do
		local k = race.karts[#race.karts + 1 - i] -- the player last, on top
		if k == race.player then
			self.arrow, self.face = Ui.Sprite(root, "vs_arrow"), Ui.Sprite(root, "boss_" .. k.bird)
			self.arrow.ZIndex, self.face.ZIndex = 5, 6
		else
			if race.mode ~= "RACE" then -- a single opponent has a big mark like the player's
				local arrow, face = Ui.Sprite(root, "vs_arrow"), Ui.Sprite(root, "boss_" .. k.bird)
				arrow.ZIndex, face.ZIndex = 4, 4
				self.big[k.id] = {arrow, face}
			else
				self.markers[k.id] = Ui.Sprite(root, "race_marker_" .. k.bird)
				self.markers[k.id].ZIndex = 4
			end
		end
	end
	self.number, self.suffix = Ui.Text(root, GREEN, nil, DARK), Ui.Text(root, GREEN, nil, DARK)
	self.counts, self.goTime = {}, 0.5
	for _, n in {"3", "2", "1", "go"} do
		self.counts[n] = Ui.Sprite(root, "countdown_" .. n)
		self.counts[n].ZIndex, self.counts[n].Visible = 8, false
	end
	return self
end

function Hud:layout(W: number, H: number)
	self.W, self.H, self.top = W, H, GuiService.TopbarInset.Max.Y
	local place = Ui.Place
	local function scaled(name, share) local w, h = Ui.Size(name) return w * share * H / h, share * H end
	-- coins: below Roblox's own buttons, which cover the original place (0.015 below the top)
	local by = math.max(0.015 * H, self.top + 0.01 * H)
	-- coins above, gems below, placed on the board as in the menus' top bar, at 0.85 of its size
	local bh = H * 0.085
	local bw0 = bh * 2.3475
	place(self.board, 0.012 * W, by, bw0, bh)
	local ix, ih0 = 0.012 * W + bw0 * 0.2177, bh * 0.3426
	place(self.coin, ix - bh * 0.1472, by + bh * 0.3115 - ih0 / 2, bh * 0.2944, ih0)
	place(self.gem, ix - bh * 0.1228, by + bh * 0.6884 - ih0 / 2, bh * 0.2455, ih0)
	self.coinAt = {0.012 * W + bw0 * 0.3, by + bh * 0.3115, bh * 0.44, bw0 * 0.6}
	self.gemY = by + bh * 0.6884
	-- pause button: below the coins, for the same reason; 0.105 wide
	local pw = 0.105 * H
	place(self.pause, 0.012 * W, by + bh + 0.015 * H, pw, pw)
	place(self.pauseIcon, pw * 33 / 158, pw * 33 / 158, pw * 92 / 158, pw * 92 / 158)
	-- steering arrows: 0.1 high, 1.4 of their height below the middle, a pause button's width from the edge
	local aw, ah = scaled("arrow", 0.1)
	local edge, ay = 0.105 * H, H / 2 + ah * 1.4 - ah / 2
	self.arrows = {{self.left, edge + aw / 2, 1}, {self.right, W - edge - aw / 2, 1}}
	self.arrowY, self.arrowW, self.arrowH = ay + ah / 2, aw, ah
	-- ability: 0.15 wide, its lower edge 0.15 above the right arrow
	local tw, th = Ui.Size("trigger_4")
	local bw, bhh = 0.15 * H, 0.15 * H * th / tw
	place(self.button, W - edge / 2 - bw, ay - 0.15 * H - bhh * 0.6, bw, bhh)
	place(self.full, 0, 0, bw, bhh)
	self.buttonSize = {bw, bhh}
	self.shineAt = {W - edge / 2 - bw / 2, ay - 0.15 * H - bhh * 0.25}
	-- the power: at the same scale as the ring, 0.15 of the button above its middle
	local iw, ih = Ui.Size("trigger_" .. self.race.player.bird)
	place(self.power, bw / 2 - iw / tw * bw / 2, bhh * 0.35 - ih / tw * bw / 2, iw / tw * bw, ih / tw * bw)
	-- progress bar: 0.55 of the width, 0.02 high, 4 heights below the top edge
	local lw, lh = scaled("vs_bar_left", 0.02)
	local fw, fh = scaled("vs_bar_flag", 0.095)
	local bar = 0.55 * W
	local x0, y0 = W / 2 - bar / 2, lh * 4
	place(self.capL, x0 - lw / 2, y0, lw, lh)
	local fx = x0 + bar + lw / 2
	place(self.flag, fx, math.round(y0) + math.round(lh) - math.round(fh), fw, fh)
	-- one stretched piece between the cap and the flag, on the same whole pixels as both so that no seam shows
	local mx, my = math.round(x0 - lw / 2) + math.round(lw) - 2, math.round(y0)
	self.middle.Position, self.middle.Size = UDim2.fromOffset(mx, my), UDim2.fromOffset(math.round(fx + fw * 14 / 92) - mx, math.round(lh))
	if self.bar then -- a cap on the right end, too
		local rw, rh = scaled("vs_bar_right", 0.02)
		place(self.capR, x0 + bar - rw / 2, y0, rw, rh)
		self.middle.Size = UDim2.fromOffset(math.round(x0 + bar - rw / 2) + 2 - mx, math.round(lh))
	end
	self.modeX, self.modeW = x0, bar
	self.barX, self.barW, self.barY, self.capH = x0 - lw * 0.4, fx + fw * 0.19 - (x0 - lw * 0.4), y0 + lh / 2, lh
end

-- 3, 2, 1, go (CXGSFE_InGameScreen::Process, CXGSFE_HUDPlayerElements::UpdateCountdown): numbers 0.15 high, "go" grows to 0.65 and fades.
-- Their middle is at 0.3 of the height.
function Hud:countdown(W: number, H: number, dt: number)
	local race, show = self.race, nil
	if race.touched and race.state ~= "Finished" then
		if not race.go then show = if race.count > 1 then "3" elseif race.count > 0 then "2" else "1"
		elseif self.goTime > 0 then show = "go" self.goTime -= dt end
	end
	for n, s in self.counts do
		s.Visible = n == show
		if n == show then
			local h = if n == "go" then (0.65 - math.max(self.goTime, 0)) * H else 0.15 * H
			local w0, h0 = Ui.Size("countdown_" .. n)
			Ui.Place(s, W / 2 - h * w0 / h0 / 2, 0.3 * H - h / 2, h * w0 / h0, h)
			s.ImageTransparency = if n == "go" then 1 - math.clamp(self.goTime * 2, 0, 1) else 0
		end
	end
end

-- steer: the player's steering, -1..1
function Hud:Update(W: number, H: number, hint: string | false, dt: number, steer: number)
	if W ~= self.W or H ~= self.H or GuiService.TopbarInset.Max.Y ~= self.top then self:layout(W, H) end
	local race, place = self.race, Ui.Place
	local p = race.player
	self.time += dt
	self:countdown(W, H, dt)
	-- the score at the top right (CScoreCounterRenderer); the original also names what the points were for, we did not want that
	self.score:Show(race.state ~= "Sling" and race.mode ~= "JENGA")
	self.score:Set(tostring(race.score:Total()), W * 0.988, 0.077 * H, 0.08 * H, 1)
	local function amount(t, n: number, y: number) -- long numbers become smaller
		local h, words = self.coinAt[3], tostring(n)
		t:Set(words, self.coinAt[1], y, math.min(h, h * self.coinAt[4] / math.max(Ui.TextWidth(words, h), 1)), 0)
	end
	amount(self.coins, p.coins, self.coinAt[2])
	amount(self.gemText, self.gems or 0, self.gemY)
	-- the marks glide to their place and never go back
	local ease = 1 - 0.96 ^ (dt * 60)
	local function along(k)
		local old = self.shown[k.id] or 0
		local new = math.clamp((k.dist - race.startDist) / (race.finishDist - race.startDist), 0, 1)
		self.shown[k.id] = math.max(old, old + (new - old) * ease)
		return self.barX + self.barW * self.shown[k.id]
	end
	local mk = self.capH * 30 / 24
	for id, m in self.markers do place(m, along(race.karts[id]) - mk / 2, self.barY - mk / 2, mk, mk) end
	if self.fruit then self.fruit:Update(dt, self.modeX, self.barY + 0.085 * H, self.modeW, H) end
	if self.bar then self.bar:Update(dt, self.modeX, self.barY, self.modeW, H) else
		for id, b in self.big do -- 0.07 high
			local h = 0.07 * H
			local w, bx = h * 106 / 140, along(race.karts[id])
			place(b[1], bx - w / 2, self.barY - h, w, h)
			place(b[2], bx - w * 0.425, self.barY - h * 0.95, w * 0.85, w * 0.85)
		end
		local ah = 0.08 * H
		local aw = ah * 106 / 140
		local x = along(p)
		place(self.arrow, x - aw / 2, self.barY - ah, aw, ah)
		place(self.face, x - aw * 0.425, self.barY - ah * 0.95, aw * 0.85, aw * 0.85)
	end
	-- place in the race: 0.1 high, 0.15 below the top, the ending half as high
	local racing = race.state == "Race"
	local ranked = racing and not self.bar and #race.karts > 1
	self.number:Show(ranked)
	self.suffix:Show(ranked)
	if ranked then
		local h, y, num = 0.1 * H, (if self.fruit then 0.29 else 0.2) * H, tostring(p.position)
		self.number:Set(num, W / 2, y, h)
		self.suffix:Set(SUFFIX[p.position] or "th", W / 2 + Ui.TextWidth(num, h) * 0.55, y - 0.25 * h, h / 2, 0)
	end
	local charge = race:AbilityCharge(p)
	local fill = if charge > 0 then math.min(0.225 + 0.725 * charge, 1) else 0
	local bw, bh = self.buttonSize[1], self.buttonSize[2]
	place(self.clip, 0, bh * (1 - fill), bw, bh * fill)
	place(self.full, 0, -bh * (1 - fill), bw, bh)
	self.power.ImageTransparency = if charge > 0 then 0 else 0.5
	self.button.Visible = race.state ~= "Finished" and race.mode ~= "JENGA"
	if race.mode == "JENGA" then -- ours: the tries that are left, where the score is otherwise
		self.tries = self.tries or Ui.Text(self.root)
		self.tries:Set("Tries left: " .. race.tries, W - 0.03 * H, 0.08 * H, 0.055 * H, 1)
		for _, s in {self.capL, self.middle, self.flag, self.arrow, self.face} do s.Visible = false end
	end
	local arrows = racing and UserInputService.PreferredInput == Enum.PreferredInput.Touch -- only where you steer by touching
	self.left.Visible, self.right.Visible = arrows, arrows
	if arrows then -- the one that is used grows to 1.5
		for i, a in self.arrows do
			local used = if i == 1 then steer < -0.5 else steer > 0.5
			a[3] = if used then math.min(a[3] + 5 * dt, 1.5) else math.max(a[3] - 5 * dt, 1)
			place(a[1], a[2] - self.arrowW * a[3] / 2, self.arrowY - self.arrowH * a[3] / 2, self.arrowW * a[3], self.arrowH * a[3])
		end
	end
	self.shine:Update(dt, charge == 1 and self.button.Visible, self.shineAt[1], self.shineAt[2], 1.8 * bw)
	self.pause.Visible = race.state ~= "Finished"
	self.pull:Show(hint ~= false)
	if hint then
		self.pull:Set(hint, W / 2, (self.low and 0.8 or 0.3) * H, 0.1 * H * (1 + 0.5 * math.abs(math.sin(self.time))))
		self.pull:Alpha(0.7)
	end
end

return Hud
