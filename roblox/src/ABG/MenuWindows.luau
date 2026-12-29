-- Windows of the menu: options, credits and the shop (CXGSFE_OptionsScreen, CreditsScreen, ShopScreen). Require it once: it adds them to Menu.
-- The shop shows what the Android version sold; its Buy buttons open Roblox's own window for paying. Ours (DERIVED): how the cards are spaced, how fast the credits run.
local DisconnectedFeatures = require(script.Parent.DisconnectedFeatures)
local Menu = require(script.Parent.Menu)
local Screen = require(script.Parent.Screen)
local Progress = require(script.Parent.Progress)
local Words = Screen.Words
local P = Progress.Data

local function thousands(n: number): string
	local text = string.reverse((string.gsub(string.reverse(tostring(math.floor(n))), "(%d%d%d)", "%1,")))
	return (string.gsub(text, "^,", ""))
end

-- a window over everything: gives the screen and a function that closes it
local function window(self, layout: string)
	local root = Instance.new("TextButton")
	root.Name, root.Text, root.AutoButtonColor, root.BorderSizePixel, root.BackgroundColor3, root.BackgroundTransparency, root.Size, root.ZIndex = "Window", "", false, 0, Color3.new(), 0.4, UDim2.fromScale(1, 1), 50
	root.Parent = self.root.Parent
	local s = Screen.new(root, layout)
	local w = {screen = s, root = root, t = 0}
	for _, id in {"button_cancel", "button_confirm"} do -- always in front of the paper
		local e = s.el[id]
		if e then e.img.ZIndex = 900 if e.shade then e.shade.ZIndex = 899 end end
	end
	self.windows = self.windows or {}
	table.insert(self.windows, w)
	function w.close()
		local i = table.find(self.windows, w)
		if i then table.remove(self.windows, i) end
		root:Destroy()
	end
	return s, w
end
function Menu:UpdateWindows(dt: number, W: number, H: number)
	for _, w in self.windows or {} do
		w.t += dt
		w.screen:Move(0, (1 - math.clamp(w.t / 0.25, 0, 1)) ^ 2, math.min(1, W / H / (w.wide or 1.5))) -- smaller on narrow screens
		if w.tick then w.tick(dt, W, H) end
		w.screen:Update(dt, W, H)
	end
end

local BUTTONS = { -- button, picture, words, what it does
	-- only these three (our choice)
	{"button_round#3", "ico_volume", "OPTIONS_SOUND", "sound"}, {"button_round#9", "ico_companion", "OPTIONS_COMPANION", "code"}, {"button_round#7", "ico_credits", "OPTIONS_CREDITS", "credits"},
}
-- ---- the screens of the disconnected features: they look and open like the original, the last step ends in DisconnectedFeatures
-- up: the original records some windows where they wait below the screen
local function outside(self, layout: string, feature: string, up: number, go: string?, members: {string}?)
	local s, w = window(self, layout)
	if up ~= 0 then for _, e in s.list do s:Set(e.id, {dy = -up}) end end
	s:Set("button_cancel", {show = true})
	s:Click("button_cancel", nil, w.close)
	if go then s:Click(go, members, function() DisconnectedFeatures.Use(feature) end) end
	return s, w
end
function Menu:EnterCode()
	local s = outside(self, "entercode", "code", 0.75, "button_confirm")
	-- ours: higher paper, so that both buttons lie on it; the words without an outline (black on black runs together)
	s:Set("code_entry_bg", {h = 0.3, y = 0.8})
	for _, id in {"button_cancel", "button_confirm"} do s:Set(id, {y = 0.875}) end
	s:Set("button_confirm", {w = 0.12, h = 0.1044})
	s.el.JENGASCREEN_STATUS_ENTER.spec.font = 2
	for _, e in s.list do if string.find(e.id, "^ROVIO_ID") then e.show = false end end
end
function Menu:Daily()
	local s = outside(self, "daily", "daily", 0.97, "button_1", {"go"})
	for _, id in {"button_1", "go"} do s:Set(id, {y = 1.158}) end -- ours: on the paper, not over its edge
end
function Menu:Telepod() -- the camera of the device is never used
	local s = outside(self, "telepod", "telepod", 0)
	s:Set("button_cancel#3", {show = false})
	s:Set("generic_device", {show = true, w = 0.88, h = 0.2956, y = 0.02})
	s.el.generic_device.img.ZIndex = 600 -- the paper would cover it
	s:Click("generic_device", nil, function() DisconnectedFeatures.Use("telepod") end)
