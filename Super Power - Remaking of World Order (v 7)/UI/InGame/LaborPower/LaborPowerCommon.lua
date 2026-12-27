-------------------------------------------------
-- Labor Power: what their screens share. Without the game option IsOn() is false and nothing is shown.
-- The DLL decides and keeps everything (CvLaborPower), these files only read it and send orders.
-------------------------------------------------
include("FLuaVector")
include("LaborPowerHelp")

LaborPower = {
	-- Signs, map and lists use the same colors: ivory was chosen automatically, gold is the player's order, red has stopped, blue is idle or on the way between cities
	COLORS = {
		LABOR_POWER = Vector4(0.93, 0.89, 0.77, 1),
		ORDER = Vector4(0.93, 0.75, 0.33, 1),
		STOPPED = Vector4(0.87, 0.33, 0.24, 1),
		LEFT_ALONE = Vector4(0.59, 0.59, 0.55, 1),
		IDLE = Vector4(0.56, 0.82, 0.91, 1),
	},
	MAX_PIPS = 4,
	BEST_ROUTE = -1,
}

-- Places on the sheet. Icons are there twice: 34 pixels for the map, 28 for lists
local ICONS = {
	IMPROVEMENT_FARM = 0, IMPROVEMENT_MINE = 1, IMPROVEMENT_TRADING_POST = 2, IMPROVEMENT_LUMBERMILL = 3, IMPROVEMENT_PASTURE = 4,
	IMPROVEMENT_CAMP = 5, IMPROVEMENT_PLANTATION = 6, IMPROVEMENT_QUARRY = 7, IMPROVEMENT_WELL = 8, IMPROVEMENT_OFFSHORE_PLATFORM = 9,
	IMPROVEMENT_GAS_RIG_MOD = 9, IMPROVEMENT_FISHING_BOATS = 10, IMPROVEMENT_FISHERY_MOD = 10, IMPROVEMENT_FISHFARM_MOD = 10,
	IMPROVEMENT_FEITORIA = 11, IMPROVEMENT_FORT = 11, IMPROVEMENT_TERRACE_FARM = 12, IMPROVEMENT_MOAI = 13, IMPROVEMENT_POLDER = 14,
	IMPROVEMENT_BRAZILWOOD_CAMP = 15, IMPROVEMENT_KASBAH = 16, IMPROVEMENT_CHATEAU = 17, IMPROVEMENT_BYZANTIUM_ANGELOKASTRO = 18,
	IMPROVEMENT_SHOSHONE_TIPI = 19, IMPROVEMENT_ETHIOPIA_COFFEE = 19, IMPROVEMENT_IROQUOIAN_FOREST_FARM = 0,
	IMPROVEMENT_CREATE_FOREST_MOD = 20, IMPROVEMENT_CREATE_JUNGLE_MOD = 20, IMPROVEMENT_TUNNEL = 21, IMPROVEMENT_PONTOON_BRIDGE_MOD = 22,
	IMPROVEMENT_COASTAL_FORT = 23, IMPROVEMENT_SHOSHONE_WILDDOME = 24, IMPROVEMENT_CAIRN = 25, IMPROVEMENT_CITADEL = 26, IMPROVEMENT_MAYA_ALTAR = 37,
	ROUTE_ROAD = 27, ROUTE_RAILROAD = 28,
	BUILD_REMOVE_FOREST = 29, BUILD_REMOVE_JUNGLE = 29, BUILD_REMOVE_MARSH = 30, BUILD_SCRUB_FALLOUT = 31, BUILD_REMOVE_ROUTE = 32, BUILD_REMOVE_ICE = 38,
	GEAR = 33, NO_GEAR = 34, CANCEL = 35, HAMMER = 36, SHEEP = 39,
}

function LaborPower.GetPlayer()
	return Players[Game.GetActivePlayer()]
end

function LaborPower.IsOn()
	local player = LaborPower.GetPlayer()
	return IsLaborPower() and player ~= nil
end

function LaborPower.Text(key, ...)
	return Locale.ConvertTextKey("TXT_KEY_LABOR_POWER_UI_" .. key, ...)
end

function LaborPower.Red(text)
	return "[COLOR_WARNING_TEXT]" .. text .. "[ENDCOLOR]"
end

function LaborPower.Idle(text)
	return "[COLOR:143:210:232:255]" .. text .. "[ENDCOLOR]"
end

-- An order runs a moment later, on all machines in the same order. It returns nothing.
-- GameEvents.LaborPowerChanged comes once for each, also when it was refused
function LaborPower.Send(name, ...)
	LaborPower.GetPlayer():SendAndExecuteLuaFunctionPostpone("CvLuaPlayer::l" .. name, ...)
