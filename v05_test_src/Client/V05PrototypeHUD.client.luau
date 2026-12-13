--!strict
-- V05PrototypeHUD.client.luau
-- R20-B (§6): Minimum playable tabbed prototype HUD covering all 16 V0.5 flows.
-- Mounted ONLY by v05_test.project.json. Zero R21 UI design, zero art/VFX.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local hudFolder = script.Parent.Parent:WaitForChild("HUD")
local Part3Helper = require(hudFolder:WaitForChild("Part3V05PanelHelper"))
local WorldArmyHelper = require(hudFolder:WaitForChild("WorldArmyV05PanelHelper"))

local remotes = ReplicatedStorage:WaitForChild("V05TestRemotes")
local dispatchRemote = remotes:WaitForChild("DispatchAction") :: RemoteFunction
local snapshotRemote = remotes:WaitForChild("SnapshotUpdated") :: RemoteEvent

local lastSnap: any = nil
local lastFeedback = "Hazır (Space: Köye odaklan, WASD: Kamera)"
local activeTab = "Village"

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "V05PrototypeTestHUD"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

-- Top resource & state bar
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, -24, 0, 56)
topBar.Position = UDim2.fromOffset(12, 8)
topBar.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
topBar.BackgroundTransparency = 0.12
topBar.Parent = screenGui

local topLabel = Instance.new("TextLabel")
topLabel.Size = UDim2.new(1, -16, 1, -8)
topLabel.Position = UDim2.fromOffset(8, 4)
topLabel.BackgroundTransparency = 1
topLabel.TextColor3 = Color3.fromRGB(238, 242, 250)
topLabel.TextXAlignment = Enum.TextXAlignment.Left
topLabel.TextYAlignment = Enum.TextYAlignment.Center
topLabel.TextWrapped = true
topLabel.TextSize = 13
topLabel.Text = "V0.5 Isolated Studio Prototype: Bekleniyor..."
topLabel.Parent = topBar

-- Main tabbed control panel
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(470, 340)
panel.Position = UDim2.fromOffset(12, 72)
panel.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
panel.BackgroundTransparency = 0.14
panel.Parent = screenGui

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 152)
statusLabel.Position = UDim2.fromOffset(8, 38)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = Color3.fromRGB(224, 232, 244)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextWrapped = true
statusLabel.TextSize = 12
statusLabel.Text = lastFeedback
statusLabel.Parent = panel

local buttonsContainer = Instance.new("Frame")
buttonsContainer.Size = UDim2.new(1, -16, 0, 136)
buttonsContainer.Position = UDim2.fromOffset(8, 196)
buttonsContainer.BackgroundTransparency = 1
buttonsContainer.Parent = panel

local function parseChunk(chunkId: string): (number, number)
	local xs, zs = string.match(chunkId or "c_0_0", "^c_(%-?%d+)_(%-?%d+)$")
	return tonumber(xs) or 0, tonumber(zs) or 0
end

local function invokeAction(label: string, actionName: string, payloadFn: () -> { [string]: any })
	local payload = payloadFn()
	local okCall, resp = pcall(function()
		return dispatchRemote:InvokeServer(actionName, payload)
	end)
	if not okCall then
		lastFeedback = label .. " -> HATA: " .. tostring(resp)
	elseif type(resp) == "table" then
		local reason = if type(resp.result) == "table" then tostring(resp.result.reason or resp.result.status or "OK") else tostring(resp.result or "")
		lastFeedback = label .. " -> " .. (if resp.ok then "OK" else "RED") .. " (" .. reason .. ")"
	end
	statusLabel.Text = lastFeedback
end

type ActionBtn = { label: string, action: string, payload: () -> { [string]: any } }

