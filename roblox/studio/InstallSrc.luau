-- Development aid: puts the code that was just inserted as ServerStorage.src in its place. require(this:Clone())(a new line that must be in it, module)
return function(line, name)
	local RS, SS = game.ReplicatedStorage, game.ServerStorage
	local s = SS.src
	for _, d in s:GetDescendants() do if d:IsA("PackageLink") then d:Destroy() end end
	local m = s.ABG:FindFirstChild(name, true) or s.ABGClient:FindFirstChild(name)
	if not m.Source:find(line, 1, true) then s:Destroy() return "old version" end
	RS.ABG:Destroy() s.ABG.Parent = RS
	local sp = game.StarterPlayer.StarterPlayerScripts
	sp.Drive:Destroy() s.ABGClient.Drive.Parent = sp
	for _, c in s.ABGServer:GetChildren() do
		local old = game.ServerScriptService:FindFirstChild(c.Name)
		if old then old:Destroy() end
		c.Parent = game.ServerScriptService
	end
	for _, c in s.ABGFirst:GetChildren() do
		local old = game.ReplicatedFirst:FindFirstChild(c.Name)
		if old then old:Destroy() end
		c.Parent = game.ReplicatedFirst
	end
	s:Destroy()
	return "installed"
end
