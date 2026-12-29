-- Generated from the original 1.8.7 playerscoresystem.xml and economy.xml (tools/gen_scoring.js). Do not edit.
return {
	Counters = {
		FinishingPosition = {80000, 70000, 60000, 50000, 40000, 30000, 20000, 10000},
		FinishingFruit = {PercentForMinScore = 0.2, PercentForMaxScore = 1, MinFruitScore = 10000, MaxFruitScore = 80000},
		FinishingTime = {PercentOverForMaxScore = 0, PercentOverForMinScore = 0.35, MaxTimeScore = 80000, MinTimeScore = 10000},
		FinishingTimeAllModes = {PointsPerSecond = 1000},
		Drift = {ScorePerMeter = 20},
		Grind = {ScorePerMeter = 20, Lenience = 0.1},
		InAir = {ScorePerMeter = 20, MinDistance = 5},
		Drafting = {ScorePerMeter = 10, MinDistance = 5},
		HitBoostPad = {Score = 50},
		CollectedObject = {ScoreCoin = 10, ScorePig = 10},
		RemainingHealth = {ScorePerHealthPercent = 10},
		TopSpeed = {ScorePerKMPH = 10},
		WinGap = {ScorePerMetre = 100},
		DamageCaused = {ScorePerHealthPercent = 10, TimeAllowedSinceHit = 0},
		AIDestroy = {Score = 1000},
		Challenges = {Score = 1000},
	},
	Stage = {[0] = 0.87, [2] = 0.89, [4] = 0.92, [6] = 0.95, [8] = 0.96, [10] = 1}, BossStage = {[0] = 0.9, [1] = 0.95, [2] = 1}, -- factors for the points of place, time and fruit; stages not listed: 1
	Earnings = {m = 20, c = 350, t = 1, Win = 0.3, Second = 0.2, Last = 0.05},
}
