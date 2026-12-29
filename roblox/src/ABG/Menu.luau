-- The menus around the races, in the order of 1.8.7: start screen, map, showroom, garage with the birds' tree, event board, loading (CXGSFE_LandingScreen,
-- EpisodeSelectScreen, ShowroomScreen, GarageScreen, TrackSelectScreen, LoadingScreen). Places come from Data/Layouts, rules from Progress; the server decides.
-- Ours (DERIVED): how the map scrolls, where the three buttons for the difficulty of Versus stand, the order of the pictures on the plus buttons.
local Sound = require(script.Parent.Sound)
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Challenges = require(script.Parent.Challenges)
local Loader = require(script.Parent.Loader)
local DisconnectedFeatures = require(script.Parent.DisconnectedFeatures)
local MenuScene = require(script.Parent.MenuScene)
local Notes = require(script.Parent.Notes)
local Progress = require(script.Parent.Progress)
local Scoring = require(script.Parent.Data.Scoring)
local Screen = require(script.Parent.Screen)
local Story = require(script.Parent.Story)
local Ui = require(script.Parent.Ui)
local UiFx = require(script.Parent.UiFx)
local Words = Screen.Words
local P = Progress.Data

local Menu = {Words = Words}
Menu.__index = Menu

local NAMES = {red = "CHARACTER_RED", black = "CHARACTER_BLACK", pink = "CHARACTER_PINK", big_red = "CHARACTER_BIG_RED", blue = "CHARACTER_BLUE", king_pig = "CHARACTER_KING_PIG", white = "CHARACTER_WHITE",
	moustache_pig = "CHARACTER_MOUSTACHE_PIG", orange = "CHARACTER_ORANGE", helmet_pig = "CHARACTER_HELMET_PIG", green = "CHARACTER_GREEN", yellow = "CHARACTER_YELLOW"}
function Menu.BirdName(bird: string): string return Words[NAMES[bird]] or bird end
-- the two storeys of the tree (Camera_Character01, 02)
local TREE = {{"red", "black", "pink", "big_red", "king_pig", "blue"}, {"moustache_pig", "white", "orange", "helmet_pig", "yellow", "green"}}
local EPISODES = {{"ep_1", "logo_seedway"}, {"episode_goat_year", "logo_rocky"}, {"episode_christmas", "logo_snow"}, {"ep_3", "logo_air"}, {"ep_4", "logo_stunt"}} -- in the order of the map
local ORDER = {1, 2, 5, 3, 4} -- which episode of Progress they are
local KINDS = {SPDW = "logo_seedway", OFFR = "logo_rocky", FLYN = "logo_air", STNT = "logo_stunt", SNOW = "logo_snow"}
local EVENT = {RACE = "events_race", TIME_ATTACK = "events_timeattack", SEED_RUSH = "events_fruit", VERSUS = "events_vs", SLALOM = "events_slalom"}
local SPOT = {RACE = {-0.26577, -0.24988}, TIME_ATTACK = {0.26577, -0.24988}, SEED_RUSH = {0.26577, -0.00012}, VERSUS = {-0.26577, -0.00012}} -- the champion hangs in the middle
local PLATE = {[0] = "topbar_kartplate_bronze", "topbar_kartplate_silver", "topbar_kartplate_gold", "topbar_kartplate_gold", "topbar_kartplate_gold", "topbar_kartplate_bronze"}
local READY = {true, true, true, true, true} -- episodes whose tracks are in Roblox

local function clockText(s: number): string return string.format("%d:%02d", s // 60, s % 60) end

-- deps: props, models, ask(op, ...) -> worked, answer, state, time; race(info) starts a race
function Menu.new(gui: ScreenGui, deps)
	local root = Instance.new("Frame")
	root.Name, root.BackgroundTransparency, root.Size, root.ZIndex, root.Visible = "Menu", 1, UDim2.fromScale(1, 1), 30, false
	root.Parent = gui
	local self = setmetatable({root = root, deps = deps, screens = {}, e = 1, t = 1, i = 1, difficulty = 1, scene = MenuScene.new(deps.props, deps.models), offset = 0, message = 0, scroll = 0, column = 0.4}, Menu)
	self.notes = Notes.new(gui, 60)
	self.fx = UiFx.new(root, 12) -- over the top bar and the panels
	-- ours: short messages stand on a strip of paper in the middle, so that they can be read over anything
	local strip = Ui.Sprite(gui, "no_funds_box")
	strip.ScaleType, strip.SliceCenter, strip.ZIndex, strip.Visible = Enum.ScaleType.Slice, Rect.new(60, 40, 330, 100), 70, false
	self.strip = strip
	self.toast = Ui.Text(strip, Color3.fromHex("323232"), nil, nil, "regular", true)
	DisconnectedFeatures.show = function(text) self:Say(text) end
	self:topBar()
	-- the map follows the finger
	local held
	UserInputService.InputBegan:Connect(function(i)
		if self.name == "episodes" and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then held, self.dragged = {x = i.Position.X, from = i.Position.X}, false end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if not held or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch) then return end
		if math.abs(i.Position.X - held.from) > 12 then self.dragged = true end
		if self.dragged then
			self.goal = nil
			self.scroll -= (i.Position.X - held.x) / math.max(root.AbsoluteSize.Y, 1)
		end
		held.x = i.Position.X
	end)
	UserInputService.InputEnded:Connect(function(i)
		if held and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			held = nil
			task.delay(0.05, function() self.dragged = false end)
		end
	end)
	return self
end

function Menu:Say(text: string) self.words, self.message = text, 2 end
-- ours: how far something at the height of the top bar has to go down to be clear of Roblox's own buttons; half: half its height
function Menu:Below(H: number, half: number): number return math.max(GuiService.TopbarInset.Max.Y / H + 0.008 + half - (0.5 - 0.4204), 0) end
function Menu:now(): number return os.time() + self.offset end
-- asks the server; gives whether it worked and its answer
function Menu:Ask(op: string, ...)
	local worked, answer, state, time = self.deps.ask(op, ...)
	if state then self.state = state end
	if time then self.offset = time - os.time() end
	self:Refresh()
	return worked, answer
end

-- ---- top bar
function Menu:topBar()
	local s = Screen.new(self.root, "top", nil, "^text#5$")
	self.bar = s
	s.frame.ZIndex = 10
	s.el["text#4"].spec.c2 = 0x955f0f
	-- ours: the full cakes 0.029 high; the original has 0.045 there, which reaches over the edge of the board
	for i = 1, 5 do s:Add({id = "pip" .. i, s = "energy_pit_1", x = {-0.3133 + 0.04051 * (i - 1), 0.5}, y = -0.4204, w = 0.03574, h = 0.04444, z = 0.05}) end
	s:Add({id = "wait", text = "", x = {-0.2323, 0.5}, y = -0.372, k = 0.03, z = 0.04})
	-- the numbers start beside their pictures (UpdateWalletPosition)
	for _, id in {"text", "text#2"} do
		local q = table.clone(s.el[id].spec)
		q.x, q.align = {0.16675, -0.5}, 0
		s.el[id].spec = q
		s:Set(id, {fit = 0.13})
	end
	s:Set("text#3", {fit = 0.225})
	s:Click("topbar_currency_board", {"screw", "topbar_currency_coin", "topbar_currency_gem", "text", "text#2"}, function() self:Shop() end)
	s.el.topbar_currency_board.reach = 0.0715 -- the cart beside the board opens the shop, too
	s:Click("topbar_energy_button", {"character_red", "pip1", "pip2", "pip3", "pip4", "pip5"}, function() self:RefillNote() end)
end
function Menu:refreshBar()
	local s, st = self.bar, self.state
	local id = self.shownKart or self:kart()
	local full = {Progress.Energy(st, st.bird, self:now())}
	s:Set("text", {text = tostring(st.coins)})
	s:Set("text#2", {text = tostring(st.gems)})
	s:Set("character_red", {s = "character_" .. st.bird})
	for i = 1, 5 do s:Set("pip" .. i, if i <= full[1] then {s = "energy_pit_1", w = 0.0234, h = 0.029, dy = -0.0025} else {s = "energy_pit_2", w = 0.0288, h = 0.0366, dy = -0.0025}) end
	s:Set("wait", {text = if full[2] then clockText(full[2]) else ""})
	-- a cake that is eaten or comes back, coins and gems that arrive (CTopBarRender::UpdateEnergy, UpdateWallet)
	if s.frame.Visible and s.el.pip1.px then
		local was = self.seenBar
		if was and was.bird == st.bird and self.name ~= "showroom" and self.name ~= "multi" and was.cakes ~= full[1] then
			local gone = full[1] < was.cakes
			for i = math.min(was.cakes, full[1]) + 1, math.max(was.cakes, full[1]) do self.fx:Play(if gone then "fe_fx/energypit_depletion" else "fe_fx/energypit_refilled", s.el["pip" .. i].px, s.el["pip" .. i].py) end
			Sound.Ui(if gone then "drop_point" else "recharge")
		end
		if was and st.coins > was.coins then self.fx:Play("fe_fx/gold_added", s.el.topbar_currency_coin.px, s.el.topbar_currency_coin.py) Sound.Ui("coins") end
		if was and st.gems > was.gems then self.fx:Play("fe_fx/diamonds_added", s.el.topbar_currency_gem.px, s.el.topbar_currency_gem.py) Sound.Ui("gems") end
		self.seenBar = {bird = st.bird, cakes = full[1], coins = st.coins, gems = st.gems}
	end
	for _, q in {"^topbar_energy", "^character", "^pip", "^wait"} do s:Show(q, Progress.Cupcakes and self.name ~= "showroom" and self.name ~= "multi") end
	s:Show("kartplate", id ~= nil)
	s:Show("statistics", id ~= nil)
	s:Show("^logo", id ~= nil)
	s:Show("^text#[34]", id ~= nil)
	if id then
		local k = Progress.Karts[id]
		for _, p in {"topbar_kartplate_bronze", "topbar_kartplate_bronze#2"} do s:Set(p, {s = PLATE[k.Tier]}) end
		-- the name of the world keeps its shape: as large as fits into 1.5 x 1 halves of the plate, over its left end (CTopBarRender::UpdateKart, UpdateKartPosition)
		local logo, half = KINDS[Progress.TypeOf(id)], s.el.topbar_kartplate_bronze.spec
		local w, h = Ui.Size(logo)
		local fit = math.min(1.5 * half.w / w, half.h / h)
		s:Set("logo_seedway", {s = logo, w = w * fit, h = h * fit, x = half.x - 0.3 * w * fit})
		s:Set("text#3", {text = (Words[k.Name] or k.Name) .. " L" .. (if k.Tier < 4 then k.Tier + 1 else 1)})
		s:Set("text#4", {text = Progress.KartCC(st, id) .. "cc"})
	end
