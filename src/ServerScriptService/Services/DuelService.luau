-- ServerScriptService/Services/DuelService.luau
-- G8.2 Server-Authoritative Consensual Lossless Army Duels in Isolated Arenas
-- Strictly consensual (via SocialService mutual accept), temporary soldier snapshots (zero territory bonuses, zero real army/resource loss, zero economic PvP rewards)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local CombatService = require(script.Parent.CombatService)
local ModifierService = require(script.Parent.ModifierService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local RNGService = require(script.Parent.RNGService)

local DuelService = {}

export type DuelUnit = {
	id: string,
	duelRunId: string,
	ownerUserId: number,
	teamIndex: number, -- 1 or 2
	sourceSoldierId: string,
	unitType: string,
	soldierVariantId: string?,
	hp: number,
	maxHp: number,
	damage: number,
	moveSpeed: number,
	range: number,
	attackInterval: number,
	splashRadius: number,
	maxTargets: number,
	secondaryDamageMultiplier: number,
	pos: Vector3,
	alive: boolean,
	spawnGen: number,
	attackTimer: number,
	manualTargetUnitId: string?,
	manualMovePos: Vector3?,
	model: Model?,
	hpLabel: TextLabel?,
}

export type DuelResult = {
	gameMode: string,
	outcome: string, -- "Win" | "Draw" | "Forfeit" | "Cancelled"
	winnerUserId: number?,
	loserUserId: number?,
	reason: string,
	hpRatioByUser: { [number]: number },
	durationSec: number,
}

export type DuelRun = {
	DuelRunId: string,
	GameMode: string, -- "ArmyDuel" | "CollectionArena" (immutable once created — G9.4-A)
	InviteId: string,
	Participants: { number }, -- { userA, userB }
	ParticipantNames: { [number]: string },
	SourceCivilizationRunIds: { [number]: string },
	SourceCivGens: { [number]: number },
	ArenaSlotId: number,
	ArenaOrigin: Vector3,
	ArenaBounds: { minX: number, maxX: number, minZ: number, maxZ: number },
	ArenaModel: Model?,
	ArmySnapshots: { [number]: { any } },
	SelectionInputs: { [number]: { string } }, -- Raw validated selection IDs for pre-start re-validation (G9.4-B)
	BudgetUsedByUser: { [number]: number },
	ConfirmedSelections: { [number]: boolean },
	InitialMaxHpByUser: { [number]: number },
	State: string, -- "Invited" | "Accepted" | "Preparing" | "Active" | "Completed" | "Cancelled"
	StartTime: number?,
	EndTime: number?,
	ElapsedSec: number,
	PrepElapsedSec: number,
	Result: DuelResult?,
	ResultRecorded: boolean,
	Units: { [string]: DuelUnit },
}

local activeDuelsById: { [string]: DuelRun } = {}
local activeDuelIdByUser: { [number]: string } = {}
local occupiedArenaSlots: { [number]: string } = {} -- slot -> duelRunId
local lastOutcomeByUser: { [number]: { duelRunId: string, state: string, result: DuelResult?, endedAt: number } } = {}
local nextUnitSeq = 0
local loopStarted = false

local sessionValidator: ((number) -> boolean)? = nil
local activeEncounterChecker: ((Player) -> boolean)? = nil
local onStateChangedCallback: ((Player) -> ())? = nil
local onShotVisualCallback: ((Vector3, Vector3) -> ())? = nil
local studioTestPlayers: { [number]: any } = {}
local studioForceProdGate = false
local studioForceRngArenaProdGate = false
local studioMaxSlotsOverride: number? = nil

function DuelService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function DuelService.SetActiveEncounterChecker(fn: ((Player) -> boolean)?)
	activeEncounterChecker = fn
end

function DuelService.SetShotVisualCallback(fn: ((Vector3, Vector3) -> ())?)
	onShotVisualCallback = fn
end

function DuelService.RegisterTestPlayer(mockPlayer: any)
	if RunService:IsStudio() and type(mockPlayer) == "table" and type(mockPlayer.UserId) == "number" then
		studioTestPlayers[mockPlayer.UserId] = mockPlayer
	end
end

function DuelService.UnregisterTestPlayer(userId: number)
	if RunService:IsStudio() then
		studioTestPlayers[userId] = nil
	end
end

function DuelService.SetForceProdGateForTest(enabled: boolean)
	if RunService:IsStudio() then
		studioForceProdGate = enabled == true
	end
end

function DuelService.SetForceRngArenaProdGateForTest(enabled: boolean)
	if RunService:IsStudio() then
		studioForceRngArenaProdGate = enabled == true
	end
end

function DuelService.SetMaxSlotsForTest(maxSlots: number?)
	if RunService:IsStudio() then
		studioMaxSlotsOverride = maxSlots
	end
end

-- G8.2 Dedicated server-side PvP production gate (never bypassable from clients)
function DuelService.IsPvPAllowed(): boolean
	if RunService:IsStudio() and not studioForceProdGate then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_PVP_IN_PROD == true
end

-- G9.4-A Dedicated server-side RNG Arena production gate (requires BOTH PvP gate and RNG Arena gate)
function DuelService.IsRngArenaAllowed(): boolean
	if not DuelService.IsPvPAllowed() then
		return false
	end
	if RunService:IsStudio() and not studioForceRngArenaProdGate then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_RNG_ARENA_IN_PROD == true
end

function DuelService.IsValidGameMode(mode: any): boolean
	return type(mode) == "string" and Config.DUEL ~= nil and Config.DUEL.MODES ~= nil and Config.DUEL.MODES[mode] ~= nil
end

function DuelService.ResolveGameMode(rawMode: any?): (string?, string?)
	if rawMode == nil then
		return (Config.DUEL and Config.DUEL.DEFAULT_MODE) or "ArmyDuel", nil
	end
	if DuelService.IsValidGameMode(rawMode) then
		return rawMode :: string, nil
	end
	return nil, "Geçersiz arena oyun modu: " .. tostring(rawMode)
end

function DuelService.IsModeAllowed(mode: any): (boolean, string?)
	local resolved, err = DuelService.ResolveGameMode(mode)
	if not resolved then
		return false, err
	end
	if not DuelService.IsPvPAllowed() then
		return false, "PvP düello sistemi üretim ortamında henüz etkinleştirilmedi"
	end
	if resolved == "CollectionArena" and not DuelService.IsRngArenaAllowed() then
		return false, "RNG Koleksiyon Arenası üretim ortamında henüz etkinleştirilmedi"
	end
	return true, nil
end

local function findPlayer(userId: number): any?
	local real = Players:GetPlayerByUserId(userId)
	if real then
		return real
	end
	if RunService:IsStudio() then
		return studioTestPlayers[userId]
	end
	return nil
end

local function isPlayerSessionValid(userId: number): boolean
	if sessionValidator then
		return sessionValidator(userId)
	end
	local p = findPlayer(userId)
	if not p then
		return false
	end
	return PlayerStateService.IsSessionActive(p)
		and PlayerStateService.IsInitialized(p)
		and not PlayerStateService.IsTransitionUnknown(p)
end

local function getPlayerCivContext(userId: number): (string?, number)
	local p = findPlayer(userId)
	if not p then
		return nil, 0
	end
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil, PlayerStateService.GetCivGeneration(p)
end

local function notifyParticipant(userId: number)
	if not onStateChangedCallback then
		return
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		onStateChangedCallback(p)
	end
end

local function getMaxSlots(): number
	if RunService:IsStudio() and type(studioMaxSlotsOverride) == "number" then
		return math.max(0, math.floor(studioMaxSlotsOverride))
	end
	return (Config.DUEL and Config.DUEL.MAX_ARENA_SLOTS) or 4
end

function DuelService.HasActiveDuel(playerOrUid: any): boolean
	local uid = if type(playerOrUid) == "number" then playerOrUid else (playerOrUid and playerOrUid.UserId)
	if type(uid) ~= "number" then
		return false
	end
	return activeDuelIdByUser[uid] ~= nil
end

function DuelService.CheckTransitionBlock(player: Player): (boolean, string?)
	if DuelService.HasActiveDuel(player) then
		return true, "Aktif düello sırasında dünya geçişi veya Merge yapılamaz; önce düelloyu tamamla veya çık"
	end
	return false, nil
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function getOrCreateWorldSubfolder(name: string): Folder?
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return nil
	end
	local sub = worldFolder:FindFirstChild(name)
	if not sub then
		sub = Instance.new("Folder")
		sub.Name = name
		sub.Parent = worldFolder
	end
	return sub :: Folder
end

local function buildDuelArenaModel(slotIndex: number, duelRunId: string, origin: Vector3): Model?
	local folder = getOrCreateWorldSubfolder("DuelArenas")
	if not folder then
		return nil
	end
	local cfg = Config.DUEL or {}
	local wallOff = cfg.ARENA_WALL_OFFSET or 28
	local floorSize = wallOff * 2
	local model = Instance.new("Model")
	model.Name = string.format("DuelArena_Slot%d_%s", slotIndex, duelRunId)
	model:SetAttribute("DuelRunId", duelRunId)
	model:SetAttribute("ArenaSlot", slotIndex)

	local floor = makePart({
		Name = "DuelFloor",
		Size = Vector3.new(floorSize, 1, floorSize),
		Position = Vector3.new(origin.X, -0.5, origin.Z),
		Color = Color3.fromRGB(78, 70, 62),
		Material = Enum.Material.Slate,
		CanCollide = true,
		Parent = model,
	})

	local wallSpecs = {
		{ name = "WallNorth", size = Vector3.new(floorSize + 2, 6, 2), pos = origin + Vector3.new(0, 3, -wallOff) },
		{ name = "WallSouth", size = Vector3.new(floorSize + 2, 6, 2), pos = origin + Vector3.new(0, 3, wallOff) },
		{ name = "WallWest", size = Vector3.new(2, 6, floorSize + 2), pos = origin + Vector3.new(-wallOff, 3, 0) },
		{ name = "WallEast", size = Vector3.new(2, 6, floorSize + 2), pos = origin + Vector3.new(wallOff, 3, 0) },
	}
	for _, ws in ipairs(wallSpecs) do
		makePart({
			Name = ws.name,
			Size = ws.size,
			Position = ws.pos,
			Color = Color3.fromRGB(54, 46, 44),
			Material = Enum.Material.Brick,
			CanCollide = true,
			Parent = model,
		})
	end

	model.PrimaryPart = floor
	model.Parent = folder
	return model
end

local function allocateArenaSlot(duelRunId: string): (number?, Vector3?, { minX: number, maxX: number, minZ: number, maxZ: number }?)
	local maxSlots = getMaxSlots()
	local cfg = Config.DUEL or {}
	for slot = 1, maxSlots do
		if occupiedArenaSlots[slot] == nil then
			occupiedArenaSlots[slot] = duelRunId
			local baseX = cfg.ARENA_BASE_X or 480
			local spacing = cfg.ARENA_SLOT_SPACING_X or 120
			local baseZ = cfg.ARENA_BASE_Z or 200
			local half = cfg.ARENA_HALF_SIZE or 26
			local origin = Vector3.new(baseX + (slot - 1) * spacing, 0, baseZ)
			local bounds = {
				minX = origin.X - half,
				maxX = origin.X + half,
				minZ = origin.Z - half,
				maxZ = origin.Z + half,
			}
			return slot, origin, bounds
		end
	end
	return nil, nil, nil
end

local function destroyDuelUnitVisual(u: DuelUnit)
	if u.model then
		u.model:Destroy()
		u.model = nil
	end
	u.hpLabel = nil
end

local function spawnTemporaryDuelUnit(run: DuelRun, ownerUserId: number, teamIndex: number, snap: any, spawnPos: Vector3): DuelUnit
	nextUnitSeq += 1
	local uid = string.format("DuelUnit_%s_T%d_%d", run.DuelRunId, teamIndex, nextUnitSeq)
	local mModel: Model? = nil
	local hpLbl: TextLabel? = nil
	local folder = getOrCreateWorldSubfolder("DuelUnits")
	if folder then
		local model = Instance.new("Model")
		model.Name = uid
		model:SetAttribute("DuelRunId", run.DuelRunId)
		model:SetAttribute("OwnerUserId", ownerUserId)
		model:SetAttribute("TeamIndex", teamIndex)

		local body = makePart({
			Name = "Body",
			Size = Vector3.new(1.8, 2.6, 1.5),
			Position = spawnPos + Vector3.new(0, 1.3, 0),
			Color = if teamIndex == 1 then Color3.fromRGB(58, 138, 224) else Color3.fromRGB(218, 66, 66),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = model,
		})
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(110, 22)
		bb.StudsOffset = Vector3.new(0, 2.4, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 240
		bb.Parent = body
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(24, 30, 42)
		lbl.BackgroundTransparency = 0.2
		lbl.TextColor3 = Color3.fromRGB(240, 246, 255)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 10
		lbl.Text = string.format("%s %d/%d", snap.unitType, snap.maxHp, snap.maxHp)
		lbl.Parent = bb
		model.PrimaryPart = body
		model.Parent = folder
		mModel = model
		hpLbl = lbl
	end

	local unit: DuelUnit = {
		id = uid,
		duelRunId = run.DuelRunId,
		ownerUserId = ownerUserId,
		teamIndex = teamIndex,
		sourceSoldierId = snap.sourceSoldierId,
		unitType = snap.unitType,
		soldierVariantId = snap.soldierVariantId,
		hp = snap.maxHp, -- Temporary duel copy starts at full HP; real soldier HP is NEVER touched
		maxHp = snap.maxHp,
		damage = snap.damage,
		moveSpeed = snap.moveSpeed,
		range = snap.range,
		attackInterval = snap.attackInterval,
		splashRadius = snap.splashRadius or 0,
		maxTargets = snap.maxTargets or 1,
		secondaryDamageMultiplier = snap.secondaryDamageMultiplier or 0,
		pos = spawnPos,
		alive = true,
		spawnGen = 1,
		attackTimer = 0.25,
		manualTargetUnitId = nil,
		manualMovePos = nil,
		model = mModel,
		hpLabel = hpLbl,
	}
	run.Units[uid] = unit
	return unit
end

local function computeTeamHpStats(run: DuelRun): ({ [number]: number }, { [number]: number }, { [number]: number })
	local aliveCount: { [number]: number } = {}
	local remHp: { [number]: number } = {}
	local ratios: { [number]: number } = {}
	for _, uid in ipairs(run.Participants) do
		aliveCount[uid] = 0
		remHp[uid] = 0
	end
	for _, u in pairs(run.Units) do
		if u.alive and u.hp > 0 then
			aliveCount[u.ownerUserId] = (aliveCount[u.ownerUserId] or 0) + 1
			remHp[u.ownerUserId] = (remHp[u.ownerUserId] or 0) + u.hp
		end
	end
	for _, uid in ipairs(run.Participants) do
		local initMax = math.max(1, run.InitialMaxHpByUser[uid] or 1)
		ratios[uid] = math.clamp((remHp[uid] or 0) / initMax, 0, 1)
	end
	return aliveCount, remHp, ratios
end

-- Finalize duel atomically, record result strictly once (zero economic rewards), destroy all temporary copies & release arena slot
local function finalizeDuel(run: DuelRun, finalState: string, outcome: string, winnerUserId: number?, loserUserId: number?, reason: string)
	if run.State == "Completed" or run.State == "Cancelled" then
		return
	end
	local _, _, ratios = computeTeamHpStats(run)
	run.State = finalState
	run.EndTime = os.clock()
	run.Result = {
		gameMode = run.GameMode,
		outcome = outcome,
		winnerUserId = winnerUserId,
		loserUserId = loserUserId,
		reason = reason,
		hpRatioByUser = ratios,
		durationSec = math.round(run.ElapsedSec * 10) / 10,
	}

	-- Record ONLY persistent win/loss/draw stats (strictly once per GameMode+DuelRunId; ZERO economic payout; cancelled matches record nothing — G9.4-C)
	if not run.ResultRecorded and finalState == "Completed" then
		run.ResultRecorded = true
		local mode = run.GameMode or "ArmyDuel"
		local function recordForPlayer(p: any, resTag: string)
			if mode == "CollectionArena" then
				PlayerStateService.RecordArenaResult(p, run.DuelRunId, resTag)
			else
				PlayerStateService.RecordDuelResult(p, run.DuelRunId, resTag, mode)
			end
		end
		if outcome == "Draw" then
			for _, uid in ipairs(run.Participants) do
				local p = findPlayer(uid)
				if p then
					recordForPlayer(p, "Draw")
				end
			end
		elseif winnerUserId and loserUserId then
			local wP = findPlayer(winnerUserId)
			local lP = findPlayer(loserUserId)
			if wP then
				recordForPlayer(wP, "Win")
			end
			if lP then
				recordForPlayer(lP, "Loss")
			end
		end
	end

	-- Cleanup temporary arena copies & release slot immediately
	for _, u in pairs(run.Units) do
		u.alive = false
		destroyDuelUnitVisual(u)
	end
	run.Units = {}
	if run.ArenaModel then
		run.ArenaModel:Destroy()
		run.ArenaModel = nil
	end
	if occupiedArenaSlots[run.ArenaSlotId] == run.DuelRunId then
		occupiedArenaSlots[run.ArenaSlotId] = nil
	end
	activeDuelsById[run.DuelRunId] = nil

	for _, uid in ipairs(run.Participants) do
		if activeDuelIdByUser[uid] == run.DuelRunId then
			activeDuelIdByUser[uid] = nil
		end
		lastOutcomeByUser[uid] = {
			duelRunId = run.DuelRunId,
			gameMode = run.GameMode,
			state = finalState,
			result = run.Result,
			endedAt = os.time(),
		}
		notifyParticipant(uid)
	end
end

-- Create an isolated consensual duel/arena exclusively from a mutually accepted SocialService invite
function DuelService.CreateFromAcceptedInvite(inv: {
	inviteId: string,
	gameMode: string?,
	senderUserId: number,
	senderName: string,
	targetUserId: number,
	targetName: string,
	senderCivRunId: string,
	senderCivGen: number,
	targetCivRunId: string,
	targetCivGen: number,
	state: string,
}): (boolean, string?, DuelRun?)
	local gameMode, modeErr = DuelService.ResolveGameMode(type(inv) == "table" and inv.gameMode or nil)
	if not gameMode then
		return false, modeErr, nil
	end
	local allowOk, allowErr = DuelService.IsModeAllowed(gameMode)
	if not allowOk then
		return false, allowErr, nil
	end
	if type(inv) ~= "table" or inv.state ~= "Accepted" then
		return false, "Arena yalnızca karşılıklı kabul edilmiş geçerli bir davetle başlatılabilir", nil
	end
	local uA, uB = inv.senderUserId, inv.targetUserId
	if type(uA) ~= "number" or type(uB) ~= "number" or uA == uB then
		return false, "Geçersiz düello katılımcıları", nil
	end
	local pA = findPlayer(uA)
	local pB = findPlayer(uB)
	if not pA or not pB or not isPlayerSessionValid(uA) or not isPlayerSessionValid(uB) then
		return false, "İki oyuncunun da aktif ve geçerli oturumu olmalı", nil
	end
	if DuelService.HasActiveDuel(uA) or DuelService.HasActiveDuel(uB) then
		return false, "Katılımcılardan biri zaten aktif bir düello/arenada", nil
	end
	if activeEncounterChecker and (activeEncounterChecker(pA) or activeEncounterChecker(pB)) then
		return false, "Aktif Zindan/Savaş Kulesi sırasında düello/arena başlatılamaz", nil
	end

	local modeDef = Config.DUEL.MODES[gameMode]
	local reqAge = (modeDef and modeDef.minAge) or 1
	local reqMerge = (modeDef and modeDef.minMerge) or 0
	if PlayerStateService.GetAge(pA) < reqAge or PlayerStateService.GetAge(pB) < reqAge then
		return false, string.format("Bu mod için iki oyuncunun da en az Çağ %d olması gerekir", reqAge), nil
	end
	if PlayerStateService.GetMergeCount(pA) < reqMerge or PlayerStateService.GetMergeCount(pB) < reqMerge then
		return false, string.format("Bu mod için iki oyuncunun da en az Merge %d olması gerekir", reqMerge), nil
	end

	-- ArmyDuel requires living real soldiers; CollectionArena does NOT require real soldiers or military buildings (G9.4-A Section 6)
	if modeDef and modeDef.requiresRealArmy then
		local minSol = modeDef.minSoldiers or (Config.DUEL and Config.DUEL.MIN_SOLDIERS) or 1
		local sumA = CombatService.GetSummary(pA)
		local sumB = CombatService.GetSummary(pB)
		if (sumA and sumA.soldierCount or 0) < minSol or (sumB and sumB.soldierCount or 0) < minSol then
			return false, "Her iki oyuncunun da en az 1 yaşayan askeri olmalı", nil
		end
	end

	local cA, gA = getPlayerCivContext(uA)
	local cB, gB = getPlayerCivContext(uB)
	if cA ~= inv.senderCivRunId or gA ~= inv.senderCivGen or cB ~= inv.targetCivRunId or gB ~= inv.targetCivGen then
		return false, "Eski medeniyete ait davetle düello/arena başlatılamaz", nil
	end

	local duelRunId = (if gameMode == "CollectionArena" then "Arena_" else "Duel_") .. HttpService:GenerateGUID(false)
	local slot, origin, bounds = allocateArenaSlot(duelRunId)
	if not slot or not origin or not bounds then
		-- Arena allocation failed: zero changes to either player's civilization or profile
		return false, "Tüm arena slotları dolu; lütfen biraz sonra tekrar dene", nil
	end

	local arenaModel = buildDuelArenaModel(slot, duelRunId, origin)
	if arenaModel then
		arenaModel:SetAttribute("GameMode", gameMode)
	end
	local run: DuelRun = {
		DuelRunId = duelRunId,
		GameMode = gameMode,
		InviteId = inv.inviteId,
		Participants = { uA, uB },
		ParticipantNames = {
			[uA] = inv.senderName or (pA.DisplayName or pA.Name or tostring(uA)),
			[uB] = inv.targetName or (pB.DisplayName or pB.Name or tostring(uB)),
		},
		SourceCivilizationRunIds = { [uA] = cA :: string, [uB] = cB :: string },
		SourceCivGens = { [uA] = gA, [uB] = gB },
		ArenaSlotId = slot,
		ArenaOrigin = origin,
		ArenaBounds = bounds,
		ArenaModel = arenaModel,
		ArmySnapshots = {},
		SelectionInputs = {},
		BudgetUsedByUser = { [uA] = 0, [uB] = 0 },
		ConfirmedSelections = { [uA] = false, [uB] = false },
		InitialMaxHpByUser = { [uA] = 0, [uB] = 0 },
		State = "Preparing",
		StartTime = nil,
		EndTime = nil,
		ElapsedSec = 0,
		PrepElapsedSec = 0,
		Result = nil,
		ResultRecorded = false,
		Units = {},
	}

	activeDuelsById[duelRunId] = run
	activeDuelIdByUser[uA] = duelRunId
	activeDuelIdByUser[uB] = duelRunId
	notifyParticipant(uA)
	notifyParticipant(uB)
	return true, nil, run
end

local function spawnDuelArmiesAndStart(run: DuelRun)
	local origin = run.ArenaOrigin
	local bounds = run.ArenaBounds
	for teamIdx, uid in ipairs(run.Participants) do
		local snaps = run.ArmySnapshots[uid] or {}
		local zOff = if teamIdx == 1 then -15 else 15
		local totalMaxHp = 0
		local n = #snaps
		for idx, snap in ipairs(snaps) do
			local xSpread = (idx - (n + 1) * 0.5) * 4.5
			local spawnPos = Vector3.new(
				math.clamp(origin.X + xSpread, bounds.minX + 2, bounds.maxX - 2),
				0.5,
				math.clamp(origin.Z + zOff, bounds.minZ + 2, bounds.maxZ - 2)
			)
			local unit = spawnTemporaryDuelUnit(run, uid, teamIdx, snap, spawnPos)
			totalMaxHp += unit.maxHp
		end
		run.InitialMaxHpByUser[uid] = totalMaxHp
	end
	run.State = "Active"
	run.StartTime = os.clock()
	run.ElapsedSec = 0
	for _, uid in ipairs(run.Participants) do
		notifyParticipant(uid)
	end
end

-- G9.4-B Server-authoritative CollectionArena team validator (1..8 SoldierVariantIds, <= 100 pts, duplicates allowed, 0 consumption, normalized BaseClass+Variant stats)
function DuelService.GetValidatedCollectionArenaSnapshot(
	player: Player,
	selection: any
): (boolean, string?, { any }?, number?)
	local modeDef = Config.DUEL and Config.DUEL.MODES and Config.DUEL.MODES.CollectionArena
	local budgetCfg = Config.DUEL and Config.DUEL.ARENA_BUDGET
	local minUnits = (modeDef and modeDef.minSoldiers) or 1
	local maxUnits = (modeDef and modeDef.maxSoldiers) or 8
	local maxBudget = (modeDef and modeDef.maxBudget) or (budgetCfg and budgetCfg.MAX_POINTS) or 100

	if type(selection) ~= "table" then
		return false, "Geçersiz arena takım listesi", nil, 0
	end
	local count = #selection
	if count < minUnits then
		return false, string.format("Arena takımı için en az %d asker varyantı seçmelisin", minUnits), nil, 0
	end
	if count > maxUnits then
		return false, string.format("Arena takımında en fazla %d asker olabilir", maxUnits), nil, 0
	end

	local curMerge = PlayerStateService.GetMergeCount(player)
	local curAge = PlayerStateService.GetAge(player)
	local totalBudget = 0
	local snapshots = {}

	for idx = 1, count do
		local rawId = selection[idx]
		-- Strictly reject tables / client-supplied stat or cost objects; ONLY catalog SoldierVariantId strings allowed
		if type(rawId) ~= "string" or rawId == "" or #rawId > 64 then
			return false, "Geçersiz asker varyantı kimliği", nil, 0
		end
		local def = ContentCatalog.GetContentDef(rawId)
		if not def then
			return false, "Katalogda bulunmayan varyant: " .. rawId, nil, 0
		end
		if def.category ~= "SoldierVariant" then
			return false, "Yalnızca SoldierVariant kategorisi seçilebilir: " .. rawId, nil, 0
		end
		if def.enabled == false then
			return false, "Bu varyant şu anda devre dışı: " .. rawId, nil, 0
		end
		if type(def.baseType) ~= "string" or not Config.SOLDIER_TYPES[def.baseType] then
			return false, "Geçersiz temel asker sınıfı: " .. tostring(def.baseType), nil, 0
		end
		if not RNGService.HasContent(player, def.id) then
			return false, "Bu asker varyantına sahip değilsin: " .. (def.displayName or def.id), nil, 0
		end

		local req = def.unlockRequirements
		if type(req) == "table" then
			if type(req.minMerge) == "number" and req.minMerge > 0 and curMerge < req.minMerge then
				return false, string.format("%s için Merge %d gerekli (Mevcut: %d)", def.displayName or def.id, req.minMerge, curMerge), nil, 0
			end
			if type(req.minAge) == "number" and req.minAge > 1 and curAge < req.minAge then
				return false, string.format("%s için Çağ %d gerekli (Mevcut: Çağ %d)", def.displayName or def.id, req.minAge, curAge), nil, 0
			end
		end

		local cost = ContentCatalog.ComputeArenaCost(def, budgetCfg)
		if not cost or cost <= 0 then
			return false, "Arena puan maliyeti hesaplanamadı: " .. def.id, nil, 0
		end
		totalBudget += cost
		if totalBudget > maxBudget then
			return false, string.format("Arena bütçe sınırı aşıldı (%d/%d puan)", totalBudget, maxBudget), nil, 0
		end

		-- Normalized stats: ONLY BaseClass + SoldierVariant (excludes King, Skill, Territory, PlayerLevel, Keep, World bonuses)
		local normStats = ModifierService.GetSoldierEffectiveStats(player, def.baseType, def.id, {
			normalizedArena = true,
		})
		table.insert(snapshots, {
			sourceSoldierId = string.format("ArenaVar_%d_%s", idx, def.id),
			unitType = def.baseType,
			soldierVariantId = def.id,
			arenaCost = cost,
			rarity = def.rarity or "Common",
			maxHp = normStats.maxHp,
			damage = normStats.damage,
			moveSpeed = normStats.moveSpeed,
			range = normStats.range,
			attackInterval = normStats.attackInterval,
			splashRadius = normStats.splashRadius,
			maxTargets = normStats.maxTargets,
			secondaryDamageMultiplier = normStats.secondaryDamageMultiplier,
		})
	end

	return true, nil, snapshots, totalBudget
end

-- Build server-authoritative list of owned & unlocked SoldierVariants with Arena point cost for client UI
function DuelService.GetEligibleArenaVariants(player: Player): { any }
	local budgetCfg = Config.DUEL and Config.DUEL.ARENA_BUDGET
	local curMerge = PlayerStateService.GetMergeCount(player)
	local curAge = PlayerStateService.GetAge(player)
	local out = {}
	for _, def in pairs(ContentCatalog.SOLDIER_VARIANTS or {}) do
		if def.category == "SoldierVariant" and def.enabled ~= false and Config.SOLDIER_TYPES[def.baseType] then
			if RNGService.HasContent(player, def.id) then
				local req = def.unlockRequirements or {}
				local mergeOk = (type(req.minMerge) ~= "number" or curMerge >= req.minMerge)
				local ageOk = (type(req.minAge) ~= "number" or curAge >= req.minAge)
				if mergeOk and ageOk then
					local cost = ContentCatalog.ComputeArenaCost(def, budgetCfg)
					if cost then
						local norm = ModifierService.GetSoldierEffectiveStats(player, def.baseType, def.id, {
							normalizedArena = true,
						})
						table.insert(out, {
							id = def.id,
							displayName = def.displayName or def.name or def.id,
							shortName = def.shortName or def.name or def.id,
							baseType = def.baseType,
							rarity = def.rarity or "Common",
							bonusText = def.bonusText or "",
							arenaCost = cost,
							order = def.order or 999,
							stats = {
								maxHp = norm.maxHp,
								damage = norm.damage,
								range = norm.range,
								moveSpeed = norm.moveSpeed,
								attackInterval = norm.attackInterval,
							},
						})
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.id < b.id
	end)
	return out
end

function DuelService.SelectDuelArmy(player: Player, duelRunId: any, soldierIds: any): (boolean, string?, any?)
	local uid = player.UserId
	if not isPlayerSessionValid(uid) then
		return false, "Geçersiz oturum", nil
	end
	if type(duelRunId) ~= "string" or duelRunId == "" then
		return false, "Geçersiz düello kimliği", nil
	end
	local run = activeDuelsById[duelRunId]
	if not run then
		return false, "Eski veya geçersiz düello kimliği (DuelRunId)", nil
	end
	local modeOk, modeErr = DuelService.IsModeAllowed(run.GameMode)
	if not modeOk then
		return false, modeErr, nil
	end
	if activeDuelIdByUser[uid] ~= duelRunId or run.SourceCivilizationRunIds[uid] == nil then
		return false, "Bu düellonun katılımcısı değilsin", nil
	end
	if run.State ~= "Preparing" then
		return false, "Ordu seçimi yalnızca hazırlık aşamasında yapılabilir", nil
	end
	if run.ConfirmedSelections[uid] then
		return false, "Takımın zaten onaylandı; savaş başlamadan değiştirilemez", nil
	end
	local curCid, curGen = getPlayerCivContext(uid)
	if curCid ~= run.SourceCivilizationRunIds[uid] or curGen ~= run.SourceCivGens[uid] then
		finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Medeniyet bağlamı değişti")
		return false, "Medeniyet bağlamı değiştiği için düello iptal edildi", nil
	end

	local snapshots: { any }? = nil
	local usedBudget = 0
	if run.GameMode == "CollectionArena" then
		local okArena, arenaErr, arenaSnaps, budgetPts = DuelService.GetValidatedCollectionArenaSnapshot(player, soldierIds)
		if not okArena or not arenaSnaps then
			return false, arenaErr or "Arena takımı doğrulanamadı", nil
		end
		snapshots = arenaSnaps
		usedBudget = budgetPts or 0
	else
		local maxSol = (Config.DUEL and Config.DUEL.MAX_SOLDIERS) or 8
		local okSnap, snapErr, duelSnaps = CombatService.GetValidatedDuelSoldierSnapshot(player, soldierIds, maxSol)
		if not okSnap or not duelSnaps then
			return false, snapErr or "Asker seçimi doğrulanamadı", nil
		end
		snapshots = duelSnaps
	end

	local rawCopy: { string } = {}
	for i = 1, #soldierIds do
		table.insert(rawCopy, tostring(soldierIds[i]))
	end
	run.ArmySnapshots[uid] = snapshots :: { any }
	run.SelectionInputs[uid] = rawCopy
	run.BudgetUsedByUser[uid] = usedBudget
	run.ConfirmedSelections[uid] = true

	-- If both participants confirmed valid armies, re-validate BOTH players' session/access/teams before spawning Active combat (G9.4-B Section 10)
	local allReady = true
	for _, pUid in ipairs(run.Participants) do
		if not run.ConfirmedSelections[pUid] then
			allReady = false
			break
		end
	end
	if allReady then
		local modeReOk = DuelService.IsModeAllowed(run.GameMode)
		if not modeReOk then
			finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Oyun modu erişimi kapatıldı")
			return false, "Oyun modu erişimi kapatıldığı için iptal edildi", nil
		end
		for _, pUid in ipairs(run.Participants) do
			local pObj = findPlayer(pUid)
			local pCid, pGen = getPlayerCivContext(pUid)
			if not pObj or not isPlayerSessionValid(pUid) or pCid ~= run.SourceCivilizationRunIds[pUid] or pGen ~= run.SourceCivGens[pUid] then
				finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Başlangıç öncesi oturum/medeniyet doğrulaması başarısız")
				return false, "Katılımcı oturumu geçersizleştiği için iptal edildi", nil
			end
			if run.GameMode == "CollectionArena" then
				local reOk, _, reSnaps, reBudget = DuelService.GetValidatedCollectionArenaSnapshot(pObj, run.SelectionInputs[pUid])
				if not reOk or not reSnaps then
					finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Başlangıç öncesi arena takımı geçersizleşti")
					return false, "Takım doğrulaması başlangıç öncesi geçersizleşti", nil
				end
				run.ArmySnapshots[pUid] = reSnaps
				run.BudgetUsedByUser[pUid] = reBudget or 0
			end
		end
		spawnDuelArmiesAndStart(run)
	else
		for _, pUid in ipairs(run.Participants) do
			notifyParticipant(pUid)
		end
	end
	return true, nil, DuelService.GetSummary(player)
end

-- Limited server-authoritative duel RTS command (strictly scoped to own temporary units inside active DuelRunId)
function DuelService.IssueDuelUnitCommand(player: Player, duelRunId: any, unitId: any, commandType: any, payload: any?): (boolean, string?)
	local uid = player.UserId
	if type(duelRunId) ~= "string" or type(unitId) ~= "string" then
		return false, "Geçersiz parametre"
	end
	local run = activeDuelsById[duelRunId]
	if not run or run.State ~= "Active" then
		return false, "Aktif düello bulunamadı (eski DuelRunId)"
	end
	local modeOk, modeErr = DuelService.IsModeAllowed(run.GameMode)
	if not modeOk then
		return false, modeErr
	end
	local unit = run.Units[unitId]
	if not unit or not unit.alive or unit.duelRunId ~= duelRunId or unit.ownerUserId ~= uid then
		return false, "Bu düello birimi sana ait değil"
	end
	if commandType == "Move" and type(payload) == "table" and typeof(payload.targetPos) == "Vector3" then
		local ab = run.ArenaBounds
		unit.manualMovePos = Vector3.new(
			math.clamp(payload.targetPos.X, ab.minX, ab.maxX),
			0.5,
			math.clamp(payload.targetPos.Z, ab.minZ, ab.maxZ)
		)
		unit.manualTargetUnitId = nil
		return true, nil
	elseif commandType == "Attack" and type(payload) == "table" and type(payload.targetUnitId) == "string" then
		local target = run.Units[payload.targetUnitId]
		if not target or not target.alive or target.duelRunId ~= duelRunId or target.ownerUserId == uid then
			return false, "Geçersiz düello hedefi"
		end
		unit.manualTargetUnitId = target.id
		unit.manualMovePos = nil
		return true, nil
	end
	return false, "Desteklenmeyen düello komutu"
end

function DuelService.ForfeitDuel(player: Player, duelRunId: any?): (boolean, string?)
	local uid = player.UserId
	local targetId = if type(duelRunId) == "string" and duelRunId ~= "" then duelRunId else activeDuelIdByUser[uid]
	if not targetId then
		return false, "Aktif düello bulunamadı"
	end
	local run = activeDuelsById[targetId]
	if not run or activeDuelIdByUser[uid] ~= targetId then
		return false, "Geçersiz veya eski düello kimliği"
	end
	if run.State == "Preparing" then
		finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Hazırlık aşamasında iptal edildi")
		return true, nil
	end
	if run.State ~= "Active" then
		return false, "Düello zaten sona erdi"
	end
	local otherUid = if run.Participants[1] == uid then run.Participants[2] else run.Participants[1]
	finalizeDuel(run, "Completed", "Forfeit", otherUid, uid, "Teslim olma")
	return true, nil
end

-- Authoritative single PvP hit check (Section 16): validates DuelRunId, Active state, ownership, enemy team, alive, range, LoS & cooldown
local function applyDuelUnitDamage(run: DuelRun, attacker: DuelUnit, target: DuelUnit, dmg: number): boolean
	if run.State ~= "Active" then
		return false
	end
	if attacker.duelRunId ~= run.DuelRunId or target.duelRunId ~= run.DuelRunId then
		return false
	end
	if attacker.ownerUserId == target.ownerUserId then
		return false
	end
	if not attacker.alive or attacker.hp <= 0 or not target.alive or target.hp <= 0 then
		return false
	end
	if type(dmg) ~= "number" or dmg ~= dmg or dmg <= 0 then
		return false
	end
	target.hp = math.max(0, target.hp - math.max(1, math.round(dmg)))
	if target.hpLabel then
		target.hpLabel.Text = string.format("%s %d/%d", target.unitType, target.hp, target.maxHp)
	end
	if target.hp <= 0 then
		target.alive = false
		destroyDuelUnitVisual(target)
	end
	return true
end

-- Exported strictly for Studio automated negative/security tests (verifies every Section 16 check)
function DuelService.ValidateAndApplyAttackForTest(duelRunId: string, attackerId: string, targetId: string): (boolean, string?)
	if not RunService:IsStudio() then
		return false, "Yalnızca Studio testlerinde kullanılabilir"
	end
	local run = activeDuelsById[duelRunId]
	if not run or run.State ~= "Active" then
		return false, "Geçersiz veya aktif olmayan DuelRunId"
	end
	local attacker = run.Units[attackerId]
	local target = run.Units[targetId]
	if not attacker or not target then
		return false, "Saldırgan veya hedef bu düelloda değil"
	end
	if attacker.ownerUserId == target.ownerUserId then
		return false, "Kendi birimine saldıramazsın"
	end
	if not attacker.alive or not target.alive then
		return false, "Saldırgan veya hedef hayatta değil"
	end
	local dist = (target.pos - attacker.pos).Magnitude
	if dist > attacker.range + 1.0 then
		return false, "Hedef menzil dışında"
	end
	if attacker.range > 10 and not CombatService.HasRangedLineOfSight(attacker.pos, target.pos, target.model, attacker.model) then
		return false, "Görüş hattı engelli"
	end
	if attacker.attackTimer > 0 then
		return false, "Saldırı bekleme süresinde"
	end
	local ok = applyDuelUnitDamage(run, attacker, target, attacker.damage)
	if ok then
		attacker.attackTimer = attacker.attackInterval
	end
	return ok, if ok then nil else "Hasar uygulanamadı"
end

local function executeDuelUnitAttack(run: DuelRun, attacker: DuelUnit, primary: DuelUnit): boolean
	if run.State ~= "Active" or not attacker.alive or not primary.alive then
		return false
	end
	if attacker.ownerUserId == primary.ownerUserId or attacker.duelRunId ~= run.DuelRunId or primary.duelRunId ~= run.DuelRunId then
		return false
	end
	local dist = (primary.pos - attacker.pos).Magnitude
	if dist > attacker.range + 1.0 then
		return false
	end
	if attacker.range > 10 and not CombatService.HasRangedLineOfSight(attacker.pos, primary.pos, primary.model, attacker.model) then
		return false
	end
	if attacker.attackTimer > 0 then
		return false
	end

	local primaryPos = primary.pos
	local primaryModel = primary.model
	local okPri = applyDuelUnitDamage(run, attacker, primary, attacker.damage)
	if not okPri then
		return false
	end
	attacker.attackTimer = attacker.attackInterval
	if attacker.range > 10 and onShotVisualCallback then
		onShotVisualCallback(attacker.pos + Vector3.new(0, 2.2, 0), primaryPos + Vector3.new(0, 1.8, 0))
	end

	-- Mage AoE splash: strictly isolated to enemy temporary DuelUnits inside THIS DuelRunId (reuses CombatService.SelectAreaSecondaryTargets)
	if attacker.splashRadius > 0 and attacker.maxTargets > 1 and attacker.secondaryDamageMultiplier > 0 then
		local enemyMap: { [string]: DuelUnit } = {}
		for id, u in pairs(run.Units) do
			if u.alive and u.duelRunId == run.DuelRunId and u.ownerUserId ~= attacker.ownerUserId then
				enemyMap[id] = u
			end
		end
		local selected = CombatService.SelectAreaSecondaryTargets(
			primary.id,
			primaryPos,
			primaryModel,
			enemyMap,
			attacker.splashRadius,
			attacker.maxTargets,
			false
		)
		local secDmg = math.max(1, math.round(attacker.damage * attacker.secondaryDamageMultiplier))
		local maxSec = math.min(#selected, attacker.maxTargets - 1)
		for i = 1, maxSec do
			local targetUnit = enemyMap[selected[i].id]
			if targetUnit and targetUnit.alive then
				applyDuelUnitDamage(run, attacker, targetUnit, secDmg)
			end
		end
	end
	return true
end

local function stepDuel(run: DuelRun, dt: number)
	if run.State == "Completed" or run.State == "Cancelled" then
		return
	end
	if not DuelService.IsModeAllowed(run.GameMode) then
		finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Oyun modu erişimi kapatıldı")
		return
	end

	-- Validate both participants' sessions & CivilizationRunIds every step
	for _, uid in ipairs(run.Participants) do
		local curCid, curGen = getPlayerCivContext(uid)
		if not isPlayerSessionValid(uid) or curCid ~= run.SourceCivilizationRunIds[uid] or curGen ~= run.SourceCivGens[uid] then
			finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Oturum veya medeniyet geçersizleşti")
			return
		end
	end

	local cfg = Config.DUEL or {}
	if run.State == "Preparing" then
		run.PrepElapsedSec += dt
		if run.PrepElapsedSec >= (cfg.PREP_TIMEOUT or 45) then
			finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Ordu seçim süresi doldu")
		end
		return
	end

	if run.State ~= "Active" then
		return
	end

	run.ElapsedSec += dt
	local ab = run.ArenaBounds

	-- Deterministic unit iteration order
	local unitList: { DuelUnit } = {}
	for _, u in pairs(run.Units) do
		if u.alive and u.hp > 0 then
			table.insert(unitList, u)
		end
	end
	table.sort(unitList, function(a, b)
		return a.id < b.id
	end)

	for _, u in ipairs(unitList) do
		if not u.alive or u.hp <= 0 then
			continue
		end
		if u.attackTimer > 0 then
			u.attackTimer = math.max(0, u.attackTimer - dt)
		end

		-- Optional manual move order
		if u.manualMovePos then
			local delta = Vector3.new(u.manualMovePos.X - u.pos.X, 0, u.manualMovePos.Z - u.pos.Z)
			local d = delta.Magnitude
			if d <= 0.8 then
				u.manualMovePos = nil
			else
				local step = math.min(d, u.moveSpeed * dt)
				local nx = math.clamp(u.pos.X + (delta.X / d) * step, ab.minX, ab.maxX)
				local nz = math.clamp(u.pos.Z + (delta.Z / d) * step, ab.minZ, ab.maxZ)
				u.pos = Vector3.new(nx, 0.5, nz)
				if u.model then
					u.model:PivotTo(CFrame.new(u.pos + Vector3.new(0, 1.3, 0)))
				end
				continue
			end
		end

		-- Select target: manual focus if alive, otherwise nearest alive enemy temporary unit in THIS duel
		local target: DuelUnit? = nil
		if u.manualTargetUnitId then
			local mt = run.Units[u.manualTargetUnitId]
			if mt and mt.alive and mt.ownerUserId ~= u.ownerUserId then
				target = mt
			else
				u.manualTargetUnitId = nil
			end
		end
		if not target then
			local bestDist = math.huge
			for _, other in ipairs(unitList) do
				if other.alive and other.ownerUserId ~= u.ownerUserId then
					local d = (other.pos - u.pos).Magnitude
					if d < bestDist then
						bestDist = d
						target = other
					end
				end
			end
		end
		if not target then
			continue
		end

		local dist = (target.pos - u.pos).Magnitude
		local losClear = if u.range > 10 then CombatService.HasRangedLineOfSight(u.pos, target.pos, target.model, u.model) else true
		if dist <= u.range and losClear then
			if u.attackTimer <= 0 then
				executeDuelUnitAttack(run, u, target)
			end
		else
			local delta = Vector3.new(target.pos.X - u.pos.X, 0, target.pos.Z - u.pos.Z)
			local d = delta.Magnitude
			if d > 0.1 then
				local step = math.min(d, u.moveSpeed * dt)
				local nx = math.clamp(u.pos.X + (delta.X / d) * step, ab.minX, ab.maxX)
				local nz = math.clamp(u.pos.Z + (delta.Z / d) * step, ab.minZ, ab.maxZ)
				u.pos = Vector3.new(nx, 0.5, nz)
				if u.model then
					u.model:PivotTo(CFrame.new(u.pos + Vector3.new(0, 1.3, 0)))
				end
			end
		end
	end

	-- Victory / timeout resolution
	local uA, uB = run.Participants[1], run.Participants[2]
	local aliveCount, _, ratios = computeTeamHpStats(run)
	local aliveA = aliveCount[uA] or 0
	local aliveB = aliveCount[uB] or 0

	if aliveA <= 0 and aliveB <= 0 then
		finalizeDuel(run, "Completed", "Draw", nil, nil, "İki ordu aynı anda elendi")
	elseif aliveA <= 0 then
		finalizeDuel(run, "Completed", "Win", uB, uA, "Rakip ordunun tamamı yenildi")
	elseif aliveB <= 0 then
		finalizeDuel(run, "Completed", "Win", uA, uB, "Rakip ordunun tamamı yenildi")
	elseif run.ElapsedSec >= (cfg.DURATION_LIMIT or 180) then
		local rA = ratios[uA] or 0
		local rB = ratios[uB] or 0
		if math.abs(rA - rB) <= 1e-6 then
			finalizeDuel(run, "Completed", "Draw", nil, nil, "Süre doldu · eşit can oranı")
		elseif rA > rB then
			finalizeDuel(run, "Completed", "Win", uA, uB, "Süre doldu · daha yüksek kalan can oranı")
		else
			finalizeDuel(run, "Completed", "Win", uB, uA, "Süre doldu · daha yüksek kalan can oranı")
		end
	end
end

function DuelService.StepForTest(dt: number)
	if not RunService:IsStudio() then
		return
	end
	local rem = math.max(0, dt)
	local slice = (Config.DUEL and Config.DUEL.TICK_INTERVAL) or 0.1
	while rem > 0 do
		local step = math.min(slice, rem)
		local snapshotRuns = {}
		for _, run in pairs(activeDuelsById) do
			table.insert(snapshotRuns, run)
		end
		for _, run in ipairs(snapshotRuns) do
			stepDuel(run, step)
		end
		rem -= step
	end
end

function DuelService.GetActiveDuelForPlayer(player: Player): DuelRun?
	local did = activeDuelIdByUser[player.UserId]
	return if did then activeDuelsById[did] else nil
end

function DuelService.GetSummary(player: Player)
	local uid = player.UserId
	local cfg = Config.DUEL or {}
	local run = DuelService.GetActiveDuelForPlayer(player)
	local activeDto: any = nil
	if run then
		local otherUid = if run.Participants[1] == uid then run.Participants[2] else run.Participants[1]
		local aliveCount, _, ratios = computeTeamHpStats(run)
		local myTeamDto = {}
		for _, snap in ipairs(run.ArmySnapshots[uid] or {}) do
			table.insert(myTeamDto, {
				unitType = snap.unitType,
				soldierVariantId = snap.soldierVariantId,
				arenaCost = snap.arenaCost,
			})
		end
		-- Privacy (G9.4-B Section 10 & 16): NEVER leak opponent's unconfirmed team count/composition during Preparing
		local revealOpponentTeam = (run.State == "Active")
		activeDto = {
			duelRunId = run.DuelRunId,
			gameMode = run.GameMode,
			state = run.State,
			arenaSlotId = run.ArenaSlotId,
			arenaOrigin = run.ArenaOrigin,
			opponentUserId = otherUid,
			opponentName = run.ParticipantNames[otherUid] or tostring(otherUid),
			myConfirmed = run.ConfirmedSelections[uid] == true,
			opponentConfirmed = run.ConfirmedSelections[otherUid] == true,
			mySelectedCount = run.ArmySnapshots[uid] and #run.ArmySnapshots[uid] or 0,
			myBudgetUsed = run.BudgetUsedByUser[uid] or 0,
			myTeam = myTeamDto,
			opponentSelectedCount = if revealOpponentTeam and run.ArmySnapshots[otherUid] then #run.ArmySnapshots[otherUid] else nil,
			opponentBudgetUsed = if revealOpponentTeam then (run.BudgetUsedByUser[otherUid] or 0) else nil,
			myAliveUnits = aliveCount[uid] or 0,
			opponentAliveUnits = aliveCount[otherUid] or 0,
			myHpRatioPct = math.round((ratios[uid] or 0) * 1000) / 10,
			opponentHpRatioPct = math.round((ratios[otherUid] or 0) * 1000) / 10,
			elapsedSec = math.round(run.ElapsedSec * 10) / 10,
			remainingSec = math.max(0, math.ceil((cfg.DURATION_LIMIT or 180) - run.ElapsedSec)),
			prepRemainingSec = if run.State == "Preparing" then math.max(0, math.ceil((cfg.PREP_TIMEOUT or 45) - run.PrepElapsedSec)) else 0,
			durationLimit = cfg.DURATION_LIMIT or 180,
		}
	end
	return {
		pvpAllowed = DuelService.IsPvPAllowed(),
		rngArenaAllowed = DuelService.IsRngArenaAllowed(),
		maxSoldiers = cfg.MAX_SOLDIERS or 8,
		minSoldiers = cfg.MIN_SOLDIERS or 1,
		maxBudget = (cfg.ARENA_BUDGET and cfg.ARENA_BUDGET.MAX_POINTS) or 100,
		availableArenaVariants = DuelService.GetEligibleArenaVariants(player),
		active = activeDto,
		lastOutcome = lastOutcomeByUser[uid],
		stats = PlayerStateService.GetDuelStats(player),
		arenaStats = PlayerStateService.GetArenaStats(player),
	}
end

function DuelService.OnPlayerCivilizationChanged(player: Player)
	local run = DuelService.GetActiveDuelForPlayer(player)
	if run then
		finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Medeniyet değişikliği nedeniyle iptal")
	end
end

function DuelService.CleanupPlayer(player: Player)
	local uid = player.UserId
	local run = DuelService.GetActiveDuelForPlayer(player)
	if run then
		finalizeDuel(run, "Cancelled", "Cancelled", nil, nil, "Oyuncu ayrıldığı için düello iptal edildi")
	end
	lastOutcomeByUser[uid] = nil
end

function DuelService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if loopStarted then
		return
	end
	loopStarted = true
	local interval = (Config.DUEL and Config.DUEL.TICK_INTERVAL) or 0.1
	task.spawn(function()
		while true do
			task.wait(interval)
			local runs = {}
			for _, run in pairs(activeDuelsById) do
				table.insert(runs, run)
			end
			for _, run in ipairs(runs) do
				stepDuel(run, interval)
			end
		end
	end)
end

return DuelService
