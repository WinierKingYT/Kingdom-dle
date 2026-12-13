--!strict
-- WorldArmyV05PanelHelper.luau
-- R9-R12 pure HUD snapshot formatter (isolated; 0 require(), 0 Remote bindings,
-- 0 runtime loops). Does not modify active v7 HUDController.

local WorldArmyV05PanelHelper = {}

function WorldArmyV05PanelHelper.FormatModifierBreakdown(snapshot: { [string]: any }): { [string]: any }
	local contextName = tostring(snapshot.context or "Unknown")
	local statName = tostring(snapshot.stat or "Unknown")
	local finalVal = tonumber(snapshot.finalValue) or 0
	return {
		header = contextName .. " · " .. statName,
		valueText = string.format("%.2f", finalVal),
		permanentBonusPct = math.floor(((tonumber(snapshot.permanentBonus) or 0) * 100) + 0.5),
		tempBonusPct = math.floor(((tonumber(snapshot.tempBonus) or 0) * 100) + 0.5),
		paidBonusPct = math.floor(((tonumber(snapshot.paidBonus) or 0) * 100) + 0.5),
		capped = snapshot.wasCapped == true,
	}
end

function WorldArmyV05PanelHelper.FormatWorldSummary(snapshot: { [string]: any }): { [string]: any }
	local explored = tonumber(snapshot.exploredChunks) or 0
	local total = tonumber(snapshot.totalChunks) or 81
	local active = tonumber(snapshot.activeVisionChunks) or 0
	return {
		worldRunId = tostring(snapshot.worldRunId or ""),
		explorationText = string.format("%d/%d Explored (%d Active)", explored, total, active),
		navVersionText = "Nav v" .. tostring(snapshot.navigationVersion or 1),
		refreshEpoch = tonumber(snapshot.refreshEpoch) or 0,
	}
end

function WorldArmyV05PanelHelper.FormatTerritorySummary(snapshot: { [string]: any }): { [string]: any }
	return {
		ownedText = tostring(snapshot.ownedCount or 0) .. " Territories",
		structuresText = tostring(snapshot.externalStructureCount or 0) .. " External Structures",
		forwardCapText = "+" .. tostring(snapshot.forwardBarracksCapBonus or 0) .. " Soldier Cap",
		pvpStatus = snapshot.pvpAttackAllowed and "PvP Enabled" or "PvE Protected",
	}
end

function WorldArmyV05PanelHelper.FormatArmySummary(snapshot: { [string]: any }): { [string]: any }
	local lines = {}
	if type(snapshot.groups) == "table" then
		for _, g in ipairs(snapshot.groups) do
			table.insert(
				lines,
				string.format("%s [%s] %d units (%s)", tostring(g.groupId), tostring(g.formation), tonumber(g.unitCount) or 0, tostring(g.activeCommand))
			)
		end
	end
	return {
		groupCount = tonumber(snapshot.groupCount) or 0,
		groupLines = lines,
	}
end

return WorldArmyV05PanelHelper
