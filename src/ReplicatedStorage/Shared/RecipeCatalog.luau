-- ReplicatedStorage/Shared/RecipeCatalog.luau
-- G7.2 Unified Data-Driven Production Recipe Catalog (extensible across IronSmelter and future production buildings)

local RecipeCatalog = {}

export type RecipeDef = {
	RecipeId: string,
	DisplayName: string,
	RequiredBuilding: string,
	RequiredAge: number?,
	RequiredMerge: number?,
	RequiredTechnology: { id: string, minLevel: number }?,
	Inputs: { [string]: number },
	Outputs: { [string]: number },
	Duration: number,
	AutoRepeat: boolean,
	provisional: boolean?,
}

RecipeCatalog.RECIPES = {
	SmeltIron = {
		RecipeId = "SmeltIron",
		DisplayName = "Demir Eritme",
		RequiredBuilding = "IronSmelter",
		RequiredAge = 3,
		RequiredMerge = nil,
		RequiredTechnology = nil,
		Inputs = { IronOre = 3, Wood = 2 },
		Outputs = { Iron = 1 },
		Duration = 10.0,
		AutoRepeat = true,
		provisional = true,
	},
}

RecipeCatalog.PRODUCTION_LIMITS = {
	TICK_INTERVAL = 0.5, -- Centralized server production tick (zero per-building Heartbeats/tasks)
	MIN_DURATION_SEC = 2.0, -- Hard lower bound on effective production duration
	MAX_SPEED_BONUS = 2.0, -- Hard upper bound on additive production speed bonus (+200%)
	provisional = true,
}

function RecipeCatalog.GetRecipe(recipeId: any): RecipeDef?
	if type(recipeId) ~= "string" then
		return nil
	end
	return RecipeCatalog.RECIPES[recipeId]
end

return RecipeCatalog