end

-- ---- helpers
function Menu:kind(): string return P.Episodes[self.e].Karts end
function Menu:kart(): string? return self.state.current[self:kind()] end
function Menu:showKart(id: string?)
	local k = id and Progress.Karts[id]
	if k then self.scene:Kart(k.Model, if self.name == "showroom" or self.name == "multi" then nil else self.state.bird) end
end
function Menu:make(name: string, layout: string, only: string?, skip: string?)
	local s = Screen.new(self.root, layout, only, skip)
	s.frame.ZIndex, s.frame.Visible = 5, false
	self.screens[name] = s
	return s
end

local function within(list: {string}): (string) -> boolean
	return function(id) return table.find(list, id) ~= nil end
end

local BUILD, ENTER = {}, {}
local MULTI = "Buy your first kart to unlock Multiplayer!" -- after GAMEMODE_UNLOCK_LOCAL_MULTIPLAYER

-- ---- start screen
function BUILD.landing(self)
	local s = self:make("landing", "landing")
	for _, e in s.list do if not within({"logo", "button_play", "button_round#2", "ico_options"})(e.id) then e.show = false end end
	s:Click("button_play", nil, function() self:Go("episodes") end)
	-- our choice: the blue button of Party Mode says "Multiplayer" (where the original has "Early Bird"); locked until the first kart is bought
	s:Add({id = "multi", s = "button_party_blank", x = 0.17, y = 0.15, w = 0.30317, h = 0.25031, z = 0.1}, 300)
	s:Add({id = "multitext", text = Words.QUICK_RACE_MATCHMAKING_TITLE, x = 0.1642, y = 0.0765, k = 0.046, font = 2, c = 0xffffff, rot = 1.8, z = 0.09}, 302)
	s:Set("multitext", {fit = 0.2})
	s:Add({id = "multilock", s = "lock", x = 0.1665, y = 0.172, w = 0.165, h = 0.1198, z = 0.09, off = true}, 304)
	s:Add({id = "multipaper", s = "no_funds_box", x = 0.17, y = 0.335, w = 0.37, h = 0.105, z = 0.09, off = true}, 305)
	s:Add({id = "multiwhy", text = (string.gsub(MULTI, " to unlock", "\nto unlock")), x = 0.17, y = 0.334, k = 0.036, font = 2, c = 0x323232, z = 0.09, off = true}, 306)
	s:Set("multiwhy", {fit = 0.32})
	s:Click("multi", {"multitext", "multilock"}, function()
		if next(self.state.karts) == nil then Sound.Ui("locked") self:Say(MULTI) else self.deps.party() end
	end)
	s:Click("button_round#2", {"ico_options"}, function() self:Options() end)
	return s
end
function ENTER.landing(self)
	-- two buttons side by side (CXGSFE_LandingScreen::PositionMainButtons); the original shows the second one only once the first kart is bought
	local s, open = self.screens.landing, self.state ~= nil and next(self.state.karts) ~= nil
	s:Set("multi", {c = if open then 0xffffff else 0x8c8c8c})
	s:Set("multitext", {c = if open then 0xffffff else 0xb4b4b4})
	s:Set("multilock", {show = not open})
	s:Set("multiwhy", {show = not open})
	s:Set("multipaper", {show = not open})
	s:Set("button_play", {x = -0.17})
	self.scene:Look("Landing", self.view and 0.9 or nil) end

-- ---- map
function BUILD.episodes(self)
	local s = self:make("episodes", "episodes")
	for _, e in s.list do
		local off = e.spec.off or e.id == "none" or e.id == "leaves_crown"
		e.show = not off
		if e.id == "buttons_cake" or e.id == "WEEKLY_TOURNAMENT_LINEBREAK" then e.show = false end -- the weekly tournament is left out (our choice)
		if within({"arrow_back", "arrow_small_white", "arrow_small_white#2", "button_round", "icon_agregate_leaderboard", "buttons_jenga", "ep_jenga", "buttons_cake", "WEEKLY_TOURNAMENT_LINEBREAK", "buttons_daily", "DAILY_EVENT_BUTTON"})(e.id) or off then continue end
		local x = e.spec.x
		local at = x[1] + x[2] * 16 / 9
		e.column = math.clamp(math.round((at + 0.62913) / 0.40933) + 1, 1, 5)
	end
	-- we want the plain pictures of Rocky Road and Sub Zero (ep_2, ep_5, both in 1.8.7) instead of the festive ones
	for c, pic in {[2] = "ep_2", [3] = "ep_5"} do s:Set(EPISODES[c][1], {s = pic, w = 0.25976}) end
	for _, id in {"goat_head", "GOAT_KART_EPISODE_SELECTION_HEADER", "CHRISTMAS", "christmas_stars", "episode_christmas_bal", "episode_christmas_bal#2", "episode_christmas_leaves", "episode_christmas_leaves#2"} do s:Set(id, {show = false}) end
	for c = 2, 5 do
		s:Add({id = "bar0" .. c, s = "progression_bar_empty", x = s.el[EPISODES[c][1]].spec.x, y = 0.20538, w = 0.19444, h = 0.04283, z = 0.0999, off = true}).column = c
		s:Add({id = "bar1" .. c, s = "progression_bar_full", x = s.el[EPISODES[c][1]].spec.x, y = 0.20538, w = 0.19444, h = 0.04283, z = 0.0998, off = true}).column = c
	end
	s.el.progression_bar_full.bar, s.el.progression_bar_full.id = 1, "bar11"
	s.el.bar11 = s.el.progression_bar_full
	for c, q in EPISODES do
		local parts = {} -- everything on a picture moves with it when it is pressed
		for _, e in s.list do if e.column == c and e.id ~= q[1] then table.insert(parts, e.id) end end
		s:Click(q[1], parts, function() if not self.dragged then self:Episode(ORDER[c]) end end)
	end
	s:Set("DAILY_EVENT_BUTTON", {fit = 0.27}) -- the words stay inside their button
	for id, x in {buttons_jenga = -0.19, ep_jenga = -0.19, buttons_daily = 0.19, DAILY_EVENT_BUTTON = 0.19} do s:Set(id, {x = x}) end -- two buttons instead of three: in the middle
	s:Click("arrow_back", nil, function() self:Go("landing") end)
	-- ours: beside the buttons below instead of half over a picture
	for id, x in {arrow_small_white = {0.25, -0.5}, ["arrow_small_white#2"] = {-0.1, 0.5}} do s.el[id].spec.x = x s:Set(id, {y = 0.385}) end
	s:Click("arrow_small_white", nil, function() self.goal = math.max((self.goal or self.scroll) - self.column, 0) end)
	s:Click("arrow_small_white#2", nil, function() self.goal = (self.goal or self.scroll) + self.column end)
	s:Click("button_round", {"icon_agregate_leaderboard"}, function() self:Leaders() end)
	s:Click("buttons_jenga", {"ep_jenga"}, function() self:Jenga() end)
	s:Click("buttons_daily", {"DAILY_EVENT_BUTTON"}, function() self:Daily() end)
	for _, id in {"arrow_small_white", "arrow_small_white#2", "button_round"} do -- in front of the pictures, and so are the places to press
		s.el[id].img.ZIndex = 801
		s.groups[id].button.ZIndex = 5000
	end
	s.el.icon_agregate_leaderboard.img.ZIndex = 802
	return s
end
local function share(st, e: number): number -- of the events of an episode that are done
	local done, all = 0, 0
	for t, tier in P.Episodes[e].Tiers do
		for i, ev in tier do
			if ev.Mode == "VERSUS" then continue end
			all += 1
			if Progress.Event(st, e, t, i).done then done += 1 end
		end
	end
	return done / math.max(all, 1)
end
function ENTER.episodes(self)
	self.scene:Look("Episode", 0.9)
	local s = self.screens.episodes
	for c = 1, 5 do
		local open, k = Progress.EpisodeOpen(self.state, ORDER[c]), share(self.state, ORDER[c])
		if c > 1 then
			local n = if c == 2 then "" else "#" .. c - 1
			s:Set("lock_0" .. n, {show = not open})
			s:Set("lock_1" .. n, {show = not open})
			s:Set("bar0" .. c, {show = open})
		end
		local full = s.el["bar1" .. c]
		full.part, full.show = k, open and k > 0
	end
	s:Set("text", {text = math.floor(share(self.state, 1) * 100) .. "%"})
	s.dirty = true
