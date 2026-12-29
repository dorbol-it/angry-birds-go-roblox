-- The challenges of an event that is finished already, on the left during the race: a box, ticked when done, and the text beside it, how far one is below 2 counts
-- (CXGSFE_InGameScreen::LayoutScreenUnpaused, UpdateChallengeProgress of 1.8.7: box 0.7 wide from the left edge, 0.25 high, its top 0.27 above the middle).
-- Ours: the size of the tick against its box, as on the results; the count stands behind the text at one place; the whole list is lower where the pause button
-- (which Roblox's own buttons push down) would lie on it.
local Screen = require(script.Parent.Screen)
local TOP, HIGH, POP = -0.27, 0.25 / 3, 0.5
local BOX = 0.0625 -- height of the little square
local BW = BOX * 112 / 74

local TaskList = {}
TaskList.__index = TaskList

-- how far: only where something is counted (OutputDisplayProgress)
local function goal(c): number?
	local n = c.Amount or c.Hits or c.BodiesToHit or c.Count or c.ObjectsDestroyed or c.NumObstacles or c.Overtake
	return if type(n) == "number" and n > 1 and not (c.DoNotPick or c.Maximum or c.Less or c.DoNotUse) then n else nil
end

function TaskList.new(gui: Instance, tasks)
	local s = Screen.new(gui)
	s.frame.Name, s.frame.ZIndex = "Tasks", 4
	local self = setmetatable({screen = s, tasks = tasks, rows = {}}, TaskList)
	for n, q in tasks.on do
		local y = TOP + (n - 0.5) * HIGH
		local x = {-0.035 + 1.5 * BW, -0.5} -- from the left edge, whatever the shape of the screen
		s:Add({id = "box" .. n, s = "tick_square", x = x, y = y - 0.2 * BOX, w = BW, h = BOX * 0.9, z = 0.1}, 10)
		s:Add({id = "tick" .. n, s = "tick", x = x, y = y - 0.01, w = BOX * 1.35, h = BOX * 1.33, z = 0.1, off = not q.done}, 14)
		s:Add({id = "text" .. n, text = q.c.text, x = {-0.035 + 2.05 * BW + 0.01, -0.5}, y = y, k = 0.035, font = 1, align = 0, wrap = 0.42, z = 0.1}, 12)
		s:Add({id = "count" .. n, text = "", x = {0.585, -0.5}, y = y, k = 0.05, font = 0, c = 0xffed61, z = 0.1}, 12)
		self.rows[n] = {q = q, done = q.done, goal = goal(q.c), t = 0}
	end
	return self
end

-- above: lower edge of what stands over it (pixels)
function TaskList:Update(dt: number, W: number, H: number, above: number)
	for n, r in self.rows do
		local q = r.q
		if q.done and not r.done then r.done, r.t = true, POP self.screen:Set("tick" .. n, {show = true}) end
		if r.t > 0 then -- comes down on its box from five times the size
			r.t = math.max(r.t - dt, 0)
			local k = r.t / POP
			self.screen:Set("tick" .. n, {grow = 1 + 4 * k, a = 1 - k})
		end
		if r.goal then self.screen:Set("count" .. n, {text = if r.done then "" else tostring(math.min(q.n, r.goal))}) end
	end
	self.screen:Move(0, math.max(above / H - 0.5 + 0.015 - TOP, 0))
	self.screen:Update(dt, W, H)
end
function TaskList:Visible(on: boolean) self.screen:Visible(on) end
function TaskList:Destroy() self.screen:Destroy() end

return TaskList