end

-- Farm, Road, Repair ... The names of the other builds are whole sentences with links
local g_cleared = { BUILD_REMOVE_FOREST = "FEATURE_FOREST", BUILD_REMOVE_JUNGLE = "FEATURE_JUNGLE", BUILD_REMOVE_MARSH = "FEATURE_MARSH" }
function LaborPower.GetBuildName(iBuild)
	local build = GameInfo.Builds[iBuild]
	if build == nil then
		return ""
	end
	local made = build.ImprovementType and GameInfo.Improvements[build.ImprovementType] or build.RouteType and GameInfo.Routes[build.RouteType]
	if made then
		return Locale.ConvertTextKey(made.Description)
	elseif build.Type == "BUILD_REPAIR" then
		return LaborPower.Text("REPAIR")
	elseif g_cleared[build.Type] then
		return LaborPower.Text("CLEAR", Locale.ConvertTextKey(GameInfo.Features[g_cleared[build.Type]].Description))
	end
	return (Locale.ConvertTextKey(build.Description):gsub("%[[\\/]?LINK[^%]]*%]", ""))
end

-- Works without pictures of their own have a hammer
function LaborPower.SetIcon(control, icon, bLarge)
	local i = ICONS[icon] or ICONS.HAMMER
	if bLarge then
		control:SetTextureOffsetVal(i % 14 * 36 + 1, math.floor(i / 14) * 36 + 1)
	else
		control:SetTextureOffsetVal(i % 17 * 30 + 1, 108 + math.floor(i / 17) * 30 + 1)
	end
end

-- A repair shows what is repaired, with a hammer. row: the controls Icon and Hammer
function LaborPower.SetBuildIcon(row, iBuild, plot, bLarge)
	local build = GameInfo.Builds[iBuild]
	local icon = build.ImprovementType or build.RouteType or build.Type
	local bRepair = build.Type == "BUILD_REPAIR"
	if bRepair then
		local improvement, route = GameInfo.Improvements[plot:GetImprovementType()], GameInfo.Routes[plot:GetRouteType()]
		icon = plot:IsImprovementPillaged() and improvement and improvement.Type or route and route.Type or "HAMMER"
	end
	LaborPower.SetIcon(row.Icon, icon, bLarge)
	row.Hammer:SetHide(not bRepair or ICONS[icon] == nil or icon == "HAMMER")
end

-- One dot for each at work, one ring for each on the way. row: the controls Pips, Pip1 ...
function LaborPower.SetPips(row, iWorking, iComing, color)
	for i = 1, LaborPower.MAX_PIPS do
		local pip = row["Pip" .. i]
		pip:SetHide(i > iWorking + iComing)
		pip:SetTextureOffsetVal(i <= iWorking and 156 or 168, 200)
		pip:SetColor(LaborPower.COLORS[color])
	end
	row.Pips:SetHide(iWorking + iComing == 0)
	row.Pips:CalculateSize()
	row.Pips:ReprocessAnchoring()
end

-- The city that works a tile, or the owner of foreign land. iCity: the city if the core has told it already, false if it has none.
-- Asking for the tile is slow, it also looks for all who could come to it
function LaborPower.GetPlace(plot, iCity)
	local player = LaborPower.GetPlayer()
	local owner = Players[plot:GetOwner()]
	if owner ~= nil and owner ~= player then
		return owner:GetCivilizationShortDescription()
	end
	if owner and iCity == nil then
		local tile = player:GetLaborPowerTile(plot:GetX(), plot:GetY())
		iCity = tile and tile.City
	end
	local city = owner and iCity and player:GetCityByID(iCity)
	return city and city:GetName()
end

-- "Farm, Newtown"
function LaborPower.AddPlace(name, plot, iCity)
	local place = LaborPower.GetPlace(plot, iCity)
	return place and LaborPower.Text("NAME_AT", name, place) or name
end

-- "Farm", "Repair: Farm"
function LaborPower.GetWorkName(iBuild, plot)
	local build = GameInfo.Builds[iBuild]
	if build and build.Type == "BUILD_REPAIR" then
		local what = plot:IsImprovementPillaged() and GameInfo.Improvements[plot:GetImprovementType()] or GameInfo.Routes[plot:GetRouteType()]
		if what then
			return LaborPower.Text("REPAIR_WHAT", Locale.ConvertTextKey(what.Description))
		end
	end
	return LaborPower.GetBuildName(iBuild)
end