end
-- ---- stories and the first steps
local TALE = {black = "bomb", pink = "stella", blue = "blues", big_red = "terence", king_pig = "king", orange = "bubbles", yellow = "chuck", moustache_pig = "moustache", white = "matilda", green = "hal", helmet_pig = "corporal"}
function Menu:Tell(name: string, after: () -> ())
	if not Story.Has(name) then after() return end
	self.story = Story.new(self.root.Parent, name, function() self.story = nil after() end)
end
-- slideshow, two practice drives, a first race, slideshow, the first kart (CXGSFE_InGameScreen::HandleRaceEnd, CXGSFE_EpisodeSelectScreen)
local INTRO = {"eventdef_intro", "eventdef_intro_race2_time", "eventdef_intro_race3_race"}
function Menu:FirstSteps(): boolean
	local n = self.state.ftue
	if n > 4 then return false end
	self.e, self.t = 1, 1
	local function on()
		if n == 4 then self:Go("showroom") return end
		self:Go("loading")
		self.deps.race({file = INTRO[n], intro = n, kart = "kart_red_upgrade1", rider = "red"})
	end
	if n == 1 then self:Tell("ftuislideshow1", on) elseif n == 4 then self:Tell("ftuislideshow2", on) else on() end
	return true
end
-- the mechanic pig has something to say (CPassiveMsgMechanicPigInfo)
function Menu:PigSays(): string
	local st = self.state
	if not self:kart() then return Words.MECHANIC_INFO_FTUE_SHOWROOM_INTRO end
	local n = st.ftue
	if n == 5 then return Words.MECHANIC_INFO_FTUE_FIRST_EVENT
	elseif n >= 6 and n <= 8 then return Words["MECHANIC_INFO_FTUE_EVENTS_" .. math.random(3)]
	elseif n == 9 then return Words.MECHANIC_INFO_FTUE_BOSS_RACE_1
	elseif n == 10 then
		local now = Progress.Event(st, 1, 1, 5).stage
		if now == 1 then return Words.MECHANIC_INFO_FTUE_BOSS_RACE_2 elseif now == 2 then return Words.MECHANIC_INFO_FTUE_BOSS_RACE_3 end
	end
	local tracks, open = #P.Episodes[self.e].Tiers, Progress.EpisodeOpen(st, 2)
	while true do
		local k = math.random(32)
		local bad = (k == 19 and tracks ~= 3) or (k == 20 and tracks ~= 2) or (k == 9 and self.e == 3) or ((k == 6 or k == 7) and self.e == 4) or ((k == 6 or k == 21) and open)
		if not bad then return Words["MECHANIC_INFO_FTUE_DONE_" .. k] end
	end
end
function Menu:PigTalk(left: number)
	if not self.pig then
		self.pig = Screen.new(self.root, "note_speech", nil, "^button_cancel")
		self.pig.frame.ZIndex = 9
	end
	self.pig:Set("FTUE_SLINGSHOT_INTRO", {text = self:PigSays(), a = 1})
	self.pigLeft, self.pigTime = left, 0
	self.scene:Pig("talk", math.min(left, 4))
end

function Menu:Episode(e: number)
	if self.state.ftue <= 4 then
		if e == 1 then self:FirstSteps() else self:Say(Words.FTUE_REFUSE_EPISODE_ENTRY) end
		return
	end
	if not Progress.EpisodeOpen(self.state, e) then self:Say("Beat both champions of Seedway to open all episodes") return end
	if not READY[e] then self:Say("This episode comes with the next phase") return end
	self.e, self.t = e, 1
	for t = 1, #P.Episodes[e].Tiers do if Progress.TrackOpen(self.state, e, t) then self.t = t end end
	self:Go(if self:kart() then "garage" else "showroom")
end
-- ours: open to everybody (the original sold it); without a kart of its kind the first one of King Pig is lent
function Menu:Jenga()
	if self.busy then return end
	self.busy = true
	local worked = self:Ask("start", 6, 1, 1)
	self.busy = false
	if not worked then return end
	self:Go("loading")
	self.deps.race({file = P.Episodes[6].Tiers[1][1].File, e = 6, t = 1, i = 1, mode = "JENGA", jenga = true, stage = 0, kart = self.state.current.OFFR or "KNG1"})
end

-- ---- stats of a kart: used in the garage and the showroom
local ROWS = {"stat_0", "stat_0#2", "stat_0#3", "stat_0#4"}
local function panel(self, name: string)
	local s = Screen.new(self.root, "panel")
	s.frame.ZIndex, s.frame.Visible = 6, false
	for _, e in s.list do if string.find(e.id, "^stat_") or string.find(e.id, "^button_") or string.find(e.id, "^coin_big") or string.find(e.id, "^FREE") or string.find(e.id, "^arrow") or string.find(e.id, "^back") or e.text == "+" then e.show = false end end
	for row = 1, 4 do
		local base = s.el[ROWS[row]].spec
		for i = 1, 20 do s:Add({id = "pip" .. row .. "_" .. i, s = "stat_0", x = base.x + 0.017593 * (i - 1), y = base.y, w = base.w, h = base.h, z = 0.0899, off = true}) end
		local y = base.y
		s:Add({id = "plus" .. row, s = "button_0_a", x = -0.18373, y = y, w = 0.10291, h = 0.10012, z = 0.09, off = true, shade = true}, 500)
		s:Add({id = "sign" .. row, text = "+", x = -0.18373, y = y, k = 0.1, z = 0.09, off = true}, 504)
		s:Add({id = "buy" .. row, s = "button_0", x = -0.1206, y = y, w = 0.22806, h = 0.10012, z = 0.09, off = true, shade = true}, 510)
		s:Add({id = "coin" .. row, s = "coin_big", x = -0.1808, y = y, w = 0.05926, h = 0.05926, z = 0.09, off = true}, 514)
		s:Add({id = "price" .. row, text = "", x = -0.09, y = y, k = 0.06, z = 0.09, c = 0xffe580, off = true}, 516)
		s:Add({id = "done" .. row, s = "tick", x = -0.18373, y = y, w = 0.07, h = 0.0694, z = 0.09, off = true}, 500)
		s:Set("price" .. row, {fit = 0.13})
		s:Click("plus" .. row, {"sign" .. row}, function() self.picked = row self:Refresh() end)
		s:Click("buy" .. row, {"coin" .. row, "price" .. row}, function() self:Upgrade(row) end)
	end
	s:Set("text", {fit = 0.4})
	self.screens[name] = s
	return s
end
local SUFFIX = {"", "a", "b"}
function Menu:fillPanel(s, id: string, buttons: boolean, top: boolean)
	local k, st = Progress.Karts[id], self.state
	local own, max = st.karts[id], Progress.MaxLevel(id)
	s:Show("^kart_badge", top)
	s:Show("kartplate", top)
	s:Show("^logo", top)
	s:Show("^text$", top)
	s:Show("^text#2$", top)
	if top then
		s:Set("text", {text = Words[k.Name] or k.Name})
		s:Set("text#2", {text = Progress.KartCC(st, id) .. "cc"})
		s:Set("logo_seedway", {s = KINDS[Progress.TypeOf(id)]})
		for _, p in {"topbar_kartplate_bronze", "topbar_kartplate_bronze#2"} do s:Set(p, {s = PLATE[k.Tier]}) end
	end
	for row = 1, 4 do
		local base, up = k.Stats[row], if own then own.up[row] else 0
		for i = 1, 20 do
			s:Set("pip" .. row .. "_" .. i, {show = i <= base + max, s = (if i <= base + up then "stat_0" else "stat_2") .. SUFFIX[(i - 1) % 3 + 1]})
		end
		local price = own and Progress.UpgradePrice(st, id, row)
		local picked = self.picked == row
		s:Show("^plus" .. row, buttons and price ~= nil and not picked)
		s:Show("^sign" .. row, buttons and price ~= nil and not picked)
		for _, q in {"^buy", "^coin", "^price"} do s:Show(q .. row, buttons and price ~= nil and picked) end
		s:Set("price" .. row, {text = tostring(price or 0), c = if price and price > st.coins then Color3.fromHex("ff6a5a") else Color3.fromHex("ffe580")})
		s:Show("^done" .. row, buttons and own ~= nil and price == nil and max > 0)
	end
end
function Menu:Upgrade(row: number)
	local id = if self.name == "multi" then self.shownKart else self:kart()
	local price = id and Progress.UpgradePrice(self.state, id, row)
	if not price then return end
	if self.state.coins < price then self:Funds() return end
	if self.busy then return end
	self.busy = true
	local worked, turned = self:Ask("upgrade", id, row)
	self.busy = false
	self.picked = nil
	if worked then
		Sound.Ui(if turned then "upgrade_kart" else "upgrade_part")
		self.scene:Fx(if turned and Progress.MaxLevel(turned) == 0 then "kartmaxlevelup" else "kartupgrade")
		Sound.Play(`ABY_voice_{self.state.bird}_upgrade`)
		local stats = if self.name == "multi" then self.screens.multistats else self.screens.stats
		local p = stats and stats.el["pip" .. row .. "_" .. Progress.Karts[id].Stats[row] + (if self.state.karts[id] then self.state.karts[id].up[row] else 0)]
		if p and p.px then self.fx:Play("fe_fx/statsupgrade_activated", p.px, p.py) end
	end
	if worked and turned then -- the kart has become the next one
		if self.name == "multi" then
			self.shownKart, self.row = turned, Progress.Showroom(self.state, Progress.TypeOf(turned))
			self.at = table.find(self.row, turned) or 1
		end
		self:showKart(turned)
		local last = Progress.MaxLevel(turned) == 0
		self.notes:Open(if last then "maxed" else "levelup", {set = {character_red = {show = false}}, click = {button_confirm = function() end}})
	end
	self:Refresh()
