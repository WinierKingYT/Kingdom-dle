-- StarterPlayer/StarterPlayerScripts/HUDController.client.luau
-- S2 HUD: resources, population capacity, build panel, selection/feedback readout, [Köye Dön]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local plotAssignedEvent = Remotes:WaitForChild("PlotAssigned") :: RemoteEvent
local stateUpdatedEvent = Remotes:WaitForChild("StateUpdated") :: RemoteEvent
local requestPlotInfoFunc = Remotes:WaitForChild("RequestPlotInfo") :: RemoteFunction
local requestStateFunc = Remotes:WaitForChild("RequestState") :: RemoteFunction
local assignWorkerFunc = Remotes:WaitForChild("AssignWorker") :: RemoteFunction
local recruitWorkerFunc = Remotes:WaitForChild("RecruitWorker") :: RemoteFunction
local advanceAgeFunc = Remotes:WaitForChild("AdvanceAge") :: RemoteFunction
local trainSoldierFunc = Remotes:WaitForChild("TrainSoldier") :: RemoteFunction
local attackCampFunc = Remotes:WaitForChild("AttackCamp") :: RemoteFunction
local upgradeBuildingFunc = Remotes:WaitForChild("UpgradeBuilding") :: RemoteFunction
local issueUnitCommandFunc = Remotes:WaitForChild("IssueUnitCommand") :: RemoteFunction
local simpleWorkerAdjustFunc = Remotes:WaitForChild("SimpleWorkerAdjust") :: RemoteFunction
local simpleAutoBalanceFunc = Remotes:WaitForChild("SimpleAutoBalance") :: RemoteFunction
local rollKeepVariantFunc = Remotes:WaitForChild("RollKeepVariant") :: RemoteFunction
local equipKeepVariantFunc = Remotes:WaitForChild("EquipKeepVariant") :: RemoteFunction
local unlockVariantWithShardsFunc = Remotes:WaitForChild("UnlockVariantWithShards") :: RemoteFunction
local rollEquipmentFunc = Remotes:WaitForChild("RollEquipment") :: RemoteFunction
local equipItemFunc = Remotes:WaitForChild("EquipItem") :: RemoteFunction
local rollTableFunc = Remotes:WaitForChild("RollTable") :: RemoteFunction
local equipKingFunc = Remotes:WaitForChild("EquipKing") :: RemoteFunction
local CollectionUI = require(script.Parent:WaitForChild("CollectionUI"))
local kingGatherFunc = Remotes:WaitForChild("KingGather") :: RemoteFunction
local kingAttackFunc = Remotes:WaitForChild("KingAttack") :: RemoteFunction
local kingUseAbilityFunc = Remotes:WaitForChild("KingUseAbility") :: RemoteFunction
local startEncounterFunc = Remotes:WaitForChild("StartEncounter") :: RemoteFunction
local advanceEncounterStageFunc = Remotes:WaitForChild("AdvanceEncounterStage") :: RemoteFunction
local leaveEncounterFunc = Remotes:WaitForChild("LeaveEncounter") :: RemoteFunction
local requestEncounterStateFunc = Remotes:WaitForChild("RequestEncounterState") :: RemoteFunction
local executeTradeFunc = Remotes:WaitForChild("ExecuteTrade") :: RemoteFunction
local startProductionJobFunc = Remotes:WaitForChild("StartProductionJob") :: RemoteFunction
local pauseProductionJobFunc = Remotes:WaitForChild("PauseProductionJob") :: RemoteFunction
local resumeProductionJobFunc = Remotes:WaitForChild("ResumeProductionJob") :: RemoteFunction
local campAdjustWorkerFunc = Remotes:WaitForChild("CampAdjustWorker") :: RemoteFunction
local campAdjustGuardFunc = Remotes:WaitForChild("CampAdjustGuard") :: RemoteFunction
local toggleCampActiveFunc = Remotes:WaitForChild("ToggleCampActive") :: RemoteFunction
local towerShotEvent = Remotes:WaitForChild("TowerShot") :: RemoteEvent
local Debris = game:GetService("Debris")
local upgradeSkillFunc = Remotes:WaitForChild("UpgradeSkill") :: RemoteFunction
local SkillTreeUI = require(script.Parent:WaitForChild("SkillTreeUI"))
local SharedWorldUI = require(script.Parent:WaitForChild("SharedWorldUI"))
local requestLeaderboardFunc = Remotes:WaitForChild("RequestLeaderboard") :: RemoteFunction
local leaderboardUpdatedEvent = Remotes:WaitForChild("LeaderboardUpdated") :: RemoteEvent
local requestNewWorldFunc = Remotes:WaitForChild("RequestNewWorld") :: RemoteFunction
local requestMergeFunc = Remotes:WaitForChild("RequestMerge") :: RemoteFunction
local demolishBuildingFunc = Remotes:WaitForChild("DemolishBuilding") :: RemoteFunction
local moveBuildingFunc = Remotes:WaitForChild("MoveBuilding") :: RemoteFunction
local dismissWorkerFunc = Remotes:WaitForChild("DismissWorker") :: RemoteFunction
local dismissSoldierFunc = Remotes:WaitForChild("DismissSoldier") :: RemoteFunction
local HttpService = game:GetService("HttpService")

local focusEvent = script.Parent:WaitForChild("FocusPlotEvent") :: BindableEvent
local cellSelectedEvent = script.Parent:WaitForChild("CellSelectedEvent") :: BindableEvent
local buildModeEvent = script.Parent:WaitForChild("BuildModeEvent") :: BindableEvent
local feedbackEvent = script.Parent:WaitForChild("FeedbackEvent") :: BindableEvent
local controlModeEvent = script.Parent:WaitForChild("ControlModeEvent") :: BindableEvent
local kingModeEvent = script.Parent:WaitForChild("KingModeEvent") :: BindableEvent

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

-- Top resource & plot bar
local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(1, -24, 0, 46)
topBar.Position = UDim2.new(0, 12, 0, 10)
topBar.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
topBar.BackgroundTransparency = 0.16
topBar.Parent = screenGui
addCorner(topBar, 10)

local topLabel = Instance.new("TextLabel")
topLabel.Name = "StatusText"
topLabel.Size = UDim2.new(1, -24, 1, 0)
topLabel.Position = UDim2.new(0, 12, 0, 0)
topLabel.BackgroundTransparency = 1
topLabel.TextXAlignment = Enum.TextXAlignment.Left
topLabel.Font = Enum.Font.GothamSemibold
topLabel.TextSize = 15
topLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
topLabel.Text = "Yerleşim | Odun: -- | Taş: -- | Nüfus: 0/4"
topLabel.Parent = topBar

-- Contextual [Yükselt Lv.2] button (shown when own Lv.1 House is selected)
local upgradeBtn = Instance.new("TextButton")
upgradeBtn.Name = "UpgradeHouseButton"
upgradeBtn.Size = UDim2.new(0, 230, 0, 42)
upgradeBtn.Position = UDim2.new(0, 12, 1, -106)
upgradeBtn.BackgroundColor3 = Color3.fromRGB(58, 124, 214)
upgradeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
upgradeBtn.Font = Enum.Font.GothamBold
upgradeBtn.TextSize = 13
upgradeBtn.Text = "Evi Yükselt Lv.2 (60 Odun, 25 Taş)"
upgradeBtn.Visible = false
upgradeBtn.Parent = screenGui
addCorner(upgradeBtn, 8)

-- G9.3-A Minimal confirmed demolition button (two-click confirm, 0 refund)
local demolishBtn = Instance.new("TextButton")
demolishBtn.Name = "DemolishBuildingButton"
demolishBtn.Size = UDim2.new(0, 170, 0, 38)
demolishBtn.Position = UDim2.new(0, 330, 1, -104)
demolishBtn.BackgroundColor3 = Color3.fromRGB(168, 52, 52)
demolishBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
demolishBtn.Font = Enum.Font.GothamBold
demolishBtn.TextSize = 12
demolishBtn.Text = "Binayı Yık (0 İade)"
demolishBtn.Visible = false
demolishBtn.Parent = screenGui
addCorner(demolishBtn, 8)

-- G9.3-B Minimal village building move toggle button (click Taşı, then click target cell on own plot)
local moveBldBtn = Instance.new("TextButton")
moveBldBtn.Name = "MoveBuildingButton"
moveBldBtn.Size = UDim2.new(0, 140, 0, 38)
moveBldBtn.Position = UDim2.new(0, 508, 1, -104)
moveBldBtn.BackgroundColor3 = Color3.fromRGB(52, 134, 168)
moveBldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
moveBldBtn.Font = Enum.Font.GothamBold
moveBldBtn.TextSize = 12
moveBldBtn.Text = "Binayı Taşı"
moveBldBtn.Visible = false
moveBldBtn.Parent = screenGui
addCorner(moveBldBtn, 8)

-- Responsive Top Action Bar (G5.4 Section 27: prevents 790px horizontal overflow on narrow/mobile viewports while keeping all button names intact)
local topActionBar = Instance.new("Frame")
topActionBar.Name = "TopActionBar"
topActionBar.Size = UDim2.new(1, -24, 0, 34)
topActionBar.Position = UDim2.new(0, 12, 0, 62)
topActionBar.BackgroundTransparency = 1
topActionBar.Parent = screenGui

local topActionLayout = Instance.new("UIListLayout")
topActionLayout.FillDirection = Enum.FillDirection.Horizontal
topActionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
topActionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
topActionLayout.SortOrder = Enum.SortOrder.LayoutOrder
topActionLayout.Padding = UDim.new(0, 4)
topActionLayout.Parent = topActionBar

-- Character Equipment panel (top-right toggle, G4)
local equipBtn = Instance.new("TextButton")
equipBtn.Name = "EquipmentToggleButton"
equipBtn.LayoutOrder = 2
equipBtn.Size = UDim2.new(0, 74, 0, 32)
equipBtn.BackgroundColor3 = Color3.fromRGB(64, 96, 138)
equipBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
equipBtn.Font = Enum.Font.GothamBold
equipBtn.TextSize = 12
equipBtn.Text = "Ekipman"
equipBtn.Parent = topActionBar
addCorner(equipBtn, 8)

local equipPanel = Instance.new("Frame")
equipPanel.Name = "EquipmentPanel"
equipPanel.Size = UDim2.new(0, 310, 0, 290)
equipPanel.Position = UDim2.new(1, -322, 0, 104)
equipPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
equipPanel.BackgroundTransparency = 0.1
equipPanel.Visible = false
equipPanel.Parent = screenGui
addCorner(equipPanel, 10)

local kingStatsLabel = Instance.new("TextLabel")
kingStatsLabel.Size = UDim2.new(1, -16, 0, 24)
kingStatsLabel.Position = UDim2.new(0, 8, 0, 6)
kingStatsLabel.BackgroundTransparency = 1
kingStatsLabel.Font = Enum.Font.GothamBold
kingStatsLabel.TextSize = 12
kingStatsLabel.TextColor3 = Color3.fromRGB(255, 236, 178)
kingStatsLabel.Text = "Can: 100/100 · Hasar: 18 · Savunma: 0"
kingStatsLabel.Parent = equipPanel

local rollEquipBtn = Instance.new("TextButton")
rollEquipBtn.Size = UDim2.new(1, -16, 0, 32)
rollEquipBtn.Position = UDim2.new(0, 8, 0, 32)
rollEquipBtn.BackgroundColor3 = Color3.fromRGB(148, 68, 206)
rollEquipBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
rollEquipBtn.Font = Enum.Font.GothamBold
rollEquipBtn.TextSize = 12
rollEquipBtn.Text = "Ekipman Roll (25 Odun, 20 Taş)"
rollEquipBtn.Parent = equipPanel
addCorner(rollEquipBtn, 6)

local equipButtons: { [string]: TextButton } = {}
local EQUIP_ORDER = { "WoodenSword", "IronSword", "RoyalSword", "LeatherArmor", "IronArmor", "RoyalArmor" }
for idx, eid in ipairs(EQUIP_ORDER) do
	local def = Config.RNG.EQUIPMENT[eid]
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -16, 0, 32)
	b.Position = UDim2.new(0, 8, 0, 70 + (idx - 1) * 35)
	b.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
	b.TextColor3 = Color3.fromRGB(240, 244, 250)
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 11
	b.Text = def.name .. " (" .. def.bonusText .. ")"
	b.Parent = equipPanel
	addCorner(b, 6)
	b.Activated:Connect(function()
		local ok, res = pcall(function() return equipItemFunc:InvokeServer(def.category, eid) end)
		if ok and res and res.ok then
			feedbackEvent:Fire({ ok = true, text = def.name .. " kuşanıldı!" })
		else
			feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Kuşanılamadı" })
		end
	end)
	equipButtons[eid] = b
end

equipBtn.Activated:Connect(function()
	compPanel.Visible = false
	rngPanel.Visible = false
	equipPanel.Visible = not equipPanel.Visible
end)

rollEquipBtn.Activated:Connect(function()
	local reqId = HttpService:GenerateGUID(false)
	local civId = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
	local ok, res = pcall(function() return rollEquipmentFunc:InvokeServer(reqId, civId) end)
	if ok and res and res.ok and res.roll then
		local r = res.roll
		feedbackEvent:Fire({
			ok = true,
			text = if r.isDuplicate
				then string.format("Ekipman: %s (Tekrar · +%d Parça)", r.variantName, r.shardsGained)
				else string.format("Yeni Ekipman: %s (%s)!", r.variantName, r.rarity),
		})
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Ekipman Roll başarısız" })
	end
end)

-- Playable King toggle button (independent of Simple/RTS mode)
local kingBtn = Instance.new("TextButton")
kingBtn.Name = "KingModeButton"
kingBtn.LayoutOrder = 3
kingBtn.Size = UDim2.new(0, 108, 0, 32)
kingBtn.BackgroundColor3 = Color3.fromRGB(98, 42, 152)
kingBtn.TextColor3 = Color3.fromRGB(255, 244, 210)
kingBtn.Font = Enum.Font.GothamBold
kingBtn.TextSize = 11
kingBtn.Text = "Kral: Kapalı (K)"
kingBtn.Parent = topActionBar
addCorner(kingBtn, 8)

local kingGatherBtn = Instance.new("TextButton")
kingGatherBtn.Name = "KingGatherButton"
kingGatherBtn.Size = UDim2.new(0, 146, 0, 42)
kingGatherBtn.Position = UDim2.new(0.5, -73, 1, -110)
kingGatherBtn.BackgroundColor3 = Color3.fromRGB(118, 48, 178)
kingGatherBtn.TextColor3 = Color3.fromRGB(255, 240, 182)
kingGatherBtn.Font = Enum.Font.GothamBold
kingGatherBtn.TextSize = 14
kingGatherBtn.Text = "Kaynak Topla (E)"
kingGatherBtn.Visible = false
kingGatherBtn.Parent = screenGui
addCorner(kingGatherBtn, 10)

local kingAttackBtn = Instance.new("TextButton")
kingAttackBtn.Name = "KingAttackButton"
kingAttackBtn.Size = UDim2.new(0, 126, 0, 42)
kingAttackBtn.Position = UDim2.new(0.5, 82, 1, -110)
kingAttackBtn.BackgroundColor3 = Color3.fromRGB(186, 52, 52)
kingAttackBtn.TextColor3 = Color3.fromRGB(255, 240, 220)
kingAttackBtn.Font = Enum.Font.GothamBold
kingAttackBtn.TextSize = 14
kingAttackBtn.Text = "Saldır (F)"
kingAttackBtn.Visible = false
kingAttackBtn.Parent = screenGui
addCorner(kingAttackBtn, 10)

-- G6.0 / G6.3 Minimal King Ability Bar (visible when King mode or active Encounter is running)
local kingAbilityBar = Instance.new("Frame")
kingAbilityBar.Name = "KingAbilityBar"
kingAbilityBar.Size = UDim2.new(0, 396, 0, 34)
kingAbilityBar.Position = UDim2.new(0.5, -198, 1, -152)
kingAbilityBar.BackgroundTransparency = 1
kingAbilityBar.Visible = false
kingAbilityBar.Parent = screenGui

local abilitySpecs = {
	{ id = "HeavyAttack", label = "Ağır (1)", key = Enum.KeyCode.One, x = 0, color = Color3.fromRGB(196, 86, 44) },
	{ id = "Dash", label = "Atıl (2)", key = Enum.KeyCode.Two, x = 100, color = Color3.fromRGB(52, 134, 198) },
	{ id = "AreaStrike", label = "Alan (3)", key = Enum.KeyCode.Three, x = 200, color = Color3.fromRGB(154, 64, 196) },
	{ id = "Guard", label = "Siper (4)", key = Enum.KeyCode.Four, x = 300, color = Color3.fromRGB(54, 152, 98) },
}
local kingAbilityButtons: { [string]: TextButton } = {}
local function doKingAbility(abilityId: string)
	local ok, res = pcall(function()
		return kingUseAbilityFunc:InvokeServer(abilityId)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = "Kral yeteneği kullanıldı: " .. abilityId })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yetenek kullanılamadı" })
	end
end
for _, sp in ipairs(abilitySpecs) do
	local abBtn = Instance.new("TextButton")
	abBtn.Name = "KingAbility_" .. sp.id
	abBtn.Size = UDim2.new(0, 94, 0, 32)
	abBtn.Position = UDim2.new(0, sp.x, 0, 0)
	abBtn.BackgroundColor3 = sp.color
	abBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	abBtn.Font = Enum.Font.GothamBold
	abBtn.TextSize = 11
	abBtn.Text = sp.label
	abBtn.Parent = kingAbilityBar
	addCorner(abBtn, 7)
	abBtn.Activated:Connect(function()
		doKingAbility(sp.id)
	end)
	kingAbilityButtons[sp.id] = abBtn
end

-- G6.3 Minimal Encounter (Dungeon & Battle Tower) toggle & panel
local encounterToggleBtn = Instance.new("TextButton")
encounterToggleBtn.Name = "EncounterToggleButton"
encounterToggleBtn.LayoutOrder = 9
encounterToggleBtn.Size = UDim2.new(0, 64, 0, 32)
encounterToggleBtn.BackgroundColor3 = Color3.fromRGB(146, 52, 62)
encounterToggleBtn.TextColor3 = Color3.fromRGB(255, 240, 232)
encounterToggleBtn.Font = Enum.Font.GothamBold
encounterToggleBtn.TextSize = 11
encounterToggleBtn.Text = "Zindan"
encounterToggleBtn.Parent = topActionBar
addCorner(encounterToggleBtn, 8)

local encounterPanel = Instance.new("Frame")
encounterPanel.Name = "EncounterPanel"
encounterPanel.Size = UDim2.new(0, 320, 0, 300)
encounterPanel.Position = UDim2.new(1, -332, 0, 104)
encounterPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
encounterPanel.BackgroundTransparency = 0.08
encounterPanel.Visible = false
encounterPanel.Parent = screenGui
addCorner(encounterPanel, 10)

local encHeaderLbl = Instance.new("TextLabel")
encHeaderLbl.Size = UDim2.new(1, -16, 0, 38)
encHeaderLbl.Position = UDim2.new(0, 8, 0, 6)
encHeaderLbl.BackgroundTransparency = 1
encHeaderLbl.TextXAlignment = Enum.TextXAlignment.Left
encHeaderLbl.TextWrapped = true
encHeaderLbl.Font = Enum.Font.GothamBold
encHeaderLbl.TextSize = 11
encHeaderLbl.TextColor3 = Color3.fromRGB(255, 236, 178)
encHeaderLbl.Text = "Seviye 1 · XP: 0/100 (+%0) · Kule Rekoru: Kat 0"
encHeaderLbl.Parent = encounterPanel

local startDungeonBtn = Instance.new("TextButton")
startDungeonBtn.Name = "StartBanditHideoutButton"
startDungeonBtn.Size = UDim2.new(1, -16, 0, 34)
startDungeonBtn.Position = UDim2.new(0, 8, 0, 48)
startDungeonBtn.BackgroundColor3 = Color3.fromRGB(168, 66, 52)
startDungeonBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
startDungeonBtn.Font = Enum.Font.GothamBold
startDungeonBtn.TextSize = 11
startDungeonBtn.Text = "Haydut Sığınağı (Çağ 2)"
startDungeonBtn.Parent = encounterPanel
addCorner(startDungeonBtn, 7)

local startTowerBtn = Instance.new("TextButton")
startTowerBtn.Name = "StartBattleTowerButton"
startTowerBtn.Size = UDim2.new(1, -16, 0, 34)
startTowerBtn.Position = UDim2.new(0, 8, 0, 88)
startTowerBtn.BackgroundColor3 = Color3.fromRGB(108, 62, 168)
startTowerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
startTowerBtn.Font = Enum.Font.GothamBold
startTowerBtn.TextSize = 11
startTowerBtn.Text = "Savaş Kulesi (Merge 1 · Çağ 2)"
startTowerBtn.Parent = encounterPanel
addCorner(startTowerBtn, 7)

local encStatusLbl = Instance.new("TextLabel")
encStatusLbl.Name = "EncounterStatusLabel"
encStatusLbl.Size = UDim2.new(1, -16, 0, 84)
encStatusLbl.Position = UDim2.new(0, 8, 0, 128)
encStatusLbl.BackgroundColor3 = Color3.fromRGB(30, 36, 48)
encStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
encStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
encStatusLbl.TextWrapped = true
encStatusLbl.Font = Enum.Font.GothamSemibold
encStatusLbl.TextSize = 11
encStatusLbl.TextColor3 = Color3.fromRGB(232, 238, 248)
encStatusLbl.Text = "Aktif karşılaşma yok."
encStatusLbl.Parent = encounterPanel
addCorner(encStatusLbl, 6)

