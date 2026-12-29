-- The results screen: first the finishing place over the race (CWinLostPopup), then the dark panel with title, three stars, score and coins.
-- Sizes, places, order and timing from the 1.8.7 code (CXGSFE_ResultsScreen::LayoutScreen, LayoutScoreCounter, ProcessAnim); shares of the height.
-- Ours (DERIVED): how long the finishing place stays and how it pops up.
local Sound = require(script.Parent.Sound)
local Ui = require(script.Parent.Ui)
local Words = require(script.Parent.Data.Text)
local SUFFIX = {"st", "nd", "rd"}
local INTRO, SLIDE = 2.2, 0.2
local ARRIVED = INTRO + SLIDE
local STAR_TIME = {0.8, 1.6, 2.4} -- the score needs this long to reach each star
local STARS = {"star_left", "star_centre", "star_left"}
-- the star itself inside its picture (without the tail): middle of the full one, middle of the empty one, and how much larger the empty one is drawn.
-- Ours: in the original the empty ones are a quarter smaller than the stars that land on them, which looks out of line
local BODY = {star_left = {169, 498.5, 171, 126, 1.36}, star_centre = {244.5, 562.5, 246, 174.5, 1.29}}
local ORDER = {1, 3, 2} -- the middle star is drawn last, over the tails of the others
local PIECES = {TIME_ATTACK = {"win_timebomb_cogg0", 7, 0.05}, SEED_RUSH = {"win_fruitsplat_fruitfrag0", 4, 0.05}, SLALOM = {"slalom_particles_", 5, 0.03}, JENGA = {"wood_pieces_", 3, 0.09}, BOSS_BATTLE = {"win_chase_confetti0", 7, 0.05}} -- pictures, how many, size
local YELLOW, BLUE = Color3.fromHex("fff454"), Color3.fromHex("98e8ff")
local BADGE = {RACE = "race", SEED_RUSH = "fruit_rush", TIME_ATTACK = "time_boom", BOSS_BATTLE = "boss_battle", VERSUS = "versus", JENGA = "jenga"}
local Results = {}
Results.__index = Results

function Results.new(gui: ScreenGui)
	local root = Instance.new("TextButton") -- takes every touch while it is open
	root.Name, root.Text, root.AutoButtonColor, root.BackgroundTransparency, root.Size, root.Visible = "Results", "", false, 1, UDim2.fromScale(1, 1), false
	root.ZIndex = 20
	root.Parent = gui
	local self = setmetatable({root = root, digits = {}, stars = {}, empty = {}}, Results)
	self.flag = Ui.Sprite(root, "win_race_flag")
	self.medal = Ui.Sprite(root, "position_1st")
	self.ribbon = Ui.Sprite(root, "win_chasechamp") -- beaten a champion
	self.shine = Ui.Shine(root, 0.5, 0)
	self.place = Ui.Text(root, Color3.fromHex("98e8ff"), nil, nil, "big")
	self.suffix = {Ui.Text(root, Color3.fromHex("ffff44"), nil, Color3.fromHex("ecdb00"), "big"), Ui.Text(root, Color3.fromHex("98e8ff"), nil, nil, "big")} -- first three, others
	-- Time Boom and Fruit Splat (CWinLostPopup): a picture with "You WON!" across it and pieces flying off, or just "You LOST!"
	self.badge = Instance.new("Frame")
	self.badge.Name, self.badge.BackgroundTransparency, self.badge.AnchorPoint, self.badge.Size, self.badge.ZIndex = "Badge", 1, Vector2.new(0.5, 0.5), UDim2.fromOffset(2, 2), 3
	self.badge.Parent = root
	self.fuse, self.spark = Ui.Sprite(self.badge, "win_timebomb_fuse"), Ui.Sprite(self.badge, "timetrial_spark")
	self.clock_ = Ui.Sprite(self.badge, "slalom_clock")
	self.splats = {}
	for i = 1, 3 do
		self.splats[i] = Ui.Sprite(self.badge, "win_fruitsplat_splat00")
		self.splats[i].ImageColor3 = Color3.fromHex("c53b11")
	end
	self.won1, self.lost = Ui.Text(self.badge, YELLOW), Ui.Text(self.badge, BLUE)
	self.won1.frame.ZIndex, self.lost.frame.ZIndex, self.spark.ZIndex = 5, 5, 4
	self.pieces = {}
	self.medal.ZIndex, self.place.frame.ZIndex, self.suffix[1].frame.ZIndex, self.suffix[2].frame.ZIndex = 2, 3, 4, 4
	-- everything below slides in together
	local page = Instance.new("Frame")
	page.Name, page.BackgroundTransparency, page.Size = "Page", 1, UDim2.fromScale(1, 1)
	page.Parent = root
	self.page = page
	self.panel = Instance.new("Frame")
	self.panel.Name, self.panel.BackgroundColor3, self.panel.BackgroundTransparency, self.panel.BorderSizePixel = "Panel", Color3.new(), 1 - 0xbf / 255, 0
	self.panel.Parent = page
	for layer, i in ORDER do
		self.empty[i], self.stars[i] = Ui.Sprite(page, STARS[i] .. "_0"), Ui.Sprite(page, STARS[i] .. "_1")
		self.empty[i].ZIndex, self.stars[i].ZIndex = layer * 2, layer * 2 + 1
		for _, s in {self.empty[i], self.stars[i]} do s.ImageRectOffset += Vector2.one s.ImageRectSize -= Vector2.new(2, 2) end -- without the outermost pixels, which would show as hairlines
		if i == 3 then -- the right star is the left one mirrored
			for _, s in {self.empty[i], self.stars[i]} do s.ImageRectOffset += Vector2.new(s.ImageRectSize.X, 0) s.ImageRectSize *= Vector2.new(-1, 1) end
		end
	end
	self.title = Ui.Text(page, nil, nil, Color3.fromHex("a0a0a0"))
	self.title.frame.ZIndex = 10 -- in front of the star tails
	self.coinGlow, self.gemGlow = Ui.Shine(page, 0.75, 1), Ui.Shine(page, 0.75, 1) -- behind the coins and gems when they are counted (CRotatingShines)
	self.pig = Ui.Sprite(page, "mechanicpig")
	self.coin = Ui.Sprite(page, "coins_awarded")
	self.gem, self.gems = Ui.Sprite(page, "currency_gems"), Ui.Text(page, Color3.fromHex("e4f7ff"), nil, Color3.fromHex("98e8ff")) -- for beating a champion
	self.coin.ZIndex, self.gem.ZIndex = 2, 2
	self.won = Ui.Text(page, Color3.fromHex("ffe580"), nil, Color3.fromHex("ffb400"))
	return self
