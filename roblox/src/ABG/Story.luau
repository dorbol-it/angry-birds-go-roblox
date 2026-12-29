-- A slideshow (CXGSFE_SlideShowScreen of 1.8.7): pictures that slide in after each other on a dark ground, then a button to go on.
-- Ours (DERIVED): the button also answers to a tap anywhere once it is there, and a tap before that shows everything at once.
local Sound = require(script.Parent.Sound)
local Screen = require(script.Parent.Screen)
local Stories = require(script.Parent.Data.Stories)
local Ui = require(script.Parent.Ui)

local Story = {}
Story.__index = Story

function Story.Has(name: string): boolean return Stories[name] ~= nil end

function Story.new(gui: ScreenGui, name: string, done: () -> ())
	local root = Instance.new("TextButton")
	root.Name, root.Text, root.AutoButtonColor, root.BorderSizePixel, root.BackgroundColor3, root.Size, root.ZIndex = "Story", "", false, 0, Color3.fromRGB(56, 50, 60), UDim2.fromScale(1, 1), 80
	root.ClipsDescendants = true
	root.Parent = gui
	-- CMusicController::OnCutsceneBegin
	Sound.Music(if string.find(name, "outro") then "ABY_music_cutscene_boss_outro" elseif string.find(name, "boss") or string.find(name, "episode") then "ABY_music_cutscene_boss_intro" else "ABY_music_cutscene_ftue")
	local self = setmetatable({root = root, slides = {}, t = 0, last = 0, done = done}, Story)
	for i, slide in Stories[name] do
		local img = Ui.Sprite(root, slide[1])
		img.ZIndex = i
		self.slides[i] = {img = img, stops = slide}
		self.last = math.max(self.last, slide[#slide][1])
	end
	self.foot = Screen.new(root)
	self.foot.frame.ZIndex = 90
	self.foot:Add({id = "on", s = "button_1", x = {-0.17228, 0.5}, y = 0.38586, w = 0.28714, h = 0.19024, z = 0.1, shade = true, off = true}, 10)
	self.foot:Add({id = "onpic", s = "button_ffwd", x = {-0.17228, 0.5}, y = 0.38586, w = 0.10182, h = 0.12315, z = 0.1, off = true}, 12)
	self.foot:Click("on", {"onpic"}, function() self:Close() end)
	root.Activated:Connect(function() if self.t >= self.last then self:Close() else self.t = self.last end end)
	return self
end
function Story:Close()
	if self.closed then return end
	self.closed = true
	self.root:Destroy()
	Sound.Music("ABY_music_main_menu") -- OnFrontendMusicChange
	self.done()
end

function Story:Update(dt: number, W: number, H: number)
	if self.closed then return end
	self.t += dt
	for _, s in self.slides do
		local a, b, k = s.stops[2], s.stops[2], 0
		for i = 3, #s.stops do
			if self.t < s.stops[i][1] then
				b = s.stops[i]
				k = math.clamp((self.t - a[1]) / math.max(b[1] - a[1], 1e-3), 0, 1)
				break
			end
			a, b = s.stops[i], s.stops[i]
		end
		local function mix(n: number): number return a[n] + (b[n] - a[n]) * k end
		local w, h = Ui.Size(s.stops[1])
		local th = mix(4) * H
		local tw = th * w / h
		s.img.Visible = th > 1
		s.img.ImageTransparency = 1 - mix(5)
		Ui.Place(s.img, W / 2 + mix(2) * H * 4 / 3 - tw / 2, H / 2 + mix(3) * H - th / 2, tw, th)
	end
	local on = self.t >= self.last
	self.foot:Set("on", {show = on})
	self.foot:Set("onpic", {show = on})
	self.foot:Update(dt, W, H)
end

return Story
