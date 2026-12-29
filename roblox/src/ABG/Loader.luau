-- Fetches pictures and models before they are seen. Ours: the original has everything on the device; in Roblox it comes over the network the first time, and what was not asked
-- for beforehand is grey or missing for a moment. Fetched is not enough: a piece is only unpacked when it is drawn for the first time, and that takes up to a second. So everything
-- is drawn once before it is needed (warm), and stays ready from then on.
-- Steps: what the menus need, behind the title picture; then everything else, still behind it, with a button to skip that (Start); after skipping it goes on quietly in the menus;
-- what a race needs, behind the loading screen (Get).
local ContentProvider, Players, RunService = game:GetService("ContentProvider"), game:GetService("Players"), game:GetService("RunService")
local Images = require(script.Parent.Data.Images)
local FxTextures, Sprites = require(script.Parent.Data.FxTextures), require(script.Parent.Data.Sprites)
local Sound, Ui, Words = require(script.Parent.Sound), require(script.Parent.Ui), require(script.Parent.Data.Text)
local Loader = {}
local STALL = 5 -- seconds without anything new: it goes on without the rest (PreloadAsync never returns while Studio's window is covered)

local done, asked = {}, {} -- things (instances or picture ids) that are there, or on their way
-- some textures fail as part of a model and stay black; asked for as pictures they arrive, and are set again (PROBLEMS.md)
local function again(thing: Instance)
	local failed, pictures = {}, {}
	for _, p in thing:GetDescendants() do
		if p:IsA("MeshPart") and p.TextureID ~= "" and ContentProvider:GetAssetFetchStatus(p.TextureID) == Enum.AssetFetchStatus.Failure then
			if not failed[p.TextureID] then
				local l = Instance.new("ImageLabel")
				l.Image = p.TextureID
				failed[p.TextureID] = {}
				table.insert(pictures, l)
			end
			table.insert(failed[p.TextureID], p)
		end
	end
	if #pictures == 0 then return end
	pcall(function() ContentProvider:PreloadAsync(pictures) end)
	for id, parts in failed do for _, p in parts do p.TextureID = "" p.TextureID = id end end
end
-- Waits until what stands before the camera has been drawn whole: at least so long, and until nothing is on its way any more
function Loader.Drawn(least: number, most: number)
	local from, quiet = os.clock(), 0
	while os.clock() - from < most and (quiet < 0.3 or os.clock() - from < least) do
		local dt = RunService.Heartbeat:Wait()
		quiet = if ContentProvider.RequestQueueSize == 0 then quiet + dt else 0
	end
end
-- ---- drawing everything once. Copies stand close before the camera, almost transparent (0.99): each mesh small, each texture once large, so that it comes sharp.
-- covered: a picture lies over the whole screen, so more may be drawn at once. Afterwards the copies are kept, tiny and far away: what nothing in the world uses is thrown out again
-- as soon as enough other things have come (each kart was missing for half a second again).
local GRID, TIME, FRAMES, NEAR = {small = 10, big = 2}, 0.5, 8, 3 -- pieces in the height of the screen; how long each is drawn; studs before the camera
local STORE = Vector3.new(0, 20000, 0) -- above everything
local known, stage, holder, store, covered = {}, {small = {}, big = {}}, nil, nil, false
function Loader.Covered(on: boolean) covered = on end
local function step()
	local camera, parts, frames = workspace.CurrentCamera, {}, {}
	local tall = 2 * NEAR * math.tan(math.rad(camera.FieldOfView) / 2)
	for kind, list in stage do
		local g = GRID[kind]
		local wide = math.ceil(g * 1.3)
		for i, q in list do
			q.frames += 1
			if q.frames > FRAMES and os.clock() > q.till then
				q.part.Size, q.part.CFrame = q.size * 0.05, CFrame.new(STORE)
				q.part.Parent = store
				q.done, list[i] = true, nil
				continue
			end
			q.part.Size = q.size * (tall / g * 0.9)
			table.insert(parts, q.part)
			table.insert(frames, camera.CFrame * CFrame.new(((i - 1) % wide - (wide - 1) / 2) / g * tall, ((i - 1) // wide % g - (g - 1) / 2) / g * tall, -NEAR))
		end
	end
	if #parts > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
end
local function put(src: MeshPart, kind: string)
	local list, cells, at = stage[kind], GRID[kind] * math.ceil(GRID[kind] * 1.3), nil
	while true do
		for i = 1, cells * (if covered then 4 else 1) do if not list[i] then at = i break end end
		if at then break end
		RunService.Heartbeat:Wait()
	end
	if not holder then
		holder = Instance.new("Folder")
		holder.Name, holder.Parent = "Drawn", workspace
		store = Instance.new("Folder")
		store.Name, store.Parent = "Kept", workspace
		RunService:BindToRenderStep("ABGLoader", Enum.RenderPriority.Camera.Value + 2, step)
	end
	local c = src:Clone()
	for _, x in c:GetChildren() do if not x:IsA("SurfaceAppearance") and not x:IsA("Bone") then x:Destroy() end end
	c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow, c.Transparency = true, false, false, false, false, 0.99
	local q = {part = c, size = src.Size / math.max(src.Size.X, src.Size.Y, src.Size.Z), frames = 0, till = os.clock() + TIME}
	c.Size, list[at] = q.size * 0.01, q
	c.Parent = holder
	return q
end
local function warm(thing: Instance)
	local last
	local function piece(p)
		if not p:IsA("MeshPart") then return end
		local texture = if p:FindFirstChildWhichIsA("SurfaceAppearance") then "look of " .. p.MeshId else p.TextureID -- a game may not read the pictures of a SurfaceAppearance
		if not known[p.MeshId] then known[p.MeshId] = true last = put(p, "small") end
		if texture ~= "" and not known[texture] then known[texture] = true last = put(p, "big") end
	end
	piece(thing)
	for _, p in thing:GetDescendants() do piece(p) end
	while last and not last.done do RunService.Heartbeat:Wait() end
end

local function fetch(thing)
	if done[thing] then return end
	if asked[thing] then while not done[thing] do task.wait() end return end
	asked[thing] = true
	pcall(function() ContentProvider:PreloadAsync({thing}) end)
	if typeof(thing) == "Instance" and not thing:IsA("GuiObject") then
		again(thing)
		warm(thing)
	end
	done[thing] = true
end
function Loader.Has(thing): boolean return thing == nil or done[thing] == true end
-- these are wanted next: all at once, before everything that still waits
function Loader.Soon(list: {Instance}) for _, thing in list do if not asked[thing] then task.spawn(fetch, thing) end end end

-- Fetches a list, several at once, and waits: at most so many seconds, or until nothing has come for a while. share(0..1) tells how far it is
function Loader.Get(list: {any}, most: number, share: ((number) -> ())?, at_once: number?): boolean
	local n, got, next_, last = #list, 0, 0, os.clock()
	if n == 0 then return true end
	local from = last
	for _ = 1, math.min(at_once or 12, n) do
		task.spawn(function()
			while next_ < n do
				next_ += 1
				fetch(list[next_])
				got += 1
				last = os.clock()
			end
		end)
	end
	while got < n and os.clock() - last < STALL and os.clock() - from < most do
		if share then share(got / n) end
		task.wait()
	end
	if share then share(1) end
	return got >= n
end

-- ---- the sheets of the menus and the race. They stay drawn as single dots in a corner: a picture that is not drawn anywhere is thrown out again and would come late the next time
local held, corner = {}, nil
local PART = {menu = {"^menu", "^garage", "^font", "^regular", "^big", "^loading", "^online", "^extra"}, race = {"^race", "^font", "^regular", "^big"}}
local function sheets(part: string): {any}
	if not corner then
		corner = Instance.new("ScreenGui")
		corner.Name, corner.IgnoreGuiInset, corner.ResetOnSpawn, corner.DisplayOrder = "Held", true, false, -100
		corner.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
	local list = {}
	for name, id in Images do
		local mine = false
		for _, p in PART[part] do if string.find(name, p) then mine = true end end
		if not mine then continue end
		if not held[name] then
			local l = Instance.new("ImageLabel")
			l.Name, l.BackgroundTransparency, l.ImageTransparency, l.Size, l.Position, l.Image = name, 1, 0.98, UDim2.fromOffset(1, 1), UDim2.fromOffset(#corner:GetChildren(), 0), id
			l.Parent = corner
			held[name] = l
		end
		table.insert(list, held[name])
	end
	return list
end
function Loader.Hold(part: string): {any} -- "menu" or "race"
	local list = sheets(part)
	for name, l in held do
		local on = false
		for _, p in PART[part] do if string.find(name, p) then on = true end end
		l.Visible = on
	end
	return list
end

local function karts(props: Instance, names: {string}): {any}
	local list = {}
	for _, n in names do table.insert(list, props:FindFirstChild(n)) end
	return list
end

-- ---- everything that is not needed at once: one row of things, taken by many while the title picture lies over it, and by a few, never during a race, afterwards
local queue, at, got, last, hurry = {}, 0, 0, 0, false
local function work(rest: () -> boolean)
	last = os.clock()
	for n = 1, 24 do
		task.spawn(function()
			while at < #queue do
				if not hurry and (n > 3 or not rest()) then task.wait(0.5) continue end
				at += 1
				fetch(queue[at])
				got += 1
				last = os.clock()
				RunService.Heartbeat:Wait()
			end
		end)
	end
end

-- the button, over the title picture (Splash)
local function skipButton(): (() -> boolean, () -> ())
	local gui, pressed = Instance.new("ScreenGui"), false
	gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = "Skip", true, false, 1001
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local b = Ui.Sprite(gui, "button_0_orange", "ImageButton")
	local text = Ui.Text(gui)
	text.frame.ZIndex = 2
	local function layout()
		local W, H = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
		if H < 1 then return end
		local x, y, h = W - 0.17 * H, (if W > 1.2 * H then 0.905 else 0.81) * H, 0.11 * H -- beside the bar, or above it
		local w = h * 1.65
		Ui.Place(b, x - w / 2, y - h / 2, w, h)
		text:Set(Words.SCORE_CHALLENGES_SKIP, x, y, h * 0.5)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	b.Activated:Connect(function()
		if pressed then return end
		pressed = true
		Sound.Ui("forward")
	end)
	return function() return pressed end, function() gui:Destroy() end
end

-- At the start, behind the title picture. own, soon: the karts the player drives, and those of the worlds he can reach. rest(): no race is on.
-- quick: a race with others waits, so only what the menus need. tour(): shows every place of the menus once.
local MENUS, MOST = 0.4, 50 -- how much of the bar the menus are; seconds, then the game shows itself whatever is missing
function Loader.Start(props: Instance, own: {string}, soon: {string}, rest: () -> boolean, quick: boolean, tour: () -> ())
	local me, from = Players.LocalPlayer, os.clock()
	local function share(k: number) me:SetAttribute("LoadShare", k) end
	covered = true
	local list = sheets("menu")
	for _, l in sheets("race") do if l.Name == Sprites.button_0_orange[1] then table.insert(list, l) end end -- the button to skip
	for _, name in {"menu", "birds"} do for _, p in props:WaitForChild(name):GetDescendants() do if p:IsA("MeshPart") then table.insert(list, p) end end end
	for _, k in karts(props, own) do table.insert(list, k) end
	Loader.Get(list, 30, function(k) share(MENUS * (if quick then 2.4 else 0.9) * k) end, 40)
	for _, name in {"menu", "birds"} do done[props[name]] = true end
	pcall(tour)
	Loader.Drawn(0.2, 2)

	for _, l in sheets("race") do table.insert(queue, l) end
	for _, name in {"slingshot", "items", "blocks", "pickups", "extras", "fx"} do table.insert(queue, props:FindFirstChild(name)) end
	for _, k in karts(props, soon) do table.insert(queue, k) end
	for _, name in {"modes", "champs", "shadows", "jenga"} do table.insert(queue, props:FindFirstChild(name)) end
	for _, p in props:GetChildren() do if string.find(p.Name, "^kart_") and not table.find(queue, p) then table.insert(queue, p) end end
	for _, id in FxTextures do table.insert(queue, "rbxassetid://" .. id) end
	table.insert(queue, props:FindFirstChild("scenery"))
	for _, set in props:FindFirstChild("moving") and props.moving:GetChildren() or {} do table.insert(queue, set) end
	for name, id in Images do if string.find(name, "^story") then table.insert(queue, "rbxassetid://" .. string.match(id, "%d+")) end end
	hurry = not quick
	work(rest)
	if hurry then
		local pressed, gone = skipButton()
		while got < #queue and not pressed() and os.clock() - last < 2 * STALL and os.clock() - from < MOST do
			share(MENUS + (1 - MENUS) * got / #queue)
			task.wait()
		end
		gone()
		hurry = false
	end
	covered = false
	Loader.Hold("menu")
	share(1)
	me:SetAttribute("Loaded", true)
end

return Loader