end
-- ours (our choice): the original compares with friends of a social network; here it is the Roblox friends who play, or the best players of all, with their
-- Roblox pictures and names (ProgressServer)
local TROPHY = {"trophy_gold", "trophy_silver", "trophy_bronze"}
function Menu:Leaders()
	local s, w = window(self, "leaders")
	for _, e in s.list do
		if e.spec.y > -0.2 and e.spec.y < 0.3 and not string.find(e.id, "^popup") then e.show = false end -- the one line of the layout: its places are used for all lines
	end
	for _, id in {"none", "AGGY_LEADERBOARD_LOGIN_NEEDED_TEXT", "button_facebook", "ico_facebook", "FACEBOOK_LOGIN_BUTTON"} do s:Set(id, {show = false}) end
	for n = 1, 5 do
		local y = -0.168 + (n - 1) * 0.1
		s:Add({id = "place" .. n, text = "", x = -0.40274, y = y - 0.012, k = 0.039, font = 2, c = 0x323232, z = 0.01}, 410)
		s:Add({id = "cup" .. n, s = TROPHY[math.min(n, 3)], x = -0.40274, y = y, w = 0.06877, h = 0.0713, z = 0.05, off = true}, 400)
		s:Add({id = "score" .. n, text = "", x = -0.18588, y = y, k = 0.05093, z = 0.01}, 410)
		s:Add({id = "face" .. n, image = "", x = -0.02631, y = y, w = 0.078, h = 0.078, z = 0.05, round = true, off = true}, 402)
		s:Add({id = "name" .. n, text = "", x = 0.0267, y = y, k = 0.05093, align = 0, z = 0.01}, 410)
		s:Set("name" .. n, {fit = 0.29})
		s:Add({id = "ring" .. n, s = "bubble_filling", x = 0.40274, y = y, w = 0.08889, h = 0.08889, z = 0.05, off = true}, 400)
		s:Add({id = "edge" .. n, s = "bubble_circle", x = 0.40274, y = y, w = 0.08426, h = 0.08426, z = 0.05, off = true}, 402)
		s:Add({id = "done" .. n, text = "", x = 0.40274, y = y, k = 0.036, z = 0.01}, 410)
	end
	local me = game:GetService("Players").LocalPlayer
	local which, lists, wait_ = "friends", {}, 0
	local function tabs()
		for _, q in {"friends", "top"} do
			s:Set("tab" .. q, {c = if q == which then 0xffffff else 0x8c8c8c})
			s:Set("tabtext" .. q, {c = if q == which then 0xffffff else 0xb4b4b4})
		end
	end
	for i, q in {{"friends", "Friends"}, {"top", "Top players"}} do
		local x = if i == 1 then -0.17 else 0.17
		s:Add({id = "tab" .. q[1], s = "button_4_orange", x = x, y = 0.32, w = 0.31, h = 0.085, z = 0.04, shade = true}, 950)
		s:Add({id = "tabtext" .. q[1], text = q[2], x = x, y = 0.32, k = 0.045, font = 0, z = 0.01}, 952)
		s:Set("tabtext" .. q[1], {fit = 0.26})
		s:Click("tab" .. q[1], {"tabtext" .. q[1]}, function() which, wait_ = q[1], 0 tabs() end)
	end
	tabs()
	local function fetch(kind: string)
		lists[kind] = lists[kind] or {}
		task.spawn(function()
			local worked, list = self.deps.ask("board", kind)
			if worked and type(list) == "table" then lists[kind], wait_ = list, 0 end
		end)
	end
	fetch("friends")
	fetch("top")
	w.tick = function(dt)
		wait_ -= dt
		if wait_ > 0 then return end
		wait_ = 1
		local list = {}
		for _, q in lists[which] do if q.id ~= me.UserId then table.insert(list, q) end end
		local score, done = Progress.Totals(self.state)
		local mine = {id = me.UserId, name = me.DisplayName, score = score, done = done}
		table.insert(list, mine)
		table.sort(list, function(a, b) return if a.score == b.score then a.id < b.id else a.score > b.score end)
		for n, q in list do q.place = n end
		if mine.place > 5 then list[5] = mine end -- the player always sees himself
		if mine.place > 10 then mine.place = nil end -- nobody knows how far down
		for n = 1, 5 do
			local q = list[n]
			s:Set("place" .. n, {text = if q then (if q.place then tostring(q.place) else "-") else ""})
			s:Set("cup" .. n, {show = q ~= nil and n <= 3})
			for _, id in {"face", "ring", "edge"} do s:Set(id .. n, {show = q ~= nil}) end
			s:Set("score" .. n, {text = if q then thousands(q.score) else ""})
			s:Set("name" .. n, {text = if q then q.name else ""})
			s:Set("done" .. n, {text = if q then q.done .. "%" else ""})
			if q then s.el["face" .. n].img.Image = "rbxthumb://type=AvatarHeadShot&id=" .. q.id .. "&w=150&h=150" end
		end
	end
	s:Set("button_cancel", {show = true})
	s:Click("button_cancel", nil, w.close)
