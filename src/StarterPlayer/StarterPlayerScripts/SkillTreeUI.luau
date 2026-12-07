-- StarterPlayer/StarterPlayerScripts/SkillTreeUI.luau
-- Standalone data-driven Civilization Skill Tree card UI module (categories, prerequisites, dynamic costs)

local SkillTreeUI = {}

local COST_ORDER = {
	{ key = "Wood", label = "Odun" },
	{ key = "Stone", label = "Taş" },
	{ key = "Food", label = "Gıda" },
	{ key = "Gold", label = "Altın" },
	{ key = "IronOre", label = "Demir Cevheri" },
	{ key = "Iron", label = "Demir" },
}

local function formatCost(cost: { [string]: number }?): string
	if type(cost) ~= "table" then
		return ""
	end
	local parts = {}
	for _, item in ipairs(COST_ORDER) do
		local v = cost[item.key]
		if type(v) == "number" and v > 0 then
			table.insert(parts, string.format("%d %s", v, item.label))
		end
	end
	return table.concat(parts, " + ")
end

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

function SkillTreeUI.Mount(
	screenGui: ScreenGui,
	upgradeSkillFunc: RemoteFunction,
	feedbackEvent: BindableEvent
): { Refresh: (skills: { any }?) -> (), Toggle: () -> (), SetVisible: (boolean) -> () }
	local panel = Instance.new("Frame")
	panel.Name = "SkillTreePanel"
	panel.Size = UDim2.new(0, 360, 0, 410)
	panel.Position = UDim2.new(0.5, -180, 0.5, -205)
	panel.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
	panel.BackgroundTransparency = 0.06
	panel.Visible = false
	panel.Parent = screenGui
	addCorner(panel, 12)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -48, 0, 32)
	title.Position = UDim2.new(0, 12, 0, 8)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextColor3 = Color3.fromRGB(255, 232, 152)
	title.Text = "Medeniyet Yetenekleri"
	title.Parent = panel

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 28, 0, 28)
	closeBtn.Position = UDim2.new(1, -36, 0, 8)
	closeBtn.BackgroundColor3 = Color3.fromRGB(92, 54, 54)
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.Text = "X"
	closeBtn.Parent = panel
	addCorner(closeBtn, 6)
	closeBtn.Activated:Connect(function()
		panel.Visible = false
	end)

	local container = Instance.new("ScrollingFrame")
	container.Size = UDim2.new(1, -16, 1, -52)
	container.Position = UDim2.new(0, 8, 0, 44)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.ScrollBarThickness = 5
	container.CanvasSize = UDim2.new(0, 0, 0, 0)
	container.AutomaticCanvasSize = Enum.AutomaticSize.Y
	container.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	local cards: { [string]: { frame: Frame, titleLbl: TextLabel, descLbl: TextLabel, bonusLbl: TextLabel, btn: TextButton } } = {}

	local function ensureCard(skill: any)
		if cards[skill.id] then
			return cards[skill.id]
		end
		local card = Instance.new("Frame")
		card.Name = "SkillCard_" .. skill.id
		card.Size = UDim2.new(1, -8, 0, 96)
		card.BackgroundColor3 = Color3.fromRGB(30, 38, 52)
		card.Parent = container
		addCorner(card, 8)

		local tLbl = Instance.new("TextLabel")
		tLbl.Size = UDim2.new(1, -14, 0, 20)
		tLbl.Position = UDim2.new(0, 8, 0, 6)
		tLbl.BackgroundTransparency = 1
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.Font = Enum.Font.GothamBold
		tLbl.TextSize = 13
		tLbl.TextColor3 = Color3.fromRGB(242, 246, 255)
		tLbl.Parent = card

		local dLbl = Instance.new("TextLabel")
		dLbl.Size = UDim2.new(1, -14, 0, 18)
		dLbl.Position = UDim2.new(0, 8, 0, 26)
		dLbl.BackgroundTransparency = 1
		dLbl.TextXAlignment = Enum.TextXAlignment.Left
		dLbl.Font = Enum.Font.Gotham
		dLbl.TextSize = 11
		dLbl.TextColor3 = Color3.fromRGB(190, 205, 224)
		dLbl.Parent = card

		local bLbl = Instance.new("TextLabel")
		bLbl.Size = UDim2.new(0.54, 0, 0, 36)
		bLbl.Position = UDim2.new(0, 8, 0, 50)
		bLbl.BackgroundTransparency = 1
		bLbl.TextXAlignment = Enum.TextXAlignment.Left
		bLbl.TextWrapped = true
		bLbl.Font = Enum.Font.GothamSemibold
		bLbl.TextSize = 11
		bLbl.TextColor3 = Color3.fromRGB(142, 232, 168)
		bLbl.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.43, 0, 0, 36)
		btn.Position = UDim2.new(0.55, 0, 0, 50)
		btn.BackgroundColor3 = Color3.fromRGB(48, 142, 86)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextWrapped = true
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.Parent = card
		addCorner(btn, 6)

		local sid = skill.id
		local dname = skill.displayName
		btn.Activated:Connect(function()
			local ok, res = pcall(function() return upgradeSkillFunc:InvokeServer(sid) end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = dname .. " geliştirildi! (Lv." .. tostring(res.level) .. ")" })
			else
				feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Geliştirilemedi" })
			end
		end)

		local entry = { frame = card, titleLbl = tLbl, descLbl = dLbl, bonusLbl = bLbl, btn = btn }
		cards[skill.id] = entry
		return entry
	end

	return {
		Refresh = function(skills: { any }?)
			for idx, sk in ipairs(skills or {}) do
				local c = ensureCard(sk)
				c.frame.LayoutOrder = idx
				local catTag = sk.categoryLabel or sk.category or ""
				c.titleLbl.Text = string.format("[%s] %s · Lv.%d/%d", catTag, sk.displayName, sk.level, sk.maxLevel)
				c.descLbl.Text = sk.description
				if sk.prerequisitesMet == false and sk.prerequisiteText then
					c.bonusLbl.TextColor3 = Color3.fromRGB(238, 152, 128)
					c.bonusLbl.Text = "Ön koşul: " .. sk.prerequisiteText
				else
					c.bonusLbl.TextColor3 = Color3.fromRGB(142, 232, 168)
					c.bonusLbl.Text = string.format("%s → %s", sk.currentBonus, sk.nextBonus)
				end

				if sk.level >= sk.maxLevel or not sk.nextCost then
					c.btn.Text = "MAKS SEVİYE"
					c.btn.BackgroundColor3 = Color3.fromRGB(76, 84, 98)
				elseif sk.prerequisitesMet == false then
					c.btn.Text = "KİLİTLİ"
					c.btn.BackgroundColor3 = Color3.fromRGB(98, 66, 66)
				else
					local costTxt = formatCost(sk.nextCost)
					c.btn.Text = string.format("Geliştir\n%s", costTxt)
					c.btn.BackgroundColor3 = Color3.fromRGB(48, 142, 86)
				end
			end
		end,
		Toggle = function()
			panel.Visible = not panel.Visible
		end,
		SetVisible = function(v: boolean)
			panel.Visible = v
		end,
	}
end

return SkillTreeUI