end

function Results:Open(result)
	-- the sound of the badge (CWinLostPopup::TriggerSounds)
	Sound.Ui(if BADGE[result.mode] and result.won then "result_win_badge_" .. BADGE[result.mode] else "result_finish")
	self.result, self.clock, self.root.Visible = result, 0, true
	self.heard, self.music, self.rung = 0, false, {}
	if self.counting then self.counting:Stop() self.counting = nil end
	for _, p in self.pieces do p.sprite:Destroy() end
	for _, p in self.sparks or {} do p.sprite:Destroy() end
	self.pieces, self.sparks = {}, {}
	local kind = PIECES[result.mode]
	if kind and result.won then
		local rng = Random.new()
		for i = 1, 20 do
			local s = Ui.Sprite(self.root, kind[1] .. (i % kind[2] + (if result.mode == "JENGA" then 1 else 0)))
			s.ZIndex = 2
			table.insert(self.pieces, {sprite = s, size = kind[3] * rng:NextNumber(0.7, 1.4), x = 0, y = 0, vx = rng:NextNumber(-1, 1), vy = rng:NextNumber(-1.1, 0.2), spin = rng:NextNumber(-400, 400), turn = 0})
		end
	end
end

function Results:showBadge(r, dt: number, t: number, W: number, H: number)
	local place = Ui.Place
	local k = 1.3 - 0.3 * math.clamp(t / 0.25, 0, 1)
	local bomb, fruit = r.won and r.mode == "TIME_ATTACK", r.won and r.mode == "SEED_RUSH"
	local cy = (if bomb then 0.4 else 0.35) * H + H * math.clamp((t - INTRO + 0.4) / 0.4, 0, 1)
	self.badge.Position = UDim2.fromOffset(W / 2, cy)
	self.badge.Rotation = if bomb then -13.2 else 0
	self.fuse.Visible, self.spark.Visible, self.clock_.Visible = bomb, bomb, r.won and r.mode == "SLALOM"
	self.won1:Show(r.won)
	self.lost:Show(not r.won)
	for i, s in self.splats do s.Visible = fruit end
	if bomb then -- the fuse 0.5 wide, the words 0.15 high above it, the spark at its end
		local fw, fh = 0.5 * H * k, 0.5 * H * k * 69 / 907
		place(self.fuse, -fw / 2, -fh / 2, fw, fh)
		local sh = 0.85 * 0.15 * H * k
		place(self.spark, -fw / 2 - sh / 2, -sh / 2, sh * 150 / 140, sh)
		self.spark.Rotation = t * 200
		self.won1:Set(Words.RESULT_YOUWON, 0, -0.07 * H, 0.15 * H * k)
	elseif fruit then -- the splash 0.3 high, two smaller ones beside it, the words 0.4 of it
		local h = 0.3 * H * k
		local w = h * 445 / 360
		for i, q in {{0, 0, 1}, {0.45, 0.25, 0.55}, {-0.45, 0.1, 0.55}} do place(self.splats[i], q[1] * w - w * q[3] / 2, q[2] * h - h * q[3] / 2, w * q[3], h * q[3]) end
		self.won1:Set(Words.RESULT_YOUWON, 0, 0, 0.4 * h)
	elseif r.won then -- Slalom: the clock 0.3 high behind the words; Jenga: only splinters
		local h = 0.3 * H * k
		place(self.clock_, -h * 147 / 155 / 2, -h / 2, h * 147 / 155, h)
		self.won1:Set(Words.RESULT_YOUWON, 0, 0, 0.14 * H * k)
	else self.lost:Set(Words.RESULT_YOULOSE, 0, 0, 0.15 * H * k) end
	for _, p in self.pieces do self:fly(p, dt, W, H) end
