-- Run on the client in a playtest (execute_luau): lists what the interface shows; tools/guishot.js draws it. For when the Studio window is not visible and draws nothing.
local ABG = game.ReplicatedStorage.ABG
local Images, Glyphs = require(ABG.Data.Images), require(ABG.Data.Glyphs)
local names, chars = {}, {}
for n, id in Images do names[id] = n end
for f, F in Glyphs do chars[f] = {} for code, g in F.Glyphs do chars[f][g[1] .. "," .. g[2]] = code end end
local gui = game.Players.LocalPlayer.PlayerGui.Drive
local out = {string.format("S %d %d", gui.AbsoluteSize.X, gui.AbsoluteSize.Y)}
local function r(x) return math.round(x) end
local function walk(o, clip)
	if o:IsA("GuiObject") then
		if not o.Visible then return end
		local p, s = o.AbsolutePosition - gui.AbsolutePosition, o.AbsoluteSize
		if o.BackgroundTransparency < 1 then table.insert(out, string.format("F %d %d %d %d %s %.2f", r(p.X), r(p.Y), r(s.X), r(s.Y), o.BackgroundColor3:ToHex(), 1 - o.BackgroundTransparency)) end
		if o:IsA("ImageLabel") or o:IsA("ImageButton") then
			local n = names[o.Image] or "?" .. o.Image
			if o.ImageTransparency < 1 then table.insert(out, string.format("I %s %d %d %d %d %d %d %d %d %d %s %.2f", n, r(p.X), r(p.Y), r(s.X), r(s.Y), r(o.AbsoluteRotation), o.ImageRectOffset.X, o.ImageRectOffset.Y, o.ImageRectSize.X, o.ImageRectSize.Y, o.ImageColor3:ToHex(), 1 - o.ImageTransparency)) end
		end
		if o.Name == "Text" then -- a line of letters in one row
			local text, first, bare, font = {}, nil, true, nil
			for _, l in o:GetChildren() do
				if l:IsA("ImageLabel") and l.Visible then
					local n = names[l.Image]
					if n and string.find(n, "_fill$") then
						font = string.gsub(n, "_fill", "")
						local code = chars[font][l.ImageRectOffset.X .. "," .. l.ImageRectOffset.Y]
						table.insert(text, {l.Position.X.Offset, code or 63})
						first = first or l
					elseif n then bare = false end
				end
			end
			if first then
				table.sort(text, function(a, b) return a[1] < b[1] end)
				local t = {}
				for _, q in text do table.insert(t, string.format("%d:%d", r(q[1]), q[2])) end
				local g = first:FindFirstChildOfClass("UIGradient")
				table.insert(out, string.format("T %s %d %d %d %d %s %.2f %s %d %s", font, r(first.AbsolutePosition.X - gui.AbsolutePosition.X - text[1][1]), r(p.Y + first.Position.Y.Offset), r(first.AbsoluteSize.Y * 100 / first.ImageRectSize.Y), r(o.AbsoluteRotation), if g then g.Color.Keypoints[1].Value:ToHex() else first.ImageColor3:ToHex(), 1 - first.ImageTransparency, if g then g.Color.Keypoints[2].Value:ToHex() else "-", if bare then 1 else 0, table.concat(t, ",")))
			end
			return
		end
	end
	local kids = {}
	for i, c in o:GetChildren() do if c:IsA("GuiObject") then table.insert(kids, {c, c.ZIndex, i}) end end
	table.sort(kids, function(a, b) return if a[2] == b[2] then a[3] < b[3] else a[2] < b[2] end)
	for _, k in kids do walk(k[1]) end
end
walk(gui)
for i = 1, 900 do table.insert(out, string.rep("#", 80)) end -- long enough to be saved as a file instead of shown
return table.concat(out, "\n")
