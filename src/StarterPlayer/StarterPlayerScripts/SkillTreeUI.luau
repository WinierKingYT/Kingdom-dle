-- StarterPlayer/StarterPlayerScripts/SkillTreeUI.luau
-- Standalone P1 Civilization Skill Tree card UI module (WoodGatherSpeed, WorkerCarryCapacity, HouseCapacity)

local SkillTreeUI = {}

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
	panel.Size = UDim2.new(0, 320, 0, 340)
	panel.Position = UDim2.new(0.5, -160, 0.5, -170)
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

	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, -20, 1, -50)
	container.Position = UDim2.new(0, 10, 0, 44)
	container.BackgroundTransparency = 1
	container.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.Parent = container

	local cards: { [string]: { titleLbl: TextLabel, descLbl: TextLabel, bonusLbl: TextLabel, btn: TextButton } } = {}

	local function ensureCard(skill: any)
		if cards[skill.id] then
			return cards[skill.id]
		end
		local card = Instance.new("Frame")
		card.Name = "SkillCard_" .. skill.id
		card.Size = UDim2.new(1, 0, 0, 90)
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
		dLbl.Size = UDim2.new(1, -14, 0, 16)
		dLbl.Position = UDim2.new(0, 8, 0, 26)
		dLbl.BackgroundTransparency = 1
		dLbl.TextXAlignment = Enum.TextXAlignment.Left
		dLbl.Font = Enum.Font.Gotham
		dLbl.TextSize = 11
		dLbl.TextColor3 = Color3.fromRGB(190, 205, 224)
		dLbl.Parent = card

		local bLbl = Instance.new("TextLabel")
		bLbl.Size = UDim2.new(0.55, 0, 0, 28)
		bLbl.Position = UDim2.new(0, 8, 0, 50)
		bLbl.BackgroundTransparency = 1
		bLbl.TextXAlignment = Enum.TextXAlignment.Left
		bLbl.TextWrapped = true
		bLbl.Font = Enum.Font.GothamSemibold
		bLbl.TextSize = 11
		bLbl.TextColor3 = Color3.fromRGB(142, 232, 168)
		bLbl.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.42, 0, 0, 32)
		btn.Position = UDim2.new(0.56, 0, 0, 50)
		btn.BackgroundColor3 = Color3.fromRGB(48, 142, 86)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.Parent = card
		addCorner(btn, 6)

		local sid = skill.id
		btn.Activated:Connect(function()
			local ok, res = pcall(function() return upgradeSkillFunc:InvokeServer(sid) end)
			if ok and res and res.ok then
				feedbackEvent:Fire({ ok = true, text = skill.displayName .. " geliştirildi! (Lv." .. tostring(res.level) .. ")" })
			else
				feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Geliştirilemedi" })
			end
		end)

		local entry = { titleLbl = tLbl, descLbl = dLbl, bonusLbl = bLbl, btn = btn }
		cards[skill.id] = entry
		return entry
	end

	return {
		Refresh = function(skills: { any }?)
			for _, sk in ipairs(skills or {}) do
				local c = ensureCard(sk)
				c.titleLbl.Text = string.format("%s · Lv.%d/%d", sk.displayName, sk.level, sk.maxLevel)
				c.descLbl.Text = sk.description
				c.bonusLbl.Text = string.format("%s → %s", sk.currentBonus, sk.nextBonus)
				if sk.level >= sk.maxLevel or not sk.nextCost then
					c.btn.Text = "MAKS SEVİYE"
					c.btn.BackgroundColor3 = Color3.fromRGB(76, 84, 98)
				else
					c.btn.Text = string.format("Geliştir (%dO, %dT)", sk.nextCost.Wood or 0, sk.nextCost.Stone or 0)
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
