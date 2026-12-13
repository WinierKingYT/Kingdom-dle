--!strict
-- ScreenStateController.luau
-- R21 Pure Luau state controller for Crownwood GUI navigation, modals, pending debounce,
-- PC desktop resolution UIScale, and UI settings. 100% unit-testable offline in Lune!

local ScreenStateController = {}

export type UiSettings = {
	uiScaleMultiplier: number, -- 0.85 .. 1.15
	showNotifications: boolean,
	animationIntensity: string, -- "Full" | "Reduced" | "Off"
	showTooltips: boolean,
}

export type ControllerState = {
	activeTab: string?,
	openWindow: string?,
	activeSubTab: string?,
	contextualTarget: { kind: string, id: string }?,
	activeModal: { id: string, title: string, payload: any }?,
	pendingActions: { [string]: boolean },
	lastRenderedVersion: number,
	settings: UiSettings,
	viewportWidth: number,
	viewportHeight: number,
	computedScale: number,
}

function ScreenStateController.ComputeDesktopScale(width: number, height: number, userMult: number?): number
	local w = math.max(800, tonumber(width) or 1920)
	local h = math.max(600, tonumber(height) or 1080)
	local base = 1.00
	if w <= 1440 or h <= 800 then
		base = 0.78
	elseif w <= 1760 or h <= 960 then
		base = 0.88
	elseif w <= 2200 then
		base = 1.00
	else
		base = 1.18
	end
	local mult = math.clamp(tonumber(userMult) or 1.0, 0.85, 1.15)
	return math.floor(base * mult * 100 + 0.5) / 100
end

function ScreenStateController.Create(): any
	local st: ControllerState = {
		activeTab = nil,
		openWindow = nil,
		activeSubTab = nil,
		contextualTarget = nil,
		activeModal = nil,
		pendingActions = {},
		lastRenderedVersion = -1,
		settings = {
			uiScaleMultiplier = 1.0,
			showNotifications = true,
			animationIntensity = "Full",
			showTooltips = true,
		},
		viewportWidth = 1920,
		viewportHeight = 1080,
		computedScale = 1.0,
	}

	local ctrl = { state = st }

	function ctrl:SetViewport(width: number, height: number): number
		st.viewportWidth = width
		st.viewportHeight = height
		st.computedScale = ScreenStateController.ComputeDesktopScale(width, height, st.settings.uiScaleMultiplier)
		return st.computedScale
	end

	function ctrl:UpdateSettings(patch: { [string]: any })
		if type(patch.uiScaleMultiplier) == "number" then
			st.settings.uiScaleMultiplier = math.clamp(patch.uiScaleMultiplier, 0.85, 1.15)
			st.computedScale = ScreenStateController.ComputeDesktopScale(st.viewportWidth, st.viewportHeight, st.settings.uiScaleMultiplier)
		end
		if type(patch.showNotifications) == "boolean" then
			st.settings.showNotifications = patch.showNotifications
		end
		if patch.animationIntensity == "Full" or patch.animationIntensity == "Reduced" or patch.animationIntensity == "Off" then
			st.settings.animationIntensity = patch.animationIntensity
		end
		if type(patch.showTooltips) == "boolean" then
			st.settings.showTooltips = patch.showTooltips
		end
	end

	-- Modal input guard (§16): while modal is open, background window switches are blocked!
	function ctrl:IsBlockedByModal(): boolean
		return st.activeModal ~= nil
	end

	function ctrl:ToggleMainWindow(windowId: string, subTab: string?): boolean
		if st.activeModal ~= nil then
			return false
		end
		if st.openWindow == windowId and (subTab == nil or st.activeSubTab == subTab) then
			st.openWindow = nil
			st.activeTab = nil
			st.activeSubTab = nil
			return true
		end
		st.openWindow = windowId
		st.activeTab = windowId
		st.activeSubTab = subTab
		return true
	end

	function ctrl:OpenWindow(windowId: string, subTab: string?): boolean
		if st.activeModal ~= nil then
			return false
		end
		st.openWindow = windowId
		st.activeTab = windowId
		st.activeSubTab = subTab
		return true
	end

	function ctrl:CloseAllWindows()
		st.openWindow = nil
		st.activeTab = nil
		st.activeSubTab = nil
		st.contextualTarget = nil
	end

	function ctrl:SelectContext(kind: string, id: string): boolean
		if st.activeModal ~= nil then
			return false
		end
		st.contextualTarget = { kind = kind, id = id }
		return true
	end

	function ctrl:ClearContext()
		st.contextualTarget = nil
	end

	function ctrl:OpenModal(modalId: string, title: string, payload: any?)
		st.activeModal = { id = modalId, title = title, payload = payload }
	end

	function ctrl:CloseModal()
		st.activeModal = nil
	end

	-- Pending action debounce lock (§43): prevents duplicate clicks during in-flight Remote calls
	function ctrl:TryLockAction(actionKey: string): boolean
		if st.pendingActions[actionKey] then
			return false
		end
		st.pendingActions[actionKey] = true
		return true
	end

	function ctrl:UnlockAction(actionKey: string)
		st.pendingActions[actionKey] = nil
	end

	function ctrl:IsActionPending(actionKey: string): boolean
		return st.pendingActions[actionKey] == true
	end

	-- Dirty-snapshot skip (§44): prevents unnecessary UI rebuilds when snapshotVersion unchanged
	function ctrl:ShouldRenderSnapshot(snapshotVersion: number?): boolean
		local v = tonumber(snapshotVersion) or 0
		if v == st.lastRenderedVersion then
			return false
		end
		st.lastRenderedVersion = v
		return true
	end

	return ctrl
end

return ScreenStateController
