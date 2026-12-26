-------------------------------------------------
-- Labor Power: the hammer with "working / total" at the banners of the player's cities, included by CityBannerManager.lua.
-- Blue when some are idle. Without the game option it stays hidden and nothing is asked
-------------------------------------------------
include("LaborPowerCommon")

local INTERFACEMODE_LABOR_POWER = GameInfoTypes.INTERFACEMODE_LABOR_POWER
local CACHE_SECONDS = 0.5	-- all banners are often refreshed at once, one after the other

local g_bOption = IsLaborPower()
local g_cities = nil		-- city ID -> its table of GetLaborPowerCities
local g_time = 0

local function GetCity(iCity)
	if g_cities == nil or os.clock() - g_time > CACHE_SECONDS then
		g_cities = {}
		for _, c in ipairs(LaborPower.GetPlayer():GetLaborPowerCities()) do
			g_cities[c.City] = c
		end
		g_time = os.clock()
	end
	return g_cities[iCity]
end

-- Returns whether something changed, then the row of icons needs a new size
function UpdateLaborPowerBanner(cityBanner)
	local controls = cityBanner.SubControls
	-- Banners of other teams do not have it
	if not g_bOption or controls.LaborPowerIcon == nil then
		return false
	end
	local c = cityBanner.playerID == Game.GetActivePlayer() and LaborPower.IsOn() and GetCity(cityBanner.cityID) or nil
	controls.LaborPowerIcon:SetHide(c == nil)
	if c == nil then
		controls.LaborPowerKey = nil
		return true
	end
	local key = table.concat({ c.City, c.LaborPower, c.Cap, c.Working, c.Idle, c.Travelling, c.Missing, c.Helpers, c.Away, c.Incoming, c.Orders, tostring(c.Locked), tostring(c.Priority) }, ",")
	if controls.LaborPowerKey == key then
		return false
	end
	controls.LaborPowerKey = key
	controls.LaborPowerHammer:SetColor(LaborPower.COLORS[c.Idle > 0 and "IDLE" or "LABOR_POWER"])
	local text = c.Working .. "/" .. c.LaborPower
	controls.LaborPowerNumber:SetText(c.Idle > 0 and LaborPower.Idle(text) or text)
	controls.LaborPowerIcon:SetSizeX(controls.LaborPowerNumber:GetSizeX() + 22)
	controls.LaborPowerIcon:SetToolTipString(LaborPower.GetCityTooltip(c))
	return true
end

-- f: called after every change
function ListenToLaborPowerBanners(f)
	if g_bOption then
		LaborPower.ListenToChanges(function()
			g_cities = nil
			f()
		end)
	end
end

-- In the Build View a banner is a part of its tile
function IsLaborPowerMode(iMode)
	return INTERFACEMODE_LABOR_POWER ~= nil and (iMode or UI.GetInterfaceMode()) == INTERFACEMODE_LABOR_POWER
end

function SetLaborPowerBannerClick(button, bOn)
	if bOn then
		button:RegisterCallback(Mouse.eRClick, function() LuaEvents.LaborPowerBack() end)
	elseif g_bOption then
		button:ClearCallback(Mouse.eRClick)
	end
end
