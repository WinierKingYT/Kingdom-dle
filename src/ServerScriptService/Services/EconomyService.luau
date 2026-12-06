-- ServerScriptService/Services/EconomyService.luau
-- Server-authoritative resource balances (Wood, Stone, Food) and atomic spending

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EconomyService = {}

export type ResourceWallet = {
	Wood: number,
	Stone: number,
	Food: number,
}

local wallets: { [number]: ResourceWallet } = {}
local lockedUsers: { [number]: boolean } = {}

function EconomyService.InitPlayer(player: Player, savedResources: ResourceWallet?)
	lockedUsers[player.UserId] = nil
	if savedResources then
		wallets[player.UserId] = {
			Wood = math.max(0, math.floor(savedResources.Wood or 0)),
			Stone = math.max(0, math.floor(savedResources.Stone or 0)),
			Food = math.max(0, math.floor(savedResources.Food or 0)),
		}
	else
		wallets[player.UserId] = {
			Wood = Config.STARTING_RESOURCES.Wood,
			Stone = Config.STARTING_RESOURCES.Stone,
			Food = Config.STARTING_RESOURCES.Food,
		}
	end
end

function EconomyService.CleanupPlayer(player: Player)
	wallets[player.UserId] = nil
	lockedUsers[player.UserId] = nil
end

function EconomyService.LockPlayer(player: Player)
	lockedUsers[player.UserId] = true
end

function EconomyService.IsLocked(player: Player): boolean
	return lockedUsers[player.UserId] == true
end

function EconomyService.GetResources(player: Player): ResourceWallet
	local w = wallets[player.UserId]
	if not w then
		return { Wood = 0, Stone = 0, Food = 0 }
	end
	return { Wood = w.Wood, Stone = w.Stone, Food = w.Food }
end

function EconomyService.CanAfford(player: Player, cost: { Wood: number?, Stone: number?, Food: number? }): boolean
	if lockedUsers[player.UserId] then
		return false
	end
	local w = wallets[player.UserId]
	if not w then
		return false
	end
	return w.Wood >= (cost.Wood or 0)
		and w.Stone >= (cost.Stone or 0)
		and w.Food >= (cost.Food or 0)
end

function EconomyService.TrySpend(player: Player, cost: { Wood: number?, Stone: number?, Food: number? }): boolean
	if lockedUsers[player.UserId] or not EconomyService.CanAfford(player, cost) then
		return false
	end
	local w = wallets[player.UserId]
	w.Wood -= (cost.Wood or 0)
	w.Stone -= (cost.Stone or 0)
	w.Food -= (cost.Food or 0)
	return true
end

function EconomyService.AddResources(player: Player, wood: number, stone: number, food: number?): boolean
	if lockedUsers[player.UserId] then
		return false
	end
	local w = wallets[player.UserId]
	if not w then
		return false
	end
	w.Wood += math.max(0, wood or 0)
	w.Stone += math.max(0, stone or 0)
	w.Food += math.max(0, food or 0)
	return true
end

return EconomyService
