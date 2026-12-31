-- With Labor Power a computer trains none while it follows these strategies: its production goes into the defense.
-- An older DLL mod does not have this column. The game stops reading a file at the first error, so this line has a file of its own: nothing else is lost.
UPDATE AIMilitaryStrategies SET NoLaborPowerTraining = 1 WHERE Type = 'MILITARYAISTRATEGY_EMPIRE_DEFENSE_CRITICAL';
