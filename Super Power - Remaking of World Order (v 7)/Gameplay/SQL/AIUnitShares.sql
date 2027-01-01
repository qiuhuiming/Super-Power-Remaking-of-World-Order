-- How much of their army computer players want of each kind of land unit, of their air force of each kind of aircraft and of their navy of each
-- kind of ship. The DLL mod explains the tables and the numbers in DB/NewTableChanges.sql.

-- The DLL mod makes these tables. An older one lacks them: then they are made here, so that nothing fails, and nobody reads them.
CREATE TABLE IF NOT EXISTS AI_UnitShareGroups (
	GroupType text primary key not null,
	Domain text not null,
	Weight integer default null,
	HardMaxPercent integer default null
);
CREATE TABLE IF NOT EXISTS AI_UnitShareGroup_Promotions (
	GroupType text not null,
	PromotionType text not null
);
CREATE TABLE IF NOT EXISTS AI_UnitShareDomains (
	Domain text primary key not null,
	UniqueBonus integer not null default 0
);

-- Only with the new war AI (SP_SMART_WAR_AI and the two options that it needs). Militia is the only kind with a strict limit.
INSERT INTO AI_UnitShareGroups(GroupType, Domain, Weight, HardMaxPercent)
SELECT * FROM (
	SELECT 'SP_HEAVY_INFANTRY', 'DOMAIN_LAND', 33, NULL UNION ALL		-- Swordsman to Mechanized Infantry
	SELECT 'SP_SPEARS', 'DOMAIN_LAND', 10, NULL UNION ALL				-- Spearman to Tercio, anti-tank units
	SELECT 'SP_BOWS', 'DOMAIN_LAND', 15, NULL UNION ALL				-- Archer to Crossbowman, machine guns, anti-air units
	SELECT 'SP_GUNS', 'DOMAIN_LAND', 15, NULL UNION ALL				-- Catapult to Rocket Artillery
	SELECT 'SP_HEAVY_CAVALRY', 'DOMAIN_LAND', 10, NULL UNION ALL		-- Horseman to Lancer, tanks
	SELECT 'SP_LIGHT_CAVALRY', 'DOMAIN_LAND', 10, NULL UNION ALL		-- Chariot Archer to Cavalry, helicopters
	SELECT 'SP_MILITIA', 'DOMAIN_LAND', 2, 30 UNION ALL					-- Warrior to Modern Militia
	-- Carrier aircraft, missiles, the SR-71 and nuclear weapons are none of these. Fighters come first: the JAS 39 also has the promotion of the next kind.
	SELECT 'SP_FIGHTERS', 'DOMAIN_AIR', 10, NULL UNION ALL				-- Triplane to Jet Fighter
	SELECT 'SP_ATTACK_AIRCRAFT', 'DOMAIN_AIR', 10, NULL UNION ALL		-- Great War Bomber to Stealth Attack Aircraft
	SELECT 'SP_BOMBERS', 'DOMAIN_AIR', 5, NULL UNION ALL				-- Bomber to Stealth Bomber
	-- An upgrade never changes the kind of a ship. Carriers, explorers and the Particle Cannon ship are none of these.
	SELECT 'SP_MELEE_SHIPS', 'DOMAIN_SEA', 35, NULL UNION ALL			-- Trireme to Modern Destroyer. Only they can capture cities
	SELECT 'SP_CRUISERS', 'DOMAIN_SEA', 30, NULL UNION ALL				-- Great Galleass and Ship of the Line to Missile Cruiser
	SELECT 'SP_RAIDERS', 'DOMAIN_SEA', 20, NULL UNION ALL				-- Dromon to Light Ironclad, submarines
	SELECT 'SP_CAPITAL_SHIPS', 'DOMAIN_SEA', 10, NULL UNION ALL			-- Dreadnought to Future Battleship
	SELECT 'SP_SEA_MILITIA', 'DOMAIN_SEA', 2, NULL						-- Naval Militia to Littoral Combat Ship
) WHERE (SELECT Value FROM Defines WHERE Name = 'SP_SMART_WAR_AI') > 0
	AND (SELECT count(*) FROM CustomModOptions WHERE Name IN ('SP_SMART_AI', 'AI_SMART_V3') AND Value > 0) = 2;

-- While a city can train a unique unit of its civilization, the kind of this unit weighs this much more there.
INSERT OR REPLACE INTO AI_UnitShareDomains(Domain, UniqueBonus)
SELECT 'DOMAIN_LAND', 7 FROM AI_UnitShareGroups WHERE GroupType = 'SP_HEAVY_INFANTRY' UNION ALL
SELECT 'DOMAIN_AIR', 2 FROM AI_UnitShareGroups WHERE GroupType = 'SP_FIGHTERS';

-- What makes a unit one of them: a promotion that its type starts with. Unique units have the same ones as the units that they replace.
INSERT INTO AI_UnitShareGroup_Promotions(GroupType, PromotionType) VALUES
('SP_HEAVY_INFANTRY', 'PROMOTION_INFANTRY_COMBAT'),
('SP_HEAVY_INFANTRY', 'PROMOTION_GUNPOWDER_INFANTRY_COMBAT'),
('SP_HEAVY_INFANTRY', 'PROMOTION_SPECIAL_FORCES_COMBAT'),
('SP_SPEARS', 'PROMOTION_ANTI_MOUNTED'),
('SP_SPEARS', 'PROMOTION_ANTI_TANK'),
('SP_SPEARS', 'PROMOTION_ANTI_TANK_BAZOOKA'),
('SP_BOWS', 'PROMOTION_ARCHERY_COMBAT'),
('SP_GUNS', 'PROMOTION_CITY_SIEGE'),
('SP_GUNS', 'PROMOTION_SPLASH_DAMAGE'),
('SP_GUNS', 'PROMOTION_ONLY_ATTACKS_CITIES'),
('SP_GUNS', 'PROMOTION_KOREA_HWACHA'),
('SP_HEAVY_CAVALRY', 'PROMOTION_KNIGHT_COMBAT'),
('SP_HEAVY_CAVALRY', 'PROMOTION_TANK_COMBAT'),
('SP_LIGHT_CAVALRY', 'PROMOTION_HITANDRUN'),
('SP_LIGHT_CAVALRY', 'PROMOTION_HELI_ATTACK'),
('SP_MILITIA', 'PROMOTION_MILITIA_COMBAT'),
('SP_FIGHTERS', 'PROMOTION_ANTI_AIR_II'),
('SP_ATTACK_AIRCRAFT', 'PROMOTION_AIR_ATTACK'),
('SP_BOMBERS', 'PROMOTION_STRATEGIC_BOMBER'),
('SP_MELEE_SHIPS', 'PROMOTION_NAVALMELEE_COMBAT'),
('SP_MELEE_SHIPS', 'PROMOTION_DESTROYER_COMBAT'),
('SP_CRUISERS', 'PROMOTION_NAVAL_RANGED_SHIP'),
('SP_CRUISERS', 'PROMOTION_NAVAL_RANGED_CRUISER'),
('SP_RAIDERS', 'PROMOTION_NAVAL_HIT_AND_RUN'),
('SP_RAIDERS', 'PROMOTION_SUBMARINE_COMBAT'),
('SP_CAPITAL_SHIPS', 'PROMOTION_NAVAL_CAPITAL_SHIP'),
('SP_SEA_MILITIA', 'PROMOTION_MILITIA_COMBAT');
DELETE FROM AI_UnitShareGroup_Promotions WHERE GroupType NOT IN (SELECT GroupType FROM AI_UnitShareGroups);