local TAB_ACTIONS: { [string]: { ActionBtn } } = {
	Village = {
		{ label = "Topla (Gıda)", action = "GatherResource", payload = function() return { resource = "Food" } end },
		{ label = "Topla (Odun)", action = "GatherResource", payload = function() return { resource = "Wood" } end },
		{ label = "Ev İnşa Et", action = "StartConstruction", payload = function() return { jobType = "Build", buildingType = "House", x = 2, z = 2 } end },
		{ label = "Çiftlik İnşa", action = "StartConstruction", payload = function() return { jobType = "Build", buildingType = "Farm", x = 4, z = 2 } end },
		{ label = "Kale Yükselt", action = "StartConstruction", payload = function() return { jobType = "KeepUpgrade", buildingType = "Keep" } end },
		{ label = "Alan Genişlet", action = "ExpandPlot", payload = function() return {} end },
		{ label = "İşçi Ata", action = "AssignWorker", payload = function() return { templateId = "tpl_food_1", taskType = "GatherFood" } end },
		{ label = "Piyade Eğit", action = "TrainSoldier", payload = function() return { classId = "Infantry", count = 1 } end },
		{ label = "Ödül Al", action = "ClaimPendingReward", payload = function() return {} end },
		{ label = "Merge Yap", action = "CommitMerge", payload = function() return {} end },
	},
	World = {
		{ label = "Kuzey (+Z)", action = "ExploreMove", payload = function()
			local cx, cz = parseChunk(if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_0")
			return { toChunkId = "c_" .. tostring(cx) .. "_" .. tostring(cz + 1) }
		end },
		{ label = "Güney (-Z)", action = "ExploreMove", payload = function()
			local cx, cz = parseChunk(if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_0")
			return { toChunkId = "c_" .. tostring(cx) .. "_" .. tostring(cz - 1) }
		end },
		{ label = "Doğu (+X)", action = "ExploreMove", payload = function()
			local cx, cz = parseChunk(if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_0")
			return { toChunkId = "c_" .. tostring(cx + 1) .. "_" .. tostring(cz) }
		end },
		{ label = "Batı (-X)", action = "ExploreMove", payload = function()
			local cx, cz = parseChunk(if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_0")
			return { toChunkId = "c_" .. tostring(cx - 1) .. "_" .. tostring(cz) }
		end },
		{ label = "Grup Kur", action = "ArmyOrder", payload = function() return { subAction = "CreateGroup", formation = "Line" } end },
		{ label = "Kama Düzen", action = "ArmyOrder", payload = function() return { subAction = "SetFormation", formation = "Wedge" } end },
		{ label = "Bölge Fethet", action = "ConquerChunk", payload = function()
			local cid = if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_1"
			return { chunkId = cid }
		end },
		{ label = "Dış Kamp Kur", action = "BuildExternalStructure", payload = function()
			local cid = if lastSnap and lastSnap.world then lastSnap.world.kingChunkId else "c_0_1"
			return { chunkId = cid, structureType = "ExternalCamp" }
		end },
	},
	Events = {
		{ label = "Zindan Başlat", action = "DungeonAction", payload = function() return { subAction = "Start", floor = 1 } end },
		{ label = "Zindan Bitir", action = "DungeonAction", payload = function() return { subAction = "Complete", floor = 1 } end },
		{ label = "Zindan Sweep", action = "DungeonAction", payload = function() return { subAction = "Sweep", floor = 1 } end },
		{ label = "Boss Katıl", action = "WorldEventAction", payload = function() return { subAction = "ContributeBoss", damage = 150 } end },
		{ label = "Kadim Hisar", action = "WorldEventAction", payload = function() return { subAction = "ContributeCitadel", damage = 120 } end },
		{ label = "Raid Savun", action = "DefenseAction", payload = function() return { subAction = "ResolveRaid" } end },
		{ label = "Sur Yükselt", action = "DefenseAction", payload = function() return { subAction = "UpgradeWall" } end },
	},
	Market = {
		{ label = "Altın Çark", action = "MarketOrWheelOrPotion", payload = function() return { subAction = "Spin", wheelType = "GoldWheel" } end },
		{ label = "Kral Çarkı", action = "MarketOrWheelOrPotion", payload = function() return { subAction = "Spin", wheelType = "RoyalWheel" } end },
		{ label = "Odun Sat", action = "MarketOrWheelOrPotion", payload = function() return { subAction = "Sell", resource = "Wood", amount = 20 } end },
		{ label = "Gıda Al", action = "MarketOrWheelOrPotion", payload = function() return { subAction = "Buy", resource = "Food", amount = 20 } end },
		{ label = "İksir Kullan", action = "MarketOrWheelOrPotion", payload = function() return { subAction = "UsePotion", potionId = "ProductionBoost" } end },
		{ label = "Kral/Irk Kuşan", action = "CollectionAction", payload = function() return { subAction = "Equip", category = "Race", itemId = "Human" } end },
	},
	Meta = {
		{ label = "Günlük Ödül", action = "MetaAction", payload = function() return { subAction = "ClaimDaily" } end },
		{ label = "Başarım Al", action = "MetaAction", payload = function() return { subAction = "ClaimAchievement", achievementId = "first_building" } end },
		{ label = "Anıt İnşa", action = "MetaAction", payload = function() return { subAction = "BuildMonument", monumentId = "MonumentOfHarvest" } end },
		{ label = "Arena (Ordu)", action = "ArenaAction", payload = function() return { subAction = "CreateAndResolve", mode = "ArmyDuel" } end },
		{ label = "Arena (RNG)", action = "ArenaAction", payload = function() return { subAction = "CreateAndResolve", mode = "CollectionArena" } end },
	},
}

local TAB_ORDER = {
	{ key = "Village", title = "Köy" },
	{ key = "World", title = "Dünya" },
	{ key = "Events", title = "Olaylar" },
	{ key = "Market", title = "Pazar/RNG" },
	{ key = "Meta", title = "Meta/Arena" },
}

local tabButtons: { [string]: TextButton } = {}

local function renderTabButtons()
	for _, child in ipairs(buttonsContainer:GetChildren()) do
		child:Destroy()
	end
	local list = TAB_ACTIONS[activeTab] or {}
	for i, qa in ipairs(list) do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(146, 30)
		btn.Position = UDim2.fromOffset(col * 152, row * 34)
		btn.Text = qa.label
		btn.TextSize = 12
		btn.BackgroundColor3 = Color3.fromRGB(48, 86, 138)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Parent = buttonsContainer
		btn.Activated:Connect(function()
			invokeAction(qa.label, qa.action, qa.payload)
		end)
	end
	for k, tb in pairs(tabButtons) do
		tb.BackgroundColor3 = if k == activeTab then Color3.fromRGB(70, 128, 198) else Color3.fromRGB(40, 48, 62)
	end
end

for i, t in ipairs(TAB_ORDER) do
	local tb = Instance.new("TextButton")
	tb.Size = UDim2.fromOffset(88, 26)
	tb.Position = UDim2.fromOffset(8 + (i - 1) * 91, 6)
	tb.Text = t.title
	tb.TextSize = 12
	tb.TextColor3 = Color3.fromRGB(255, 255, 255)
	tb.Parent = panel
	tabButtons[t.key] = tb
	tb.Activated:Connect(function()
		activeTab = t.key
		renderTabButtons()
	end)
end

renderTabButtons()

snapshotRemote.OnClientEvent:Connect(function(snap: any)
	if type(snap) ~= "table" then
		return
	end
	lastSnap = snap
	local res = snap.resources or {}
	local prog = snap.progression or {}
	topLabel.Text = string.format(
		"[%s] Merge:%d | Kale:Lv.%d | Alan:%dx%d | Odun:%d Taş:%d Gıda:%d Altın:%d Demir:%d | Shard:%d | Pending:%d | Rev:%d",
		tostring(snap.testMode or "MemoryTest"),
		tonumber(prog.mergeCount) or 0,
		tonumber(prog.keepLevel) or 1,
		tonumber(prog.plotSize) or 12,
		tonumber(prog.plotSize) or 12,
		math.floor(tonumber(res.Wood) or 0),
		math.floor(tonumber(res.Stone) or 0),
		math.floor(tonumber(res.Food) or 0),
		math.floor(tonumber(res.Gold) or 0),
		math.floor(tonumber(res.Iron) or 0),
		math.floor(tonumber(snap.shards) or 0),
		tonumber(snap.pendingRewardCount) or 0,
		tonumber(snap.saveRevision) or 0
	)

	local w = WorldArmyHelper.FormatWorldSummary(snap.world or {})
	local lines = {
		"Son işlem: " .. lastFeedback,
		"Dünya: " .. tostring(w.explorationText) .. " | " .. tostring(w.navVersionText),
		Part3Helper.FormatDefenseRaid(snap.defense or {}),
		Part3Helper.FormatKingGS(snap.king or {}),
		Part3Helper.FormatWorldEvents(snap.worldEvents or {}),
		Part3Helper.FormatDungeon(snap.dungeon or {}),
		Part3Helper.FormatMarketWheel(snap.market or {}),
		Part3Helper.FormatProgressionMeta(snap.meta or {}),
		Part3Helper.FormatArena(snap.arena or {}),
	}
	statusLabel.Text = table.concat(lines, "\n")
end)
