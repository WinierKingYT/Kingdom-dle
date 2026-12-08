-- ServerScriptService/ServerModules/StatePayloadBuilder.luau
-- R2.0: Pure extraction of player state & leaderboard snapshot builders from Bootstrap.server.luau
-- Behavior-preserving: exact payload schema, camp/defense summaries, leaderboard sort order, and push cadence.

local Players = game:GetService("Players")

local StatePayloadBuilder = {}

function StatePayloadBuilder.Create(deps: {
	Config: any,
	remotes: { [string]: any },
	services: { [string]: any },
})
	local Config = deps.Config
	local stateUpdatedEvent = deps.remotes.StateUpdated :: RemoteEvent
	local leaderboardUpdatedEvent = deps.remotes.LeaderboardUpdated :: RemoteEvent
	local S = deps.services

	local PlotService = S.PlotService
	local EconomyService = S.EconomyService
	local BuildingService = S.BuildingService
	local UnitService = S.UnitService
	local PlayerStateService = S.PlayerStateService
	local CombatService = S.CombatService
	local RNGService = S.RNGService
	local KingService = S.KingService
	local ResourceService = S.ResourceService
	local SkillService = S.SkillService
	local ModifierService = S.ModifierService
	local PassiveIncomeService = S.PassiveIncomeService
	local WorldSessionService = S.WorldSessionService
	local MergeService = S.MergeService
	local EncounterService = S.EncounterService
	local TradeService = S.TradeService
	local ProductionService = S.ProductionService
	local SocialService = S.SocialService
	local TerritoryService = S.TerritoryService
	local DuelService = S.DuelService
	local WorldBossService = S.WorldBossService

	local function buildStatePayload(player: Player, offlineGain: any?)
		local loadStatus, loadErr = PlayerStateService.GetLoadStatus(player)
		local sessionActive = PlayerStateService.IsSessionActive(player)
		local myPlot = PlotService.GetPlotForPlayer(player)
		local workers, pending = UnitService.GetWorkersSummary(player)
		local age = PlayerStateService.GetAge(player)
		local ageDef = Config.AGES[age] or Config.AGES[1]
		local combat = CombatService.GetSummary(player)
		local kingSummary = KingService.GetSummary(player)
		local playerLv = PlayerStateService.GetPlayerLevel(player)
		local playerXp = PlayerStateService.GetPlayerXP(player)
		local nextLvXp = PlayerStateService.GetXpRequiredForNextLevel(playerLv)
		local lvBonusPct = math.round(ModifierService.GetPlayerLevelBonus(player) * 1000) / 10
		local campList = {}
		for _, c in ipairs(BuildingService.GetPlayerCamps(player)) do
			local def = Config.BUILDINGS[c.definitionId]
			local nearCount, nearRem = 0, 0
			if not c.pendingPlacement then
				nearCount, nearRem = ResourceService.GetRegionAreaStats(c.regionId, c.resourceType, c.worldPos, c.searchRadius)
			end
			local gSum = CombatService.GetCampGuardSummary(player, c.id)
			local nearbyTowers = if not c.pendingPlacement
				then BuildingService.GetNearbyOwnTowersCount(player, c.regionId, c.worldPos, 42)
				else 0
			local pauseReason: string? = nil
			if c.pendingPlacement then
				pauseReason = "Yerleşim bekleniyor"
			elseif not c.active then
				pauseReason = "Oyuncu tarafından durduruldu"
			elseif BuildingService.IsCampProductionBlockedByThreat(c) then
				pauseReason = if c.threatState == "Recovering" then "Toparlanıyor" else "Düşman tehdidi"
			end
			local cvDef = c.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[c.buildingVariantId]
			table.insert(campList, {
				id = c.id,
				definitionId = c.definitionId,
				buildingVariantId = c.buildingVariantId,
				variantName = if cvDef then (cvDef.displayName or cvDef.name) else nil,
				name = if cvDef and c.buildingVariantId ~= "StandardLumberCamp" and c.buildingVariantId ~= "StandardMiningCamp"
					then (cvDef.displayName or (def and def.name) or c.definitionId)
					else (def and def.name or c.definitionId),
				level = c.level,
				regionId = c.regionId,
				resourceType = c.resourceType,
				active = c.active,
				threatState = c.threatState or "Safe",
				productionBlockedByThreat = BuildingService.IsCampProductionBlockedByThreat(c),
				productionPauseReason = pauseReason,
				nearbyTowers = nearbyTowers,
				pendingPlacement = c.pendingPlacement == true,
				workerCount = UnitService.GetCampWorkerCount(player, c.id),
				workerCapacity = c.workerCapacity,
				guardCount = gSum.guardCount,
				guardCapacity = gSum.guardCapacity,
				autoDefenseActive = gSum.autoDefenseActive,
				guardStatusText = gSum.guardStatusText,
				nearbyNodes = nearCount,
				nearbyRemaining = nearRem,
				worldPos = c.worldPos,
			})
		end
		local defenseList = {}
		for _, d in ipairs(BuildingService.GetPlayerDefenses(player)) do
			local def = Config.BUILDINGS[d.definitionId]
			local tvDef = d.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[d.buildingVariantId]
			local tStats = ModifierService.GetTowerEffectiveStats(player, d.definitionId, d.buildingVariantId)
			table.insert(defenseList, {
				id = d.id,
				definitionId = d.definitionId,
				buildingVariantId = d.buildingVariantId,
				variantName = if tvDef then (tvDef.displayName or tvDef.name) else nil,
				name = if tvDef and d.buildingVariantId ~= "StandardArcherTower" and d.buildingVariantId ~= "StandardMageTower"
					then (tvDef.displayName or (def and def.name) or d.definitionId)
					else (def and def.name or d.definitionId),
				level = d.level,
				regionId = d.regionId,
				worldPos = d.worldPos,
				pendingPlacement = d.pendingPlacement == true,
				damage = tStats.damage,
				range = tStats.range,
				attackInterval = tStats.attackInterval,
				splashRadius = tStats.splashRadius,
				maxTargets = tStats.maxTargets,
			})
		end
		return {
			sessionBlocked = not sessionActive,
			loadStatus = loadStatus,
			sessionError = loadErr,
			resources = EconomyService.GetResources(player),
			passiveGold = PassiveIncomeService.GetRateSummary(player),
			buildingDetails = BuildingService.GetBuildingDetails(player),
			popUsed = UnitService.GetPopulationUsed(player),
			popCap = BuildingService.GetPopulationCapacity(player),
			age = age,
			ageName = ageDef.name,
			nextAge = PlayerStateService.EvaluateNextAge(player),
			workers = workers,
			camps = campList,
			defenses = defenseList,
			skills = SkillService.GetSummary(player),
			buildingCounts = {
				House = BuildingService.GetBuildingCount(player, "House"),
				HouseCap = BuildingService.GetBuildingLimit(player, "House") or 3,
				Barracks = BuildingService.GetBuildingCount(player, "Barracks"),
				BarracksCap = BuildingService.GetBuildingLimit(player, "Barracks") or 1,
				Stable = BuildingService.GetBuildingCount(player, "Stable"),
				StableCap = BuildingService.GetBuildingLimit(player, "Stable") or 1,
				ArcheryRange = BuildingService.GetBuildingCount(player, "ArcheryRange"),
				ArcheryRangeCap = BuildingService.GetBuildingLimit(player, "ArcheryRange") or 1,
				MageAcademy = BuildingService.GetBuildingCount(player, "MageAcademy"),
				MageAcademyCap = BuildingService.GetBuildingLimit(player, "MageAcademy") or 1,
				Market = BuildingService.GetBuildingCount(player, "Market"),
				MarketCap = BuildingService.GetBuildingLimit(player, "Market") or 1,
				IronSmelter = BuildingService.GetBuildingCount(player, "IronSmelter"),
				IronSmelterCap = BuildingService.GetBuildingLimit(player, "IronSmelter") or 2,
				ArcherTower = BuildingService.GetBuildingCount(player, "ArcherTower"),
				ArcherTowerCap = ModifierService.GetTowerCapacity(player, "ArcherTower"),
				MageTower = BuildingService.GetBuildingCount(player, "MageTower"),
				MageTowerCap = ModifierService.GetTowerCapacity(player, "MageTower"),
			},
			pendingRecruits = pending,
			hasBarracks = BuildingService.HasBuilding(player, "Barracks"),
			combat = combat,
			king = kingSummary,
			progression = {
				playerLevel = playerLv,
				playerXP = playerXp,
				nextLevelXP = nextLvXp,
				maxLevel = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50,
				levelBonusPct = lvBonusPct,
				highestTowerFloor = PlayerStateService.GetHighestTowerFloor(player),
			},
			rng = RNGService.GetSummary(player),
			persistentProfile = PlayerStateService.GetPersistentProfile(player),
			worldSession = WorldSessionService.GetSummary(player),
			merge = MergeService.GetSummary(player),
			encounter = EncounterService.GetSummary(player),
			trade = TradeService.GetSummary(player),
			production = ProductionService.GetSummary(player),
			social = SocialService.GetSummary(player),
			territories = TerritoryService.GetSummary(player),
			duel = DuelService.GetSummary(player),
			worldBoss = WorldBossService.GetSummary(player),
			plotId = myPlot and myPlot.plotId or nil,
			occupiedCells = myPlot and myPlot.occupiedCells or {},
			offlineGain = offlineGain,
		}
	end

	local function buildLeaderboardPayload()
		local rows = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local plot = PlotService.GetPlotForPlayer(p)
			if not plot then
				continue
			end
			local workers = UnitService.GetWorkersSummary(p)
			local prodRate = 0
			for _, w in ipairs(workers) do
				if w.resourceType and Config.OFFLINE.RATES_PER_MIN[w.resourceType] then
					prodRate += Config.OFFLINE.RATES_PER_MIN[w.resourceType]
				end
			end
			local age = PlayerStateService.GetAge(p)
			local ageDef = Config.AGES[age] or Config.AGES[1]
			local combat = CombatService.GetSummary(p)
			table.insert(rows, {
				userId = p.UserId,
				displayName = p.DisplayName,
				plotId = plot.plotId,
				origin = plot.origin,
				age = age,
				ageName = ageDef.name,
				popUsed = UnitService.GetPopulationUsed(p),
				popCap = BuildingService.GetPopulationCapacity(p),
				soldierCount = combat.soldierCount,
				campConquered = combat.campConquered,
				prodPerMin = prodRate,
			})
		end
		table.sort(rows, function(a, b)
			if a.age ~= b.age then return a.age > b.age end
			if a.popUsed ~= b.popUsed then return a.popUsed > b.popUsed end
			return a.prodPerMin > b.prodPerMin
		end)
		return rows
	end

	local function broadcastLeaderboard()
		leaderboardUpdatedEvent:FireAllClients(buildLeaderboardPayload())
	end

	local function pushState(player: Player, offlineGain: any?)
		if typeof(player) == "Instance" and player:IsA("Player") then
			stateUpdatedEvent:FireClient(player, buildStatePayload(player, offlineGain))
		end
		broadcastLeaderboard()
	end

	return {
		BuildStatePayload = buildStatePayload,
		BuildLeaderboardPayload = buildLeaderboardPayload,
		BroadcastLeaderboard = broadcastLeaderboard,
		PushState = pushState,
	}
end

return StatePayloadBuilder
