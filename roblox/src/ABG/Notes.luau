-- Pop-up windows over a screen (CNotificationBaseRender and its kinds), one after the other. Places from Data/Layouts ("note_...").
-- Ours (DERIVED): the darkening behind them and how they grow in.
local Sound = require(script.Parent.Sound)
local Screen = require(script.Parent.Screen)
local Ui = require(script.Parent.Ui)
local Gift = require(script.Parent.Gift)
local UiFx = require(script.Parent.UiFx)
-- congratulations: the picture the stars fly from (CNotificationCongratulations::SetupVFX, ItemCelebration)
local CHEER = {gained = "currency_gems", newbird = "character_red", levelup = "notification_kart", maxed = "notification_kart", newtrack = "CONGRATULATIONS"}

local Notes = {}
Notes.__index = Notes

-- ours: small corrections of the original places. The arrow lies behind the paper, the tick on it instead of over its edge, words stay in their cards
local function tidy(s, layout: string)
	local el = s.el
	if el.notification_arrow then el.notification_arrow.img.ZIndex = 1 end
	local ok = el.button_confirm
	for id, e in el do
		if ok and string.find(id, "^popup_.*_bottom$") then
			local over = (e.spec.y + e.spec.h * 0.3) - (ok.spec.y + ok.spec.h / 2)
			if over < 0 then s:Set("button_confirm", {dy = if layout == "newepisode" then -0.035 else over}) end
			break
		end
	end
	if layout == "gained" then -- the number and its picture side by side
		local text, pic = el.text, el.currency_gems
		local w, pw = Ui.TextWidth(text.text or "", text.spec.k, "font"), pic.w or pic.spec.w
		local all = w + 0.015 + pw
		s:Set("text", {x = (w - all) / 2})
		s:Set("currency_gems", {x = (all - pw) / 2})
	elseif layout == "refill" then
		s:Set("currency_gems", {dx = -0.014})
		s:Set("text", {dx = 0.01})
	elseif layout == "slalom" then -- one line, above the tick
		el.MODE_SLALOM_DESC.spec.wrap = nil
		s:Set("MODE_SLALOM_DESC", {fit = 0.46, dy = -0.012})
	elseif layout == "funds" then s:Set("NOTIFICATION_CANNOT_AFFORD_HEADER", {dx = -0.025, fit = 0.32})
	elseif layout == "powerups" then
		for _, id in {"POWERUP_KINGSLING", "POWERUP_AUTOREPAIR", "IAP_PW03", "POWERUP_TARGETCAR"} do s:Set(id, {dy = 0.02}) end
		for _, id in {"ico_kingslinghshot", "ico_autorepair", "ico_energyboost", "ico_target"} do s:Set(id, {dy = 0.017}) end
		for _, id in {"POWERUP_DESC_KING_SLING", "IAP_PW02_DESC", "IAP_PW03_DESC", "POWERUP_DESC_TARGETCAR"} do s:Set(id, {dy = 0.012, fit = 0.225}) end
	elseif layout == "newepisode" then
		s:Set("NOTIFICATION_NEW_EPISODE_PLURAL", {x = -0.01675, y = -0.085, wrap = 0.56, fit = 0.5})
		s.el.NOTIFICATION_NEW_EPISODE_PLURAL.spec.rot = -2.6
		s:Set("NOTIFICATION_UNLOCK_EPISODES_TEXT", {y = 0.02, wrap = 0.56, k = 0.034})
	end
end

function Notes.new(gui: ScreenGui, z: number)
	local root = Instance.new("TextButton") -- takes every touch while one is open
	root.Name, root.Text, root.AutoButtonColor, root.BorderSizePixel, root.BackgroundColor3, root.Size, root.Visible, root.ZIndex = "Notes", "", false, 0, Color3.new(), UDim2.fromScale(1, 1), false, z
	root.Parent = gui
	return setmetatable({root = root, queue = {}}, Notes)
end

-- set = {id = change}, click = {id = function}, members = {id = {ids that move with it}}, hide = pattern, cancel = with the cross; every button closes the window first
function Notes:Open(layout: string, o)
	table.insert(self.queue, {layout = layout, o = o or {}})
	if not self.screen then self:next_() end
end
function Notes:next_()
	local q = table.remove(self.queue, 1)
	if not q then self.root.Visible = false return end
	local o = q.o
	if q.layout == "gift" then -- not a window but the scene with the box; o: {list, box}
		self.t, self.root.Visible, self.cheer, self.stars, self.o = 0, true, nil, nil, o
		self.screen = Gift.new(self.root, o.list, o.box, function() self.screen:Destroy() self.screen = nil self:next_() end)
		return
	end
	local s = Screen.new(self.root, "note_" .. q.layout, nil, o.hide)
	self.screen, self.t, self.root.Visible = s, 0, true
	Sound.Ui(if q.layout == "levelup" or q.layout == "maxed" then "popup_guidance" else "popup_generic")
	for id, change in o.set or {} do s:Set(id, change) end
	tidy(s, q.layout)
	self.cheer, self.stars = nil, nil
	if CHEER[q.layout] then
		Sound.Ui("result_score_box")
		self.song = Sound.Ui("celebration_loop")
		self.cheer = s.el[CHEER[q.layout]]
		if self.cheer then self.stars = UiFx.new(s.frame, math.max(self.cheer.z - 1, 1)) end
	end
	local function close(f)
		return function()
			if self.screen ~= s then return end
			if self.song then self.song:Stop(0.3) self.song = nil end
			if q.layout == "gained" then Sound.Ui("currency_transfer") end
			self.cheer, self.stars = nil, nil
			s:Destroy()
			self.screen = nil
			self:next_()
			if f then f() end
		end
	end
	for id, f in o.click or {} do if s.el[id] then s:Click(id, (o.members or {})[id], close(f)) end end
	if s.el.button_cancel then
		s:Set("button_cancel", {show = o.cancel ~= nil})
		if o.cancel then s:Click("button_cancel", nil, close(o.cancel)) end
	end
	self.o = o
end
function Notes:Busy(): boolean return self.screen ~= nil end
function Notes:Clear()
	self.queue = {}
	self.cheer, self.stars = nil, nil
	if self.song then self.song:Stop() self.song = nil end
	if self.screen then self.screen:Destroy() self.screen = nil end
	self.root.Visible = false
end

function Notes:Update(dt: number, W: number, H: number)
	local s = self.screen
	if not s then return end
	self.t += dt
	local k = math.clamp(self.t / 0.22, 0, 1)
	self.root.BackgroundTransparency = 1 - 0.55 * k
	s:Move(0, 0, 1 - 0.35 * (1 - k) ^ 2 + 0.06 * math.sin(k * math.pi))
	if self.o.tick then self.o.tick(s, self.t) end
	s:Update(dt, W, H)
	if self.stars then
		if self.cheer and self.cheer.px and self.t > 0.2 then self.stars:Play("fe_fx/itemcelebration", self.cheer.px, if self.cheer.py < H * 0.35 then H * 0.45 else self.cheer.py) self.cheer = nil end
		self.stars:Update(dt, H)
	end
end

return Notes