end

-- ---- garage
function BUILD.garage(self)
	local s = self:make("garage", "garage")
	for _, e in s.list do e.show = false end
	s:Set("arrow_back", {show = true})
	for _, id in {"button_1", "button_ffwd", "arrow_bird", "arrow_kart"} do s:Set(id, {show = true}) end
	s:Click("arrow_back", nil, function() if self.tree then self:Tree(nil) else self:Go("episodes") end end)
	s:Click("button_1", {"button_ffwd"}, function() self:Go("tracks") end)
	s:Click("arrow_bird", nil, function() self:Tree(self:storey()) end)
	s:Click("arrow_kart", nil, function() self:Go("showroom") end)
	-- ours: one points down and the other up, so at the same height their plates and pictures looked shifted
	s:Set("arrow_kart", {y = 0.4085})
	s:Set("arrow_bird", {y = 0.3835})
	for _, id in {"back_up", "back_down"} do -- ours: in the corner below, clear of the birds and their cards
		s:Set(id, {y = 0.35})
		s.el[id].spec.x = {-0.1, 0.5}
	end
	s:Click("back_up", nil, function() self:Tree(2) end)
	s:Click("back_down", nil, function() self:Tree(1) end)
	panel(self, "stats")
	self.boards = {}
	return s
end
function Menu:storey(): number return if table.find(TREE[2], self.state.bird) then 2 else 1 end
-- the karts of a world, before the player turns to them
local function karts(self, row: {string})
	local list = {}
	for _, id in row do table.insert(list, self.deps.props:FindFirstChild(Progress.Karts[id].Model)) end
	Loader.Soon(list)
end
function ENTER.garage(self)
	karts(self, Progress.Showroom(self.state, self:kind()))
	self.tree, self.picked, self.shownKart = nil, nil, nil
	self.scene:Birds((function() local l = {} for b in self.state.birds do table.insert(l, {b, (Progress.Energy(self.state, b, self:now()))}) end return l end)())
	self.scene:Look("Kart", 0.9) -- first: on the way up from the showroom the kart changes below
	self.scene.turn = false
	self:showKart(self:kart())
	self:garageParts()
	Sound.Ui("upgrades_up")
	if not Progress.Cupcakes then return end -- the rest is about birds without cupcakes
	if self.state.ftue == 11 then -- the first champion is beaten: Red is tired, Stella takes over (notes 33 and 34)
		self.notes:Open("forcebird", {click = {button_confirm = function()
			task.spawn(function()
				self:Ask("tired")
				if self.name ~= "garage" then return end
				self:Tree(1)
				if self.guide then self.guide:Destroy() end
				self.guide = Screen.new(self.root, "note_birdselect", nil, "^button_cancel")
				self.guide.frame.ZIndex = 8
			end)
		end}})
		return
	end
	-- somebody who had no cake left has all of them again (CXGSFE_GarageScreen::Process, note 22)
	for _, storey in {1, 2} do
		for _, b in TREE[storey] do
			local e = self.state.energy[b]
			if b == self.state.bird or not self.state.birds[b] or not e or e.n > 0 or Progress.Energy(self.state, b, self:now()) < P.Energy.Max then continue end
			task.spawn(function() self:Ask("woken", b) end)
			self.notes:Open("birdfull", {set = {text = {text = string.format(Words.NOTIFICATION_CHARACTER_ENERGY_FULL_MESSAGE, Menu.BirdName(b))}, ["button_cancel#3"] = {show = true}},
				click = {button_confirm = function() self:Tree(storey) end, ["button_cancel#3"] = function() end}})
			return
		end
	end
	if Progress.Energy(self.state, self.state.bird, self:now()) < 1 then self:RefillNote() end
end
function Menu:garageParts()
	local s, tree = self.screens.garage, self.tree
	for _, id in {"button_1", "button_ffwd", "arrow_bird", "arrow_kart"} do s:Set(id, {show = not tree}) end
	s:Set("back_up", {show = tree == 1})
	s:Set("back_down", {show = tree == 2})
	self.screens.stats:Visible(not tree)
	for _, b in self.boards do b:Destroy() end
	self.boards = {}
	if tree then
		for _, bird in TREE[tree] do
			if not self.state.birds[bird] then continue end
			local b = Screen.new(self.root, "board")
			b.frame.ZIndex, b.bird = 6, bird
			b:Set("trigger_red", {s = "trigger_" .. bird})
			b:Set("KART_RED", {text = Menu.BirdName(bird), fit = 0.15})
			b:Set("READY", {fit = 0.15})
			b:Click("no_funds_box", {"trigger_red", "KART_RED", "READY"}, function() self:Pick(bird) end)
			b:Click("button_confirm", nil, function() self:Tree(nil) end)
			table.insert(self.boards, b)
		end
	end
end
function Menu:Tree(storey: number?)
	if (storey == nil) ~= (self.tree == nil) then Sound.Ui(if storey then "upgrades_down" else "upgrades_up") end -- the panel leaves and comes
	self.tree = storey
	self.scene:Look(if storey then "Character0" .. storey else "Kart", 0.9)
	self:garageParts()
	if not storey then self:showKart(self:kart()) end
end
function Menu:Pick(bird: string)
	if self.state.bird ~= bird then
		Sound.Ui("character_select_whoosh")
		Sound.Play(`ABY_voice_{bird}_select`)
		self:Ask("bird", bird)
	end
	if Progress.Energy(self.state, bird, self:now()) < 1 then self:RefillNote() end
end

-- ---- showroom
function BUILD.showroom(self)
	local s = self:make("showroom", "showroom")
	for _, e in s.list do e.show = false end
	for _, id in {"back_up", "arrow_small_white", "arrow_small_white#2", "text"} do s:Set(id, {show = true}) end
	local function shift(id, dx, dy) s:Set(id, {x = 0.24 + dx, y = 0.41 + dy}) end
	shift("button_0_green", 0, 0)
	shift("currency_coins", -0.04624, -0.03504)
	shift("text#2", 0.02797, -0.03504)
	shift("IAP_BUY_KART", 0, 0.01629)
	s:Set("text#2", {fit = 0.13})
	s:Click("back_up", nil, function() self:Go(if self:kart() then "garage" else "episodes") end)
	s:Click("arrow_small_white", nil, function() self:Turn(-1) end)
	s:Click("arrow_small_white#2", nil, function() self:Turn(1) end)
	s:Click("button_0_green", {"currency_coins", "text#2", "IAP_BUY_KART"}, function() self:Buy() end)
	s:Click("button_confirm", nil, function()
		self:Ask("kart", self.shownKart)
		self:Go("garage")
	end)
	panel(self, "info")
	return s
end
function ENTER.showroom(self)
	if self.state.ftue == 4 then self:PigTalk(8) end
	self.scene:Look("Showroom")
	self.scene.turn = true
	self.row = Progress.Showroom(self.state, self:kind())
	karts(self, self.row)
	self.at = math.max(table.find(self.row, self:kart() or "") or 1, 1)
	self:Turn(0)
end
function Menu:Turn(by: number)
	self.at = (self.at - 1 + by) % #self.row + 1
	self.shownKart = self.row[self.at]
	Sound.Ui("kart_podium_down") -- the platform goes down and brings the next one up
	task.delay(0.25, function() if self.name == "showroom" or self.name == "multi" then Sound.Ui("kart_podium_up") end end)
	self:showKart(self.shownKart)
	self:Refresh()
end
function Menu:Buy()
	local id = self.shownKart
	local price, currency = Progress.KartPrice(id)
	if currency ~= "COINS" and currency ~= "GEMS" then self:Telepod() return end
	if self.state[if currency == "GEMS" then "gems" else "coins"] < price then self:Funds() return end
	if self.busy then return end
	self.busy = true
	local worked = self:Ask("buyKart", id)
	self.busy = false
	if worked then
		Sound.Ui("purchase_kart")
		Sound.Play(`ABY_voice_{self.state.bird}_upgrade`)
		if self.name == "multi" then self:Refresh() else self:Go("garage") end
	end
end