local encAdvanceBtn = Instance.new("TextButton")
encAdvanceBtn.Name = "AdvanceEncounterStageButton"
encAdvanceBtn.Size = UDim2.new(0.47, 0, 0, 32)
encAdvanceBtn.Position = UDim2.new(0, 8, 0, 218)
encAdvanceBtn.BackgroundColor3 = Color3.fromRGB(54, 152, 86)
encAdvanceBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
encAdvanceBtn.Font = Enum.Font.GothamBold
encAdvanceBtn.TextSize = 11
encAdvanceBtn.Text = "Sonraki Kat"
encAdvanceBtn.Visible = false
encAdvanceBtn.Parent = encounterPanel
addCorner(encAdvanceBtn, 7)

local encLeaveBtn = Instance.new("TextButton")
encLeaveBtn.Name = "LeaveEncounterButton"
encLeaveBtn.Size = UDim2.new(0.47, 0, 0, 32)
encLeaveBtn.Position = UDim2.new(0.51, 0, 0, 218)
encLeaveBtn.BackgroundColor3 = Color3.fromRGB(162, 62, 62)
encLeaveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
encLeaveBtn.Font = Enum.Font.GothamBold
encLeaveBtn.TextSize = 11
encLeaveBtn.Text = "Güvenli Çıkış"
encLeaveBtn.Visible = false
encLeaveBtn.Parent = encounterPanel
addCorner(encLeaveBtn, 7)

local encRewardLbl = Instance.new("TextLabel")
encRewardLbl.Name = "EncounterRewardLabel"
encRewardLbl.Size = UDim2.new(1, -16, 0, 38)
encRewardLbl.Position = UDim2.new(0, 8, 0, 256)
encRewardLbl.BackgroundTransparency = 1
encRewardLbl.TextXAlignment = Enum.TextXAlignment.Left
encRewardLbl.TextWrapped = true
encRewardLbl.Font = Enum.Font.Gotham
encRewardLbl.TextSize = 10
encRewardLbl.TextColor3 = Color3.fromRGB(178, 224, 186)
encRewardLbl.Text = ""
encRewardLbl.Parent = encounterPanel

encounterToggleBtn.Activated:Connect(function()
	encounterPanel.Visible = not encounterPanel.Visible
	if encounterPanel.Visible then
		pcall(function() requestEncounterStateFunc:InvokeServer() end)
	end
end)

-- G7.3 Minimal Trade Center (Market), Iron Age Buildings & Production Panel (no HUD redesign)
local tradeProdToggleBtn = Instance.new("TextButton")
tradeProdToggleBtn.Name = "TradeProdToggleButton"
tradeProdToggleBtn.LayoutOrder = 10
tradeProdToggleBtn.Size = UDim2.new(0, 68, 0, 32)
tradeProdToggleBtn.BackgroundColor3 = Color3.fromRGB(168, 122, 42)
tradeProdToggleBtn.TextColor3 = Color3.fromRGB(255, 248, 224)
tradeProdToggleBtn.Font = Enum.Font.GothamBold
tradeProdToggleBtn.TextSize = 11
tradeProdToggleBtn.Text = "Ticaret"
tradeProdToggleBtn.Parent = topActionBar
addCorner(tradeProdToggleBtn, 8)

local tradeProdPanel = Instance.new("Frame")
tradeProdPanel.Name = "TradeProdPanel"
tradeProdPanel.Size = UDim2.new(0, 340, 0, 410)
tradeProdPanel.Position = UDim2.new(1, -352, 0, 104)
tradeProdPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
tradeProdPanel.BackgroundTransparency = 0.08
tradeProdPanel.Visible = false
tradeProdPanel.Parent = screenGui
addCorner(tradeProdPanel, 10)

local tpHeader = Instance.new("TextLabel")
tpHeader.Size = UDim2.new(1, -16, 0, 22)
tpHeader.Position = UDim2.new(0, 8, 0, 6)
tpHeader.BackgroundTransparency = 1
tpHeader.TextXAlignment = Enum.TextXAlignment.Left
tpHeader.Font = Enum.Font.GothamBold
tpHeader.TextSize = 12
tpHeader.TextColor3 = Color3.fromRGB(255, 232, 168)
tpHeader.Text = "Ticaret Merkezi · Demir Çağı & Üretim"
tpHeader.Parent = tradeProdPanel

local buildMarketBtn = Instance.new("TextButton")
buildMarketBtn.Name = "BuildMarketButton"
buildMarketBtn.Size = UDim2.new(0.47, 0, 0, 26)
buildMarketBtn.Position = UDim2.new(0, 8, 0, 32)
buildMarketBtn.BackgroundColor3 = Color3.fromRGB(178, 132, 42)
buildMarketBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
buildMarketBtn.Font = Enum.Font.GothamBold
buildMarketBtn.TextSize = 10
buildMarketBtn.Text = "Market (100O,60T · Ç2)"
buildMarketBtn.Parent = tradeProdPanel
addCorner(buildMarketBtn, 6)
buildMarketBtn.Activated:Connect(function()
	buildModeEvent:Fire("Market")
	feedbackEvent:Fire({ ok = true, text = "Köyde 2×2 boş alana Ticaret Merkezi yerleştirmek için tıkla (Çağ 2)" })
end)

local buildSmelterBtn = Instance.new("TextButton")
buildSmelterBtn.Name = "BuildIronSmelterButton"
buildSmelterBtn.Size = UDim2.new(0.47, 0, 0, 26)
buildSmelterBtn.Position = UDim2.new(0.51, 0, 0, 32)
buildSmelterBtn.BackgroundColor3 = Color3.fromRGB(142, 82, 54)
buildSmelterBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
buildSmelterBtn.Font = Enum.Font.GothamBold
buildSmelterBtn.TextSize = 10
buildSmelterBtn.Text = "Eritme Tesisi (Ç3)"
buildSmelterBtn.Parent = tradeProdPanel
addCorner(buildSmelterBtn, 6)
buildSmelterBtn.Activated:Connect(function()
	buildModeEvent:Fire("IronSmelter")
	feedbackEvent:Fire({ ok = true, text = "Köyde 2×2 alana Demir Eritme Tesisi yerleştirmek için tıkla (Çağ 3)" })
end)

local buildIronCampBtn = Instance.new("TextButton")
buildIronCampBtn.Name = "BuildIronMiningCampButton"
buildIronCampBtn.Size = UDim2.new(1, -16, 0, 24)
buildIronCampBtn.Position = UDim2.new(0, 8, 0, 62)
buildIronCampBtn.BackgroundColor3 = Color3.fromRGB(118, 76, 58)
buildIronCampBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
buildIronCampBtn.Font = Enum.Font.GothamBold
buildIronCampBtn.TextSize = 10
buildIronCampBtn.Text = "Demir Madeni Kampı (100O,80T,40A · Demir Madeni · Ç3)"
buildIronCampBtn.Parent = tradeProdPanel
addCorner(buildIronCampBtn, 6)
buildIronCampBtn.Activated:Connect(function()
	buildModeEvent:Fire({ defId = "IronMiningCamp" })
	feedbackEvent:Fire({ ok = true, text = "Demir Madeni bölgesine Demir Madeni Kampı yerleştirmek için tıkla (Çağ 3)" })
end)

local tradeRowsContainer = Instance.new("Frame")
tradeRowsContainer.Size = UDim2.new(1, -16, 0, 140)
tradeRowsContainer.Position = UDim2.new(0, 8, 0, 92)
tradeRowsContainer.BackgroundTransparency = 1
tradeRowsContainer.Parent = tradeProdPanel

local TRADE_UI_ORDER = {
	{ id = "Wood", label = "Odun", sell = 4, buy = 8 },
	{ id = "Stone", label = "Taş", sell = 5, buy = 10 },
	{ id = "Food", label = "Gıda", sell = 3, buy = 6 },
	{ id = "IronOre", label = "D.Cevher", sell = 8, buy = 16 },
	{ id = "Iron", label = "Demir", sell = 20, buy = 40 },
}
for i, tr in ipairs(TRADE_UI_ORDER) do
	local y = (i - 1) * 28
	local rl = Instance.new("TextLabel")
	rl.Size = UDim2.new(0, 118, 0, 24)
	rl.Position = UDim2.new(0, 0, 0, y)
	rl.BackgroundTransparency = 1
	rl.TextXAlignment = Enum.TextXAlignment.Left
	rl.Font = Enum.Font.GothamSemibold
	rl.TextSize = 11
	rl.TextColor3 = Color3.fromRGB(232, 238, 248)
	rl.Text = string.format("%s (10x)", tr.label)
	rl.Parent = tradeRowsContainer

	local sellBtn = Instance.new("TextButton")
	sellBtn.Name = "TradeSell_" .. tr.id
	sellBtn.Size = UDim2.new(0, 98, 0, 24)
	sellBtn.Position = UDim2.new(0, 120, 0, y)
	sellBtn.BackgroundColor3 = Color3.fromRGB(54, 142, 82)
	sellBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	sellBtn.Font = Enum.Font.GothamBold
	sellBtn.TextSize = 10
	sellBtn.Text = string.format("Sat (+%dA)", tr.sell)
	sellBtn.Parent = tradeRowsContainer
	addCorner(sellBtn, 5)
	sellBtn.Activated:Connect(function()
		local reqId = HttpService:GenerateGUID(false)
		local cid = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
		local ok, res = pcall(function() return executeTradeFunc:InvokeServer("Sell", tr.id, 1, reqId, cid) end)
		feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and string.format("10 %s satıldı (+%d Altın)", tr.label, tr.sell)) or (res and res.reason) or "Satış başarısız" })
	end)

	local buyBtn = Instance.new("TextButton")
	buyBtn.Name = "TradeBuy_" .. tr.id
	buyBtn.Size = UDim2.new(0, 98, 0, 24)
	buyBtn.Position = UDim2.new(0, 222, 0, y)
	buyBtn.BackgroundColor3 = Color3.fromRGB(64, 108, 178)
	buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextSize = 10
	buyBtn.Text = string.format("Al (-%dA)", tr.buy)
	buyBtn.Parent = tradeRowsContainer
	addCorner(buyBtn, 5)
	buyBtn.Activated:Connect(function()
		local reqId = HttpService:GenerateGUID(false)
		local cid = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
		local ok, res = pcall(function() return executeTradeFunc:InvokeServer("Buy", tr.id, 1, reqId, cid) end)
		feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and string.format("10 %s alındı (-%d Altın)", tr.label, tr.buy)) or (res and res.reason) or "Alım başarısız" })
	end)
end

local prodStatusLbl = Instance.new("TextLabel")
prodStatusLbl.Name = "ProductionStatusLabel"
prodStatusLbl.Size = UDim2.new(1, -16, 0, 88)
prodStatusLbl.Position = UDim2.new(0, 8, 0, 238)
prodStatusLbl.BackgroundColor3 = Color3.fromRGB(30, 36, 48)
prodStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
prodStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
prodStatusLbl.TextWrapped = true
prodStatusLbl.Font = Enum.Font.Gotham
prodStatusLbl.TextSize = 10
prodStatusLbl.TextColor3 = Color3.fromRGB(232, 238, 248)
prodStatusLbl.Text = "Demir Eritme Tesisi yok (Çağ 3).\nTarif: 3 Demir Cevheri + 2 Odun → 1 Demir (10 sn)"
prodStatusLbl.Parent = tradeProdPanel
addCorner(prodStatusLbl, 6)

local prodStartBtn = Instance.new("TextButton")
prodStartBtn.Name = "ProductionStartButton"
prodStartBtn.Size = UDim2.new(0.47, 0, 0, 28)
prodStartBtn.Position = UDim2.new(0, 8, 0, 332)
prodStartBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
prodStartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
prodStartBtn.Font = Enum.Font.GothamBold
prodStartBtn.TextSize = 10
prodStartBtn.Text = "Üretimi Başlat / Devam"
prodStartBtn.Parent = tradeProdPanel
addCorner(prodStartBtn, 6)

local prodPauseBtn = Instance.new("TextButton")
prodPauseBtn.Name = "ProductionPauseButton"
prodPauseBtn.Size = UDim2.new(0.47, 0, 0, 28)
prodPauseBtn.Position = UDim2.new(0.51, 0, 0, 332)
prodPauseBtn.BackgroundColor3 = Color3.fromRGB(168, 92, 54)
prodPauseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
prodPauseBtn.Font = Enum.Font.GothamBold
prodPauseBtn.TextSize = 10
prodPauseBtn.Text = "Üretimi Duraklat"
prodPauseBtn.Parent = tradeProdPanel
addCorner(prodPauseBtn, 6)

local nextAgeInfoLbl = Instance.new("TextLabel")
nextAgeInfoLbl.Name = "NextAgeInfoLabel"
nextAgeInfoLbl.Size = UDim2.new(1, -16, 0, 40)
nextAgeInfoLbl.Position = UDim2.new(0, 8, 0, 366)
nextAgeInfoLbl.BackgroundTransparency = 1
nextAgeInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
nextAgeInfoLbl.TextWrapped = true
nextAgeInfoLbl.Font = Enum.Font.Gotham
nextAgeInfoLbl.TextSize = 10
nextAgeInfoLbl.TextColor3 = Color3.fromRGB(255, 224, 152)
nextAgeInfoLbl.Text = ""
nextAgeInfoLbl.Parent = tradeProdPanel

prodStartBtn.Activated:Connect(function()
	local pr = currentState and currentState.production
	local firstB = pr and pr.buildings and pr.buildings[1]
	if not firstB then
		feedbackEvent:Fire({ ok = false, text = "Önce Demir Eritme Tesisi inşa et" })
		return
	end
	local fn = if firstB.state == "Paused" then resumeProductionJobFunc else startProductionJobFunc
	local ok, res = pcall(function() return fn:InvokeServer(firstB.buildingId, "SmeltIron") end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and "Demir üretimi aktif!") or (res and res.reason) or "Üretim başlatılamadı" })
end)

prodPauseBtn.Activated:Connect(function()
	local pr = currentState and currentState.production
	local firstB = pr and pr.buildings and pr.buildings[1]
	if not firstB then
		feedbackEvent:Fire({ ok = false, text = "Aktif tesis yok" })
		return
	end
	local ok, res = pcall(function() return pauseProductionJobFunc:InvokeServer(firstB.buildingId) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and "Üretim duraklatıldı") or (res and res.reason) or "Duraklatılamadı" })
end)

tradeProdToggleBtn.Activated:Connect(function()
	tradeProdPanel.Visible = not tradeProdPanel.Visible
end)

local isKingActive = false
local function setKingModeEnabled(enabled: boolean, silent: boolean?)
	isKingActive = enabled
	kingBtn.Text = if isKingActive then "Kral: Aktif (K)" else "Kral: Kapalı (K)"
	kingBtn.BackgroundColor3 = if isKingActive then Color3.fromRGB(148, 68, 214) else Color3.fromRGB(98, 42, 152)
	kingGatherBtn.Visible = isKingActive
	kingAttackBtn.Visible = isKingActive
	kingAbilityBar.Visible = isKingActive
	kingModeEvent:Fire(isKingActive)
	if not silent then
		feedbackEvent:Fire({
			ok = true,
			text = if isKingActive
				then "Kral Kontrolü: WASD yürü, E topla, F saldır, 1-4 yetenekler"
				else "Serbest Medeniyet Kamerasına dönüldü",
		})
	end
end

startDungeonBtn.Activated:Connect(function()
	local ok, res = pcall(function() return startEncounterFunc:InvokeServer("BanditHideout") end)
	if ok and res and res.ok then
		setKingModeEnabled(true, true)
		feedbackEvent:Fire({ ok = true, text = "Haydut Sığınağı başlatıldı!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Zindan başlatılamadı" })
	end
end)

startTowerBtn.Activated:Connect(function()
	local ok, res = pcall(function() return startEncounterFunc:InvokeServer("BattleTower") end)
	if ok and res and res.ok then
		setKingModeEnabled(true, true)
		feedbackEvent:Fire({ ok = true, text = "Savaş Kulesi başlatıldı!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Savaş Kulesi başlatılamadı" })
	end
end)

encAdvanceBtn.Activated:Connect(function()
	local ok, res = pcall(function() return advanceEncounterStageFunc:InvokeServer() end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = "Sonraki kata geçildi!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Sonraki kata geçilemedi" })
	end
end)

encLeaveBtn.Activated:Connect(function()
	local ok, res = pcall(function() return leaveEncounterFunc:InvokeServer() end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = "Güvenle köye dönüldü." })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Çıkış yapılamadı" })
	end
end)

local function toggleKingMode()
	setKingModeEnabled(not isKingActive, false)
end

local function doKingGather()
	local ok, res = pcall(function() return kingGatherFunc:InvokeServer() end)
	if ok and res and res.ok and res.gained then
		feedbackEvent:Fire({ ok = true, text = string.format("Kral +%d %s topladı!", res.gained.amount, res.gained.resourceType) })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Toplanamadı" })
	end
end

local function doKingAttack()
	local ok, res = pcall(function() return kingAttackFunc:InvokeServer() end)
	if ok and res and res.ok and res.info then
		local msg = if res.info.killed then "Yeşil Slime yenildi! (+15 Odun, +10 Taş, +15 Gıda, +5 Parça)" else "Kral Slime'a vurdu!"
		feedbackEvent:Fire({ ok = true, text = msg })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Saldırı başarısız" })
	end
end

kingBtn.Activated:Connect(toggleKingMode)
kingGatherBtn.Activated:Connect(doKingGather)
kingAttackBtn.Activated:Connect(doKingAttack)

game:GetService("UserInputService").InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.K then
		toggleKingMode()
	elseif input.KeyCode == Enum.KeyCode.E and isKingActive then
		doKingGather()
	elseif input.KeyCode == Enum.KeyCode.F and isKingActive then
		doKingAttack()
	elseif isKingActive then
		for _, sp in ipairs(abilitySpecs) do
			if input.KeyCode == sp.key then
				doKingAbility(sp.id)
				break
			end
		end
	end
end)

-- RNG & Collection panel (top-right toggle)
local rngBtn = Instance.new("TextButton")
rngBtn.Name = "RNGToggleButton"
rngBtn.LayoutOrder = 1
rngBtn.Size = UDim2.new(0, 52, 0, 32)
rngBtn.BackgroundColor3 = Color3.fromRGB(132, 62, 186)
rngBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
rngBtn.Font = Enum.Font.GothamBold
rngBtn.TextSize = 12
rngBtn.Text = "RNG"
rngBtn.Parent = topActionBar
addCorner(rngBtn, 8)

local rngPanel = Instance.new("Frame")
rngPanel.Name = "RNGPanel"
rngPanel.Size = UDim2.new(0, 310, 0, 230)
rngPanel.Position = UDim2.new(1, -322, 0, 104)
rngPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
rngPanel.BackgroundTransparency = 0.1
rngPanel.Visible = false
rngPanel.Parent = screenGui
addCorner(rngPanel, 10)

local rngOddsLabel = Instance.new("TextLabel")
rngOddsLabel.Size = UDim2.new(1, -16, 0, 34)
rngOddsLabel.Position = UDim2.new(0, 8, 0, 6)
rngOddsLabel.BackgroundTransparency = 1
rngOddsLabel.TextWrapped = true
rngOddsLabel.Font = Enum.Font.Gotham
rngOddsLabel.TextSize = 11
rngOddsLabel.TextColor3 = Color3.fromRGB(210, 220, 236)
-- Generate transparent odds dynamically from Config.RNG.TABLES (G3)
local rngTable = Config.RNG.TABLES.KeepVariantBanner
local totalW = 0
for _, e in ipairs(rngTable.entries) do totalW += e.weight end
local oddsParts = {}
for _, e in ipairs(rngTable.entries) do
	local d = Config.RNG.KEEP_VARIANTS[e.contentId]
	local pct = math.round((e.weight / math.max(1, totalW)) * 100)
	table.insert(oddsParts, string.format("%s %%%d", d.name, pct))
end
rngOddsLabel.Text = "Oranlar: " .. table.concat(oddsParts, " · ")
rngOddsLabel.Parent = rngPanel

local rollBtn = Instance.new("TextButton")
rollBtn.Name = "RollKeepButton"
rollBtn.Size = UDim2.new(1, -16, 0, 36)
rollBtn.Position = UDim2.new(0, 8, 0, 44)
rollBtn.BackgroundColor3 = Color3.fromRGB(148, 68, 206)
rollBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
rollBtn.Font = Enum.Font.GothamBold
rollBtn.TextSize = 13
rollBtn.Text = "Roll Yap (30 Odun, 15 Taş)"
rollBtn.Parent = rngPanel
addCorner(rollBtn, 8)

local shardsLabel = Instance.new("TextLabel")
shardsLabel.Size = UDim2.new(1, -16, 0, 20)
shardsLabel.Position = UDim2.new(0, 8, 0, 84)
shardsLabel.BackgroundTransparency = 1
shardsLabel.Font = Enum.Font.GothamSemibold
shardsLabel.TextSize = 12
shardsLabel.TextColor3 = Color3.fromRGB(235, 204, 110)
shardsLabel.Text = "Parça (Shard): 0"
shardsLabel.Parent = rngPanel

local variantButtons: { [string]: TextButton } = {}
for idx, vid in ipairs({ "Standard", "Economy", "Military" }) do
	local def = Config.RNG.KEEP_VARIANTS[vid]
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -16, 0, 34)
	b.Position = UDim2.new(0, 8, 0, 108 + (idx - 1) * 38)
	b.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
	b.TextColor3 = Color3.fromRGB(240, 244, 250)
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 12
	b.Text = def.name .. " (" .. def.bonusText .. ")"
	b.Parent = rngPanel
	addCorner(b, 6)
	b.Activated:Connect(function()
		local owned = currentState.rng and currentState.rng.collection and currentState.rng.collection[vid]
		if owned then
			local ok, res = pcall(function() return equipKeepVariantFunc:InvokeServer(vid) end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = def.name .. " aktif edildi!" })
			else
				feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Kuşanılamadı" })
			end
		else
			local reqId = HttpService:GenerateGUID(false)
			local civId = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
			local ok, res = pcall(function() return unlockVariantWithShardsFunc:InvokeServer(vid, reqId, civId) end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = def.name .. " Parça ile açıldı!" })
			else
				feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Açılamadı" })
			end
		end
	end)
	variantButtons[vid] = b
