-- ServerScriptService/ServerModules/RemoteRegistry.luau
-- R2.0: Pure extraction of ReplicatedStorage/Remotes creation and shared Remote validation helpers from Bootstrap.server.luau
-- Behavior-preserving: exact 65 Remote names/types, rate-limit buckets, finite-number checks, and session guard.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteRegistry = {}

local remoteRateLimits: { [number]: { [string]: number } } = {}

local function getOrCreateRemotesFolder(): Folder
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotesFolder then
		remotesFolder = Instance.new("Folder")
		remotesFolder.Name = "Remotes"
		remotesFolder.Parent = ReplicatedStorage
	end
	return remotesFolder :: Folder
end

function RemoteRegistry.CreateAll(): { [string]: any }
	local remotesFolder = getOrCreateRemotesFolder()

	local function ensureRemote(className: string, name: string)
		local existing = remotesFolder:FindFirstChild(name)
		if existing then
			return existing
		end
		local inst = Instance.new(className)
		inst.Name = name
		inst.Parent = remotesFolder
		return inst
	end

	return {
		PlotAssigned = ensureRemote("RemoteEvent", "PlotAssigned") :: RemoteEvent,
		StateUpdated = ensureRemote("RemoteEvent", "StateUpdated") :: RemoteEvent,
		RequestPlotInfo = ensureRemote("RemoteFunction", "RequestPlotInfo") :: RemoteFunction,
		RequestState = ensureRemote("RemoteFunction", "RequestState") :: RemoteFunction,
		PlaceBuilding = ensureRemote("RemoteFunction", "PlaceBuilding") :: RemoteFunction,
		AssignWorker = ensureRemote("RemoteFunction", "AssignWorker") :: RemoteFunction,
		RecruitWorker = ensureRemote("RemoteFunction", "RecruitWorker") :: RemoteFunction,
		AdvanceAge = ensureRemote("RemoteFunction", "AdvanceAge") :: RemoteFunction,
		TrainSoldier = ensureRemote("RemoteFunction", "TrainSoldier") :: RemoteFunction,
		AttackCamp = ensureRemote("RemoteFunction", "AttackCamp") :: RemoteFunction,
		UpgradeBuilding = ensureRemote("RemoteFunction", "UpgradeBuilding") :: RemoteFunction,
		IssueUnitCommand = ensureRemote("RemoteFunction", "IssueUnitCommand") :: RemoteFunction,
		SimpleWorkerAdjust = ensureRemote("RemoteFunction", "SimpleWorkerAdjust") :: RemoteFunction,
		SimpleAutoBalance = ensureRemote("RemoteFunction", "SimpleAutoBalance") :: RemoteFunction,
		RollKeepVariant = ensureRemote("RemoteFunction", "RollKeepVariant") :: RemoteFunction,
		RollTable = ensureRemote("RemoteFunction", "RollTable") :: RemoteFunction,
		EquipKeepVariant = ensureRemote("RemoteFunction", "EquipKeepVariant") :: RemoteFunction,
		EquipKing = ensureRemote("RemoteFunction", "EquipKing") :: RemoteFunction,
		UnlockVariantWithShards = ensureRemote("RemoteFunction", "UnlockVariantWithShards") :: RemoteFunction,
		RollEquipment = ensureRemote("RemoteFunction", "RollEquipment") :: RemoteFunction,
		EquipItem = ensureRemote("RemoteFunction", "EquipItem") :: RemoteFunction,
		KingMoveInput = ensureRemote("RemoteEvent", "KingMoveInput") :: RemoteEvent,
		KingGather = ensureRemote("RemoteFunction", "KingGather") :: RemoteFunction,
		KingAttack = ensureRemote("RemoteFunction", "KingAttack") :: RemoteFunction,
		KingUseAbility = ensureRemote("RemoteFunction", "KingUseAbility") :: RemoteFunction,
		StartEncounter = ensureRemote("RemoteFunction", "StartEncounter") :: RemoteFunction,
		AdvanceEncounterStage = ensureRemote("RemoteFunction", "AdvanceEncounterStage") :: RemoteFunction,
		LeaveEncounter = ensureRemote("RemoteFunction", "LeaveEncounter") :: RemoteFunction,
		RequestEncounterState = ensureRemote("RemoteFunction", "RequestEncounterState") :: RemoteFunction,
		ExecuteTrade = ensureRemote("RemoteFunction", "ExecuteTrade") :: RemoteFunction,
		StartProductionJob = ensureRemote("RemoteFunction", "StartProductionJob") :: RemoteFunction,
		PauseProductionJob = ensureRemote("RemoteFunction", "PauseProductionJob") :: RemoteFunction,
		ResumeProductionJob = ensureRemote("RemoteFunction", "ResumeProductionJob") :: RemoteFunction,
		RequestSocialSummary = ensureRemote("RemoteFunction", "RequestSocialSummary") :: RemoteFunction,
		SendDuelInvite = ensureRemote("RemoteFunction", "SendDuelInvite") :: RemoteFunction,
		RespondDuelInvite = ensureRemote("RemoteFunction", "RespondDuelInvite") :: RemoteFunction,
		RequestTerritories = ensureRemote("RemoteFunction", "RequestTerritories") :: RemoteFunction,
		SendSoldiersToTerritory = ensureRemote("RemoteFunction", "SendSoldiersToTerritory") :: RemoteFunction,
		AssignTerritoryGuard = ensureRemote("RemoteFunction", "AssignTerritoryGuard") :: RemoteFunction,
		RecallTerritoryGuards = ensureRemote("RemoteFunction", "RecallTerritoryGuards") :: RemoteFunction,
		SelectDuelArmy = ensureRemote("RemoteFunction", "SelectDuelArmy") :: RemoteFunction,
		ForfeitDuel = ensureRemote("RemoteFunction", "ForfeitDuel") :: RemoteFunction,
		IssueDuelCommand = ensureRemote("RemoteFunction", "IssueDuelCommand") :: RemoteFunction,
		RequestWorldBoss = ensureRemote("RemoteFunction", "RequestWorldBoss") :: RemoteFunction,
		SendSoldiersToWorldBoss = ensureRemote("RemoteFunction", "SendSoldiersToWorldBoss") :: RemoteFunction,
		PlaceWorldCamp = ensureRemote("RemoteFunction", "PlaceWorldCamp") :: RemoteFunction,
		RelocatePendingCamp = ensureRemote("RemoteFunction", "RelocatePendingCamp") :: RemoteFunction,
		PlaceDefenseStructure = ensureRemote("RemoteFunction", "PlaceDefenseStructure") :: RemoteFunction,
		RelocatePendingDefense = ensureRemote("RemoteFunction", "RelocatePendingDefense") :: RemoteFunction,
		TowerShot = ensureRemote("RemoteEvent", "TowerShot") :: RemoteEvent,
		CampAdjustWorker = ensureRemote("RemoteFunction", "CampAdjustWorker") :: RemoteFunction,
		CampAdjustGuard = ensureRemote("RemoteFunction", "CampAdjustGuard") :: RemoteFunction,
		AssignGuardsToCamp = ensureRemote("RemoteFunction", "AssignGuardsToCamp") :: RemoteFunction,
		ToggleCampActive = ensureRemote("RemoteFunction", "ToggleCampActive") :: RemoteFunction,
		UpgradeSkill = ensureRemote("RemoteFunction", "UpgradeSkill") :: RemoteFunction,
		RequestLeaderboard = ensureRemote("RemoteFunction", "RequestLeaderboard") :: RemoteFunction,
		LeaderboardUpdated = ensureRemote("RemoteEvent", "LeaderboardUpdated") :: RemoteEvent,
		RequestWorldSession = ensureRemote("RemoteFunction", "RequestWorldSession") :: RemoteFunction,
		RequestNewWorld = ensureRemote("RemoteFunction", "RequestNewWorld") :: RemoteFunction,
		RequestMergeSummary = ensureRemote("RemoteFunction", "RequestMergeSummary") :: RemoteFunction,
		RequestMerge = ensureRemote("RemoteFunction", "RequestMerge") :: RemoteFunction,
		DemolishBuilding = ensureRemote("RemoteFunction", "DemolishBuilding") :: RemoteFunction,
		MoveBuilding = ensureRemote("RemoteFunction", "MoveBuilding") :: RemoteFunction,
		DismissWorker = ensureRemote("RemoteFunction", "DismissWorker") :: RemoteFunction,
		DismissSoldier = ensureRemote("RemoteFunction", "DismissSoldier") :: RemoteFunction,
	}
