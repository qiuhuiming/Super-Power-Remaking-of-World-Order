-- Labor Power takes the place of workers with GAMEOPTION_SP_CITY_CREWS. These bonuses do nothing without it.
-- More numbers: the LABOR_POWER_ rows of Defines from the DLL mod.

-- The DLL mod makes these tables. An older one does not: then they are made here, so that nothing fails, and nobody reads them.
CREATE TABLE IF NOT EXISTS LaborPower_Bonuses (
	SourceType text not null,
	Kind text not null,
	Value integer not null,
	BuildType text default null
);
CREATE TABLE IF NOT EXISTS CityScale_LaborPowerCap (
	CityScaleType text references CityScales(Type),
	Cap integer not null default 0
);

-- Automatic choices after resource connections and before the terrain default.
-- Only normal worker actions of the owning civilization qualify. Higher Priority
-- wins, then lower Builds.ID. Zero or an absent row keeps the action manual.
-- Coffee planting and animal domestication require an order from a human.
-- SP adds AIChance to the original DLL table (also created here for older DLLs).
CREATE TABLE IF NOT EXISTS LaborPower_UniqueBuilds (
	BuildType text primary key,
	Priority integer not null default 0
);
ALTER TABLE LaborPower_UniqueBuilds ADD COLUMN AIChance INTEGER DEFAULT 100;
INSERT INTO LaborPower_UniqueBuilds(BuildType, Priority) VALUES
('BUILD_TERRACE_FARM', 100),
('BUILD_MOAI', 100),
('BUILD_POLDER', 100),
('BUILD_BRAZILWOOD_CAMP', 100),
('BUILD_KASBAH', 100),
('BUILD_CHATEAU', 100),
('BUILD_MAYA_ALTAR', 100),
('BUILD_BYZANTIUM_ANGELOKASTRO', 100),
('BUILD_SHOSHONE_TIPI', 100),
('BUILD_IROQUOIAN_FOREST_FARM', 100),
('BUILD_ETHIOPIA_COFFEE', 100),
('BUILD_SHOSHONE_WILDDOME', 101);

-- AI only. A fixed percentage check per game, tile and action filters candidates
-- without changing their priority. Omit AIChance for 100, set 0 to exclude.
UPDATE LaborPower_UniqueBuilds SET AIChance = 70 WHERE BuildType = 'BUILD_MOAI';
UPDATE LaborPower_UniqueBuilds SET AIChance = 20 WHERE BuildType = 'BUILD_BYZANTIUM_ANGELOKASTRO';
UPDATE LaborPower_UniqueBuilds SET AIChance = 30 WHERE BuildType = 'BUILD_ETHIOPIA_COFFEE';
UPDATE LaborPower_UniqueBuilds SET AIChance = 80 WHERE BuildType = 'BUILD_SHOSHONE_TIPI';
UPDATE LaborPower_UniqueBuilds SET AIChance = 25 WHERE BuildType = 'BUILD_SHOSHONE_WILDDOME';

-- LP only. Work rate is a final multiplier, after all worker and difficulty bonuses.
-- Sea transfer covers loading and unloading together, once per voyage.
-- Aid: a city sends help by itself only if the whole trip takes at most this many turns. Transfers by hand have no limit.
INSERT OR REPLACE INTO Defines(Name, Value) VALUES
('LABOR_POWER_WORK_RATE_PERCENT', 70),
('LABOR_POWER_LAND_MOVES', 2),
('LABOR_POWER_SEA_MOVES', 3),
('LABOR_POWER_SEA_TRANSFER_TURNS', 1),
('LABOR_POWER_AID_TURNS', 4);

-- What technologies, policies, tenets, buildings, wonders and traits do for Labor Power. All rows of a kind add up. Kinds:
--   SPEED, NEW_CITY_SPEED: percent. SPEED can have a BuildType, then it is only for this build
--   LAND_MOVES, SEA_MOVES: additional movement points between cities. Optics,
--   Astronomy and Navigation already affect travel through team embarkation rules.
--   AT_SEA: work on water tiles. COAST_SHARES: coastal cities share without a road
--   CAP: Labor Power more in each city. TRAINING_COST: percent of the price, -20 is cheaper. TRANSFER_TURNS: turns more, -1 is one less
--   NEED_UNOWNED, NEED_ENEMY: Labor Power more for a tile outside of own land, in enemy land. ENEMY_LAND_PER_UNIT: Labor Power more for each own unit there
-- The help of the source shows a line for each row, see LaborPowerHelp.lua.
INSERT INTO LaborPower_Bonuses(SourceType, Kind, Value) VALUES
('BUILDING_PYRAMID', 'SPEED', 25),				-- in place of the free workers
('POLICY_CITIZENSHIP', 'NEW_CITY_SPEED', 100),	-- in place of a free worker in each new city
('POLICY_EXPLORATION', 'COAST_SHARES', 1),
('TECH_FISHERY', 'AT_SEA', 1),
('BUILDING_PYRAMID', 'LAND_MOVES', 1),
('POLICY_EXPLORATION', 'SEA_MOVES', 1),
('TECH_STEAM_POWER', 'SEA_MOVES', 2),
('TECH_REFRIGERATION', 'SEA_MOVES', 2);

-- The most Labor Power that a city of each size can have. Transfers on the way to it count. The price of training is LABOR_POWER_TRAINING_COST in Defines.
INSERT INTO CityScale_LaborPowerCap(CityScaleType, Cap) VALUES
('CITYSCALE_TOWN', 3),
('CITYSCALE_SMALL', 4),
('CITYSCALE_MEDIUM', 6),
('CITYSCALE_LARGE', 10),
('CITYSCALE_XL', 15),
('CITYSCALE_XXL', 20),
('CITYSCALE_GLOBAL', 30);
