-- ServerScriptService/Services/SocialService.luau
-- G8.0 Server-Authoritative Social Interaction, Category-Separated Player Comparison & Duel Invite System
-- Uses Roblox UserId/DisplayName directly (no separate account system, no global leaderboard, no arbitrary PowerScore)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local BuildingService = require(script.Parent.BuildingService)
local CombatService = require(script.Parent.CombatService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local PlotService = require(script.Parent.PlotService)
local RNGService = require(script.Parent.RNGService)
local UnitService = require(script.Parent.UnitService)

local SocialService = {}

export type DuelInvite = {
	inviteId: string,
	gameMode: string, -- "ArmyDuel" | "CollectionArena" (locked on invite creation — G9.4-A)
	senderUserId: number,
	senderName: string,
	targetUserId: number,
	targetName: string,
	senderCivRunId: string,
	senderCivGen: number,
	targetCivRunId: string,
	targetCivGen: number,
	state: string, -- "Pending" | "Accepted" | "Declined" | "Cancelled" | "Expired"
	createdAt: number,
	expiresAt: number,
}

export type PlayerComparisonRow = {
	userId: number,
	displayName: string,
	plotId: number?,
	origin: Vector3?,
	mergeCount: number,
	age: number,
	ageName: string,
	playerLevel: number,
	collectionRate: number,
	collectionOwned: number,
	collectionTotal: number,
	buildingCount: number,
	soldierCount: number,
	passiveGoldPerMin: number,
	highestTowerFloor: number,
	controlledTerritories: number,
	duelWins: number,
	duelLosses: number,
	duelDraws: number,
	arenaWins: number,
	arenaLosses: number,
	arenaDraws: number,
	arenaMatchesPlayed: number,
	popUsed: number,
	popCap: number,
}

local invitesById: { [string]: DuelInvite } = {}
local lastInviteSentAt: { [number]: number } = {}
local studioTestPlayers: { [number]: any } = {} -- Studio-only synthetic mock player registry
local studioClockOffset = 0

local sessionValidator: ((number) -> boolean)? = nil
local pvpAllowedProvider: (() -> boolean)? = nil
local modeAllowedProvider: ((any) -> (boolean, string?))? = nil
local territoryCountProvider: ((number) -> number)? = nil
local onInviteAcceptedCallback: ((DuelInvite) -> (boolean, string?, any?))? = nil
local onSocialUpdatedCallback: ((number) -> ())? = nil
local loopStarted = false

local VALID_SORT_CATEGORIES: { [string]: string } = {
	mergeCount = "mergeCount",
	age = "age",
	playerLevel = "playerLevel",
	collectionRate = "collectionRate",
	buildingCount = "buildingCount",
	soldierCount = "soldierCount",
	passiveGoldPerMin = "passiveGoldPerMin",
	highestTowerFloor = "highestTowerFloor",
	controlledTerritories = "controlledTerritories",
	duelWins = "duelWins",
	arenaWins = "arenaWins",
}

local function nowSec(): number
	return os.clock() + studioClockOffset
end

function SocialService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function SocialService.SetPvPAllowedProvider(fn: (() -> boolean)?)
	pvpAllowedProvider = fn
end

function SocialService.SetModeAllowedProvider(fn: ((any) -> (boolean, string?))?)
	modeAllowedProvider = fn
end

local function resolveInviteMode(rawMode: any?): (string?, string?)
	if rawMode == nil then
		return (Config.DUEL and Config.DUEL.DEFAULT_MODE) or "ArmyDuel", nil
	end
	if type(rawMode) == "string" and Config.DUEL and Config.DUEL.MODES and Config.DUEL.MODES[rawMode] then
		return rawMode, nil
	end
	return nil, "Geçersiz arena oyun modu: " .. tostring(rawMode)
end

function SocialService.SetTerritoryCountProvider(fn: ((number) -> number)?)
	territoryCountProvider = fn
end

function SocialService.SetOnInviteAccepted(fn: ((DuelInvite) -> (boolean, string?, any?))?)
	onInviteAcceptedCallback = fn
end

function SocialService.SetOnSocialUpdated(fn: ((number) -> ())?)
	onSocialUpdatedCallback = fn
end

function SocialService.RegisterTestPlayer(mockPlayer: any)
	if RunService:IsStudio() and type(mockPlayer) == "table" and type(mockPlayer.UserId) == "number" then
		studioTestPlayers[mockPlayer.UserId] = mockPlayer
	end
end

function SocialService.UnregisterTestPlayer(userId: number)
	if RunService:IsStudio() then
		studioTestPlayers[userId] = nil
	end
end

function SocialService.AdvanceClockForTest(seconds: number)
	if RunService:IsStudio() and type(seconds) == "number" and seconds > 0 then
		studioClockOffset += seconds
		SocialService.ExpireStaleInvites()
	end
end

function SocialService.ResetTestClock()
	if RunService:IsStudio() then
		studioClockOffset = 0
	end
end

local function findPlayerByUserId(userId: number): any?
	if type(userId) ~= "number" then
		return nil
	end
	local real = Players:GetPlayerByUserId(userId)
	if real then
		return real
	end
	if RunService:IsStudio() then
		return studioTestPlayers[userId]
	end
	return nil
end

local function getAllActivePlayers(): { any }
	local out = {}
	local seen: { [number]: boolean } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		seen[p.UserId] = true
		table.insert(out, p)
	end
	if RunService:IsStudio() then
		for uid, mp in pairs(studioTestPlayers) do
			if not seen[uid] then
				seen[uid] = true
				table.insert(out, mp)
			end
		end
	end
	return out
end

local function isPlayerEligibleForSocial(player: any): boolean
	if not player or type(player.UserId) ~= "number" then
		return false
	end
	if sessionValidator then
		return sessionValidator(player.UserId)
	end
	return PlayerStateService.IsSessionActive(player) and PlayerStateService.IsInitialized(player)
end

local function getPlayerCivContext(player: any): (string?, number)
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	return meta and meta.civilizationRunId or nil, PlayerStateService.GetCivGeneration(player)
end

local function notifyBoth(uidA: number, uidB: number)
	if onSocialUpdatedCallback then
		onSocialUpdatedCallback(uidA)
		if uidB ~= uidA then
			onSocialUpdatedCallback(uidB)
		end
	end
end

-- Lazily expire timed-out pending invites & prune old terminal entries
function SocialService.ExpireStaleInvites(): number
	local now = nowSec()
	local expiredCount = 0
	for id, inv in pairs(invitesById) do
		if inv.state == "Pending" then
			local sender = findPlayerByUserId(inv.senderUserId)
			local target = findPlayerByUserId(inv.targetUserId)
			if now >= inv.expiresAt then
				inv.state = "Expired"
				expiredCount += 1
				notifyBoth(inv.senderUserId, inv.targetUserId)
			elseif not sender or not target then
				inv.state = "Cancelled"
				expiredCount += 1
				notifyBoth(inv.senderUserId, inv.targetUserId)
			else
				local sCid, sGen = getPlayerCivContext(sender)
				local tCid, tGen = getPlayerCivContext(target)
				if sCid ~= inv.senderCivRunId or sGen ~= inv.senderCivGen or tCid ~= inv.targetCivRunId or tGen ~= inv.targetCivGen then
					inv.state = "Cancelled"
					expiredCount += 1
					notifyBoth(inv.senderUserId, inv.targetUserId)
				end
			end
		elseif (now - inv.expiresAt) > 120 then
			invitesById[id] = nil
		end
	end
	return expiredCount
end

-- Build single player's category-separated summary (explicitly NO arbitrary PowerScore)
function SocialService.GetPlayerSummary(player: any): PlayerComparisonRow?
	if not player or type(player.UserId) ~= "number" then
		return nil
	end
	local plot = PlotService.GetPlotForPlayer(player)
	local age = PlayerStateService.GetAge(player)
	local ageDef = Config.AGES[age] or Config.AGES[1]
	local mergeCount = PlayerStateService.GetMergeCount(player)
	local playerLevel = PlayerStateService.GetPlayerLevel(player)
	local rngSum = RNGService.GetSummary(player)
	local colComp = ContentCatalog.ComputeCollectionCompletion(rngSum and rngSum.collection or nil, {
		mergeCount = mergeCount,
		age = age,
	})
	local villageCount = #BuildingService.GetVillageBuildings(player)
	local placedCamps = BuildingService.GetPlacedCampCount(player)
	local placedDefenses = 0
	for _, d in ipairs(BuildingService.GetPlayerDefenses(player)) do
		if not d.pendingPlacement then
			placedDefenses += 1
		end
	end
	local combat = CombatService.GetSummary(player)
	local passive = PassiveIncomeService.GetRateSummary(player)
	local highestFloor = PlayerStateService.GetHighestTowerFloor(player)
	local duelStats = PlayerStateService.GetDuelStats(player)
	local arenaStats = PlayerStateService.GetArenaStats(player)
	local controlledTerritories = if territoryCountProvider then territoryCountProvider(player.UserId) else 0

	return {
		userId = player.UserId,
		displayName = player.DisplayName or player.Name or ("Oyuncu_" .. tostring(player.UserId)),
		plotId = plot and plot.plotId or nil,
		origin = plot and plot.origin or nil,
		mergeCount = mergeCount,
		age = age,
		ageName = ageDef and ageDef.name or ("Çağ " .. tostring(age)),
		playerLevel = playerLevel,
		collectionRate = colComp.percent,
		collectionOwned = colComp.owned,
		collectionTotal = colComp.total,
		buildingCount = villageCount + placedCamps + placedDefenses,
		soldierCount = combat and combat.soldierCount or 0,
		passiveGoldPerMin = math.round(((passive and passive.ratePerMin) or 0) * 10) / 10,
		highestTowerFloor = highestFloor,
		controlledTerritories = controlledTerritories,
		duelWins = duelStats.wins,
		duelLosses = duelStats.losses,
		duelDraws = duelStats.draws,
		arenaWins = arenaStats.arenaWins,
		arenaLosses = arenaStats.arenaLosses,
		arenaDraws = arenaStats.arenaDraws,
		arenaMatchesPlayed = arenaStats.arenaMatchesPlayed,
		popUsed = UnitService.GetPopulationUsed(player),
		popCap = BuildingService.GetPopulationCapacity(player),
	}
end

-- Current-server active player list & category comparison (no global leaderboard / no PowerScore)
function SocialService.GetComparisonList(sortCategory: any?): { PlayerComparisonRow }
	local rows: { PlayerComparisonRow } = {}
	for _, p in ipairs(getAllActivePlayers()) do
		if PlotService.GetPlotForPlayer(p) then
			local row = SocialService.GetPlayerSummary(p)
			if row then
				table.insert(rows, row)
			end
		end
	end
	local key = if type(sortCategory) == "string" and VALID_SORT_CATEGORIES[sortCategory]
		then VALID_SORT_CATEGORIES[sortCategory]
		else "mergeCount"
	table.sort(rows, function(a, b)
		local av = (a :: any)[key] or 0
		local bv = (b :: any)[key] or 0
		if av ~= bv then
			return av > bv
		end
		if a.age ~= b.age then
			return a.age > b.age
		end
		return a.userId < b.userId
	end)
	return rows
end

function SocialService.SendDuelInvite(sender: Player, targetUserId: any, rawGameMode: any?): (boolean, string?, DuelInvite?)
	SocialService.ExpireStaleInvites()
	local gameMode, modeErr = resolveInviteMode(rawGameMode)
	if not gameMode then
		return false, modeErr, nil
	end
	-- G9.2-C F06 / G9.4-A: Enforce PvP & RNG Arena production gates at invite entry point
	if modeAllowedProvider then
		local okMode, mErr = modeAllowedProvider(gameMode)
		if not okMode then
			return false, mErr or "Bu arena modu şu anda kapalı", nil
		end
	elseif pvpAllowedProvider and not pvpAllowedProvider() then
		return false, "PvP düello sistemi üretim ortamında henüz etkinleştirilmedi", nil
	end
	if not isPlayerEligibleForSocial(sender) then
		return false, "Aktif ve geçerli oturum gerekli", nil
	end
	if type(targetUserId) ~= "number" or targetUserId ~= targetUserId or math.floor(targetUserId) ~= targetUserId then
		return false, "Geçersiz hedef oyuncu kimliği", nil
	end
	if sender.UserId == targetUserId then
		return false, "Kendine düello daveti gönderemezsin", nil
	end
	local target = findPlayerByUserId(targetUserId)
	if not target or not isPlayerEligibleForSocial(target) then
		return false, "Hedef oyuncu bu sunucuda aktif değil", nil
	end

	local now = nowSec()
	local socialCfg = Config.SOCIAL or {}
	local cooldown = socialCfg.INVITE_COOLDOWN or 5
	local maxOutgoing = socialCfg.MAX_ACTIVE_OUTGOING_INVITES or 3
	local timeout = socialCfg.DUEL_INVITE_TIMEOUT or 30

	local lastSent = lastInviteSentAt[sender.UserId]
	if lastSent and (now - lastSent) < cooldown then
		local rem = math.ceil(cooldown - (now - lastSent))
		return false, string.format("Çok sık davet gönderiyorsun (%d sn bekle)", math.max(1, rem)), nil
	end

	local activeOutgoing = 0
	for _, inv in pairs(invitesById) do
		if inv.state == "Pending" then
			if inv.senderUserId == sender.UserId then
				activeOutgoing += 1
				if inv.targetUserId == targetUserId then
					return false, "Bu oyuncuya zaten bekleyen bir düello davetin var", nil
				end
			elseif inv.senderUserId == targetUserId and inv.targetUserId == sender.UserId then
				return false, "Bu oyuncudan zaten bekleyen bir davetin var; kabul veya reddet", nil
			end
		end
	end
	if activeOutgoing >= maxOutgoing then
		return false, string.format("Aynı anda en fazla %d bekleyen davet gönderebilirsin", maxOutgoing), nil
	end

	local sCid, sGen = getPlayerCivContext(sender)
	local tCid, tGen = getPlayerCivContext(target)
	if not sCid or not tCid then
		return false, "Oyuncuların aktif medeniyet bağlamı hazır değil", nil
	end

	local inviteId = "Inv_" .. HttpService:GenerateGUID(false)
	local inv: DuelInvite = {
		inviteId = inviteId,
		gameMode = gameMode,
		senderUserId = sender.UserId,
		senderName = sender.DisplayName or sender.Name or tostring(sender.UserId),
		targetUserId = target.UserId,
		targetName = target.DisplayName or target.Name or tostring(target.UserId),
		senderCivRunId = sCid,
		senderCivGen = sGen,
		targetCivRunId = tCid,
		targetCivGen = tGen,
		state = "Pending",
		createdAt = now,
		expiresAt = now + timeout,
	}
	invitesById[inviteId] = inv
	lastInviteSentAt[sender.UserId] = now
	notifyBoth(sender.UserId, target.UserId)
	return true, nil, inv
end

function SocialService.AcceptDuelInvite(accepter: Player, inviteId: any): (boolean, string?, any?)
	SocialService.ExpireStaleInvites()
	-- G9.2-C F06: Enforce PvP production gate at invite acceptance entry point
	if pvpAllowedProvider and not pvpAllowedProvider() then
		return false, "PvP düello sistemi üretim ortamında henüz etkinleştirilmedi", nil
	end
	if not isPlayerEligibleForSocial(accepter) then
		return false, "Aktif ve geçerli oturum gerekli", nil
	end
	if type(inviteId) ~= "string" or inviteId == "" then
		return false, "Geçersiz davet kimliği", nil
	end
	local inv = invitesById[inviteId]
	if not inv then
		return false, "Davet bulunamadı", nil
	end
	-- G9.4-A: Re-check mode access gate using the invite's immutable gameMode
	if modeAllowedProvider then
		local okMode, mErr = modeAllowedProvider(inv.gameMode)
		if not okMode then
			return false, mErr or "Bu arena modu şu anda kapalı", nil
		end
	end
	if inv.targetUserId ~= accepter.UserId then
		return false, "Bu davet sana gönderilmemiş", nil
	end
	if inv.state ~= "Pending" then
		return false, "Bu davet artık geçerli değil (" .. tostring(inv.state) .. ")", nil
	end
	if nowSec() >= inv.expiresAt then
		inv.state = "Expired"
		notifyBoth(inv.senderUserId, inv.targetUserId)
		return false, "Davet süresi doldu", nil
	end

	local sender = findPlayerByUserId(inv.senderUserId)
	if not sender or not isPlayerEligibleForSocial(sender) then
		inv.state = "Cancelled"
		notifyBoth(inv.senderUserId, inv.targetUserId)
		return false, "Daveti gönderen oyuncu artık uygun değil", nil
	end

	-- Verify BOTH players are still in the exact same CivilizationRunId & civGeneration bound to this invite
	local sCid, sGen = getPlayerCivContext(sender)
	local tCid, tGen = getPlayerCivContext(accepter)
	if sCid ~= inv.senderCivRunId or sGen ~= inv.senderCivGen or tCid ~= inv.targetCivRunId or tGen ~= inv.targetCivGen then
		inv.state = "Cancelled"
		notifyBoth(inv.senderUserId, inv.targetUserId)
		return false, "Eski medeniyete ait düello daveti geçersiz", nil
	end

	-- Atomic single-accept transition BEFORE invoking duel creation so concurrent/duplicate accepts NEVER spawn a second duel
	inv.state = "Accepted"

	local duelResult: any = nil
	if onInviteAcceptedCallback then
		local ok, err, info = onInviteAcceptedCallback(inv)
		if not ok then
			inv.state = "Cancelled"
			notifyBoth(inv.senderUserId, inv.targetUserId)
			return false, err or "Düello başlatılamadı", nil
		end
		duelResult = info
	end

	notifyBoth(inv.senderUserId, inv.targetUserId)
	return true, nil, { invite = inv, duel = duelResult }
end

function SocialService.DeclineDuelInvite(decliner: Player, inviteId: any): (boolean, string?)
	SocialService.ExpireStaleInvites()
	if type(inviteId) ~= "string" or inviteId == "" then
		return false, "Geçersiz davet kimliği"
	end
	local inv = invitesById[inviteId]
	if not inv then
		return false, "Davet bulunamadı"
	end
	if inv.targetUserId ~= decliner.UserId then
		return false, "Bu daveti yalnızca alıcı reddedebilir"
	end
	if inv.state ~= "Pending" then
		return false, "Davet zaten sonuçlanmış"
	end
	inv.state = "Declined"
	notifyBoth(inv.senderUserId, inv.targetUserId)
	return true, nil
end

function SocialService.CancelDuelInvite(sender: Player, inviteId: any): (boolean, string?)
	SocialService.ExpireStaleInvites()
	if type(inviteId) ~= "string" or inviteId == "" then
		return false, "Geçersiz davet kimliği"
	end
	local inv = invitesById[inviteId]
	if not inv then
		return false, "Davet bulunamadı"
	end
	if inv.senderUserId ~= sender.UserId then
		return false, "Bu daveti yalnızca gönderen iptal edebilir"
	end
	if inv.state ~= "Pending" then
		return false, "Davet zaten sonuçlanmış"
	end
	inv.state = "Cancelled"
	notifyBoth(inv.senderUserId, inv.targetUserId)
	return true, nil
end

function SocialService.GetInviteById(inviteId: string): DuelInvite?
	SocialService.ExpireStaleInvites()
	return invitesById[inviteId]
end

function SocialService.GetInvitesForPlayer(player: Player): { incoming: { any }, outgoing: { any } }
	SocialService.ExpireStaleInvites()
	local uid = player.UserId
	local now = nowSec()
	local incoming = {}
	local outgoing = {}
	for _, inv in pairs(invitesById) do
		if inv.state == "Pending" then
			local rem = math.max(0, math.ceil(inv.expiresAt - now))
			local dto = {
				inviteId = inv.inviteId,
				gameMode = inv.gameMode or "ArmyDuel",
				senderUserId = inv.senderUserId,
				senderName = inv.senderName,
				targetUserId = inv.targetUserId,
				targetName = inv.targetName,
				state = inv.state,
				remainingSec = rem,
			}
			if inv.targetUserId == uid then
				table.insert(incoming, dto)
			elseif inv.senderUserId == uid then
				table.insert(outgoing, dto)
			end
		end
	end
	return { incoming = incoming, outgoing = outgoing }
end

function SocialService.GetSummary(player: Player, sortCategory: any?)
	local invites = SocialService.GetInvitesForPlayer(player)
	return {
		players = SocialService.GetComparisonList(sortCategory),
		incomingInvites = invites.incoming,
		outgoingInvites = invites.outgoing,
		duelStats = PlayerStateService.GetDuelStats(player),
		arenaStats = PlayerStateService.GetArenaStats(player),
		inviteTimeoutSec = (Config.SOCIAL and Config.SOCIAL.DUEL_INVITE_TIMEOUT) or 30,
	}
end

-- Cancel all pending invites whenever a player changes civilization (Merge / NewWorld)
function SocialService.OnPlayerCivilizationChanged(player: Player)
	local uid = player.UserId
	for _, inv in pairs(invitesById) do
		if inv.state == "Pending" and (inv.senderUserId == uid or inv.targetUserId == uid) then
			inv.state = "Cancelled"
			notifyBoth(inv.senderUserId, inv.targetUserId)
		end
	end
end

function SocialService.CleanupPlayer(player: Player)
	local uid = player.UserId
	lastInviteSentAt[uid] = nil
	for id, inv in pairs(invitesById) do
		if inv.senderUserId == uid or inv.targetUserId == uid then
			if inv.state == "Pending" then
				inv.state = "Cancelled"
				local other = if inv.senderUserId == uid then inv.targetUserId else inv.senderUserId
				if onSocialUpdatedCallback then
					onSocialUpdatedCallback(other)
				end
			end
			invitesById[id] = nil
		end
	end
end

function SocialService.Start()
	if loopStarted then
		return
	end
	loopStarted = true
	-- Single lightweight 2s cleanup loop (no per-invite timers or Heartbeat connections)
	task.spawn(function()
		while true do
			task.wait(2.0)
			SocialService.ExpireStaleInvites()
		end
	end)
end

return SocialService
