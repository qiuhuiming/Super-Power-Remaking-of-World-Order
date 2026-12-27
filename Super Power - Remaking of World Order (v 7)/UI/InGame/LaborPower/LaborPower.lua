-------------------------------------------------
-- Labor Power: the Build View. The left list shows all cities and roads, or one city with its orders and what it does on its own.
-- A click on a tile orders work. Two modes: Road plans a road through any number of tiles, Transfer opens the box that sends Labor Power from city to city.
-- Opened with the button at the minimap or the key J. The signs on the map are in LaborPowerSigns.lua.
-------------------------------------------------
include("InstanceManager")
include("SupportFunctions")
include("LaborPowerCommon")

local INTERFACEMODE_LABOR_POWER = GameInfoTypes.INTERFACEMODE_LABOR_POWER
if not IsLaborPower() or INTERFACEMODE_LABOR_POWER == nil then
	ContextPtr:SetHide(true)
	return
end

-- Highlight styles of the base game without a color of their own: one tile, and a border around many
local STYLE_SELECTED, STYLE_LAND = "EditorHexStyle1", "GroupBorder"

local REFRESH_DELAY = 0.3
local CONFIRM_SECONDS = 4
local ORDER_SECONDS = 3         -- an order that is not back by then is lost
-- Sizes from LaborPower.xml
local PANEL_TOP, PANEL_WIDTH, PANEL_HEAD, PANEL_FOOT, SCROLL_BAR_WIDTH = 38, 316, 40, 54, 20
local ROW_HEIGHT, LATER_HEIGHT = 50, 30
local ROW_WIDTH = 308
local MENU_WIDTH, MENU_HEAD, STRIP_WIDTH, STRIP_TOP = 292, 44, 560, 80
local BOX_WIDTH, BOX_EDGE, BOX_SIDE, LIST_TOP, LIST_WIDTH = 560, 12, 176, 60, 224
local GAP = 6
-- The core moves an order by these
local MOVE_TOP, MOVE_UP, MOVE_DOWN, MOVE_BOTTOM = -2, -1, 1, 2
local MODE_ROAD, MODE_TRANSFER = "ROAD", "TRANSFER"
local OTHER = { From = "To", To = "From" }      -- the sides of the transfer box

local g_choices = InstanceManager:new("ChoiceInstance", "ChoiceButton", Controls.ChoiceStack)
local g_actions = InstanceManager:new("ActionInstance", "ActionButton", Controls.ActionStack)
local g_cities = InstanceManager:new("CityInstance", "CityButton", Controls.CityStack)
local g_orders = InstanceManager:new("OrderInstance", "OrderRow", Controls.OrdersStack)
local g_autos = InstanceManager:new("AutoInstance", "AutoButton", Controls.AutoStack)
local g_roads = InstanceManager:new("OrderInstance", "OrderRow", Controls.RoadsStack)
local g_dots = InstanceManager:new("RoadDotInstance", "Anchor", Controls.RoadDots)
local g_transferSigns = InstanceManager:new("TransferSignInstance", "Anchor", Controls.TransferSigns)
local g_transferRows = InstanceManager:new("TransferRowInstance", "RowButton", Controls.TransferListStack)

local g_iScreenWidth, g_iScreenHeight = UIManager:GetScreenSizeVal()
local g_bOpen = false
local g_iCity = nil             -- the list shows only this city
local g_plot = nil              -- the tile of the menu
local g_mode = nil
local g_points, g_preview = {}, nil     -- the road that is planned: tiles that were clicked, and the road through them
local g_pair, g_side = {}, "From"       -- transfer: the cities From and To, and the side that the next click fills
local g_iCount = 1                      -- transfer: how many
local g_list = nil                      -- transfer: the side whose list of cities is open
local g_bConfirm = false        -- the next click on Cancel all cancels

-------------------------------------------------
-- Clicks. An order runs a moment after the click, in a network game later than alone. Until then the screen stays as it is,
-- and further clicks wait: they count with the new numbers, in the order of the player, and none is lost
-------------------------------------------------
local Refresh
local g_iOrders = 0             -- on their way
local g_clicks = {}             -- wait for them

local g_refresh = LaborPower.NewTimer(function()
	while g_iOrders == 0 and #g_clicks > 0 do
		table.remove(g_clicks, 1)()
	end
	if g_bOpen and g_iOrders == 0 then
		Refresh()
	end
end)

local g_giveUp = LaborPower.NewTimer(function()
	g_iOrders = 0
	g_refresh(0)
end)

local function Send(name, ...)
	g_iOrders = g_iOrders + 1
	g_giveUp(ORDER_SECONDS)
	LaborPower.Send(name, ...)
end

-- iChanges: how often the core has changed, once for each order. Without it something else has changed
local function OnChanges(iChanges)
	g_iOrders = math.max(0, g_iOrders - (iChanges or 0))
	if g_iOrders == 0 then
		g_giveUp(nil)
	end
	g_refresh(0)
end