end

function Menu:Options()
	local s, w = window(self, "options")
	for _, e in s.list do if e.spec.s == "button_round" or string.find(e.id, "^ico_") or (not e.img and e.id ~= "LANDING_OPTIONS") then e.show = false end end
	for i, b in BUTTONS do
		local at = table.clone(s.el[b[1]].spec)
		at.x, at.y = (i - 2) * 0.27 - 0.024, -0.035 -- the right edge of the window is wider than the left one: this is the middle of the space between them
		s:Set(b[1], {show = true, x = at.x, y = at.y, w = 0.19, h = 0.19})
		s:Set(b[2], {show = true, x = at.x, y = at.y, w = 0.1515, h = 0.1515})
		s.el[b[2]].img.ZIndex = s.el[b[1]].z + 1
		s:Add({id = "name" .. i, text = Words[b[3]], x = at.x, y = at.y + 0.13, k = 0.052, font = 2, c = 0x323232, z = 0.05})
		s:Set("name" .. i, {fit = 0.25})
		s:Click(b[1], {b[2]}, function()
			if b[4] == "sound" then
				self.mute = not self.mute
				s:Set("ico_volume", {s = if self.mute then "ico_volume_off" else "ico_volume"})
				if self.deps.sound then self.deps.sound(not self.mute) end
			elseif b[4] == "credits" then self:Credits()
			else self:EnterCode() end
		end)
	end
	s:Set("ico_volume", {s = if self.mute then "ico_volume_off" else "ico_volume"})
	s:Click("button_cancel", nil, w.close)
end