end

rngBtn.Activated:Connect(function()
	compPanel.Visible = false
	rngPanel.Visible = not rngPanel.Visible
end)

rollBtn.Activated:Connect(function()
	local reqId = HttpService:GenerateGUID(false)
	local civId = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
	local ok, res = pcall(function() return rollKeepVariantFunc:InvokeServer(reqId, civId) end)
	if ok and res and res.ok and res.roll then
		local r = res.roll
		local msg = if r.isDuplicate
			then string.format("Roll: %s (Tekrar · +%d Parça)", r.variantName, r.shardsGained)
			else string.format("Yeni Varyant Açıldı: %s (%s)!", r.variantName, r.rarity)
		feedbackEvent:Fire({ ok = true, text = msg })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Roll başarısız" })
	end
end)

-- Control Mode toggle button (Simple <-> RTS)
local modeBtn = Instance.new("TextButton")
modeBtn.Name = "ControlModeButton"
modeBtn.LayoutOrder = 6
modeBtn.Size = UDim2.new(0, 92, 0, 32)
modeBtn.BackgroundColor3 = Color3.fromRGB(44, 68, 96)
modeBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
modeBtn.Font = Enum.Font.GothamBold
modeBtn.TextSize = 12
modeBtn.Text = "Mod: Basit"
modeBtn.Parent = topActionBar
addCorner(modeBtn, 8)

-- P1 Civilization Skill Tree button & mounted standalone UI module
local skillTreeWidget = SkillTreeUI.Mount(screenGui, upgradeSkillFunc, feedbackEvent)
local skillBtn = Instance.new("TextButton")
skillBtn.Name = "SkillTreeButton"
skillBtn.LayoutOrder = 5
skillBtn.Size = UDim2.new(0, 94, 0, 32)
skillBtn.BackgroundColor3 = Color3.fromRGB(54, 118, 86)
skillBtn.TextColor3 = Color3.fromRGB(245, 252, 245)
skillBtn.Font = Enum.Font.GothamBold
skillBtn.TextSize = 12
skillBtn.Text = "Yetenekler"
skillBtn.Parent = topActionBar
addCorner(skillBtn, 8)
skillBtn.Activated:Connect(function()
	skillTreeWidget.Toggle()
end)

-- G5.2 / G5.3 / G5.4 Standalone Collection & RNG button & panel
local collectionWidget = CollectionUI.Create(screenGui, {
	rollTable = rollTableFunc,
	equipKing = equipKingFunc,
	equipKeep = equipKeepVariantFunc,
	equipItem = equipItemFunc,
	unlockWithShards = unlockVariantWithShardsFunc,
}, feedbackEvent)
local collectionBtn = Instance.new("TextButton")
collectionBtn.Name = "CollectionToggleButton"
collectionBtn.LayoutOrder = 4
collectionBtn.Size = UDim2.new(0, 88, 0, 32)
collectionBtn.BackgroundColor3 = Color3.fromRGB(142, 66, 198)
collectionBtn.TextColor3 = Color3.fromRGB(255, 246, 255)
collectionBtn.Font = Enum.Font.GothamBold
collectionBtn.TextSize = 12
collectionBtn.Text = "Koleksiyon"
collectionBtn.Parent = topActionBar
addCorner(collectionBtn, 8)
collectionBtn.Activated:Connect(function()
	compPanel.Visible = false
	rngPanel.Visible = false
	equipPanel.Visible = false
	collectionWidget.Toggle()
end)

local currentControlMode = "Simple"
modeBtn.Activated:Connect(function()
	currentControlMode = if currentControlMode == "Simple" then "RTS" else "Simple"
	modeBtn.Text = if currentControlMode == "Simple" then "Mod: Basit" else "Mod: RTS"
	modeBtn.BackgroundColor3 = if currentControlMode == "Simple" then Color3.fromRGB(44, 68, 96) else Color3.fromRGB(52, 134, 78)
	controlModeEvent:Fire(currentControlMode)
	feedbackEvent:Fire({
		ok = true,
		text = if currentControlMode == "RTS"
			then "Gelişmiş RTS Modu: Sol sürükle kutu seçimi, Sağ tık emir, X dur"
			else "Basit Kontrol Modu aktif (Mevcut emirler korundu)",
	})
end)

-- Competition / Leaderboard panel (top-right toggle)
local compBtn = Instance.new("TextButton")
compBtn.Name = "CompetitionToggleButton"
compBtn.LayoutOrder = 7
compBtn.Size = UDim2.new(0, 74, 0, 32)
compBtn.BackgroundColor3 = Color3.fromRGB(36, 46, 66)
compBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
compBtn.Font = Enum.Font.GothamBold
compBtn.TextSize = 12
compBtn.Text = "Rekabet"
compBtn.Parent = topActionBar
addCorner(compBtn, 8)

local compPanel = Instance.new("Frame")
compPanel.Name = "CompetitionPanel"
compPanel.Size = UDim2.new(0, 310, 0, 200)
compPanel.Position = UDim2.new(1, -322, 0, 104)
compPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
compPanel.BackgroundTransparency = 0.12
compPanel.Visible = false
compPanel.Parent = screenGui
addCorner(compPanel, 10)

local compScroll = Instance.new("ScrollingFrame")
compScroll.Size = UDim2.new(1, -12, 1, -12)
compScroll.Position = UDim2.new(0, 6, 0, 6)
compScroll.BackgroundTransparency = 1
compScroll.BorderSizePixel = 0
compScroll.ScrollBarThickness = 4
compScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
compScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
compScroll.Parent = compPanel

local compLayout = Instance.new("UIListLayout")
compLayout.Padding = UDim.new(0, 6)
compLayout.Parent = compScroll

local selectedHouseId: string? = nil
local selectedBuildingId: string? = nil
local pendingDemolishConfirmId: string? = nil
local pendingMoveBuildingId: string? = nil

-- Bottom-left selection / feedback readout
local infoBox = Instance.new("Frame")
infoBox.Name = "SelectionInfo"
infoBox.Size = UDim2.new(0, 340, 0, 44)
infoBox.Position = UDim2.new(0, 12, 1, -56)
infoBox.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
infoBox.BackgroundTransparency = 0.18
infoBox.Parent = screenGui
addCorner(infoBox, 10)

local infoLabel = Instance.new("TextLabel")
infoLabel.Name = "InfoText"
infoLabel.Size = UDim2.new(1, -20, 1, 0)
infoLabel.Position = UDim2.new(0, 10, 0, 0)
infoLabel.BackgroundTransparency = 1
infoLabel.TextXAlignment = Enum.TextXAlignment.Left
infoLabel.Font = Enum.Font.Gotham
infoLabel.TextSize = 14
infoLabel.TextColor3 = Color3.fromRGB(226, 232, 240)
infoLabel.Text = "Hücre seçmek için plot'a tıkla veya İnşa'yı aç"
infoLabel.Parent = infoBox

-- Build panel (hidden until [İnşa] clicked)
local buildPanel = Instance.new("Frame")
buildPanel.Name = "BuildPanel"
buildPanel.Size = UDim2.new(0, 260, 0, 158)
buildPanel.Position = UDim2.new(1, -272, 1, -224)
buildPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
buildPanel.BackgroundTransparency = 0.12
buildPanel.Visible = false
buildPanel.Parent = screenGui
addCorner(buildPanel, 10)

local HOUSE_VARIANT_ORDER = { "StandardHouse", "FamilyHouse", "MerchantHouse", "NobleHouse", "RoyalHouse" }
local LUMBER_VARIANT_ORDER = { "StandardLumberCamp", "ExpandedLumberCamp", "MasterLumberCamp" }
local MINING_VARIANT_ORDER = { "StandardMiningCamp", "ExpandedMiningCamp", "MasterMiningCamp" }
local TOWER_VARIANT_ORDER = { "StandardArcherTower", "WatchTower", "RapidFireTower", "HeavyArcherTower", "RoyalArcherTower" }
local MAGE_TOWER_VARIANT_ORDER = { "StandardMageTower", "FireMageTower", "FrostMageTower", "LightningMageTower", "RoyalMageTower" }
local selectedHouseVariantId = "StandardHouse"
local selectedLumberVariantId = "StandardLumberCamp"
local selectedMiningVariantId = "StandardMiningCamp"
local selectedTowerVariantId = "StandardArcherTower"
local selectedMageTowerVariantId = "StandardMageTower"

local houseVarBtn = Instance.new("TextButton")
houseVarBtn.Name = "HouseVariantSelectButton"
houseVarBtn.Size = UDim2.new(1, -16, 0, 24)
houseVarBtn.Position = UDim2.new(0, 8, 0, 6)
houseVarBtn.BackgroundColor3 = Color3.fromRGB(48, 66, 92)
houseVarBtn.TextColor3 = Color3.fromRGB(238, 244, 255)
houseVarBtn.Font = Enum.Font.GothamBold
houseVarBtn.TextSize = 10
houseVarBtn.Text = "Ev Türü: Standart Ev (Değiştir)"
houseVarBtn.Parent = buildPanel
addCorner(houseVarBtn, 6)

local houseDef = Config.BUILDINGS.House
local houseBtn = Instance.new("TextButton")
houseBtn.Name = "BuildHouseButton"
houseBtn.Size = UDim2.new(1, -16, 0, 36)
houseBtn.Position = UDim2.new(0, 8, 0, 34)
houseBtn.BackgroundColor3 = Color3.fromRGB(48, 156, 92)
houseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
houseBtn.Font = Enum.Font.GothamBold
houseBtn.TextSize = 11
houseBtn.Text = string.format("Ev (%d Odun, %d Taş · +%d Nüfus)", houseDef.cost.Wood, houseDef.cost.Stone, houseDef.populationBonus)
houseBtn.Parent = buildPanel
addCorner(houseBtn, 8)

local barracksDef = Config.BUILDINGS.Barracks
local barracksBtn = Instance.new("TextButton")
barracksBtn.Name = "BuildBarracksButton"
barracksBtn.Size = UDim2.new(1, -16, 0, 34)
barracksBtn.Position = UDim2.new(0, 8, 0, 74)
barracksBtn.BackgroundColor3 = Color3.fromRGB(168, 56, 56)
barracksBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
barracksBtn.Font = Enum.Font.GothamBold
barracksBtn.TextSize = 12
barracksBtn.Text = string.format("Kışla (%d Odun, %d Taş)", barracksDef.cost.Wood, barracksDef.cost.Stone)
barracksBtn.Parent = buildPanel
addCorner(barracksBtn, 8)

local stableDef = Config.BUILDINGS.Stable
local stableBtn = Instance.new("TextButton")
stableBtn.Name = "BuildStableButton"
stableBtn.Size = UDim2.new(1, -16, 0, 32)
stableBtn.Position = UDim2.new(0, 8, 0, 112)
stableBtn.BackgroundColor3 = Color3.fromRGB(168, 122, 46)
stableBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stableBtn.Font = Enum.Font.GothamBold
stableBtn.TextSize = 11
stableBtn.Text = string.format("Ahır 0/%d (%dO, %dT · Merge 1)", stableDef.maxCount, stableDef.cost.Wood, stableDef.cost.Stone)
stableBtn.Parent = buildPanel
addCorner(stableBtn, 8)
stableBtn.Activated:Connect(function()
	buildModeEvent:Fire("Stable")
	feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Ahır — Merge 1 gerekli)" })
end)

local archeryDef = Config.BUILDINGS.ArcheryRange
local archeryRangeBtn = Instance.new("TextButton")
archeryRangeBtn.Name = "BuildArcheryRangeButton"
archeryRangeBtn.Size = UDim2.new(1, -16, 0, 30)
archeryRangeBtn.Position = UDim2.new(0, 8, 0, 146)
archeryRangeBtn.BackgroundColor3 = Color3.fromRGB(54, 138, 82)
archeryRangeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
archeryRangeBtn.Font = Enum.Font.GothamBold
archeryRangeBtn.TextSize = 11
archeryRangeBtn.Text = string.format("Okçu Eğitim Merkezi 0/%d (%dO, %dT · Merge 2)", archeryDef.maxCount, archeryDef.cost.Wood, archeryDef.cost.Stone)
archeryRangeBtn.Parent = buildPanel
addCorner(archeryRangeBtn, 8)
archeryRangeBtn.Activated:Connect(function()
	buildModeEvent:Fire("ArcheryRange")
	feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Okçu Eğitim Merkezi — Merge 2 gerekli)" })
end)

local mageAcadDef = Config.BUILDINGS.MageAcademy
local mageAcademyBtn = Instance.new("TextButton")
mageAcademyBtn.Name = "BuildMageAcademyButton"
mageAcademyBtn.Size = UDim2.new(1, -16, 0, 30)
mageAcademyBtn.Position = UDim2.new(0, 8, 0, 180)
mageAcademyBtn.BackgroundColor3 = Color3.fromRGB(116, 62, 186)
mageAcademyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mageAcademyBtn.Font = Enum.Font.GothamBold
mageAcademyBtn.TextSize = 11
mageAcademyBtn.Text = string.format("Büyücü Akademisi 0/%d (%dO,%dT,%dA · M3)", mageAcadDef.maxCount, mageAcadDef.cost.Wood, mageAcadDef.cost.Stone, mageAcadDef.cost.Gold)
mageAcademyBtn.Parent = buildPanel
addCorner(mageAcademyBtn, 8)
mageAcademyBtn.Activated:Connect(function()
	buildModeEvent:Fire("MageAcademy")
	feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Büyücü Akademisi — Merge 3 gerekli)" })
end)

local lumberVarBtn = Instance.new("TextButton")
lumberVarBtn.Name = "LumberCampVariantSelectButton"
lumberVarBtn.Size = UDim2.new(1, -16, 0, 20)
lumberVarBtn.Position = UDim2.new(0, 8, 0, 214)
lumberVarBtn.BackgroundColor3 = Color3.fromRGB(42, 74, 52)
lumberVarBtn.TextColor3 = Color3.fromRGB(235, 250, 238)
lumberVarBtn.Font = Enum.Font.GothamBold
lumberVarBtn.TextSize = 10
lumberVarBtn.Text = "Oduncu Türü: Standart Oduncu Kampı"
lumberVarBtn.Parent = buildPanel
addCorner(lumberVarBtn, 6)

local lumberDef = Config.BUILDINGS.LumberCamp
local lumberBtn = Instance.new("TextButton")
lumberBtn.Name = "BuildLumberCampButton"
lumberBtn.Size = UDim2.new(1, -16, 0, 30)
lumberBtn.Position = UDim2.new(0, 8, 0, 237)
lumberBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 66)
lumberBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
lumberBtn.Font = Enum.Font.GothamBold
lumberBtn.TextSize = 11
lumberBtn.Text = string.format("Oduncu Kampı (%dO, %dT · Orman)", lumberDef.cost.Wood, lumberDef.cost.Stone)
lumberBtn.Parent = buildPanel
addCorner(lumberBtn, 8)
lumberBtn.Activated:Connect(function()
	buildModeEvent:Fire({ defId = "LumberCamp", variantId = selectedLumberVariantId })
	feedbackEvent:Fire({ ok = true, text = "Ortak Orman'da boş bir noktaya tıkla (Oduncu Kampı)" })
end)

local miningVarBtn = Instance.new("TextButton")
miningVarBtn.Name = "MiningCampVariantSelectButton"
miningVarBtn.Size = UDim2.new(1, -16, 0, 20)
miningVarBtn.Position = UDim2.new(0, 8, 0, 271)
miningVarBtn.BackgroundColor3 = Color3.fromRGB(48, 64, 92)
miningVarBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
miningVarBtn.Font = Enum.Font.GothamBold
miningVarBtn.TextSize = 10
miningVarBtn.Text = "Madenci Türü: Standart Madenci Kampı"
miningVarBtn.Parent = buildPanel
addCorner(miningVarBtn, 6)

local miningDef = Config.BUILDINGS.MiningCamp
local miningBtn = Instance.new("TextButton")
miningBtn.Name = "BuildMiningCampButton"
miningBtn.Size = UDim2.new(1, -16, 0, 30)
miningBtn.Position = UDim2.new(0, 8, 0, 294)
miningBtn.BackgroundColor3 = Color3.fromRGB(72, 100, 142)
miningBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
miningBtn.Font = Enum.Font.GothamBold
miningBtn.TextSize = 11
miningBtn.Text = string.format("Madenci Kampı (%dO, %dT · Maden)", miningDef.cost.Wood, miningDef.cost.Stone)
miningBtn.Parent = buildPanel
addCorner(miningBtn, 8)
miningBtn.Activated:Connect(function()
	buildModeEvent:Fire({ defId = "MiningCamp", variantId = selectedMiningVariantId })
	feedbackEvent:Fire({ ok = true, text = "Ortak Maden'de boş bir noktaya tıkla (Madenci Kampı)" })
end)

local towerVarBtn = Instance.new("TextButton")
towerVarBtn.Name = "ArcherTowerVariantSelectButton"
towerVarBtn.Size = UDim2.new(1, -16, 0, 20)
towerVarBtn.Position = UDim2.new(0, 8, 0, 328)
towerVarBtn.BackgroundColor3 = Color3.fromRGB(64, 52, 88)
towerVarBtn.TextColor3 = Color3.fromRGB(240, 236, 255)
towerVarBtn.Font = Enum.Font.GothamBold
towerVarBtn.TextSize = 10
towerVarBtn.Text = "Okçu Kulesi: Standart Okçu Kulesi"
towerVarBtn.Parent = buildPanel
addCorner(towerVarBtn, 6)

