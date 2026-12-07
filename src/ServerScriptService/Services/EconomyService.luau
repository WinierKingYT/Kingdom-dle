-- ServerScriptService/Services/EconomyService.luau
-- Server-authoritative resource balances (Wood, Stone, Food, Gold), atomic multi-currency spending & validation (P2)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EconomyService = {}

export type ResourceWallet = {
	Wood: number,
	Stone: number,
	Food: number,
	Gold: number,
}

local VALID_CURRENCIES: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
}

local wallets: { [number]: ResourceWallet } = {}
local lockedUsers: { [number]: boolean } = {}
local grantedRewards: { [number]: { [string]: boolean } } = {}

local function isFiniteNonNegative(val: any): boolean
	return type(val) == "number" and val == val and math.abs(val) ~= math.huge and val >= 0
end

local function sanitizeStored(val: any): number
	if not isFiniteNonNegative(val) then
		return 0
	end
	return math.floor(val)
end

local function validateCurrencyMap(tbl: any): boolean
	if type(tbl) ~= "table" then
		return false
	end
	for k, v in pairs(tbl) do
		if not VALID_CURRENCIES[k] then
			return false
		end
		if not isFiniteNonNegative(v) then
			return false
		end
	end
	return true
end

function EconomyService.InitPlayer(player: Player, savedResources: any?)
	lockedUsers[player.UserId] = nil
	grantedRewards[player.UserId] = {}
	if type(savedResources) == "table" then
		wallets[player.UserId] = {
			Wood = sanitizeStored(savedResources.Wood),
			Stone = sanitizeStored(savedResources.Stone),
			Food = sanitizeStored(savedResources.Food),
			Gold = sanitizeStored(savedResources.Gold), -- Legacy saves without Gold safely load as 0
		}
	else
		wallets[player.UserId] = {
			Wood = Config.STARTING_RESOURCES.Wood,
			Stone = Config.STARTING_RESOURCES.Stone,
			Food = Config.STARTING_RESOURCES.Food,
			Gold = Config.STARTING_RESOURCES.Gold or 0,
		}
	end
end

function EconomyService.CleanupPlayer(player: Player)
	wallets[player.UserId] = nil
	lockedUsers[player.UserId] = nil
	grantedRewards[player.UserId] = nil
end

function EconomyService.LockPlayer(player: Player)
	lockedUsers[player.UserId] = true
end

function EconomyService.UnlockPlayer(player: Player)
	lockedUsers[player.UserId] = nil
end

function EconomyService.IsLocked(player: Player): boolean
	return lockedUsers[player.UserId] == true
end

function EconomyService.HasWallet(userId: number): boolean
	return wallets[userId] ~= nil
end

function EconomyService.RestoreWalletSnapshot(player: Player, snap: { [string]: number }?)
	local w = wallets[player.UserId]
	if not w or type(snap) ~= "table" then
		return
	end
	for k, v in pairs(snap) do
		if VALID_CURRENCIES[k] and isFiniteNonNegative(v) then
			(w :: any)[k] = math.floor(v)
		end
	end
end

function EconomyService.GetResources(player: Player): ResourceWallet
	local w = wallets[player.UserId]
	if not w then
		return { Wood = 0, Stone = 0, Food = 0, Gold = 0 }
	end
	return { Wood = w.Wood, Stone = w.Stone, Food = w.Food, Gold = w.Gold }
end

function EconomyService.CanAfford(player: Player, cost: { [string]: any }): boolean
	if lockedUsers[player.UserId] then
		return false
	end
	local w = wallets[player.UserId]
	if not w then
		return false
	end
	if not validateCurrencyMap(cost) then
		return false
	end
	for k, amt in pairs(cost) do
		if (w :: any)[k] < amt then
			return false
		end
	end
	return true
end

-- Strictly atomic multi-currency spend: rejects entire transaction if any currency is invalid or insufficient
function EconomyService.TrySpend(player: Player, cost: { [string]: any }): boolean
	if not EconomyService.CanAfford(player, cost) then
		return false
	end
	local w = wallets[player.UserId]
	for k, amt in pairs(cost) do
		(w :: any)[k] -= amt
	end
	return true
end

-- Supports both legacy positional (player, wood, stone, food?, gold?) and table form (player, { Gold = 5 })
function EconomyService.AddResources(player: Player, woodOrMap: any, stone: any?, food: any?, gold: any?): boolean
	if lockedUsers[player.UserId] then
		return false
	end
	local w = wallets[player.UserId]
	if not w then
		return false
	end

	if type(woodOrMap) == "table" then
		if not validateCurrencyMap(woodOrMap) then
			return false
		end
		for k, amt in pairs(woodOrMap) do
			(w :: any)[k] += amt
		end
		return true
	end

	local dw = if woodOrMap == nil then 0 else woodOrMap
	local ds = if stone == nil then 0 else stone
	local df = if food == nil then 0 else food
	local dg = if gold == nil then 0 else gold
	if not (isFiniteNonNegative(dw) and isFiniteNonNegative(ds) and isFiniteNonNegative(df) and isFiniteNonNegative(dg)) then
		return false
	end
	w.Wood += dw
	w.Stone += ds
	w.Food += df
	w.Gold += dg
	return true
end

function EconomyService.AddGold(player: Player, amount: any): boolean
	if not isFiniteNonNegative(amount) or amount == 0 then
		return false
	end
	return EconomyService.AddResources(player, 0, 0, 0, amount)
end

-- Duplicate-reward protection helper for one-time grants
function EconomyService.TryGrantRewardOnce(player: Player, rewardId: any, resources: { [string]: any }): boolean
	if type(rewardId) ~= "string" or rewardId == "" then
		return false
	end
	local map = grantedRewards[player.UserId]
	if not map or map[rewardId] then
		return false
	end
	if not EconomyService.AddResources(player, resources) then
		return false
	end
	map[rewardId] = true
	return true
end

return EconomyService
