-- StarterPlayer/StarterPlayerScripts/HUDController.client.luau
-- Client HUD Coordinator (R2.2 modularization):
-- Owns the single authoritative shared client state table, single Remote/Bindable registry,
-- single RemoteEvent listeners (PlotAssigned, StateUpdated, LeaderboardUpdated, TowerShot),
-- and startup fetch sequence. Delegates panel construction & rendering to HUD/* sub-modules.

local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local CollectionUI = require(script.Parent:WaitForChild("CollectionUI"))
local SkillTreeUI = require(script.Parent:WaitForChild("SkillTreeUI"))
local SharedWorldUI = require(script.Parent:WaitForChild("SharedWorldUI"))

local HUDFolder = script.Parent:WaitForChild("HUD")
local TopBarModule = require(HUDFolder:WaitForChild("TopBarModule"))
local BuildCampTowerPanels = require(HUDFolder:WaitForChild("BuildCampTowerPanels"))
local WorkerArmyPanels = require(HUDFolder:WaitForChild("WorkerArmyPanels"))
local KingEncounterTradePanels = require(HUDFolder:WaitForChild("KingEncounterTradePanels"))
local MergeWorldRngPanels = require(HUDFolder:WaitForChild("MergeWorldRngPanels"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local remotes = {
	plotAssignedEvent = Remotes:WaitForChild("PlotAssigned") :: RemoteEvent,
	stateUpdatedEvent = Remotes:WaitForChild("StateUpdated") :: RemoteEvent,
	towerShotEvent = Remotes:WaitForChild("TowerShot") :: RemoteEvent,
	leaderboardUpdatedEvent = Remotes:WaitForChild("LeaderboardUpdated") :: RemoteEvent,
	requestPlotInfoFunc = Remotes:WaitForChild("RequestPlotInfo") :: RemoteFunction,
	requestStateFunc = Remotes:WaitForChild("RequestState") :: RemoteFunction,
	requestLeaderboardFunc = Remotes:WaitForChild("RequestLeaderboard") :: RemoteFunction,
	assignWorkerFunc = Remotes:WaitForChild("AssignWorker") :: RemoteFunction,
	recruitWorkerFunc = Remotes:WaitForChild("RecruitWorker") :: RemoteFunction,
	advanceAgeFunc = Remotes:WaitForChild("AdvanceAge") :: RemoteFunction,
	trainSoldierFunc = Remotes:WaitForChild("TrainSoldier") :: RemoteFunction,
	attackCampFunc = Remotes:WaitForChild("AttackCamp") :: RemoteFunction,
	upgradeBuildingFunc = Remotes:WaitForChild("UpgradeBuilding") :: RemoteFunction,
	issueUnitCommandFunc = Remotes:WaitForChild("IssueUnitCommand") :: RemoteFunction,
	simpleWorkerAdjustFunc = Remotes:WaitForChild("SimpleWorkerAdjust") :: RemoteFunction,
	simpleAutoBalanceFunc = Remotes:WaitForChild("SimpleAutoBalance") :: RemoteFunction,
	rollKeepVariantFunc = Remotes:WaitForChild("RollKeepVariant") :: RemoteFunction,
	equipKeepVariantFunc = Remotes:WaitForChild("EquipKeepVariant") :: RemoteFunction,
	unlockVariantWithShardsFunc = Remotes:WaitForChild("UnlockVariantWithShards") :: RemoteFunction,
	rollEquipmentFunc = Remotes:WaitForChild("RollEquipment") :: RemoteFunction,
	equipItemFunc = Remotes:WaitForChild("EquipItem") :: RemoteFunction,
	rollTableFunc = Remotes:WaitForChild("RollTable") :: RemoteFunction,
	equipKingFunc = Remotes:WaitForChild("EquipKing") :: RemoteFunction,
	kingGatherFunc = Remotes:WaitForChild("KingGather") :: RemoteFunction,
	kingAttackFunc = Remotes:WaitForChild("KingAttack") :: RemoteFunction,
	kingUseAbilityFunc = Remotes:WaitForChild("KingUseAbility") :: RemoteFunction,
	startEncounterFunc = Remotes:WaitForChild("StartEncounter") :: RemoteFunction,
	advanceEncounterStageFunc = Remotes:WaitForChild("AdvanceEncounterStage") :: RemoteFunction,
	leaveEncounterFunc = Remotes:WaitForChild("LeaveEncounter") :: RemoteFunction,
	requestEncounterStateFunc = Remotes:WaitForChild("RequestEncounterState") :: RemoteFunction,
	executeTradeFunc = Remotes:WaitForChild("ExecuteTrade") :: RemoteFunction,
	startProductionJobFunc = Remotes:WaitForChild("StartProductionJob") :: RemoteFunction,
	pauseProductionJobFunc = Remotes:WaitForChild("PauseProductionJob") :: RemoteFunction,
	resumeProductionJobFunc = Remotes:WaitForChild("ResumeProductionJob") :: RemoteFunction,
	campAdjustWorkerFunc = Remotes:WaitForChild("CampAdjustWorker") :: RemoteFunction,
	campAdjustGuardFunc = Remotes:WaitForChild("CampAdjustGuard") :: RemoteFunction,
	toggleCampActiveFunc = Remotes:WaitForChild("ToggleCampActive") :: RemoteFunction,
	upgradeSkillFunc = Remotes:WaitForChild("UpgradeSkill") :: RemoteFunction,
	requestNewWorldFunc = Remotes:WaitForChild("RequestNewWorld") :: RemoteFunction,
	requestMergeFunc = Remotes:WaitForChild("RequestMerge") :: RemoteFunction,
	demolishBuildingFunc = Remotes:WaitForChild("DemolishBuilding") :: RemoteFunction,
	moveBuildingFunc = Remotes:WaitForChild("MoveBuilding") :: RemoteFunction,
	dismissWorkerFunc = Remotes:WaitForChild("DismissWorker") :: RemoteFunction,
	dismissSoldierFunc = Remotes:WaitForChild("DismissSoldier") :: RemoteFunction,
}

local campSelectedEventInst = script.Parent:FindFirstChild("CampSelectedEvent")
if not campSelectedEventInst then
	campSelectedEventInst = Instance.new("BindableEvent")
	campSelectedEventInst.Name = "CampSelectedEvent"
	campSelectedEventInst.Parent = script.Parent
end

local defenseSelectedEventInst = script.Parent:FindFirstChild("DefenseSelectedEvent")
if not defenseSelectedEventInst then
	defenseSelectedEventInst = Instance.new("BindableEvent")
	defenseSelectedEventInst.Name = "DefenseSelectedEvent"
	defenseSelectedEventInst.Parent = script.Parent
end

local events = {
	focusEvent = script.Parent:WaitForChild("FocusPlotEvent") :: BindableEvent,
	cellSelectedEvent = script.Parent:WaitForChild("CellSelectedEvent") :: BindableEvent,
	buildModeEvent = script.Parent:WaitForChild("BuildModeEvent") :: BindableEvent,
	feedbackEvent = script.Parent:WaitForChild("FeedbackEvent") :: BindableEvent,
	controlModeEvent = script.Parent:WaitForChild("ControlModeEvent") :: BindableEvent,
	kingModeEvent = script.Parent:WaitForChild("KingModeEvent") :: BindableEvent,
	campSelectedEvent = campSelectedEventInst :: BindableEvent,
	defenseSelectedEvent = defenseSelectedEventInst :: BindableEvent,
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "IdleKingdomsHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.Parent = playerGui

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

-- Single authoritative shared client state table owned exclusively by HUDController (R2.2 invariant).
local state = {
	currentPlotId = nil :: number?,
	currentState = {
		resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0 },
		passiveGold = { ratePerMin = 0, baseRatePerMin = 0, bonusPct = 0, taxationUnlocked = false },
		buildingDetails = {},
		popUsed = 0,
		popCap = 4,
		age = 1,
		ageName = "Yerleşim Çağı",
	} :: any,
	currentControlMode = "Simple",
	isKingActive = false,
	selectedHouseId = nil :: string?,
	selectedBuildingId = nil :: string?,
	pendingDemolishConfirmId = nil :: string?,
	pendingMoveBuildingId = nil :: string?,
	selectedCampId = nil :: string?,
	selectedDefenseId = nil :: string?,
	firstPendingCampId = nil :: string?,
	selectedHouseVariantId = "StandardHouse",
	selectedLumberVariantId = "StandardLumberCamp",
	selectedMiningVariantId = "StandardMiningCamp",
	selectedTowerVariantId = "StandardArcherTower",
	selectedMageTowerVariantId = "StandardMageTower",
	selectedWorkerVariantId = "StandardWorker",
	selectedInfantryVariantId = "StandardInfantry",
	selectedCavalryVariantId = "StandardCavalry",
	selectedArcherVariantId = "StandardArcher",
	selectedMageVariantId = "StandardMage",
	mergeBusy = false,
	newWorldBusy = false,
}

local panels: { [string]: (() -> ())? } = {}

local ctx: any = {
	screenGui = screenGui,
	topActionBar = nil,
	shared = {
		Config = Config,
		ContentCatalog = ContentCatalog,
	},
	services = {
		HttpService = HttpService,
		UserInputService = UserInputService,
	},
	remotes = remotes,
	events = events,
	widgets = {
		CollectionUI = CollectionUI,
		SkillTreeUI = SkillTreeUI,
	},
	state = state,
	panels = panels,
	helpers = {
		addCorner = addCorner,
		formatUpgradeCost = TopBarModule.FormatUpgradeCost,
		getOwnedVariants = BuildCampTowerPanels.GetOwnedVariants,
		setInfoText = function(_text: string, _color: Color3?) end,
	},
}

-- Mount sub-modules in deterministic order (TopBar first so topActionBar is ready for action buttons)
local topBarMod = TopBarModule.Mount(ctx)
ctx.topActionBar = topBarMod.topActionBar
ctx.helpers.setInfoText = topBarMod.setInfoText

local buildCampTowerMod = BuildCampTowerPanels.Mount(ctx)
local workerArmyMod = WorkerArmyPanels.Mount(ctx)
local kingEncounterTradeMod = KingEncounterTradePanels.Mount(ctx)
local mergeWorldRngMod = MergeWorldRngPanels.Mount(ctx)

-- Bind cross-panel visibility helpers once (zero forward-reference globals, zero leaking connections)
panels.closeCompetitionPanel = topBarMod.closeCompetitionPanel
panels.closeBuildPanel = buildCampTowerMod.closeBuildPanel
panels.closeWorkerPanel = workerArmyMod.closeWorkerPanel
panels.closeArmyPanel = workerArmyMod.closeArmyPanel
panels.closeRngPanel = mergeWorldRngMod.closeRngPanel
panels.closeEquipPanel = mergeWorldRngMod.closeEquipPanel

local sharedWorldWidget: any = nil

local function refreshTopBarAndContext()
	topBarMod.refreshTopBar()
	buildCampTowerMod.refreshBuildCounts()
	buildCampTowerMod.refreshCampPanel()
	buildCampTowerMod.refreshTowerPanel()
	buildCampTowerMod.refreshUpgradeButton()
	buildCampTowerMod.refreshPendingCampButton()
end

local function applyPlotData(plotData: any)
	if plotData and plotData.plotId then
		state.currentPlotId = plotData.plotId
		refreshTopBarAndContext()
	end
end

local function applyState(st: any)
	if not st then
		return
	end
	state.currentState = st
	if st.sessionBlocked then
		topBarMod.setSessionBlocked(st)
		return
	end
	if st.plotId then
		state.currentPlotId = st.plotId
	end
	refreshTopBarAndContext()
	workerArmyMod.refreshWorkerRecruitUI()
	workerArmyMod.refreshSoldierVariantUI()
	buildCampTowerMod.refreshBuildingVariantUI()
	workerArmyMod.refreshWorkerList()
	topBarMod.collectionWidget.Refresh(state.currentState)
	mergeWorldRngMod.refreshRngAndEquipment()
	kingEncounterTradeMod.refreshKingButtonAndCooldowns()
	workerArmyMod.refreshArmyPanel()
	mergeWorldRngMod.refreshMergePanel()
	mergeWorldRngMod.refreshWorldPanel()
	kingEncounterTradeMod.refreshEncounterPanel()
	kingEncounterTradeMod.refreshTradeProdPanel()
	if sharedWorldWidget then
		sharedWorldWidget.update(st)
	end
	if st.offlineGain and (st.offlineGain.Wood > 0 or st.offlineGain.Stone > 0 or st.offlineGain.Food > 0) then
		events.feedbackEvent:Fire({
			ok = true,
			text = string.format("Çevrim dışı kazanç: +%d Odun, +%d Taş, +%d Gıda", st.offlineGain.Wood, st.offlineGain.Stone, st.offlineGain.Food),
		})
	end
end

sharedWorldWidget = SharedWorldUI.Mount({
	screenGui = screenGui,
	topActionBar = topBarMod.topActionBar,
	focusEvent = events.focusEvent,
	feedbackEvent = events.feedbackEvent,
	onStateReceived = applyState,
})

-- Cosmetic tower arrow tracer (visual only; server authorizes all damage — W5 Section 16)
remotes.towerShotEvent.OnClientEvent:Connect(function(fromPos: Vector3, toPos: Vector3)
	if typeof(fromPos) ~= "Vector3" or typeof(toPos) ~= "Vector3" then return end
	local delta = toPos - fromPos
	local len = delta.Magnitude
	if len < 0.5 then return end
	local beam = Instance.new("Part")
	beam.Name = "TowerArrowTracer"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 228, 128)
	beam.Size = Vector3.new(0.22, 0.22, len)
	beam.CFrame = CFrame.lookAt(fromPos + delta * 0.5, toPos)
	beam.Parent = workspace
	Debris:AddItem(beam, 0.14)
end)

task.spawn(function()
	local ok, info = pcall(function()
		return remotes.requestPlotInfoFunc:InvokeServer()
	end)
	if ok and info and info.myPlot then
		applyPlotData(info.myPlot)
	end
	local ok2, st = pcall(function()
		return remotes.requestStateFunc:InvokeServer()
	end)
	if ok2 and st then
		applyState(st)
	end
	local ok3, rows = pcall(function()
		return remotes.requestLeaderboardFunc:InvokeServer()
	end)
	if ok3 and rows then
		topBarMod.refreshLeaderboard(rows)
	end
end)

remotes.plotAssignedEvent.OnClientEvent:Connect(applyPlotData)
remotes.stateUpdatedEvent.OnClientEvent:Connect(applyState)
remotes.leaderboardUpdatedEvent.OnClientEvent:Connect(topBarMod.refreshLeaderboard)
