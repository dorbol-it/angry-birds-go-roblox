-- The game on the player's device: the menus, and one event after the other from the slingshot to the results.
-- Runs only on the player's device, so steering has no delay.
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ABG = ReplicatedStorage:WaitForChild("ABG")
local ChaseCam = require(ABG:WaitForChild("ChaseCam"))
local Hud = require(ABG:WaitForChild("Hud"))
local KartView = require(ABG:WaitForChild("KartView"))
local Menu = require(ABG:WaitForChild("MenuWindows"))
local PauseMenu = require(ABG:WaitForChild("PauseMenu"))
local PlayerInput = require(ABG:WaitForChild("PlayerInput"))
local Challenges = require(ABG:WaitForChild("Challenges"))
local Progress = require(ABG:WaitForChild("Progress"))
local Look = require(ABG:WaitForChild("Look"))
local Race = require(ABG:WaitForChild("Race"))
local RaceFx = require(ABG:WaitForChild("RaceFx"))
local Results = require(ABG:WaitForChild("Results"))
local Online = require(ABG:WaitForChild("Online"))
local Photos = require(ABG:WaitForChild("Photos"))
local Sound, RaceSound = require(ABG:WaitForChild("Sound")), require(ABG:WaitForChild("RaceSound"))
local Scenery = require(ABG:WaitForChild("Scenery"))
local TrackCollision = require(ABG:WaitForChild("TrackCollision"))

local event, dataFolder, data, trackModel, S
local job -- the event chosen in the menu: {file, e, t, i, mode, difficulty, bird}
local front -- the menus
local getTrack = ReplicatedStorage:WaitForChild("GetTrack")
local tracks, props, models = ReplicatedStorage:WaitForChild("Tracks"), ReplicatedStorage:WaitForChild("Props"), ABG:WaitForChild("Models")
local ready = false
-- Some textures fail when they load as part of a model, and their pieces stay black; asked for as pictures they arrive. Then they are set again.
-- PreloadAsync never comes back while Studio's window is covered (pictures are only fetched when something is drawn), so the pieces are counted;
-- it gives up after 5 s without a new one
local function preload(list: {Instance}, count: number)
	local got, last, done = 0, os.clock(), false
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(list, function() got += 1 last = os.clock() end) end)
		done = true
	end)
	while not done and got < count and os.clock() - last < 5 do task.wait() end
