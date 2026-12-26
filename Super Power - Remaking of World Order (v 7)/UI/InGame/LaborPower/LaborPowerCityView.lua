-------------------------------------------------
-- Labor Power: the block in the city screen, included by CityView.lua. Only the numbers, everything else is in the Build View
-------------------------------------------------
include("LaborPowerCommon")

local g_bHeadingOpen = true

function UpdateLaborPower(city)
	local bShow = LaborPower.IsOn() and city:GetOwner() == Game.GetActivePlayer()
	Controls.LaborPowerHeader:SetHide(not bShow)
	Controls.LaborPowerBox:SetHide(not bShow or not g_bHeadingOpen)
	if not bShow then
		return
	end
	local c = LaborPower.GetPlayer():GetLaborPowerCity(city:GetID())
	Controls.LaborPowerHeaderLabel:SetText((g_bHeadingOpen and "[ICON_MINUS] " or "[ICON_PLUS] ") .. LaborPower.Text("CITY_POWER", c.LaborPower, c.Cap))
	Controls.LaborPowerHeader:SetToolTipString(LaborPower.Text("CITY_HEADER_TT"))
	if g_bHeadingOpen then
		Controls.LaborPowerNumbers:SetText(LaborPower.GetNumbersText(c))
		Controls.LaborPowerLink:SetText(LaborPower.Text(c.InPool and "CITY_CONNECTED" or "CITY_ALONE"))
		Controls.LaborPowerBox:CalculateSize()
		Controls.LaborPowerBox:ReprocessAnchoring()
	end
end

Controls.LaborPowerHeader:SetHide(true)
Controls.LaborPowerBox:SetHide(true)
Controls.LaborPowerHeader:RegisterCallback(Mouse.eLClick, function()
	g_bHeadingOpen = not g_bHeadingOpen
	OnCityViewUpdate()
end)
LaborPower.ListenToChanges(function()
	if UI.IsCityScreenUp() then
		OnCityViewUpdate()
	end
end)
