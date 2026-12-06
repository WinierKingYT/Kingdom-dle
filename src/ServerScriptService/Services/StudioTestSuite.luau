-- ServerScriptService/Services/StudioTestSuite.luau
-- Studio-only isolated verification suite for P2.1 and W4 (never loaded in published servers)

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local CombatService = require(script.Parent.CombatService)
local RNGService = require(script.Parent.RNGService)
local KingService = require(script.Parent.KingService)
local ResourceService = require(script.Parent.ResourceService)
local SkillService = require(script.Parent.SkillService)
local ModifierService = require(script.Parent.ModifierService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local NavigationService = require(script.Parent.NavigationService)

local StudioTestSuite = {}

local function runP21VerifyPlotAndSaveSafety(ctx: any)
	local ds = DataStoreService:GetDataStore(PlayerStateService.GetDataStoreName())
	local fifthUid = -993000 - math.random(1, 30000)

	-- Seed rich saved progression for 5th player in isolated Studio DataStore
	pcall(function()
		ds:SetAsync("player_" .. tostring(fifthUid), {
			schemaVersion = 5,
			lastSavedAt = os.time() - 120,
			saveRevision = 3,
			age = 2,
			resources = { Wood = 321, Stone = 210, Food = 150, Gold = 444 },
			passiveIncome = { fractionalGold = 0.25 },
			buildings = {
				{ definitionId = "House", gx = 5, gz = 7, level = 2 },
				{ definitionId = "House", gx = 4, gz = 7, level = 1 },
			},
			civilizationSkills = { WoodGatherSpeed = 3, Taxation = 1, TaxEfficiency = 2 },
			workers = { { assignedResourceType = "Food" } },
			rng = {
				collection = { Standard = true, Economy = true, WoodenSword = true, IronSword = true, LeatherArmor = true },
				activeVariant = "Economy",
				equipped = { Weapon = "IronSword", Armor = "LeatherArmor" },
				shards = 90,
			},
		})
	end)

	-- Occupy all remaining free plots so 4/4 plots are full
	local fillers = {}
	for i = 1, 4 do
		local fm = { UserId = -993100 - i, Name = "Filler_" .. i, DisplayName = "Filler_" .. i } :: any
		local assigned = PlotService.AssignPlot(fm)
		if assigned then
			table.insert(fillers, fm)
		end
	end

	-- 5th player connects: LoadPlayer succeeds, AssignPlot returns nil
	local fifth = { UserId = fifthUid, Name = "FifthPlayer", DisplayName = "FifthPlayer" } :: any
	local st1 = PlayerStateService.LoadPlayer(fifth, 0)
	local plot5 = PlotService.AssignPlot(fifth)

	-- Uninitialized SavePlayer MUST be rejected (cannot overwrite with empty snapshot!)
	local uninitSaveOk, uninitSaveErr = PlayerStateService.SavePlayer(fifth, true)
	local uninitReqOk = ctx.requireSession(fifth)

	-- ReleaseSessionLockOnly releases lock safely WITHOUT touching saved fields
	local relOk, relErr = PlayerStateService.ReleaseSessionLockOnly(fifth)
	ctx.cleanupAllPlayerServices(fifth)

	-- Free filler plots and reload 5th player to prove zero data loss & clean lock release
	for _, fm in ipairs(fillers) do
		PlotService.ReleasePlot(fm)
	end

	local st2, reloaded = PlayerStateService.LoadPlayer(fifth, 0)
	local preserved = (
		st2 == "Loaded"
		and type(reloaded) == "table"
		and reloaded.age == 2
		and reloaded.resources
		and reloaded.resources.Wood == 321
		and reloaded.resources.Stone == 210
		and reloaded.resources.Food == 150
		and reloaded.resources.Gold == 444
		and reloaded.buildings and #reloaded.buildings == 2
		and reloaded.civilizationSkills and reloaded.civilizationSkills.WoodGatherSpeed == 3 and reloaded.civilizationSkills.Taxation == 1 and reloaded.civilizationSkills.TaxEfficiency == 2
		and reloaded.rng and reloaded.rng.activeVariant == "Economy" and reloaded.rng.shards == 90 and reloaded.rng.collection.IronSword == true
	)

	-- Clean up 5th player lock
	PlayerStateService.ReleaseSessionLockOnly(fifth)
	PlayerStateService.CleanupPlayer(fifth)

	return {
		firstLoadStatus = st1,
		fifthPlotWasNil = (plot5 == nil),
		uninitSaveRejected = (not uninitSaveOk),
		uninitSaveErr = uninitSaveErr,
		uninitReqRejected = (not uninitReqOk),
		releaseLockOnlyOk = relOk,
		releaseLockOnlyErr = relErr,
		reloadStatusAfterFull = st2,
		allSavedDataPreserved = preserved,
	}
end

function StudioTestSuite.Run(action: string, args: { any }, ctx: any): (any, boolean)
	if not RunService:IsStudio() then
		return nil, false
	end
	if action == "RunP21VerifyPlotAndSaveSafety" then
		return runP21VerifyPlotAndSaveSafety(ctx), true
	end
	return nil, false
end

return StudioTestSuite
