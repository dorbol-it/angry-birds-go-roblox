-- The pause menu (CXGSFE_InGameScreen::LayoutScreenPaused, UpdatePauseMenuPosition): a board slides in from the left, 0.27 of the screen wide,
-- with buttons under each other (without the one for tilt steering: our choice). Ours (DERIVED): how fast it slides, the size of the pictures on the buttons, and the note at the bottom.
local Sound = require(script.Parent.Sound)
local Ui = require(script.Parent.Ui)
local SLIDE, PAPER = 0.25, Color3.fromHex("eeddcc") -- hud/board_center.png
-- what it does, button, picture, height, place (share of the usable height above the middle)
local BUTTONS = {
	{"continue", "button_round_green", "button_continue", 0.15, 1.1},
	{"restart", "button_2_a", "ico_restart", 0.15, 0.8},
	{"volume", "button_2_a", "ico_volume", 0.09, 0.5},
	{"events", "button_2_a", "ico_events", 0.15, 0.2},
}

local PauseMenu = {}
PauseMenu.__index = PauseMenu

-- pressed(name) is called when a button is used
function PauseMenu.new(gui: ScreenGui, pressed: (string) -> ())
	local root = Instance.new("TextButton") -- takes every touch while it is open
	root.Name, root.Text, root.AutoButtonColor, root.BackgroundTransparency, root.Size, root.Visible = "Pause", "", false, 1, UDim2.fromScale(1, 1), false
	root.ZIndex = 15
	root.Parent = gui
	local page = Instance.new("Frame")
	page.Name, page.BackgroundTransparency, page.Size = "Board", 1, UDim2.fromScale(1, 1)
	page.Parent = root
	local self = setmetatable({root = root, page = page, open = false, k = 0, buttons = {}, note = 0}, PauseMenu)
	self.fill = Instance.new("Frame")
	self.fill.Name, self.fill.BackgroundColor3, self.fill.BorderSizePixel = "Paper", PAPER, 0
	self.fill.Parent = page
	self.side = Ui.Sprite(page, "board_side") -- drawn mirrored
	self.side.ZIndex = 2
	self.side.ImageRectOffset += Vector2.new(self.side.ImageRectSize.X - 2, 0) -- without the last columns: they would show as a line
	self.side.ImageRectSize = Vector2.new(2 - self.side.ImageRectSize.X, self.side.ImageRectSize.Y)
	for i, b in BUTTONS do
		local s = Ui.Sprite(page, b[2], "ImageButton")
		s.Name, s.ZIndex = b[1], 3
		local icon = Ui.Sprite(s, b[3])
		icon.ZIndex = 4
		s.Activated:Connect(function() if self.open then Sound.Ui(if b[1] == "continue" then "slide_out" else "enter") pressed(b[1]) end end)
		self.buttons[i] = {back = s, icon = icon, def = b}
	end
	self.text = Ui.Text(root)
	self.text.frame.ZIndex = 5
	return self
end

function PauseMenu:Open(on: boolean) self.open, self.note = on, 0 end
function PauseMenu:Sound(on: boolean) Ui.SetSprite(self.buttons[3].icon, if on then "ico_volume" else "ico_volume_off") end
function PauseMenu:Say(text: string) self.message, self.note = text, 2 end

function PauseMenu:Update(dt: number, W: number, H: number)
	self.k = math.clamp(self.k + (if self.open then dt else -dt) / SLIDE, 0, 1)
	self.root.Visible = self.k > 0
	if self.k == 0 then return end
	local place = Ui.Place
	local board, sw, sh = 0.27 * W, Ui.Size("board_side")
	local w = H * sw / sh
	self.page.Position = UDim2.fromOffset(math.round((board * 1.01 + w) * (self.k - 1)), 0)
	local edge = math.round(board * 1.01 - w / 2)
	place(self.fill, 0, 0, edge + w * 0.15, H)
	place(self.side, edge - 1, 0, w, H)
	local usable = H - 0.1 * H - 1.5 * 0.15 * H
	for _, b in self.buttons do
		local bw, bh = Ui.Size(b.def[2])
		local iw, ih = Ui.Size(b.def[3])
		local k = b.def[4] * H / bh
		place(b.back, board / 2 - bw * k / 2, H - b.def[5] * usable - bh * k / 2, bw * k, bh * k)
		place(b.icon, (bw - iw * 0.9) * k / 2, (bh - ih * 0.9) * k / 2, iw * k * 0.9, ih * k * 0.9)
	end
	self.note = math.max(self.note - dt, 0)
	self.text:Show(self.note > 0)
	if self.note > 0 then self.text:Set(self.message, (W + board) / 2, 0.85 * H, 0.06 * H) end
end

return PauseMenu
