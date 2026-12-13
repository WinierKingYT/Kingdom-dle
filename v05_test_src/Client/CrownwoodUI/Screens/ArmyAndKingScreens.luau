--!strict
-- ArmyAndKingScreens.luau
-- R21 (§25 & §26): Army Management (Infantry/Cavalry/Archer/Mage caps, training, 4 schematic
-- formations, RTS PC command bar) and King & Equipment RPG Sheet (portrait, separate Race vs
-- King selection, Stage badge, equipment slots, abilities, aura, HP/ATK/DEF, King GS).

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local ArmyAndKingScreens = {}

local SOLDIER_CLASSES = {
	{ id = "Infantry", label = "Piyade", minMerge = 0, counter = "Süvariye +%25", icon = "unit_infantry" },
	{ id = "Cavalry", label = "Süvari", minMerge = 1, counter = "Okçuya +%25", icon = "unit_cavalry" },
	{ id = "Archer", label = "Okçu", minMerge = 2, counter = "Piyadeye +%25", icon = "unit_archer" },
	{ id = "Mage", label = "Büyücü", minMerge = 3, counter = "Alan Hasarı (AoE)", icon = "unit_mage" },
}

local FORMATIONS = {
	{ id = "Balanced", label = "Dengeli", desc = "Standart hat düzeni", icon = "form_balanced" },
	{ id = "Defensive", label = "Savunma", desc = "Kalkan duvarı yarım daire", icon = "form_defensive" },
	{ id = "Offensive", label = "Hücum", desc = "Mızrak ucu kama", icon = "form_offensive" },
	{ id = "Scattered", label = "Dağınık", desc = "AoE'ye karşı açık dizilim", icon = "form_scattered" },
}

local RTS_COMMANDS = {
	{ id = "Move", label = "Hareket" },
	{ id = "Attack", label = "Saldır" },
	{ id = "Capture", label = "Fethet" },
	{ id = "Defend", label = "Savun" },
	{ id = "Hold", label = "Bekle" },
	{ id = "Return", label = "Geri Dön" },
	{ id = "Stop", label = "Durdur" },
	{ id = "ResumeAuto", label = "Oto Devam" },
}

