-- A menu screen or pop-up window built from Data/Layouts (the places the original code computed). Parts are asked for by their id there.
-- Ours (DERIVED): how far a pressed button shrinks, and windows growing in.
local Sound = require(script.Parent.Sound)
local Ui = require(script.Parent.Ui)
local Layouts = require(script.Parent.Data.Layouts)
local Words = require(script.Parent.Data.Text)

local Screen = {}
Screen.__index = Screen
Screen.Words = Words

-- windows: four edges in the layout, and what lies between them
local FILL = {popup_notification = "popup_notification_filling", popup_high = "popup_high_filling", popup_speech_info = "popup_speech_info_centre", board = "board_filling", popup_narrow = "popup_narrow_filling", popup_special = "popup_special_filling_red"}

local function at(v, r: number): number return if type(v) == "table" then v[1] + v[2] * r else v end
local function hex(c: number): Color3 return Color3.fromRGB(c // 65536, c // 256 % 256, c % 256) end
local FONTS = {[0] = "font", "regular", "regular", "font", "regular"}

-- only, skip: patterns of ids. Words may contain %s, %d: see Set
function Screen.new(parent: Instance, layout: string?, only: string?, skip: string?)
	local frame = Instance.new("Frame")
	frame.Name, frame.BackgroundTransparency, frame.Size = layout or "Screen", 1, UDim2.fromScale(1, 1)
	frame.Parent = parent
	local self = setmetatable({frame = frame, el = {}, list = {}, dirty = true, groups = {}, ox = 0, oy = 0, scale = 1}, Screen)
	local specs = {}
	for i, s in if layout then Layouts[layout] else {} do
		if (only and not string.find(s.id, only)) or (skip and string.find(s.id, skip)) then continue end
		if s.c == 0 and s.s and (s.a == 0.15 or (s.a == nil and string.find(s.s, "^button"))) then -- the shadow of the button before it (in one window it came without its transparency)
			for k = #specs, 1, -1 do if specs[k].s == s.s and not specs[k].shade then specs[k].shade = true break end end
			continue
		end
		local c = table.clone(s)
		c.order = i
		table.insert(specs, c)
	end
	table.sort(specs, function(a, b) return if a.z == b.z then a.order < b.order else a.z > b.z end)
	for i, s in specs do self:Add(s, i * 4) end
	for _, id in {"topbar_statistics_board", "topbar_kartplate_bronze"} do -- two halves: a hair over each other, so that no line shows between them
		if self.el[id .. "#2"] then self:Set(id, {dx = 0.0012}) self:Set(id .. "#2", {dx = -0.0012}) end
	end
	for _, s in specs do -- the paper of a window
		local stem = string.match(s.id, "^(.+)_left$")
		if stem and FILL[stem] and self.el[stem .. "_right"] then
			self.paper = {stem = stem, img = Ui.Sprite(frame, FILL[stem])}
			local low = self.el[s.id].z -- behind all four edges
			for id, e in self.el do if string.sub(id, 1, #stem + 1) == stem .. "_" then low = math.min(low, e.z) end end
			self.paper.img.ZIndex = low - 1
			-- a picture mixes with the emptiness beside it at its edges, much stretched that is a wide dark shade: only its middle; and no hairlines between the edges
			Ui.Inset(self.paper.img, 3)
			for id, e in self.el do
				if e.img and string.sub(id, 1, #stem + 1) == stem .. "_" then
					Ui.Inset(e.img, 2)
					if (id == stem .. "_left" or id == stem .. "_right") and type(e.spec.h) == "number" then e.h = e.spec.h + 0.005 end
				end
			end
			local top = self.el[stem .. "_top"]
			if stem == "popup_high" and top and type(top.spec.w) == "number" then -- ours: the side edges stood a little too far inside, which showed as steps at the corners
				self.el[stem .. "_left"].dx, self.el[stem .. "_right"].dx = -0.0012 * top.spec.w, 0.0026 * top.spec.w
			end
			break
		end
	end
	return self
end

-- a part of our own: {id, s = picture or t = name of a text or text = words, x, y, w, h, k, c, font, align, wrap}
function Screen:Add(s, z: number?)
	local e = {id = s.id, spec = s, z = z or 400, show = not s.off, text = s.text or (s.t and Words[s.t]), dx = 0, dy = 0, grow = 1}
	if s.image then -- a picture that is not from our sheets (profile pictures of players)
		e.img = Instance.new("ImageLabel")
		e.img.BackgroundTransparency, e.img.BorderSizePixel, e.img.Image, e.img.ZIndex, e.img.Name = 1, 0, s.image, e.z, s.id
		e.img.Parent = self.frame
		if s.round then
			local c = Instance.new("UICorner")
			c.CornerRadius, c.Parent = UDim.new(0.5, 0), e.img
		end
	elseif s.fill then -- one colour without a picture (a small white picture, much stretched, fades at its edges)
		e.img = Instance.new("ImageLabel")
		e.img.BorderSizePixel, e.img.BackgroundColor3, e.img.BackgroundTransparency, e.img.ZIndex, e.img.Name = 0, hex(s.c or 0), 1 - (s.a or 1), e.z, s.id
		e.img.Parent = self.frame
	elseif s.s then
		if s.shade then
			e.shade = Ui.Sprite(self.frame, s.s)
			e.shade.ImageColor3, e.shade.ImageTransparency, e.shade.ZIndex = Color3.new(), 0.85, e.z - 1
		end
		e.img = Ui.Sprite(self.frame, s.s)
		e.img.ZIndex, e.img.Name = e.z, s.id
		if s.c then e.img.ImageColor3 = hex(s.c) end
		if s.a then e.img.ImageTransparency = 1 - s.a end
		if s.fx or s.fy then self:flip(e) end
	else
		e.holder = Instance.new("Frame")
		e.holder.Name, e.holder.BackgroundTransparency, e.holder.Size, e.holder.AnchorPoint, e.holder.ZIndex = s.id, 1, UDim2.fromOffset(2, 2), Vector2.new(0.5, 0.5), e.z
		e.holder.Parent = self.frame
		e.lines = {}
	end
	self.el[s.id] = e
	table.insert(self.list, e)
	self.dirty = true
	return e
end
function Screen:flip(e)
	local i, s = e.img, e.spec
	if s.fx then i.ImageRectOffset += Vector2.new(i.ImageRectSize.X, 0) i.ImageRectSize *= Vector2.new(-1, 1) end
	if s.fy then i.ImageRectOffset += Vector2.new(0, i.ImageRectSize.Y) i.ImageRectSize *= Vector2.new(1, -1) end
end

-- change = {text, s, x, y, w, h, k, dx, dy, show, a, c, grow}; quietly nothing when the part does not exist
function Screen:Set(id: string, change)
	local e = self.el[id]
	if not e then return end
	for k, v in change do
		if k == "s" then
			if e.pic ~= v then
				e.pic = v
				Ui.SetSprite(e.img, v)
				if e.shade then Ui.SetSprite(e.shade, v) end
				self:flip(e)
			end
		elseif k == "c" then
			local c = if type(v) == "number" then hex(v) else v
			if e.img then e.img.ImageColor3 = c else e.colour = c for _, t in e.lines do t:Colour(c) end end
		elseif k == "a" then
			if e.img then e.img.ImageTransparency = 1 - v else e.alpha = v for _, t in e.lines do t:Alpha(v) end end
		elseif e[k] ~= v then
			e[k] = v
			self.dirty = true
		end
	end
end
function Screen:Show(ids: string, on: boolean) -- every part whose id fits the pattern
	for _, e in self.list do if string.find(e.id, ids) and e.show ~= on then e.show, self.dirty = on, true end end
end

-- which sound a button makes (EButtonSoundType, from the calls of the screens); all others: "forward"
local PRESSED = {arrow_back = "back", back = "back", button_cancel = "dismiss", back_up = "uptree", arrow_bird = "uptree", back_down = "downtree", ["button_round#2"] = "overlay_menu",
	button_round = "overlay_menu", buttons_daily = "overlay_menu", topbar_currency_board = "overlay_menu", topbar_energy_button = "overlay_menu", arrow_kart = "garage_out",
	popup_multi_tab = "tab_select", ["popup_multi_tab#2"] = "tab_select", button_0_green = "purchase_button"}

-- makes a part a button; members: ids that move with it. Gives the button itself
function Screen:Click(id: string, members: {string}?, pressed: () -> ())
	local e = self.el[id]
	if not e then error("no part " .. id .. " in " .. self.frame.Name) end
	local g = {main = e, k = 1, to = 1, list = {e}}
	e.group = g
	for _, m in members or {} do
		if self.el[m] then self.el[m].group = g table.insert(g.list, self.el[m]) end
	end
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.BackgroundTransparency, b.AutoButtonColor, b.ZIndex = id .. " button", "", 1, false, 2000 + e.z
	b.Parent = self.frame
	b.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then g.to = 0.88 end end)
	b.InputEnded:Connect(function(i) if i.UserInputType ~= Enum.UserInputType.MouseMovement or g.to < 1 then g.to = 1 end end)
	b.Activated:Connect(function()
		if not e.show or self.locked then return end
		Sound.Ui(PRESSED[id] or if string.find(id, "^diff%d") then "difficulty_tab" elseif string.find(id, "^buy%d") then "purchase_button" elseif string.find(id, "^plus%d") then "upgrade_tab" else "forward")
		pressed()
	end)
	g.button = b
	self.groups[id] = g
	return b
end

function Screen:Layout(W: number, H: number)
	local r = W / H
	local cx, cy = W / 2 + self.ox * H, H / 2 + self.oy * H
	for _, e in self.list do
		local s, g = e.spec, e.group
		local x, y = (e.x or at(s.x, r)) + e.dx, (e.y or at(s.y, r)) + e.dy
		local k = e.grow
		if g then
			k *= g.k
			if g.main ~= e then
				local ms = g.main.spec
				local mx, my = (g.main.x or at(ms.x, r)) + g.main.dx, (g.main.y or at(ms.y, r)) + g.main.dy
				x, y = mx + (x - mx) * g.k, my + (y - my) * g.k
			end
		end
		if self.zoom and not e.fixed then -- narrow screens: smaller, standing on the lower edge (Zoom)
			x, y, k = x * self.zoom, 0.5 + (y - 0.5) * self.zoom, k * self.zoom
		end
		x, y, k = x * self.scale, y * self.scale, k * self.scale
		local px, py = cx + x * H, cy + y * H
		local on = e.show and (not g or g.main.show)
		if e.img then
			local w, h = (e.w or at(s.w, r)) * k * H, (e.h or at(s.h, r)) * k * H
			e.img.Visible = on
			Ui.Place(e.img, px - w / 2, py - h / 2, w, h)
			e.img.Rotation = e.rot or s.rot or 0
			if s.slice then e.img.ScaleType, e.img.SliceCenter, e.img.SliceScale = Enum.ScaleType.Slice, s.slice, h / select(2, Ui.Size(s.s)) end -- its torn edges keep their shape
			if e.shade then
				e.shade.Visible = on
				Ui.Place(e.shade, px - w / 2 + 0.0047 * H, py - h / 2 + 0.0094 * H, w, h)
			end
			e.px, e.py, e.pw, e.ph = px, py, w, h
		else
			e.holder.Visible = on and e.text ~= nil and e.text ~= ""
			if e.holder.Visible then
				e.holder.Position, e.holder.Rotation = UDim2.fromOffset(math.round(px), math.round(py)), s.rot or 0
				local h = (e.k or at(s.k, r)) * k * H
				local font = FONTS[s.font or 0]
				if font == "regular" then h *= 47 / 45 end -- its lines are a little higher
				local wrap = e.wrap or s.wrap
				local list = if wrap then Ui.Wrap(e.text, wrap * k * H, h, font) else string.split(e.text, "\n")
				if e.fit then -- shrinks until it fits this width
					local w = 0
					for _, t in list do w = math.max(w, Ui.TextWidth(t, h, font)) end
					if w > e.fit * k * H then h *= e.fit * k * H / w end
				end
				local anchor = if s.align == 0 then 0 elseif s.align == 1 then 1 else 0.5
				for i = 1, math.max(#list, #e.lines) do
					local t = e.lines[i]
					if list[i] then
						if not t then
							t = Ui.Text(e.holder, e.colour or (if s.c then hex(s.c) else nil), nil, if s.c2 then hex(s.c2) else nil, font, s.font == 2)
							if e.alpha then t:Alpha(e.alpha) end
							e.lines[i] = t
						end
						t:Show(true)
						t:Set(list[i], 1, 1 + (i - (#list + 1) / 2) * h * 0.92, h, anchor)
					elseif t then t:Show(false) end
				end
			end
		end
	end
	for _, g in self.groups do
		local e = g.main
		g.button.Visible = e.show and not e.dead
		if e.show then local more = (e.reach or 0) * H * self.scale Ui.Place(g.button, e.px - e.pw / g.k / 2 - more, e.py - e.ph / g.k / 2, e.pw / g.k + more, e.ph / g.k) end -- reach: that much further to the left
	end
	local p = self.paper
	if p then
		local l, q = self.el[p.stem .. "_left"], self.el[p.stem .. "_right"]
		local x0, x1 = l.px + l.pw / 2 - 1, q.px - q.pw / 2 + 1
		p.img.Visible = l.show
		local more = if p.stem == "popup_special" then 0.05 * H * self.scale else 0 -- the inner edge of this frame is ragged and clear
		Ui.Place(p.img, x0 - 2 - more, l.py - l.ph / 2 - 3 - more, x1 - x0 + 4 + 2 * more, l.ph + 6 + 2 * more)
	end
end

-- call every frame while it is shown
function Screen:Update(dt: number, W: number, H: number)
	for _, g in self.groups do
		if g.k ~= g.to then
			g.k += math.clamp(g.to - g.k, -1.6 * dt, 1.6 * dt)
			self.dirty = true
		end
	end
	if self.shown == nil then self.shown = true end
	if self.dirty or self.W ~= W or self.H ~= H then
		self.dirty, self.W, self.H = false, W, H
		self:Layout(W, H)
	end
end
function Screen:Move(x: number, y: number, scale: number?) if self.ox ~= x or self.oy ~= y or (scale and scale ~= self.scale) then self.ox, self.oy, self.scale, self.dirty = x, y, scale or self.scale, true end end
-- everything but the parts marked "fixed" becomes smaller towards the middle of the lower edge
function Screen:Zoom(z: number) if self.zoom ~= z then self.zoom, self.dirty = z, true end end
function Screen:Visible(on: boolean) self.frame.Visible = on end
function Screen:Destroy() self.frame:Destroy() end

return Screen
