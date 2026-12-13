-- StarterPlayer/StarterPlayerScripts/HUD/VillageV05PanelHelper.luau
-- R7 (Task L): Pure client-side ViewModel formatter for target V0.5 Village Expansion, NPC/Class Capacity,
-- Timed Training & Persistent Assignment HUD. Displays ONLY server-authoritative values.
-- Zero require(), zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never modifies active v7 HUD.

local VillageV05PanelHelper = {}

function VillageV05PanelHelper.FormatPlotSummary(snapshot: any): string
	if type(snapshot) ~= "table" then
		return "Köy Alanı: 12×12"
	end
	local sz = tonumber(snapshot.plotSize) or 12
	local nxt = snapshot.nextExpansion
	if type(nxt) ~= "table" or nxt.targetSize == nil then
		return string.format("Köy Alanı: %d×%d (Maksimum)", sz, sz)
	end
	local status = if nxt.allowed then "Genişletilebilir" else tostring(nxt.lockReason or "Kilitli")
	return string.format("Köy Alanı: %d×%d -> %d×%d (%s)", sz, sz, nxt.targetSize, nxt.targetSize, status)
end

function VillageV05PanelHelper.FormatCapacitySummary(snapshot: any): string
	if type(snapshot) ~= "table" or type(snapshot.capacities) ~= "table" then
		return "Bina: 0/0 · İşçi: 0/2"
	end
	local c = snapshot.capacities
	local parts = {
		string.format("Bina: %d/%d", tonumber(c.buildingCountUsed) or 0, tonumber(c.buildingCountCap) or 0),
		string.format("İşçi: %d(+%d)/%d", tonumber(c.workerLiving) or 0, tonumber(c.workerReservedTraining) or 0, tonumber(c.workerCap) or 2),
	}
	if type(c.soldiersByClass) == "table" then
		for _, cls in ipairs({ "Infantry", "Cavalry", "Archer", "Mage" }) do
			local sc = c.soldiersByClass[cls]
			if type(sc) == "table" and sc.unlocked then
				table.insert(parts, string.format("%s: %d(+%d)/%d", cls, tonumber(sc.living) or 0, tonumber(sc.reservedTraining) or 0, tonumber(sc.cap) or 0))
			end
		end
	end
	return table.concat(parts, " · ")
end

function VillageV05PanelHelper.FormatTrainingRow(job: any): string
	if type(job) ~= "table" then
		return "Eğitim İşi Yok"
	end
	return string.format(
		"%s (%s) · Kalan: %d sn",
		tostring(job.unitClass or "?"),
		tostring(job.variantId or "Standard"),
		math.ceil(tonumber(job.remainingSeconds) or 0)
	)
end

function VillageV05PanelHelper.FormatOvercapWarning(snapshot: any): string
	if type(snapshot) ~= "table" or type(snapshot.capacities) ~= "table" then
		return ""
	end
	local c = snapshot.capacities
	local warns = {}
	if c.workerOvercap == true then
		table.insert(warns, "İşçi kapasitesi aşıldı (mevcutlar korunur, yeni eğitim engelli)")
	end
	if type(c.soldiersByClass) == "table" then
		for _, cls in ipairs({ "Infantry", "Cavalry", "Archer", "Mage" }) do
			local sc = c.soldiersByClass[cls]
			if type(sc) == "table" and sc.overcap == true then
				table.insert(warns, cls .. " kapasitesi aşıldı (yeni eğitim engelli)")
			end
		end
	end
	return table.concat(warns, " | ")
end

return VillageV05PanelHelper
