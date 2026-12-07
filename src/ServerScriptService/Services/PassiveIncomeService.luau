-- ServerScriptService/Services/PassiveIncomeService.luau
-- Single centralized server economy tick for building-based passive Gold income (P2)
-- No per-building loops, exact fractional accumulation, tick-interval invariant, zero circular requires

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local SkillService = require(script.Parent.SkillService)
local ModifierService = require(script.Parent.ModifierService)

local PassiveIncomeService = {}

type PlayerPassiveState = {
	fractionalGold: number,
	lastTickAt: number,
	active: boolean,
}

local playerStates: { [number]: PlayerPassiveState } = {}
local onGoldGainedCallback: ((Player) -> ())? = nil
local loopStarted = false

local EPSILON = 1e-9

function PassiveIncomeService.InitPlayer(player: Player, savedPassive: any?)
	local frac = 0
	if type(savedPassive) == "table" and type(savedPassive.fractionalGold) == "number" then
		local v = savedPassive.fractionalGold
		if v == v and math.abs(v) ~= math.huge then
			frac = math.clamp(v, 0, 0.999999)
		end
	end
	playerStates[player.UserId] = {
		fractionalGold = frac,
		lastTickAt = os.clock(), -- Never accrues offline elapsed time on join (P2-T18)
		active = true,
	}
end

function PassiveIncomeService.CleanupPlayer(player: Player)
	playerStates[player.UserId] = nil
end

function PassiveIncomeService.IsActive(player: Player): boolean
	local st = playerStates[player.UserId]
	return st ~= nil and st.active == true
end

function PassiveIncomeService.Serialize(player: Player): { fractionalGold: number }
	local st = playerStates[player.UserId]
	return {
		fractionalGold = if st then math.clamp(st.fractionalGold, 0, 0.999999) else 0,
	}
end

-- Computes total base passive Gold/min from genuinely built, owned, active village buildings
function PassiveIncomeService.GetBaseGoldPerMinute(player: Player): number
	local buildings = BuildingService.GetVillageBuildings(player)
	local total = 0
	local seenIds: { [string]: boolean } = {}
	for _, b in ipairs(buildings) do
		if b.id and not seenIds[b.id] then
			seenIds[b.id] = true
			local def = Config.BUILDINGS[b.definitionId]
			local pi = def and def.passiveIncome
			if type(pi) == "table" and pi.currency == "Gold" and not def.worldPlacement then
				local skillOk = true
				if type(pi.requiresSkill) == "string" and pi.requiresSkill ~= "" then
					skillOk = SkillService.GetLevel(player, pi.requiresSkill) >= 1
				end
				if skillOk then
					total += ModifierService.GetBuildingPassiveGoldRate(b.definitionId, b.level or 1, b.buildingVariantId)
				end
			end
		end
	end
	return total
end

function PassiveIncomeService.GetRateSummary(player: Player)
	local unlocked = ModifierService.IsTaxationUnlocked(player)
	local baseRate = PassiveIncomeService.GetBaseGoldPerMinute(player)
	local bonus = ModifierService.GetGoldIncomeBonus(player)
	local mult = ModifierService.GetGoldIncomeMultiplier(player)
	local effective = ModifierService.GetEffectiveGoldPerMinute(player, baseRate)
	return {
		taxationUnlocked = unlocked,
		baseRatePerMin = baseRate,
		bonus = bonus,
		bonusPct = math.round(bonus * 100),
		multiplier = mult,
		ratePerMin = effective,
	}
end

-- Pure deterministic accrual step (used by central loop, rate-change flush, and tick-invariance tests)
function PassiveIncomeService.StepPlayer(player: Player, dt: number): number
	local st = playerStates[player.UserId]
	if not st or not st.active or EconomyService.IsLocked(player) then
		return 0
	end
	if type(dt) ~= "number" or dt <= 0 or dt ~= dt or dt == math.huge then
		return 0
	end

	local ratePerMin = PassiveIncomeService.GetRateSummary(player).ratePerMin
	if ratePerMin <= 0 then
		return 0
	end

	st.fractionalGold += (ratePerMin / 60) * dt
	local whole = math.floor(st.fractionalGold + EPSILON)
	if whole > 0 then
		st.fractionalGold = math.max(0, st.fractionalGold - whole)
		if EconomyService.AddResources(player, 0, 0, 0, whole) then
			return whole
		end
	end
	return 0
end

-- Flush accrued time at the CURRENT rate before upgrading a building or Economy skill (P2-T14)
function PassiveIncomeService.FlushNow(player: Player): number
	local st = playerStates[player.UserId]
	if not st or not st.active then
		return 0
	end
	local now = os.clock()
	local dt = math.max(0, now - st.lastTickAt)
	st.lastTickAt = now
	if dt <= 0 then
		return 0
	end
	return PassiveIncomeService.StepPlayer(player, dt)
end

function PassiveIncomeService.Start(onGoldGained: (Player) -> ())
	onGoldGainedCallback = onGoldGained
	if loopStarted then
		return
	end
	loopStarted = true

	task.spawn(function()
		while true do
			local interval = (Config.PASSIVE_INCOME and Config.PASSIVE_INCOME.TICK_INTERVAL) or 1.0
			task.wait(interval)
			local now = os.clock()
			for userId, st in pairs(playerStates) do
				if not st.active then
					continue
				end
				local player = Players:GetPlayerByUserId(userId)
				if not player then
					continue
				end
				local dt = math.max(0, now - st.lastTickAt)
				st.lastTickAt = now
				local gained = PassiveIncomeService.StepPlayer(player, dt)
				if gained > 0 and onGoldGainedCallback then
					onGoldGainedCallback(player)
				end
			end
		end
	end)
end

return PassiveIncomeService
