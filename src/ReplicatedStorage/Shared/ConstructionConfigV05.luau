-- ReplicatedStorage/Shared/ConstructionConfigV05.luau
-- R6 (Tasks A–H, J): Versioned, provisional V0.5 Timed Construction, Worker Acceleration & Offline Config.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 Config.
-- CRITICAL: U06/U07 numerical curves below are PROVISIONAL_UNAPPROVED = true and ENABLED_IN_PRODUCTION = false.

local ConstructionConfigV05 = {}

ConstructionConfigV05.CONFIG_VERSION = "V0.5-R6-PROVISIONAL-U06-U07"
ConstructionConfigV05.PROVISIONAL_UNAPPROVED = true
ConstructionConfigV05.ENABLED_IN_PRODUCTION = false

-- Task A: Canonical construction job lifecycle statuses & types
ConstructionConfigV05.JOB_STATUSES = {
	Queued = "Queued",
	Building = "Building",
	Completed = "Completed",
	Cancelled = "Cancelled",
	Recoverable = "Recoverable",
}

ConstructionConfigV05.JOB_TYPES = {
	NewBuilding = "NewBuilding",
	BuildingUpgrade = "BuildingUpgrade",
	KeepUpgrade = "KeepUpgrade",
	WallUpgrade = "WallUpgrade", -- R13 integration hook
	PlotExpansion = "PlotExpansion", -- R7 integration hook
}

-- Provisional U07 construction speed, worker diminishing returns, slots & refund parameters
ConstructionConfigV05.ZERO_WORKER_PROGRESS_ENABLED = true
ConstructionConfigV05.ZERO_WORKER_BASE_SPEED = 0.25 -- prevents 0-resource / pathfinding softlock
ConstructionConfigV05.WORKER_SPEED_CURVE = { 1.00, 1.55, 1.95, 2.25, 2.50 } -- 1..5 valid assigned workers
ConstructionConfigV05.MAX_CONSTRUCTION_SPEED = 3.00

ConstructionConfigV05.SLOTS_BY_MERGE = {
	[0] = 1,
	[1] = 2,
	[2] = 2,
	[3] = 3,
}
ConstructionConfigV05.MAX_PAID_EXTRA_SLOTS = 2 -- Future entitlement contract only (sales DISABLED)
ConstructionConfigV05.CANCEL_REFUND_RATIO = 0.50 -- Provisional U07 server-authoritative refund ratio
ConstructionConfigV05.ACTIVE_CONSTRUCTION_MOVE_DEMOLISH_POLICY = "BlockWhileActiveConstruction"

-- Provisional U06 offline construction settings
ConstructionConfigV05.OFFLINE_CONSTRUCTION_POLICY = "FixedPreCompletionSnapshot"
ConstructionConfigV05.OFFLINE_CONSTRUCTION_EFFICIENCY = 1.00

