-------------------------------------------------
-- Labor Power: is it on, and the help texts of other things that change with it.
-- In the production list the worker unit stands for 1 Labor Power, here are its name and its help
-------------------------------------------------

-- The only test for "Labor Power is on", also in the files of Gameplay/Lua. An older DLL knows nothing of it and still has workers,
-- although the option can be chosen: then it is off. The Civilopedia of the main menu has no game
function IsLaborPower()
	return Game ~= nil and Game.IsOption ~= nil and Game.IsOption("GAMEOPTION_SP_CITY_CREWS")
		and Players ~= nil and Players[0] ~= nil and Players[0].GetLaborPowerUnit ~= nil
end

-- Older cores either have no Labor Power or only fixed travel times.
function HasLaborPowerTravel()
	return IsLaborPower() and Players[0].GetLaborPowerTravel ~= nil
end

-- A help text that speaks of workers has a second version for games without them: the same key with _LABOR_POWER at the end
function GetLaborPowerHelpKey(key)
	local other = key and IsLaborPower() and key .. "_LABOR_POWER"
	return other and Locale.HasTextKey(other) and other or key
end

-- With Labor Power nobody has the units of these promotions, so technologies do not show them
function IsUnusedWorkerPromotion(type)
	if not IsLaborPower() then
		return false
	end
	for _ in GameInfo.UnitPromotions_UnitCombats{ PromotionType = type } do
		return false
	end
	local bWorker = false
	for row in GameInfo.UnitPromotions_CivilianUnitType{ PromotionType = type } do
		local unit = GameInfo.Units[row.UnitType]
		if unit and unit.Class ~= "UNITCLASS_WORKER" then
			return false
		end
		bWorker = true
	end
	return bWorker
end

-------------------------------------------------
-- LaborPower_Bonuses: every row gets its line in the help of its technology, policy, building or trait
-------------------------------------------------
-- These help texts say it in their own words
local g_written = { BUILDING_PYRAMID = "SPEED", POLICY_CITIZENSHIP = "NEW_CITY_SPEED", POLICY_EXPLORATION = "COAST_SHARES" }

local function GetBonusLine(row)
	local key, what = "TXT_KEY_LABOR_POWER_BONUS_" .. row.Kind, nil
	if row.BuildType then
		local build = GameInfo.Builds[row.BuildType]
		local made = build and (build.ImprovementType and GameInfo.Improvements[build.ImprovementType] or build.RouteType and GameInfo.Routes[build.RouteType])
		key, what = key .. "_BUILD", Locale.ConvertTextKey((made or build or {}).Description or row.BuildType)
	elseif row.Kind == "NEW_CITY_SPEED" then
		what = GameDefines.LABOR_POWER_NEW_CITY_TURNS
	end
	return Locale.HasTextKey(key) and Locale.ConvertTextKey(key, (row.Value > 0 and "+" or "") .. row.Value, what or "") or nil
end

-- type: TECH_..., POLICY_..., BUILDING_... or TRAIT_... Returns a list of texts, empty without Labor Power
local g_lines = nil
function GetLaborPowerBonusLines(type)
	if type == nil or not IsLaborPower() then
		return {}
	end
	if g_lines == nil then
		g_lines = {}
		local travel = HasLaborPowerTravel()
		local function Add(source, line)
			if line then
				g_lines[source] = g_lines[source] or {}
				table.insert(g_lines[source], line)
			end
		end
		for row in GameInfo.LaborPower_Bonuses() do
			local movement = row.Kind == "LAND_MOVES" or row.Kind == "SEA_MOVES"
			if (travel or not movement) and g_written[row.SourceType] ~= row.Kind then
				Add(row.SourceType, GetBonusLine(row))
			end
		end
		-- Native team embarkation abilities are not repeated in the bonus table.
		if travel then
			Add("TECH_OPTICS", Locale.ConvertTextKey("TXT_KEY_LABOR_POWER_COAST_TRAVEL"))
			Add("TECH_NAVIGATION", Locale.ConvertTextKey("TXT_KEY_LABOR_POWER_OCEAN_TRAVEL"))
			local astronomy = GameInfo.Technologies.TECH_ASTRONOMY
			if astronomy and (astronomy.EmbarkedMoveChange or 0) > 0 then
				Add("TECH_ASTRONOMY", Locale.ConvertTextKey("TXT_KEY_LABOR_POWER_BONUS_SEA_MOVES", "+" .. astronomy.EmbarkedMoveChange))
			end
		end
	end
	return g_lines[type] or {}