local towerDef = Config.BUILDINGS.ArcherTower
local towerBtn = Instance.new("TextButton")
towerBtn.Name = "BuildArcherTowerButton"
towerBtn.Size = UDim2.new(1, -16, 0, 30)
towerBtn.Position = UDim2.new(0, 8, 0, 351)
towerBtn.BackgroundColor3 = Color3.fromRGB(116, 86, 154)
towerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
towerBtn.Font = Enum.Font.GothamBold
towerBtn.TextSize = 11
towerBtn.Text = string.format("Okçu Kulesi 0/%d (%dO, %dT · Merge 2)", towerDef.maxCount, towerDef.cost.Wood, towerDef.cost.Stone)
towerBtn.Parent = buildPanel
addCorner(towerBtn, 8)
towerBtn.Activated:Connect(function()
	local tDef = ContentCatalog.BUILDING_VARIANTS[selectedTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardArcherTower
	buildModeEvent:Fire({ defId = "ArcherTower", variantId = selectedTowerVariantId })
	feedbackEvent:Fire({ ok = true, text = string.format("Kampının yakınına %s yerleştirmek için tıkla (Merge 2 gerekli)", tDef.displayName or "Okçu Kulesi") })
end)

local mageTowerVarBtn = Instance.new("TextButton")
mageTowerVarBtn.Name = "MageTowerVariantSelectButton"
mageTowerVarBtn.Size = UDim2.new(1, -16, 0, 20)
mageTowerVarBtn.Position = UDim2.new(0, 8, 0, 385)
mageTowerVarBtn.BackgroundColor3 = Color3.fromRGB(78, 46, 114)
mageTowerVarBtn.TextColor3 = Color3.fromRGB(244, 234, 255)
mageTowerVarBtn.Font = Enum.Font.GothamBold
mageTowerVarBtn.TextSize = 10
mageTowerVarBtn.Text = "Büyü Kulesi: Standart Büyü Kulesi"
mageTowerVarBtn.Parent = buildPanel
addCorner(mageTowerVarBtn, 6)

local mageTowerDef = Config.BUILDINGS.MageTower
local mageTowerBtn = Instance.new("TextButton")
mageTowerBtn.Name = "BuildMageTowerButton"
mageTowerBtn.Size = UDim2.new(1, -16, 0, 30)
mageTowerBtn.Position = UDim2.new(0, 8, 0, 408)
mageTowerBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
mageTowerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mageTowerBtn.Font = Enum.Font.GothamBold
mageTowerBtn.TextSize = 11
mageTowerBtn.Text = string.format("Büyü Kulesi 0/%d (%dO,%dT,%dA · M3)", mageTowerDef.maxCount, mageTowerDef.cost.Wood, mageTowerDef.cost.Stone, mageTowerDef.cost.Gold)
mageTowerBtn.Parent = buildPanel
addCorner(mageTowerBtn, 8)
mageTowerBtn.Activated:Connect(function()
	local mtDef = ContentCatalog.BUILDING_VARIANTS[selectedMageTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMageTower
	buildModeEvent:Fire({ defId = "MageTower", variantId = selectedMageTowerVariantId })
	feedbackEvent:Fire({ ok = true, text = string.format("Kampının yakınına %s yerleştirmek için tıkla (Merge 3 gerekli)", mtDef.displayName or "Büyü Kulesi") })
end)

local cancelBtn = Instance.new("TextButton")
cancelBtn.Name = "CancelBuildButton"
cancelBtn.Size = UDim2.new(1, -16, 0, 26)
cancelBtn.Position = UDim2.new(0, 8, 0, 442)
cancelBtn.BackgroundColor3 = Color3.fromRGB(92, 98, 112)
cancelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
cancelBtn.Font = Enum.Font.GothamSemibold
cancelBtn.TextSize = 12
cancelBtn.Text = "İptal (ESC)"
cancelBtn.Parent = buildPanel
addCorner(cancelBtn, 8)
buildPanel.Size = UDim2.new(0, 316, 0, 474)
buildPanel.Position = UDim2.new(1, -328, 1, -540)

-- W3/W4 Camp Management & Defense Panel (opened by clicking an owned camp)
local selectedCampId: string? = nil
local campPanel = Instance.new("Frame")
campPanel.Name = "CampPanel"
campPanel.Size = UDim2.new(0, 290, 0, 274)
campPanel.Position = UDim2.new(0, 12, 1, -338)
campPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
campPanel.BackgroundTransparency = 0.1
campPanel.Visible = false
campPanel.Parent = screenGui
addCorner(campPanel, 10)

local campTitleLabel = Instance.new("TextLabel")
campTitleLabel.Size = UDim2.new(1, -16, 0, 24)
campTitleLabel.Position = UDim2.new(0, 8, 0, 8)
campTitleLabel.BackgroundTransparency = 1
campTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
campTitleLabel.Font = Enum.Font.GothamBold
campTitleLabel.TextSize = 14
campTitleLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
campTitleLabel.Text = "Üretim Kampı"
campTitleLabel.Parent = campPanel

local campStatsLabel = Instance.new("TextLabel")
campStatsLabel.Name = "CampStatsLabel"
campStatsLabel.Size = UDim2.new(1, -16, 0, 48)
campStatsLabel.Position = UDim2.new(0, 8, 0, 32)
campStatsLabel.BackgroundTransparency = 1
campStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
campStatsLabel.TextWrapped = true
campStatsLabel.Font = Enum.Font.GothamSemibold
campStatsLabel.TextSize = 11
campStatsLabel.TextColor3 = Color3.fromRGB(210, 224, 240)
campStatsLabel.Text = ""
campStatsLabel.Parent = campPanel

local campDefenseLabel = Instance.new("TextLabel")
campDefenseLabel.Name = "CampDefenseLabel"
campDefenseLabel.Size = UDim2.new(1, -16, 0, 56)
campDefenseLabel.Position = UDim2.new(0, 8, 0, 82)
campDefenseLabel.BackgroundTransparency = 1
campDefenseLabel.TextXAlignment = Enum.TextXAlignment.Left
campDefenseLabel.TextWrapped = true
campDefenseLabel.Font = Enum.Font.GothamBold
campDefenseLabel.TextSize = 11
campDefenseLabel.TextColor3 = Color3.fromRGB(248, 168, 96)
campDefenseLabel.Text = "Muhafız: 0/5 · Savunmasız"
campDefenseLabel.Parent = campPanel

local campAddBtn = Instance.new("TextButton")
campAddBtn.Name = "CampAddWorkerButton"
campAddBtn.Size = UDim2.new(0.46, 0, 0, 30)
campAddBtn.Position = UDim2.new(0, 8, 0, 144)
campAddBtn.BackgroundColor3 = Color3.fromRGB(52, 144, 82)
campAddBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
campAddBtn.Font = Enum.Font.GothamBold
campAddBtn.TextSize = 12
campAddBtn.Text = "+1 İşçi"
campAddBtn.Parent = campPanel
addCorner(campAddBtn, 7)

local campRemBtn = Instance.new("TextButton")
campRemBtn.Name = "CampRemoveWorkerButton"
campRemBtn.Size = UDim2.new(0.46, 0, 0, 30)
campRemBtn.Position = UDim2.new(0.51, 0, 0, 144)
campRemBtn.BackgroundColor3 = Color3.fromRGB(168, 72, 64)
campRemBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
campRemBtn.Font = Enum.Font.GothamBold
campRemBtn.TextSize = 12
campRemBtn.Text = "-1 İşçi"
campRemBtn.Parent = campPanel
addCorner(campRemBtn, 7)

local campAddGuardBtn = Instance.new("TextButton")
campAddGuardBtn.Name = "CampAddGuardButton"
campAddGuardBtn.Size = UDim2.new(0.46, 0, 0, 30)
campAddGuardBtn.Position = UDim2.new(0, 8, 0, 180)
campAddGuardBtn.BackgroundColor3 = Color3.fromRGB(56, 118, 186)
campAddGuardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
campAddGuardBtn.Font = Enum.Font.GothamBold
campAddGuardBtn.TextSize = 12
campAddGuardBtn.Text = "+1 Muhafız"
campAddGuardBtn.Parent = campPanel
addCorner(campAddGuardBtn, 7)

local campRemGuardBtn = Instance.new("TextButton")
campRemGuardBtn.Name = "CampRemoveGuardButton"
campRemGuardBtn.Size = UDim2.new(0.46, 0, 0, 30)
campRemGuardBtn.Position = UDim2.new(0.51, 0, 0, 180)
campRemGuardBtn.BackgroundColor3 = Color3.fromRGB(142, 74, 86)
campRemGuardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
campRemGuardBtn.Font = Enum.Font.GothamBold
campRemGuardBtn.TextSize = 12
campRemGuardBtn.Text = "-1 Muhafız"
campRemGuardBtn.Parent = campPanel
addCorner(campRemGuardBtn, 7)

local campToggleBtn = Instance.new("TextButton")
campToggleBtn.Name = "CampToggleButton"
campToggleBtn.Size = UDim2.new(1, -16, 0, 32)
campToggleBtn.Position = UDim2.new(0, 8, 0, 220)
campToggleBtn.BackgroundColor3 = Color3.fromRGB(64, 96, 148)
campToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
campToggleBtn.Font = Enum.Font.GothamBold
campToggleBtn.TextSize = 12
campToggleBtn.Text = "Üretimi Durdur"
campToggleBtn.Parent = campPanel
addCorner(campToggleBtn, 7)

local THREAT_LABELS = {
	Safe = "Güvenli",
	Threatened = "Tehdit Altında",
	UnderAttack = "SALDIRI ALTINDA",
	Recovering = "Toparlanıyor",
}

local function refreshCampPanel()
	if not selectedCampId then
		campPanel.Visible = false
		return
	end
	local found: any = nil
	for _, c in ipairs(currentState.camps or {}) do
		if c.id == selectedCampId then
			found = c
			break
		end
	end
	if not found then
		campPanel.Visible = false
		return
	end
	campPanel.Visible = true
	campTitleLabel.Text = string.format("%s · Lv.%d", found.name, found.level)
	local statusTxt = if found.pendingPlacement
		then "Yerleşim Bekliyor"
		elseif not found.active then "Manuel Durduruldu"
		elseif found.productionBlockedByThreat then ("Durdu (" .. tostring(found.productionPauseReason or "Tehdit") .. ")")
		else "Aktif"
	campStatsLabel.Text = string.format(
		"Kaynak: %s | İşçi: %d/%d\nYakın Kaynak: %d (%d kalan) | Üretim: %s",
		found.resourceType, found.workerCount, found.workerCapacity, found.nearbyNodes, found.nearbyRemaining, statusTxt
	)
	local gCount = found.guardCount or 0
	local gCap = found.guardCapacity or Config.CAMP_GUARD.MAX_GUARDS
	local nTowers = found.nearbyTowers or 0
	local tState = found.threatState or "Safe"
	local tLabel = THREAT_LABELS[tState] or tState
	local gStatus = found.guardStatusText or (if gCount == 0 then "Savunmasız" else "Görevde")
	if tState == "UnderAttack" or tState == "Threatened" then
		campDefenseLabel.TextColor3 = Color3.fromRGB(255, 112, 96)
	elseif tState == "Recovering" or (gCount == 0 and nTowers == 0) then
		campDefenseLabel.TextColor3 = Color3.fromRGB(248, 178, 92)
	else
		campDefenseLabel.TextColor3 = Color3.fromRGB(142, 224, 178)
	end
	campDefenseLabel.Text = string.format(
		"Tehdit: %s | Yakın Kule: %d\nMuhafız: %d/%d · %s",
		tLabel, nTowers, gCount, gCap, gStatus
	)
	campToggleBtn.Text = if found.pendingPlacement then "Yeniden Yerleştir" elseif found.active then "Üretimi Durdur" else "Üretime Devam Et"
end

-- W5 Defense Tower info panel (opened when clicking own ArcherTower)
local selectedDefenseId: string? = nil
local towerPanel = Instance.new("Frame")
towerPanel.Name = "TowerPanel"
towerPanel.Size = UDim2.new(0, 260, 0, 128)
towerPanel.Position = UDim2.new(0, 12, 1, -196)
towerPanel.BackgroundColor3 = Color3.fromRGB(24, 30, 44)
towerPanel.BackgroundTransparency = 0.08
towerPanel.Visible = false
towerPanel.Parent = screenGui
addCorner(towerPanel, 10)

local towerTitleLabel = Instance.new("TextLabel")
towerTitleLabel.Name = "TowerTitleLabel"
towerTitleLabel.Size = UDim2.new(1, -16, 0, 24)
towerTitleLabel.Position = UDim2.new(0, 8, 0, 8)
towerTitleLabel.BackgroundTransparency = 1
towerTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
towerTitleLabel.Font = Enum.Font.GothamBold
towerTitleLabel.TextSize = 14
towerTitleLabel.TextColor3 = Color3.fromRGB(235, 246, 255)
towerTitleLabel.Text = "Okçu Kulesi"
towerTitleLabel.Parent = towerPanel

local towerStatsLabel = Instance.new("TextLabel")
towerStatsLabel.Name = "TowerStatsLabel"
towerStatsLabel.Size = UDim2.new(1, -16, 0, 72)
towerStatsLabel.Position = UDim2.new(0, 8, 0, 34)
towerStatsLabel.BackgroundTransparency = 1
towerStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
towerStatsLabel.TextWrapped = true
towerStatsLabel.Font = Enum.Font.GothamSemibold
towerStatsLabel.TextSize = 12
towerStatsLabel.TextColor3 = Color3.fromRGB(196, 224, 240)
towerStatsLabel.Text = ""
towerStatsLabel.Parent = towerPanel

local function refreshTowerPanel()
	if not selectedDefenseId then
		towerPanel.Visible = false
		return
	end
	local found: any = nil
	for _, d in ipairs(currentState.defenses or {}) do
		if d.id == selectedDefenseId then
			found = d
			break
		end
	end
	if not found then
		towerPanel.Visible = false
		return
	end
	campPanel.Visible = false
	towerPanel.Visible = true
	towerTitleLabel.Text = string.format("%s · Lv.%d", found.name, found.level)
	local splashTag = if (found.splashRadius or 0) > 0
		then string.format(" · Alan: %.1f (Maks %d)", found.splashRadius, found.maxTargets or 4)
		else ""
	towerStatsLabel.Text = string.format(
		"Hasar: %d | Menzil: %.1f stud%s\nSaldırı Aralığı: %.2f sn | Bölge: %s",
		found.damage or 12, found.range or 24, splashTag, found.attackInterval or 1.5, tostring(found.regionId)
	)
end

local defenseSelectedEvent = script.Parent:FindFirstChild("DefenseSelectedEvent")
if not defenseSelectedEvent then
	defenseSelectedEvent = Instance.new("BindableEvent")
	defenseSelectedEvent.Name = "DefenseSelectedEvent"
	defenseSelectedEvent.Parent = script.Parent
end
(defenseSelectedEvent :: BindableEvent).Event:Connect(function(defId: string?)
	selectedDefenseId = defId
	if defId then selectedCampId = nil end
	refreshTowerPanel()
end)

-- Cosmetic tower arrow tracer (visual only; server authorizes all damage — W5 Section 16)
towerShotEvent.OnClientEvent:Connect(function(fromPos: Vector3, toPos: Vector3)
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

campAddGuardBtn.Activated:Connect(function()
	if not selectedCampId then return end
	local ok, res = pcall(function() return campAdjustGuardFunc:InvokeServer(selectedCampId, 1) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kampa +1 muhafız atandı" else ((res and res.reason) or "Muhafız atanamadı") })
end)

campRemGuardBtn.Activated:Connect(function()
	if not selectedCampId then return end
	local ok, res = pcall(function() return campAdjustGuardFunc:InvokeServer(selectedCampId, -1) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kamptan 1 muhafız çıkarıldı" else ((res and res.reason) or "Muhafız çıkarılamadı") })
end)

campAddBtn.Activated:Connect(function()
	if not selectedCampId then return end
	local ok, res = pcall(function() return campAdjustWorkerFunc:InvokeServer(selectedCampId, 1) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kampa +1 işçi atandı" else ((res and res.reason) or "Atanamadı") })
end)

campRemBtn.Activated:Connect(function()
	if not selectedCampId then return end
	local ok, res = pcall(function() return campAdjustWorkerFunc:InvokeServer(selectedCampId, -1) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kamptan 1 işçi çıkarıldı" else ((res and res.reason) or "Çıkarılamadı") })
end)

campToggleBtn.Activated:Connect(function()
	if not selectedCampId then return end
	local found: any = nil
	for _, c in ipairs(currentState.camps or {}) do
		if c.id == selectedCampId then found = c; break end
	end
	if found and found.pendingPlacement then
		buildModeEvent:Fire("RelocateCamp:" .. selectedCampId)
		feedbackEvent:Fire({ ok = true, text = "Kampı yerleştirmek için kendi üretim bölgesinde boş noktaya tıkla" })
		return
	end
	local ok, res = pcall(function() return toggleCampActiveFunc:InvokeServer(selectedCampId) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then (if res.active then "Kamp üretimi devam ediyor" else "Kamp üretimi durduruldu") else ((res and res.reason) or "İşlem başarısız") })
end)

local campSelectedEvent = script.Parent:FindFirstChild("CampSelectedEvent")
if not campSelectedEvent then
	campSelectedEvent = Instance.new("BindableEvent")
	campSelectedEvent.Name = "CampSelectedEvent"
	campSelectedEvent.Parent = script.Parent
end
local campSelEv = campSelectedEvent :: BindableEvent
campSelEv.Event:Connect(function(campId: string?)
	selectedCampId = campId
	refreshCampPanel()
end)

-- P1.1: Contextual button shown only when a saved camp is in pendingPlacement state
local pendingCampBtn = Instance.new("TextButton")
pendingCampBtn.Name = "RelocatePendingCampButton"
pendingCampBtn.Size = UDim2.new(0, 240, 0, 36)
pendingCampBtn.Position = UDim2.new(0, 12, 1, -150)
pendingCampBtn.BackgroundColor3 = Color3.fromRGB(204, 132, 38)
pendingCampBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
pendingCampBtn.Font = Enum.Font.GothamBold
pendingCampBtn.TextSize = 12
pendingCampBtn.Text = "Bekleyen Kampı Yerleştir"
pendingCampBtn.Visible = false
pendingCampBtn.Parent = screenGui
addCorner(pendingCampBtn, 8)
local firstPendingCampId: string? = nil
pendingCampBtn.Activated:Connect(function()
	if firstPendingCampId then
		buildModeEvent:Fire("RelocateCamp:" .. firstPendingCampId)
		feedbackEvent:Fire({ ok = true, text = "Bekleyen kampı kendi üretim bölgesinde boş bir noktaya tıkla" })
	end
end)

-- Worker panel (hidden until [İşçiler] clicked)
local workerPanel = Instance.new("Frame")
workerPanel.Name = "WorkerPanel"
workerPanel.Size = UDim2.new(0, 304, 0, 294)
workerPanel.Position = UDim2.new(1, -316, 1, -360)
workerPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
workerPanel.BackgroundTransparency = 0.12
workerPanel.Visible = false
workerPanel.Parent = screenGui
addCorner(workerPanel, 10)

local WORKER_VARIANT_ORDER = { "StandardWorker", "SwiftLumberjack", "StrongCarrier", "ExpertMiner", "MasterWorker" }
local selectedWorkerVariantId = "StandardWorker"

local workerVariantBtn = Instance.new("TextButton")
workerVariantBtn.Name = "WorkerVariantSelectButton"
workerVariantBtn.Size = UDim2.new(1, -16, 0, 28)
workerVariantBtn.Position = UDim2.new(0, 8, 0, 8)
workerVariantBtn.BackgroundColor3 = Color3.fromRGB(48, 66, 98)
workerVariantBtn.TextColor3 = Color3.fromRGB(238, 244, 255)
workerVariantBtn.Font = Enum.Font.GothamBold
workerVariantBtn.TextSize = 11
workerVariantBtn.Text = "İşçi Türü: Standart İşçi (Değiştir)"
workerVariantBtn.Parent = workerPanel
addCorner(workerVariantBtn, 6)

local recruitBtn = Instance.new("TextButton")
recruitBtn.Name = "RecruitWorkerButton"
recruitBtn.Size = UDim2.new(1, -16, 0, 36)
recruitBtn.Position = UDim2.new(0, 8, 0, 42)
recruitBtn.BackgroundColor3 = Color3.fromRGB(214, 146, 42)
recruitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
recruitBtn.Font = Enum.Font.GothamBold
recruitBtn.TextSize = 12
recruitBtn.Text = string.format("+ İşçi Yetiştir (%d Gıda · %dsn)", Config.WORKER.RECRUIT_COST.Food, Config.WORKER.RECRUIT_TIME)
recruitBtn.Parent = workerPanel
addCorner(recruitBtn, 8)

-- Simple Control quick bar (Auto-balance + Wood/Stone/Food +/-)
local autoBalBtn = Instance.new("TextButton")
autoBalBtn.Name = "AutoBalanceButton"
autoBalBtn.Size = UDim2.new(1, -16, 0, 30)
autoBalBtn.Position = UDim2.new(0, 8, 0, 84)
autoBalBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
autoBalBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
autoBalBtn.Font = Enum.Font.GothamBold
autoBalBtn.TextSize = 12
autoBalBtn.Text = "Otomatik Dengeli Dağıt"
autoBalBtn.Parent = workerPanel
addCorner(autoBalBtn, 6)
autoBalBtn.Activated:Connect(function()
	local ok, res = pcall(function() return simpleAutoBalanceFunc:InvokeServer() end)
	if ok and res then feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "İşçiler dengeli dağıtıldı" else (res.reason or "Dağıtılamadı") }) end
end)

local simpleCountsLabel = Instance.new("TextLabel")
simpleCountsLabel.Size = UDim2.new(1, -16, 0, 20)
simpleCountsLabel.Position = UDim2.new(0, 8, 0, 118)
simpleCountsLabel.BackgroundTransparency = 1
simpleCountsLabel.Font = Enum.Font.GothamSemibold
simpleCountsLabel.TextSize = 12
simpleCountsLabel.TextColor3 = Color3.fromRGB(210, 224, 240)
simpleCountsLabel.Text = "Boşta: 0 | Odun: 0 | Taş: 0 | Gıda: 0"
simpleCountsLabel.Parent = workerPanel

local regionRow = Instance.new("Frame")
regionRow.Size = UDim2.new(1, -16, 0, 26)
regionRow.Position = UDim2.new(0, 8, 0, 142)
regionRow.BackgroundTransparency = 1
regionRow.Parent = workerPanel

local forestSendBtn = Instance.new("TextButton")
forestSendBtn.Size = UDim2.new(0.48, 0, 1, 0)
forestSendBtn.BackgroundColor3 = Color3.fromRGB(48, 118, 62)
forestSendBtn.TextColor3 = Color3.fromRGB(245, 250, 245)
forestSendBtn.Font = Enum.Font.GothamBold
forestSendBtn.TextSize = 11
forestSendBtn.Text = "Ortak Orman (+1)"
forestSendBtn.Parent = regionRow
addCorner(forestSendBtn, 6)
forestSendBtn.Activated:Connect(function()
	local ok, res = pcall(function() return simpleWorkerAdjustFunc:InvokeServer("Wood", 1, "SharedForest") end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "İşçi Ortak Orman'a gönderildi" else ((res and res.reason) or "Gönderilemedi") })
end)

local quarrySendBtn = Instance.new("TextButton")
quarrySendBtn.Size = UDim2.new(0.48, 0, 1, 0)
quarrySendBtn.Position = UDim2.new(0.52, 0, 0, 0)
quarrySendBtn.BackgroundColor3 = Color3.fromRGB(76, 98, 134)
quarrySendBtn.TextColor3 = Color3.fromRGB(245, 248, 255)
quarrySendBtn.Font = Enum.Font.GothamBold
quarrySendBtn.TextSize = 11
quarrySendBtn.Text = "Ortak Maden (+1)"
quarrySendBtn.Parent = regionRow
addCorner(quarrySendBtn, 6)
quarrySendBtn.Activated:Connect(function()
	local ok, res = pcall(function() return simpleWorkerAdjustFunc:InvokeServer("Stone", 1, "SharedQuarry") end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "İşçi Ortak Maden'e gönderildi" else ((res and res.reason) or "Gönderilemedi") })
end)

local workerScroll = Instance.new("ScrollingFrame")
workerScroll.Name = "WorkerList"
workerScroll.Size = UDim2.new(1, -16, 1, -178)
workerScroll.Position = UDim2.new(0, 8, 0, 172)
workerScroll.BackgroundTransparency = 1
workerScroll.BorderSizePixel = 0
workerScroll.ScrollBarThickness = 5
workerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
workerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
workerScroll.Parent = workerPanel

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = workerScroll

-- Bottom-right action buttons: [İşçiler], [İnşa], [Köye Dön]
-- Army panel (hidden until [Ordu] clicked)
local armyPanel = Instance.new("Frame")
armyPanel.Name = "ArmyPanel"
armyPanel.Size = UDim2.new(0, 270, 0, 212)
armyPanel.Position = UDim2.new(1, -282, 1, -278)
armyPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
armyPanel.BackgroundTransparency = 0.12
armyPanel.Visible = false
armyPanel.Parent = screenGui
addCorner(armyPanel, 10)

local armyStatusLabel = Instance.new("TextLabel")
armyStatusLabel.Size = UDim2.new(1, -16, 0, 44)
armyStatusLabel.Position = UDim2.new(0, 8, 0, 8)
armyStatusLabel.BackgroundTransparency = 1
armyStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
armyStatusLabel.TextWrapped = true
armyStatusLabel.Font = Enum.Font.GothamSemibold
armyStatusLabel.TextSize = 12
armyStatusLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
armyStatusLabel.Text = "Piyade: 0 · Okçu: 0 | Kamp: 120/120"
armyStatusLabel.Parent = armyPanel

local INFANTRY_VARIANT_ORDER = { "StandardInfantry", "ShieldGuard", "Berserker", "EliteInfantry", "RoyalKnight" }
local CAVALRY_VARIANT_ORDER = { "StandardCavalry", "ScoutCavalry", "HeavyCavalry", "AssaultCavalry", "RoyalCavalry" }
local ARCHER_VARIANT_ORDER = { "StandardArcher", "SwiftArcher", "LongbowArcher", "Sharpshooter", "RoyalArcher" }
local MAGE_VARIANT_ORDER = { "StandardMage", "FireMage", "FrostMage", "LightningMage", "RoyalMage" }
local selectedInfantryVariantId = "StandardInfantry"
local selectedCavalryVariantId = "StandardCavalry"
local selectedArcherVariantId = "StandardArcher"
local selectedMageVariantId = "StandardMage"

local infVarBtn = Instance.new("TextButton")
infVarBtn.Name = "InfantryVariantSelectButton"
infVarBtn.Size = UDim2.new(1, -16, 0, 26)
infVarBtn.Position = UDim2.new(0, 8, 0, 54)
infVarBtn.BackgroundColor3 = Color3.fromRGB(58, 52, 74)
infVarBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
infVarBtn.Font = Enum.Font.GothamBold
infVarBtn.TextSize = 11
infVarBtn.Text = "Piyade Türü: Standart Piyade (Değiştir)"
infVarBtn.Parent = armyPanel
addCorner(infVarBtn, 6)

local trainBtn = Instance.new("TextButton")
trainBtn.Name = "TrainInfantryButton"
trainBtn.Size = UDim2.new(1, -16, 0, 34)
trainBtn.Position = UDim2.new(0, 8, 0, 84)
trainBtn.BackgroundColor3 = Color3.fromRGB(186, 62, 62)
trainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
trainBtn.Font = Enum.Font.GothamBold
trainBtn.TextSize = 12
trainBtn.Text = "+ Piyade Eğit (10 Odun, 25 Gıda)"
trainBtn.Parent = armyPanel
addCorner(trainBtn, 8)

local cavVarBtn = Instance.new("TextButton")
cavVarBtn.Name = "CavalryVariantSelectButton"
cavVarBtn.Size = UDim2.new(1, -16, 0, 26)
cavVarBtn.Position = UDim2.new(0, 8, 0, 122)
cavVarBtn.BackgroundColor3 = Color3.fromRGB(68, 58, 44)
cavVarBtn.TextColor3 = Color3.fromRGB(244, 240, 224)
cavVarBtn.Font = Enum.Font.GothamBold
cavVarBtn.TextSize = 11
cavVarBtn.Text = "Süvari Türü: Standart Süvari (Değiştir)"
cavVarBtn.Parent = armyPanel
addCorner(cavVarBtn, 6)

local trainCavalryBtn = Instance.new("TextButton")
trainCavalryBtn.Name = "TrainCavalryButton"
trainCavalryBtn.Size = UDim2.new(1, -16, 0, 34)
trainCavalryBtn.Position = UDim2.new(0, 8, 0, 152)
trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(178, 128, 42)
trainCavalryBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
trainCavalryBtn.Font = Enum.Font.GothamBold
trainCavalryBtn.TextSize = 11
trainCavalryBtn.Text = "+ Süvari Eğit (60 Odun, 60 Gıda · Merge 1)"
trainCavalryBtn.Parent = armyPanel
addCorner(trainCavalryBtn, 8)
trainCavalryBtn.Activated:Connect(function()
	local vid = selectedCavalryVariantId
	local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
	local ok, res = pcall(function() return trainSoldierFunc:InvokeServer("Cavalry", vid) end)
	feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then ((vDef and vDef.displayName or "Süvari") .. " eğitildi!") else ((res and res.reason) or "Süvari eğitilemedi") })
end)

