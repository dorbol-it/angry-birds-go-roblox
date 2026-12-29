-- Gives every player only the track of the event he is about to drive: a copy in his own PlayerGui, which nobody else receives.
local Models = game:GetService("ServerStorage"):WaitForChild("TrackModels")
local ask = Instance.new("RemoteFunction")
ask.Name = "GetTrack"
ask.OnServerInvoke = function(player, name)
	local gui = player:WaitForChild("PlayerGui")
	local old = gui:FindFirstChild("Track")
	if old then old:Destroy() end
	local model = type(name) == "string" and Models:FindFirstChild(name)
	if not model then return nil end
	local box = Instance.new("Folder")
	box.Name = "Track"
	local copy = model:Clone()
	copy.Parent = box
	box.Parent = gui
	return #model:GetChildren()
end
ask.Parent = game:GetService("ReplicatedStorage")