end
function Results:fly(p, dt: number, W: number, H: number)
	p.vy += 1.6 * dt
	p.x += p.vx * dt
	p.y += p.vy * dt
	p.turn += p.spin * dt
	local s = p.size * H * 1.6
	Ui.Place(p.sprite, W / 2 + p.x * H - s / 2, 0.38 * H + p.y * H - s / 2, s, s * p.sprite.ImageRectSize.Y / p.sprite.ImageRectSize.X)
	p.sprite.Rotation, p.sprite.Visible = p.turn, true
end
function Results:Close() if self.counting then self.counting:Stop() self.counting = nil end self.root.Visible, self.result = false, nil end

local function passed_(r): boolean return r.won or r.before == true end
-- The counted score after t seconds: it reaches each star it earned at a fixed time, the rest runs at 60000 a second. Also gives the end time.
local function counted(r, t: number): (number, number)
	local score, time = 0, 0
	for i = 1, r.stars do
		if t < STAR_TIME[i] then return score + (r.limits[i] - score) * math.max(t - time, 0) / (STAR_TIME[i] - time), math.huge end
		score, time = r.limits[i], STAR_TIME[i]
	end
	local stop = time + (r.score - score) / 60000
	return if t >= stop then r.score else score + math.max(t - time, 0) * 60000, stop
end

