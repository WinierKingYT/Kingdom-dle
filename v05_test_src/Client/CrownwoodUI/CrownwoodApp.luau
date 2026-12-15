--!strict
-- CrownwoodApp.luau
-- R21 Master Crownwood GUI orchestrator for isolated V0.5 Studio prototype.
-- Connects layered 10-ScreenGui hierarchy, ScreenStateController, desktop UIScale,
-- dirty-snapshot diffing, pending-action debounce, toast notifications, and all screens.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local CrownwoodUI = script.Parent
local Screens = CrownwoodUI:WaitForChild("Screens")

local Components = require(CrownwoodUI:WaitForChild("Components"))
local ScreenStateController = require(CrownwoodUI:WaitForChild("ScreenStateController"))

local MainHudView = require(Screens:WaitForChild("MainHudView"))
local VillageAndBuildScreens = require(Screens:WaitForChild("VillageAndBuildScreens"))
local KeepMergeSkillScreens = require(Screens:WaitForChild("KeepMergeSkillScreens"))
local ArmyAndKingScreens = require(Screens:WaitForChild("ArmyAndKingScreens"))
local CollectionBookScreen = require(Screens:WaitForChild("CollectionBookScreen"))
local MarketWheelBuffScreens = require(Screens:WaitForChild("MarketWheelBuffScreens"))
local WorldRaidBossDungeonScreens = require(Screens:WaitForChild("WorldRaidBossDungeonScreens"))
local MetaArenaSettingsScreens = require(Screens:WaitForChild("MetaArenaSettingsScreens"))

local CrownwoodApp = {}

local WINDOW_TITLES: { [string]: string } = {
	Village = "Köy Yönetimi & İşçiler",
	Build = "İnşa Kataloğu",
	Army = "Ordu, Formasyon & Kral",
	Progress = "Kale, Merge & Yetenek Ağacı",
	Collection = "Kraliyet Koleksiyon Kitabı",
	Market = "Pazar, Çarklar, İksir & Ödüller",
	WorldMap = "Dünya Haritası, Raid, Boss & Zindan",
	Meta = "Arena, Günlük Ödül, Anıt & Sıralama",
	Settings = "PC Arayüz Ayarları",
}