end

function AddLaborPowerBonuses(text, type)
	for _, line in ipairs(GetLaborPowerBonusLines(type)) do
		text = text .. (text == "" and "" or "[NEWLINE]") .. "[ICON_BULLET]" .. line
	end
	return text
end

-- The whole help of a policy, building ... : a row of GameInfo with Type and Help
function GetHelpWithLaborPower(info)
	return AddLaborPowerBonuses(info.Help and Locale.ConvertTextKey(GetLaborPowerHelpKey(info.Help)) or "", info.Type)
end

-- The branch gives its first policy at once, and another one at the end
function GetPolicyBranchHelpWithLaborPower(branch)
	return AddLaborPowerBonuses(AddLaborPowerBonuses(Locale.ConvertTextKey(GetLaborPowerHelpKey(branch.Help)), branch.FreePolicy), branch.FreeFinishingPolicy)
end

-------------------------------------------------
-- Training
-------------------------------------------------

local LABOR_POWER_NAME = "TXT_KEY_LABOR_POWER_UI_LABOR"

local function GetTrainingText(key, ...)
	return Locale.ConvertTextKey("TXT_KEY_LABOR_POWER_UI_" .. key, ...)
end

-- iPlayer: whose unit it is, without it the active player's
function IsLaborPowerUnit(iUnit, iPlayer)
	if iUnit == nil or iUnit < 0 or not IsLaborPower() then
		return false
	end
	local player = Players[iPlayer or Game.GetActivePlayer()]
	return player ~= nil and player.GetLaborPowerUnit ~= nil and player:GetLaborPowerUnit() == iUnit
end

-- Text keys. bUntilFull: this order of the queue repeats
function GetTrainedUnitName(iUnit, bUntilFull)
	if IsLaborPowerUnit(iUnit) then
		return bUntilFull and "TXT_KEY_LABOR_POWER_UI_TRAIN_UNTIL_FULL" or LABOR_POWER_NAME
	end
	return GameInfo.Units[iUnit].Description
end

function GetCityProductionName(city)
	return IsLaborPowerUnit(city:GetProductionUnit(), city:GetOwner()) and LABOR_POWER_NAME or city:GetProductionNameKey()
end

-- For the lists: nil if the unit is not Labor Power, or the city never trains it
function GetLaborPowerTraining(city, iUnit)
	if city and IsLaborPowerUnit(iUnit, city:GetOwner()) then
		return Players[city:GetOwner()]:GetLaborPowerTraining(city:GetID())
	end
end

-- "Labor Power 3 / 6"
function GetLaborPowerTrainingName(training)
	return GetTrainingText("TRAIN", training.LaborPower, training.Cap)
end

-- Without a city only what holds for every city
function GetLaborPowerTrainingHelp(city)
	local capital = Players[Game.GetActivePlayer()]:GetCapitalCity()
	local training = city and Players[city:GetOwner()]:GetLaborPowerTraining(city:GetID())
	local price = training or capital and Players[capital:GetOwner()]:GetLaborPowerTraining(capital:GetID())
	local lines = { "[COLOR_UNIT_TEXT]" .. Locale.ToUpper(training and GetLaborPowerTrainingName(training) or Locale.ConvertTextKey(LABOR_POWER_NAME)) .. "[ENDCOLOR]", "----------------", GetTrainingText("TRAIN_TT") }
	if price then
		lines[#lines + 1] = GetTrainingText("TRAIN_COST", price.Price, price.GoldPrice)
	end
	if training and training.Incoming > 0 then
		lines[#lines + 1] = GetTrainingText("TRAIN_COMING", training.Incoming)
	end
	lines[#lines + 1] = GetTrainingText("TRAIN_CAP")
	return table.concat(lines, "[NEWLINE]")
end