-- ---- the garage of Multiplayer (our choice): the showroom, the upgrades and the choice of the kart on one screen, for all five worlds. It works on the same
-- karts, coins and gems as the rest of the game. The pictures of the worlds are those of the map.
local WORLDS = {{1, "ep_1"}, {2, "ep_2"}, {5, "ep_5"}, {3, "ep_3"}, {4, "ep_4"}} -- in the order of the map: which episode of Progress, its picture
function BUILD.multi(self)
	local s = self:make("multi", "showroom")
	for _, e in s.list do e.show = false end
	for _, id in {"arrow_small_white", "arrow_small_white#2", "text"} do s:Set(id, {show = true}) end
	s:Set("text", {y = 0.3})
	s:Click("arrow_small_white", nil, function() self:Turn(-1) end)
	s:Click("arrow_small_white#2", nil, function() self:Turn(1) end)
	s:Add({id = "arrow_back", s = "arrow_back", x = {0.0944, -0.5}, y = 0.4125, w = 0.15169, h = 0.13802, z = 0.1}, 60)
	s:Click("arrow_back", nil, function() self.deps.party() end)
	for i, q in WORLDS do
		s:Add({id = "world" .. i, s = q[2], x = -0.33 + (i - 1) * 0.0885, y = 0.395, w = 0.0744, h = 0.172, z = 0.09}, 40 + i * 4)
		s:Add({id = "worldlock" .. i, s = "lock", x = -0.33 + (i - 1) * 0.0885, y = 0.42, w = 0.072, h = 0.0523, z = 0.09, off = true}, 42 + i * 4)
		s:Click("world" .. i, {"worldlock" .. i}, function() self:World(i) end)
	end
	-- buy it, equip it, or it is equipped
	s:Add({id = "do", s = "button_0_green", x = 0.24, y = 0.41, w = 0.2525, h = 0.1515, z = 0.09, shade = true}, 80)
	s:Add({id = "dotext", text = "", x = 0.24, y = 0.41, k = 0.056, z = 0.08}, 84)
	s:Add({id = "docoin", s = "currency_coins", x = 0.18, y = 0.38, w = 0.0373, h = 0.04167, z = 0.08, off = true}, 84)
	s:Add({id = "doprice", text = "", x = 0.265, y = 0.38, k = 0.04815, z = 0.08, off = true}, 84)
	s:Add({id = "on", s = "tick", x = 0.142, y = 0.41, w = 0.06, h = 0.0595, z = 0.08, off = true}, 84)
	s:Add({id = "ontext", text = "Equipped", x = 0.284, y = 0.41, k = 0.056, z = 0.08, off = true}, 84)
	s:Set("ontext", {fit = 0.21})
	s:Set("doprice", {fit = 0.13})
	s:Click("do", {"dotext", "docoin", "doprice"}, function()
		local id = self.shownKart
		if not id then return end
		if not self.state.karts[id] then self:Buy()
		elseif self.state.current[Progress.TypeOf(id)] ~= id then
			self:Ask("kart", id)
			Sound.Play(`ABY_voice_{self.state.bird}_select`)
		end
	end)
	panel(self, "multistats")
	return s
end
function ENTER.multi(self)
	self.picked = nil
	self.scene:Look("Showroom")
	self.scene.turn = true
	local i = self.world or 1
	if not Progress.EpisodeOpen(self.state, WORLDS[i][1]) then i = 1 end
	self:World(i)
end
function Menu:World(i: number)
	local e = WORLDS[i][1]
	if not Progress.EpisodeOpen(self.state, e) then
		Sound.Ui("locked")
		self:Say("Beat the last champion of Seedway to unlock this world!")
		return
	end
	self.world, self.picked = i, nil
	local kind = P.Episodes[e].Karts
	self.row = Progress.Showroom(self.state, kind)
	karts(self, self.row)
	self.at = table.find(self.row, self.state.current[kind] or "") or 1
	self:Turn(0)
