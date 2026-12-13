--!strict
-- V05PrototypeHUD.client.luau
-- R20-A (Görev E): Minimal Studio-only prototype HUD for R20-B testing.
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

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "V05PrototypeTestHUD"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(420, 260)
frame.Position = UDim2.fromOffset(12, 12)
frame.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
frame.BackgroundTransparency = 0.15
frame.Parent = screenGui

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 170)
statusLabel.Position = UDim2.fromOffset(8, 8)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextWrapped = true
statusLabel.TextSize = 13
statusLabel.Text = "V0.5 Isolated Studio Prototype: Bekleniyor..."
statusLabel.Parent = frame

local quickActions = {
	{ label = "Gather", action = "GatherResource", payload = { resource = "Food", amount = 20 } },
	{ label = "Explore", action = "ExploreMove", payload = { toChunkId = "c_0_0" } },
	{ label = "GoldWheel", action = "MarketOrWheelOrPotion", payload = { subAction = "Spin", wheelType = "GoldWheel" } },
	{ label = "Dungeon1", action = "DungeonAction", payload = { subAction = "Start", floor = 1 } },
}

for i, qa in ipairs(quickActions) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(94, 30)
	btn.Position = UDim2.fromOffset(8 + (i - 1) * 102, 218)
	btn.Text = qa.label
	btn.BackgroundColor3 = Color3.fromRGB(48, 86, 138)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Parent = frame
	btn.Activated:Connect(function()
		dispatchRemote:InvokeServer(qa.action, qa.payload)
	end)
end

snapshotRemote.OnClientEvent:Connect(function(snap: any)
	if type(snap) ~= "table" then
		return
	end
	local w = WorldArmyHelper.FormatWorldSummary(snap.world or {})
	local lines = {
		"V0.5 Isolated Prototype | Rev=" .. tostring(snap.saveRevision or 0),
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