function CrownwoodApp.Mount(playerGui: Instance, dispatchRemote: RemoteFunction, snapshotRemote: RemoteEvent)
	local controller = ScreenStateController.Create()
	local layers, scales = Components.CreateLayeredScreenGuis(playerGui)
	local toasts = Components.CreateToastManager(layers.Notifications)
	local connections: { RBXScriptConnection } = {}
	local latestSnap: { [string]: any } = {}
	local buildCatKey = "Production"
	local collectionFilter = "All"
	local lastAnimatedWindow: string? = nil

	-- P1.6: Managed subtle Lighting BlurEffect while a main window is open
	local windowBlur = Lighting:FindFirstChild("CrownwoodWindowBlur") :: BlurEffect?
	if not windowBlur then
		windowBlur = Instance.new("BlurEffect")
		windowBlur.Name = "CrownwoodWindowBlur"
		windowBlur.Size = 0
		windowBlur.Enabled = true
		windowBlur.Parent = Lighting
	end

	local function setWindowBlur(targetSize: number)
		if not windowBlur or not windowBlur.Parent then
			return
		end
		if controller.state.settings.animationIntensity ~= "Off" then
			TweenService:Create(windowBlur, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = targetSize,
			}):Play()
		else
			windowBlur.Size = targetSize
		end
	end

	Components.SetAnimationIntensity(controller.state.settings.animationIntensity)

	local function applyDesktopScale()
		local cam = Workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1920, 1080)
		local sc = controller:SetViewport(vp.X, vp.Y)
		for _, uiScale in pairs(scales) do
			uiScale.Scale = sc
		end
	end

	local function renderActiveWindow()
		for _, child in ipairs(layers.MainWindows:GetChildren()) do
			if child.Name == "ActiveMainWindow" or child.Name == "WindowBackdrop" then
				child:Destroy()
			end
		end
		local winId = controller.state.openWindow
		if not winId then
			lastAnimatedWindow = nil
			setWindowBlur(0)
			return
		end
		local shouldAnimate = (lastAnimatedWindow ~= winId)
		lastAnimatedWindow = winId
		setWindowBlur(8)

		local backdrop = Instance.new("Frame")
		backdrop.Name = "WindowBackdrop"
		backdrop.Size = UDim2.fromScale(1, 1)
		backdrop.BackgroundColor3 = Color3.fromRGB(6, 10, 18)
		backdrop.BackgroundTransparency = 0.52
		backdrop.BorderSizePixel = 0
		backdrop.Active = false
		backdrop.ZIndex = 0
		backdrop.Parent = layers.MainWindows

		-- Reference 2: External protruding bookmark/ribbon category tabs on Collection & Build modals
		local externalTabs: { { key: string, label: string, colorHex: string?, active: boolean?, onClick: () -> () } }? = nil
		if winId == "Collection" then
			local collCats = {
				{ key = "All", label = "Tümü", color = "#3D9BFF" },
				{ key = "Race", label = "Irklar", color = "#D9A441" },
				{ key = "King", label = "Krallar", color = "#B85CFF" },
				{ key = "Worker", label = "İşçiler", color = "#3BE06E" },
				{ key = "Soldier", label = "Askerler", color = "#FF5C66" },
				{ key = "BuildingVariant", label = "Binalar", color = "#2EF2E6" },
				{ key = "Equipment", label = "Ekipman", color = "#FF9F43" },
			}
			local list = {}
			for _, cc in ipairs(collCats) do
				table.insert(list, {
					key = cc.key,
					label = cc.label,
					colorHex = cc.color,
					active = (collectionFilter == cc.key),
					onClick = function()
						collectionFilter = cc.key
						renderActiveWindow()
					end,
				})
			end
			externalTabs = list
		elseif winId == "Build" then
			local buildCats = {
				{ key = "Production", label = "Üretim", color = "#3BE06E" },
				{ key = "Military", label = "Askeri", color = "#FF5C66" },
				{ key = "Defense", label = "Savunma", color = "#3D9BFF" },
				{ key = "Special", label = "Özel", color = "#D9A441" },
			}
			local list = {}
			for _, bc in ipairs(buildCats) do
				table.insert(list, {
					key = bc.key,
					label = bc.label,
					colorHex = bc.color,
					active = (buildCatKey == bc.key),
					onClick = function()
						buildCatKey = bc.key
						renderActiveWindow()
					end,
				})
			end
			externalTabs = list
		end

		local trayTex = if winId == "Build" then "tex_blueprint_grid" else "tex_dot_grid"
		local trayHex = if winId == "Build" then "#4EE3FF" else "#84B0F8"
		local trayTrans = if winId == "Build" then 0.80 else 0.76
		local trayTile = if winId == "Build" then 44 else 36

		local _, body = Components.CreatePanel({
			name = "ActiveMainWindow",
			material = "WalnutMain",
			size = UDim2.fromOffset(920, 580),
			title = WINDOW_TITLES[winId] or winId,
			closable = true,
			animateOpen = shouldAnimate,
			sideTabs = externalTabs,
			trayTexture = trayTex,
			trayTextureHex = trayHex,
			trayTextureTransparency = trayTrans,
			trayTileSize = trayTile,
			onClose = function()
				controller:CloseAllWindows()
				renderActiveWindow()
			end,
			parent = layers.MainWindows,
		})

		local function safeDispatch(actionName: string, payload: { [string]: any })
			if not controller:TryLockAction(actionName) then
				return
			end
			task.spawn(function()
				local okCall, resp = pcall(function()
					return dispatchRemote:InvokeServer(actionName, payload)
				end)
				controller:UnlockAction(actionName)
				if not okCall then
					toasts.Push("Error", tostring(resp), controller.state.settings.showNotifications)
				elseif type(resp) == "table" then
					if resp.ok then
						toasts.Push("Success", actionName .. " tamamlandı", controller.state.settings.showNotifications)
					else
						local reason = if type(resp.result) == "table" then tostring(resp.result.code or resp.result.reason or "Reddedildi") else "Reddedildi"
						toasts.Push("Warning", actionName .. ": " .. reason, controller.state.settings.showNotifications)
					end
				end
			end)
		end

		local function confirmModal(title: string, bodyText: string, confirmLabel: string, onConfirm: () -> ())
			controller:OpenModal("Confirm_" .. winId, title)
			Components.ShowModal(layers.ModalDimmer, layers.ModalWindows, {
				title = title,
				bodyText = bodyText,
				confirmLabel = confirmLabel,
				confirmVariant = "Danger",
				onConfirm = function()
					controller:CloseModal()
					onConfirm()
				end,
				onCancel = function()
					controller:CloseModal()
				end,
			})
		end

		if winId == "Village" then
			VillageAndBuildScreens.RenderVillage(body, latestSnap, {
				onDispatch = safeDispatch,
				onConfirmModal = confirmModal,
				onOpenSub = function() end,
			})
		elseif winId == "Build" then
			VillageAndBuildScreens.RenderBuild(body, latestSnap, buildCatKey, {
				onSelectCategory = function(k)
					buildCatKey = k
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "Progress" then
			KeepMergeSkillScreens.RenderProgress(body, latestSnap, controller.state.activeSubTab, {
				onSelectSub = function(sub)
					controller.state.activeSubTab = sub
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
				onConfirmModal = confirmModal,
			})
		elseif winId == "Army" then
			ArmyAndKingScreens.RenderArmyOrKing(body, latestSnap, controller.state.activeSubTab, {
				onSelectSub = function(sub)
					controller.state.activeSubTab = sub
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "Collection" then
			CollectionBookScreen.Render(body, latestSnap, collectionFilter, {
				onSelectFilter = function(f)
					collectionFilter = f
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "Market" then
			MarketWheelBuffScreens.Render(body, latestSnap, controller.state.activeSubTab, {
				onSelectSub = function(sub)
					controller.state.activeSubTab = sub
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "WorldMap" then
			WorldRaidBossDungeonScreens.Render(body, latestSnap, controller.state.activeSubTab, {
				onSelectSub = function(sub)
					controller.state.activeSubTab = sub
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "Meta" then
			MetaArenaSettingsScreens.RenderMetaOrArena(body, latestSnap, controller.state.activeSubTab, {
				onSelectSub = function(sub)
					controller.state.activeSubTab = sub
					renderActiveWindow()
				end,
				onDispatch = safeDispatch,
			})
		elseif winId == "Settings" then
			MetaArenaSettingsScreens.RenderSettings(body, controller, function()
				Components.SetAnimationIntensity(controller.state.settings.animationIntensity)
				applyDesktopScale()
				renderActiveWindow()
			end)
		end
	end

	local hud = MainHudView.Mount(layers, controller, {
		onToggleWindow = function(winId, subTab)
			if controller:ToggleMainWindow(winId, subTab) then
				hud.Update(latestSnap)
				renderActiveWindow()
			end
		end,
		onDispatch = function(actionName, payload)
			dispatchRemote:InvokeServer(actionName, payload)
		end,
	})

	applyDesktopScale()
	local cam = Workspace.CurrentCamera
	if cam then
		table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyDesktopScale))
	end

	table.insert(connections, snapshotRemote.OnClientEvent:Connect(function(snap: any)
		if type(snap) ~= "table" then
			return
		end
		if not controller:ShouldRenderSnapshot(snap.snapshotVersion) then
			return -- §44: Skip redundant rebuilds on unchanged snapshot version!
		end
		latestSnap = snap
		hud.Update(snap)
		if controller.state.openWindow ~= nil then
			renderActiveWindow()
		end
	end))

	return {
		Destroy = function()
			for _, conn in ipairs(connections) do
				conn:Disconnect()
			end
			if windowBlur and windowBlur.Parent then
				windowBlur.Size = 0
				windowBlur:Destroy()
			end
			for _, sg in pairs(layers) do
				if sg.Parent then sg:Destroy() end
			end
		end,
	}
end

return CrownwoodApp