end
function Menu:refreshMulti()
	local s, id, st = self.screens.multi, self.shownKart, self.state
	local own = st.karts[id] ~= nil
	local on = own and st.current[Progress.TypeOf(id)] == id
	self:fillPanel(self.screens.multistats, id, true, false)
	s:Set("text", {text = self.at .. "/" .. #self.row})
	for i, q in WORLDS do
		local open, chosen = Progress.EpisodeOpen(st, q[1]), i == self.world
		s:Set("world" .. i, {grow = if chosen then 1.12 else 0.94, c = if chosen then 0xffffff elseif open then 0xa8a8a8 else 0x5c5c5c})
		s:Set("worldlock" .. i, {show = not open})
	end
	local price, currency = Progress.KartPrice(id)
	local sold = currency == "COINS" or currency == "GEMS"
	s:Set("do", {show = not on})
	s:Set("dotext", {text = if own then "Equip" else Words.IAP_BUY_KART, y = if own then 0.41 else 0.43, fit = 0.19})
	s:Set("on", {show = on})
	s:Set("ontext", {show = on})
	s:Set("docoin", {show = not own and sold, s = if currency == "GEMS" then "currency_gems" else "currency_coins", w = if currency == "GEMS" then 0.02604 else 0.0373})
	s:Set("doprice", {show = not own, text = if sold then tostring(price) else "-", x = if sold then 0.265 else 0.24, c = if sold and price > st[if currency == "GEMS" then "gems" else "coins"] then 0xff6a5a else 0xffffff})
end

-- ---- event board
function BUILD.tracks(self)
	local s = self:make("tracks", "tracks")
	for _, e in s.list do e.show = false end
	local drop = -0.3028 -- the info board is recorded where it waits below the screen
	for _, id in {"title_board", "MODE_INTRO", "info_board", "text#2", "text#3", "TRACKSELECT_EASY", "difficulty_bar_0_easy", "currency_coins", "text#5", "info_board_container", "info_board_container#2"} do
		s:Set(id, {dy = drop, show = true})
	end
	for _, id in {"title_board", "MODE_INTRO"} do s:Set(id, {dy = drop - 0.038}) end -- ours: the name stands on the part of its board that shows above the paper
	s.el["text#3"].spec.c2 = 0x929292
	s:Set("text", {fit = 0.85})
	s:Set("TRACKSELECT_EASY", {show = false})
	s:Set("difficulty_bar_0_easy", {show = false})
	s:Set("MODE_INTRO", {fit = 0.172})
	s:Set("arrow_back", {show = true})
	for _, id in {"arrow_back", "button_1", "go"} do s.el[id].fixed = true end
	s:Set("title_board#2", {show = true})
	s:Set("TRACKSELECT_TRACK_1", {show = true})
	s:Click("arrow_back", nil, function() self:Go("garage") end)
	s:Click("arrow_small_white", nil, function() self:Track(self.t - 1) end)
	s:Click("arrow_small_white#2", nil, function() self:Track(self.t + 1) end)
	s:Click("button_1", {"go"}, function() self:Race() end)
	-- the three challenges of an event that is finished take the place of its description
	for _, q in require(script.Parent.Data.Layouts).boardchallenges do
		local c = table.clone(q)
		c.off, c.z = true, if q.s == "tick" then 0.085 else 0.09
		s:Add(c, if q.s == "tick" then 382 else 381)
		s:Set(c.id, {dy = drop})
		if c.t then c.wrap = nil s:Set(c.id, {fit = 0.355}) end
	end
	-- the buttons of the events: 1 to 4 in the corners, 5 the champion
	for n = 1, 5 do
		local boss = n == 5
		local w, h = if boss then 0.27307 else 0.21845, if boss then 0.25031 else 0.20025
		s:Add({id = "ev" .. n, s = "button", x = 0, y = 0, w = w, h = h, z = 0.1, off = true}, 300 + n * 10)
		s:Add({id = "pic" .. n, s = "events_race", x = 0, y = 0, w = if boss then 0.255 else 0.23939, h = if boss then 0.255 else 0.21944, z = 0.1, off = true}, 302 + n * 10)
		s:Add({id = "bar" .. n, s = "progressionbar_0", x = 0, y = 0, w = if boss then 0.27222 else 0.21759, h = if boss then 0.05996 else 0.04793, z = 0.1, off = true}, 304 + n * 10)
		s:Add({id = "fill" .. n, s = "progressionbar_1", x = 0, y = 0, w = if boss then 0.27222 else 0.21759, h = if boss then 0.05996 else 0.04793, z = 0.1, off = true}, 306 + n * 10)
		if not boss then -- the round of its challenges
			s:Add({id = "round" .. n, s = "challenges_counter", x = 0, y = 0, w = 0.10213, h = 0.05, z = 0.1, off = true}, 306 + n * 10)
			for d = 1, 3 do s:Add({id = "round" .. n .. d, text = "0", x = 0, y = 0, k = 0.0412, font = 2, c = 0x323232, z = 0.1, off = true}, 307 + n * 10) end
		end
		s:Add({id = "lock" .. n, s = "lock", x = 0, y = 0, w = 0.13, h = 0.0944, z = 0.1, off = true}, 308 + n * 10)
		s:Click("ev" .. n, {"pic" .. n, "bar" .. n, "fill" .. n, "lock" .. n}, function()
			if Progress.EventLocked(self.state, self.e, self.t, n) then
				if self.state.ftue >= 10 then -- what the champion is waiting for
					local names = {}
					for _, i in Progress.BossNeeds(self.state, self.e, self.t) do table.insert(names, ({RACE = Words.MODE_RACE, TIME_ATTACK = Words.MODE_TIME_ATTACK, SEED_RUSH = Words.MODE_FRUIT_RUSH, VERSUS = Words.MODE_VERSUS})[P.Episodes[self.e].Tiers[self.t][i].Mode]) end
					Sound.Ui("locked")
					self:Say(string.format(Words.UNLOCK_EVENT_NO_BOSS, table.concat(names, ", ")))
				end
				return
			end
			local ev = P.Episodes[self.e].Tiers[self.t][n]
			if Progress.IsBoss(ev) and Progress.Event(self.state, self.e, self.t, n).done then return end -- a champion who has joined is not raced again
			self.i = n
			self:Refresh()
		end)
	end
	for d, word in {"TRACKSELECT_EASY", "TRACKSELECT_MEDIUM", "TRACKSELECT_HARD"} do
		local y = 0.71339 + drop + (d - 2) * 0.064
		s:Add({id = "diff" .. d, s = "difficulty_off", x = -0.1248, y = y, w = 0.18293, h = 0.06007, z = 0.09, off = true}, 380 + d * 2)
		s:Add({id = "diffname" .. d, t = word, x = -0.1248, y = y, k = 0.04722, z = 0.09, off = true}, 381 + d * 2)
		s:Click("diff" .. d, {"diffname" .. d}, function() self.difficulty = d self:Refresh() end)
	end
	-- a track that is not open: ours: what waits there, a lock, and what has to be done (the original only has the last line)
	for n = 1, 5 do s:Add({id = "later" .. n, s = "events_race", x = (n - 3) * 0.172, y = -0.185, w = 0.158, h = 0.1448, z = 0.095, a = 0.55, off = true}, 600 + n) end
	s:Add({id = "laterlock", s = "lock", x = 0, y = -0.115, w = 0.125, h = 0.0908, z = 0.095, off = true}, 610)
	s:Add({id = "laterwhy", text = "", x = 0, y = -0.03, k = 0.052, font = 2, c = 0x323232, z = 0.095, off = true}, 612)
	s:Set("laterwhy", {fit = 0.84})
	s:Set("text", {y = 0.036, fit = 0.7})
	for _, id in {"arrow_small_white", "arrow_small_white#2"} do s.el[id].img.ZIndex = 640 end -- in front of that paper
	return s
end
function ENTER.tracks(self)
	if not Progress.TrackOpen(self.state, self.e, self.t) then self.t = 1 end
	self.scene:Look("Track0" .. self.t, 0.9)
	self:Track(self.t)
end
function Menu:Track(t: number)
	local n = #P.Episodes[self.e].Tiers
	self.t = math.clamp(t, 1, n)
	self.scene:Look("Track0" .. self.t, 0.6)
	-- the first event that is not done
	self.i = 1
	for i, ev in P.Episodes[self.e].Tiers[self.t] do
		if self.state.ftue < 10 and self.e == 1 and t == 1 then self.i = math.clamp(self.state.ftue - 4, 1, 5) break end -- the one that is new
		if ev.Mode ~= "VERSUS" and not Progress.Event(self.state, self.e, self.t, i).done then self.i = i break end
	end
	self:Refresh()
end
local function eventDef(self, i: number)
	local name = Progress.File(self.state, self.e, self.t, i)
	local m = script.Parent.Data.Events:FindFirstChild(name)
	return m and require(m), name
end
Menu.EventDef = eventDef
function Menu:refreshTracks()
	local s, st = self.screens.tracks, self.state
	local tier, open = P.Episodes[self.e].Tiers[self.t], Progress.TrackOpen(st, self.e, self.t)
	s:Set("arrow_small_white", {show = self.t > 1})
	s:Set("arrow_small_white#2", {show = self.t < #P.Episodes[self.e].Tiers})
	s:Set("TRACKSELECT_TRACK_1", {text = Words["TRACKSELECT_TRACK_" .. self.t] or "Track " .. self.t})
	s:Set("track_locked", {show = not open})
	s:Set("text", {show = not open, text = Words.TELEPOD_UNLOCK_COMPLETE_PREVIOUS})
	s:Set("laterlock", {show = not open})
	s:Set("laterwhy", {show = not open})
	if not open then
		local who = nil
		for _, ev in P.Episodes[self.e].Tiers[self.t - 1] or {} do if Progress.IsBoss(ev) and ev.Bird then who = Menu.BirdName(ev.Bird) end end
		s:Set("laterwhy", {text = "Beat " .. (who or "the champion") .. " on Track " .. self.t - 1 .. " to unlock this track!"})
	end
	for n = 1, 5 do
		local ev = tier[n]
		s:Set("later" .. n, {show = not open and ev ~= nil})
		if ev and not open then -- the champion in the middle
			local champion = Progress.IsBoss(ev)
			s:Set("later" .. n, {x = (if champion then 0 elseif n <= 2 then n - 3 else n - 2) * 0.172, s = if ev.Mode == "SLALOM" then "events_slalom" elseif champion then "common/character_" .. ev.Bird else EVENT[ev.Mode], w = if champion then 0.185 else 0.158, h = if champion then 0.185 else 0.1448, y = if champion then -0.2 else -0.185, a = if champion then 0.8 else 0.55})
		end
		local boss = ev and Progress.IsBoss(ev)
		local at = ev and (if boss then {0, -0.125} else SPOT[ev.Mode])
		if not ev then continue end
		local now = Progress.Event(st, self.e, self.t, n)
		s:Set("ev" .. n, {show = open, s = if n == self.i then "button_on" else "button", x = at[1], y = at[2]})
		s:Set("pic" .. n, {show = open, s = if ev.Mode == "SLALOM" then "events_slalom" elseif boss then "common/character_" .. ev.Bird else EVENT[ev.Mode], x = at[1], y = at[2], h = if boss then 0.255 else 0.21944})
		local total = if boss then 3 else 10
		local k = if now.done then 1 else now.stage / total
		local y = at[2] + (if boss then 0.09387 else 0.0751)
		s:Set("bar" .. n, {show = open and ev.Mode ~= "VERSUS" and k > 0, x = at[1], y = y})
		s:Set("fill" .. n, {show = open and ev.Mode ~= "VERSUS" and k > 0, x = at[1], y = y})
		s.el["fill" .. n].part = k
		local _, ch = nil, nil
		if now.done and not boss then _, ch = Progress.Challenges(st, self.e, self.t, n) end
		if not boss then
			s:Set("round" .. n, {show = open and ch ~= nil, x = at[1], y = at[2] + 0.0851})
			local digits = string.format("%03d", if ch then ch.round else 0)
			for d = 1, 3 do s:Set("round" .. n .. d, {show = open and ch ~= nil, text = string.sub(digits, d, d), x = at[1] + (d - 2) * 0.0296, y = at[2] + 0.0826, a = if ch and #tostring(ch.round) >= 4 - d then 1 else 0.5}) end
			if ch then s:Set("bar" .. n, {show = false}) s:Set("fill" .. n, {show = false}) end
		end
		local locked, gone = Progress.EventLocked(st, self.e, self.t, n), boss and now.done
		s:Set("lock" .. n, {show = open and locked, x = at[1], y = at[2]})
		s:Set("pic" .. n, {a = if locked then 0.35 elseif gone then 0.5 else 1})
		if boss then s:Set("ev" .. n, {s = if gone then "button_blocked" elseif n == self.i then "button_on" else "button", a = if gone then 0.5 else 1}) end -- LayoutEventButtons
	end
	local ev = tier[self.i]
	local def = eventDef(self, self.i)
	local versus = ev.Mode == "VERSUS"
	for _, id in {"title_board", "MODE_INTRO", "info_board", "info_board_container", "info_board_container#2", "text#3", "currency_coins", "text#5", "text#2", "button_1", "go"} do s:Set(id, {show = open}) end
	for d = 1, 3 do
		s:Set("diff" .. d, {show = open and versus, s = if d == self.difficulty then "difficulty_on" else "difficulty_off"})
		s:Set("diffname" .. d, {show = open and versus})
	end
	local name = Menu.BirdName(ev.Bird or "red")
	s:Set("MODE_INTRO", {text = if ev.Mode == "BOSS_BATTLE" then Words.MODE_BOSS_BATTLE elseif ev.Mode == "BOSS_FRUIT_RUSH" then Words.MODE_BOSS_FRUIT_RUSH elseif ev.Mode == "TIME_ATTACK" then Words.MODE_TIME_ATTACK elseif ev.Mode == "SEED_RUSH" then Words.MODE_FRUIT_RUSH elseif versus then Words.MODE_VERSUS elseif ev.Mode == "SLALOM" then (Words.MODE_SLALOM or "Slalom") else Words.MODE_RACE})
	local left = 3 - Progress.Event(st, self.e, self.t, self.i).stage
	local bossText = if Progress.Event(st, self.e, self.t, self.i).done then Words.BOSS_RACE_INTRO_BOSS_UNLOCKED elseif left == 3 then Words.BOSS_RACE_INTRO_THREE elseif left == 2 then Words.BOSS_RACE_INTRO_TWICE else Words.BOSS_RACE_INTRO_ONCE
	s:Set("text#2", {show = open and not versus, text = if ev.Mode == "BOSS_FRUIT_RUSH" then string.format(Words.MODE_BOSS_FRUIT_RUSH_DESC, name) elseif Progress.IsBoss(ev) then (string.gsub(bossText, "Stella", name)) elseif ev.Mode == "TIME_ATTACK" then Words.MODE_TIME_ATTACK_DESC elseif ev.Mode == "SEED_RUSH" then Words.MODE_FRUIT_RUSH_DESC else Words.MODE_RACE_DESC})
	local list, ch = nil, nil
	if open and not versus and not Progress.IsBoss(ev) then list, ch = Progress.Challenges(st, self.e, self.t, self.i) end
	local names = if ch then Challenges.Names(list, ch) else {}
	for n, id in {"MISSION_FINISH_MAX_3RD", "MISSION_GET_40COINS_1RACE", "MISSION_HIT_1OPP_1RACE"} do
		local more = if n == 1 then "" else "#" .. n
		s:Set(id, {show = ch ~= nil, text = if ch then Challenges.List[names[n]].text else ""})
		s:Set("tick_square" .. more, {show = ch ~= nil})
		s:Set("tick" .. more, {show = ch ~= nil and ch.done[n]})
	end
	if ch then s:Set("text#2", {show = false}) end
	if def then
		local id = self:kart()
		local level = if versus then (if id then Progress.KartValue(st, id) else 1) else def.LevelIndex
		local need = 30 + 10 * level
		s:Set("text#3", {text = need .. "cc", c = if id and Progress.KartCC(st, id) < need and not versus then Color3.fromHex("e2553a") else Color3.fromHex("cacaca")})
		local E = Scoring.Earnings
		local share_ = if versus then ({0.15, 0.2, 0.25})[self.difficulty] else E.Win
		s:Set("text#5", {text = "+" .. math.ceil(math.floor((E.m * level ^ E.t + E.c) * share_) / 10) * 10})
	end
end
function Menu:Race()
	local ev = P.Episodes[self.e].Tiers[self.t][self.i]
	local def, file = eventDef(self, self.i)
	local id = self:kart()
	if not def or not id or self.busy or Progress.EventLocked(self.state, self.e, self.t, self.i) or (Progress.IsBoss(ev) and Progress.Event(self.state, self.e, self.t, self.i).done) then return end
	local function go()
		if self.busy then return end
		if Progress.Energy(self.state, self.state.bird, self:now()) < 1 then self:RefillNote() return end
		self.busy = true
		local first = Progress.IsBoss(ev) and Progress.Event(self.state, self.e, self.t, self.i).stage == 0
		local worked, why = self:Ask("start", self.e, self.t, self.i) -- why: when it worked, the gems and the gift box on the track
		self.busy = false
		if not worked then
			if why == "energy" then self:RefillNote() end
			return
		end
		self:Go("loading")
		local job = {finds = why, file = file, e = self.e, t = self.t, i = self.i, mode = ev.Mode, difficulty = if ev.Mode == "VERSUS" then self.difficulty else nil, bird = ev.Bird, stage = Progress.Event(self.state, self.e, self.t, self.i).stage}
		-- the story of a champion comes before the first race against them (StartPerLevelLoad)
		if first and TALE[ev.Bird] then self:Tell(TALE[ev.Bird] .. "intro", function() self.deps.race(job) end) else self.deps.race(job) end
	end
	if ev.Mode ~= "VERSUS" and Progress.KartCC(self.state, id) < 30 + 10 * def.LevelIndex - 20 and not self.warned then -- the kart is well below the event (CNotificationCCTooLow)
		self.notes:Open("lowcc", {cancel = function() end, members = {button_0_orange = {"GARAGE_UPGRADE"}, button_3 = {"DISMISS"}}, click = {
			button_0_orange = function() self:Go("garage") end,
			button_3 = function() self.warned = true go() end}})
	else go() end
end

-- ---- loading
function BUILD.loading(self)
	local s = self:make("loading", "loading")
	s.frame.BackgroundTransparency, s.frame.BackgroundColor3, s.frame.BorderSizePixel = 0, Color3.new(), 0
	s.frame.ZIndex = 20
	s:Set("GAME_CONTAINS_ADS", {show = false})
	s:Add({id = "spin", s = "spinner_top", x = {-0.09, 0.5}, y = 0.4, w = 0.06, h = 0.098, z = 0.05})
	return s
end
function ENTER.loading() end

-- ---- pop-ups
function Menu:Funds() Sound.Ui("popup_denied")
	self.notes:Open("funds", {cancel = function() end, click = {button_0_orange = function() self:Shop() end, button_3 = function() end}, members = {button_0_orange = {"SHOP"}, button_3 = {"DISMISS"}}})
end
function Menu:Shop() self:OpenShop() end
function Menu:RefillNote()
	if not Progress.Cupcakes then return end
	local st = self.state
	if self.notes:Busy() then return end
	local n = Progress.Energy(st, st.bird, self:now())
	if n >= P.Energy.Max then self:Say(Menu.BirdName(st.bird) .. " has all " .. P.Energy.Max .. " cupcakes") return end
	self.notes:Open("refill", {
		cancel = function() end,
		-- no advertising (our choice): the original's button for a video is left out, its own question stands there and the gems move up
		set = {["text"] = {text = tostring(P.Energy.Refill), dy = -0.1}, currency_gems = {dy = -0.1}, button_0_green = {dy = -0.1}, ["button_0_green#2"] = {dy = -0.1}, CHANGE_CHARACTER = {fit = 0.18},
			ENERGY_REFILL_GET_FULL = {text = string.format(Words.NOTIFICATION_REFILL_MESSAGE_TOPBAR, Menu.BirdName(st.bird)), fit = 0.54, dy = 0.06},
			ENERGY_REFILL_OR_BUY_WITH_GEMS = {show = false}, button_0_green_small = {show = false}, ["button_0_green_small#2"] = {show = false}, ico_video = {show = false}, WATCH_VIDEO = {show = false}},
		members = {button_0_green = {"currency_gems", "text"}, button_3 = {"CHANGE_CHARACTER"}, ["button_3#2"] = {"text#2"}},
		click = {
			button_0_green = function() if self.state.gems < P.Energy.Refill then self:Funds() else self:Ask("refill", self.state.bird) end end,
			button_3 = function() if self.name == "garage" then self:Tree(self:storey()) else self:Go("garage", true) end end,
			["button_3#2"] = function() end,
		},
		tick = function(s)
			local _, wait = Progress.Energy(self.state, self.state.bird, self:now())
			s:Set("text#2", {text = string.format(Words.ENERGY_POPUP_WAIT, clockText(wait or 0)), fit = 0.18})
		end,
	})
end

function Menu:Skip() self.notes:Clear() end -- tests
function Menu:CloseStory() if self.story then self.story:Close() end end -- tests
function Menu:PowersNote()
	self.notes:Open("powerups", {click = {button_confirm = function() if not self.state.seen.powerups then self:Ask("seen", "powerups") end end}})
end
-- what a race has changed: {{"bird", name}, {"track", e, t}, {"episodes"}, {"gems", n}, {"coins", n}}
function Menu:News(news)
	for _, n in news do -- first the story of a champion who has been beaten for good, then the messages
		if n[1] == "bird" and TALE[n[2]] and not n.told then
			n.told = true
			self:Tell(TALE[n[2]] .. "outro", function()
				local all = true
				for e, ep in P.Episodes do for t, tier in ep.Tiers do for i, ev in tier do if Progress.IsBoss(ev) and not Progress.Event(self.state, e, t, i).done then all = false end end end end
				if all then self:Tell("gamecomplete", function() self:News(news) end) else self:News(news) end
			end)
			return
		end
	end
	for _, n in news do
		if n[1] == "gift" then -- what the gift box held (gems from the road: the race panel has shown them already)
			local node = self.deps.props:FindFirstChild("pickups")
			self.notes:Open("gift", {list = n[2], box = node and node:FindFirstChild("gift1", true)})
		elseif n[1] == "round" then -- a round of challenges is done
			self.notes:Open("gained", {set = {text = {text = "+" .. n[3]}, ["text#2"] = {text = Words.CHALLENGE_ROUNDS .. ": " .. n[2]}}, click = {button_confirm = function() end}})
		elseif n[1] == "bird" then
			self.notes:Open("newbird", {set = {character_red = {s = "common/character_" .. n[2]}, NOTIFICATION_NEW_CHARACTER = {text = Menu.BirdName(n[2]) .. ": " .. Words.NOTIFICATION_NEW_CHARACTER}}, click = {button_confirm = function() end}})
		elseif n[1] == "track" then
			self.notes:Open("newtrack", {click = {button_confirm = function() end}})
		elseif n[1] == "episodes" then
			self.notes:Open("newepisode", {click = {button_confirm = function() end}})
		end
	end
end

-- ---- running
function Menu:Go(name: string, tree: boolean?)
	if not self.screens[name] then BUILD[name](self) end
	for n, s in self.screens do if n ~= name then s:Visible(false) end end
	for _, b in self.boards or {} do b:Destroy() end
	self.boards = {}
	local old = self.name
	self.name, self.view, self.time, self.goal = name, true, 0, nil
	if name == "garage" and old ~= "garage" then Sound.Ui("garage_in") end
	if not self.story and name ~= "loading" then Sound.Music(if name == "garage" or name == "showroom" or name == "multi" then "ABY_music_jenga" else "ABY_music_main_menu") end -- CMusicController::OnStateEqualsFrontEnd
	self.root.Visible = true
	if name ~= "loading" then self.scene:Open() end
	if name ~= "showroom" and name ~= "multi" then self.shownKart = nil end
	self.screens[name]:Visible(true)
	if name == "showroom" then self.screens.info:Visible(true) elseif name == "multi" then self.screens.multistats:Visible(true) end
	if name == "garage" and self:kart() then self:PigTalk(6) end
	local cakes = name == "garage" or name == "tracks"
	if Progress.Cupcakes and cakes ~= (old == "garage" or old == "tracks") and name ~= "loading" and old ~= "loading" then Sound.Ui(if cakes then "energy_bar_in" else "energy_bar_out") end
	self.bar:Visible(cakes or name == "showroom" or name == "multi")
	ENTER[name](self, old)
	if tree then self:Tree(self:storey()) end
	self:Refresh()
end
function Menu:Refresh()
	if not self.state then return end
	self:refreshBar()
	if self.name == "garage" and self.screens.stats and self:kart() then self:fillPanel(self.screens.stats, self:kart(), true, false)
	elseif self.name == "showroom" and self.shownKart then
		local s, id = self.screens.showroom, self.shownKart
		self:fillPanel(self.screens.info, id, false, false) -- the bar above names the kart
		local own = self.state.karts[id] ~= nil
		local price, currency = Progress.KartPrice(id)
		s:Set("text", {text = self.at .. "/" .. #self.row})
		s:Show("^button_confirm", own)
		s:Show("^button_0_green$", not own)
		for _, q in {"^currency_coins$", "^text#2$", "^IAP_BUY_KART$"} do s:Show(q, not own) end
		s:Set("currency_coins", {s = if currency == "GEMS" then "currency_gems" else "currency_coins", w = if currency == "GEMS" then 0.02604 else 0.0373})
		s:Set("text#2", {text = if currency == "COINS" or currency == "GEMS" then tostring(price) else "-"})
	elseif self.name == "multi" and self.shownKart then self:refreshMulti()
	elseif self.name == "tracks" then self:refreshTracks() end
end
function Menu:Close()
	if not self.story then Sound.Music(nil) end
	for _, s in self.screens do s:Visible(false) end
	for _, b in self.boards or {} do b:Destroy() end
	self.boards, self.name = {}, nil
	self.root.Visible = false
	self.scene:Close()
end
function Menu:Open(): boolean return self.name ~= nil end

-- ours: the panel with the kart's abilities a little smaller than in the original, between the coins (where they are above it) and the buttons below
function Menu:PlacePanel(s, t: number, r: number, coins: number)
	local k = if r < 1.87 then math.min(0.93, (0.273 - coins) / 0.622) else 0.93
	-- on wide screens further to the left, clear of the kart: below the coins, or as far as their right edge where they hang lower
	local left = math.clamp(if (0.273 - coins) / 0.622 >= 0.93 then (r - 1.6) * 0.4 else r / 2 - 0.945, 0, 0.1)
	s:Move(-0.178 - left + 0.1914 * k - 0.75 * (1 - math.clamp(t / 0.35, 0, 1)) ^ 2, 0.285 - 0.276 * k, k)
end
function Menu:Update(dt: number, W: number, H: number, camera: Camera)
	self.message = math.max(self.message - dt, 0)
	self.strip.Visible = self.message > 0
	if self.message > 0 then
		local h = H * 0.055
		local w = Ui.TextWidth(self.words, h, "regular")
		if w > W * 0.86 then h *= W * 0.86 / w w = W * 0.86 end
		self.strip.SliceScale = H * 0.12 / 137
		Ui.Place(self.strip, W / 2 - w / 2 - 0.06 * H, H * 0.5 - 0.06 * H, w + 0.12 * H, 0.12 * H)
		self.toast:Set(self.words, w / 2 + 0.06 * H, 0.06 * H, h)
	end
	self.notes:Update(dt, W, H)
	self.fx:Update(dt, H)
	if self.guide then
		if self.name ~= "garage" or not self.tree or self.state.ftue > 11 then self.guide:Destroy() self.guide = nil else self.guide:Update(dt, W, H) end
	end
	self:UpdateWindows(dt, W, H)
	if self.story then self.story:Update(dt, W, H) end
	if self.pig then
		self.pigTime += dt
		local on = self.pigTime < self.pigLeft and (self.name == "garage" and not self.tree or self.name == "showroom") and not self.notes:Busy()
		self.pig:Visible(on)
		if on then -- over the pig, who stands beside the lift; ours: where exactly, and how it pops up
			local k = math.min(self.pigTime / 0.2, (self.pigLeft - self.pigTime) / 0.2, 1)
			self.pig:Move(math.min(W / H / 2 - 0.19, 0.5), 0.012, -- over the pig, clear of the bird
				0.62 * math.max(k, 0.05))
			self.pig:Update(dt, W, H)
		end
	end
	if not self.name then return end
	self.time += dt
	local r = W / H
	local coins = -0.4204 + self:Below(H, 0.05) + 0.05 -- the lower edge of the coins; their right edge lies at 0.331 - r / 2
	local zoom, right, down = 1, 0, 0
	if self.name == "tracks" then -- ours: smaller until its beam is clear of the coins (beside or below them) and its boards of GO
		zoom = math.clamp(math.min(math.max((r / 2 - 0.341) / 0.561, (0.488 - coins) / 0.94), (r / 2 - 0.34) / 0.477), 0.68, 1)
		down = 0.5 - 0.5 * zoom
		self.screens.tracks:Zoom(zoom)
	elseif self.name == "garage" and self.tree then zoom = math.min(r / 1.8, 1) -- all the birds of a wide screen
	elseif self.name == "garage" or self.name == "showroom" or self.name == "multi" then zoom = math.clamp(r / 1.6, 0.85, 1) end -- the kart clear of its panel
	self.scene:Frame(zoom, right, down)
	if self.name ~= "loading" then self.scene:Update(dt, camera) end
	if self.bar.frame.Visible then
		for _, id in {"topbar_currency_board", "screw", "topbar_currency_coin", "topbar_currency_gem", "text", "text#2"} do self.bar:Set(id, {dy = self:Below(H, 0.05)}) end
		self.tick = (self.tick or 0) - dt
		if self.tick <= 0 then self.tick = 0.5 self:refreshBar() end
		local k = math.clamp(self.time / 0.3, 0, 1)
		self.bar:Move(0, if self.name == "garage" and self.barShown then 0 else -0.2 * (1 - k) ^ 2)
		self.bar:Update(dt, W, H)
	end
	self.barShown = self.bar.frame.Visible and self.time > 0.3
	local s = self.screens[self.name]
	if self.name == "episodes" then
		-- the pictures stand further apart on a wider screen (UpdatePositions); where all five fit they stand in the middle (ours), otherwise they scroll
		self.column = 0.20346 + 0.1158 * r
		local fits = 4 * self.column + 0.34 <= r + 0.02
		local first = if fits then -2 * self.column else 0.25976 - r / 2
		local most = if fits then 0 else math.max(0.25976 + 4 * self.column + 0.2 - r, 0) -- as far as the last picture
		if self.goal then
			self.goal = math.clamp(self.goal, 0, most)
			self.scroll += (self.goal - self.scroll) * math.min(10 * dt, 1)
		end
		self.scroll = math.clamp(self.scroll, 0, most)
		if self.scroll ~= self.drawn or s.W ~= W or s.H ~= H then
			self.drawn = self.scroll
			local low = math.max(0, 0.58 - r / 2) -- the two buttons below: in the middle, but clear of the back button
			for _, id in {"buttons_jenga", "ep_jenga", "buttons_daily", "DAILY_EVENT_BUTTON"} do s.el[id].dx = low end
			for _, e in s.list do
				if e.column then
					local main = s.el[EPISODES[e.column][1]].spec.x
					e.dx = first + (e.column - 1) * self.column - self.scroll - main[1] - main[2] * r
				end
			end
			s.dirty = true
		end
		for _, id in {"button_round", "icon_agregate_leaderboard"} do s:Set(id, {dy = self:Below(H, 0.05) + 0.0145}) end
		s:Set("arrow_small_white", {show = self.scroll > 0.01})
		s:Set("arrow_small_white#2", {show = self.scroll < most - 0.01})
	elseif self.name == "garage" then
		local st = self.screens.stats
		self:PlacePanel(st, self.time, r, coins)
		st:Update(dt, W, H)
		for _, b in self.boards do
			local at = self.scene:Nest(b.bird)
			local q, on = camera:WorldToViewportPoint(at)
			b:Visible(on and not self.scene:Busy())
			b:Move((q.X - W / 2) / H, (q.Y - H / 2) / H - 0.06 * zoom, 0.8 * math.max(zoom, 0.8))
			local n, wait = Progress.Energy(self.state, b.bird, self:now())
			b:Set("READY", {text = if n > 0 then Words.READY else clockText(wait or 0)})
			b:Show("^selection$", b.bird == self.state.bird)
			b:Show("^button_confirm$", b.bird == self.state.bird)
			b:Update(dt, W, H)
		end
	elseif self.name == "showroom" then
		local st = self.screens.info
		self:PlacePanel(st, self.time - 0.5, r, coins)
		st:Update(dt, W, H)
	elseif self.name == "multi" then
		local st = self.screens.multistats
		self:PlacePanel(st, self.time - 0.5, r, coins)
		st:Update(dt, W, H)
	elseif self.name == "loading" then
		s.el.spin.rot = self.time * 200
		s.dirty = true
	end
	s:Update(dt, W, H)
	self:bars(s)
end
-- progress bars show only their left part
function Menu:bars(s)
	for _, e in s.list do
		if e.part and e.img and e.img.Visible then
			if not e.full then e.full = {e.img.ImageRectOffset, e.img.ImageRectSize, e.pic} end
			if e.cut ~= e.part or e.cutW ~= e.pw then
				e.cut, e.cutW = e.part, e.pw
				e.img.ImageRectSize = Vector2.new(e.full[2].X * e.part, e.full[2].Y)
				Ui.Place(e.img, e.px - e.pw / 2, e.py - e.ph / 2, e.pw * e.part, e.ph)
			else Ui.Place(e.img, e.px - e.pw / 2, e.py - e.ph / 2, e.pw * e.part, e.ph) end
		end
	end
end

return Menu