local archerVarBtn = Instance.new("TextButton")
archerVarBtn.Name = "ArcherVariantSelectButton"
archerVarBtn.Size = UDim2.new(1, -16, 0, 26)
archerVarBtn.Position = UDim2.new(0, 8, 0, 190)
archerVarBtn.BackgroundColor3 = Color3.fromRGB(44, 72, 54)
archerVarBtn.TextColor3 = Color3.fromRGB(234, 248, 238)
archerVarBtn.Font = Enum.Font.GothamBold
archerVarBtn.TextSize = 11
archerVarBtn.Text = "Okçu: Standart Okçu (Değiştir)"
archerVarBtn.Parent = armyPanel
addCorner(archerVarBtn, 6)

local trainArcherBtn = Instance.new("TextButton")
trainArcherBtn.Name = "TrainArcherButton"
trainArcherBtn.Size = UDim2.new(1, -16, 0, 32)
trainArcherBtn.Position = UDim2.new(0, 8, 0, 220)
trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
trainArcherBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
trainArcherBtn.Font = Enum.Font.GothamBold
trainArcherBtn.TextSize = 11
trainArcherBtn.Text = "+ Okçu Eğit (20 Odun, 20 Gıda · Merge 2)"
trainArcherBtn.Parent = armyPanel
addCorner(trainArcherBtn, 8)

local mageVarBtn = Instance.new("TextButton")
mageVarBtn.Name = "MageVariantSelectButton"
mageVarBtn.Size = UDim2.new(1, -16, 0, 24)
mageVarBtn.Position = UDim2.new(0, 8, 0, 256)
mageVarBtn.BackgroundColor3 = Color3.fromRGB(64, 42, 92)
mageVarBtn.TextColor3 = Color3.fromRGB(242, 232, 255)
mageVarBtn.Font = Enum.Font.GothamBold
mageVarBtn.TextSize = 11
mageVarBtn.Text = "Büyücü: Standart Büyücü (Değiştir)"
mageVarBtn.Parent = armyPanel
addCorner(mageVarBtn, 6)

local trainMageBtn = Instance.new("TextButton")
trainMageBtn.Name = "TrainMageButton"
trainMageBtn.Size = UDim2.new(1, -16, 0, 32)
trainMageBtn.Position = UDim2.new(0, 8, 0, 284)
trainMageBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
trainMageBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
trainMageBtn.Font = Enum.Font.GothamBold
trainMageBtn.TextSize = 11
trainMageBtn.Text = "+ Büyücü Eğit (40O, 40G, 30A · Merge 3)"
trainMageBtn.Parent = armyPanel
addCorner(trainMageBtn, 8)

local attackBtn = Instance.new("TextButton")
attackBtn.Name = "AttackCampButton"
attackBtn.Size = UDim2.new(1, -16, 0, 36)
attackBtn.Position = UDim2.new(0, 8, 0, 320)
attackBtn.BackgroundColor3 = Color3.fromRGB(214, 104, 38)
attackBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
attackBtn.Font = Enum.Font.GothamBold
attackBtn.TextSize = 13
attackBtn.Text = "Haydut Kampına Saldır"
attackBtn.Parent = armyPanel
addCorner(attackBtn, 8)

-- G9.3-C Minimal soldier dismissal button (dismisses first non-fighting own soldier, 0 refund)
local dismissSoldierBtn = Instance.new("TextButton")
dismissSoldierBtn.Name = "DismissSoldierButton"
dismissSoldierBtn.Size = UDim2.new(1, -16, 0, 28)
dismissSoldierBtn.Position = UDim2.new(0, 8, 0, 362)
dismissSoldierBtn.BackgroundColor3 = Color3.fromRGB(154, 52, 52)
dismissSoldierBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dismissSoldierBtn.Font = Enum.Font.GothamBold
dismissSoldierBtn.TextSize = 11
dismissSoldierBtn.Text = "Seçili/Boşta Askeri Terhis Et (0 İade)"
dismissSoldierBtn.Parent = armyPanel
addCorner(dismissSoldierBtn, 8)
dismissSoldierBtn.Activated:Connect(function()
	local soldiers = currentState and currentState.combat and currentState.combat.soldiers or {}
	local targetId: string? = nil
	for _, s in ipairs(soldiers) do
		if s.state ~= "Fighting" and s.state ~= "GuardChasing" then
			targetId = s.id
			break
		end
	end
	if not targetId then
		feedbackEvent:Fire({ ok = false, text = "Terhis edilebilecek savaş dışı asker yok" })
		return
	end
	local reqId = "DisSol_" .. HttpService:GenerateGUID(false)
	local civId = currentState and currentState.civilizationRunId or nil
	local ok, res = pcall(function()
		return dismissSoldierFunc:InvokeServer(targetId, reqId, civId)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = "Asker terhis edildi (0 iade)" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Asker terhis edilemedi" })
	end
end)

armyPanel.Size = UDim2.new(0, 312, 0, 398)
armyPanel.Position = UDim2.new(1, -324, 1, -464)

local ageBtn = Instance.new("TextButton")
ageBtn.Name = "AdvanceAgeButton"
ageBtn.Size = UDim2.new(0, 110, 0, 46)
ageBtn.Position = UDim2.new(1, -636, 1, -58)
ageBtn.BackgroundColor3 = Color3.fromRGB(154, 86, 212)
ageBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ageBtn.Font = Enum.Font.GothamBold
ageBtn.TextSize = 15
ageBtn.Text = "Çağ Atla"
ageBtn.Parent = screenGui
addCorner(ageBtn, 10)

-- W6.2 Minimal World Management Button, Panel & Explicit Confirmation Modal
local worldBtn = Instance.new("TextButton")
worldBtn.Name = "WorldButton"
worldBtn.Size = UDim2.new(0, 96, 0, 46)
worldBtn.Position = UDim2.new(1, -740, 1, -58)
worldBtn.BackgroundColor3 = Color3.fromRGB(58, 108, 148)
worldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
worldBtn.Font = Enum.Font.GothamBold
worldBtn.TextSize = 15
worldBtn.Text = "Dünya"
worldBtn.Parent = screenGui
addCorner(worldBtn, 10)

-- M1 Merge Button, Panel & Explicit Second Confirmation Modal
local mergeBtn = Instance.new("TextButton")
mergeBtn.Name = "MergeButton"
mergeBtn.Size = UDim2.new(0, 96, 0, 46)
mergeBtn.Position = UDim2.new(1, -844, 1, -58)
mergeBtn.BackgroundColor3 = Color3.fromRGB(186, 134, 38)
mergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mergeBtn.Font = Enum.Font.GothamBold
mergeBtn.TextSize = 15
mergeBtn.Text = "Merge"
mergeBtn.Parent = screenGui
addCorner(mergeBtn, 10)

local mergePanel = Instance.new("Frame")
mergePanel.Name = "MergePanel"
mergePanel.Size = UDim2.new(0, 410, 0, 430)
mergePanel.Position = UDim2.new(0.5, -205, 0.5, -215)
mergePanel.BackgroundColor3 = Color3.fromRGB(22, 24, 36)
mergePanel.BackgroundTransparency = 0.06
mergePanel.Visible = false
mergePanel.Parent = screenGui
addCorner(mergePanel, 12)

local mergeTitle = Instance.new("TextLabel")
mergeTitle.Name = "MergeTitle"
mergeTitle.Size = UDim2.new(1, -48, 0, 28)
mergeTitle.Position = UDim2.new(0, 12, 0, 8)
mergeTitle.BackgroundTransparency = 1
mergeTitle.Font = Enum.Font.GothamBold
mergeTitle.TextSize = 15
mergeTitle.TextXAlignment = Enum.TextXAlignment.Left
mergeTitle.TextColor3 = Color3.fromRGB(255, 214, 112)
mergeTitle.Text = "Merge İlerlemesi"
mergeTitle.Parent = mergePanel

local mergeCloseBtn = Instance.new("TextButton")
mergeCloseBtn.Size = UDim2.new(0, 28, 0, 28)
mergeCloseBtn.Position = UDim2.new(1, -36, 0, 8)
mergeCloseBtn.BackgroundColor3 = Color3.fromRGB(92, 54, 54)
mergeCloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mergeCloseBtn.Font = Enum.Font.GothamBold
mergeCloseBtn.TextSize = 13
mergeCloseBtn.Text = "X"
mergeCloseBtn.Parent = mergePanel
addCorner(mergeCloseBtn, 6)

local mergeBodyScroll = Instance.new("ScrollingFrame")
mergeBodyScroll.Name = "MergeBodyScroll"
mergeBodyScroll.Size = UDim2.new(1, -24, 1, -102)
mergeBodyScroll.Position = UDim2.new(0, 12, 0, 42)
mergeBodyScroll.BackgroundTransparency = 1
mergeBodyScroll.BorderSizePixel = 0
mergeBodyScroll.ScrollBarThickness = 5
mergeBodyScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
mergeBodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
mergeBodyScroll.Parent = mergePanel

local mergeBodyLabel = Instance.new("TextLabel")
mergeBodyLabel.Name = "MergeBodyLabel"
mergeBodyLabel.Size = UDim2.new(1, -8, 0, 0)
mergeBodyLabel.AutomaticSize = Enum.AutomaticSize.Y
mergeBodyLabel.BackgroundTransparency = 1
mergeBodyLabel.Font = Enum.Font.Gotham
mergeBodyLabel.TextSize = 12
mergeBodyLabel.TextWrapped = true
mergeBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
mergeBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
mergeBodyLabel.TextColor3 = Color3.fromRGB(228, 234, 244)
mergeBodyLabel.Text = "Merge gereksinimleri yükleniyor..."
mergeBodyLabel.Parent = mergeBodyScroll

local startMergeBtn = Instance.new("TextButton")
startMergeBtn.Name = "StartMergeButton"
startMergeBtn.Size = UDim2.new(1, -24, 0, 38)
startMergeBtn.Position = UDim2.new(0, 12, 1, -48)
startMergeBtn.BackgroundColor3 = Color3.fromRGB(186, 134, 38)
startMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
startMergeBtn.Font = Enum.Font.GothamBold
startMergeBtn.TextSize = 14
startMergeBtn.Text = "Merge Yap"
startMergeBtn.Parent = mergePanel
addCorner(startMergeBtn, 8)

local confirmMergeModal = Instance.new("Frame")
confirmMergeModal.Name = "ConfirmMergeModal"
confirmMergeModal.Size = UDim2.new(0, 390, 0, 290)
confirmMergeModal.Position = UDim2.new(0.5, -195, 0.5, -145)
confirmMergeModal.BackgroundColor3 = Color3.fromRGB(28, 22, 34)
confirmMergeModal.BackgroundTransparency = 0.04
confirmMergeModal.Visible = false
confirmMergeModal.ZIndex = 12
confirmMergeModal.Parent = screenGui
addCorner(confirmMergeModal, 12)

local confirmMergeTitle = Instance.new("TextLabel")
confirmMergeTitle.Size = UDim2.new(1, -20, 0, 28)
confirmMergeTitle.Position = UDim2.new(0, 10, 0, 10)
confirmMergeTitle.BackgroundTransparency = 1
confirmMergeTitle.Font = Enum.Font.GothamBold
confirmMergeTitle.TextSize = 15
confirmMergeTitle.TextColor3 = Color3.fromRGB(255, 214, 112)
confirmMergeTitle.Text = "Merge Onayı (Medeniyet Yenilenir)"
confirmMergeTitle.ZIndex = 13
confirmMergeTitle.Parent = confirmMergeModal

local confirmMergeBody = Instance.new("TextLabel")
confirmMergeBody.Size = UDim2.new(1, -20, 0, 186)
confirmMergeBody.Position = UDim2.new(0, 10, 0, 42)
confirmMergeBody.BackgroundTransparency = 1
confirmMergeBody.Font = Enum.Font.Gotham
confirmMergeBody.TextSize = 12
confirmMergeBody.TextWrapped = true
confirmMergeBody.TextXAlignment = Enum.TextXAlignment.Left
confirmMergeBody.TextYAlignment = Enum.TextYAlignment.Top
confirmMergeBody.TextColor3 = Color3.fromRGB(235, 238, 246)
confirmMergeBody.Text = ""
confirmMergeBody.ZIndex = 13
confirmMergeBody.Parent = confirmMergeModal

local confirmMergeBtn = Instance.new("TextButton")
confirmMergeBtn.Name = "ConfirmMergeButton"
confirmMergeBtn.Size = UDim2.new(0.48, -12, 0, 38)
confirmMergeBtn.Position = UDim2.new(0, 10, 1, -48)
confirmMergeBtn.BackgroundColor3 = Color3.fromRGB(198, 136, 36)
confirmMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
confirmMergeBtn.Font = Enum.Font.GothamBold
confirmMergeBtn.TextSize = 13
confirmMergeBtn.Text = "Onayla"
confirmMergeBtn.ZIndex = 13
confirmMergeBtn.Parent = confirmMergeModal
addCorner(confirmMergeBtn, 8)

local cancelMergeBtn = Instance.new("TextButton")
cancelMergeBtn.Name = "CancelMergeButton"
cancelMergeBtn.Size = UDim2.new(0.48, -12, 0, 38)
cancelMergeBtn.Position = UDim2.new(0.52, 2, 1, -48)
cancelMergeBtn.BackgroundColor3 = Color3.fromRGB(64, 74, 92)
cancelMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
cancelMergeBtn.Font = Enum.Font.GothamBold
cancelMergeBtn.TextSize = 13
cancelMergeBtn.Text = "İptal"
cancelMergeBtn.ZIndex = 13
cancelMergeBtn.Parent = confirmMergeModal
addCorner(cancelMergeBtn, 8)

mergeBtn.Activated:Connect(function()
	mergePanel.Visible = not mergePanel.Visible
	if not mergePanel.Visible then
		confirmMergeModal.Visible = false
	end
end)
mergeCloseBtn.Activated:Connect(function()
	mergePanel.Visible = false
	confirmMergeModal.Visible = false
end)
startMergeBtn.Activated:Connect(function()
	local m = currentState.merge
	if not m or not m.canMerge then
		feedbackEvent:Fire({ ok = false, text = (m and m.isUnknown and "Geçiş sonucu doğrulanıyor; lütfen yeniden bağlan") or (m and m.firstMissing and ("Eksik hedef: " .. m.firstMissing)) or "Merge gereksinimleri henüz tamamlanmadı" })
		return
	end
	confirmMergeModal.Visible = true
end)
cancelMergeBtn.Activated:Connect(function()
	confirmMergeModal.Visible = false
	feedbackEvent:Fire({ ok = true, text = "Merge işlemi iptal edildi." })
end)

local mergeBusy = false
confirmMergeBtn.Activated:Connect(function()
	if mergeBusy then return end
	mergeBusy = true
	startMergeBtn.Active = false
	startMergeBtn.Text = "Merge İşleniyor..."
	local m = currentState.merge
	local targetMerge = m and m.nextMerge or ((m and m.currentMerge or 0) + 1)
	local unlockStr = if m and m.unlockLabels and #m.unlockLabels > 0 then table.concat(m.unlockLabels, ", ") else "Yeni kalıcı içerikler"
	local srcCivId = m and m.civilizationRunId or nil
	local trId = "MG_" .. HttpService:GenerateGUID(false)
	local ok, res = pcall(function()
		return requestMergeFunc:InvokeServer(trId, true, srcCivId)
	end)
	mergeBusy = false
	confirmMergeModal.Visible = false
	if ok and res and res.ok then
		mergePanel.Visible = false
		feedbackEvent:Fire({ ok = true, text = string.format("Merge %d tamamlandı! Açılanlar: %s.", targetMerge, unlockStr) })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Merge tamamlanamadı" })
	end
end)

local worldPanel = Instance.new("Frame")
worldPanel.Name = "WorldPanel"
worldPanel.Size = UDim2.new(0, 320, 0, 214)
worldPanel.Position = UDim2.new(0.5, -160, 0.5, -107)
worldPanel.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
worldPanel.BackgroundTransparency = 0.08
worldPanel.Visible = false
worldPanel.Parent = screenGui
addCorner(worldPanel, 12)

local worldTitle = Instance.new("TextLabel")
worldTitle.Size = UDim2.new(1, -20, 0, 28)
worldTitle.Position = UDim2.new(0, 10, 0, 8)
worldTitle.BackgroundTransparency = 1
worldTitle.Font = Enum.Font.GothamBold
worldTitle.TextSize = 16
worldTitle.TextXAlignment = Enum.TextXAlignment.Left
worldTitle.TextColor3 = Color3.fromRGB(240, 246, 255)
worldTitle.Text = "Dünya & Medeniyet Oturumu"
worldTitle.Parent = worldPanel

local worldInfoLabel = Instance.new("TextLabel")
worldInfoLabel.Name = "WorldInfoLabel"
worldInfoLabel.Size = UDim2.new(1, -20, 0, 86)
worldInfoLabel.Position = UDim2.new(0, 10, 0, 40)
worldInfoLabel.BackgroundTransparency = 1
worldInfoLabel.Font = Enum.Font.Gotham
worldInfoLabel.TextSize = 13
worldInfoLabel.TextWrapped = true
worldInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
worldInfoLabel.TextYAlignment = Enum.TextYAlignment.Top
worldInfoLabel.TextColor3 = Color3.fromRGB(214, 224, 238)
worldInfoLabel.Text = "Kalıcı Merge: 0\nMedeniyet Çağı: 1\nDünya Durumu: Aktif"
worldInfoLabel.Parent = worldPanel

local resumeCivBtn = Instance.new("TextButton")
resumeCivBtn.Name = "ResumeCivButton"
resumeCivBtn.Size = UDim2.new(1, -20, 0, 34)
resumeCivBtn.Position = UDim2.new(0, 10, 0, 130)
resumeCivBtn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
resumeCivBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
resumeCivBtn.Font = Enum.Font.GothamBold
resumeCivBtn.TextSize = 13
resumeCivBtn.Text = "Medeniyetime Devam Et"
resumeCivBtn.Parent = worldPanel
addCorner(resumeCivBtn, 8)

local startNewWorldBtn = Instance.new("TextButton")
startNewWorldBtn.Name = "StartNewWorldButton"
startNewWorldBtn.Size = UDim2.new(1, -20, 0, 34)
startNewWorldBtn.Position = UDim2.new(0, 10, 0, 170)
startNewWorldBtn.BackgroundColor3 = Color3.fromRGB(178, 66, 56)
startNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
startNewWorldBtn.Font = Enum.Font.GothamBold
startNewWorldBtn.TextSize = 13
startNewWorldBtn.Text = "Yeni Dünya Başlat"
startNewWorldBtn.Parent = worldPanel
addCorner(startNewWorldBtn, 8)

local confirmNewWorldModal = Instance.new("Frame")
confirmNewWorldModal.Name = "ConfirmNewWorldModal"
confirmNewWorldModal.Size = UDim2.new(0, 360, 0, 260)
confirmNewWorldModal.Position = UDim2.new(0.5, -180, 0.5, -130)
confirmNewWorldModal.BackgroundColor3 = Color3.fromRGB(24, 20, 28)
confirmNewWorldModal.BackgroundTransparency = 0.04
confirmNewWorldModal.Visible = false
confirmNewWorldModal.ZIndex = 10
confirmNewWorldModal.Parent = screenGui
addCorner(confirmNewWorldModal, 12)

local confirmTitle = Instance.new("TextLabel")
confirmTitle.Size = UDim2.new(1, -20, 0, 28)
confirmTitle.Position = UDim2.new(0, 10, 0, 10)
confirmTitle.BackgroundTransparency = 1
confirmTitle.Font = Enum.Font.GothamBold
confirmTitle.TextSize = 15
confirmTitle.TextColor3 = Color3.fromRGB(255, 204, 102)
confirmTitle.Text = "Yeni Dünya Onayı (Merge Artmaz)"
confirmTitle.ZIndex = 11
confirmTitle.Parent = confirmNewWorldModal

local confirmBody = Instance.new("TextLabel")
confirmBody.Name = "ConfirmNewWorldBody"
confirmBody.Size = UDim2.new(1, -20, 0, 156)
confirmBody.Position = UDim2.new(0, 10, 0, 42)
confirmBody.BackgroundTransparency = 1
confirmBody.Font = Enum.Font.Gotham
confirmBody.TextSize = 12
confirmBody.TextWrapped = true
confirmBody.TextXAlignment = Enum.TextXAlignment.Left
confirmBody.TextYAlignment = Enum.TextYAlignment.Top
confirmBody.TextColor3 = Color3.fromRGB(232, 236, 244)
confirmBody.Text = "KORUNACAK (Kalıcı Profil):\n• Merge Sayısı, RNG Koleksiyonu, Ekipmanlar, Parça (Shard)\n\nSIFIRLANACAK (Geçici Medeniyet):\n• Binalar, Kaynaklar (Odun/Taş/Gıda/Altın), Askerler, İşçiler\n• Medeniyet Skill Tree, Çağ, Üretim Kampları, Savunma Kuleleri, Fetihler\n\nNot: Yeni Dünya başlatmak Merge sayısını artırmaz."
confirmBody.ZIndex = 11
confirmBody.Parent = confirmNewWorldModal

local confirmNewWorldBtn = Instance.new("TextButton")
confirmNewWorldBtn.Name = "ConfirmNewWorldButton"
confirmNewWorldBtn.Size = UDim2.new(0.48, -12, 0, 38)
confirmNewWorldBtn.Position = UDim2.new(0, 10, 1, -48)
confirmNewWorldBtn.BackgroundColor3 = Color3.fromRGB(194, 58, 52)
confirmNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
confirmNewWorldBtn.Font = Enum.Font.GothamBold
confirmNewWorldBtn.TextSize = 13
confirmNewWorldBtn.Text = "Onayla (Yeni Dünya)"
confirmNewWorldBtn.ZIndex = 11
confirmNewWorldBtn.Parent = confirmNewWorldModal
addCorner(confirmNewWorldBtn, 8)

local cancelNewWorldBtn = Instance.new("TextButton")
cancelNewWorldBtn.Name = "CancelNewWorldButton"
cancelNewWorldBtn.Size = UDim2.new(0.48, -12, 0, 38)
cancelNewWorldBtn.Position = UDim2.new(0.52, 2, 1, -48)
cancelNewWorldBtn.BackgroundColor3 = Color3.fromRGB(64, 74, 92)
cancelNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
cancelNewWorldBtn.Font = Enum.Font.GothamBold
cancelNewWorldBtn.TextSize = 13
cancelNewWorldBtn.Text = "İptal"
cancelNewWorldBtn.ZIndex = 11
cancelNewWorldBtn.Parent = confirmNewWorldModal
addCorner(cancelNewWorldBtn, 8)

worldBtn.Activated:Connect(function()
	worldPanel.Visible = not worldPanel.Visible
	if not worldPanel.Visible then
		confirmNewWorldModal.Visible = false
	end
end)

resumeCivBtn.Activated:Connect(function()
	worldPanel.Visible = false
	confirmNewWorldModal.Visible = false
	feedbackEvent:Fire({ ok = true, text = "Mevcut medeniyetine devam ediyorsun." })
end)

startNewWorldBtn.Activated:Connect(function()
	confirmNewWorldModal.Visible = true
end)

cancelNewWorldBtn.Activated:Connect(function()
	confirmNewWorldModal.Visible = false
	feedbackEvent:Fire({ ok = true, text = "Yeni dünya işlemi iptal edildi." })
end)

local newWorldBusy = false
confirmNewWorldBtn.Activated:Connect(function()
	if newWorldBusy then return end
	newWorldBusy = true
	local trId = "NW_" .. HttpService:GenerateGUID(false)
	local ok, res = pcall(function()
		return requestNewWorldFunc:InvokeServer(trId, true)
	end)
	newWorldBusy = false
	confirmNewWorldModal.Visible = false
	if ok and res and res.ok then
		worldPanel.Visible = false
		feedbackEvent:Fire({ ok = true, text = "Yeni dünya başlatıldı! Kalıcı profilin (Merge, Koleksiyon, Ekipman, Parça) korundu." })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yeni dünya başlatılamadı" })
	end
end)

local armyBtn = Instance.new("TextButton")
armyBtn.Name = "ArmyToggleButton"
armyBtn.Size = UDim2.new(0, 108, 0, 46)
armyBtn.Position = UDim2.new(1, -518, 1, -58)
armyBtn.BackgroundColor3 = Color3.fromRGB(178, 54, 54)
armyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
armyBtn.Font = Enum.Font.GothamBold
armyBtn.TextSize = 16
armyBtn.Text = "Ordu"
armyBtn.Parent = screenGui
addCorner(armyBtn, 10)

local workersBtn = Instance.new("TextButton")
workersBtn.Name = "WorkersToggleButton"
workersBtn.Size = UDim2.new(0, 116, 0, 46)
workersBtn.Position = UDim2.new(1, -400, 1, -58)
workersBtn.BackgroundColor3 = Color3.fromRGB(214, 146, 42)
workersBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
workersBtn.Font = Enum.Font.GothamBold
workersBtn.TextSize = 16
workersBtn.Text = "İşçiler"
workersBtn.Parent = screenGui
addCorner(workersBtn, 10)

local buildBtn = Instance.new("TextButton")
buildBtn.Name = "BuildToggleButton"
buildBtn.Size = UDim2.new(0, 116, 0, 46)
buildBtn.Position = UDim2.new(1, -276, 1, -58)
buildBtn.BackgroundColor3 = Color3.fromRGB(48, 156, 92)
buildBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
buildBtn.Font = Enum.Font.GothamBold
buildBtn.TextSize = 16
buildBtn.Text = "İnşa"
buildBtn.Parent = screenGui
addCorner(buildBtn, 10)

local homeBtn = Instance.new("TextButton")
homeBtn.Name = "ReturnHomeButton"
homeBtn.Size = UDim2.new(0, 140, 0, 46)
homeBtn.Position = UDim2.new(1, -152, 1, -58)
homeBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
homeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
homeBtn.Font = Enum.Font.GothamBold
homeBtn.TextSize = 16
homeBtn.Text = "Köye Dön (H)"
homeBtn.Parent = screenGui
addCorner(homeBtn, 10)

local currentPlotId: number? = nil
local currentState = {
	resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0 },
	passiveGold = { ratePerMin = 0, baseRatePerMin = 0, bonusPct = 0, taxationUnlocked = false },
	buildingDetails = {},
	popUsed = 0,
	popCap = 4,
	age = 1,
	ageName = "Yerleşim Çağı",
}

