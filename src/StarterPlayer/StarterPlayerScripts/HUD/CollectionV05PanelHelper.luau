-- StarterPlayer/StarterPlayerScripts/HUD/CollectionV05PanelHelper.luau
-- R8: Pure client-side ViewModel formatter for V0.5 6-Rarity 4-Stage Collection & Race HUD.
-- Zero require(), zero RemoteEvent listeners, zero loops, never modifies active v7 HUD.

local CollectionV05PanelHelper = {}

function CollectionV05PanelHelper.FormatHeader(snapshot: any): string
	if type(snapshot) ~= "table" then
		return "Koleksiyon: 0/0 · Irk: Race_Human"
	end
	return string.format(
		"Koleksiyon: %d/%d · Irk: %s · Kral: %s · Shard: %d",
		tonumber(snapshot.ownedCount) or 0,
		tonumber(snapshot.totalCount) or 0,
		tostring(snapshot.activeRaceId or "Race_Human"),
		tostring(snapshot.activeKingId or "King_Starter"),
		math.floor(tonumber(snapshot.shards) or 0)
	)
end

function CollectionV05PanelHelper.FormatItemRow(item: any): string
	if type(item) ~= "table" then
		return "Bilinmeyen Öğe"
	end
	local st = tonumber(item.stage) or 0
	local costStr = if item.nextShardCost ~= nil then string.format("Sonraki: %d Shard", item.nextShardCost) else "Maks. Çağ 4"
	return string.format("[%s] %s (%s) · Çağ %d/%d · %s", tostring(item.rarity or "?"), tostring(item.itemId or "?"), tostring(item.category or "?"), st, tonumber(item.maxStage) or 4, costStr)
end

return CollectionV05PanelHelper
