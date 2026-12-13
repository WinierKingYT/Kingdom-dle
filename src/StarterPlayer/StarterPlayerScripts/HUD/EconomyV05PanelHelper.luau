-- StarterPlayer/StarterPlayerScripts/HUD/EconomyV05PanelHelper.luau
-- R5 (Task I): Pure client-side ViewModel formatter for target V0.5 6-Resource Economy, Storage, Pending Rewards,
-- Food Penalty & Offline Gain summary. Displays ONLY server-authoritative values from EconomyLedgerService.
-- Zero require(), zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never modifies active v7 HUD.

local EconomyV05PanelHelper = {}

function EconomyV05PanelHelper.FormatResourceRow(entry: any): string
	if type(entry) ~= "table" then
		return "Kaynak: 0/0 (%0)"
	end
	local resId = tostring(entry.resourceId or "?")
	local bal = math.floor(tonumber(entry.balance) or 0)
	local cap = math.floor(tonumber(entry.capacity) or 0)
	local pct = math.floor((tonumber(entry.fillRatio) or 0) * 100 + 0.5)
	local rate = tonumber(entry.ratePerMin) or 0
	local overflow = math.floor(tonumber(entry.lastOverflowLost) or 0)
	local lockedTag = if entry.accessible == false then " [Kilitli]" else ""
	local overflowTag = if overflow > 0 then string.format(" · Taşan Kayıp: -%d", overflow) else ""
	return string.format("%s: %d/%d (%%%d) · %.1f/dk%s%s", resId, bal, cap, pct, rate, overflowTag, lockedTag)
end

function EconomyV05PanelHelper.FormatPendingSummary(snapshot: any): string
	if type(snapshot) ~= "table" or type(snapshot.pendingRewards) ~= "table" then
		return "Bekleyen Ödül: 0/50 · Ücretli Hak: 0"
	end
	local pr = snapshot.pendingRewards
	local normalCount = tonumber(pr.normalQuotaUsed) or 0
	local normalQuota = tonumber(pr.normalQuotaCap) or 50
	local paidCount = tonumber(pr.paidCount) or 0
	local migCount = tonumber(pr.migrationCompCount) or 0
	return string.format(
		"Bekleyen Ödül: %d/%d (Kısmi teslim destekli) · Migrasyon: %d · Ücretli Hak: %d",
		normalCount,
		normalQuota,
		migCount,
		paidCount
	)
end

function EconomyV05PanelHelper.FormatFoodBanner(snapshot: any): string
	if type(snapshot) ~= "table" or type(snapshot.foodStatus) ~= "table" then
		return "Gıda Durumu: Normal (1.00x)"
	end
	local fs = snapshot.foodStatus
	if fs.isStarving == true then
		return string.format(
			"Gıda Sıfır: İşçi hızı %.2fx (Gıda üretimi muaf: %.2fx)",
			tonumber(fs.nonFoodSpeedMult) or 0.75,
			tonumber(fs.foodSpeedMult) or 1.00
		)
	end
	return string.format("Gıda Durumu: Normal (%.2fx)", tonumber(fs.nonFoodSpeedMult) or 1.00)
end

function EconomyV05PanelHelper.FormatOfflineSummary(offlineResult: any): string
	if type(offlineResult) ~= "table" then
		return "Çevrimdışı Kazanç: Yok"
	end
	local sec = math.floor(tonumber(offlineResult.elapsedSeconds) or 0)
	local effPct = math.floor((tonumber(offlineResult.efficiency) or 0.5) * 100 + 0.5)
	local parts = {}
	if type(offlineResult.accepted) == "table" then
		for _, resId in ipairs({ "Wood", "Stone", "Food", "Gold", "Iron" }) do
			local amt = math.floor(tonumber(offlineResult.accepted[resId]) or 0)
			if amt > 0 then
				table.insert(parts, string.format("+%d %s", amt, resId))
			end
		end
	end
	local gainStr = if #parts > 0 then table.concat(parts, ", ") else "0 kazanç"
	return string.format("Çevrimdışı (%d sn · %%%d verim): %s", sec, effPct, gainStr)
end

return EconomyV05PanelHelper
