-- The first thing a player sees: the title picture of 1.8.7 (splash_cmp) with a bar, until the menus are there (ABG.Loader says how far it is).
-- It stands in ReplicatedFirst, so it can use nothing of the game itself.
local ContentProvider, Players, ReplicatedFirst = game:GetService("ContentProvider"), game:GetService("Players"), game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local PICTURE, W, H = {{"0", 0, 0, 1024, 1024}, {"0", 1024, 0, 1024, 1024}, {"0", 0, 1024, 1024, 126}, {"0", 1024, 1024, 1024, 126}}, 2048, 1150
local MOST = 60 -- seconds; then the game shows itself whatever is missing
local me = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name, gui.ScreenInsets, gui.ResetOnSpawn, gui.DisplayOrder, gui.ClipToDeviceSafeArea = "Splash", Enum.ScreenInsets.None, false, 1000, false -- also beside the notch of a phone
local back = Instance.new("TextButton") -- takes every touch
back.Text, back.AutoButtonColor, back.BorderSizePixel, back.BackgroundColor3, back.Size, back.ClipsDescendants = "", false, 0, Color3.fromRGB(246, 178, 20), UDim2.fromScale(1, 1), true
back.Parent = gui
local all = Instance.new("CanvasGroup")
all.BackgroundTransparency, all.Size = 1, UDim2.fromScale(1, 1)
all.Parent = back
local parts = {}
for i, p in PICTURE do
	local l = Instance.new("ImageLabel")
	l.BackgroundTransparency, l.BorderSizePixel, l.Image = 1, 0, "rbxassetid://" .. p[1]
	l.ImageTransparency = 1 -- all four at once, see below
	l.Parent = all
	parts[i] = l
end
local frame = Instance.new("Frame")
frame.BackgroundColor3, frame.BorderSizePixel, frame.AnchorPoint, frame.ZIndex = Color3.fromRGB(48, 62, 72), 0, Vector2.new(0.5, 0.5), 2
frame.Parent = all
local hole = Instance.new("Frame")
hole.BackgroundColor3, hole.BorderSizePixel, hole.ZIndex = Color3.fromRGB(94, 78, 6), 0, 3
hole.Parent = frame
local bar = Instance.new("Frame")
bar.BackgroundColor3, bar.BorderSizePixel, bar.Size, bar.ZIndex = Color3.fromRGB(255, 214, 0), 0, UDim2.fromScale(0, 1), 4
bar.Parent = hole
local function layout()
	local size = gui.AbsoluteSize
	if size.X < 1 then return end
	local k = math.max(size.X / W, size.Y / H) -- fills the screen; what is too much is cut off at the sides, or below
	local x0, y0 = math.floor((size.X - W * k) / 2), math.floor((size.Y - H * k) * 0.1) -- the name of the game stays whole
	for i, p in PICTURE do
		local x, y = math.floor(p[2] * k), math.floor(p[3] * k)
		parts[i].Position, parts[i].Size = UDim2.fromOffset(x0 + x, y0 + y), UDim2.fromOffset(math.ceil((p[2] + p[4]) * k) - x, math.ceil((p[3] + p[5]) * k) - y)
	end
	local h = size.Y
	local edge = math.max(math.round(h * 0.008), 2)
	frame.Position, frame.Size = UDim2.fromScale(0.5, 0.92), UDim2.fromOffset(math.round(h * 0.62), math.round(h * 0.045))
	hole.Position, hole.Size = UDim2.fromOffset(edge, edge), UDim2.new(1, -2 * edge, 1, -2 * edge)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
gui.Parent = me:WaitForChild("PlayerGui")
layout()
task.spawn(function() -- Roblox's own screen stays until the picture is there, at most 3 s
	local got = false
	task.spawn(function() pcall(function() ContentProvider:PreloadAsync(parts) end) got = true end)
	local from = os.clock()
	while not got and os.clock() - from < 3 do task.wait() end
	for _, l in parts do l.ImageTransparency = 0 end
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local shown, from = 0, os.clock()
while not me:GetAttribute("Loaded") and os.clock() - from < MOST do
	local dt = task.wait()
	local goal = math.max(me:GetAttribute("LoadShare") or 0, math.min((os.clock() - from) * 0.02, 0.15)) -- a little life before the first news
	shown += (goal - shown) * math.min(6 * dt, 1)
	bar.Size = UDim2.fromScale(math.clamp(shown, 0, 1), 1)
end
bar.Size = UDim2.fromScale(1, 1)
task.wait(0.1)
back.Active, back.BackgroundTransparency = false, 1
local t = TweenService:Create(all, TweenInfo.new(0.35), {GroupTransparency = 1})
t:Play()
t.Completed:Wait()
gui:Destroy()