local function Click(f)
	if g_iOrders == 0 and #g_clicks == 0 then
		f()
	else
		g_clicks[#g_clicks + 1] = f
	end
end

-- The same for what can only be clicked while the view is open
local function ClickInView(f)
	Click(function()
		if g_bOpen then
			f()
		end
	end)
end

local function OnClick(button, f)
	button:RegisterCallback(Mouse.eLClick, function() ClickInView(f) end)
end

-- Our panels are plain boxes with a thin line around them. Some have a title
local function SizePanel(name, iWidth, iHeight, bTitle)
	Controls[name]:SetSizeVal(iWidth, iHeight)
	Controls[name .. "Left"]:SetSizeY(iHeight)
	Controls[name .. "Right"]:SetSizeY(iHeight)
	Controls[name .. "Top"]:SetSizeX(iWidth)
	Controls[name .. "Bottom"]:SetSizeX(iWidth)
	if bTitle then
		Controls[name .. "Head"]:SetSizeX(iWidth)
		Controls[name .. "Line"]:SetSizeX(iWidth)
	end
	Controls[name .. "Right"]:ReprocessAnchoring()
	Controls[name .. "Bottom"]:ReprocessAnchoring()
	Controls[name]:ReprocessAnchoring()
end

local function Enable(button, bEnabled, fAlpha)
	button:SetDisabled(not bEnabled)
	button:SetAlpha(bEnabled and 1 or fAlpha or 0.45)
end

-------------------------------------------------
-- Map
-------------------------------------------------
local function Highlight(plot, color, style)
	Events.SerialEventHexHighlight(ToHexFromGrid(Vector2(plot:GetX(), plot:GetY())), true, color, style)
end

local function HasLightningWarfare()
	local iPolicy = GameInfoTypes.POLICY_LIGHTNING_WARFARE
	local player = LaborPower.GetPlayer()
	return player:HasPolicy(iPolicy) and not player:IsPolicyBlocked(iPolicy)
end

local function AddDot(x, y, z, color, bLarge, iNeed)
	local dot = g_dots:GetInstance()
	dot.Anchor:SetWorldPositionVal(x, y, z)
	dot.Dot:SetTextureOffsetVal(bLarge and 260 or 276, 200)
	dot.Dot:SetColor(LaborPower.COLORS[color])
	dot.Need:SetText(iNeed > 1 and tostring(iNeed) or "")
end

-- A dot on every tile that is still to do, and a small one on the way to the next
local function DrawPath(path, GetColor)
	local last = nil
	for _, tile in ipairs(path) do
		local x, y, z = GridToWorld(tile.X, tile.Y)
		local color = GetColor(tile)
		if tile.Open then
			AddDot(x, y, z, color, true, tile.LaborPowerNeeded)
		end
		-- Not across the edge where the map begins again
		if last and (tile.Open or last.tile.Open) and math.abs(last.tile.X - tile.X) <= 1 then
			AddDot((x + last.x) / 2, (y + last.y) / 2, (z + last.z) / 2, color, false, 1)
		end
		last = { tile = tile, x = x, y = y, z = z }
	end
end

-- What goes from one city to another and arrives together
local function GetTransfers()
	local groups, list = {}, {}
	local player = LaborPower.GetPlayer()
	for _, t in ipairs(player:GetLaborPowerTransfers()) do
		-- Without From its old city is lost, and what comes back has no way to show
		if t.From and t.From ~= t.To then
			local key = table.concat({ t.From, t.To, t.Turns }, ",")
			if groups[key] == nil then
				groups[key] = { From = player:GetCityByID(t.From), To = player:GetCityByID(t.To), Turns = t.Turns, Count = 0 }
				list[#list + 1] = groups[key]
			end
			groups[key].Count = groups[key].Count + t.Count
		end
	end
	return list
end

-- Labor Power on the way from city to city: a line of dots, how much and how long
local function DrawTransfers()
	g_transferSigns:ResetInstances()
	if not g_bOpen or g_mode == MODE_ROAD then
		return
	end
	for _, t in ipairs(GetTransfers()) do
		local x1, y1, z1 = GridToWorld(t.From:GetX(), t.From:GetY())
		local x2, y2, z2 = GridToWorld(t.To:GetX(), t.To:GetY())
		local iDots = 2 * Map.PlotDistance(t.From:GetX(), t.From:GetY(), t.To:GetX(), t.To:GetY())
		-- Not the long way across a map that begins again
		if math.abs(t.From:GetX() - t.To:GetX()) * 2 < Map.GetGridSize() then
			for i = 1, iDots - 1 do
				local f = i / iDots
				AddDot(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, z1 + (z2 - z1) * f, "IDLE", false, 1)
			end
		end
		local sign = g_transferSigns:GetInstance()
		-- Nearer to the city that gets it: the middle belongs to both directions
		sign.Anchor:SetWorldPositionVal(x1 + (x2 - x1) * 0.6, y1 + (y2 - y1) * 0.6, z1 + (z2 - z1) * 0.6)
		sign.SignText:SetText(LaborPower.Text("TRANSFER_SIGN", t.Count, t.Turns))
		local iWidth = sign.SignText:GetSizeX() + 16
		sign.SignBox:SetSizeX(iWidth)
		sign.SignLine:SetSizeX(iWidth)
		sign.SignBox:ReprocessAnchoring()
	end
end

-- While a road is planned the map shows only this road
local function DrawRoads()
	g_dots:ResetInstances()
	if not g_bOpen then
		return
	end
	if g_mode == MODE_ROAD then
		local p = g_preview
		local bUsable = HasLightningWarfare()
		DrawPath(p and p.Path or {}, function(tile)
			local bEnemy = p.EnemyPlayer ~= nil and Map.GetPlot(tile.X, tile.Y):GetOwner() == p.EnemyPlayer
			return bEnemy and not bUsable and "STOPPED" or "ORDER"
		end)
		return
	end
	for _, road in ipairs(LaborPower.GetPlayer():GetLaborPowerRoads()) do
		DrawPath(road.Path, function() return road.Stopped and "STOPPED" or road.Urgent and "ORDER" or "LABOR_POWER" end)
	end
end

-------------------------------------------------
-- Header
-------------------------------------------------
local function GetPanelRight()
	return Controls.SidePanel:IsHidden() and 0 or GAP + Controls.SidePanel:GetSizeX()
end

-- In the middle of what the list leaves free
local function Center(control, iWidth, iTop)
	local iLeft = GetPanelRight() + GAP
	control:SetOffsetVal(math.max(iLeft, math.floor((iLeft + g_iScreenWidth - iWidth) / 2)), iTop)
	control:ReprocessAnchoring()
end

-- The first text that fits between the list and the edge of the screen, the last one always
local function SetHeader(...)
	for _, text in ipairs({ ... }) do
		Controls.HeaderText:SetText(text)
		SizePanel("Header", Controls.HeaderText:GetSizeX() + 78, 36)
		Controls.TopBar:CalculateSize()
		if GetPanelRight() + 2 * GAP + Controls.TopBar:GetSizeX() <= g_iScreenWidth then
			break
		end
	end
	Center(Controls.TopBar, Controls.TopBar:GetSizeX(), PANEL_TOP)
end

local function UpdateHeader()
	Controls.RoadButtonOn:SetHide(g_mode ~= MODE_ROAD)
	Controls.TransferButtonOn:SetHide(g_mode ~= MODE_TRANSFER)
	Controls.AutomationButton:SetHide(g_mode ~= nil or not Teams[Game.GetActiveTeam()]:IsHasTech(GameInfoTypes.TECH_AUTOMATION_T))
	local n = LaborPower.GetPlayer():GetLaborPowerTotals()
	local iComing = n.Travelling + n.OnTheWay
	local idle = LaborPower.Text("CITY_IDLE", n.Idle)
	idle = n.Idle > 0 and LaborPower.Idle(idle) or idle
	local parts = { LaborPower.Text("CITY_WORKING", n.Working), idle }
	if iComing > 0 then
		table.insert(parts, 2, LaborPower.Text("CITY_TRAVELLING", iComing))
	end
	if n.Missing > 0 then
		parts[#parts + 1] = LaborPower.Red(LaborPower.Text("CITY_LOST", n.Missing))
	end
	local total = LaborPower.Text("CITY_HEADER", n.LaborPower + n.OnTheWay)
	local full = total .. "   " .. table.concat(parts, "   ")
	SetHeader(full, total .. "   " .. idle, total)
	Controls.Header:SetToolTipString(full .. "[NEWLINE]" .. LaborPower.Text("HEADER_TT"))
end

local function LookAt(x, y)
	UI.LookAt(Map.GetPlot(x, y), 0)
end

-------------------------------------------------
-- The left list: orders and roads
-------------------------------------------------
local function MoveInQueue(item, iStep, iEnd)
	local iMove = UI.ShiftKeyDown() and iEnd or iStep
	if item.id >= 0 then
		Send("LaborPowerMove", 0, 0, item.id, iMove)
	else
		Send("LaborPowerMove", item.x, item.y, -1, iMove)
	end
end

local function NewTileItem(order)
	local plot = Map.GetPlot(order.X, order.Y)
	return {
		x = order.X, y = order.Y, id = -1, details = LaborPower.WorkDetails(order), stopped = order.Stopped, working = order.LaborPower, coming = order.Coming,
		name = LaborPower.GetWorkName(order.Build, plot), turns = LaborPower.GetTurnsText(order.TurnsLeft),
		SetIcon = function(row) LaborPower.SetBuildIcon(row, order.Build, plot, false) end,
		Cancel = function() Send("LaborPowerCancel", order.X, order.Y) end,
	}
end

-- "Built by: Rome 5 tiles, Antioch 3 tiles". path: tiles that need the road have a City. Nil if there are none
local function GetBuilders(path)
	local counts, order, text = {}, {}, nil
	for _, tile in ipairs(path) do
		if tile.City then
			if counts[tile.City] == nil then
				counts[tile.City] = 0
				order[#order + 1] = tile.City
			end
			counts[tile.City] = counts[tile.City] + 1
		end
	end
	for _, iCity in ipairs(order) do
		local part = LaborPower.Text("ROAD_CITY", LaborPower.CityName(iCity), counts[iCity])
		text = text and LaborPower.Text("NEXT_JOIN", text, part) or part
	end
	return text and LaborPower.Text("ROAD_CITIES", text)
end

local function NewRoadItem(road)
	local last = road.Path[#road.Path]
	return {
		x = last.X, y = last.Y, id = road.ID, later = not road.Urgent, stopped = road.Stopped, working = road.LaborPower, coming = road.Coming,
		name = LaborPower.GetRoadName(road), turns = LaborPower.Text("TILES", road.TilesLeft),
		SetIcon = function(row) LaborPower.SetIcon(row.Icon, GameInfo.Routes[road.Route].Type) row.Hammer:SetHide(true) end,
		Cancel = function() Send("LaborPowerCancelRoad", road.ID) end,
	}
end

local function GetOrders(iCity)
	local queue = {}
	for i, order in ipairs(LaborPower.GetPlayer():GetLaborPowerOrders(iCity)) do
		queue[i] = NewTileItem(order)
	end
	return queue
end

-- With the orders for single tiles outside of the player's land
local function GetRoads()
	local queue = {}
	for i, road in ipairs(LaborPower.GetPlayer():GetLaborPowerRoads()) do
		queue[i] = road.ID and NewRoadItem(road) or NewTileItem(road)
		queue[i].builders = GetBuilders(road.ID and road.Path or { road })
	end
	return queue
end

local function AddOrder(manager, queue, i)
	local item, nextItem = queue[i], queue[i + 1]
	local row = manager:GetInstance()
	local bFirstLater = item.later and (i == 1 or not queue[i - 1].later)
	row.Later:SetHide(not bFirstLater)
	row.OrderRow:SetSizeY(bFirstLater and ROW_HEIGHT + LATER_HEIGHT or ROW_HEIGHT)
	row.OrderButton:ReprocessAnchoring()

	local color = item.stopped and "STOPPED" or item.later and "LABOR_POWER" or "ORDER"
	local why = item.stopped and LaborPower.Red(Locale.ConvertTextKey(item.stopped))
	local bPips = not item.stopped and item.working + item.coming > 0
	row.OrderPlace:SetText(tostring(i))
	row.Ring:SetColor(LaborPower.COLORS[color])
	item.SetIcon(row)
	row.OrderName:SetText(item.name)
	row.OrderName:SetOffsetVal(66, why and -9 or 0)
	row.OrderSub:SetText(why or "")
	row.OrderTurns:SetText(item.stopped and LaborPower.Red(LaborPower.Text("STOPPED")) or item.turns)
	row.OrderTurns:SetOffsetVal(52, (bPips or item.stopped) and -9 or 0)
	LaborPower.SetPips(row, bPips and item.working or 0, bPips and item.coming or 0, color)

	local lines = { item.name, why or item.details or item.turns }
	if not item.details and bPips and item.working > 0 then
		lines[#lines + 1] = LaborPower.Text("SIGN_WORKING", item.working)
	end
	lines[#lines + 1] = item.builders
	row.OrderButton:SetToolTipString(table.concat(lines, "[NEWLINE]"))
	row.OrderButton:RegisterCallback(Mouse.eLClick, function() LookAt(item.x, item.y) end)
	OnClick(row.OrderUp, function() MoveInQueue(item, MOVE_UP, MOVE_TOP) end)
	OnClick(row.OrderDown, function() MoveInQueue(item, MOVE_DOWN, MOVE_BOTTOM) end)
	OnClick(row.OrderCancel, item.Cancel)
	-- A road can cross the line to those that are built later
	Enable(row.OrderUp, i > 1 or item.later == true, 0.2)
	Enable(row.OrderDown, nextItem ~= nil or item.id >= 0 and not item.later, 0.2)
end

-- Fills a part of the list, or hides it. Returns the number of rows
local function ShowPart(bShow, name, manager, queue, none)
	manager:ResetInstances()
	for i = 1, bShow and #queue or 0 do
		AddOrder(manager, queue, i)
	end
	Controls[name .. "Stack"]:CalculateSize()
	Controls[name .. "Title"]:SetHide(not bShow)
	Controls[name .. "Stack"]:SetHide(not bShow)
	Controls[none]:SetHide(not bShow or #queue > 0)
	return bShow and #queue or 0
end

-------------------------------------------------
-- The left list: all cities
-------------------------------------------------
local ShowMenu, SetMode, ChooseCity

local function SelectCity(iCity)
	g_iCity = iCity
	g_bConfirm = false
	Controls.SideScroll:SetScrollValue(0)
end

local function AddCity(c)
	local city = LaborPower.GetPlayer():GetCityByID(c.City)
	local row = g_cities:GetInstance()
	row.CityFrame:SetHide(g_mode ~= MODE_TRANSFER or c.City ~= g_pair.From and c.City ~= g_pair.To)
	row.CityPower:SetText(LaborPower.Text("CITY_OF", c.LaborPower, c.Cap))
	-- As much of the name as the numbers leave room for
	TruncateString(row.CityName, ROW_WIDTH - row.CityPower:GetSizeX() - 30, city:GetName())
	local sub = LaborPower.GetSizeName(city)
	if c.Orders > 0 then
		sub = LaborPower.Text("NEXT_JOIN", sub, LaborPower.Text("CITY_ORDERS", c.Orders))
	end
	if c.Incoming > 0 then
		sub = LaborPower.Text("NEXT_JOIN", sub, LaborPower.Text("CITY_PLUS", c.Incoming))
	end
	row.CitySub:SetText(sub)
	local state = LaborPower.Text("CITY_WORKING", c.Working)
	if c.Idle > 0 then
		state = LaborPower.Idle(LaborPower.Text("CITY_IDLE", c.Idle))
	elseif c.Working == 0 and c.Travelling > 0 then
		state = LaborPower.Text("CITY_TRAVELLING", c.Travelling)
	elseif c.Working == 0 and c.Missing > 0 then
		state = LaborPower.Text("CITY_LOST", c.Missing)
	end
	row.CityState:SetText(state)
	row.CityButton:SetToolTipString(city:GetName() .. "[NEWLINE]" .. LaborPower.GetCityTooltip(c))
	OnClick(row.CityButton, function()
		if g_mode == MODE_TRANSFER then
			ChooseCity(c.City)
		else
			ShowMenu(nil)
			SelectCity(c.City)
			LookAt(city:GetX(), city:GetY())
			Refresh()
		end
	end)
end

-------------------------------------------------
-- The left list: one city
-------------------------------------------------
-- "3 worked tiles, 1 luxury or strategic resource, 9 other tiles", in the order of the work
local function GetNextText(waiting)
	local text = nil
	for _, key in ipairs({ "Repair", "NewLand", "Locked", "Worked", "Resource", "Rest" }) do
		if waiting[key] > 0 then
			local part = LaborPower.Text("NEXT_" .. key:upper(), waiting[key])
			text = text and LaborPower.Text("NEXT_JOIN", text, part) or part
		end
	end
	return text and LaborPower.Text("NEXT", text) or LaborPower.Text("NEXT_NOTHING")
end

local function UpdateCity(city, c)
	Controls.CityHeadPower:SetText(LaborPower.Text("CITY_POWER", c.LaborPower, c.Cap))
	Controls.CityHeadSize:SetText(LaborPower.GetSizeName(city))
	Controls.CityHeadState:SetText(LaborPower.GetStateText(c))
	Controls.SuggestButton:SetHide(c.Connected or LaborPower.GetPlayer():GetLaborPowerRoadSuggestion(c.City) == nil)
	Controls.CityBox:CalculateSize()

	-- What it does on its own
	for _, site in ipairs(LaborPower.GetPlayer():GetLaborPowerSites()) do
		if site.City == c.City and not site.Ordered then
			local plot = Map.GetPlot(site.X, site.Y)
			local row = g_autos:GetInstance()
			local name = LaborPower.GetWorkName(site.Build, plot)
			local why = site.Stopped and LaborPower.Red(Locale.ConvertTextKey(site.Stopped))
			local color = why and "STOPPED" or "LABOR_POWER"
			local bPips = not why and site.LaborPower + site.Coming > 0
			LaborPower.SetBuildIcon(row, site.Build, plot, false)
			row.Ring:SetColor(LaborPower.COLORS[color])
			row.AutoName:SetText(name)
			row.AutoTurns:SetText(why and LaborPower.Red(LaborPower.Text("STOPPED")) or LaborPower.GetTurnsText(site.TurnsLeft))
			row.AutoTurns:SetOffsetVal(10, bPips and -8 or 0)
			LaborPower.SetPips(row, bPips and site.LaborPower or 0, bPips and site.Coming or 0, color)
			row.AutoButton:SetToolTipString(name .. "[NEWLINE]" .. (why or LaborPower.WorkDetails(site)))
			row.AutoButton:RegisterCallback(Mouse.eLClick, function() LookAt(site.X, site.Y) end)
		end
	end
	Controls.AutoStack:CalculateSize()
	Controls.NextText:SetText(GetNextText(c.Waiting))
end

local function DrawLand(city)
	Events.ClearHexHighlightStyle(STYLE_LAND)
	if city == nil or not g_bOpen then
		return
	end
	for i = 0, city:GetNumCityPlots() - 1 do
		local plot = city:GetCityIndexPlot(i)
		if plot and plot:GetOwner() == city:GetOwner() and (plot:GetWorkingCity() == nil or plot:GetWorkingCity():GetID() == city:GetID()) then
			Highlight(plot, LaborPower.COLORS.LABOR_POWER, STYLE_LAND)
		end
	end
end

-- A list with a scroll bar if it is higher than its room. Returns the width of the bar
local function SizeScroll(name, iHeight, iRoom)
	local bScroll = iHeight > iRoom
	Controls[name]:SetSizeY(math.min(iHeight, iRoom))
	for _, part in ipairs({ "Bar", "Up", "Down" }) do
		Controls[name .. part]:SetHide(not bScroll)
	end
	Controls[name .. "Bar"]:SetSizeY(iRoom - 36)
	Controls[name]:CalculateInternalSize()
	return bScroll and SCROLL_BAR_WIDTH or 0
end

local function UpdateSide()
	Controls.SidePanel:SetHide(g_mode == MODE_ROAD)
	local player = LaborPower.GetPlayer()
	-- The modes are about all cities
	local city = g_mode == nil and g_iCity and player:GetCityByID(g_iCity) or nil
	local bList = city == nil
	g_cities:ResetInstances()
	g_autos:ResetInstances()
	if bList then
		local list = player:GetLaborPowerCities()
		for _, c in ipairs(list) do
			AddCity(c)
		end
		Controls.SideCount:SetText(tostring(#list))
	else
		UpdateCity(city, player:GetLaborPowerCity(g_iCity))
	end
	DrawLand(city)
	Controls.CityStack:CalculateSize()
	Controls.SideTitle:SetText(bList and LaborPower.Text("CITIES") or city:GetName())
	for _, name in ipairs({ "CityBox", "AutoTitle", "AutoStack", "NextText", "BackButton" }) do
		Controls[name]:SetHide(bList)
	end
	Controls.CityStack:SetHide(not bList)
	Controls.SideCount:SetHide(not bList)
	local iItems = ShowPart(not bList, "Orders", g_orders, bList and {} or GetOrders(g_iCity), "NoOrders")
	-- Roads belong to no city
	iItems = iItems + ShowPart(bList and g_mode == nil, "Roads", g_roads, bList and GetRoads() or {}, "NoRoads")
	Controls.SideStack:CalculateSize()

	local bCancel = iItems > 0
	g_bConfirm = g_bConfirm and bCancel
	Controls.CancelAllButton:SetHide(not bCancel)
	Controls.CancelAllButtonText:SetText(LaborPower.Text(g_bConfirm and "CANCEL_ALL_SURE" or bList and "CANCEL_ROADS" or "CANCEL_ALL"))
	Controls.CancelAllButton:SetToolTipString(LaborPower.Text(bList and "CANCEL_ROADS_TT" or "CANCEL_ALL_TT"))

	-- As high as the screen
	local iHeight = g_iScreenHeight - PANEL_TOP - GAP
	local iRoom = iHeight - PANEL_HEAD - (bCancel and PANEL_FOOT or GAP)
	SizePanel("SidePanel", PANEL_WIDTH + SizeScroll("SideScroll", Controls.SideStack:GetSizeY(), iRoom), iHeight, true)
	Controls.SideCount:ReprocessAnchoring()
	Controls.BackButton:ReprocessAnchoring()
	Controls.CancelAllButton:ReprocessAnchoring()
end

-- In the city: its orders. In the list of cities: the roads, that is what stands above the button
local function CancelAll()
	local queue = g_iCity and GetOrders(g_iCity) or GetRoads()
	for _, item in ipairs(queue) do
		item.Cancel()
	end
end

-------------------------------------------------
-- Menu of a tile
-------------------------------------------------
local StartRoad

local function SetClick(button, tip, f, fAlpha)
	button:SetToolTipString(tip or "")
	Enable(button, f ~= nil, fAlpha)
	if f then
		local plot = g_plot
		OnClick(button, function()
			-- Not a second time, and not for another tile
			if g_plot == plot then
				f()
			end
		end)
	else
		button:ClearCallback(Mouse.eLClick)
	end
end

local function AddAction(name, tip, icon, f)
	local row = g_actions:GetInstance()
	row.ActionName:SetText(name)
	LaborPower.SetIcon(row.Icon, icon)
	SetClick(row.ActionButton, tip, f)
end

-- A build and its turns
local function AddChoice(plot, iBuild, tip, turns, f)
	local row = g_choices:GetInstance()
	row.ChoiceName:SetText(LaborPower.GetWorkName(iBuild, plot))
	LaborPower.SetBuildIcon(row, iBuild, plot, false)
	row.ChoiceTurns:SetText(turns)
	SetClick(row.ChoiceButton, tip, f, 0.5)
	return row
end

local function Order(name, ...)
	local x, y = g_plot:GetX(), g_plot:GetY()
	ShowMenu(nil)
	Send(name, x, y, ...)
end

-- What can be built, what the city would choose first and in a frame. What cannot be built now is gray and says why.
-- Returns what holds for all of it: why nothing can be built, or that an order has to wait
local function AddBuilds(plot, tile)
	local possible, blocked, why = {}, {}, nil
	for _, b in ipairs(tile.Builds) do
		if b.Why == nil then
			table.insert(possible, b)
		else
			why = why or b.Why
			if b.Why ~= "TXT_KEY_LABOR_POWER_WHY_NO_TECH" and b.Why ~= "TXT_KEY_LABOR_POWER_WHY_CANNOT_BUILD" then
				table.insert(blocked, b)
			end
		end
	end
	local iRepair = GameInfoTypes.BUILD_REPAIR
	local function Rank(b)
		return b.Build == tile.Ordered and 0 or b.Build == iRepair and 1 or b.Build == tile.Wanted and 2 or 3
	end
	table.sort(possible, function(a, b)
		if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
		return a.Build < b.Build
	end)
	if #possible == 0 then
		-- One reason in place of a list of gray buttons
		return Locale.ConvertTextKey(blocked[1] and blocked[1].Why or why or "TXT_KEY_LABOR_POWER_UI_NOTHING")
	end

	local iNow = plot:GetImprovementType()
	local bOutside = plot:GetOwner() ~= Game.GetActivePlayer()
	local waits = LaborPower.Text("ORDER_WAITS", LaborPower.CityName(possible[1].City))
	for _, b in ipairs(possible) do
		local last = b.Available[#b.Available]
		local lines = {}
		if b.Build == tile.Ordered then
			lines[#lines + 1] = LaborPower.Text("SIGN_ORDER")
		elseif b.Build == tile.Wanted then
			lines[#lines + 1] = LaborPower.Text("WANTED")
		end
		if b.LaborPowerNeeded > 1 then
			lines[#lines + 1] = LaborPower.Text("LABOR_POWER_NEEDED", b.LaborPowerNeeded)
		end
		if iNow ~= -1 and GameInfo.Builds[b.Build].ImprovementType then
			lines[#lines + 1] = LaborPower.Text("REPLACES", Locale.ConvertTextKey(GameInfo.Improvements[iNow].Description))
		end
		if b.Finish ~= nil then
			lines[#lines + 1] = LaborPower.FinishText(b)
			if b.Rate and b.Rate > 0 then lines[#lines + 1] = LaborPower.Text("RATE", b.Rate) end
		end
		if last == nil then
			lines[#lines + 1] = LaborPower.Text("ORDER_WAITS", LaborPower.CityName(b.City))
		else
			waits = nil
			if bOutside then
				lines[#lines + 1] = LaborPower.Text("SUPPLIED_BY", LaborPower.CityName(b.City), last.Arrival)
			end
		end
		local row = AddChoice(plot, b.Build, table.concat(lines, "[NEWLINE]"), LaborPower.GetTurnsText(b.Turns), function() Order("LaborPowerBuild", b.Build) end)
		row.WantedFrame:SetHide(b.Build ~= (tile.Ordered or tile.Wanted))
	end
	for _, b in ipairs(blocked) do
		AddChoice(plot, b.Build, LaborPower.Red(Locale.ConvertTextKey(b.Why)), "", nil).WantedFrame:SetHide(true)
	end
	return waits
end

-- The road plan of the player that still has work on a tile
local function GetRoadAt(plot)
	for _, road in ipairs(LaborPower.GetPlayer():GetLaborPowerRoads()) do
		for _, tile in ipairs(road.Path) do
			if tile.Open and tile.X == plot:GetX() and tile.Y == plot:GetY() then
				return road
			end
		end
	end
end

-- The Inca can clear sheep from hills, workers did it before
local function CanRemoveSheep(plot, player)
	return plot:GetOwner() == player:GetID() and plot:IsHills() and not plot:IsCity() and plot:GetResourceType(-1) == GameInfoTypes.RESOURCE_SHEEP
		and player:HasTrait(GameInfoTypes.TRAIT_GREAT_ANDEAN_ROAD)
end

local function AddActions(plot, tile)
	local player = LaborPower.GetPlayer()
	if tile.Ordered then
		AddAction(LaborPower.Text("CANCEL_ORDER"), LaborPower.Text("CANCEL_ORDER_TT"), "CANCEL", function() Order("LaborPowerCancel") end)
	end
	local road = GetRoadAt(plot)
	if road then
		AddAction(LaborPower.Text("ROAD_CANCEL"), LaborPower.Text("ROAD_CANCEL_TT"), "BUILD_REMOVE_ROUTE", function()
			ShowMenu(nil)
			Send("LaborPowerCancelRoad", road.ID)
		end)
	end
	if not plot:IsWater() then
		AddAction(LaborPower.Text("ROAD_FROM"), LaborPower.Text("ROAD_FROM_TT"), "ROUTE_ROAD", function() StartRoad(plot) end)
	end
	if CanRemoveSheep(plot, player) then
		AddAction(LaborPower.Text("REMOVE_SHEEP"), Locale.ConvertTextKey("TXT_KEY_SP_BTNNOTE_REMOVE_SHEEP_ON_THE_HILLS"), "SHEEP", function()
			ShowMenu(nil)
			plot:SendAndExecuteLuaFunctionPostpone("CvLuaPlot::lSetResourceType", -1)
			-- No order of Labor Power. This runs after it on all machines and assigns everyone anew
			Send("LaborPowerRefresh")
		end)
	end
	if plot:GetOwner() == player:GetID() and not plot:IsCity() then
		if tile.LeftAlone then
			AddAction(LaborPower.Text("RELEASE"), LaborPower.Text("RELEASE_TT"), "GEAR", function() Order("LaborPowerLeaveAlone", false) end)
		else
			AddAction(LaborPower.Text("LEAVE_ALONE"), LaborPower.Text("LEAVE_ALONE_TT"), "NO_GEAR", function() Order("LaborPowerLeaveAlone", true) end)
		end
	end
end

-- Next to the mouse, all of it on the screen and not over the orders
local function PlaceMenu(iHeight)
	local x, y = UIManager:GetMousePos()
	x = x + 50 + MENU_WIDTH <= g_iScreenWidth and x + 50 or x - 50 - MENU_WIDTH
	x = math.max(GetPanelRight() + GAP, x)
	y = math.max(80, math.min(y - 80, g_iScreenHeight - GAP - iHeight))
	Controls.TileMenu:SetOffsetVal(x, y)
end

-- tile: what the core says of the plot, if it was just asked
function ShowMenu(plot, bStay, tile)
	tile = tile or plot and LaborPower.GetPlayer():GetLaborPowerTile(plot:GetX(), plot:GetY())
	g_plot = plot
	Controls.TileMenu:SetHide(plot == nil)
	Events.ClearHexHighlightStyle(STYLE_SELECTED)
	if plot == nil then
		return
	end
	Highlight(plot, LaborPower.COLORS.LABOR_POWER, STYLE_SELECTED)

	g_choices:ResetInstances()
	g_actions:ResetInstances()
	Controls.TileTitle:SetText(LaborPower.GetPlotName(plot))
	Controls.TileCity:SetText(not plot:IsCity() and LaborPower.GetPlace(plot, tile.City or false) or "")
	local info = not plot:IsCity() and AddBuilds(plot, tile) or nil
	if tile.LeftAlone then
		info = LaborPower.Text("LEFT_ALONE") .. (info and "[NEWLINE]" .. info or "")
	end
	Controls.TileInfo:SetHide(info == nil)
	Controls.TileInfo:SetText(info or "")
	AddActions(plot, tile)
	Controls.TileLine:SetHide(plot:IsCity())

	for _, stack in ipairs({ Controls.ChoiceStack, Controls.ActionStack, Controls.TileStack }) do
		stack:CalculateSize()
		stack:ReprocessAnchoring()
	end
	local iHeight = Controls.TileStack:GetSizeY() + MENU_HEAD + 8
	SizePanel("TileMenu", MENU_WIDTH, iHeight, true)
	Controls.TileCity:ReprocessAnchoring()
	if not bStay then
		PlaceMenu(iHeight)
	end
	Controls.TileMenu:ReprocessAnchoring()
end

-------------------------------------------------
-- Roads: click the start and any number of tiles, the route follows the mouse. The strip says what the next click does
-------------------------------------------------
local function ShowStrip(text, info, warning)
	Controls.Strip:SetHide(false)
	Controls.StripText:SetText(text)
	Controls.StripInfo:SetText(info)
	Controls.StripInfo:SetHide(info == "")
	Controls.StripWarning:SetText(warning)
	Controls.StripWarning:SetHide(warning == "")
	Controls.StripTexts:CalculateSize()
	SizePanel("Strip", STRIP_WIDTH, Controls.StripTexts:GetSizeY() + 68)
	Controls.StripTexts:ReprocessAnchoring()
	Controls.RoadButtons:ReprocessAnchoring()
	Center(Controls.Strip, STRIP_WIDTH, STRIP_TOP)
end

local function GetRoadTexts(p)
	if p == nil then
		return LaborPower.Text(#g_points == 0 and "ROAD_START" or "ROAD_END"), "", ""
	elseif p.Why then
		return LaborPower.Text("ROAD_END"), "", LaborPower.Red(Locale.ConvertTextKey(p.Why))
	end
	-- No turns when too little Labor Power can reach the road
	-- The turns do not take into account how much Labor Power your units allow in enemy land
	local bEnough = p.Turns >= 0 and (p.EnemyPlayer == nil or p.EnemyLandCap >= p.EnemyNeed)
	local text = bEnough and LaborPower.Text("ROAD_COST", p.Tiles, p.Turns, p.Upkeep) or LaborPower.Text("ROAD_COST_NO_LABOR_POWER", p.Tiles, p.Upkeep)
	local info, warning = {}, ""
	if bEnough and p.Finish and p.Finish >= 0 then
		info[#info + 1] = LaborPower.Text("ROAD_FINISH", p.Finish)
	end
	info[#info + 1] = GetBuilders(p.Path)
	local iNobody = 0
	for _, tile in ipairs(p.Path) do
		iNobody = iNobody + (tile.Open and not tile.City and 1 or 0)
	end
	if iNobody > 0 then
		info[#info + 1] = LaborPower.Red(LaborPower.Text("ROAD_NO_CITY", iNobody))
	end
	if p.Neutral > 0 then
		info[#info + 1] = LaborPower.Text("ROAD_NEUTRAL", p.Neutral, p.NeutralNeed)
	end
	if p.EnemyPlayer then
		local iUnits = p.EnemyLandPerUnit > 0 and math.floor(p.EnemyLandCap / p.EnemyLandPerUnit) or 0
		info[#info + 1] = LaborPower.Text("ROAD_ENEMY", p.EnemyNeed, p.EnemyLandCap, iUnits, p.EnemyLandPerUnit)
		if not HasLightningWarfare() then
			warning = LaborPower.Red(LaborPower.Text("ROAD_NO_LIGHTNING"))
		end
	end
	info[#info + 1] = LaborPower.Text(#g_points > 1 and "ROAD_MORE" or "ROAD_END")
	return text, table.concat(info, "[NEWLINE]"), warning
end

-- x1, y1, x2, y2 ...
local function GetCoordinates(points)
	local t = {}
	for _, plot in ipairs(points) do
		t[#t + 1] = plot:GetX()
		t[#t + 1] = plot:GetY()
	end
	return unpack(t)
end

local function PreviewRoad(plotMouse)
	local points = {}
	for i, plot in ipairs(g_points) do
		points[i] = plot
	end
	if plotMouse and plotMouse ~= points[#points] then
		points[#points + 1] = plotMouse
	end
	g_preview = #points > 1 and LaborPower.GetPlayer():GetLaborPowerRoadPreview(LaborPower.BEST_ROUTE, GetCoordinates(points)) or nil
end

local function UpdateRoad()
	Events.ClearHexHighlightStyle(STYLE_SELECTED)
	for _, plot in ipairs(g_points) do
		Highlight(plot, LaborPower.COLORS.ORDER, STYLE_SELECTED)
	end
	DrawRoads()
	ShowStrip(GetRoadTexts(g_preview))
	-- Every tile that was clicked can be reached, only the one under the mouse may not
	local bReady = #g_points > 1
	Enable(Controls.RoadBuild, bReady)
	Enable(Controls.RoadLater, bReady)
	Enable(Controls.RoadUndo, #g_points > 0)
end

local function ClickRoad(plot)
	if plot == g_points[#g_points] or plot:IsWater() then
		return
	end
	g_points[#g_points + 1] = plot
	PreviewRoad()
	-- A tile that no road can reach is not kept
	if g_preview and g_preview.Why then
		local why = g_preview.Why
		g_points[#g_points] = nil
		PreviewRoad()
		UpdateRoad()
		Controls.StripWarning:SetText(LaborPower.Red(Locale.ConvertTextKey(why)))
		return
	end
	UpdateRoad()
end

local function UndoPoint()
	g_points[#g_points] = nil
	PreviewRoad()
	UpdateRoad()
end

local function BuildRoad(bUrgent)
	if #g_points < 2 then
		return
	end
	Send("LaborPowerPlanRoad", LaborPower.BEST_ROUTE, bUrgent, GetCoordinates(g_points))
	-- The plan stays on the map until the road is there. Then the road is in the list
	table.insert(g_clicks, 1, function()
		if g_bOpen then
			SelectCity(nil)
			SetMode(nil)
		end
	end)
end

-------------------------------------------------
-- Transfer: a box with the city that gives and the one that gets. A click on a city or on its land fills the highlighted side
-------------------------------------------------
-- A list in the order of the player's cities, and the same tables by city
local function GetTransferCities()
	local list, byID = LaborPower.GetPlayer():GetLaborPowerTransferCities(), {}
	for i, c in ipairs(list) do
		c.Place = i
		byID[c.City] = c
	end
	return list, byID
end

-- Why a city cannot be on a side
local function GetWhyNot(side, c)
	if c.City == g_pair[OTHER[side]] then
		return "TXT_KEY_LABOR_POWER_WHY_SAME_CITY"
	elseif side == "From" then
		return c.GiveWhy
	end
	return c.GetWhy
end

local function CheckTransfer()
	if g_pair.From or g_pair.To then
		return LaborPower.GetPlayer():GetLaborPowerTransferCheck(g_pair.From or -1, g_pair.To or -1, g_iCount)
	end
	return { Max = 0 }
end

-- iAfter: its Labor Power when everything has arrived, only for the box
local function GetTransferText(c, iAfter)
	local idle = LaborPower.Text("CITY_IDLE", c.Idle)
	local lines = {
		LaborPower.Text("CITY_POWER", c.LaborPower, c.Cap),
		LaborPower.Text("NEXT_JOIN", LaborPower.Text("CITY_WORKING", c.Working), c.Idle > 0 and LaborPower.Idle(idle) or idle),
	}
	if c.Travelling > 0 then
		lines[#lines + 1] = LaborPower.Text("CITY_TRAVELLING", c.Travelling)
	end
	if c.Missing > 0 then
		lines[#lines + 1] = LaborPower.Red(LaborPower.Text("CITY_LOST", c.Missing))
	end
	lines[#lines + 1] = LaborPower.Text("CITY_INCOMING", c.Incoming)
	lines[#lines + 1] = LaborPower.Text("TRANSFER_WAITING", c.Waiting)
	if iAfter then
		lines[#lines + 1] = LaborPower.Text("TRANSFER_AFTER", iAfter)
	end
	return table.concat(lines, "[NEWLINE]")
end

-- A click that waited for the core does nothing when the box is closed by then
local function OnClickInBox(button, f)
	OnClick(button, function()
		if g_mode == MODE_TRANSFER then
			f()
		end
	end)
end

-- The cities for one side: first those that can give or get, with the most idle Labor Power or the most waiting tiles at the top
local function ShowTransferList(list)
	g_transferRows:ResetInstances()
	Controls.TransferList:SetHide(g_list == nil)
	if g_list == nil then
		return
	end
	local side, number, key = g_list, "Idle", "CITY_IDLE"
	if side == "To" then
		number, key = "Waiting", "TRANSFER_WAITING"
	end
	table.sort(list, function(a, b)
		local bA, bB = GetWhyNot(side, a) == nil, GetWhyNot(side, b) == nil
		if bA ~= bB then return bA end
		if a[number] ~= b[number] then return a[number] > b[number] end
		return a.Place < b.Place
	end)
	for _, c in ipairs(list) do
		local row = g_transferRows:GetInstance()
		local why = GetWhyNot(side, c)
		row.RowNumber:SetText(LaborPower.Text(key, c[number]))
		TruncateString(row.RowName, LIST_WIDTH - row.RowNumber:GetSizeX() - 30, LaborPower.CityName(c.City))
		row.RowButton:SetToolTipString(why and LaborPower.Red(Locale.ConvertTextKey(why)) or GetTransferText(c))
		Enable(row.RowButton, why == nil)
		OnClickInBox(row.RowButton, function() ChooseCity(c.City) end)
	end
	Controls.TransferListStack:CalculateSize()
	-- Under the button of its side, not longer than the screen
	local x, y = Controls.TransferBox:GetOffsetVal()
	x, y = x + BOX_EDGE + Controls[side .. "Side"]:GetOffsetX() + Controls[side .. "City"]:GetOffsetX(), y + BOX_EDGE + LIST_TOP
	local iRoom = g_iScreenHeight - y - GAP
	local iList = Controls.TransferListStack:GetSizeY()
	SizePanel("TransferList", LIST_WIDTH + SizeScroll("TransferListScroll", iList, iRoom), math.min(iList, iRoom))
	Controls.TransferList:SetOffsetVal(x, y)
end

-- bTyping: the player is typing the number and may have emptied the field for it
local function UpdateTransfer(bTyping)
	local list, byID = GetTransferCities()
	-- A city can be lost while the box is open
	for _, side in ipairs({ "To", "From" }) do
		if g_pair[side] and byID[g_pair[side]] == nil then
			g_pair[side], g_side, g_list = nil, side, nil
		end
	end
	local check = CheckTransfer()
	g_iCount = math.max(1, math.min(g_iCount, check.Max))
	check = CheckTransfer()
	local iCount = math.min(g_iCount, check.Max)

	Events.ClearHexHighlightStyle(STYLE_SELECTED)
	local warning = nil
	local function ShowSide(side, iChange, color)
		local c = byID[g_pair[side]]
		Controls[side .. "Frame"]:SetHide(g_side ~= side)
		Controls[side .. "CityText"]:SetText(c and LaborPower.CityName(c.City) or LaborPower.Text("TRANSFER_CHOOSE"))
		Controls[side .. "Numbers"]:SetText(c and GetTransferText(c, c.LaborPower + c.Incoming + iChange) or "")
		if c then
			local why = GetWhyNot(side, c)
			warning = warning or why and LaborPower.Text("NAME_WHY", LaborPower.CityName(c.City), Locale.ConvertTextKey(why))
			Highlight(LaborPower.GetPlayer():GetCityByID(c.City):Plot(), LaborPower.COLORS[color], STYLE_SELECTED)
		end
	end
	ShowSide("From", -iCount, "ORDER")
	ShowSide("To", iCount, "IDLE")

	local bPair = g_pair.From ~= nil and g_pair.To ~= nil
	if warning == nil and (check.FromWorking or 0) > 0 then
		warning = LaborPower.Text("TRANSFER_WORKING", check.FromWorking)
	end
	Controls.TransferInfo:SetText(not bPair and LaborPower.Text("TRANSFER_HINT") or LaborPower.Text(check.Turns > 0 and "TRANSFER_ARRIVAL" or "TRANSFER_ARRIVAL_NOW", check.Turns, check.Arrival))
	Controls.TransferWarning:SetText(LaborPower.Red(warning or ""))
	Controls.TransferWarning:SetHide(warning == nil)

	local text = Controls.TransferCount:GetText()
	if text ~= tostring(iCount) and not (bTyping and text == "") then
		Controls.TransferCount:SetText(tostring(iCount))
	end
	Controls.TransferMaxText:SetText(LaborPower.Text("TRANSFER_MAX", check.Max))
	Enable(Controls.TransferLess, iCount > 1)
	Enable(Controls.TransferMore, iCount < check.Max)
	Enable(Controls.TransferMax, iCount < check.Max)
	Enable(Controls.TransferSend, bPair and check.Why == nil)

	-- The box keeps its height while cities are chosen, so that no button moves away from the mouse
	local iSide = math.max(BOX_SIDE, Controls.FromNumbers:GetOffsetY() + math.max(Controls.FromNumbers:GetSizeY(), Controls.ToNumbers:GetSizeY()) + 8)
	for _, name in ipairs({ "From", "To" }) do
		Controls[name .. "Side"]:SetSizeY(iSide)
		Controls[name .. "Frame"]:SetSizeY(iSide)
		Controls[name .. "Fill"]:SetSizeY(iSide - 2)
	end
	Controls.TransferSides:SetSizeY(iSide)
	Controls.TransferStack:CalculateSize()
	SizePanel("TransferBox", BOX_WIDTH, Controls.TransferStack:GetSizeY() + 2 * BOX_EDGE)
	Center(Controls.TransferBox, BOX_WIDTH, STRIP_TOP)
	Controls.TransferBox:SetHide(false)
	ShowTransferList(list)
end

-- The highlight stays on a city that cannot give or get, for another choice
function ChooseCity(iCity)
	local _, byID = GetTransferCities()
	g_pair[g_side] = iCity
	g_list = nil
	if byID[iCity] and GetWhyNot(g_side, byID[iCity]) == nil then
		g_side = OTHER[g_side]
	end
	Refresh()
end

local function SwapCities()
	g_pair.From, g_pair.To = g_pair.To, g_pair.From
	g_side, g_list = OTHER[g_side], nil
	UpdateTransfer()
end

-- The box stays open for the next city that gets some
local function SendTransfer()
	if g_pair.From and g_pair.To and CheckTransfer().Why == nil then
		Send("LaborPowerTransfer", g_pair.From, g_pair.To, g_iCount)
		g_pair.To, g_side, g_list = nil, "To", nil
	end
end

-------------------------------------------------
-- One mode, or none
-------------------------------------------------
function SetMode(mode)
	ShowMenu(nil)
	g_mode = mode
	g_points, g_preview = {}, nil
	g_pair, g_side, g_iCount, g_list = { From = g_iCity }, g_iCity and "To" or "From", 1, nil
	Controls.Strip:SetHide(true)
	Controls.TransferBox:SetHide(true)
	Controls.TransferList:SetHide(true)
	Refresh()
end

function StartRoad(plot)
	SetMode(MODE_ROAD)
	g_points = { plot }
	UpdateRoad()
end

-------------------------------------------------
-- Mouse on the map, forwarded by WorldView.lua while in our interface mode, and by the banners of cities
-------------------------------------------------
local function GetPlotUnderMouse()
	local plot = Map.GetPlot(UI.GetMouseOverHex())
	return plot and plot:IsRevealed(Game.GetActiveTeam(), false) and plot or nil
end

local function OnClickPlot(plot)
	if not g_bOpen or plot == nil then
		return
	end
	if g_mode == MODE_ROAD then
		ClickRoad(plot)
		return
	end
	local city = plot:GetPlotCity()
	local bOwnCity = city ~= nil and city:GetOwner() == Game.GetActivePlayer()
	local tile = LaborPower.GetPlayer():GetLaborPowerTile(plot:GetX(), plot:GetY())
	-- The city of the tile, none outside of the player's land
	local iCity = bOwnCity and city:GetID() or plot:GetOwner() == Game.GetActivePlayer() and tile and tile.City or nil
	if g_mode == MODE_TRANSFER then
		if iCity then
			ChooseCity(iCity)
		end
		return
	end
	-- The list follows the click: this city, or all cities
	if iCity ~= g_iCity then
		SelectCity(iCity)
		UpdateSide()
	end
	ShowMenu(not bOwnCity and plot or nil, false, tile)
end

local function OnMouseOverHex()
	if g_bOpen and g_mode == MODE_ROAD and #g_points > 0 and g_iOrders == 0 then
		local plot = GetPlotUnderMouse()
		PreviewRoad(plot and not plot:IsWater() and plot or nil)
		UpdateRoad()
	end
end

-------------------------------------------------
-- Open and close
-------------------------------------------------
function Refresh()
	UpdateSide()
	UpdateHeader()
	DrawRoads()
	DrawTransfers()
	if g_mode == MODE_ROAD then
		PreviewRoad()
		UpdateRoad()
	elseif g_mode == MODE_TRANSFER then
		UpdateTransfer()
	elseif g_plot then
		ShowMenu(g_plot, true)
	end
end

-- The camera and what is selected stay as they are
local function Open()
	if not g_bOpen then
		g_bOpen = true
		g_bConfirm = false
		UI.SetInterfaceMode(INTERFACEMODE_LABOR_POWER)
		LuaEvents.LaborPowerView(true)
		Controls.Works:SetHide(false)
		SelectCity(nil)
		SetMode(nil)
	end
end

local function Close()
	if not g_bOpen then
		return
	end
	g_bOpen = false
	g_mode, g_points, g_preview = nil, {}, nil
	ShowMenu(nil)
	DrawLand(nil)
	DrawRoads()
	DrawTransfers()
	Controls.Works:SetHide(true)
	LuaEvents.LaborPowerView(false)
	if UI.GetInterfaceMode() == INTERFACEMODE_LABOR_POWER then
		UI.SetInterfaceMode(InterfaceModeTypes.INTERFACEMODE_SELECTION)
	end
end

-- Right click and Escape: one step back. In a mode never more than out of the mode
local function Back()
	if g_mode == MODE_ROAD and #g_points > 0 then
		UndoPoint()
	elseif g_list then
		g_list = nil
		UpdateTransfer()
	elseif g_mode then
		SetMode(nil)
	elseif g_plot then
		ShowMenu(nil)
	elseif g_iCity then
		SelectCity(nil)
		Refresh()
	else
		Close()
	end
end

local function Toggle()
	if g_bOpen then
		Close()
	elseif LaborPower.IsOn() and not UI.IsCityScreenUp() then
		Open()
	end
end

-- A road to a city that is not connected. The player decides
local function Suggest()
	local p = LaborPower.GetPlayer():GetLaborPowerRoadSuggestion(g_iCity)
	if p then
		SetMode(MODE_ROAD)
		g_points = { Map.GetPlot(p.FromX, p.FromY), Map.GetPlot(p.ToX, p.ToY) }
		PreviewRoad()
		UpdateRoad()
	end
end

local g_confirm = 0
OnClick(Controls.CancelAllButton, function()
	if g_bConfirm and os.clock() - g_confirm < CONFIRM_SECONDS then
		g_bConfirm = false
		CancelAll()
	else
		g_bConfirm = true
		g_confirm = os.clock()
		UpdateSide()
	end
end)
OnClick(Controls.CloseButton, Close)
OnClick(Controls.BackButton, function() ShowMenu(nil) SelectCity(nil) Refresh() end)
OnClick(Controls.SuggestButton, Suggest)
OnClick(Controls.RoadButton, function() SetMode(g_mode ~= MODE_ROAD and MODE_ROAD or nil) end)
OnClick(Controls.TransferButton, function() SetMode(g_mode ~= MODE_TRANSFER and MODE_TRANSFER or nil) end)
OnClick(Controls.AutomationButton, function()
	ShowMenu(nil)
	LuaEvents.LaborPowerAutomation()
	-- It changes the land of all human players
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		local player = Players[i]
		if i == Game.GetActivePlayer() then
			Send("LaborPowerRefresh")
		elseif player:IsAlive() and player:IsHuman() then
			player:SendAndExecuteLuaFunctionPostpone("CvLuaPlayer::lLaborPowerRefresh")
		end
	end
end)
OnClick(Controls.RoadBuild, function() BuildRoad(true) end)
OnClick(Controls.RoadLater, function() BuildRoad(false) end)
-- The strip shows what the button builds, without the tile under the mouse
for _, button in ipairs({ Controls.RoadBuild, Controls.RoadLater }) do
	button:RegisterCallback(Mouse.eMouseEnter, function()
		PreviewRoad()
		UpdateRoad()
	end)
end
OnClick(Controls.RoadUndo, UndoPoint)
OnClick(Controls.RoadCancel, function() SetMode(nil) end)
for _, side in ipairs({ "From", "To" }) do
	OnClickInBox(Controls[side .. "Head"], function()
		g_side, g_list = side, nil
		UpdateTransfer()
	end)
	OnClickInBox(Controls[side .. "City"], function()
		g_side, g_list = side, g_list ~= side and side or nil
		UpdateTransfer()
	end)
end
-- UpdateTransfer keeps the number between 1 and the most that can go
for name, GetCount in pairs({
	TransferLess = function() return g_iCount - 1 end,
	TransferMore = function() return g_iCount + 1 end,
	TransferMax = function() return CheckTransfer().Max end,
}) do
	OnClickInBox(Controls[name], function()
		g_iCount = GetCount()
		UpdateTransfer()
	end)
end
Controls.TransferCount:RegisterCallback(function()
	ClickInView(function()
		if g_mode == MODE_TRANSFER then
			g_iCount = tonumber(Controls.TransferCount:GetText():match("^%d+$")) or 1
			UpdateTransfer(true)
		end
	end)
end)
OnClickInBox(Controls.TransferSwap, SwapCities)
OnClickInBox(Controls.TransferSend, SendTransfer)
OnClickInBox(Controls.TransferDone, function() SetMode(nil) end)

ContextPtr:SetInputHandler(function(uiMsg, wParam)
	if uiMsg == KeyEvents.KeyDown then
		if wParam == Keys.VK_ESCAPE and g_bOpen then
			ClickInView(Back)
			return true
		elseif wParam == Keys.J and not UI.CtrlKeyDown() and not UI.AltKeyDown() and not UI.ShiftKeyDown() then
			Click(Toggle)
			return true
		end
	end
	return false
end)

LaborPower.Listen(LuaEvents.LaborPowerToggle, function() Click(Toggle) end)
LaborPower.Listen(LuaEvents.LaborPowerClick, function()
	local plot = GetPlotUnderMouse()
	ClickInView(function() OnClickPlot(plot) end)
end)
LaborPower.Listen(LuaEvents.LaborPowerClickBanner, function(x, y) ClickInView(function() OnClickPlot(Map.GetPlot(x, y)) end) end)
LaborPower.Listen(LuaEvents.LaborPowerBack, function() ClickInView(Back) end)
LaborPower.Listen(Events.SerialEventMouseOverHex, OnMouseOverHex)
LaborPower.ListenToChanges(OnChanges)
for _, name in ipairs({ "ActivePlayerTurnStart", "SerialEventImprovementCreated", "SerialEventCityCaptured", "SerialEventCityDestroyed", "WarStateChanged" }) do
	LaborPower.Listen(Events[name], function()
		if g_bOpen then
			g_refresh(REFRESH_DELAY)
		end
	end)
end
-- Something else took over, for example a unit was selected
LaborPower.Listen(Events.InterfaceModeChanged, function(_, iMode)
	if iMode ~= INTERFACEMODE_LABOR_POWER then
		Close()
	end
end)
LaborPower.Listen(Events.SerialEventEnterCityScreen, Close)
LaborPower.Listen(Events.GameplaySetActivePlayer, Close)

ContextPtr:SetShutdown(function()
	ContextPtr:ClearUpdate()
	LaborPower.StopListening()
end)
