-- StarterPlayer/StarterPlayerScripts/HUD/ProgressionV05PanelHelper.luau
-- R4 (Task G): Pure client-side ViewModel formatter for target V0.5 Keep progression & Persistent Merge HUD.
-- Displays ONLY server-authoritative values produced by KingdomMergeService.BuildProgressionHudSnapshot.
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never modifies active v7 HUDController UI.

local ProgressionV05PanelHelper = {}

function ProgressionV05PanelHelper.FormatKeepHeader(snapshot: any): string
	if type(snapshot) ~= "table" then
		return "Kale Lv.1/5 · Merge 0"
	end
	local kLv = tonumber(snapshot.keepLevel) or 1
	local kCap = tonumber(snapshot.keepLevelCap) or 5
	local mCnt = tonumber(snapshot.mergeCount) or 0
	return string.format("Kale Lv.%d/%d · Merge %d", kLv, kCap, mCnt)
end

function ProgressionV05PanelHelper.FormatNextKeepUpgrade(snapshot: any): string
	if type(snapshot) ~= "table" or type(snapshot.nextKeepUpgrade) ~= "table" then
		return "Kale yükseltme verisi yok"
	end
	local up = snapshot.nextKeepUpgrade
	if not up.targetLevel then
		return tostring(up.lockReason or "Kale tavanına ulaşıldı")
	end
	local parts = {}
	if type(up.cost) == "table" then
		for _, resId in ipairs({ "Wood", "Stone", "Food", "Gold", "Iron" }) do
			local amt = up.cost[resId]
			if type(amt) == "number" and amt > 0 then
				table.insert(parts, string.format("%s:%d", resId, amt))
			end
		end
	end
	local costStr = if #parts > 0 then table.concat(parts, " ") else "Ücretsiz"
	local statusStr = if up.canUpgrade then "Hazır" else tostring(up.lockReason or "Kilitli")
	return string.format("Kale Lv.%d (%s) — %s", up.targetLevel, costStr, statusStr)
end

function ProgressionV05PanelHelper.FormatMergeSummary(snapshot: any): {
	title: string,
	costText: string,
	statusText: string,
	canConfirmMerge: boolean,
	preservedCount: number,
	resetCount: number,
	protectionText: string,
}
	local mp = if type(snapshot) == "table" and type(snapshot.mergePreview) == "table" then snapshot.mergePreview else {}
	local prot = if type(snapshot) == "table" and type(snapshot.mergeProtection) == "table" then snapshot.mergeProtection else {}
	local title = if mp.targetMerge ~= nil
		then string.format("Merge %d -> Merge %d (Yeni Kale Tavanı: Lv.%d)", tonumber(mp.currentMerge) or 0, mp.targetMerge, tonumber(mp.nextKeepLevelCap) or 0)
		else string.format("Maksimum Merge (%d)", tonumber(mp.currentMerge) or 3)
	local costText = if mp.targetMerge ~= nil
		then string.format("Bedel: %d Altın (Mevcut: %d)%s", tonumber(mp.goldCost) or 0, math.floor(tonumber(mp.currentGold) or 0), if mp.provisionalBalance then " [Geçici U01]" else "")
		else "—"
	local statusText = if mp.canMerge then "Onay için hazır (Açık onay gerekli)" else tostring(mp.lockReason or "Gereksinimler eksik")
	local protText = if prot.active
		then string.format("Merge Koruması Aktif: %d sn", math.ceil(tonumber(prot.remainingSeconds) or 0))
		else "Merge Koruması Yok"
	return {
		title = title,
		costText = costText,
		statusText = statusText,
		canConfirmMerge = mp.canMerge == true,
		preservedCount = if type(mp.preservedSections) == "table" then #mp.preservedSections else 0,
		resetCount = if type(mp.resetSections) == "table" then #mp.resetSections else 0,
		protectionText = protText,
	}
end

return ProgressionV05PanelHelper
