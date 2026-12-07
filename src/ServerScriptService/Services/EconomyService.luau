-- ServerScriptService/Services/EconomyService.luau
-- Server-authoritative data-driven resource wallets (Wood, Stone, Food, Gold, IronOre, Iron), atomic multi-currency spending & validation (G7.0)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EconomyService = {}

export type ResourceWallet = { [string]: number }

local VALID_CURRENCIES: { [string]: boolean } = {}
local ORDERED_CURRENCIES: { string } = {}

for _, cur in ipairs(Config.CURRENCIES or { "Wood", "Stone", "Food", "Gold" }) do
	if not VALID_CURRENCIES[cur] then
		VALID_CURRENCIES[cur] = true
		table.insert(ORDERED_CURRENCIES, cur)
	end
end
if type(Config.RESOURCES) == "table" then
	for resId in pairs(Config.RESOURCES) do
		if not VALID_CURRENCIES[resId] then
			VALID_CURRENCIES[resId] = true
			table.insert(ORDERED_CURRENCIES, resId)
		end
	end
end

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

function EconomyService.IsValidResource(resourceId: any): boolean
	return type(resourceId) == "string" and VALID_CURRENCIES[resourceId] == true
end

function EconomyService.GetOrderedResourceIds(): { string }
	local out = {}
	for _, id in ipairs(ORDERED_CURRENCIES) do
		table.insert(out, id)
	end
	return out
end

function EconomyService.InitPlayer(player: Player, savedResources: any?)
	lockedUsers[player.UserId] = nil
	grantedRewards[player.UserId] = {}
	local w: ResourceWallet = {}
	if type(savedResources) == "table" then
		for _, resId in ipairs(ORDERED_CURRENCIES) do
			-- Legacy saves missing Gold/IronOre/Iron safely default to 0
			w[resId] = sanitizeStored(savedResources[resId])
		end
	else
		for _, resId in ipairs(ORDERED_CURRENCIES) do
			local resDef = Config.RESOURCES and Config.RESOURCES[resId]
			local startAmt = if resDef and type(resDef.StartingAmount) == "number"
				then resDef.StartingAmount
				else (Config.STARTING_RESOURCES[resId] or 0)
			w[resId] = sanitizeStored(startAmt)
		end
	end
	wallets[player.UserId] = w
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
	for _, resId in ipairs(ORDERED_CURRENCIES) do
		local v = snap[resId]
		if isFiniteNonNegative(v) then
			w[resId] = math.floor(v)
		end
	end
end

function EconomyService.GetResources(player: Player): ResourceWallet
	local w = wallets[player.UserId]
	local out: ResourceWallet = {}
	for _, resId in ipairs(ORDERED_CURRENCIES) do
		out[resId] = if w then (w[resId] or 0) else 0
	end
	return out
end

function EconomyService.GetResource(player: Player, resourceId: string): number
	if not VALID_CURRENCIES[resourceId] then
		return 0
	end
	local w = wallets[player.UserId]
	return if w then (w[resourceId] or 0) else 0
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
		if (w[k] or 0) < amt then
			return false
		end
	end
	return true
end

-- Strictly atomic multi-currency spend: rejects entire transaction if any currency is unknown, invalid, or insufficient
function EconomyService.TrySpend(player: Player, cost: { [string]: any }): boolean
	if not EconomyService.CanAfford(player, cost) then
		return false
	end
	local w = wallets[player.UserId]
	for k, amt in pairs(cost) do
		w[k] = (w[k] or 0) - math.floor(amt)
	end
	return true
end

-- Supports both legacy positional (player, wood, stone, food?, gold?) and generic map form (player, { IronOre = 5, Iron = 1 })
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
			w[k] = (w[k] or 0) + math.floor(amt)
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
	w.Wood = (w.Wood or 0) + math.floor(dw)
	w.Stone = (w.Stone or 0) + math.floor(ds)
	w.Food = (w.Food or 0) + math.floor(df)
	w.Gold = (w.Gold or 0) + math.floor(dg)
	return true
end

-- Idempotent one-time reward helper per player session (prevents duplicate camp/boss payouts)
function EconomyService.GrantRewardOnce(player: Player, rewardKey: string, reward: { [string]: number }): boolean
	if lockedUsers[player.UserId] then
		return false
	end
	local granted = grantedRewards[player.UserId]
	if not granted or granted[rewardKey] then
		return false
	end
	if not validateCurrencyMap(reward) then
		return false
	end
	local ok = EconomyService.AddResources(player, reward)
	if ok then
		granted[rewardKey] = true
	end
	return ok
end

return EconomyService