local function formatUpgradeCost(cost: { [string]: number }?): string
	if type(cost) ~= "table" then return "" end
	local parts = {}
	if (cost.Wood or 0) > 0 then table.insert(parts, tostring(cost.Wood) .. "O") end
	if (cost.Stone or 0) > 0 then table.insert(parts, tostring(cost.Stone) .. "T") end
	if (cost.Food or 0) > 0 then table.insert(parts, tostring(cost.Food) .. "G") end
	if (cost.Gold or 0) > 0 then table.insert(parts, tostring(cost.Gold) .. " Altın") end
	return table.concat(parts, ", ")
end

local function refreshUpgradeButton()
	if not selectedHouseId then
		upgradeBtn.Visible = false
		return
	end
	local det = currentState.buildingDetails and currentState.buildingDetails[selectedHouseId]
	if not det or det.level >= det.maxLevel or not det.nextUpgradeCost then
		upgradeBtn.Visible = false
		return
	end
	upgradeBtn.Visible = true
	local costStr = formatUpgradeCost(det.nextUpgradeCost)
	local goldHint = if (det.nextBaseGoldPerMin or 0) > 0
		then string.format(" · %d→%d Altın/dk", det.currentBaseGoldPerMin or 0, det.nextBaseGoldPerMin or 0)
		else ""
	upgradeBtn.Size = UDim2.new(0, 310, 0, 42)
	upgradeBtn.Text = string.format("Yükselt Lv.%d (%s%s)", det.level + 1, costStr, goldHint)
end

local function refreshTopBar()
	local ageTag = currentState.ageName or "Yerleşim Çağı"
	local wRate, sRate, fRate = 0, 0, 0
	for _, w in ipairs(currentState.workers or {}) do
		if w.resourceType == "Wood" then
			wRate += Config.OFFLINE.RATES_PER_MIN.Wood
		elseif w.resourceType == "Stone" then
			sRate += Config.OFFLINE.RATES_PER_MIN.Stone
		elseif w.resourceType == "Food" then
			fRate += Config.OFFLINE.RATES_PER_MIN.Food
		end
	end
	local pg = currentState.passiveGold or {}
	local goldRate = pg.ratePerMin or 0
	local taxTag = if pg.taxationUnlocked then "Vergi: Açık" else "Vergi: Kapalı"
	local goldRateStr = if goldRate == math.floor(goldRate) then tostring(math.floor(goldRate)) else string.format("%.1f", goldRate)
	topLabel.TextSize = 13
	local ironStr = if (currentState.age or 1) >= 3 or (currentState.resources.IronOre or 0) > 0 or (currentState.resources.Iron or 0) > 0
		then string.format(" | DC:%d | D:%d", currentState.resources.IronOre or 0, currentState.resources.Iron or 0)
		else ""
	topLabel.Text = string.format(
		"%s | Odun:%d (+%d/dk) | Taş:%d (+%d/dk) | Gıda:%d (+%d/dk) | Altın:%d (+%s/dk · %s)%s | Nüfus:%d/%d",
		ageTag,
		currentState.resources.Wood or 0, wRate,
		currentState.resources.Stone or 0, sRate,
		currentState.resources.Food or 0, fRate,
		currentState.resources.Gold or 0, goldRateStr, taxTag,
		ironStr,
		currentState.popUsed or 0,
		currentState.popCap or 4
	)
	ageBtn.Visible = (currentState.age or 1) < #Config.AGES
	local bc = currentState.buildingCounts
	local curMergeLvl = (currentState.persistentProfile and currentState.persistentProfile.mergeCount) or 0
	if bc then
		houseBtn.Text = string.format("Ev %d/%d (%dO, %dT · +%d Nüf)", bc.House or 0, bc.HouseCap or 3, houseDef.cost.Wood, houseDef.cost.Stone, houseDef.populationBonus)
		barracksBtn.Text = string.format("Kışla %d/%d (%dO, %dT)", bc.Barracks or 0, bc.BarracksCap or 1, barracksDef.cost.Wood, barracksDef.cost.Stone)
		local stableTag = if curMergeLvl >= 1 then string.format("%d/%d", bc.Stable or 0, bc.StableCap or 1) else "Kilitli: Merge 1"
		stableBtn.BackgroundColor3 = if curMergeLvl >= 1 then Color3.fromRGB(168, 122, 46) else Color3.fromRGB(64, 68, 78)
		stableBtn.Text = string.format("Ahır [%s] (%dO, %dT · +3 Ordu)", stableTag, stableDef.cost.Wood, stableDef.cost.Stone)
		local archTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcheryRange or 0, bc.ArcheryRangeCap or 1) else "Kilitli: Merge 2"
		archeryRangeBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(54, 138, 82) else Color3.fromRGB(64, 68, 78)
		archeryRangeBtn.Text = string.format("Okçu Eğitim [%s] (%dO, %dT · +4 Ordu)", archTag, archeryDef.cost.Wood, archeryDef.cost.Stone)
		local mageAcadTag = if curMergeLvl >= 3 then string.format("%d/%d", bc.MageAcademy or 0, bc.MageAcademyCap or 1) else "Kilitli: Merge 3"
		mageAcademyBtn.BackgroundColor3 = if curMergeLvl >= 3 then Color3.fromRGB(116, 62, 186) else Color3.fromRGB(64, 68, 78)
		mageAcademyBtn.Text = string.format("Büyücü Akad. [%s] (%dO,%dT,%dA · +3 Ordu)", mageAcadTag, mageAcadDef.cost.Wood, mageAcadDef.cost.Stone, mageAcadDef.cost.Gold)
		local towerTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcherTower or 0, bc.ArcherTowerCap or 2) else "Kilitli: Merge 2"
		towerBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(116, 86, 154) else Color3.fromRGB(64, 68, 78)
		towerBtn.Text = string.format("Okçu Kulesi [%s] (%dO, %dT)", towerTag, towerDef.cost.Wood, towerDef.cost.Stone)
	end
	skillTreeWidget.Refresh(currentState.skills)
	refreshCampPanel()
	refreshTowerPanel()
	refreshUpgradeButton()
	firstPendingCampId = nil
	for _, c in ipairs(currentState.camps or {}) do
		if c.pendingPlacement then
			firstPendingCampId = c.id
			pendingCampBtn.Text = "Bekleyen Kampı Yerleştir: " .. tostring(c.name)
			break
		end
	end
	pendingCampBtn.Visible = (firstPendingCampId ~= nil)
end

homeBtn.Activated:Connect(function()
	focusEvent:Fire()
end)

buildBtn.Activated:Connect(function()
	workerPanel.Visible = false
	armyPanel.Visible = false
	buildPanel.Visible = not buildPanel.Visible
	if not buildPanel.Visible then
		buildModeEvent:Fire(nil)
	end
end)

workersBtn.Activated:Connect(function()
	buildPanel.Visible = false
	armyPanel.Visible = false
	buildModeEvent:Fire(nil)
	workerPanel.Visible = not workerPanel.Visible
end)

armyBtn.Activated:Connect(function()
	buildPanel.Visible = false
	workerPanel.Visible = false
	buildModeEvent:Fire(nil)
	armyPanel.Visible = not armyPanel.Visible
end)

barracksBtn.Activated:Connect(function()
	buildModeEvent:Fire("Barracks")
	infoLabel.TextColor3 = Color3.fromRGB(255, 196, 160)
	infoLabel.Text = "İnşaat modu: Kışla yerleştirmek için boş bir hücreye tıkla"
end)

local function getOwnedSoldierVariants(orderList: { string }, defaultId: string): { string }
	local col = currentState.rng and currentState.rng.collection or {}
	local owned = {}
	for _, vid in ipairs(orderList) do
		if vid == defaultId or col[vid] == true then
			table.insert(owned, vid)
		end
	end
	if #owned == 0 then
		table.insert(owned, defaultId)
	end
	return owned
end

local function computeScaledSoldierCostText(unitType: string, variantId: string): string
	local base = Config.SOLDIER_TYPES[unitType]
	if not base or type(base.cost) ~= "table" then return "" end
	local keepId = currentState.rng and currentState.rng.activeVariant or "Standard"
	local keepDef = Config.RNG.KEEP_VARIANTS[keepId] or Config.RNG.KEEP_VARIANTS.Standard
	local keepMult = (keepDef and keepDef.modifiers and keepDef.modifiers.soldierCostMult) or 1.0
	local vDef = ContentCatalog.SOLDIER_VARIANTS[variantId]
	local varMult = (vDef and vDef.trainingCostMultiplier) or 1.0
	local scaled: { [string]: number } = {}
	for k, v in pairs(base.cost) do
		if type(v) == "number" and v > 0 then
			scaled[k] = math.max(1, math.round(v * keepMult * varMult))
		end
	end
	return formatUpgradeCost(scaled)
end

