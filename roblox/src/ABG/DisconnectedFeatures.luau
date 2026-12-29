-- Everything of 1.8.7 that would reach outside the game (the shop gives everything away for free, see Data.Store): codes, online races, Telepods. The screens look and open like the
-- original, but their last step ends here: nothing is paid, sent or granted. What to do with each is our decision (see PORT_STATUS.md).
local D = {}

D.Features = {
	code = "entering a code",
	daily = "Daily Event",
	multiplayer = "online, team and local races",
	telepod = "Telepods and the camera",
}

-- set by the menu: shows a short message
D.show = function(_: string) end

function D.Use(feature: string)
	assert(D.Features[feature], feature)
	D.show("Not available yet")
	return false
end

return D