function Results:Update(dt: number, W: number, H: number)
	local r = self.result
	if not r then return end
	self.clock += dt
	local t, place = self.clock, Ui.Place
	local intro = t < INTRO
	local badge = r.mode == "TIME_ATTACK" or r.mode == "SEED_RUSH" or r.mode == "SLALOM" or r.mode == "JENGA"
	local single = r.mode == "VERSUS" or r.mode == "BOSS_BATTLE"
	local champ = r.mode == "BOSS_BATTLE" and r.won
	self.badge.Visible = intro and badge
	if not intro then for _, p in self.pieces do p.sprite.Visible = false end end
	-- finishing place
	local top3 = r.position <= 3 and not badge and (not single or r.won)
	self.flag.Visible, self.medal.Visible, self.ribbon.Visible = intro and top3 and not champ, intro and top3, intro and champ
	self.place:Show(intro and not top3 and not badge)
	self.suffix[1]:Show(intro and top3)
	self.suffix[2]:Show(intro and not top3 and not badge)
	self.page.Visible = not intro
	if not intro and not self.music then -- the panel comes: its music, the score runs
		self.music = true
		Sound.Music("ABY_music_results")
	end
	if not intro then self.shine:Update(dt, false, 0, 0, 0) end
	if intro and badge then
		self.shine:Update(dt, false, 0, 0, 0)
		self:showBadge(r, dt, t, W, H)
		return
	end
	if intro then
		-- 0.15 above the middle; drops off the screen in the last 0.4 s
		local k = 1.3 - 0.3 * math.clamp(t / 0.25, 0, 1)
		local y = 0.35 * H + H * math.clamp((t - INTRO + 0.4) / 0.4, 0, 1)
		local h, w, letters, which = 0, 0, 0, 1
		self.shine:Update(dt, top3, W / 2, y, 0.4 * H * k)
		local mx = W / 2
		if champ then -- ribbon 0.33 high, 0.1 above the middle; the number 0.75 of that, over its left edge
			for _, p in self.pieces do self:fly(p, dt, W, H) end
			local rh = 0.33 * H * k
			local rw = rh * 432 / 575
			y += 0.05 * H
			place(self.ribbon, W / 2 - rw / 2, y - rh / 2, rw, rh)
			h = 0.75 * rh
			w, letters = h * 316 / 454, 0.5 * h
			mx = W / 2 - 0.5 * rw
			y -= 0.1 * rh
			Ui.SetSprite(self.medal, "position_1st")
			place(self.medal, mx - w / 2, y - h / 2, w, h)
		elseif top3 then -- flag and number 0.3 high, the letters half of that
			h = 0.3 * H * k
			w, letters = h * 316 / 454, 0.5 * h
			Ui.SetSprite(self.medal, "position_" .. r.position .. SUFFIX[r.position])
			place(self.flag, W / 2 - h * 633 / 508 / 2, y - h / 2, h * 633 / 508, h)
			place(self.medal, W / 2 - w / 2, y - h / 2, w, h)
		else -- number 0.2 high, the letters 0.35 of that
			h = 0.2 * H * k
			w, letters, which = Ui.TextWidth(tostring(r.position), h, "big"), 0.35 * h, 2
			self.place:Set(tostring(r.position), W / 2, y, h)
		end
		local text = SUFFIX[r.position] or "th"
		self.suffix[which]:Set(text, mx + 0.35 * w + 0.6 * Ui.TextWidth(text, letters, "big"), y - 0.25 * h, letters)
		return
	end
	-- the page comes down from above in 0.2 s
	t -= INTRO
	self.page.Position = UDim2.fromOffset(0, math.round(-H * (1 - math.clamp(t / SLIDE, 0, 1))))
	t = math.max(t - SLIDE - (self.hold or 0), 0) -- nothing is counted while the photos lie down (Photos)
	if not self.counting and not self.rung.coins and t > 0 and passed_(r) then self.counting = Sound.Ui("points_counter_loop") end
	local u = math.min(H, W / 0.8) -- keeps the panel on narrow screens
	place(self.panel, W / 2 - 0.4 * u, 0, 0.8 * u, H)
	-- an event that was not won and had not been won before: no stars and no score but the mechanic pig (LayoutScreen; the flag is set in the constructor)
	local passed = passed_(r)
	self.title:Set(if not passed then Words.EVENT_FAILED elseif r.won and (r.mode == "BOSS_BATTLE" or r.mode == "SLALOM") then Words.EVENT_WON_BOSS else Words.EVENT_FINISHED, W / 2, 0.07 * u, 0.1 * u)
	self.pig.Visible = not passed
	if not passed then place(self.pig, W / 2 - 0.1945 * u, H / 2 - 0.15 * u - 0.1752 * u, 0.389 * u, 0.3505 * u) end
	-- stars: one scale for all, the middle one 0.38 of the panel wide; the full ones all have their middle at 0.35 of its height from the top
	local score, stop = counted(r, t)
	if not passed then score, stop = 0, 0 end
	local cw, ch = Ui.Size("star_centre_1")
	local k = 0.38 * 0.8 * u / cw
	local cy = 0.35 * ch * k
	for i, name in STARS do
		local side = i - 2
		local fw, fh = Ui.Size(name .. "_1")
		local ew, eh = Ui.Size(name .. "_0")
		local x = W / 2 + side * fw * k / 2
		place(self.stars[i], x - fw * k / 2, cy - fh * k / 2, fw * k, fh * k)
		-- every empty one lies exactly under the star that will land there
		local b, z = BODY[name], k * BODY[name][5]
		local bx = x - fw * k / 2 + (if i == 3 then fw - b[1] else b[1]) * k
		local by = cy - fh * k / 2 + b[2] * k
		place(self.empty[i], bx - (if i == 3 then ew - b[3] else b[3]) * z, by - b[4] * z, ew * z, eh * z)
		self.stars[i].Visible = passed and i <= r.stars and score >= r.limits[i]
		if not intro and self.stars[i].Visible and self.heard < i then
			self.heard = i
			Sound.Ui("star_" .. i)
			local rng = Random.new()
			for _ = 1, if i == 2 then 25 else 10 do -- sparks fly off (CFEParticleSystem::AddParticles; how they fly: DERIVED)
				local n = rng:NextInteger(0, 4)
				local s = Ui.Sprite(self.page, "star_particle_" .. n)
				s.ZIndex = 9
				local a, v = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0.2, 0.8)
				table.insert(self.sparks, {sprite = s, x = bx, y = by, vx = math.cos(a) * v, vy = math.sin(a) * v - 0.25, spin = rng:NextNumber(-360, 360), turn = rng:NextNumber(0, 360), size = rng:NextNumber(0.02, 0.05), left = rng:NextNumber(0.5, 1.25)})
			end
		end
		self.empty[i].Visible = passed and not self.stars[i].Visible -- ours: the original leaves the outline, which peeks out under the star
	end
	for i = #self.sparks, 1, -1 do
		local p = self.sparks[i]
		p.left -= dt
		if p.left <= 0 then p.sprite:Destroy() table.remove(self.sparks, i) continue end
		p.vy += 0.9 * dt
		p.x += p.vx * H * dt
		p.y += p.vy * H * dt
		p.turn += p.spin * dt
		local s = p.size * u
		place(p.sprite, p.x - s / 2, p.y - s / 2, s, s * p.sprite.ImageRectSize.Y / p.sprite.ImageRectSize.X)
		p.sprite.Rotation, p.sprite.ImageTransparency = p.turn, 1 - math.min(p.left / 0.3, 1)
	end
	-- score: 0.13 high, in the middle of the screen
	local text = if not passed then "" else string.reverse((string.gsub(string.reverse(tostring(math.floor(score))), "(%d%d%d)", "%1,")))
	if string.sub(text, 1, 1) == "," then text = string.sub(text, 2) end
	local function digit(c) return "num_" .. (if c == "," then "comma" else c) end
	local dk = 0.13 * u / 166
	local w = 0
	for i = 1, #text do w += Ui.Size(digit(string.sub(text, i, i))) * dk end
	local x = W / 2 - w / 2
	for i = 1, math.max(#text, #self.digits) do
		local c = string.sub(text, i, i)
		local d = self.digits[i]
		if c == "" then d.Visible = false else
			if not d then d = Ui.Sprite(self.page, "num_0") self.digits[i] = d end
			Ui.SetSprite(d, digit(c))
			d.Visible = true
			local dw, dh = Ui.Size(digit(c))
			place(d, x, H / 2 - dh * dk / 2, dw * dk, dh * dk)
			x += dw * dk
		end
	end
	-- coins: 0.12 high, 0.2 below the middle, counted after the score
	local total = (r.winnings + r.coins) * (if r.double then 2 else 1) -- the coin doubler
	local coinW, coinH = 0.12 * u * 157 / 181, 0.12 * u
	local coinX, coinY = W / 2 - (if r.gems then 0.275 else 0.1) * 0.8 * u, H / 2 + 0.2 * u -- further left when gems stand beside them (LayoutScreen)
	place(self.coin, coinX - coinW / 2, coinY - coinH / 2, coinW, coinH)
	local share = if t > stop + 0.15 then math.clamp((t - stop - 0.15) / math.clamp(total / 300, 0.01, 0.75), 0, 1) else 0
	local function once(what: string, now: boolean, name: string?)
		if now and not self.rung[what] then self.rung[what] = t if name then Sound.Ui(name) end end
	end
	once("transfer", share > 0, "result_score_transfer")
	once("coins", share >= 1, "result_score_highlight")
	if share >= 1 and self.counting then self.counting:Stop() self.counting = nil end -- OnScoreEnd
	self.coinGlow:Update(dt, share >= 1 and total > 0, coinX, coinY + 0.1 * coinH, 1.4 * coinH)
	-- gems: as high as the coins, counted in 0.6 s after them (UpdateGemDisplay)
	local gemShare = if r.gems and self.rung.coins then math.clamp((t - self.rung.coins) / 0.6, 0, 1) else 0
	self.gem.Visible = r.gems ~= nil
	self.gems:Show(r.gems ~= nil)
	if r.gems then
		local gw = coinH * 90 / 144
		local gx = W / 2 + 1.5 * gw
		place(self.gem, gx - gw / 2, coinY - coinH / 2, gw, coinH)
		self.gems:Set(tostring(math.floor(r.gems * gemShare)), gx + 0.7 * gw, coinY, 0.8 * coinH, 0)
		once("gems", gemShare >= 1, "result_score_highlight")
		self.gemGlow:Update(dt, gemShare >= 1, gx + 0.03 * gw, coinY, 1.4 * coinH)
	else self.gemGlow:Update(dt, false, 0, 0, 0) end
	self.won:Set(tostring(math.floor(total * share)), coinX + 0.6 * coinW, coinY, 0.8 * coinH, 0)
end

Results.Arrived = ARRIVED -- when the panel stands (seconds after Open)

return Results