function Menu:Credits()
	local s, w = window(self, nil)
	w.root.BackgroundTransparency, w.root.BackgroundColor3 = 0, Color3.fromRGB(238, 221, 204)
	local y = 0.65
	for i, c in require(script.Parent.Data.Credits) do -- {kind, words or picture, height}
		if c[1] == "picture" then
			local iw, ih = require(script.Parent.Ui).Size(c[2])
			y += c[3] / 2
			s:Add({id = "c" .. i, s = c[2], x = 0, y = y, w = c[3] * iw / ih, h = c[3], z = 0.1})
			y += c[3] / 2 + 0.06
		else
			local k = if c[1] == "main" then 0.0671 elseif c[1] == "title" then 0.052 else 0.042
			if c[1] ~= "name" then y += 0.045 end
			local e = s:Add({id = "c" .. i, text = c[2], x = 0, y = y, k = k, font = 2, c = if c[1] == "name" then 0x323232 else 0x2d2418, z = 0.1, wrap = if c[1] == "text" then 1.2 else nil})
			if c[1] == "title" then y += 0.012 end
			y += k * (if c[1] == "text" then math.ceil(#e.text / 60) + 1 else 1.05)
		end
	end
	s:Add({id = "back", s = "arrow_back", x = {0.10564, -0.5}, y = 0.39587, w = 0.17607, h = 0.1602, z = 0.01}, 3000)
	s:Click("back", nil, w.close)
	local run = 0
	w.t = 1
	w.tick = function(dt)
		run += dt * 0.12
		if run > y + 0.6 then run = 0 end
		for _, e in s.list do
			if e.id ~= "back" then
				local at = e.spec.y - run
				e.dy, e.show = -run, at > -0.7 and at < 0.7
			end
		end
		s.dirty = true
	end
end

-- What is for sale and its numbers on Roblox: Data.Store. The price comes from Roblox itself, so that it is always the one that is paid
local MarketplaceService = game:GetService("MarketplaceService")
local Store = require(script.Parent.Data.Store)
local prices, asked = {}, false
local function askPrices(done)
	if asked then return end
	asked = true
	for _, list in {Store.Offers, Store.Gems} do
		for _, o in list do
			task.spawn(function()
				local ok, info = pcall(function() return MarketplaceService:GetProductInfoAsync(o.Pass or o.Product, if o.Pass then Enum.InfoType.GamePass else Enum.InfoType.Product) end)
				if ok and info and info.PriceInRobux then prices[o.Word] = info.PriceInRobux done() end
			end)
		end
	end
end
local function big(n: number): string return "+" .. string.gsub(tostring(n), "^(%d+)(%d%d%d)$", "%1,%2") end
-- something bought has arrived (ProgressServer): the windows of the original, ours is what stands in them for gems and karts
function Menu:Bought(n)
	local ok = {button_confirm = function() end}
	if n.kind == "doubler" then self.notes:Open("doubler", {set = {NOTIFICATION_COIN_DBLR_MESSAGE = {y = 0.078}}, click = ok}) -- ours: a little higher, clear of the button
	elseif n.kind == "gems" then self.notes:Open("gained", {set = {text = {text = big(n.gems)}, ["text#2"] = {text = Words[n.word]}}, click = ok})
	else
		local text = if n.had then string.format("You have this kart: %s coins, %s gems!", big(n.coins), big(n.gems)) else string.format("Kart, %s coins, %s gems!", big(n.coins), big(n.gems))
		self.notes:Open("levelup", {set = {notification_kart = {s = n.pic, w = 0.34, h = 0.25}, CONGRATULATIONS = {text = Words[n.word]}, NOTIFICATION_KART_LEVELUP = {text = text, k = 0.046, y = 0.105, fit = 0.68}}, click = ok})
	end
end
function Menu:OpenShop(gems: boolean?)
	local s, w = window(self, "shop")
	local Ui = require(script.Parent.Ui)
	local tab, page = if gems == false then 1 else 2, 0
	for _, e in s.list do if string.find(e.id, "^card") or string.find(e.id, "^bundle") or string.find(e.id, "^button_0_green") or string.find(e.id, "^IAP") or string.find(e.id, "^text") or string.find(e.id, "^bubble") or string.find(e.id, "^no_funds") or e.id == "NOTIFICATION_CANNOT_AFFORD_HEADER" then e.show = false end end
	-- ours: made for a screen of 16:9, on narrower ones the whole window gets smaller; the four cards share the space between the edges
	w.wide = 16 / 9
	local inner = 0
	for _, e in s.list do if string.find(e.id, "^popup_multi_[tbs][oi]") then Ui.Inset(e.img, 2) end end
	for _, id in {"popup_multi_side_center", "popup_multi_side_center#2"} do s:Set(id, {h = s.el[id].spec.h + 0.005}) end
	for _, id in {"popup_multi_tab", "popup_multi_tab#2"} do s.el[id].img.ZIndex = 3 end -- the tabs stand behind the edge of the window
	for i = 1, 4 do
		local x = -0.4931 + (i - 1) * 0.3287
		s:Add({id = "card" .. i, s = "card_0", x = x, y = 0.0225, w = 0.302, h = 0.45, z = 0.04}, 300 + 10 * i)
		s:Add({id = "name" .. i, text = "", x = x, y = -0.158, k = 0.042, font = 2, wrap = 0.279, c = 0, z = 0.04}, 301 + 10 * i)
		s:Add({id = "pic" .. i, s = "gems_0", x = x, y = 0, w = 0.27, h = 0.2, z = 0.04}, 302 + 10 * i)
		s:Add({id = "many" .. i, text = "", x = x - 0.0746, y = -0.0756, k = 0.0444, c = 0xffe580, z = 0.03}, 303 + 10 * i)
		s:Add({id = "more" .. i, text = "", x = x - 0.0746, y = -0.04, k = 0.0444, c = 0xe4f7ff, z = 0.03}, 304 + 10 * i)
		s:Add({id = "buy" .. i, s = "button_0_green_small", x = x, y = 0.1652, w = 0.2721, h = 0.1097, z = 0.03, shade = true}, 306 + 10 * i)
		s:Add({id = "word" .. i, text = Words.IAP_BUY_KART, x = x, y = 0.1652, k = 0.054, z = 0.03}, 307 + 10 * i)
		s:Add({id = "robux" .. i, image = "rbxasset://textures/ui/common/robux.png", x = x, y = 0.1652, w = 0.036, h = 0.036, z = 0.03}, 307 + 10 * i)
		s:Add({id = "cost" .. i, text = "", x = x, y = 0.1652, k = 0.054, z = 0.03}, 307 + 10 * i)
		s:Click("buy" .. i, {"word" .. i, "robux" .. i, "cost" .. i}, function()
			local o = (if tab == 1 then Store.Offers else Store.Gems)[page * 4 + i]
			local me = game:GetService("Players").LocalPlayer
			if not o or (self.state.bought and self.state.bought[o.Word]) then return end
			if o.Pass then MarketplaceService:PromptGamePassPurchase(me, o.Pass) else MarketplaceService:PromptProductPurchase(me, o.Product) end
		end)
	end
	local shown -- the state the cards were made for
	local function fill()
		shown = self.state
		local list = if tab == 1 then Store.Offers else Store.Gems
		local pages = math.ceil(#list / 4)
		page = page % pages
		s:Set("SHOP_TITLE_OFFR", {text = if tab == 1 then Words.SHOP_TITLE_OFFR else Words.SHOP_TITLE_CURR})
		s:Set("arrow_small_white", {show = page > 0})
		s:Set("arrow_small_white#2", {show = page < pages - 1})
		for i = 1, 4 do
			local q = list[page * 4 + i]
			s:Show("^%a+" .. i .. "$", q ~= nil)
			if q then
				local iw, ih = Ui.Size(q.Pic)
				local k = math.min(0.27 / iw, 0.2 / ih)
				s:Set("pic" .. i, {s = q.Pic, w = iw * k, h = ih * k})
				s:Set("name" .. i, {text = Words[q.Word]})
				s:Set("many" .. i, {text = if q.Coins then big(q.Coins) elseif q.Gems then big(q.Gems) else "", c = if tab == 1 then Color3.fromHex("ffe580") else Color3.fromHex("e4f7ff")})
				s:Set("more" .. i, {text = if tab == 1 then big(q.Gems) else ""})
				-- "Buy", the sign of Robux and the price share the button; a longer price makes all three smaller
				local own = self.state.bought and self.state.bought[q.Word]
				local x, cost, word = -0.4931 + (i - 1) * 0.3287, tostring(prices[q.Word] or q.Robux), if own then "Owned" else Words.IAP_BUY_KART
				local size = 0.054
				local w1, w2 = Ui.TextWidth(word, size), Ui.TextWidth(cost, size)
				local all = if own then w1 else w1 + 0.022 + 0.036 + 0.008 + w2
				local f = math.min(0.225 / all, 1)
				s:Set("word" .. i, {text = word, k = size * f, x = x - (all - w1) / 2 * f})
				s:Set("robux" .. i, {show = not own, w = 0.036 * f, h = 0.036 * f, x = x + (w1 + 0.022 + 0.018 - all / 2) * f})
				s:Set("cost" .. i, {show = not own, text = cost, k = size * f, x = x + (all - w2) / 2 * f})
				s:Set("buy" .. i, {c = if own then 0x9a9a9a else 0xffffff})
			end
		end
		for n, id in {"popup_multi_tab", "popup_multi_tab#2"} do
			local on = n == tab
			s:Set(id, {c = if on then 0xffffff else 0xbfbfbf, y = if on then -0.345 else -0.3198})
			s:Set(if n == 1 then "tab_offers" else "tab_currency", {c = if on then 0xffffff else 0xbfbfbf, y = if on then -0.349 else -0.338, grow = (if on then 0.09 else 0.068) / 0.111}) -- in the part of the tab that shows
		end
	end
	s:Click("popup_multi_tab", {"tab_offers"}, function() tab, page = 1, 0 fill() end)
	s:Click("popup_multi_tab#2", {"tab_currency"}, function() tab, page = 2, 0 fill() end)
	s:Click("arrow_small_white", nil, function() page -= 1 fill() end)
	s:Click("arrow_small_white#2", nil, function() page += 1 fill() end)
	s:Click("button_cancel", nil, w.close)
	-- the paper between the edges
	local paper = Instance.new("ImageLabel")
	Ui.SetSprite(paper, "popup_filling_tileable1")
	paper.BackgroundColor3, paper.BorderSizePixel, paper.BackgroundTransparency, paper.ImageTransparency, paper.ZIndex = Color3.fromRGB(238, 221, 204), 0, 0, 1, 2
	paper.Parent = s.frame
	w.tick = function(_, W, H)
		if shown ~= self.state then fill() end
		local r, k = math.max(W / H, w.wide), s.scale
		if inner ~= 0.8 * r - 0.1289 then
			inner = 0.8 * r - 0.1289
			for _, e in s.list do
				for _, c in {"x", "w"} do
					local v = e.spec[c]
					if type(v) == "table" then s:Set(e.id, {[c] = v[1] + v[2] * r}) end
				end
				local n = tonumber(string.match(e.id, "^%a+(%d)$"))
				if n then s:Set(e.id, {dx = (n - 2.5) * (inner / 4 - 0.3287)}) end
			end
		end
		Ui.Place(paper, W / 2 - (inner / 2 + 0.03) * k * H, H / 2 + s.oy * H - 0.24 * k * H, (inner + 0.06) * k * H, 0.48 * k * H)
	end
	fill()
	askPrices(function() if w.root.Parent then fill() end end)
end

return Menu