end

-- G9.2-D F12: Lightweight per-player Remote rate-limit & finite-number helpers
function RemoteRegistry.IsFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function RemoteRegistry.IsFiniteVector3(v: any): boolean
	return typeof(v) == "Vector3"
		and RemoteRegistry.IsFiniteNumber(v.X)
		and RemoteRegistry.IsFiniteNumber(v.Y)
		and RemoteRegistry.IsFiniteNumber(v.Z)
end

function RemoteRegistry.CheckRateLimit(player: Player, bucket: string, minInterval: number): boolean
	local uid = player.UserId
	local now = os.clock()
	local map = remoteRateLimits[uid]
	if not map then
		map = {}
		remoteRateLimits[uid] = map
	end
	local last = map[bucket]
	if last and (now - last) < minInterval then
		return false
	end
	map[bucket] = now
	return true
end

function RemoteRegistry.ClearPlayerRateLimits(userId: number)
	remoteRateLimits[userId] = nil
end

function RemoteRegistry.CreateRequireSession(PlayerStateService: any, WorldSessionService: any): (Player) -> (boolean, string?)
	return function(player: Player): (boolean, string?)
		if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
			local status, err = PlayerStateService.GetLoadStatus(player)
			return false, err or ("Oturum hazır değil (" .. tostring(status) .. ")")
		end
		if PlayerStateService.IsTransitionUnknown(player) then
			return false, "Geçiş sonucu doğrulanıyor; lütfen yeniden bağlan"
		end
		if WorldSessionService.IsTransitionInProgress(player) then
			return false, "Dünya geçişi devam ediyor"
		end
		return true, nil
	end
end

return RemoteRegistry