-- "Forest", or the name of the city
function LaborPower.GetPlotName(plot)
	if plot:IsCity() then
		return plot:GetPlotCity():GetName()
	end
	local feature = GameInfo.Features[plot:GetFeatureType()]
	return Locale.ConvertTextKey(feature and feature.Description
		or plot:IsMountain() and "TXT_KEY_PLOTROLL_MOUNTAIN"
		or plot:IsHills() and "TXT_KEY_PLOTROLL_HILL"
		or GameInfo.Terrains[plot:GetTerrainType()].Description)
end

function LaborPower.GetTurnsText(iTurns)
	return iTurns and iTurns >= 0 and LaborPower.Text("TURNS", iTurns) or LaborPower.Text("WAITING")
end

-- The DLL returns the exact usable and completion turns. A tile order and
-- a permanent transfer made on the same turn have different departure rules.
function LaborPower.CityName(id)
	local city = id and id >= 0 and LaborPower.GetPlayer():GetCityByID(id)
	return city and city:GetName() or LaborPower.Text("UNKNOWN_CITY")
end

function LaborPower.Departure(move)
	return move.DepartCity and move.DepartCity >= 0 and move.DepartCity or move.From
end

function LaborPower.ArrivalText(move)
	if move.TravelWhy then
		return LaborPower.Red(Locale.ConvertTextKey(move.TravelWhy))
	elseif not move.Turns or move.Turns < 0 then
		return LaborPower.Text("WAITING")
	elseif move.Arrival and move.Arrival >= 0 then
		return LaborPower.Text("ARRIVAL", LaborPower.GetTurnsText(move.Turns), move.Arrival)
	end
	return LaborPower.GetTurnsText(move.Turns)
end

function LaborPower.FinishText(work)
	local turns = LaborPower.GetTurnsText(work.TurnsLeft or work.Turns)
	if work.Finish and work.Finish >= 0 then
		return LaborPower.Text("FINISH", turns, work.Finish)
	end
	return turns
end

