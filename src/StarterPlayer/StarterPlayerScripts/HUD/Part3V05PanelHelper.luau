--!strict
-- Part3V05PanelHelper.luau
-- R13-R19 pure server-snapshot HUD formatters (isolated; 0 require(),
-- 0 RemoteEvent bindings, 0 runtime loops). Does not modify active v7 HUD.

local Part3V05PanelHelper = {}

function Part3V05PanelHelper.FormatDefenseRaid(snap: { [string]: any }): string
	return string.format(
		"Sur Lv.%d (%d/%d HP) · Raid: %s",
		tonumber(snap.wallLevel) or 0,
		tonumber(snap.wallHp) or 0,
		tonumber(snap.wallMaxHp) or 0,
		tostring(snap.activeRaidState or "None")
	)
end

function Part3V05PanelHelper.FormatKingGS(snap: { [string]: any }): string
	local gs = snap.gearScore or {}
	return string.format(
		"Kral %s Lv.%d · GS: %d (Ordu %d / Sav %d / Kral %d)",
		tostring(snap.kingId or "King_Starter"),
		tonumber(snap.kingLevel) or 1,
		tonumber(gs.totalGS) or 0,
		tonumber(gs.armyPower) or 0,
		tonumber(gs.defensePower) or 0,
		tonumber(gs.kingPower) or 0
	)
end

function Part3V05PanelHelper.FormatWorldEvents(snap: { [string]: any }): string
	return string.format(
		"Hisar Sahibi: %s · Boss: %s (%d/%d HP)",
		tostring(snap.citadelOwnerUserId or "Yok"),
		tostring(snap.activeBossType or "Yok"),
		tonumber(snap.activeBossHp) or 0,
		tonumber(snap.activeBossMaxHp) or 0
	)
end

function Part3V05PanelHelper.FormatDungeon(snap: { [string]: any }): string
	return string.format(
		"Dungeon Kat %d/%d · Durum: %s · Sweep: %d/%d",
		tonumber(snap.highestFloor) or 0,
		tonumber(snap.totalFloors) or 10,
		tostring(snap.activeRunState or "Idle"),
		tonumber(snap.dailySweepsUsed) or 0,
		tonumber(snap.dailySweepLimit) or 5
	)
end

function Part3V05PanelHelper.FormatMarketWheel(snap: { [string]: any }): string
	return string.format(
		"Pazar Epoch #%d · Altın Pity %d · Kraliyet Pity %d · Aktif İksir: %d",
		tonumber(snap.priceEpoch) or 0,
		tonumber(snap.goldWheelPity) or 0,
		tonumber(snap.royalWheelPity) or 0,
		tonumber(snap.activeBuffCount) or 0
	)
end

function Part3V05PanelHelper.FormatProgressionMeta(snap: { [string]: any }): string
	return string.format(
		"Günlük Gün %d/7 · Anıt: %d · Başarım: %d",
		tonumber(snap.dailyStreakDay) or 0,
		tonumber(snap.monumentCount) or 0,
		tonumber(snap.achievementsClaimed) or 0
	)
end

function Part3V05PanelHelper.FormatArena(snap: { [string]: any }): string
	local a = snap.arenaStats or {}
	local d = snap.duelStats or {}
	return string.format(
		"Arena %dW/%dL · Düello %dW/%dL · Durum: %s",
		tonumber(a.arenaWins) or 0,
		tonumber(a.arenaLosses) or 0,
		tonumber(d.wins) or 0,
		tonumber(d.losses) or 0,
		tostring(snap.activeState or "Idle")
	)
end

return Part3V05PanelHelper
