-- Labor Power takes the place of workers with GAMEOPTION_SP_CITY_CREWS. These rows do nothing without it.
-- The DLL mod explains the tables and kinds, in DB/NewTableChanges.sql. More numbers: the LABOR_POWER_ rows of Defines.

-- The DLL mod makes these tables. An older one lacks some: then they are made here, so that nothing fails, and nobody reads them.
CREATE TABLE IF NOT EXISTS LaborPower_Bonuses (
	SourceType text not null,
	Kind text not null,
	Value integer not null,
	BuildType text default null
);
CREATE TABLE IF NOT EXISTS LaborPower_TerrainBuilds (
	BuildType text not null,
	FeatureType text default null,
	TerrainType text default null,
	OnHills boolean default null,
	OnlyMinorCivs boolean not null default 0,
	Priority integer not null default 1
);
CREATE TABLE IF NOT EXISTS LaborPower_UniqueBuilds (
	BuildType text primary key,
	Priority integer not null default 0
);
CREATE TABLE IF NOT EXISTS CityScale_LaborPowerCap (
	CityScaleType text references CityScales(Type),
	Cap integer not null default 0
);

-- Work rate is a final multiplier, after all worker and difficulty bonuses.
INSERT OR REPLACE INTO Defines(Name, Value) VALUES
('LABOR_POWER_WORK_RATE_PERCENT', 70);

-- Who gives what. The help of the source shows a line for each row that has a text, see LaborPowerHelp.lua. An older DLL leaves out the kinds that it does not know.
INSERT INTO LaborPower_Bonuses(SourceType, Kind, Value) VALUES
('BUILDING_PYRAMID', 'CAP', 1),
('BUILDING_PYRAMID', 'REFILL_INTERVAL', 3),
('POLICY_CITIZENSHIP', 'ADOPTION_GIFT', 1),
('POLICY_CITIZENSHIP', 'NEW_CITY_GIFT', 1),
('POLICY_EXPLORATION', 'TRANSFER_TURNS', -1),
('TECH_FISHERY', 'AT_SEA', 1),
('TRAIT_WAYFINDING', 'AT_SEA', 1),
('TECH_NAVIGATION', 'TRAVEL_TURNS', -1);

-- What laborers build on their own on tiles without a resource.
INSERT INTO LaborPower_TerrainBuilds(BuildType, FeatureType, OnHills, OnlyMinorCivs, Priority) VALUES
('BUILD_LUMBERMILL', 'FEATURE_FOREST', NULL, 0, 10),
('BUILD_TRADING_POST', 'FEATURE_JUNGLE', NULL, 0, 10),
('BUILD_FARM', 'FEATURE_JUNGLE', NULL, 1, 5),
('BUILD_MINE', NULL, 1, 0, 10),
('BUILD_FARM', NULL, 0, 0, 10),
('BUILD_TRADING_POST', NULL, 0, 0, 5),
('BUILD_FISHERY_MOD', NULL, NULL, 0, 10),
('BUILD_GAS_RIG_MOD', NULL, NULL, 0, 5);

-- The most Labor Power that a city of each size can have.
INSERT INTO CityScale_LaborPowerCap(CityScaleType, Cap) VALUES
('CITYSCALE_TOWN', 3),
('CITYSCALE_SMALL', 4),
('CITYSCALE_MEDIUM', 6),
('CITYSCALE_LARGE', 10),
('CITYSCALE_XL', 15),
('CITYSCALE_XXL', 20),
('CITYSCALE_GLOBAL', 30);

-- Unique improvements, before the terrain rows. The wild dome comes before the tipi, both are Shoshone.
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

-- AIChance is a column of SP: percent of the tiles on which a computer player builds it. This stays last. If another mod
-- has added the column before, the game stops reading this file here, and nothing else is lost.
ALTER TABLE LaborPower_UniqueBuilds ADD COLUMN AIChance INTEGER DEFAULT 100;
UPDATE LaborPower_UniqueBuilds SET AIChance = 70 WHERE BuildType = 'BUILD_MOAI';
UPDATE LaborPower_UniqueBuilds SET AIChance = 20 WHERE BuildType = 'BUILD_BYZANTIUM_ANGELOKASTRO';
UPDATE LaborPower_UniqueBuilds SET AIChance = 30 WHERE BuildType = 'BUILD_ETHIOPIA_COFFEE';
UPDATE LaborPower_UniqueBuilds SET AIChance = 80 WHERE BuildType = 'BUILD_SHOSHONE_TIPI';
UPDATE LaborPower_UniqueBuilds SET AIChance = 25 WHERE BuildType = 'BUILD_SHOSHONE_WILDDOME';
