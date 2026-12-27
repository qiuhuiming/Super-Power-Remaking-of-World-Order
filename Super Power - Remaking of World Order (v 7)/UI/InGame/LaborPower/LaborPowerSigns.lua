-------------------------------------------------
-- Labor Power: the signs on the map and the messages
-- A sign shows what is built, the turns left, a dot for each Labor Power at work and a ring for each on the way.
-- Ivory was chosen automatically, gold is the player's order, red has stopped.
-------------------------------------------------
include("LaborPowerCommon")

local REFRESH_DELAY = 0.3       -- seconds, many changes come at once
local MAX_SINGLE_NEWS = 3       -- more of one kind in a turn become one message
local MAX_NAMES = 5
local STOPPED_AGAIN_TURNS = 5   -- no second message about the same work before that
local SEARCH_AGAIN_TURNS = 10   -- a search that finds no road is slow, for example to an island

local g_signs = {}              -- plot index -> sign
local g_signPlayer = nil
local g_pool = {}
local g_bView = false           -- is the Build View open?
local g_news = {}               -- player -> list of messages
local g_told = {}               -- player -> what was told, city IDs and stopped work
local g_seen = {}               -- players whose cities were looked at
local g_noRoad = {}             -- player -> city ID -> turn in which no road to it was found

-------------------------------------------------
-- Signs
-------------------------------------------------
local function CollectSigns()
	local signs = {}
	local player = LaborPower.GetPlayer()
	local function Add(x, y, sign, lines)
		sign.tip = table.concat(lines, "[NEWLINE]")
		signs[Map.GetPlot(x, y):GetPlotIndex()] = sign
	end
	local function AddStopped(x, y, iBuild, name, why)
		Add(x, y, { color = "STOPPED", build = iBuild }, { name, LaborPower.Red(Locale.ConvertTextKey(why)) })
	end

	if g_bView then
		for _, tile in ipairs(player:GetLaborPowerTilesLeftAlone()) do
			Add(tile.X, tile.Y, { color = "LEFT_ALONE" }, { LaborPower.Text("LEFT_ALONE") })
		end
	end
	local function AddOrder(order)
		local plot = Map.GetPlot(order.X, order.Y)
		local name = LaborPower.AddPlace(LaborPower.GetWorkName(order.Build, plot), plot, order.City or false)
		if order.Stopped then
			AddStopped(order.X, order.Y, order.Build, name, order.Stopped)
		elseif order.Finish and order.Finish >= 0 then
			Add(order.X, order.Y, { color = "ORDER", build = order.Build, text = tostring(order.TurnsLeft) },
				{ name, LaborPower.Text("SIGN_ORDER"), LaborPower.WorkDetails(order) })
		else
			Add(order.X, order.Y, { color = "ORDER", build = order.Build, text = "..." }, { name, LaborPower.Text("SIGN_ORDER"), LaborPower.Text("SIGN_WAITING") })
		end
	end
	for _, order in ipairs(player:GetLaborPowerOrders()) do
		AddOrder(order)
	end
	for _, road in ipairs(player:GetLaborPowerRoads()) do
		-- Without an ID it is one tile outside of the player's land
		if road.ID == nil then
			AddOrder(road)
		end
		for _, tile in ipairs(road.ID and road.Stopped and road.Path or {}) do
			if tile.Open then
				AddStopped(tile.X, tile.Y, GameInfoTypes.BUILD_ROAD, LaborPower.GetRoadName(road), road.Stopped)
				break
			end
		end
	end
	for _, site in ipairs(player:GetLaborPowerSites()) do
		local city = site.City and player:GetCityByID(site.City)
		local name = LaborPower.GetWorkName(site.Build, Map.GetPlot(site.X, site.Y))
		name = city and LaborPower.Text("NAME_AT", name, city:GetName()) or name
		if site.Stopped then
			AddStopped(site.X, site.Y, site.Build, name, site.Stopped)
		else
			local lines = { name, LaborPower.Text(site.Ordered and "SIGN_ORDER" or "SIGN_LABOR_POWER") }
			lines[#lines + 1] = LaborPower.WorkDetails(site)
			Add(site.X, site.Y, { color = site.Ordered and "ORDER" or "LABOR_POWER", build = site.Build, text = site.TurnsLeft >= 0 and tostring(site.TurnsLeft) or "...",
				working = site.LaborPower, coming = site.Coming }, lines)
		end
	end
	return signs
end

local function GetSign(idx)
	local sign = table.remove(g_pool)
	if sign == nil then
		sign = {}
		ContextPtr:BuildInstanceForControl("SignInstance", sign, Controls.Signs)
	end
	-- Lower part of the tile, the yields are in the middle and the units above
	local plot = Map.GetPlotByIndex(idx)
	local x, y, z = GridToWorld(plot:GetX(), plot:GetY())
	local x2 = GridToWorld(plot:GetX() + 1, plot:GetY())
	sign.Anchor:SetWorldPositionVal(x, y - 0.2 * math.abs(x2 - x), z)
	sign.Anchor:SetHide(false)
	sign.key = nil
	return sign
end

local function DrawSign(sign, new, plot)
	local bLock = new.color == "LEFT_ALONE"
	sign.Lock:SetHide(not bLock)
	sign.Ring:SetHide(bLock)
	if bLock then
		sign.Lock:SetToolTipString(new.tip)
		return
	end
	sign.Ring:SetColor(LaborPower.COLORS[new.color])
	sign.Ring:SetToolTipString(new.tip)
	LaborPower.SetBuildIcon(sign, new.build, plot, true)
	sign.Alert:SetHide(new.text ~= nil)
	sign.Badge:SetHide(new.text == nil)
	sign.Badge:SetColor(LaborPower.COLORS[new.color])
	sign.Number:SetText(new.text or "")
	LaborPower.SetPips(sign, new.working or 0, new.coming or 0, new.color)
end

local function DrawSigns()
	local signs = LaborPower.IsOn() and CollectSigns() or {}
	g_signPlayer = Game.GetActivePlayer()
	for idx, sign in pairs(g_signs) do
		if signs[idx] == nil then
			sign.Anchor:SetHide(true)
			g_pool[#g_pool + 1] = sign
			g_signs[idx] = nil
		end
	end
	for idx, new in pairs(signs) do
		local sign = g_signs[idx] or GetSign(idx)
		local key = table.concat({ new.color, new.build or "", new.text or "", new.working or 0, new.coming or 0, new.tip }, "|")
		if sign.key ~= key then
			sign.key = key
			DrawSign(sign, new, Map.GetPlotByIndex(idx))
		end
		sign.tip, sign.build = new.tip, new.build
		g_signs[idx] = sign
	end
end

-------------------------------------------------
-- Messages: a road is finished, work has stopped, Labor Power is lost, a city is not connected. Never about idle Labor Power
-------------------------------------------------
local g_refresh

local function AddNews(iPlayer, news)
	local player = Players[iPlayer]
	-- In a network game the others have their own screens. In hot seat the news wait for the turn of their player
	if player and player:IsHuman() and (iPlayer == Game.GetActivePlayer() or not Game.IsNetworkMultiPlayer()) then
		g_news[iPlayer] = g_news[iPlayer] or {}
		table.insert(g_news[iPlayer], news)
		g_refresh(REFRESH_DELAY)
	end
end

-- Has this been told since a turn?
local function IsTold(iPlayer, key, iSince)
	g_told[iPlayer] = g_told[iPlayer] or {}
	local iTurn = g_told[iPlayer][key]
	return iTurn ~= nil and iTurn >= iSince
end

local function SetTold(iPlayer, key)
	g_told[iPlayer][key] = Game.GetGameTurn()
end

-- Once for each city, and only if a road can be built. What was there when the game was loaded is old news
local function CheckConnections(bSilent)
	local player = LaborPower.GetPlayer()
	local iPlayer, iTurn = player:GetID(), Game.GetGameTurn()
	g_noRoad[iPlayer] = g_noRoad[iPlayer] or {}
	for city in player:Cities() do
		local iCity = city:GetID()
		if not IsTold(iPlayer, iCity, 0) and iTurn >= (g_noRoad[iPlayer][iCity] or -SEARCH_AGAIN_TURNS) + SEARCH_AGAIN_TURNS
			and not city:IsCapital() and not player:IsCapitalConnectedToCity(city) and not city:IsRazing() and not city:IsResistance() then
			if player:GetLaborPowerRoadSuggestion(iCity) == nil then
				g_noRoad[iPlayer][iCity] = iTurn
			else
				SetTold(iPlayer, iCity)
				if not bSilent then
					AddNews(iPlayer, { kind = "NOT_CONNECTED", x = city:GetX(), y = city:GetY(), name = city:GetName() })
				end
			end
		end
	end
end

-- Names and reasons are read now, not when it happened: the player may already have changed the order
local function CompleteNews(news)
	local player = LaborPower.GetPlayer()
	local plot = Map.GetPlot(news.x, news.y)
	if news.kind == "STOPPED" then
		local found
		for _, list in ipairs({ player:GetLaborPowerRoads(), player:GetLaborPowerOrders() }) do
			for _, work in ipairs(list) do
				if news.road >= 0 and work.ID == news.road or news.road < 0 and work.ID == nil and work.X == news.x and work.Y == news.y then
					found = work
				end
			end
		end
		local key = "S" .. plot:GetPlotIndex() .. "," .. news.road
		if found == nil or not found.Stopped or IsTold(player:GetID(), key, Game.GetGameTurn() - STOPPED_AGAIN_TURNS + 1) then
			return false
		end
		SetTold(player:GetID(), key)
		news.name = news.road >= 0 and LaborPower.GetRoadName(found) or LaborPower.AddPlace(LaborPower.GetWorkName(found.Build, plot), plot, found.City or false)
		news.more = Locale.ConvertTextKey(found.Stopped)
	elseif news.kind == "ROAD_FINISHED" then
		local city = LaborPower.GetCityNear(news.x, news.y)
		news.name = city and city:GetName() or LaborPower.AddPlace(LaborPower.GetPlotName(plot), plot)
	elseif news.kind == "LABOR_POWER_LOST" then
		news.name = plot:IsCity() and plot:GetPlotCity():GetName() or LaborPower.AddPlace(LaborPower.GetPlotName(plot), plot)
		news.more = news.turns
	end
	return true
end

local function TellNews()
	local iPlayer = Game.GetActivePlayer()
	local list = g_news[iPlayer]
	if list == nil or not Players[iPlayer]:IsTurnActive() then
		return
	end
	g_news[iPlayer] = nil

	local kinds = {}
	for _, news in ipairs(list) do
		if CompleteNews(news) then
			kinds[news.kind] = kinds[news.kind] or {}
			table.insert(kinds[news.kind], news)
		end
	end
	for kind, same in pairs(kinds) do
		local heading = LaborPower.Text("NEWS_" .. kind)
		if #same <= MAX_SINGLE_NEWS then
			for _, news in ipairs(same) do
				Players[iPlayer]:AddNotification(NotificationTypes.NOTIFICATION_GENERIC, LaborPower.Text("NEWS_" .. kind .. "_TEXT", news.name, news.more or "", news.count or 0), heading, news.x, news.y)
			end
		else
			local names, more = {}, ""
			for i = 1, math.min(#same, MAX_NAMES) do
				names[i] = "[ICON_BULLET]" .. same[i].name
			end
			if #same > MAX_NAMES then
				names[#names + 1] = LaborPower.Text("NEWS_MORE", #same - MAX_NAMES)
			end
			Players[iPlayer]:AddNotification(NotificationTypes.NOTIFICATION_GENERIC, heading .. "[NEWLINE]" .. table.concat(names, "[NEWLINE]"), heading, same[1].x, same[1].y)
		end
	end
end

-------------------------------------------------
-- When something changes
-------------------------------------------------
local g_bTurnStart = false

local function Refresh()
	if g_bTurnStart and LaborPower.IsOn() then
		g_bTurnStart = false
		CheckConnections(false)
	end
	DrawSigns()
	TellNews()
end

local function OnChanged()
	g_refresh(REFRESH_DELAY)
end

local function OnActivePlayer()
	local iPlayer = Game.GetActivePlayer()
	if not g_seen[iPlayer] and LaborPower.IsOn() then
		g_seen[iPlayer] = true
		CheckConnections(true)
	end
	g_refresh(0)
end

if IsLaborPower() then
	-- Reuse the active player's site data for the ordinary plot tooltip.
	-- No extra path queries on mouse movement or data from another hot seat.
	LaborPower.Listen(LuaEvents.LaborPowerPlotTip, function(index, result)
		local sign = g_signPlayer == Game.GetActivePlayer() and g_signs[index]
		if sign and sign.build then
			result.build, result.tip = sign.build, sign.tip
		end
	end)
	-- For all our screens. Before the signs, so that they are drawn in the same frame
	local iChanges = 0
	local g_tell = LaborPower.NewTimer(function()
		local n = iChanges
		iChanges = 0
		LuaEvents.LaborPowerChanged(n)
	end)
	g_refresh = LaborPower.NewTimer(Refresh)
	if GameEvents.LaborPowerChanged then
		LaborPower.Listen(GameEvents.LaborPowerChanged, function(iPlayer)
			if iPlayer == Game.GetActivePlayer() then
				iChanges = iChanges + 1
				g_tell(0)
			end
		end)
	end

	LaborPower.ListenToChanges(function()
		g_refresh(0)
	end)
	LaborPower.Listen(LuaEvents.LaborPowerView, function(bOpen)
		g_bView = bOpen
		g_refresh(0)
	end)
	LaborPower.Listen(Events.ActivePlayerTurnStart, function()
		g_bTurnStart = true
		OnChanged()
	end)
	LaborPower.Listen(Events.GameplaySetActivePlayer, OnActivePlayer)
	for _, name in ipairs({ "SerialEventImprovementCreated", "SerialEventCityCreated", "SerialEventCityCaptured", "SerialEventCityDestroyed", "WarStateChanged" }) do
		LaborPower.Listen(Events[name], OnChanged)
	end

	LaborPower.Listen(GameEvents.LaborPowerRoadFinished, function(iPlayer, _, x, y)
		AddNews(iPlayer, { kind = "ROAD_FINISHED", x = x, y = y })
	end)
	LaborPower.Listen(GameEvents.LaborPowerOrderStopped, function(iPlayer, x, y, iRoad)
		AddNews(iPlayer, { kind = "STOPPED", x = x, y = y, road = iRoad })
	end)
	LaborPower.Listen(GameEvents.LaborPowerLost, function(iPlayer, iCount, x, y, iTurns)
		AddNews(iPlayer, { kind = "LABOR_POWER_LOST", x = x, y = y, count = iCount, turns = iTurns })
	end)

	ContextPtr:SetShutdown(function()
		ContextPtr:ClearUpdate()
		LaborPower.StopListening()
	end)
	OnActivePlayer()
end