-- Provisional U07 building footprints, base costs & base work seconds (aligned with R5 storage caps)
ConstructionConfigV05.BUILDINGS = {
	Keep = { footprintW = 2, footprintH = 2, baseWorkSeconds = 30, baseCost = { Wood = 120, Stone = 90, Food = 80, Gold = 60 }, immutable = true },
	House = { footprintW = 2, footprintH = 2, baseWorkSeconds = 20, baseCost = { Wood = 60, Stone = 40 } },
	Barracks = { footprintW = 2, footprintH = 2, baseWorkSeconds = 30, baseCost = { Wood = 90, Stone = 70, Gold = 30 } },
	Farm = { footprintW = 2, footprintH = 2, baseWorkSeconds = 20, baseCost = { Wood = 50, Stone = 30 } },
	LumberYard = { footprintW = 2, footprintH = 2, baseWorkSeconds = 20, baseCost = { Wood = 40, Stone = 40 } },
	Quarry = { footprintW = 2, footprintH = 2, baseWorkSeconds = 25, baseCost = { Wood = 60, Stone = 30 } },
	Stable = { footprintW = 2, footprintH = 2, baseWorkSeconds = 40, baseCost = { Wood = 120, Stone = 90, Gold = 60 } },
	IronMine = { footprintW = 2, footprintH = 2, baseWorkSeconds = 40, baseCost = { Wood = 100, Stone = 100, Gold = 50 } },
	ArcheryRange = { footprintW = 2, footprintH = 2, baseWorkSeconds = 45, baseCost = { Wood = 140, Stone = 100, Gold = 80 } },
	ArcherTower = { footprintW = 1, footprintH = 1, baseWorkSeconds = 35, baseCost = { Wood = 100, Stone = 80, Gold = 40 } },
	MageAcademy = { footprintW = 2, footprintH = 2, baseWorkSeconds = 55, baseCost = { Wood = 180, Stone = 140, Gold = 120, Iron = 25 } },
	MageTower = { footprintW = 1, footprintH = 1, baseWorkSeconds = 45, baseCost = { Wood = 120, Stone = 100, Gold = 80, Iron = 15 } },
	WoodStorage = { footprintW = 2, footprintH = 2, baseWorkSeconds = 25, baseCost = { Wood = 80, Stone = 60, Gold = 40 } },
	StoneStorage = { footprintW = 2, footprintH = 2, baseWorkSeconds = 25, baseCost = { Wood = 80, Stone = 60, Gold = 40 } },
	FoodStorage = { footprintW = 2, footprintH = 2, baseWorkSeconds = 25, baseCost = { Wood = 80, Stone = 60, Gold = 40 } },
	GoldVault = { footprintW = 2, footprintH = 2, baseWorkSeconds = 30, baseCost = { Wood = 80, Stone = 60, Gold = 40 } },
	IronVault = { footprintW = 2, footprintH = 2, baseWorkSeconds = 30, baseCost = { Wood = 80, Stone = 60, Gold = 40 } },
}

function ConstructionConfigV05.GetBuildingCost(defId: string, targetLevel: number, progCfg: any?): { [string]: number }?
	local lv = math.max(1, math.floor(tonumber(targetLevel) or 1))
	if defId == "Keep" and type(progCfg) == "table" and type(progCfg.KEEP_LEVELS) == "table" and type(progCfg.KEEP_LEVELS[lv]) == "table" then
		local out = {}
		for k, v in pairs(progCfg.KEEP_LEVELS[lv].cost or {}) do
			out[k] = v
		end
		return out
	end
	local def = ConstructionConfigV05.BUILDINGS[defId]
	if type(def) ~= "table" or type(def.baseCost) ~= "table" then
		return nil
	end
	local mult = math.pow(1.15, lv - 1)
	local out: { [string]: number } = {}
	for resId, baseAmt in pairs(def.baseCost) do
		out[resId] = math.floor(baseAmt * mult)
	end
	return out
end

function ConstructionConfigV05.GetBuildingWorkSeconds(defId: string, targetLevel: number, progCfg: any?): number
	local lv = math.max(1, math.floor(tonumber(targetLevel) or 1))
	if defId == "Keep" and type(progCfg) == "table" and type(progCfg.KEEP_LEVELS) == "table" and type(progCfg.KEEP_LEVELS[lv]) == "table" then
		return tonumber(progCfg.KEEP_LEVELS[lv].baseWorkSeconds) or 30
	end
	local def = ConstructionConfigV05.BUILDINGS[defId]
	local base = if type(def) == "table" then (tonumber(def.baseWorkSeconds) or 20) else 20
	return math.floor(base * math.pow(1.15, lv - 1) + 0.5)
end

-- Protected center main road lane (gx == 0, gz from 2 to +halfPlot) that buildings cannot block
function ConstructionConfigV05.GetProtectedRoadCells(plotSize: number): { [string]: boolean }
	local half = math.floor(math.max(12, math.floor(tonumber(plotSize) or 12)) / 2)
	local cells: { [string]: boolean } = {}
	for gz = 2, half - 1 do
		cells["0," .. tostring(gz)] = true
	end
	return cells
end

return ConstructionConfigV05
