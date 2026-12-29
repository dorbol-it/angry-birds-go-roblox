-- Drawing helpers for menus and HUD: original sprites and the original font. Sizes are in pixels.
local Sprites = require(script.Parent.Data.Sprites)
local Glyphs = require(script.Parent.Data.Glyphs)
local Images = require(script.Parent.Data.Images)

local Ui = {}

local function place(o, x, y, w, h) o.Position, o.Size = UDim2.fromOffset(math.round(x), math.round(y)), UDim2.fromOffset(math.round(w), math.round(h)) end
Ui.Place = place

function Ui.Size(name: string): (number, number)
	local s = Sprites[name]
	return s[6], s[7]
end

function Ui.SetSprite(img: ImageLabel | ImageButton, name: string)
	local s = Sprites[name]
	img.Image = Images[s[1]]
	-- the halves of the kart plate meet at their right edge: without its last pixels, which mix with the emptiness beside them into a dark line
	local cut = if string.find(name, "^topbar_kartplate") or name == "topbar_statistics_board" then 2 else 0
	img.ImageRectOffset, img.ImageRectSize = Vector2.new(s[2], s[3]), Vector2.new(s[4] - cut, s[5])
end

-- leaves out so many pixels at every edge of a picture: there it mixes with the emptiness beside it, which shows as hairlines between pieces and, stretched, as wide shades
function Ui.Inset(img: ImageLabel | ImageButton, px: number)
	local o, s = img.ImageRectOffset, img.ImageRectSize
	local d = Vector2.new(px * math.sign(s.X), px * math.sign(s.Y))
	img.ImageRectOffset, img.ImageRectSize = o + d, s - d * 2
end

function Ui.Sprite(parent: Instance, name: string, class: string?)
	local i = Instance.new(class or "ImageLabel")
	i.BackgroundTransparency, i.BorderSizePixel, i.Name = 1, 0, name
	if class == "ImageButton" then i.AutoButtonColor = false end
	Ui.SetSprite(i, name)
	i.Parent = parent
	return i
end

-- Text in the original font; bottom: the colour at the foot of the letters when it runs from one colour to another. anchor: 0 = x is the left edge, 0.5 = the middle, 1 = the right edge; y is the middle of the line.
local Text = {}
Text.__index = Text
-- font: "big" has sharper letters for very large text, but only a few of them; "regular" is the thinner second font (see tools/sheets.js). bare: no outline
function Ui.Text(parent: Instance, colour: Color3?, outline: Color3?, bottom: Color3?, font: string?, bare: boolean?)
	local f = Instance.new("Frame")
	f.BackgroundTransparency, f.Size, f.Name = 1, UDim2.fromScale(1, 1), "Text"
	f.Parent = parent
	return setmetatable({frame = f, font = font or "font", fill = {}, edge = {}, colour = colour or Color3.new(1, 1, 1), bottom = bottom, bare = bare, outline = outline or Color3.new(0, 0, 0)}, Text)
end
local function advance(F, code: number): number
	local g = F.Glyphs[code]
	return if not g then F.Line * 0.3 elseif code == 32 then F.Line * 0.22 else g[5] + F.Pad / 3
end
function Ui.TextWidth(text: string, height: number, font: string?): number
	local F, w = Glyphs[font or "font"], 0
	for i = 1, #text do w += advance(F, string.byte(text, i)) end
	return w * height / F.Line
end
function Text:Set(text: string, x: number, y: number, height: number, anchor: number?)
	local key = `{text}|{math.round(x)}|{math.round(y)}|{math.round(height * 4)}|{anchor}`
	if key == self.key then return end
	self.key = key
	local F = Glyphs[self.font]
	local k = height / F.Line
	local pen, n = x - Ui.TextWidth(text, height, self.font) * (anchor or 0.5), 0
	for i = 1, #text do
		local code = string.byte(text, i)
		local g = F.Glyphs[code]
		if g and g[3] > 0 then
			n += 1
			for layer, list in {self.edge, self.fill} do
				if layer == 1 and self.bare then continue end
				local l = list[n]
				if not l then
					l = Instance.new("ImageLabel")
					l.BackgroundTransparency, l.ZIndex = 1, layer
					l.Image, l.ImageColor3 = Images[self.font .. (if layer == 1 then "_outline" else "_fill")], if layer == 1 then self.outline elseif self.bottom then Color3.new(1, 1, 1) else self.colour
					if layer == 2 and self.bottom then
						local g = Instance.new("UIGradient")
						g.Color, g.Rotation = ColorSequence.new(self.colour, self.bottom), 90
						g.Parent = l
					end
					l.ImageTransparency = 1 - (self.alpha or 1)
					l.Parent = self.frame
					list[n] = l
				end
				l.ImageRectOffset, l.ImageRectSize = Vector2.new(g[1], g[2]), Vector2.new(g[3], g[4])
				l.Position = UDim2.fromOffset(pen - F.Pad * k, y - g[4] * k / 2)
				l.Size = UDim2.fromOffset(g[3] * k, g[4] * k)
				l.Visible = true
			end
		end
		pen += advance(F, code) * k
	end
	for i = n + 1, #self.fill do
		self.fill[i].Visible = false
		if self.edge[i] then self.edge[i].Visible = false end
	end
end
function Text:Colour(c: Color3)
	self.colour = c
	for _, l in self.fill do l.ImageColor3 = c end
end
-- breaks a text into lines of at most this many pixels
function Ui.Wrap(text: string, width: number, height: number, font: string?): {string}
	local out = {}
	for _, para in string.split(text, "\n") do
		local line = ""
		for _, word in string.split(para, " ") do
			local try = if line == "" then word else line .. " " .. word
			if line ~= "" and Ui.TextWidth(try, height, font) > width then
				table.insert(out, line)
				line = word
			else line = try end
		end
		table.insert(out, line)
	end
	return out
end
function Text:Show(on: boolean) self.frame.Visible = on end
function Text:Alpha(a: number) -- 1 = solid
	if a == self.alpha then return end
	self.alpha = a
	for _, list in {self.edge, self.fill} do for _, l in list do l.ImageTransparency = 1 - a end end
end

-- Two copies of one shine turning in opposite directions, one radian a second (CRotatingShines)
local Shine = {}
Shine.__index = Shine
function Ui.Shine(parent: Instance, alpha: number, z: number)
	local self = setmetatable({a = Ui.Sprite(parent, "selection"), b = Ui.Sprite(parent, "selection02"), angle = 0}, Shine)
	for _, s in {self.a, self.b} do s.ImageTransparency, s.ZIndex = 1 - alpha, z end
	return self
end
-- x, y: the middle
function Shine:Update(dt: number, on: boolean, x: number, y: number, size: number)
	self.a.Visible, self.b.Visible = on, on
	if not on then return end
	self.angle += math.deg(dt)
	for _, s in {self.a, self.b} do place(s, x - size / 2, y - size / 2, size, size) end
	self.a.Rotation, self.b.Rotation = self.angle, -self.angle
end

return Ui