function ArmyAndKingScreens.RenderArmyOrKing(
	body: Frame,
	snap: { [string]: any },
	subTab: string?,
	callbacks: {
		onSelectSub: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local activeSub = subTab or "Army"
	local subRow = Instance.new("Frame")
	subRow.Size = UDim2.new(1, 0, 0, 34)
	subRow.BackgroundTransparency = 1
	subRow.Parent = body
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.Padding = UDim.new(0, 8)
	sl.Parent = subRow

	Components.CreateButton({
		text = "Ordu & Formasyon",
		variant = if activeSub == "Army" then "Primary" else "Secondary",
		size = UDim2.fromOffset(160, 30),
		onClick = function() callbacks.onSelectSub("Army") end,
		parent = subRow,
	})
	Components.CreateButton({
		text = "Kral & Ekipman",
		variant = if activeSub == "King" then "Primary" else "Secondary",
		size = UDim2.fromOffset(150, 30),
		onClick = function() callbacks.onSelectSub("King") end,
		parent = subRow,
	})

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 1, -44)
	content.Position = UDim2.fromOffset(0, 42)
	content.BackgroundTransparency = 1
	content.Parent = body

	if activeSub == "Army" then
		local mergeCount = tonumber(snap.mergeCount) or 0
		local list = Components.CreateScrollList(content, UDim2.new(1, 0, 1, -96))
		for _, cls in ipairs(SOLDIER_CLASSES) do
			local locked = mergeCount < cls.minMerge
			local card = Components.CreateRarityCard({
				title = cls.label .. (if locked then (" (M" .. tostring(cls.minMerge) .. " Kilitli)") else ""),
				subtitle = string.format("Avantaj: %s | Sınıf Kapasitesi sunucudan yönetilir", cls.counter),
				rarity = if locked then "Common" else "Rare",
				iconAssetId = cls.icon,
				size = UDim2.new(1, -8, 0, 74),
				locked = locked,
				parent = list,
			})
			Components.CreateButton({
				text = if locked then "Kilitli" else "Eğit (+1)",
				variant = if locked then "Locked" else "Confirm",
				disabled = locked,
				size = UDim2.fromOffset(96, 30),
				position = UDim2.new(1, -106, 0.5, -15),
				onClick = function() callbacks.onDispatch("TrainNpc", { unitClass = cls.id }) end,
				parent = card,
			})
		end

		-- 4 Formations Strip (§25)
		local formRow = Instance.new("Frame")
		formRow.Size = UDim2.new(1, 0, 0, 40)
		formRow.Position = UDim2.new(0, 0, 1, -86)
		formRow.BackgroundTransparency = 1
		formRow.Parent = content
		local fl = Instance.new("UIListLayout")
		fl.FillDirection = Enum.FillDirection.Horizontal
		fl.Padding = UDim.new(0, 6)
		fl.Parent = formRow
		for _, f in ipairs(FORMATIONS) do
			Components.CreateButton({
				text = f.label,
				variant = "Secondary",
				iconAssetId = f.icon,
				size = UDim2.fromOffset(132, 34),
				onClick = function() callbacks.onDispatch("MoveKing", { abilityId = "Formation_" .. f.id }) end,
				parent = formRow,
			})
		end

		-- 8 PC RTS Command Buttons (§25)
		local cmdRow = Instance.new("Frame")
		cmdRow.Size = UDim2.new(1, 0, 0, 38)
		cmdRow.Position = UDim2.new(0, 0, 1, -40)
		cmdRow.BackgroundTransparency = 1
		cmdRow.Parent = content
		local cl = Instance.new("UIListLayout")
		cl.FillDirection = Enum.FillDirection.Horizontal
		cl.Padding = UDim.new(0, 4)
		cl.Parent = cmdRow
		for _, cmd in ipairs(RTS_COMMANDS) do
			Components.CreateButton({
				text = cmd.label,
				variant = "Tab",
				size = UDim2.fromOffset(70, 32),
				onClick = function() callbacks.onDispatch("MoveKing", { abilityId = cmd.id }) end,
				parent = cmdRow,
			})
		end
	else
		-- King & Equipment RPG Sheet (§26)
		local king = snap.king or {}
		local sheet = Instance.new("TextLabel")
		sheet.Size = UDim2.new(1, 0, 0, 168)
		sheet.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		sheet.Font = Enum.Font.SourceSansSemibold
		sheet.TextSize = 14
		sheet.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		sheet.TextXAlignment = Enum.TextXAlignment.Left
		sheet.TextYAlignment = Enum.TextYAlignment.Top
		sheet.TextWrapped = true
		sheet.Text = string.format(
			"  Kral Seviyesi: Lv.%d | XP: %s\n" ..
			"  Toplam GS: %s (Ordu: %s | Savunma: %s | Kral: %s)\n" ..
			"  Can (HP): %s | Hasar: %s | Savunma: %s\n" ..
			"  Aktif Irk ve Kral seçimi güvenli köyde ücretsiz değiştirilebilir.\n" ..
			"  Yetenekler: Temel Saldırı · Ağır Saldırı · Atılma (Dash) · Alan Saldırısı · Savunma · Aura",
			tonumber(king.kingLevel) or 1,
			Theme.FormatNumber(king.kingXP or 0),
			Theme.FormatNumber(king.totalGearScore or 0),
			Theme.FormatNumber(king.armyPower or 0),
			Theme.FormatNumber(king.defensePower or 0),
			Theme.FormatNumber(king.kingPower or 0),
			Theme.FormatNumber(king.maxHp or 200),
			Theme.FormatNumber(king.damage or 25),
			Theme.FormatNumber(king.defense or 12)
		)
		sheet.Parent = content
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(0, 6)
		sc.Parent = sheet

		local btnRow = Instance.new("Frame")
		btnRow.Size = UDim2.new(1, 0, 0, 42)
		btnRow.Position = UDim2.fromOffset(0, 178)
		btnRow.BackgroundTransparency = 1
		btnRow.Parent = content
		local bl = Instance.new("UIListLayout")
		bl.FillDirection = Enum.FillDirection.Horizontal
		bl.Padding = UDim.new(0, 8)
		bl.Parent = btnRow

		Components.CreateButton({
			text = "Kral Dash Yeteneği",
			variant = "Primary",
			size = UDim2.fromOffset(160, 36),
			onClick = function() callbacks.onDispatch("MoveKing", { abilityId = "Dash", x = 4, z = 4 }) end,
			parent = btnRow,
		})
		Components.CreateButton({
			text = "Irk Seç (İnsan)",
			variant = "Secondary",
			size = UDim2.fromOffset(135, 36),
			onClick = function() callbacks.onDispatch("SwapRaceOrKing", { kind = "Race", itemId = "Race_Human" }) end,
			parent = btnRow,
		})
		Components.CreateButton({
			text = "Kral Seç (Başlangıç)",
			variant = "Secondary",
			size = UDim2.fromOffset(155, 36),
			onClick = function() callbacks.onDispatch("SwapRaceOrKing", { kind = "King", itemId = "King_Starter" }) end,
			parent = btnRow,
		})
	end
end

return ArmyAndKingScreens
