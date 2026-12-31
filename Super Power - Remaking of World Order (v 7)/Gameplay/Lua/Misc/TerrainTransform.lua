--Build Improvements Effects
local iImprovementCitadel = GameInfoTypes["IMPROVEMENT_CITADEL"]
local iImprovementCoastalCitadel = GameInfoTypes["IMPROVEMENT_COASTAL_FORT"]
local iImprovementTunnel = GameInfoTypes["IMPROVEMENT_TUNNEL"]
local iImprovementRail = GameInfoTypes["ROUTE_RAILROAD"]


function ImprovementBuilt(iPlayer, x, y, eImprovement)
	local player = Players[iPlayer]
	if player == nil then return end

	local pPlot = Map.GetPlot(x, y)
	if pPlot == nil then return end

	if eImprovement == iImprovementCitadel
	or eImprovement == iImprovementCoastalCitadel
	then		
		SetCitadelUnits(iPlayer, x, y)
	elseif eImprovement == iImprovementTunnel then
		pPlot:SetRouteType(iImprovementRail)
	end

end
GameEvents.BuildFinished.Add(ImprovementBuilt) 

print("TerrainTransform Check Pass!")