end
local function loadTextures(model: Instance)
	preload({model}, #model:GetDescendants())
	for _ = 1, 3 do
		local failed, pictures = {}, {}
		for _, p in model:GetDescendants() do
			if p:IsA("MeshPart") and p.TextureID ~= "" and ContentProvider:GetAssetFetchStatus(p.TextureID) ~= Enum.AssetFetchStatus.Success then
				if not failed[p.TextureID] then
					local l = Instance.new("ImageLabel")
					l.Image = p.TextureID
					failed[p.TextureID] = {}
					table.insert(pictures, l)
				end
				table.insert(failed[p.TextureID], p)
			end
		end
		if #pictures == 0 then break end
		preload(pictures, #pictures)
		for id, parts in failed do for _, p in parts do p.TextureID = "" p.TextureID = id end end
	end
end
local function loadEvent(name: string)
	event = require(ABG.Data.Events:WaitForChild(name))
	if trackModel and trackModel.Name == event.Track then return end
	if trackModel then trackModel:Destroy() end
	dataFolder = tracks:WaitForChild(event.Track .. "_data")
	data = require(dataFolder:WaitForChild("data"))
	S = KartView.Scale(data)
	-- the server sends the track; its pieces arrive one after the other
	local count = getTrack:InvokeServer(event.Track)
	local sent = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("Track"):WaitForChild(event.Track)
	while #sent:GetChildren() < count do task.wait() end
	local model = sent:Clone()
	trackModel, ready = model, false
	model.Parent = workspace
	-- the first visit has to download the track; the race cannot start before it is there (at most 25 s)
	task.spawn(function() loadTextures(model) if trackModel == model then ready = true end end)
	task.delay(25, function() if trackModel == model then ready = true end end)
end
ABG:WaitForChild("Data"):WaitForChild("Events")

local itemInfo, blockInfo, champInfo = require(models:WaitForChild("items_model")), require(models:WaitForChild("blocks_model")), require(models:WaitForChild("champs_model"))
local modeInfo, pickInfo = require(models:WaitForChild("modes_model")), require(models:WaitForChild("pickups_model"))
local extraInfo = require(models:WaitForChild("extras_model"))
local Jenga = require(ABG:WaitForChild("Jenga"))
local jenga
local radii = {}
for _, m in {itemInfo, blockInfo, pickInfo, extraInfo} do for k, r in m.Radius do radii[k] = r end end
local kartModels = {}
for _, m in models:GetChildren() do if string.find(m.Name, "^kart_") then kartModels[(string.gsub(m.Name, "_model$", ""))] = require(m) end end
local track, race, player, car, cam, steering, world, hud
local views, slings, itemParts, blockParts, debris = {}, {}, {}, {}, {}
local photos -- the photos of this race (Photos)
local ears -- the sounds of this race (RaceSound)
local aimDots -- the white dots of the slingshot
local flight -- the trail of the flying kart in Jenga
local fxs, look, moving -- the effects of this race (RaceFx) and its sky, light and shadows (Look)
local camera = workspace.CurrentCamera

-- ---- controls
local inputs = Instance.new("Folder")
inputs.Name = "Inputs"
local drive = Instance.new("InputContext")
drive.Name = "DriveContext"
drive.Priority = 2000
drive.Parent = inputs
local function action(name: string, kind: Enum.InputActionType, keys: {Enum.KeyCode})
	local a = Instance.new("InputAction")
	a.Name, a.Type = name, kind
	for _, k in keys do
		local b = Instance.new("InputBinding")
		b.KeyCode = k
		b.Parent = a
	end
	a.Parent = drive
	return a
end
local K, Bool = Enum.KeyCode, Enum.InputActionType.Bool
local left, right = action("Left", Bool, {K.A, K.Left, K.DPadLeft}), action("Right", Bool, {K.D, K.Right, K.DPadRight})
local stick = action("Stick", Enum.InputActionType.Direction2D, {K.Thumbstick1})
local brakeKey = action("Brake", Bool, {K.S, K.Down, K.ButtonL2})
local pullKey = action("Pull", Bool, {K.Space, K.ButtonA})
local resetKey = action("Respawn", Bool, {K.R, K.ButtonSelect})
local powerKey = action("Ability", Bool, {K.Q, K.ButtonX, K.ButtonR2})
local pauseKey = action("Pause", Bool, {K.P, K.ButtonY})
inputs.Parent = ReplicatedStorage

local gui = Instance.new("ScreenGui")
gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.ZIndexBehavior = "Drive", true, false, Enum.ZIndexBehavior.Sibling
gui.ClipToDeviceSafeArea = false -- pictures run on to the edge of the glass, also beside the notch of a phone
local function area(name, x, w)
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.BackgroundTransparency, b.AutoButtonColor = name, "", 1, false
	b.Position, b.Size = UDim2.fromScale(x, 0), UDim2.fromScale(w, 1)
	b.Parent = gui
	return b
end
local pull = area("PullArea", 0, 1)
-- like the original: the left half of the screen steers left, the right half steers right (touch only, see frame)
for side, a in {[0] = left, [0.5] = right} do
	local b = Instance.new("InputBinding")
	b.UIButton = area(if side == 0 then "SteerLeft" else "SteerRight", side, 0.5)
	b.Parent = a
end
local Loader = require(ABG:WaitForChild("Loader"))
local results = Results.new(gui)
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

-- ---- state
local usePower, canPay, openShelf, price, gear, noGear
local spots, gears = {}, {}
local drag -- {input, y0, x, y}
local keyPull, power, release, resultShown = 0, 0, false, false
local paused, sound, menu = false, true, nil

local function find(folder, name) return props:WaitForChild(folder):FindFirstChild(name, true) end

local function blockFrame(b): CFrame
	if modeInfo.Centres[b.kind .. "1"] then return S.Frame(b.pos, b.rot.XVector, b.rot.YVector, b.rot.ZVector) * KartView.Offset(S, {0, 0, 0}) end -- placed by their middle
	return S.Frame(b.pos, b.rot.XVector, b.rot.YVector, b.rot.ZVector) * KartView.Offset(S, if string.find(b.kind, "^crate") then extraInfo.Centres[b.kind .. "2"] else blockInfo.Centres[b.kind .. "1"] or champInfo.Centres[b.kind .. "1"] or extraInfo.Centres[b.kind .. "1"])
end

local pauseCam -- while the game is paused it shows the kart from the front, like after the finish (CGame::ProcessStateChange, camera 4); the driving camera waits where it is
local function setPaused(on: boolean)
	if not race or (on and race.state == "Finished") then return end
	paused, drag = on and not race.party, nil -- with other players the race goes on behind the menu
	pauseCam = nil
	if paused then
		pauseCam = ChaseCam.new(track)
		pauseCam:SetMode("Finish")
	end
	if on then steering.v = 0 Sound.Ui("pause") end
	Sound.Pause(paused)
	menu:Open(on)
end

local function loose(p: BasePart) p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false return p end
local function newBubble(size: number)
	local p = loose(find("champs", "bubble1"):Clone())
	p.Material, p.Color, p.Size = Enum.Material.ForceField, Color3.fromRGB(250, 170, 230), p.Size * size -- clear, with a bright rim
	p.Parent = world
	return p
end

-- the special power: once for free, then for gems, at most three times more (CAbilityButton, GetBirdAbilityCostInRace)
local paying = false
function usePower()
	if paused or not race or race.mode == "JENGA" then return end
	if player.uses > 0 then race:UseAbility(player) return end
	if paying or not canPay() then return end
	paying = true
	local mine = race
	task.spawn(function()
		local worked, why = front:Ask("ability")
		paying = false
		if worked and race == mine then
			Sound.Ui("purchase_ability")
			race.bought = (race.bought or 0) + 1
			player.uses += race:Charges(player)
			race:UseAbility(player)
		elseif why == "GEMS" then front:Say(Menu.Words.NOTIFICATION_CANNOT_AFFORD_HEADER or "Low on funds!") end
	end)
end
function canPay(): boolean
	return job.e ~= nil and race.state == "Race" and player.launched and not player.finished and not player.wrecked and player.ability == nil and (race.bought or 0) < Progress.Data.Ability.Max and Progress.AgainOpen(front.state)
end

-- power-ups at the slingshot (CXGSFE_PreRaceScreen): a tap uses a free one or pays with gems
local POWERS = {{"PW01", "", "ico_kingslinghshot"}, {"PW02", "#2", "ico_autorepair_white"}, {"PW03", "#3", "ico_energyboost"}}
local shelf
function openShelf()
	if shelf then shelf:Destroy() shelf = nil end
	if not job.e or race.mode == "JENGA" or race.mode == "INTRO" or not Progress.PowersOpen(front.state) then return end
	shelf = require(ABG.Screen).new(gui, "prerace")
	shelf.frame.ZIndex = 7
	local function show()
		for _, p in POWERS do
			local gems, free = Progress.PowerPrice(front.state, p[1])
			local on = race.powers[p[1]] == true
			shelf:Set("button_0_off" .. p[2], {s = if on then "button_0_on" else "button_0_off"})
			shelf:Set("button_4" .. p[2], {show = not on})
			shelf:Set("currency_gems" .. p[2], {show = not on and free == 0})
			shelf:Set("text" .. p[2], {show = not on, text = if free > 0 then Menu.Words.FREE else tostring(gems), dx = if free > 0 then -0.011 else 0})
		end
	end
	for _, p in POWERS do
		shelf:Click("button_0_off" .. p[2], {"button_4" .. p[2], "currency_gems" .. p[2], "text" .. p[2], p[3]}, function()
			if race.powers[p[1]] or paying then return end
			paying = true
			local mine = race
			task.spawn(function()
				local worked, why = front:Ask("power", p[1])
				paying = false
				if race ~= mine then return end
				if worked then
					race:Power(p[1])
					Sound.Ui("powerup_selection")
					Sound.Ui(if p[1] == "PW02" then "powerup_select_repair" else "powerup_select_boost")
					if p[1] == "PW01" then -- the slingshot of the king takes the place of the plain one
						slings[player.id].model:Destroy()
						slings[player.id] = KartView.NewSling(S, props:WaitForChild("pickups"), pickInfo, car.sling, world, "king1")
					end
					fxs:Play("consumables/consumableactive", S.Frame(car.pos, car.right, car.up, car.fwd)) -- CCar::PlayConsumableEffect
					if p[1] == "PW01" and car.sling then fxs:Play("consumables/kingslingspawn", S.Frame(car.sling.pos, car.sling.right, car.sling.up, car.sling.fwd)) end
					show()
				elseif why == "GEMS" then front:Funds() end
			end)
		end)
	end
	shelf:Click("help", nil, function() front:PowersNote() end)
	show()
	shelf.age, shelf.up = 0, 0
	if not front.state.seen.powerups then front:PowersNote() end
end
-- the buttons pop up one after another (CXGSFE_PreRaceScreen::Process)
local function popShelf(dt: number)
	if shelf.up > #POWERS then return end
	shelf.age += dt
	for i, p in POWERS do
		local k = math.clamp((shelf.age - (i - 1) * 0.14) / 0.18, 0, 1)
		if k > 0 and shelf.up < i then shelf.up = i Sound.Ui("results_characterspopup_2") end
		for _, id in {"button_0_off" .. p[2], "button_4" .. p[2], "currency_gems" .. p[2], "text" .. p[2], p[3]} do shelf:Set(id, {grow = math.max(k + 0.25 * math.sin(k * math.pi), 0.01)}) end
	end
	if shelf.age > #POWERS * 0.14 + 0.2 then shelf.up = #POWERS + 1 end
end

-- hints beside the race (CXGSFE_InGameScreen: the notes 29-32, 37, 38, 50). They do not stop anything
local hint
local function noHint() if hint then hint.s:Destroy() hint = nil end end
local function giveHint(layout: string, text: string?, x: number, y: number, size: number, over: () -> boolean, skip: string?)
	noHint()
	local s = require(ABG.Screen).new(gui, layout, nil, skip or "^button_cancel")
	s.frame.ZIndex = 6
	for _, e in s.list do if not e.img then s:Set(e.id, {a = 1, text = text}) end end
	hint = {s = s, x = x, y = y, size = size, over = over, t = 0}
	return s
end
local function raceHints() -- at the start of a race
	noHint()
	local w = Menu.Words
	local seen = front.state.seen
	if race.mode == "SLALOM" and not seen.slalom then -- how it goes (CNotificationSlalomTutorial); ours: only the first time
		front.notes:Open("slalom", {click = {button_confirm = function() task.spawn(function() front:Ask("seen", "slalom") end) end}})
	end
	local sling = function() return race.state ~= "Sling" end
	if job.intro == 1 then
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		giveHint("note_speech", if touch then w.FTUE_BUTTON_CONTROL_LEFT .. " - " .. w.FTUE_BUTTON_CONTROL_RIGHT else "Steer with the arrow keys or A and D", 0, 0.12, 0.8, function() return race.clock > 7 end) -- the words for a keyboard are ours
	elseif job.intro == 2 then giveHint("note_speech", w.FTUE_SLINGSHOT_INTRO, 0, 0.12, 0.8, sling)
	elseif job.intro == 3 then giveHint("note_speech", w.FTUE_REAL_RACE, 0, 0.12, 0.8, sling)
	elseif job.bird and front.state.ftue >= 9 then
		local s = giveHint("note_bossintro", nil, 0, 0, 1, sling)
		local id = "BOSS_RACE_INTRO_" .. ({[0] = "THREE", "TWICE", "ONCE"})[job.stage or 0]
		if Progress.Event(front.state, job.e, job.t, job.i).done then id = "BOSS_RACE_INTRO_BOSS_UNLOCKED" end
		s:Set("BOSS_RACE_INTRO_THREE", {text = string.gsub(w[id], "Stella", Menu.BirdName(job.bird))})
		for i, tick in {"tick", "tick#2", "tick#3"} do s:Set(tick, {show = i <= (job.stage or 0) or id == "BOSS_RACE_INTRO_BOSS_UNLOCKED"}) end
	end
end
local function updateHint(dt: number, size: Vector2)
	if race.early and not race.earlySaid then
		race.earlySaid = true
		giveHint("note_speech", Menu.Words.SPIN_OUT_MESSAGE, 0, 0.12, 0.8, function() return hint.t > 3 end)
	elseif not hint and race.state == "Race" and not player.finished then
		local seen = front.state.seen
		local b = hud.button
		-- the bubble sits left of the button of the special power
		local x, y = (b.Position.X.Offset - size.X / 2) / size.Y, (b.Position.Y.Offset + b.Size.Y.Offset / 2 - size.Y / 2) / size.Y + 0.115
		if job.e and front.state.ftue == 7 and player.uses > 0 and not race.powerSaid and race.clock > 3 then
			race.powerSaid = true
			giveHint("note_ability", nil, x, y, 1, function() return player.uses == 0 or race.state ~= "Race" end)
		elseif canPay() and player.uses == 0 and not seen.again then
			seen.again = true
			task.spawn(function() front:Ask("seen", "again") end)
			giveHint("note_ability", Menu.Words.FTUE_ABILITY_SECOND_TIME_INTRO, x, y, 1, function() return hint.t > 6 or player.uses > 0 or race.state ~= "Race" end)
		end
	end
	if not hint then return end
	hint.t += dt
	if hint.over() then noHint() return end
	hint.s:Move(hint.x, hint.y, hint.size * math.clamp(hint.t / 0.2, 0.05, 1))
	hint.s:Visible(not results.result)
	hint.s:Update(dt, size.X, size.Y)
end

-- the challenges of an event that is finished (Challenges): watched during the race, shown after it (CActiveChallengesPopup)
local tasks, board, list -- list: on the left during the race (TaskList)
local MISSION = {"MISSION_FINISH_MAX_3RD", "MISSION_GET_40COINS_1RACE", "MISSION_HIT_1OPP_1RACE"}
local function noBoard()
	if board then board:Destroy() board = nil end
	if list then list:Destroy() list = nil end
end
local function startTasks()
	tasks = nil
	noBoard()
	if not job.e or not Progress.Event(front.state, job.e, job.t, job.i).done then return end
	local names, st = Progress.Challenges(front.state, job.e, job.t, job.i)
	if not names then return end
	tasks = require(ABG.Challenges).new(race, names, st, {bird = player.bird, kart = race.karts[player.id].name, best = Progress.Event(front.state, job.e, job.t, job.i).score})
	job.round = st.round
	job.names = require(ABG.Challenges).Names(names, st)
	list = require(ABG.TaskList).new(gui, tasks)
end
local function showBoard(marks) -- over the results
	board = require(ABG.Screen).new(results.root, "challenges")
	board.frame.ZIndex = 40
	local names = job.names
	for _, id in {"selection", "selection02", "text", "text#5", "SCORE"} do board:Set(id, {show = false}) end
	-- ours: both signs higher, so that their words stand on the part that shows above the paper
	board:Set("challenge_title", {dy = -0.06})
	board:Set("SCORE_CHALLENGES", {dy = -0.095, fit = 0.36})
	for _, id in {"challenge_title#2", "ROUND", "challenges_counter", "text#2", "text#3", "text#4"} do board:Set(id, {dy = -0.085}) end
	local digits = string.format("%03d", job.round)
	for d = 1, 3 do board:Set("text#" .. d + 1, {text = string.sub(digits, d, d), a = if #tostring(job.round) >= 4 - d then 1 else 0.5}) end
	local function show()
		local st = front.state
		local free = (st.skips or 0) > 0
		for n, id in MISSION do
			local more = if n == 1 then "" else "#" .. n
			local done = marks.done[n]
			board:Set(id, {text = Challenges.List[names[n]].text, wrap = if done then 0.68 else 0.33})
			board:Set("tick" .. more, {show = done})
			board:Set("button_0_green_small_long" .. more, {show = not done})
			board:Set("SCORE_CHALLENGES_SKIP" .. more, {show = not done, text = if free then Menu.Words.SCORE_CHALLENGES_FREE_SKIP else Menu.Words.SCORE_CHALLENGES_SKIP, fit = if free then 0.24 else 0.1})
			board:Set("currency_gems" .. more, {show = not done and not free})
			board:Set("text#" .. n + 5, {show = not done and not free, text = tostring(Challenges.SkipPrice(st.skipped or 0))})
		end
	end
	for n in MISSION do
		local more = if n == 1 then "" else "#" .. n
		board:Click("button_0_green_small_long" .. more, {"SCORE_CHALLENGES_SKIP" .. more, "currency_gems" .. more, "text#" .. n + 5}, function()
			if paying or marks.done[n] or not job.news then return end -- first the server has to know this race
			paying = true
			local mine = board
			task.spawn(function()
				local worked, news = front:Ask("skip", job.e, job.t, job.i, n)
				paying = false
				if worked then
					marks.done[n] = true
					for _, q in news do table.insert(job.news, q) end
				elseif news == "GEMS" then front:Funds() end
				if board == mine then show() end
			end)
		end)
	end
	board:Set("button_cancel", {show = true})
	board:Click("button_cancel", nil, function() Sound.Ui("result_box_move") board:Destroy() board = nil end)
	show()
	Sound.Ui("result_score_transfer")
	for n in MISSION do if marks.done[n] then task.delay(0.35 * n, function() if board then Sound.Ui("result_stat_box") end end) end end
end
local function updateTasks(dt: number, size: Vector2)
	if board then board:Update(dt, size.X, size.Y) end
	if list then
		local on = race ~= nil and not paused and not results.result and race.state ~= "Finished" and not (race.state == "Sling" and shelf and size.X / size.Y < 1.86) -- ours: on narrow screens the power-ups stand there first
		list:Visible(on)
		if on then list:Update(dt, size.X, size.Y, hud.pause.Position.Y.Offset + hud.pause.Size.Y.Offset) end
	end
end
local function endRace() -- the race and everything of it goes away
	if jenga then jenga:Destroy() jenga = nil end
	if world then world:Destroy() world = nil end
	if ears then ears:Destroy() ears = nil end
	if photos then photos:Destroy() photos = nil end
	Sound.Pause(false)
	if look then look:Destroy() look = nil end
	if hud then hud.root:Destroy() hud = nil end
	if shelf then shelf:Destroy() shelf = nil end
	if price then price:Visible(false) end
	noHint()
	noBoard()
	noGear()
	spots = {}
	results:Close()
	gui.PullArea.Visible, gui.SteerLeft.Visible, gui.SteerRight.Visible = false, false, false
	race, drag, paused, flight = nil, nil, false, nil
	menu:Open(false)
	if trackModel then trackModel.Parent = nil end
	Loader.Hold("menu")
end
-- opponents drive any kart of the episode (CApp::LevelLoadingFunc)
local function pool(e: number?): {string}?
	if not e then return nil end
	local list = {}
	for _, k in Progress.Data.Karts[Progress.Data.Episodes[e].Karts] do if kartModels[k.Model] then table.insert(list, k.Model) end end
	return list
end
-- any thing on or over the road by its name; one of two meshes comes as one piece
local WHERE = {{"champs", nil}, {"modes", modeInfo}, {"blocks", blockInfo}, {"items", itemInfo}, {"pickups", pickInfo}, {"extras", extraInfo}}
local function thing(kind: string): (BasePart, any)
	for _, w in WHERE do
		local src = find(w[1], kind .. "1")
		if not src then continue end
		local second = find(w[1], kind .. "2")
		local c = if w[2] then w[2].Centres else {}
		local main, other = src, second
		local a, b = c[kind .. "1"], c[kind .. "2"]
		if second and string.find(kind, "^crate") then main, other, a, b = second, src, b, a end -- the box, with its balloon
		local p = loose(main:Clone())
		if other and b then
			local q = loose(other:Clone())
			q.Anchored, q.Massless = false, true
			q.CFrame = p.CFrame * CFrame.new(-(b[1] - a[1]) * S.k, (b[2] - a[2]) * S.k, (b[3] - a[3]) * S.k)
			local w2 = Instance.new("WeldConstraint")
			w2.Part0, w2.Part1, w2.Parent = p, q, p
			q.Parent = p
		end
		return p, a or {0, 0, 0}
	end
	error("no thing called " .. kind)
end
local function newRace()
	if jenga then jenga:Destroy() jenga = nil end
	if world then world:Destroy() end
	if look then look:Destroy() end
	if ears then ears:Destroy() end
	if photos then photos:Destroy() end
	if hud then hud.root:Destroy() end
	results:Close()
	trackModel.Parent = workspace
	world = Instance.new("Folder")
	world.Name = "Race"
	world.Parent = workspace
	track = TrackCollision.new(dataFolder)
	local st = front.state
	local kart = if job.kart then job.kart else front:kart()
	if job.kartModel then for _, id in st.current do local k = Progress.Karts[id] if k and k.Model == job.kartModel then kart = id end end end -- Multiplayer: the own kart for this track
	local own = Progress.Karts[kart]
	race = Race.new({guests = job.guests, index = job.index, seed = job.seed, mods = if own then Progress.Mods(st, kart) else nil, kartLevel = if own then Progress.KartValue(st, kart) else 1, completed = job.e ~= nil and Progress.Event(st, job.e, job.t, job.i).done, difficulty = job.difficulty,
		event = event, data = data, collision = track, models = kartModels, itemRadius = radii, finds = job.finds, kartPool = pool(job.e), playerKart = if own then own.Model else kart, playerBird = job.rider or st.bird})
	player, car = race.player, race.player.car
	cam, steering = ChaseCam.new(track), PlayerInput.NewSteering(car.spec)
	if car.sling then cam.frame = car.sling else cam:SetMode("Race") end
	if race.mode == "JENGA" then jenga = Jenga.new(race, S, track, find, modeInfo, world, props, script:GetAttribute("Tower")) end
	noGear()
	spots = {}
	views, slings, itemParts, blockParts, debris = {}, {}, {}, {}, {}
	for i, k in race.karts do
		views[i] = KartView.new(S, props:WaitForChild(k.name), kartModels[k.name], k.car.spec, world, find("birds", k.bird))
		slings[i] = if race.mode == "INTRO" then {Update = function() end} else KartView.NewSling(S, props:WaitForChild("slingshot"), require(models.slingshot_model), k.car.sling, world)
	end
	look = Look.new(event.Track, S, gui.Parent, world, props, race)
	moving = Scenery.new(event.Track, S, world, props, require(models:WaitForChild("scenery_model")), trackModel)
	aimDots = require(ABG.AimDots).new(S, world)
	fxs = RaceFx.new(race, S, world, props, require(models:WaitForChild("fxmesh_model")), kartModels, event.Track)
	ears = RaceSound.new(race, S, event.Track)
	photos = Photos.new(gui, race, S, event.Track, trackModel, world)
	if job.party then job.party:Loaded(race) end
	for i, k in race.karts do views[i].bird.Sound = function(call) if ears then ears:play(k, call) end end end
	local function part(name: string)
		local p = (find("blocks", name .. "1") or find("modes", name .. "1")):Clone()
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		return p
	end
	for i, b in race.blocks.list do
		blockParts[i] = part(b.kind)
		blockParts[i].CFrame = blockFrame(b)
		blockParts[i].Parent = world
	end
	for i, it in race.items do
		if it.kind == "block" then continue end
		if it.fruit then
			local p, centre = thing(it.kind)
			itemParts[i] = {part = p, base = CFrame.new(S.Point(it.pos)), phase = (it.pos.X + it.pos.Y + it.pos.Z) * 0.1, centre = centre, item = it}
			p.CFrame = itemParts[i].base * KartView.Offset(S, itemParts[i].centre)
			p.Parent = world
			continue
		end
		local extra = it.kind == "gem" or it.kind == "gift"
		local p, centre = thing(it.kind)
		itemParts[i] = {part = p, base = if it.kind == "coin" or extra then CFrame.new(S.Point(it.pos)) else S.Frame(it.pos, it.right, it.up, it.fwd), phase = (it.pos.X + it.pos.Y + it.pos.Z) * 0.1, centre = centre, item = it}
		p.CFrame = itemParts[i].base * KartView.Offset(S, itemParts[i].centre)
		p.Parent = world
	end
	hud = Hud.new(gui, race)
	hud.root.ZIndex = 5
	hud.button.Activated:Connect(function() usePower() end)
	hud.pause.Activated:Connect(function() setPaused(true) end)
	drag, keyPull, power, release, resultShown = nil, 0, 0, false, false
	gui.PullArea.Visible, gui.SteerLeft.Visible, gui.SteerRight.Visible = race.state == "Sling", false, false
	cam:Update(0, car:View())
	openShelf()
	raceHints()
	startTasks()
end

-- The kart can only be grabbed by touching it (a ball of 1.5 around it), as in the original
pull.InputBegan:Connect(function(input)
	if not race or race.state ~= "Sling" or drag or paused or not ready then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
	local at = input.Position
	local ray = camera:ScreenPointToRay(at.X, at.Y)
	local centre = S.Point(car.pos + Vector3.new(0, 0.2, 0))
	local along = math.max((centre - ray.Origin):Dot(ray.Direction), 0)
	if (ray.Origin + ray.Direction * along - centre).Magnitude <= 1.5 * S.k then drag = {input = input, y0 = at.Y, x = at.X, y = at.Y} end
end)
UserInputService.InputChanged:Connect(function(input)
	if drag and (input == drag.input or (input.UserInputType == Enum.UserInputType.MouseMovement and drag.input.UserInputType == Enum.UserInputType.MouseButton1)) then
		drag.x, drag.y = input.Position.X, input.Position.Y
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if drag and (input == drag.input or (input.UserInputType == Enum.UserInputType.MouseButton1 and drag.input.UserInputType == Enum.UserInputType.MouseButton1)) then release = true end
end)
resetKey.Pressed:Connect(function() if race and race.state == "Race" and not paused then race:Respawn(player) end end)
powerKey.Pressed:Connect(function() if race then usePower() end end)
pauseKey.Pressed:Connect(function() setPaused(not menu.open) end)
local again, leave
menu = PauseMenu.new(gui, function(what)
	if what == "continue" then setPaused(false)
	elseif what == "restart" then setPaused(false) again()
	elseif what == "volume" then sound = not sound menu:Sound(sound) Sound.Mute(not sound)
	elseif what == "events" then setPaused(false) leave() end
end)
local busy = false -- while a track is on its way
local ask = ReplicatedStorage:WaitForChild("Progress")
local party -- Multiplayer (Online)
local function start(info)
	if busy then return end
	busy, job = true, info
	-- what drives and lies there, and the sky, while the track comes
	local list, def = Loader.Hold("race"), require(ABG.Data.Events:WaitForChild(info.file))
	for _, n in {"slingshot", "fx", "items", "blocks", "pickups", "extras", "modes", "champs", "shadows", "scenery"} do table.insert(list, props:FindFirstChild(n)) end
	if info.jenga then table.insert(list, props:FindFirstChild("jenga")) end
	table.insert(list, props:FindFirstChild("moving") and props.moving:FindFirstChild(def.Track))
	Loader.Covered(front.name == "loading")
	if info.e then for _, n in pool(info.e) do table.insert(list, props:FindFirstChild(n)) end end
	for _, g in info.guests or {} do table.insert(list, props:FindFirstChild(g.kart)) end
	local view, pictures = require(ABG.Data.Look)[def.Track], require(ABG.Data.LookTextures)
	for _, side in {"Bk", "Dn", "Ft", "Lf", "Rt", "Up"} do
		local id = view and pictures[view.Sky .. "_" .. side]
		if id then table.insert(list, "rbxassetid://" .. id) end
	end
	local there = false
	task.spawn(function() Loader.Get(list, 20) there = true end)
	loadEvent(info.file)
	local from = os.clock()
	while not (ready and there) and os.clock() - from < 25 do task.wait() end
	newRace()
	-- the start is drawn once behind the loading screen: the first picture the player sees is complete
	camera.CameraType, camera.FieldOfView = Enum.CameraType.Scriptable, math.deg(cam.Fov)
	camera.CFrame = CFrame.lookAt(S.Point(cam.Eye), S.Point(cam.Look), S.Dir(cam.Up))
	if front.name == "loading" then Loader.Drawn(1, 5) end
	Loader.Covered(false)
	front:Close()
	busy = false
end
front = Menu.new(gui, {props = props, models = models, race = function(info) task.spawn(start, info) end, sound = function(on) sound = on menu:Sound(on) Sound.Mute(not on) end,
	party = function() party:Open() end, ask = function(...) return ask:InvokeServer(...) end})
party = Online.new(gui, {front = function() return front end, bird = Menu.BirdName, start = function(info) task.spawn(start, info) end, over = function() if race then endRace() end end})
function leave() -- back to the board with the events
	if busy then return end
	if job.party then
		job.party:Leave()
		return
	end
	endRace()
	front:Go(if job.e and not job.jenga then "tracks" else "episodes")
	if job.news then front:News(job.news) job.news = nil end
end
function again() -- the same event once more: that costs a cupcake too
	if busy or job.party then return end
	if not job.e then newRace() return end
	local j = job
	leave()
	if j.jenga then front:Jenga() return end
	front.i = j.i
	front:Refresh()
	front:Race()
end
-- buttons of the results: once more, photos and on, inside the dark panel (CXGSFE_ResultsScreen::LayoutButtons)
local Screen = require(ABG.Screen)
local foot = Screen.new(results.root)
foot.frame.ZIndex, foot.frame.Visible = 30, false
foot:Add({id = "again", s = "button_0_green", x = -0.25889, y = 0.40491, w = 0.25028, h = 0.15019, z = 0.1, shade = true}, 10)
foot:Add({id = "againpic", s = "ico_restart", x = -0.25889, y = 0.40111, w = 0.11204, h = 0.11204, z = 0.1}, 12)
foot:Add({id = "on", s = "button_1", x = 0.27065, y = 0.40491, w = 0.22667, h = 0.15019, z = 0.1, shade = true}, 10)
foot:Add({id = "onpic", s = "button_ffwd", x = 0.27065, y = 0.40491, w = 0.08037, h = 0.09722, z = 0.1}, 12)
foot:Add({id = "photo", s = "button_0_orange", x = 0, y = 0.40491, w = 0.24778, h = 0.15019, z = 0.1, shade = true}, 10)
foot:Add({id = "photopic", s = "icon_camera", x = 0, y = 0.40111, w = 0.13685, h = 0.08981, z = 0.1}, 12)
-- how many there are, on a small red flag (CContentBadge: 0.055 high)
foot:Add({id = "photoflag", s = "notification_flag", x = 0.105, y = 0.345, w = 0.0615, h = 0.055, z = 0.1, off = true}, 20)
foot:Add({id = "photocount", text = "", x = 0.105, y = 0.343, k = 0.036, font = 1, z = 0.1, off = true}, 22)
foot:Click("photo", {"photopic"}, function() if photos then photos:Open() end end)
foot:Click("again", {"againpic"}, function() again() end)
foot:Click("on", {"onpic"}, function() leave() end)

local function steerInput()
	local axis = stick:GetState().X
	if math.abs(axis) < 0.1 then axis = 0 end
	return (if right:GetState() then 1 else 0) - (if left:GetState() then 1 else 0), axis
end

-- Test aid, only in Studio: with the attribute Auto the kart steers itself along the road (or for the next fruit, coin or block), Lane shifts it
-- sideways, Side takes the side route, Freeze stops everything for a picture
local STUDIO = RunService:IsStudio()
local function autopilot(): number
	local ahead, lane = math.max(8, car.speed * 0.45), script:GetAttribute("Lane") or 0
	local auto = script:GetAttribute("Auto")
	if auto == "items" or auto == "blocks" then
		local best = math.huge
		for _, it in race.items do
			if it.active and (if auto == "blocks" then it.kind == "block" else it.fruit or it.kind == "coin" or it.kind == "gem" or it.kind == "gift") then
				local d = it.pos - car.pos
				local f = d:Dot(player.dir)
				local l = lane + d:Dot(player.side) + player.lateral
				if f > 4 and f < 40 and math.abs(l) < 14 and f + math.abs(l - player.lateral) * 2 < best then best, lane = f + math.abs(l - player.lateral) * 2, l end
			end
		end
	end
	local to = race.path:At(player.dist + ahead, lane) - car.pos
	local side = script:GetAttribute("Side") and player.sides[1]
	if side and side.dist then to = side.path:At(side.dist + ahead, lane) - car.pos end
	local n = player.dir:Cross(Vector3.yAxis:Cross(player.dir)).Unit -- level with the road
	to -= n * to:Dot(n)
	local a = math.atan2(to:Dot(car.right), to:Dot(car.fwd))
	return if a > 0.06 then 1 elseif a < -0.06 then -1 else 0
end

-- Studio draws nothing while its window is covered: then the view has no size, and the window of the interface is used (tests only)
local function viewSize(): Vector2 return if STUDIO and camera.ViewportSize.X < 50 then gui.AbsoluteSize else camera.ViewportSize end

local function held(dt: number)
	local size = viewSize()
	local dy, x, on = 0, 0.5, false
	if drag then
		dy, x, on = (drag.y - drag.y0) / size.Y, drag.x / size.X, true
	elseif pullKey:GetState() or keyPull > 0 then -- keyboard and gamepad: hold to pull back, let go to fire
		on = pullKey:GetState()
		local dir, axis = steerInput()
		if on then keyPull = math.min(keyPull + dt * 0.5, 0.5) end
		dy, x = keyPull, 0.5 + 0.5 * math.clamp(dir + axis, -1, 1)
		if not on then keyPull, release = 0, true end
	end
	local ratio, offset = 0, nil
	if on or release then ratio, power, offset = PlayerInput.Pull(dy, x, cam.Aim or cam.Eye, cam.Look, cam.Up) end
	if on then race:Touch() end
	car:UpdateSling(dt, offset)
	aimDots:Update(dt, car, if on then car:LaunchVelocity(power, race:SlingForce(player)) else nil)
	if release then
		release, drag = false, nil
		if ratio > PlayerInput.LAUNCH_MIN then
			race:Launch(player, power)
			cam:SetMode("Race")
			gui.PullArea.Visible = false
		end
	end
end

local rng = Random.new()
local JUICE = {banana = {Color3.fromRGB(255, 214, 40), Color3.fromRGB(255, 240, 170)}, melon = {Color3.fromRGB(226, 52, 48), Color3.fromRGB(70, 160, 50)}, strawberry = {Color3.fromRGB(220, 26, 34), Color3.fromRGB(255, 120, 120)},
	ice_cream = {Color3.fromRGB(255, 240, 215), Color3.fromRGB(240, 170, 190)}, ice_lolly = {Color3.fromRGB(120, 200, 255), Color3.fromRGB(255, 120, 120)}, ice_wafer = {Color3.fromRGB(235, 190, 120), Color3.fromRGB(255, 240, 215)}}
-- fruit bursts where it hangs (the original's three splash effects come with phase 6b)
local function splat(kind: string, at: Vector3)
	for i = 1, 9 do
		local p = Instance.new("Part")
		p.Shape, p.Material, p.Color = Enum.PartType.Ball, Enum.Material.SmoothPlastic, JUICE[kind][i % 2 + 1]
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size = Vector3.one * rng:NextNumber(0.6, 1.8)
		p.Parent = world
		table.insert(debris, {part = p, pos = at, vel = car.vel * 0.6 + rng:NextUnitVector() * rng:NextNumber(3, 9), turn = Vector3.zero, angle = CFrame.identity, left = rng:NextNumber(0.35, 0.6), floor = at.Y - 3, size = p.Size})
	end
end

local spin = 0
local function drawItems(dt: number)
	spin += dt
	for i, q in itemParts do
		local it = q.item
		if it.fruit and it.active and race.fruit >= race.target and not q.coin then -- past the target the rest of the fruit are coins
			local p = find("items", "coin1"):Clone()
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Parent = world
			q.part:Destroy()
			q.part, q.coin, q.centre = p, true, itemInfo.Centres.coin1
		end
		if it.active and (q.base.Position - camera.CFrame.Position).Magnitude > 900 then continue end
		if (it.kind == "coin" or it.fruit or it.kind == "gem" or it.kind == "gift") and q.part.Parent then
			if it.active then
				if it.fruit and not q.coin then -- slower than coins, and bobbing
					q.part.CFrame = q.base * CFrame.new(0, 0.3 * S.k * math.sin(spin * 2 * math.pi), 0) * CFrame.Angles(0, spin * 1.5 * math.pi, 0) * KartView.Offset(S, q.centre)
				else
					q.part.CFrame = q.base * CFrame.Angles(0, spin * 3 * math.pi + q.phase, 0) * KartView.Offset(S, q.centre)
				end
			elseif it.gone then q.part:Destroy() -- taken away by a missed gate
			elseif it.fruit and not q.coin then
				splat(it.kind, it.pos + Vector3.new(0, 1.6, 0))
				q.part:Destroy()
			else -- jumps to the kart, bounces over it and is gone after 0.2 s (CPickupCoin::Update)
				q.t = (q.t or 0) + dt
				if q.t >= 0.2 then q.part:Destroy() else
					local c = it.takenBy.car
					local at = c.pos + c.fwd * 0.5 + c.up * (1.65 + 0.675 * (math.sin(5 * math.pi * q.t) + 1))
					q.part.CFrame = CFrame.new(S.Point(at)) * CFrame.Angles(0, spin * 3 * math.pi + q.phase, 0) * KartView.Offset(S, q.centre)
				end
			end
		end
	end
end

-- wooden pieces of crates and gate posts (ours; everything else breaks with the original effects, see RaceFx)
local function smash(b, boom: boolean)
	if not string.find(b.kind, "^crate") and not string.find(b.kind, "^post") then return end
	local source = find("blocks", "fragwood1")
	for _ = 1, 10 do
		local p = source:Clone()
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		local at = b.pos + b.rot:VectorToWorldSpace(b.half * Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)))
		p.Parent = world
		table.insert(debris, {part = p, pos = at, vel = b.vel * rng:NextNumber(0.1, 0.55) + (at - b.pos) * (if boom then 14 else 4) + Vector3.new(0, rng:NextNumber(2, 8), 0), turn = rng:NextUnitVector() * rng:NextNumber(4, 14), angle = CFrame.identity, left = rng:NextNumber(0.7, 1.3), floor = b.pos.Y - b.half.Y, size = p.Size})
	end
end
-- What the birds do (the calls of CPilotAnimationHandler::SetAnimState in 1.8.7)
local minds = {}
local function birds(dt: number, happened)
	for _, e in happened do
		if e[1] == "wreck" then views[e[2]].bird:State(6)
		elseif e[1] == "respawn" then views[e[2]].bird:Reset()
		elseif e[1] == "finish" then
			local k = race.karts[e[2]]
			views[e[2]].bird:State(if (if k == player then race.won else k.position <= math.max(#race.karts // 2, 1)) then 9 else 10)
		elseif e[1] == "bump" then
			for q = 2, 3 do if e[q] and (race.karts[e[q]].car.vel - minds[e[q]][3]).Magnitude > 3 then views[e[q]].bird:State(5) end end
		end
	end
	for i, k in race.karts do
		local bird, c, was = views[i].bird, k.car, minds[i]
		if not k.finished then
			if c.sinceWall < dt and c.lastImpact > 3 then bird:State(5) end
			if (k.fired or 0) > (bird.fired or 0) then bird.fired = k.fired bird:State(11) end
			if k.position < was[2] and race.clock > 1 then bird:State(4) end -- overtook somebody
			if not k.launched and c.sling then bird:State(if k == player and power > 0.02 then 8 else 7)
			else bird:State(if c.steerInput > 0.25 then 2 elseif c.steerInput < -0.25 then 3 else 1) end
		end
		if ears and bird.state ~= bird.heard then
			bird.heard = bird.state
			ears:Bird(k, bird.state)
		end
		bird:Update(dt)
	end
end
local function drawBlocks(dt: number)
	local parts, frames = {}, {}
	for _, b in race.blocks.awake do
		if b.active then
			table.insert(parts, blockParts[b.id])
			table.insert(frames, blockFrame(b))
			if b.scale and blockParts[b.id]:GetAttribute("Scale") ~= b.scale then -- grows behind the champion
				blockParts[b.id]:SetAttribute("Scale", b.scale)
				blockParts[b.id].Size = b.size * math.max(b.scale, 0.02)
			end
		end
	end
	local kept = {}
	for _, d in debris do
		d.left -= dt
		if d.left <= 0 then d.part:Destroy() continue end
		table.insert(kept, d)
		do
			d.vel += Vector3.new(0, -19.6, 0) * dt
			d.pos += d.vel * dt
			if d.pos.Y < d.floor and d.vel.Y < 0 then d.pos = Vector3.new(d.pos.X, d.floor, d.pos.Z) d.vel *= Vector3.new(0.6, -0.35, 0.6) d.turn *= 0.6 end
			local s = d.turn.Magnitude * dt
			if s > 1e-4 then d.angle = CFrame.fromAxisAngle(d.turn.Unit, s) * d.angle end
			if d.left < 0.25 then d.part.Size = d.size * math.max(d.left / 0.25, 0.05) end
			table.insert(parts, d.part)
			table.insert(frames, CFrame.new(S.Point(d.pos)) * d.angle)
		end
	end
	debris = kept
	if #parts > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
end

-- what the powers add to a kart: helmets, a pig that holds on (whirlwind, balloon and boulder belong to the effects)
function noGear() for _, g in gears do for _, q in g do q.part:Destroy() end end gears = {} end
local function wear(g, id: string, kind: string)
	if not g[id] then
		local p, c = thing(kind)
		local bubble = p:FindFirstChild("helmet2")
		if bubble then bubble.Transparency = 0.02 end -- at 0 the clear parts of its picture would be solid
		p.Parent = world
		g[id] = {part = p, off = KartView.Offset(S, c)}
	end
	g[id].on = true
	return g[id]
end
function gear(i: number, k, v, dt: number)
	gears[i] = gears[i] or {}
	local g, a, h = gears[i], k.ability, k.car.helmets
	for _, q in g do q.on = false end
	local base = S.Frame(v.pos, v.right, v.up, v.fwd)
	if h then
		for n = 1, h.left do
			local q = wear(g, "helmet" .. n, "helmet")
			q.part.CFrame = base * CFrame.Angles(0, h.turn + n * 2 * math.pi / 3, 0) * CFrame.new(0, h.def.above * S.k, h.def.around * S.k) * q.off
		end
	end
	if k.stuck then
		local q = wear(g, "pig", "minion")
		q.part.CFrame = base * CFrame.new(0, 1.3 * S.k, -1.1 * S.k) * CFrame.Angles(0, 0, math.sin(os.clock() * 20) * 0.15) * q.off
	end
	for id, q in g do if not q.on then q.part:Destroy() g[id] = nil end end
end
local function drawSpots()
	for _, s in race.spots do
		if not s.part then continue end
		spots[s] = true
		s.part.CFrame = CFrame.new(S.Point(s.pos)) * CFrame.Angles(0, if s.power.SpinForce then os.clock() * 12 else 0, 0) * KartView.Offset(S, s.centre)
	end
	for s in spots do if s.left <= 0 or race.state == "Sling" then s.part:Destroy() spots[s] = nil end end
end

local function frame(dt: number)
	dt = math.min(dt, 0.1)
	local size = viewSize()
	front:Update(dt, size.X, size.Y, camera)
	menu:Update(dt, size.X, size.Y)
	party:Update(dt, size.X, size.Y)
	local wait = if photos and results.result then photos:Hold() else 0
	if job and job.marks and results.result and results.clock > 5.2 + wait then
		local marks = job.marks
		job.marks = nil
		showBoard(marks)
	end
	updateTasks(dt, size)
	foot:Visible(results.result ~= nil and results.clock > 3 and not job.intro and not board)
	foot.locked = job ~= nil and job.marks ~= nil -- first the challenges are shown
	if foot.frame.Visible then foot:Update(dt, size.X, size.Y) end
	if photos and results.result and not job.intro then photos:Present(results.root, results.clock - results.Arrived, size.X, size.Y, Vector2.new(size.X / 2, (0.5 + 0.40491) * size.Y)) end
	script:SetAttribute("Screen", front.name)
	script:SetAttribute("Paused", paused)
	if STUDIO and script:GetAttribute("Event") then -- test aid: start this event
		local name = script:GetAttribute("Event")
		script:SetAttribute("Event", nil)
		task.spawn(function()
			if race then endRace() end
			start({file = name, kart = script:GetAttribute("Kart") or "kart_red_upgrade1"})
		end)
	end
	if paused and pauseCam and race and not busy then
		pauseCam:Update(dt, car:View())
		camera.FieldOfView = math.deg(pauseCam.Fov)
		camera.CFrame = CFrame.lookAt(S.Point(pauseCam.Eye), S.Point(pauseCam.Look), S.Dir(pauseCam.Up))
	end
	if not race or busy or paused or (STUDIO and script:GetAttribute("Freeze")) then return end
	if race.state == "Sling" and ready and (not race.party or race.touched) then held(dt) else aimDots:Update(dt, car, nil) end
	local touch = race.state == "Race" and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	gui.SteerLeft.Visible, gui.SteerRight.Visible = touch, touch
	local dir, axis = steerInput()
	if STUDIO and script:GetAttribute("Auto") and race.state == "Race" then dir, axis = autopilot(), 0 end
	local steer = if race.state == "Race" then steering:Update(dt, dir, axis) else 0
	if jenga and race.flying then
		if not flight and jenga.kart then -- CGameModeJenga::Update
			fxs:Play("jenga_boost", jenga.kart.CFrame)
			flight = fxs:Play("kart_trail", jenga.kart.CFrame)
		elseif flight and flight ~= true and jenga.kart and not jenga.hit then flight:Move(jenga.kart.CFrame)
		elseif flight and flight ~= true then flight:Stop() flight = true end
		local what = jenga:Update(dt)
		if jenga.boom then -- TNT went off
			fxs:Play("destructible/tnt_explosion", CFrame.new(jenga.boom))
			jenga.boom = nil
		end
		for _, n in jenga.news do -- {what, where, how hard}
			if n[1] == "kart" then ears:Crash(player, n[3])
			elseif n[1] == "pig" then
				fxs:Play("destructible/death_pig_v2", CFrame.new(n[2]))
				Sound.Play("ABY_jenga_breakables_minion_pop", {at = n[2]})
				Sound.Play("ABY_voice_minion_crowd_cheers", {at = n[2]})
			elseif n[1] == "pop" then -- the kart is gone (KartDestructionEffect, CVoiceController::OnPlayerPop)
				fxs:Play("destructible/kart_destroyed", CFrame.new(n[2]))
				fxs:Play("destructible/kartdestroyedbits", CFrame.new(n[2]))
				Sound.Play(if string.find(player.bird, "pig") then "ABY_general_pig_pop" else "ABY_general_bird_pop", {at = n[2]})
			else
				Sound.Play(n[1], {at = n[2]})
				if string.find(n[1], "splash$") then fxs:Play("destructible/watersplash_3m", CFrame.new(n[2])) end
			end
		end
		jenga.news = {}
		if jenga.hit and not race.birdOut then -- the bird is thrown out by the first thing the kart hits (OnCarCollision)
			race.birdOut = true
			ears:Smash(player)
			for _, m in views[player.id]:Detach("pilot") do
				m.part.Parent = world
				table.insert(debris, {part = m.part, pos = car.pos + car.up * 0.6, vel = jenga:gameSpot(jenga.kart.Position + jenga.kart.AssemblyLinearVelocity * 0.4) - jenga:gameSpot(jenga.kart.Position) + Vector3.new(0, 9, 0), turn = rng:NextUnitVector() * 6, angle = m.cframe.Rotation, left = 2, floor = -8, size = m.part.Size})
			end
		end
		if what then
			if flight and flight ~= true then flight:Stop() end
			flight = nil
			race.birdOut = nil
			views[player.id]:Attach("pilot")
		end
		if what == "done" then Sound.Music(if race.won then "ABY_music_win_race" else "ABY_music_lose_race") end
		if what == "again" then
			race:ToStart()
			race.state = "Sling"
			player.car.finished = nil
			power = 0
			cam = ChaseCam.new(track)
			cam.frame = car.sling
			gui.PullArea.Visible = true
			slings[player.id].model:Destroy()
			slings[player.id] = KartView.NewSling(S, props:WaitForChild("slingshot"), require(models.slingshot_model), car.sling, world)
		end
	end
	for i, k in race.karts do minds[i] = {k.uses, k.position, k.car.vel} end
	if job.party then job.party:Frame(dt, steer) end
	local happened = race:Update(dt, steer, if brakeKey:GetState() then 1 else 0)
	birds(dt, happened)
	fxs:Events(happened)
	ears:Events(happened)
	ears:Update(dt, power)
	if tasks then tasks:Update(dt, steer, happened) end
	for _, e in happened do
		if e[1] == "fly" and jenga then -- the pigs see it coming (CKartController::Update)
			jenga:Fly(car)
			Sound.Play("ABY_voice_minion_crowd_scared", {at = S.Point(car.pos)})
		end
		if e[1] == "respawn" and e[2] == player.id then steering.v = 0 cam:Cut() script:SetAttribute("Respawns", (script:GetAttribute("Respawns") or 0) + 1) end
		if e[1] == "part" or e[1] == "wreck" then -- a part, or the bird, flies off
			local k, pilot = race.karts[e[2]], e[1] == "wreck"
			local c = k.car
			local away = c.rot:VectorToWorldSpace(e[3].centre)
			local vel = c.vel * (if pilot then 0.9 else 0.6) + away.Unit * 4 + Vector3.new(0, if pilot then 9 else 5, 0)
			local turn = rng:NextUnitVector() * rng:NextNumber(4, 9)
			for _, m in views[e[2]]:Detach(e[3].name) do
				m.part.Parent = world
				table.insert(debris, {part = m.part, pos = c.pos + away, vel = vel, turn = turn, angle = m.cframe.Rotation, left = if pilot then 2 else 2.5, floor = c.pos.Y - 0.35, size = m.part.Size})
			end
			script:SetAttribute(if pilot then "Wrecks" else "PartsOff", (script:GetAttribute(if pilot then "Wrecks" else "PartsOff") or 0) + 1)
		elseif e[1] == "respawn" then views[e[2]]:Attach("pilot")
		elseif e[1] == "repair" then for _, n in views[e[2]].names do views[e[2]]:Attach(n) end end
		if e[1] == "drop" then
			local b = e[2]
			local p = if b.kind == "bubble" then newBubble(1) else thing(b.kind)
			b.size, p.Parent = p.Size, world
			if b.scale then p.Size *= 0.02 end
			blockParts[b.id] = p
		end
		if e[1] == "spot" then e[2].part, e[2].centre = thing(if e[2].power.SpinForce then "tornado" else "boost_pad") e[2].part.Parent = world end
		if (e[1] == "smash" or e[1] == "boom") and blockParts[e[2].id] then
			blockParts[e[2].id]:Destroy()
			smash(e[2], e[1] == "boom")
			script:SetAttribute("Smashed", (script:GetAttribute("Smashed") or 0) + 1)
		end
	end
	if race.state == "Finished" and not resultShown then
		resultShown = true
		local result = race:Result()
		result.double = front.state and front.state.doubler
		local marks = nil
		if tasks then -- finished rounds are worth points, too (ScoreCounterChallenges)
			result.score += 1000 * (job.round - 1)
			for i, limit in result.limits do if result.score >= limit then result.stars = math.max(result.stars, i) end end
			marks = tasks:Finish(result)
			job.marks = marks
		end
		if job.e and job.bird and result.won and not Progress.Event(front.state, job.e, job.t, job.i).done then result.gems = Progress.Data.BossGems[(job.stage or 0) + 1] end
		result.before = job.e ~= nil and not job.bird and Progress.Event(front.state, job.e, job.t, job.i).done
		if job.intro ~= 1 and not job.party then
			results.hold = if job.intro then 0 else photos:Hold()
			results:Open(result)
		end
		if job.intro then -- no results: straight on to the next step
			local mine = job
			task.delay(if job.intro == 1 then 1.2 else 2.4, function()
				if job ~= mine or not race then return end
				front:Ask("intro", mine.intro)
				endRace()
				front:Go("episodes")
				front:FirstSteps()
			end)
		end
		if job.e then
			local mine, gems, gift = job, race.gems, race.gift
			task.spawn(function()
				local worked, news = front:Ask("finish", {coins = result.coins, winnings = result.winnings, score = result.score, stars = result.stars, won = result.won}, {gems = gems, gift = gift, marks = marks})
				if worked then mine.news = news end
			end)
		end
		if race.mode ~= "JENGA" then cam:SetMode("Finish") end
	end
	local view = car:View()
	cam:Update(dt, view)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = math.deg(cam.Fov)
	camera.CFrame = CFrame.lookAt(S.Point(cam.Eye), S.Point(cam.Look), S.Dir(cam.Up))
	if jenga and (race.flying or race.state == "Finished") then -- ours: the camera stops in front of the tower and watches
		jenga.eye = jenga.eye or cam.Eye
		local to = Vector3.new(jenga.mid.X, jenga.mid.Y + 7, jenga.hi.Z + 34)
		jenga.eye += (to - jenga.eye) * math.min(2.5 * dt, 1)
		camera.CFrame = CFrame.lookAt(S.Point(jenga.eye), S.Point(jenga.mid))
	elseif jenga then jenga.eye = nil end
	if jenga then
		jenga:Show(camera.CFrame.Position)
		jenga:Live(dt, camera.CFrame.Position)
		for _, n in jenga.set.news do -- {what, where in the world, the frame of the smoke}
			if n[1] == "fire" then
				fxs:Play("env_fx/vfx_cannon_fire", n[3])
				Sound.Play("ABY_jenga_canon", {at = n[2]})
			elseif n[1] == "burst" then
				fxs:Play("destructible/cannon_ball_impact", CFrame.new(n[2]))
				Sound.Play("ABY_jenga_cannonball_explosion", {at = n[2]})
			else
				fxs:Play("destructible/watersplash_3m", CFrame.new(n[2]))
				Sound.Play("ABY_jenga_breakables_splash", {at = n[2]})
			end
		end
		table.clear(jenga.set.news)
		if race.state == "Race" and not race.flying and player.dist > require(ABG.JengaSet).Near then -- CGameModeJenga::OnWeaponFire
			local x, y = jenga.set:Shake((cam.Eye - cam.Look).Magnitude, cam.Fov)
			camera.CFrame *= CFrame.new(x * S.k, y * S.k, 0)
		end
		local pig = race.state ~= "Finished" and jenga:Chatter(dt)
		if pig then Sound.Play("ABY_voice_minion_chatter_jenga", {at = pig}) end
	end
	local drawn3d = {}
	for i, k in race.karts do
		local v = if k == player then view else k.car:View()
		local a = k.ability
		if a and a.def.float then -- Stella's power lifts the kart, inside a bubble
			local up = math.min(math.min(a.time, a.def.time - a.time) / a.def.floatTime, 1)
			k.lift = v.up * (a.def.float * (2 * up - up * up))
			v.pos += k.lift
		else k.lift = nil end
		gear(i, k, v, dt)
		drawn3d[i] = v
		k.view = v
		views[i]:Update(k.car, v, k.damage)
		slings[i]:Update(if k.car.sling then v else nil)
	end
	drawItems(dt)
	drawBlocks(dt)
	look:Update(dt, camera, drawn3d)
	moving:Update(dt, camera.CFrame.Position)
	fxs.eye = camera.CFrame
	fxs:Update(dt, cam.Eye)
	drawSpots()
	if shelf then
		if race.state ~= "Sling" then shelf:Destroy() shelf = nil else if ready then popShelf(dt) end shelf:Visible(ready and not drag and keyPull == 0) shelf:Update(dt, size.X, size.Y) end
	end
	-- the price of using the power again hangs under its button
	local tag = player.uses == 0 and canPay()
	if tag and not price then
		price = require(ABG.Screen).new(gui)
		price.frame.ZIndex = 8
		price:Add({id = "plate", s = "button_4", x = 0, y = 0, w = 0.10741, h = 0.05762, z = 0.1}, 10)
		price:Add({id = "gem", s = "currency_gems", x = -0.024, y = 0, w = 0.02488, h = 0.03981, z = 0.1}, 12)
		price:Add({id = "cost", text = "", x = 0.013, y = -0.0029, k = 0.04344, font = 1, c = 0xe4f7ff, z = 0.1}, 14)
	end
	if price then
		price:Visible(tag)
		if tag then
			local free = front.state.abilities > 0
			price:Set("cost", {text = if free then Menu.Words.FREE else tostring(Progress.Data.Ability.Before), dx = if free then -0.012 else 0, fit = 0.08})
			price:Set("gem", {show = not free})
			local b = hud.button
			price:Move((b.Position.X.Offset + b.Size.X.Offset / 2 - size.X / 2) / size.Y, (b.Position.Y.Offset + b.Size.Y.Offset * 1.12 - size.Y / 2) / size.Y)
			price:Update(dt, size.X, size.Y)
		end
	end
	photos:Update(dt, size.X, size.Y, camera.FieldOfView)
	foot:Show("^photo", #photos.shots > 0)
	local lain = photos:Lain()
	if not lain then foot:Show("^photo[fc]", false) end
	foot:Set("photo", {a = if lain then 1 else 0.5})
	foot:Set("photopic", {a = if lain then 1 else 0.5})
	foot:Set("photocount", {text = tostring(#photos.shots)})
	updateHint(dt, size)
	if race.state ~= "Finished" then hud.gems = front.state.gems + (race.gems or 0) end -- the purse and what was found on the way (added to the purse at the end)
	hud.low = shelf ~= nil -- the words below the kart while the power-ups stand above it
	hud:Update(size.X, size.Y, race.state == "Sling" and not drag and keyPull == 0 and not (hint and hint.y == 0.12) and (if ready then "Pull Back" else "Loading..."), dt, steering.v)
	results:Update(dt, size.X, size.Y)
	hud.root.Visible = (not results.result or results.clock < 2.2) and not (job.party and party.screen)
	script:SetAttribute("State", race.state)
	script:SetAttribute("Mode", race.mode)
	script:SetAttribute("Left", race.left)
	script:SetAttribute("Fruit", race.fruit)
	script:SetAttribute("Gates", (race.passed or 0) .. " passed, " .. (race.missed or 0) .. " missed")
	script:SetAttribute("Tries", race.tries)
	script:SetAttribute("Speed", car.speed)
	script:SetAttribute("Position", player.position)
	script:SetAttribute("Coins", player.coins)
	script:SetAttribute("Distance", player.dist)
end

GuiService.TouchControlsEnabled = false
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) -- it would lie over the score
local drawn = 0
RunService:BindToRenderStep("ABGDrive", Enum.RenderPriority.Camera.Value, function(dt)
	drawn = os.clock()
	frame(dt)
end)
if STUDIO then RunService.Heartbeat:Connect(function(dt) if os.clock() - drawn > 1 then frame(dt) end end) end -- see viewSize
Sound.Load()
front:Ask("get")
ReplicatedStorage:WaitForChild("Bought").OnClientEvent:Connect(function(news) -- paid with Robux and handed out by the server
	front:Ask("get")
	front:Bought(news)
end)
front:Go("landing")
do
	local own, soon = {}, {} -- the karts the player drives, then the others of the worlds he can reach
	local st = front.state
	for _, id in st and st.current or {} do table.insert(own, Progress.Karts[id].Model) end
	for e = 1, 5 do
		if st and Progress.EpisodeOpen(st, e) then for _, id in Progress.Showroom(st, Progress.Data.Episodes[e].Karts) do table.insert(soon, Progress.Karts[id].Model) end end
	end
	local ok, back = pcall(function() return game:GetService("TeleportService"):GetLocalPlayerTeleportData() end)
	Loader.Start(props, own, soon, function() return race == nil and not busy end, party.races or (ok and back ~= nil), function()
		for _, point in {"Showroom", "Kart", "Character01", "Character02", "Episode", "Landing"} do
			front.scene:Look(point)
			for _ = 1, 8 do RunService.RenderStepped:Wait() end
		end
	end)
end
do
	local ok, back = pcall(function() return game:GetService("TeleportService"):GetLocalPlayerTeleportData() end)
	party:Arrive(if ok then back else nil)
end
if STUDIO then -- test aid: script.Test:Invoke("Go", "garage") calls the menu, "press" a button of the screen on top
	local test = Instance.new("BindableFunction")
	test.Name = "Test"
	test.OnInvoke = function(what, ...)
		if what == "again" then return again() elseif what == "leave" then return leave() elseif what == "race" then return race and race.state
		elseif what == "at" then -- where the player's kart is
			local k = race and race.player
			return k and {d = k.dist, v = k.car.speed, up = k.car.up.Y, wheels = k.car:WheelsDown(), lat = k.lateral, h = k.car.pos.Y - race.path:At(k.dist).Y, place = k.position, state = race.state, backs = k.backs or 0, total = race.path.Total, x = k.car.pos.X, y = k.car.pos.Y, z = k.car.pos.Z}
		elseif what == "launch" then race:Launch(player, ...) cam:SetMode("Race") gui.PullArea.Visible = false return end
		if what == "get" then return front[...] end
		if what == "online" then return party[(...)](party, select(2, ...)) end
		if what == "karts" then -- where every kart is on this device
			local l = {}
			for i, k in if race then race.karts else {} do l[i] = {i = if k.guest then k.guest.index else k.remote or (job.index or 0), kind = if k.guest then "guest" elseif k.remote then "bot" else "me", d = math.floor(k.dist), place = k.position, done = k.finished, bird = k.bird, kart = k.name} end
			return l
		end
		if what == "set" then local k, v = ... front[k] = v front:Refresh() return end
		if not front[what] then return "no " .. what end
		return front[what](front, ...)
	end
	test.Parent = script
	task.spawn(function() -- tests with several players: the server asks for one of them
		local call = ReplicatedStorage:WaitForChild("TestCall", 20)
		if call then call.OnClientInvoke = function(what, ...) if what == "attribute" then script:SetAttribute(...) return true end return test:Invoke(what, ...) end end
	end)
end