local function refreshSoldierVariantUI()
	local ownedInf = getOwnedSoldierVariants(INFANTRY_VARIANT_ORDER, "StandardInfantry")
	local infValid = false
	for _, vid in ipairs(ownedInf) do if vid == selectedInfantryVariantId then infValid = true; break end end
	if not infValid then selectedInfantryVariantId = "StandardInfantry" end
	local infDef = ContentCatalog.SOLDIER_VARIANTS[selectedInfantryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardInfantry
	infVarBtn.Text = string.format("Piyade: %s (%d Sahip · Değiştir)", infDef.displayName or infDef.name, #ownedInf)
	trainBtn.Text = string.format("+ %s Eğit (%s)", infDef.shortName or infDef.name, computeScaledSoldierCostText("Infantry", selectedInfantryVariantId))

	local ownedCav = getOwnedSoldierVariants(CAVALRY_VARIANT_ORDER, "StandardCavalry")
	local cavValid = false
	for _, vid in ipairs(ownedCav) do if vid == selectedCavalryVariantId then cavValid = true; break end end
	if not cavValid then selectedCavalryVariantId = "StandardCavalry" end
	local cavDef = ContentCatalog.SOLDIER_VARIANTS[selectedCavalryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardCavalry
	cavVarBtn.Text = string.format("Süvari: %s (%d Sahip · Değiştir)", cavDef.displayName or cavDef.name, #ownedCav)

	local ownedArc = getOwnedSoldierVariants(ARCHER_VARIANT_ORDER, "StandardArcher")
	local arcValid = false
	for _, vid in ipairs(ownedArc) do if vid == selectedArcherVariantId then arcValid = true; break end end
	if not arcValid then selectedArcherVariantId = "StandardArcher" end
	local arcDef = ContentCatalog.SOLDIER_VARIANTS[selectedArcherVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardArcher
	archerVarBtn.Text = string.format("Okçu: %s (%d Sahip · Değiştir)", arcDef.displayName or arcDef.name, #ownedArc)

	local ownedMage = getOwnedSoldierVariants(MAGE_VARIANT_ORDER, "StandardMage")
	local mageValid = false
	for _, vid in ipairs(ownedMage) do if vid == selectedMageVariantId then mageValid = true; break end end
	if not mageValid then selectedMageVariantId = "StandardMage" end
	local mageDef = ContentCatalog.SOLDIER_VARIANTS[selectedMageVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardMage
	mageVarBtn.Text = string.format("Büyücü: %s (%d Sahip · Değiştir)", mageDef.displayName or mageDef.name, #ownedMage)
end

infVarBtn.Activated:Connect(function()
	local owned = getOwnedSoldierVariants(INFANTRY_VARIANT_ORDER, "StandardInfantry")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Piyade sekmesinden yeni varyant açabilirsin" })
		return
	end
	local nextIdx = 1
	for i, vid in ipairs(owned) do
		if vid == selectedInfantryVariantId then nextIdx = (i % #owned) + 1; break end
	end
	selectedInfantryVariantId = owned[nextIdx]
	refreshSoldierVariantUI()
end)

cavVarBtn.Activated:Connect(function()
	local owned = getOwnedSoldierVariants(CAVALRY_VARIANT_ORDER, "StandardCavalry")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Süvari sekmesinden (Merge 1) yeni varyant açabilirsin" })
		return
	end
	local nextIdx = 1
	for i, vid in ipairs(owned) do
		if vid == selectedCavalryVariantId then nextIdx = (i % #owned) + 1; break end
	end
	selectedCavalryVariantId = owned[nextIdx]
	refreshSoldierVariantUI()
end)

archerVarBtn.Activated:Connect(function()
	local owned = getOwnedSoldierVariants(ARCHER_VARIANT_ORDER, "StandardArcher")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Okçu sekmesinden (Merge 2) yeni varyant açabilirsin" })
		return
	end
	local nextIdx = 1
	for i, vid in ipairs(owned) do
		if vid == selectedArcherVariantId then nextIdx = (i % #owned) + 1; break end
	end
	selectedArcherVariantId = owned[nextIdx]
	refreshSoldierVariantUI()
end)

mageVarBtn.Activated:Connect(function()
	local owned = getOwnedSoldierVariants(MAGE_VARIANT_ORDER, "StandardMage")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Büyücü sekmesinden (Merge 3) yeni varyant açabilirsin" })
		return
	end
	local nextIdx = 1
	for i, vid in ipairs(owned) do
		if vid == selectedMageVariantId then nextIdx = (i % #owned) + 1; break end
	end
	selectedMageVariantId = owned[nextIdx]
	refreshSoldierVariantUI()
end)

trainBtn.Activated:Connect(function()
	local vid = selectedInfantryVariantId
	local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
	local ok, res = pcall(function()
		return trainSoldierFunc:InvokeServer("Infantry", vid)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Piyade") .. " eğitildi!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Piyade eğitilemedi" })
	end
end)

trainArcherBtn.Activated:Connect(function()
	local vid = selectedArcherVariantId
	local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
	local ok, res = pcall(function()
		return trainSoldierFunc:InvokeServer("Archer", vid)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Okçu") .. " eğitildi!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Okçu eğitilemedi" })
	end
end)

trainMageBtn.Activated:Connect(function()
	local vid = selectedMageVariantId
	local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
	local ok, res = pcall(function()
		return trainSoldierFunc:InvokeServer("Mage", vid)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Büyücü") .. " eğitildi!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Büyücü eğitilemedi" })
	end
end)

attackBtn.Activated:Connect(function()
	local ok, res = pcall(function()
		return attackCampFunc:InvokeServer()
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = "Askerler Haydut Kampına yürüyüşe geçti!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Saldırı başlatılamadı" })
	end
end)

ageBtn.Activated:Connect(function()
	local expAge = currentState and currentState.age or 1
	local cid = currentState and currentState.worldSession and currentState.worldSession.civilizationRunId or nil
	local ok, res = pcall(function()
		return advanceAgeFunc:InvokeServer(expAge, cid)
	end)
	if ok and res and res.ok then
		local newName = (res.state and res.state.ageName) or "yeni çağ"
		feedbackEvent:Fire({ ok = true, text = newName .. " çağına geçildi!" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Çağ atlanamadı" })
	end
end)

local function getOwnedWorkerVariants(): { string }
	local col = currentState.rng and currentState.rng.collection or {}
	local owned = {}
	for _, vid in ipairs(WORKER_VARIANT_ORDER) do
		if vid == "StandardWorker" or col[vid] == true then
			table.insert(owned, vid)
		end
	end
	if #owned == 0 then
		table.insert(owned, "StandardWorker")
	end
	return owned
end

local function refreshWorkerRecruitUI()
	local owned = getOwnedWorkerVariants()
	local found = false
	for _, vid in ipairs(owned) do
		if vid == selectedWorkerVariantId then
			found = true
			break
		end
	end
	if not found then
		selectedWorkerVariantId = "StandardWorker"
	end
	local def = ContentCatalog.WORKER_VARIANTS[selectedWorkerVariantId] or ContentCatalog.WORKER_VARIANTS.StandardWorker
	workerVariantBtn.Text = string.format("Tür: %s (%d Sahip · Değiştir)", def.displayName or def.name, #owned)
	local costStr = formatUpgradeCost(def.recruitCost or Config.WORKER.RECRUIT_COST)
	recruitBtn.Text = string.format("+ %s Yetiştir (%s · %dsn)", def.shortName or def.name, costStr, Config.WORKER.RECRUIT_TIME)
end

workerVariantBtn.Activated:Connect(function()
	local owned = getOwnedWorkerVariants()
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > İşçiler sekmesinden yeni işçi varyantı açabilirsin" })
		return
	end
	local nextIdx = 1
	for i, vid in ipairs(owned) do
		if vid == selectedWorkerVariantId then
			nextIdx = (i % #owned) + 1
			break
		end
	end
	selectedWorkerVariantId = owned[nextIdx]
	refreshWorkerRecruitUI()
end)

recruitBtn.Activated:Connect(function()
	local vid = selectedWorkerVariantId
	local def = ContentCatalog.WORKER_VARIANTS[vid] or ContentCatalog.WORKER_VARIANTS.StandardWorker
	local ok, res = pcall(function()
		return recruitWorkerFunc:InvokeServer(vid)
	end)
	if ok and res and res.ok then
		feedbackEvent:Fire({ ok = true, text = string.format("%s yetiştiriliyor (%d sn)...", def.displayName or def.name, Config.WORKER.RECRUIT_TIME) })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "İşçi yetiştirilemedi" })
	end
end)

local function getOwnedBuildingVariants(orderList: { string }, defaultId: string): { string }
	local col = currentState.rng and currentState.rng.collection or {}
	local owned = {}
	for _, vid in ipairs(orderList) do
		if vid == defaultId or col[vid] == true then
			table.insert(owned, vid)
		end
	end
	if #owned == 0 then
		table.insert(owned, defaultId)
	end
	return owned
end

local function computeScaledBuildingCostStr(defId: string, variantId: string): string
	local base = Config.BUILDINGS[defId]
	if not base or type(base.cost) ~= "table" then return "" end
	local vDef = ContentCatalog.BUILDING_VARIANTS[variantId]
	local mult = (vDef and vDef.costMultiplier) or 1.0
	local scaled: { [string]: number } = {}
	for k, v in pairs(base.cost) do
		if type(v) == "number" and v > 0 then
			scaled[k] = math.max(1, math.round(v * mult))
		end
	end
	return formatUpgradeCost(scaled)
end

local function refreshBuildingVariantUI()
	local bc = currentState.buildingCounts or {}
	-- House
	local ownedH = getOwnedBuildingVariants(HOUSE_VARIANT_ORDER, "StandardHouse")
	local hOk = false
	for _, vid in ipairs(ownedH) do if vid == selectedHouseVariantId then hOk = true; break end end
	if not hOk then selectedHouseVariantId = "StandardHouse" end
	local hDef = ContentCatalog.BUILDING_VARIANTS[selectedHouseVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardHouse
	local hPop = (houseDef.populationBonus or 2) + ((hDef.modifiers and hDef.modifiers.populationBonus) or 0)
	local hGoldBase = 5 * (1 + ((hDef.modifiers and hDef.modifiers.passiveGoldBonus) or 0))
	houseVarBtn.Text = string.format("Ev: %s [%s] (%d Sahip)", hDef.displayName or hDef.name, ContentCatalog.GetRarityDef(hDef.rarity).displayName, #ownedH)
	houseBtn.Text = string.format("%s %d/%d (%s · +%dN · %.1fA/dk)", hDef.shortName or "Ev", bc.House or 0, bc.HouseCap or 3, computeScaledBuildingCostStr("House", selectedHouseVariantId), hPop, hGoldBase)

	-- LumberCamp
	local ownedL = getOwnedBuildingVariants(LUMBER_VARIANT_ORDER, "StandardLumberCamp")
	local lOk = false
	for _, vid in ipairs(ownedL) do if vid == selectedLumberVariantId then lOk = true; break end end
	if not lOk then selectedLumberVariantId = "StandardLumberCamp" end
	local lDef = ContentCatalog.BUILDING_VARIANTS[selectedLumberVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardLumberCamp
	local lCap = (lumberDef.workerCapacity or 3) + ((lDef.modifiers and lDef.modifiers.workerCapacityBonus) or 0)
	lumberVarBtn.Text = string.format("Oduncu: %s (%d Sahip)", lDef.displayName or lDef.name, #ownedL)
	lumberBtn.Text = string.format("%s (%s · %d İşçi · %s)", lDef.shortName or "Oduncu", computeScaledBuildingCostStr("LumberCamp", selectedLumberVariantId), lCap, lDef.bonusText or "")

	-- MiningCamp
	local ownedM = getOwnedBuildingVariants(MINING_VARIANT_ORDER, "StandardMiningCamp")
	local mOk = false
	for _, vid in ipairs(ownedM) do if vid == selectedMiningVariantId then mOk = true; break end end
	if not mOk then selectedMiningVariantId = "StandardMiningCamp" end
	local mDef = ContentCatalog.BUILDING_VARIANTS[selectedMiningVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMiningCamp
	local mCap = (miningDef.workerCapacity or 3) + ((mDef.modifiers and mDef.modifiers.workerCapacityBonus) or 0)
	miningVarBtn.Text = string.format("Madenci: %s (%d Sahip)", mDef.displayName or mDef.name, #ownedM)
	miningBtn.Text = string.format("%s (%s · %d İşçi · %s)", mDef.shortName or "Madenci", computeScaledBuildingCostStr("MiningCamp", selectedMiningVariantId), mCap, mDef.bonusText or "")

	-- ArcherTower (M2.2)
	local curMergeLvl = (currentState.persistentProfile and currentState.persistentProfile.mergeCount) or 0
	local ownedT = getOwnedBuildingVariants(TOWER_VARIANT_ORDER, "StandardArcherTower")
	local tOk = false
	for _, vid in ipairs(ownedT) do if vid == selectedTowerVariantId then tOk = true; break end end
	if not tOk then selectedTowerVariantId = "StandardArcherTower" end
	local tDef = ContentCatalog.BUILDING_VARIANTS[selectedTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardArcherTower
	local tRange = math.round((towerDef.towerRange or 24) * (1 + ((tDef.modifiers and tDef.modifiers.rangeBonus) or 0)) * 10) / 10
	towerVarBtn.Text = string.format("Okçu Kulesi: %s (%d · %.1fM)", tDef.displayName or tDef.name, #ownedT, tRange)
	local towerTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcherTower or 0, bc.ArcherTowerCap or 2) else "Kilitli: Merge 2"
	towerBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(116, 86, 154) else Color3.fromRGB(64, 68, 78)
	towerBtn.Text = string.format("%s [%s] (%s · %s)", tDef.shortName or "Kule", towerTag, computeScaledBuildingCostStr("ArcherTower", selectedTowerVariantId), tDef.bonusText or "")

	-- MageTower (M3.2)
	local ownedMT = getOwnedBuildingVariants(MAGE_TOWER_VARIANT_ORDER, "StandardMageTower")
	local mtOk = false
	for _, vid in ipairs(ownedMT) do if vid == selectedMageTowerVariantId then mtOk = true; break end end
	if not mtOk then selectedMageTowerVariantId = "StandardMageTower" end
	local mtDef = ContentCatalog.BUILDING_VARIANTS[selectedMageTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMageTower
	local mtRange = math.round((mageTowerDef.towerRange or 22) * (1 + ((mtDef.modifiers and mtDef.modifiers.rangeBonus) or 0)) * 10) / 10
	mageTowerVarBtn.Text = string.format("Büyü Kulesi: %s (%d · %.1fM)", mtDef.displayName or mtDef.name, #ownedMT, mtRange)
	local mtTag = if curMergeLvl >= 3 then string.format("%d/%d", bc.MageTower or 0, bc.MageTowerCap or 2) else "Kilitli: Merge 3"
	mageTowerBtn.BackgroundColor3 = if curMergeLvl >= 3 then Color3.fromRGB(132, 68, 204) else Color3.fromRGB(64, 68, 78)
	mageTowerBtn.Text = string.format("%s [%s] (%s · %s)", mtDef.shortName or "Büyü K.", mtTag, computeScaledBuildingCostStr("MageTower", selectedMageTowerVariantId), mtDef.bonusText or "")
end

houseVarBtn.Activated:Connect(function()
	local owned = getOwnedBuildingVariants(HOUSE_VARIANT_ORDER, "StandardHouse")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Evler sekmesinden yeni ev varyantı açabilirsin" })
		return
	end
	for i, vid in ipairs(owned) do
		if vid == selectedHouseVariantId then selectedHouseVariantId = owned[(i % #owned) + 1]; break end
	end
	refreshBuildingVariantUI()
end)

lumberVarBtn.Activated:Connect(function()
	local owned = getOwnedBuildingVariants(LUMBER_VARIANT_ORDER, "StandardLumberCamp")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Oduncu Kampı sekmesinden varyant açabilirsin" })
		return
	end
	for i, vid in ipairs(owned) do
		if vid == selectedLumberVariantId then selectedLumberVariantId = owned[(i % #owned) + 1]; break end
	end
	refreshBuildingVariantUI()
end)

miningVarBtn.Activated:Connect(function()
	local owned = getOwnedBuildingVariants(MINING_VARIANT_ORDER, "StandardMiningCamp")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Madenci Kampı sekmesinden varyant açabilirsin" })
		return
	end
	for i, vid in ipairs(owned) do
		if vid == selectedMiningVariantId then selectedMiningVariantId = owned[(i % #owned) + 1]; break end
	end
	refreshBuildingVariantUI()
end)

towerVarBtn.Activated:Connect(function()
	local owned = getOwnedBuildingVariants(TOWER_VARIANT_ORDER, "StandardArcherTower")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Okçu Kulesi (M2) sekmesinden varyant açabilirsin" })
		return
	end
	for i, vid in ipairs(owned) do
		if vid == selectedTowerVariantId then selectedTowerVariantId = owned[(i % #owned) + 1]; break end
	end
	refreshBuildingVariantUI()
end)

mageTowerVarBtn.Activated:Connect(function()
	local owned = getOwnedBuildingVariants(MAGE_TOWER_VARIANT_ORDER, "StandardMageTower")
	if #owned <= 1 then
		feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Büyü Kulesi (M3) sekmesinden varyant açabilirsin" })
		return
	end
	for i, vid in ipairs(owned) do
		if vid == selectedMageTowerVariantId then selectedMageTowerVariantId = owned[(i % #owned) + 1]; break end
	end
	refreshBuildingVariantUI()
end)

houseBtn.Activated:Connect(function()
	local hDef = ContentCatalog.BUILDING_VARIANTS[selectedHouseVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardHouse
	buildModeEvent:Fire({ defId = "House", variantId = selectedHouseVariantId })
	infoLabel.TextColor3 = Color3.fromRGB(160, 235, 180)
	infoLabel.Text = string.format("İnşaat modu: %s yerleştirmek için boş bir hücreye tıkla", hDef.displayName or "Ev")
end)

cancelBtn.Activated:Connect(function()
	buildPanel.Visible = false
	buildModeEvent:Fire(nil)
	infoLabel.TextColor3 = Color3.fromRGB(226, 232, 240)
	infoLabel.Text = "İnşaat modu kapatıldı"
end)

buildModeEvent.Event:Connect(function(defId)
	if not defId then
		buildPanel.Visible = false
	end
end)

feedbackEvent.Event:Connect(function(fb)
	if not fb then
		return
	end
	infoLabel.TextColor3 = if fb.ok
		then Color3.fromRGB(120, 235, 145)
		else Color3.fromRGB(255, 128, 128)
	infoLabel.Text = fb.text or ""
end)

compBtn.Activated:Connect(function()
	compPanel.Visible = not compPanel.Visible
end)

upgradeBtn.Activated:Connect(function()
	if not selectedHouseId then
		return
	end
	local hid = selectedHouseId
	local ok, res = pcall(function()
		return upgradeBuildingFunc:InvokeServer(hid)
	end)
	if ok and res and res.ok then
		local det = res.state and res.state.buildingDetails and res.state.buildingDetails[hid]
		local lvTxt = if det then ("Lv." .. tostring(det.level)) else "üst seviye"
		feedbackEvent:Fire({ ok = true, text = "Ev " .. lvTxt .. " seviyesine yükseltildi! (+2 Nüfus)" })
		refreshUpgradeButton()
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yükseltme başarısız" })
	end
end)

demolishBtn.Activated:Connect(function()
	if not selectedBuildingId then
		return
	end
	local bid = selectedBuildingId
	if pendingDemolishConfirmId ~= bid then
		pendingDemolishConfirmId = bid
		demolishBtn.Text = "Onayla: Yık (0 İade)"
		return
	end
	pendingDemolishConfirmId = nil
	demolishBtn.Text = "Binayı Yık (0 İade)"
	local reqId = "Dem_" .. HttpService:GenerateGUID(false)
	local civId = currentState and currentState.civilizationRunId or nil
	local ok, res = pcall(function()
		return demolishBuildingFunc:InvokeServer(bid, true, reqId, civId)
	end)
	if ok and res and res.ok then
		selectedBuildingId = nil
		selectedHouseId = nil
		pendingMoveBuildingId = nil
		demolishBtn.Visible = false
		moveBldBtn.Visible = false
		upgradeBtn.Visible = false
		feedbackEvent:Fire({ ok = true, text = "Bina yıkıldı (0 kaynak iadesi)" })
	else
		feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yıkım başarısız" })
	end
end)

moveBldBtn.Activated:Connect(function()
	if not selectedBuildingId then
		return
	end
	if pendingMoveBuildingId == selectedBuildingId then
		pendingMoveBuildingId = nil
		moveBldBtn.Text = "Binayı Taşı"
		feedbackEvent:Fire({ ok = true, text = "Taşıma iptal edildi" })
	else
		pendingMoveBuildingId = selectedBuildingId
		moveBldBtn.Text = "Hedef Hücreye Tıkla"
		feedbackEvent:Fire({ ok = true, text = "Binayı taşımak için köyünde boş bir hücreye tıkla" })
	end
end)

local function refreshLeaderboard(rows: { any })
	for _, c in ipairs(compScroll:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for rank, r in ipairs(rows or {}) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -6, 0, 42)
		row.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
		row.Parent = compScroll
		addCorner(row, 6)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -82, 1, 0)
		lbl.Position = UDim2.new(0, 8, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextWrapped = true
		lbl.Font = Enum.Font.GothamSemibold
		lbl.TextSize = 11
		lbl.TextColor3 = Color3.fromRGB(235, 240, 248)
		lbl.Text = string.format("#%d %s · %s\nNüfus:%d/%d · Asker:%d · +%d/dk",
			rank, r.displayName, r.ageName, r.popUsed, r.popCap, r.soldierCount, r.prodPerMin)
		lbl.Parent = row

		local visitBtn = Instance.new("TextButton")
		visitBtn.Size = UDim2.new(0, 68, 0, 28)
		visitBtn.Position = UDim2.new(1, -74, 0.5, -14)
		visitBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
		visitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		visitBtn.Font = Enum.Font.GothamBold
		visitBtn.TextSize = 11
		visitBtn.Text = "Ziyaret"
		visitBtn.Parent = row
		addCorner(visitBtn, 6)
		visitBtn.Activated:Connect(function()
			focusEvent:Fire(r.origin)
		end)
	end
end

cellSelectedEvent.Event:Connect(function(sel)
	if pendingMoveBuildingId and sel and sel.isOwnPlot and type(sel.gx) == "number" and type(sel.gz) == "number" then
		local moveId = pendingMoveBuildingId
		pendingMoveBuildingId = nil
		moveBldBtn.Text = "Binayı Taşı"
		local civId = currentState and currentState.civilizationRunId or nil
		local ok, res = pcall(function()
			return moveBuildingFunc:InvokeServer(moveId, sel.gx, sel.gz, civId)
		end)
		if ok and res and res.ok then
			feedbackEvent:Fire({ ok = true, text = string.format("Bina (%d, %d) konumuna taşındı!", sel.gx, sel.gz) })
		else
			feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Taşıma başarısız" })
		end
		return
	end
	infoLabel.TextColor3 = Color3.fromRGB(226, 232, 240)
	upgradeBtn.Visible = false
	demolishBtn.Visible = false
	moveBldBtn.Visible = false
	selectedHouseId = nil
	selectedBuildingId = nil
	pendingDemolishConfirmId = nil
	pendingMoveBuildingId = nil
	demolishBtn.Text = "Binayı Yık (0 İade)"
	moveBldBtn.Text = "Binayı Taşı"
	if not sel then
		infoLabel.Text = "Hücre seçmek için plot'a tıkla"
		return
	end
	if sel.isOwnPlot and sel.cellKind == "Building" and sel.cellId and sel.cellId ~= "Keep" then
		selectedBuildingId = sel.cellId
		demolishBtn.Visible = true
		moveBldBtn.Visible = true
		if string.sub(sel.cellId, 1, 6) == "House_" then
			selectedHouseId = sel.cellId
			refreshUpgradeButton()
		end
	end
	local ownerTag = if sel.isOwnPlot
		then "Kendi Köyün"
		elseif sel.ownerName ~= "" then (sel.ownerName .. " Köyü")
		else "Boş Arazi"
	local statusTag = sel.cellStatus or "Boş"
	local det = sel.cellId and currentState.buildingDetails and currentState.buildingDetails[sel.cellId]
	local incomeTag = ""
	if det and (det.currentBaseGoldPerMin or 0) > 0 then
		local pg = currentState.passiveGold or {}
		if pg.taxationUnlocked then
			incomeTag = string.format(" · +%.1f Altın/dk", det.currentGoldPerMin or 0)
		else
			incomeTag = string.format(" · %d Altın/dk (Vergi Kapalı)", det.currentBaseGoldPerMin or 0)
		end
	end
	infoLabel.Text = string.format("Plot #%d · (%d, %d) · %s%s · %s", sel.plotId, sel.gx, sel.gz, statusTag, incomeTag, ownerTag)
end)

local function applyPlotData(plotData: any)
	if plotData and plotData.plotId then
		currentPlotId = plotData.plotId
		refreshTopBar()
	end
end

local function refreshWorkerList()
	for _, child in ipairs(workerScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local workers = currentState.workers or {}
	local idleC, woodC, stoneC, foodC = 0, 0, 0, 0
	for _, w in ipairs(workers) do
		if w.resourceType == "Wood" then woodC += 1
		elseif w.resourceType == "Stone" then stoneC += 1
		elseif w.resourceType == "Food" then foodC += 1
		else idleC += 1 end
	end
	simpleCountsLabel.Text = string.format("Boşta: %d | Odun: %d | Taş: %d | Gıda: %d", idleC, woodC, stoneC, foodC)
	for _, w in ipairs(workers) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -6, 0, 36)
		row.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
		row.Parent = workerScroll
		addCorner(row, 6)

		local roleText = if w.resourceType == "Wood"
			then "Oduncu"
			elseif w.resourceType == "Stone" then "Madenci"
			elseif w.resourceType == "Food" then "Çiftçi"
			else "Boşta"

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -196, 1, 0)
		lbl.Position = UDim2.new(0, 8, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Font = Enum.Font.GothamSemibold
		lbl.TextSize = 11
		lbl.TextColor3 = Color3.fromRGB(235, 240, 248)
		local varTag = if w.workerVariantId and w.workerVariantId ~= "StandardWorker"
			then ("[" .. tostring(w.workerVariantShort or w.workerVariantId) .. "] ")
			else ""
		lbl.Text = string.format("#%d %s· %s", w.index or 0, varTag, roleText)
		lbl.Parent = row

		-- G9.3-C Minimal worker dismissal button (0 refund; server enforces last-worker floor & cargo guard)
		local disBtn = Instance.new("TextButton")
		disBtn.Size = UDim2.new(0, 34, 0, 26)
		disBtn.Position = UDim2.new(1, -186, 0.5, -13)
		disBtn.BackgroundColor3 = Color3.fromRGB(154, 52, 52)
		disBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		disBtn.Font = Enum.Font.GothamBold
		disBtn.TextSize = 10
		disBtn.Text = "Sil"
		disBtn.Parent = row
		addCorner(disBtn, 6)
		disBtn.Activated:Connect(function()
			local reqId = "DisW_" .. HttpService:GenerateGUID(false)
			local civId = currentState and currentState.civilizationRunId or nil
			local ok, res = pcall(function()
				return dismissWorkerFunc:InvokeServer(w.id, reqId, civId)
			end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " terhis edildi (0 iade)" })
			else
				feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "İşçi terhis edilemedi" })
			end
		end)

		local woodBtn = Instance.new("TextButton")
		woodBtn.Size = UDim2.new(0, 46, 0, 26)
		woodBtn.Position = UDim2.new(1, -148, 0.5, -13)
		woodBtn.BackgroundColor3 = Color3.fromRGB(54, 152, 78)
		woodBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		woodBtn.Font = Enum.Font.GothamBold
		woodBtn.TextSize = 11
		woodBtn.Text = "Odun"
		woodBtn.Parent = row
		addCorner(woodBtn, 6)
		woodBtn.Activated:Connect(function()
			local ok, res = pcall(function()
				return assignWorkerFunc:InvokeServer(w.id, "Tree_1")
			end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " oduna atandı" })
			end
		end)

		local stoneBtn = Instance.new("TextButton")
		stoneBtn.Size = UDim2.new(0, 46, 0, 26)
		stoneBtn.Position = UDim2.new(1, -98, 0.5, -13)
		stoneBtn.BackgroundColor3 = Color3.fromRGB(82, 118, 182)
		stoneBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		stoneBtn.Font = Enum.Font.GothamBold
		stoneBtn.TextSize = 11
		stoneBtn.Text = "Taş"
		stoneBtn.Parent = row
		addCorner(stoneBtn, 6)
		stoneBtn.Activated:Connect(function()
			local ok, res = pcall(function()
				return assignWorkerFunc:InvokeServer(w.id, "Rock_1")
			end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " taşa atandı" })
			end
		end)

		local foodBtn = Instance.new("TextButton")
		foodBtn.Size = UDim2.new(0, 46, 0, 26)
		foodBtn.Position = UDim2.new(1, -48, 0.5, -13)
		foodBtn.BackgroundColor3 = Color3.fromRGB(204, 162, 42)
		foodBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		foodBtn.Font = Enum.Font.GothamBold
		foodBtn.TextSize = 11
		foodBtn.Text = "Gıda"
		foodBtn.Parent = row
		addCorner(foodBtn, 6)
		foodBtn.Activated:Connect(function()
			local ok, res = pcall(function()
				return assignWorkerFunc:InvokeServer(w.id, "Farm_1")
			end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " tarlaya atandı" })
			end
		end)
	end
end

local sharedWorldWidget: any = nil

local function applyState(st: any)
	if st then
		currentState = st
		if st.sessionBlocked then
			topLabel.Text = "OTURUM KİLİTLİ / VERİ YÜKLENEMEDİ: " .. tostring(st.sessionError or st.loadStatus or "Bilinmeyen hata")
			feedbackEvent:Fire({ ok = false, text = "Kayıt oturumu aktif değil; işlemler engellendi." })
			return
		end
		if st.plotId then
			currentPlotId = st.plotId
		end
		refreshTopBar()
		refreshWorkerRecruitUI()
		refreshSoldierVariantUI()
		refreshBuildingVariantUI()
		refreshWorkerList()
		collectionWidget.Refresh(currentState)
		if st.rng then
			shardsLabel.Text = "Parça (Shard): " .. tostring(st.rng.shards or 0)
			for vid, btn in pairs(variantButtons) do
				local def = Config.RNG.KEEP_VARIANTS[vid]
				local owned = st.rng.collection and st.rng.collection[vid]
				local isActive = st.rng.activeVariant == vid
				if isActive then
					btn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
					btn.Text = def.name .. " · AKTİF (" .. def.bonusText .. ")"
				elseif owned then
					btn.BackgroundColor3 = Color3.fromRGB(54, 96, 162)
					btn.Text = def.name .. " · Kuşan (" .. def.bonusText .. ")"
				else
					btn.BackgroundColor3 = Color3.fromRGB(40, 46, 58)
					local costStr = if (def.shardUnlockCost or 0) > 0 then string.format("Aç: %d Parça", def.shardUnlockCost) else "Kilitli"
					btn.Text = string.format("%s · %s (%s)", def.name, costStr, def.bonusText)
				end
			end
		end
		if st.king then
			kingStatsLabel.Text = string.format(
				"Can: %d/%d · Hasar: %d · Savunma: %d",
				st.king.hp or 0, st.king.maxHp or 100, st.king.damage or 18, st.king.defense or 0
			)
			if isKingActive then
				kingBtn.Text = string.format("Kral: %d/%d (K)", st.king.hp or 0, st.king.maxHp or 100)
			else
				kingBtn.Text = string.format("Kral: Kapalı (%d)", st.king.hp or 0)
			end
		end
		if st.rng and st.rng.equipped then
			for eid, btn in pairs(equipButtons) do
				local def = Config.RNG.EQUIPMENT[eid]
				local owned = st.rng.collection and st.rng.collection[eid]
				local isEquipped = st.rng.equipped[def.category] == eid
				if isEquipped then
					btn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
					btn.Text = string.format("%s · AKTİF (%s)", def.name, def.bonusText)
				elseif owned then
					btn.BackgroundColor3 = Color3.fromRGB(54, 96, 162)
					btn.Text = string.format("%s · Kuşan (%s)", def.name, def.bonusText)
				else
					btn.BackgroundColor3 = Color3.fromRGB(40, 46, 58)
					btn.Text = string.format("%s · Kilitli [%s] (%s)", def.name, def.rarity, def.bonusText)
				end
			end
		end
		if st.combat then
			local campStr = if st.combat.campConquered
				then "Fethedildi! (+80 Odun, +50 Taş, +50 Gıda)"
				else string.format("Can: %d/%d", st.combat.campHp, st.combat.campMaxHp)
			local cbt = st.combat.countsByType or {}
			local infC = cbt.Infantry or st.combat.infantryCount or 0
			local cavC = cbt.Cavalry or st.combat.cavalryCount or 0
			local arcC = cbt.Archer or st.combat.archerCount or 0
			local mageC = cbt.Mage or st.combat.mageCount or 0
			armyStatusLabel.Text = string.format(
				"Piy:%d · Süv:%d · Okç:%d · Büy:%d (%d/%d) | %s",
				infC, cavC, arcC, mageC,
				st.combat.soldierCount or 0,
				st.combat.armyCap or 0,
				campStr
			)
			attackBtn.Text = if st.combat.campConquered then "Kamp Fethedildi" else "Haydut Kampına Saldır"
			local curM = (st.persistentProfile and st.persistentProfile.mergeCount) or 0
			local hasStable = (st.buildingCounts and (st.buildingCounts.Stable or 0) > 0) or false
			if curM < 1 then
				trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
				trainCavalryBtn.Text = "Süvari · Kilitli (Merge 1 Gerekli)"
			elseif not hasStable then
				trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(112, 86, 48)
				trainCavalryBtn.Text = "Süvari · Ahır Gerekli (60O, 60G)"
			else
				local cavDef = ContentCatalog.SOLDIER_VARIANTS[selectedCavalryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardCavalry
				trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(178, 128, 42)
				trainCavalryBtn.Text = string.format("+ %s Eğit (%s)", cavDef.shortName or "Süvari", computeScaledSoldierCostText("Cavalry", selectedCavalryVariantId))
			end
			local hasArcheryRange = (st.buildingCounts and (st.buildingCounts.ArcheryRange or 0) > 0) or false
			if curM < 2 then
				trainArcherBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
				trainArcherBtn.Text = "Okçu · Kilitli (Merge 2 Gerekli)"
			elseif not hasArcheryRange then
				trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 96, 68)
				trainArcherBtn.Text = "Okçu · Okçu Eğitim Merkezi Gerekli"
			else
				local arcDef = ContentCatalog.SOLDIER_VARIANTS[selectedArcherVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardArcher
				trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
				trainArcherBtn.Text = string.format("+ %s Eğit (%s)", arcDef.shortName or "Okçu", computeScaledSoldierCostText("Archer", selectedArcherVariantId))
			end
			local hasMageAcademy = (st.buildingCounts and (st.buildingCounts.MageAcademy or 0) > 0) or false
			if curM < 3 then
				trainMageBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
				trainMageBtn.Text = "Büyücü · Kilitli (Merge 3 Gerekli)"
			elseif not hasMageAcademy then
				trainMageBtn.BackgroundColor3 = Color3.fromRGB(82, 54, 118)
				trainMageBtn.Text = "Büyücü · Büyücü Akademisi Gerekli"
			else
				local mageDef = ContentCatalog.SOLDIER_VARIANTS[selectedMageVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardMage
				trainMageBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
				trainMageBtn.Text = string.format("+ %s Eğit (%s)", mageDef.shortName or "Büyücü", computeScaledSoldierCostText("Mage", selectedMageVariantId))
			end
		end
		if st.merge then
			local m = st.merge
			local curM = m.currentMerge or 0
			if m.maxTierReached then
				local unlockedText = if m.completedUnlockLabels and #m.completedUnlockLabels > 0
					then table.concat(m.completedUnlockLabels, ", ")
					else "Yok"
				mergeTitle.Text = string.format("Merge %d (Mevcut Maksimum)", curM)
				mergeBodyLabel.Text = string.format(
					"Merge %d tamamlandı! Mevcut maksimum Merge seviyesindesin.\n\nKALICI AÇIK İÇERİKLER:\n%s\n\nMerge %d henüz aktif değil; sonraki aşamada eklenecektir.",
					curM,
					unlockedText,
					curM + 1
				)
				startMergeBtn.Active = false
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(68, 74, 86)
				startMergeBtn.Text = string.format("Merge %d Henüz Aktif Değil", curM + 1)
				confirmMergeModal.Visible = false
			else
				local nextM = m.nextMerge or (curM + 1)
				local unlocksStr = if m.unlockLabels and #m.unlockLabels > 0 then table.concat(m.unlockLabels, ", ") else "-"
				mergeTitle.Text = string.format("Merge %d → Merge %d%s", curM, nextM, if m.displayName then (" · " .. m.displayName) else "")
				local lines = { "GEREKSİNİMLER:" }
				for _, r in ipairs(m.requirements or {}) do
					table.insert(lines, string.format("%s %s", if r.met then "[✓]" else "[✗]", r.label))
				end
				table.insert(lines, "")
				table.insert(lines, "AÇILACAK: " .. unlocksStr)
				table.insert(lines, "KORUNACAK: Merge, Kalıcı Erişimler, RNG Koleksiyonu, Ekipman, Shard")
				table.insert(lines, "SIFIRLANACAK: Binalar, Kaynak/Altın, Asker/İşçi, Yetenek Seviyeleri, Çağ, Kamplar, Kuleler, Fetih")
				mergeBodyLabel.Text = table.concat(lines, "\n")

				confirmMergeTitle.Text = string.format("Merge %d Onayı (Medeniyet Yenilenir)", nextM)
				confirmMergeBody.Text = string.format(
					"AÇILACAK KALICI İÇERİKLER:\n• %s\n\nKORUNACAK:\n• Merge (+1 → %d), Kalıcı Erişimler, RNG Koleksiyonu, Ekipmanlar, Parça (Shard)\n\nSIFIRLANACAK:\n• Binalar, Kaynaklar, Altın, Askerler, İşçiler, Yetenek Seviyeleri, Çağ, Kamplar, Kuleler, Fetihler",
					unlocksStr,
					nextM
				)
				confirmMergeBtn.Text = string.format("Onayla (Merge %d)", nextM)

				if m.isUnknown then
					startMergeBtn.Active = false
					startMergeBtn.BackgroundColor3 = Color3.fromRGB(142, 68, 68)
					startMergeBtn.Text = "Geçiş Doğrulanıyor (Yeniden Bağlan)"
				elseif m.isTransitioning or mergeBusy then
					startMergeBtn.Active = false
					startMergeBtn.BackgroundColor3 = Color3.fromRGB(96, 86, 64)
					startMergeBtn.Text = "Merge İşleniyor..."
				elseif not m.allowMerge then
					startMergeBtn.Active = false
					startMergeBtn.BackgroundColor3 = Color3.fromRGB(68, 74, 86)
					startMergeBtn.Text = "Merge Üretimde Kapalı"
				elseif m.canMerge then
					startMergeBtn.Active = true
					startMergeBtn.BackgroundColor3 = Color3.fromRGB(198, 136, 36)
					startMergeBtn.Text = string.format("Merge Yap (%d → %d)", curM, nextM)
				else
					startMergeBtn.Active = false
					startMergeBtn.BackgroundColor3 = Color3.fromRGB(72, 78, 92)
					startMergeBtn.Text = "Eksik Gereksinimler Var"
				end
			end
		end
		if st.worldSession or st.persistentProfile then
			local ws = st.worldSession or {}
			local prof = st.persistentProfile or {}
			local mergeCnt = prof.mergeCount or ws.mergeCount or 0
			local civShort = if type(ws.civilizationRunId) == "string" then string.sub(ws.civilizationRunId, 1, 14) else "--"
			local worldShort = if type(ws.worldRunId) == "string" then string.sub(ws.worldRunId, 1, 14) else "--"
			local statusTxt = if ws.status == "Transitioning" then "Geçiş Yapılıyor" else "Aktif (Devam Ediyor)"
			worldInfoLabel.Text = string.format(
				"Kalıcı Merge: %d · Oyuncu Seviyesi: %d\nMedeniyet Çağı: %d (%s)\nAktif Dünya: %s · Medeniyet: %s\nDurum: %s",
				mergeCnt,
				prof.playerLevel or 1,
				st.age or 1,
				st.ageName or "Yerleşim Çağı",
				worldShort,
				civShort,
				statusTxt
			)
			local allowed = ws.allowNewWorld ~= false
			startNewWorldBtn.Active = allowed
			startNewWorldBtn.BackgroundColor3 = if allowed then Color3.fromRGB(178, 66, 56) else Color3.fromRGB(72, 76, 86)
			startNewWorldBtn.Text = if allowed then "Yeni Dünya Başlat" else "Yeni Dünya (Kapalı)"
		end
		if st.progression or st.king or st.encounter then
			local pr = st.progression or {}
			local lv = pr.playerLevel or 1
			local xp = pr.playerXP or 0
			local nextXp = pr.nextLevelXP or 0
			local bonusPct = pr.levelBonusPct or 0
			local hiFloor = pr.highestTowerFloor or 0
			encHeaderLbl.Text = string.format(
				"Lv.%d · XP: %d/%s (+%%%.1f Kral) · Kule Rekoru: Kat %d",
				lv, xp, if nextXp > 0 then tostring(nextXp) else "MAKS", bonusPct, hiFloor
			)
			if st.king and st.king.cooldowns then
				for _, sp in ipairs(abilitySpecs) do
					local b = kingAbilityButtons[sp.id]
					if b then
						local cd = tonumber(st.king.cooldowns[sp.id]) or 0
						b.Text = if cd > 0 then string.format("%s (%.0fs)", sp.label, math.ceil(cd)) else sp.label
					end
				end
			end
			local enc = st.encounter
			if enc then
				local av = enc.available or {}
				local bh = av.BanditHideout
				if bh then
					local cdStr = if (bh.cooldownRemaining or 0) > 0 then (" · " .. tostring(bh.cooldownRemaining) .. "s") else ""
					startDungeonBtn.Text = if bh.eligible
						then "Haydut Sığınağı Başlat (Çağ 2)"
						else string.format("Haydut Sığınağı: %s%s", bh.reason or "Kapalı", cdStr)
				end
				local bt = av.BattleTower
				if bt then
					local cdStr = if (bt.cooldownRemaining or 0) > 0 then (" · " .. tostring(bt.cooldownRemaining) .. "s") else ""
					startTowerBtn.Text = if bt.eligible
						then "Savaş Kulesi Başlat (Merge 1 · Çağ 2)"
						else string.format("Savaş Kulesi: %s%s", bt.reason or "Kapalı", cdStr)
				end
				local act = enc.active
				if act then
					local bossStr = ""
					if act.boss then
						local enrTag = if act.boss.enraged then " [ÖFKELİ]" else ""
						local tgTag = if act.boss.telegraphActive then " · ALAN UYARISI!" else ""
						bossStr = string.format("\nBOSS %s%s: %d/%d%s", act.boss.name, enrTag, act.boss.hp, act.boss.maxHp, tgTag)
					end
					encStatusLbl.Text = string.format(
						"%s · %s (%d/%d)\nDurum: %s · Kalan Düşman: %d%s",
						act.displayName or act.encounterId,
						act.stageName or "",
						act.stageIndex or 1,
						act.totalStages or 1,
						act.state or "Active",
						act.aliveEnemies or 0,
						bossStr
					)
					encAdvanceBtn.Visible = act.canAdvanceStage == true
					encLeaveBtn.Visible = true
				else
					encStatusLbl.Text = string.format(
						"Aktif karşılaşma yok.\nArena Slot: %d/%d",
						enc.occupiedSlots or 0,
						enc.maxSlots or 4
					)
					encAdvanceBtn.Visible = false
					encLeaveBtn.Visible = false
				end
				local rew = (act and act.lastReward) or (enc.lastOutcome and enc.lastOutcome.reward)
				if rew then
					local eqTxt = if rew.equipmentLoot then (" · Ekipman: " .. tostring(rew.equipmentLoot.name)) else ""
					encRewardLbl.Text = string.format(
						"Son Ödül: +%dO +%dT +%dG +%dA · +%d Parça · +%d XP%s",
						rew.Wood or 0, rew.Stone or 0, rew.Food or 0, rew.Gold or 0, rew.Shards or 0, rew.XP or 0, eqTxt
					)
				end
			end
		end
		if st.production or st.nextAge or st.buildingCounts then
			local bc = st.buildingCounts or {}
			buildMarketBtn.Text = string.format("Market %d/%d (100O,60T · Ç2)", bc.Market or 0, bc.MarketCap or 1)
			buildSmelterBtn.Text = string.format("Eritme %d/%d (120O,100T,50A · Ç3)", bc.IronSmelter or 0, bc.IronSmelterCap or 2)
			local pr = st.production
			if pr and pr.buildings and #pr.buildings > 0 then
				local lines = { string.format("Eritme Tesisleri (%d/%d · +%%%d Hız):", pr.smelterCount or 0, pr.smelterCap or 2, pr.smeltingSpeedBonusPct or 0) }
				for idx, b in ipairs(pr.buildings) do
					table.insert(lines, string.format("#%d %s · %s (%.1f/%.1fs · 3DC+2O→1D · Tamam:%d)", idx, b.recipeName, b.state, b.remainingDuration or 0, b.totalDuration or 10, b.completedCount or 0))
				end
				prodStatusLbl.Text = table.concat(lines, "\n")
			else
				prodStatusLbl.Text = "Demir Eritme Tesisi yok (Çağ 3).\nTarif: 3 Demir Cevheri + 2 Odun → 1 Demir (10 sn)"
			end
			local na = st.nextAge
			if na and not na.maxAgeReached and na.nextAge then
				nextAgeInfoLbl.Text = string.format("Sonraki Çağ %d (%s): %s", na.nextAge, na.nextAgeName or "", if na.allMet then "Gereksinimler tamam!" else tostring(na.firstMissing or "Eksik"))
			elseif na and na.maxAgeReached then
				nextAgeInfoLbl.Text = "Mevcut maksimum çağdasın (Çağ 3 · Çağ 4 henüz kapalı)."
			end
		end
		if sharedWorldWidget then
			sharedWorldWidget.update(st)
		end
		if st.offlineGain and (st.offlineGain.Wood > 0 or st.offlineGain.Stone > 0 or st.offlineGain.Food > 0) then
			feedbackEvent:Fire({
				ok = true,
				text = string.format("Çevrim dışı kazanç: +%d Odun, +%d Taş, +%d Gıda", st.offlineGain.Wood, st.offlineGain.Stone, st.offlineGain.Food),
			})
		end
	end
end

sharedWorldWidget = SharedWorldUI.Mount({
	screenGui = screenGui,
	topActionBar = topActionBar,
	focusEvent = focusEvent,
	feedbackEvent = feedbackEvent,
	onStateReceived = applyState,
})

task.spawn(function()
	local ok, info = pcall(function()
		return requestPlotInfoFunc:InvokeServer()
	end)
	if ok and info and info.myPlot then
		applyPlotData(info.myPlot)
	end
	local ok2, st = pcall(function()
		return requestStateFunc:InvokeServer()
	end)
	if ok2 and st then
		applyState(st)
	end
	local ok3, rows = pcall(function()
		return requestLeaderboardFunc:InvokeServer()
	end)
	if ok3 and rows then
		refreshLeaderboard(rows)
	end
end)

plotAssignedEvent.OnClientEvent:Connect(applyPlotData)
stateUpdatedEvent.OnClientEvent:Connect(applyState)
leaderboardUpdatedEvent.OnClientEvent:Connect(refreshLeaderboard)