-- Group only identical journeys. These are descriptions, not extra people
-- to add to city totals. Keep the order of the core's lists.
function LaborPower.GetJourneyText()
	local player = LaborPower.GetPlayer()
	local cities = {}
	if not HasLaborPowerTravel() then return cities end
	local groups, list = {}, {}
	local function Add(move, kind)
		local from, home = LaborPower.Departure(move), move.Home or move.From
		local text = move.Arrived and LaborPower.Text("ARRIVED") or LaborPower.ArrivalText(move)
		local key = table.concat({kind, home or -1, from or -1, move.To or -1, text}, "|")
		if not groups[key] then
			groups[key] = { from = from, to = move.To, home = home, kind = kind, text = text, n = 0 }
			list[#list + 1] = groups[key]
		end
		groups[key].n = groups[key].n + 1
	end
	for _, move in ipairs(player:GetLaborPowerTransfers() or {}) do
		Add(move, move.Returning and "RETURN" or "MOVE")
	end
	if player.GetLaborPowerTrips then
		for _, trip in ipairs(player:GetLaborPowerTrips() or {}) do
			Add(trip, trip.Returning and "RETURN" or "SUPPORT")
		end
	end
	for _, g in ipairs(list) do
		local line = LaborPower.Text("JOURNEY", LaborPower.Text(g.kind), g.n, LaborPower.CityName(g.from), LaborPower.CityName(g.to), g.text)
		local function Show(id)
			if id and id >= 0 then cities[id] = cities[id] and cities[id] .. "[NEWLINE]" .. line or line end
		end
		Show(g.home)
		if g.to ~= g.home then Show(g.to) end
		if g.from ~= g.home and g.from ~= g.to then Show(g.from) end
	end
	return cities
end

function LaborPower.WorkDetails(work)
	local lines = {}
	if (work.LaborPower or 0) > 0 then
		lines[#lines + 1] = LaborPower.Text("SIGN_WORKING", work.LaborPower)
	end
	if (work.Coming or 0) > 0 and work.Arrival and work.Arrival >= 0 then
		local origin = work.From and work.From >= 0 and LaborPower.CityName(work.From)
		lines[#lines + 1] = LaborPower.Text(origin and "LAST_FROM" or "LAST_ARRIVAL", work.Coming, work.Arrival, origin or "")
	end
	lines[#lines + 1] = LaborPower.FinishText(work)
	return table.concat(lines, "[NEWLINE]")
end

-- A road ends at a tile next to its city, or in the middle of nowhere
function LaborPower.GetCityNear(x, y)
	local plot = Map.GetPlot(x, y)
	local city = plot:GetPlotCity()
	for iDirection = 0, DirectionTypes.NUM_DIRECTION_TYPES - 1 do
		local near = Map.PlotDirection(x, y, iDirection)
		local other = near and near:GetPlotCity()
		if other and (city == nil or city:IsCapital()) then
			city = other
		end
	end
	return city
end

-- The player's roads are named after the city they lead to
function LaborPower.GetRoadName(road)
	local first, last = road.Path[1], road.Path[#road.Path]
	local city = LaborPower.GetCityNear(last.X, last.Y) or LaborPower.GetCityNear(first.X, first.Y)
	return city and LaborPower.Text("ROAD_TO", city:GetName()) or Locale.ConvertTextKey(GameInfo.Routes[road.Route].Description)
end

-- "Town", "XXL"
local SIZES = { "TOWN", "SMALL", "MEDIUM", "LARGE", "XL", "XXL", "GLOBAL" }
function LaborPower.GetSizeName(city)
	return LaborPower.Text("SIZE_" .. (SIZES[city:GetScale()] or "TOWN"))
end

-- "2 working, 1 idle, 1 on the way here". c: a table of GetLaborPowerCities
function LaborPower.GetStateText(c)
	local text = LaborPower.Text("CITY_WORKING", c.Working)
	local function Add(key, n, Color)
		if n > 0 then
			local part = LaborPower.Text(key, n)
			text = LaborPower.Text("NEXT_JOIN", text, Color and Color(part) or part)
		end
	end
	Add("CITY_IDLE", c.Idle, LaborPower.Idle)
	Add("CITY_TRAVELLING", c.Travelling)
	Add("CITY_LOST", c.Missing, LaborPower.Red)
	Add("CITY_INCOMING", c.Incoming)
	return text
end

-- With those that are at other cities, and those that came from there
function LaborPower.GetNumbersText(c)
	local text = LaborPower.GetStateText(c)
	if c.Away > 0 then
		text = text .. "[NEWLINE]" .. LaborPower.Text("CITY_AWAY", c.Away)
	end
	if c.Helpers > 0 then
		text = text .. "[NEWLINE]" .. LaborPower.Text("CITY_HELPERS", c.Helpers)
	end
	return text
end

-- What the banner and the lists have no room for
function LaborPower.GetCityTooltip(c)
	local lines = { LaborPower.Text("CITY_POWER", c.LaborPower, c.Cap), LaborPower.GetNumbersText(c) }
	if c.Orders > 0 then
		lines[#lines + 1] = LaborPower.Text("CITY_ORDERS", c.Orders)
	end
	if c.Locked then
		lines[#lines + 1] = "[ICON_LOCKED] " .. LaborPower.Text("LOCK_ON")
	end
	if c.Priority then
		lines[#lines + 1] = LaborPower.Text("PRIORITY_ON")
	end
	return table.concat(lines, "[NEWLINE]")
end

-- GameEvents: the game runs each handler in a Lua thread of its own and drops that thread right afterwards.
-- Controls and ContextPtr keep the thread in which they were given a function (RegisterCallback, SetUpdate ...),
-- and use it again when they call or replace the function. With a dropped thread the game crashes.
-- LuaEvents are no way out, their handlers run in the thread of the caller.
-- So a handler of GameEvents must not touch a control or call a LuaEvent. It only notes what happened and starts a timer

-- Calls f once after some seconds, however often it was asked for, or not at all after nil. Make timers while the file is loaded, never in a handler:
-- the update of the context stays registered from then on. Timers of a context run in the order in which they were made
local g_timers = {}
function LaborPower.NewTimer(f)
	local timer = { f = f }
	g_timers[#g_timers + 1] = timer
	if #g_timers == 1 then
		ContextPtr:SetUpdate(function(fDTime)
			for _, t in ipairs(g_timers) do
				if t.wait then
					t.wait = t.wait - fDTime
					if t.wait <= 0 then
						t.wait = nil
						t.f()
					end
				end
			end
		end)
	end
	return function(fSeconds)
		timer.wait = fSeconds and math.min(timer.wait or fSeconds, fSeconds)
	end
end

-- Handlers of a context go with it
local g_listeners = {}
function LaborPower.Listen(event, f)
	event.Add(f)
	g_listeners[#g_listeners + 1] = { event, f }
end
function LaborPower.StopListening()
	for _, listener in ipairs(g_listeners) do
		listener[1].Remove(listener[2])
	end
	g_listeners = {}
end

-- After every change of the active player's Labor Power, and after what our screens do that is no order.
-- LaborPowerSigns.lua, which is always loaded, passes the changes of the core on, once a frame. f gets their number, or nil
function LaborPower.ListenToChanges(f)
	LaborPower.Listen(LuaEvents.LaborPowerChanged, f)
end
