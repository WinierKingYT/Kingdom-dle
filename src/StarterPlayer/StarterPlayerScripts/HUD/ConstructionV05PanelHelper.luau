-- StarterPlayer/StarterPlayerScripts/HUD/ConstructionV05PanelHelper.luau
-- R6 (Task J): Pure client-side ViewModel formatter for target V0.5 Timed Construction HUD.
-- Displays ONLY server-authoritative values from ConstructionService.BuildConstructionHudSnapshot.
-- Zero require(), zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never modifies active v7 HUD.

local ConstructionV05PanelHelper = {}

function ConstructionV05PanelHelper.FormatSlotHeader(snapshot: any): string
	if type(snapshot) ~= "table" then
		return "İnşaat Slotları: 0/1"
	end
	local used = tonumber(snapshot.usedSlots) or 0
	local total = tonumber(snapshot.totalSlots) or 1
	return string.format("İnşaat Slotları: %d/%d", used, total)
end

function ConstructionV05PanelHelper.FormatJobRow(job: any): string
	if type(job) ~= "table" then
		return "Bilinmeyen İnşaat İşi"
	end
	local defId = tostring(job.definitionId or "?")
	local targetLv = tonumber(job.targetLevel) or 1
	local pct = math.floor((tonumber(job.progressPct) or 0) * 100 + 0.5)
	local remSec = math.ceil(tonumber(job.estimatedRemainingSeconds) or 0)
	local workers = tonumber(job.assignedWorkerCount) or 0
	local speed = tonumber(job.currentSpeed) or 0
	local boostPct = math.floor((tonumber(job.speedBoostPct) or 0) + 0.5)
	local status = tostring(job.status or "Queued")
	return string.format(
		"%s Lv.%d [%s] · %%%d · ~%d sn · İşçi:%d · Hız:%.2fx (+%%%d)",
		defId,
		targetLv,
		status,
		pct,
		remSec,
		workers,
		speed,
		boostPct
	)
end

function ConstructionV05PanelHelper.FormatOfflineCompleted(completedJobs: any): string
	if type(completedJobs) ~= "table" or #completedJobs == 0 then
		return "Çevrimdışı Tamamlanan İnşaat: Yok"
	end
	local parts = {}
	for _, cj in ipairs(completedJobs) do
		if type(cj) == "table" then
			table.insert(parts, string.format("%s Lv.%d", tostring(cj.definitionId or "?"), tonumber(cj.targetLevel) or 1))
		end
	end
	return "Çevrimdışı Tamamlanan: " .. table.concat(parts, ", ")
end

function ConstructionV05PanelHelper.FormatErrorBanner(reason: string?): string
	if type(reason) ~= "string" or reason == "" then
		return ""
	end
	return "İnşaat Hatası: " .. reason
end

return ConstructionV05PanelHelper
