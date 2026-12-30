local ADDON_NAME, PRIVATE = ...
PRIVATE.ADDON = LibStub("AceAddon-3.0"):NewAddon(ADDON_NAME, "AceConsole-3.0", "AceEvent-3.0", "AceHook-3.0")

local ADDON = PRIVATE.ADDON
_G["ERF"] = ADDON

local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

local ipairs = ipairs
local next = next
local pairs = pairs
local print = print
local strconcat = strconcat
local twipe = table.wipe

local C_Timer = C_Timer
local CopyTable = CopyTable
local GetFramerate = GetFramerate
local InCombatLockdown = InCombatLockdown
local debugprofilestop = debugprofilestop

-- GLOBALS: CompactRaidFrameContainer, CompactRaidFrameManager, InterfaceOptionsFrame_OpenToCategory, LibStub

local Masque = LibStub("LibButtonFacade", true)
LibStub("LibSharedMedia-3.0"):Register("statusbar", "Blizzard Raid PowerBar", "Interface\\RaidFrame\\Raid-Bar-Resource-Fill")

ADDON.TITLE = "Custom Enhanced Raid Frames"

function ADDON:Print(...)
	print(strconcat("|cfffffd00[", ADDON_NAME, "]|r ", ...))
end

function ADDON:OnInitialize()
	self.UpdateHandler = CreateFrame("Frame")
	self.UpdateHandler:Hide()
	self.UpdateHandler:SetScript("OnUpdate", self.OnUpdate)

	self:SetupDB()

	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnEvent")
	self:RegisterEvent("PLAYER_ROLES_ASSIGNED", "OnEvent")
	self:RegisterEvent("GROUP_ROSTER_UPDATE", "OnEvent")
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnEvent")
	self:RegisterEvent("ADDON_LOADED", "OnEvent")

	self:HookRaidContainer()
	self:SecureHook("CompactUnitFrame_UpdateAll")
	self:SecureHook("CompactUnitFrame_UpdateAuras", function(...)
		ADDON.CompactUnitFrame_UpdateAuras(...)
	end)
	hooksecurefunc("CompactUnitFrame_UpdateRoleIcon", self.RestoreNameAnchor)
	hooksecurefunc("CompactUnitFrame_UpdateRoleGroupIcon", self.RestoreNameAnchor)
	hooksecurefunc("CompactUnitFrame_UpdateRaidTargetIcon", self.RestoreNameAnchor)
	hooksecurefunc("CompactUnitFrame_HideAllDispelDebuffs", self.RestoreNameAnchor)
	hooksecurefunc("CompactUnitFrame_UpdateStatusText", self.RestoreNameAnchor)

	self:RefreshProfileSettings()

	-- custom interface display
	self:SecureHook(self.dialog, "FeedGroup", function() self:CustomizeOptions() end)

	if CompactUnitFrameProfiles_ApplyProfile then
		self:SecureHook("CompactUnitFrameProfiles_ApplyProfile")
	else
		self:SecureHook("DefaultCompactUnitFrameSetup", "OnUnitFrameSetUp")
		self:SecureHook("DefaultCompactMiniFrameSetup", "OnUnitFrameSetUp")
	end

	self:RegisterChatCommand("erf", function(arg, ...)
		if arg == "reload" or arg == "rl" or arg == "кд" then
			self:CompactUnitFrameProfiles_ApplyProfile()
			self:CompactRaidFrameContainer_LayoutFrames()
			self:Print("Hard Reload")
			return
		end

		InterfaceOptionsFrame_OpenToCategory(ADDON.TITLE)
		InterfaceOptionsFrame_OpenToCategory(ADDON.TITLE)
	end)

	self:SafeRefresh()
	self:InitializeBars()
	self:SetupHidePlayerFrame()
end

function ADDON:HookRaidContainer()
	if self.containerHooked then return end
	local container = CompactRaidFrameContainer
	if container and container.LayoutFrames then
		self:SecureHook(container, "LayoutFrames", "CompactRaidFrameContainer_LayoutFrames")
	elseif CompactRaidFrameContainer_LayoutFrames then
		self:SecureHook("CompactRaidFrameContainer_LayoutFrames")
	else
		return
	end
	self.containerHooked = true
	self:UnregisterEvent("ADDON_LOADED")
end

function ADDON:ShouldHidePlayerUnit(unit)
	if not self.db or not unit or not UnitExists(unit) or not UnitIsUnit(unit, "player") then
		return false
	end
	if IsInRaid() then
		return self.db.profile.raid.frames.hidePlayer and not EditModeManagerFrame:AreRaidFramesForcedShown()
	elseif GetNumSubgroupMembers() > 0 then
		return self.db.profile.party.frames.hidePlayer and not EditModeManagerFrame:ArePartyFramesForcedShown()
	end
	return false
end

function ADDON:RemovePlayerFromGroup(frame)
	if InCombatLockdown() then
		self.hidePlayerPending = true
		return
	end
	local name = frame:GetName()
	local members = frame.memberUnitFrames
	local destination = 1
	for i = 1, MEMBERS_PER_RAID_GROUP do
		local button = members and members[i] or _G[name.."Member"..i]
		local unit = button and button.unit
		if unit and UnitIsUnit(unit, "player") then
			self.playerHidden = true
		else
			if destination ~= i then
				local target = members and members[destination] or _G[name.."Member"..destination]
				if target then CompactUnitFrame_SetUnit(target, unit) end
			end
			destination = destination + 1
		end
	end
	if destination > MEMBERS_PER_RAID_GROUP then return end
	for i = destination, MEMBERS_PER_RAID_GROUP do
		local button = members and members[i] or _G[name.."Member"..i]
		if button then CompactUnitFrame_SetUnit(button, nil) end
	end
	if frame.updateLayoutFunc then frame:updateLayoutFunc() end
end

function ADDON:RemovePlayerFromContainer(container)
	if not container or not container.flowFrames or not self:ShouldHidePlayerUnit("player") then return end
	if InCombatLockdown() then
		self.hidePlayerPending = true
		return
	end

	local removed
	for i = #container.flowFrames, 1, -1 do
		local frame = container.flowFrames[i]
		local unit = type(frame) == "table" and frame.frameType ~= "raidFake" and frame.unit
		if unit and (unit == "player" or unit:match("^raid%d+$")) and UnitIsUnit(unit, "player") then
			FlowContainer_RemoveObject(container, frame)
			if frame.unusedFunc then frame:unusedFunc() end
			CompactUnitFrame_SetUnit(frame, nil)
			removed = true
		end
	end
	if not removed then return end
	self.playerHidden = true
	if container.ReleaseAllReservedFrames then container:ReleaseAllReservedFrames() end

	if container.Layout then
		container:SetSize(3000, 3000)
		FlowContainer_DoLayout(container)
		container:Layout()
		if container.UpdateBorder then container:UpdateBorder() end
	else
		FlowContainer_DoLayout(container)
	end
end

function ADDON:AssignPartyUnits(frame)
	if frame and not IsInRaid() and self:ShouldHidePlayerUnit("player") then
		self:RemovePlayerFromGroup(frame)
	end
end

function ADDON:ApplyHidePlayer()
	if InCombatLockdown() then
		self.hidePlayerPending = true
		return
	end
	self.hidePlayerPending = nil

	local inRaid = IsInRaid()
	local hide = self:ShouldHidePlayerUnit("player")
	if not hide then
		if not self.playerHidden then return end
		self.playerHidden = nil
	end

	if inRaid then
		for i = 1, 8 do
			local group = _G["CompactRaidGroup"..i]
			if group then
				if hide then
					self:RemovePlayerFromGroup(group)
				else
					CompactRaidGroup_UpdateUnits(group)
				end
			end
		end
	elseif CompactPartyFrame then
		if hide then
			self:AssignPartyUnits(CompactPartyFrame)
		elseif CompactPartyFrame.RefreshMembers then
			CompactPartyFrame:RefreshMembers()
		end
	end

	if hide then
		self:RemovePlayerFromContainer(CompactRaidFrameContainer)
	elseif inRaid and CompactRaidFrameContainer and CompactRaidFrameContainer.TryUpdate then
		CompactRaidFrameContainer:TryUpdate()
	end
end

function ADDON:SetupHidePlayerFrame()
	hooksecurefunc("CompactRaidGroup_UpdateUnits", function(frame)
		if frame == CompactPartyFrame then
			ADDON:AssignPartyUnits(frame)
		elseif IsInRaid() and ADDON:ShouldHidePlayerUnit("player") then
			if InCombatLockdown() then
				ADDON.hidePlayerPending = true
			else
				ADDON:RemovePlayerFromGroup(frame)
			end
		end
	end)

	local function HookParty()
		if not CompactPartyFrame or ADDON.partyHooked == CompactPartyFrame then return end
		ADDON.partyHooked = CompactPartyFrame
		hooksecurefunc(CompactPartyFrame, "RefreshMembers", function(frame)
			ADDON:AssignPartyUnits(frame)
		end)
		ADDON:AssignPartyUnits(CompactPartyFrame)
	end
	if CompactPartyFrame_Generate then hooksecurefunc("CompactPartyFrame_Generate", HookParty) end
	HookParty()
end

function ADDON:SetupDB()
	self.db = LibStub("AceDB-3.0"):New("ERFDB", self:Defaults())
	self.profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)

	local LibDualSpec = LibStub("LibDualSpec-1.0")
	LibDualSpec:EnhanceDatabase(self.db, ADDON_NAME)
	LibDualSpec:EnhanceOptions(self.profiles, self.db)

	self.config = LibStub("AceConfigRegistry-3.0")
	self.config:RegisterOptionsTable("ERF",					self:SetupOptions())
	self.config:RegisterOptionsTable("ERF Import Export",	self:CreateProfileOptions())
	self.config:RegisterOptionsTable("ERF Profiles",		self.profiles)

	self.dialog = LibStub("AceConfigDialog-3.0")
	self.dialog.general		= self.dialog:AddToBlizOptions("ERF",				ADDON.TITLE)
	self.dialog.import		= self.dialog:AddToBlizOptions("ERF Import Export",	L["Import/Export"],		ADDON.TITLE)
	self.dialog.profiles	= self.dialog:AddToBlizOptions("ERF Profiles",		L["Profiles"],			ADDON.TITLE)

	self:SecureHookScript(self.dialog.general, "OnShow", "OnOptionShow")
	self:SecureHookScript(self.dialog.general, "OnHide", "OnOptionHide")

	self.db.RegisterCallback(self, "OnProfileChanged", "OnProfileUpdated")
	self.db.RegisterCallback(self, "OnProfileCopied", "OnProfileUpdated")
	self.db.RegisterCallback(self, "OnProfileReset", "OnProfileUpdated")

	self:SetInternalVariables()
end

function ADDON:SetInternalVariables()
	self:GetRaidProfileSettings()

	self.virtual = {
		groupType = "raid",
	}

	self.processedFrames = {}

	self.glowingFrames = {
		auraGlow = {
			buffFrames = {},
			debuffFrames = {},
		},
		frameGlow = {
			buffFrames = {},
			debuffFrames = {},
		},
	}

	-- coroutine
	self.FRAMETIME_TARGET = 1 / 55
	self.FRAMETIME_AVAILABLE = 8
	self.FRAMETIME_RESERVE = 8
	self.COROUTINE_TIMESTAMP = 0

	-- throttling refreshes
	self.reloadSettingsCooldown = nil
	self.reloadSettingsThrottle = 0.1
	self.refreshQueue = {}

	self.Masque = Masque and {} or nil

	if self.Masque then
		self.Masque.buffFrames = Masque:Group(ADDON.TITLE, "Buff Auras")
		self.Masque.debuffFrames = Masque:Group(ADDON.TITLE, "Debuff Auras")

		local ButtonFacade = LibStub("AceAddon-3.0"):GetAddon("ButtonFacade", true)
		if ButtonFacade and ButtonFacade.GuiUpdate then
			ButtonFacade:GuiUpdate() -- force update ButtonFacade addon list
		end
	end
end

function ADDON:OnEvent(event)
	if event == "ADDON_LOADED" then
		self:HookRaidContainer()
		return
	end
	if InCombatLockdown() then
		self.deferred = true
		self.hidePlayerPending = true
		return
	end
	if event == "PLAYER_REGEN_ENABLED" and not self.deferred and not self.hidePlayerPending then
		return
	end
	local refresh = self.deferred or event == "PLAYER_ENTERING_WORLD" or self.GetGroupType() ~= self.currentGroup
	self.deferred = nil
	if refresh then
		self:GetRaidProfileSettings()
		self:RefreshProfileSettings()
	end
	self:ApplyHidePlayer()
	self:SafeRefresh()
	self:CustomizeOptions()
	if refresh then self.HealPredictionUpdateAll() end
end

function ADDON.DeferLayout()
	if InCombatLockdown() then
		ADDON.deferred = true
		return true
	end
end

function ADDON:RefreshProfileSettings()
	if ADDON.DeferLayout() then return end
	local groupType = self.GetGroupType()

	twipe(self.processedFrames)

	self.PowerBar_Revert()

	self.currentGroup = groupType

	local db = self.db.profile[self.currentGroup].nameAndIcons

	if db.name.enabled and not self:IsHooked("CompactUnitFrame_UpdateName") then
		self:SecureHook("CompactUnitFrame_UpdateName", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateName(frame, self.GetGroupType())
		end)
	elseif not db.name.enabled and self:IsHooked("CompactUnitFrame_UpdateName") then
		self:Unhook("CompactUnitFrame_UpdateName")
	end

	if db.statusText.enabled and not self:IsHooked("CompactUnitFrame_UpdateStatusText") then
		self:SecureHook("CompactUnitFrame_UpdateStatusText", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateStatusText(frame, self.GetGroupType())
		end)
	elseif not db.statusText.enabled and self:IsHooked("CompactUnitFrame_UpdateStatusText") then
		self:Unhook("CompactUnitFrame_UpdateStatusText")
	end

	if db.raidTargetIcon.enabled and not self:IsHooked("CompactUnitFrame_UpdateRaidTargetIcon") then
		self:SecureHook("CompactUnitFrame_UpdateRaidTargetIcon", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateRaidTargetIcon(frame, self.GetGroupType())
		end)
	elseif not db.raidTargetIcon.enabled and self:IsHooked("CompactUnitFrame_UpdateRaidTargetIcon") then
		self:Unhook("CompactUnitFrame_UpdateRaidTargetIcon")
	end

	if db.roleGroupIcon.enabled and not self:IsHooked("CompactUnitFrame_UpdateRoleGroupIcon") then
		self:SecureHook("CompactUnitFrame_UpdateRoleGroupIcon", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateRoleGroupIcon(frame, self.GetGroupType())
		end)
	elseif not db.roleGroupIcon.enabled and self:IsHooked("CompactUnitFrame_UpdateRoleGroupIcon") then
		self:Unhook("CompactUnitFrame_UpdateRoleGroupIcon")
	end

	local onlyHealerPowerBars = self:ShowResourceOnlyForHealers(groupType)
	if (db.roleIcon.enabled or onlyHealerPowerBars) and not self:IsHooked("CompactUnitFrame_UpdateRoleIcon") then
		self:SecureHook("CompactUnitFrame_UpdateRoleIcon", function(frame)
			if not ADDON.IsFrameOk(frame) or not frame.unit then return end
			local groupType = self.GetGroupType()
			self.RoleIcon_Update(frame, groupType)
			self.PowerBar_Update(frame, groupType)
		end)
	elseif (not db.roleIcon.enabled and not onlyHealerPowerBars) and self:IsHooked("CompactUnitFrame_UpdateRoleIcon") then
		self:Unhook("CompactUnitFrame_UpdateRoleIcon")
	end

	if db.readyCheckIcon.enabled and not self:IsHooked("CompactUnitFrame_UpdateReadyCheck") then
		self:SecureHook("CompactUnitFrame_UpdateReadyCheck", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateReadyCheck(frame, self.GetGroupType())
		end)
		self:SecureHook("CompactUnitFrame_FinishReadyCheck", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.ReadyCheckIcon_Finish(frame, self.GetGroupType())
		end)
	elseif not db.readyCheckIcon.enabled and self:IsHooked("CompactUnitFrame_UpdateReadyCheck") then
		self:Unhook("CompactUnitFrame_UpdateReadyCheck")
		self:Unhook("CompactUnitFrame_FinishReadyCheck")
	end

	if db.centerStatusIcon.enabled and not self:IsHooked("CompactUnitFrame_UpdateCenterStatusIcon") then
		self:SecureHook("CompactUnitFrame_UpdateCenterStatusIcon", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateCenterStatusIcon(frame, self.GetGroupType())
		end)
	elseif not db.centerStatusIcon.enabled and self:IsHooked("CompactUnitFrame_UpdateCenterStatusIcon") then
		self:Unhook("CompactUnitFrame_UpdateCenterStatusIcon")
	end

	if self.db.profile[self.currentGroup].frames.colorEnabled and not self:IsHooked("CompactUnitFrame_UpdateHealthColor") then
		self:SecureHook("CompactUnitFrame_UpdateHealthColor", function(frame)
			if not ADDON.IsFrameOk(frame) then return end
			self.CompactUnitFrame_UpdateHealthColor(frame, self.GetGroupType())
		end)
	elseif not self.db.profile[self.currentGroup].frames.colorEnabled and self:IsHooked("CompactUnitFrame_UpdateHealthColor") then
		self:Unhook("CompactUnitFrame_UpdateHealthColor")
	end

	self.Name_Revert()
	self.StatusText_Revert()
	self.RoleIcon_Revert()
	self.ReadyCheckIcon_Revert()
	self.CenterStatusIcon_Revert()
	self.HealthBar_Revert()
	self.RaidTargetIcon_Revert()
	self.RoleGroupIcon_Revert()
end

-- Profiles
function ADDON:CompactUnitFrameProfiles_ApplyProfile(profile)
	if ADDON.DeferLayout() then return end
	self:GetRaidProfileSettings(profile)

	if self.Masque then
		self.Masque.buffFrames = self.Masque.buffFrames or Masque:Group(ADDON.TITLE, "Buff Auras")
		self.Masque.debuffFrames = self.Masque.debuffFrames or Masque:Group(ADDON.TITLE, "Debuff Auras")

		local ButtonFacade = LibStub("AceAddon-3.0"):GetAddon("ButtonFacade", true)
		if ButtonFacade and ButtonFacade.GuiUpdate then
			ButtonFacade:GuiUpdate() -- force update ButtonFacade addon list
		end
	end

	if not self.reloadSettingsCooldown then
		self.reloadSettingsCooldown = self.reloadSettingsThrottle
		self.UpdateHandler:Show()
		ADDON.ReloadSetting()
	else
		self.reloadSettingsQueued = true
	end
end

function ADDON.ReloadSetting()
	ADDON:RefreshProfileSettings()
	ADDON:SafeRefresh()
end

function ADDON:OnProfileUpdated()
	if InCombatLockdown() then
		self.deferred = true
		self.hidePlayerPending = true
		return
	end
	self:GetRaidProfileSettings()
	self.ReloadSetting()
	self:ApplyHidePlayer()
	self.HealPredictionUpdateAll()
end

function ADDON:OnUnitFrameSetUp(frame)
	if self.SkipFrame(frame) then return end
	if ADDON.DeferLayout() then return end
	self:GetRaidProfileSettings()

	local name = frame:GetName()
	if name then
		self.processedFrames[name] = nil
	end
end

function ADDON:GetRaidProfileSettings()
	self.ResetComponentScale()
	local setup = DefaultCompactUnitFrameSetupOptions
	local index = self.GetUnitFrameSystemIndex(self.GetGroupType())
	self.displayBorder = EditModeManagerFrame:ShouldRaidFrameDisplayBorder(index)
	self.displayPowerBar = setup.displayPowerBar
	self.displayOnlyHealerPowerBars = setup.displayOnlyHealerPowerBars
	self.useClassColors = DefaultCompactUnitFrameOptions.useClassColors
end


-- Config
function ADDON:ConfigOptionsOpen()
	local tabsP = self.dialog.general.obj.children and self.dialog.general.obj.children[2]

	if tabsP and tabsP.SelectTab then
		tabsP:SelectTab(ADDON.GetGroupType())
	end

	if not self.optionsTicker and C_Timer and C_Timer.NewTicker then
		self.optionsTicker = C_Timer.NewTicker(5, function() self:CustomizeOptions() end)
	end
end

function ADDON:OnOptionShow()
	self.isOptionsShown = true
	self:ConfigOptionsOpen()
end

function ADDON:OnOptionHide()
	self.isOptionsShown = nil
	if self.optionsTicker then
		self.optionsTicker:Cancel()
		self.optionsTicker = nil
	end
	self:HideVirtual()
end

function ADDON:CustomizeOptions()
	if not self.isOptionsShown then return end

	local virtualFramesButton = self.dialog.general.obj.children and self.dialog.general.obj.children[1]

	if virtualFramesButton then
		virtualFramesButton:ClearAllPoints()
		virtualFramesButton:SetPoint("TOPRIGHT", self.dialog.general.obj.label:GetParent(), "TOPRIGHT", -10, -15)
	end

	local groupTypelabel = self.dialog.general.obj.children
		and self.dialog.general.obj.children[2]
		and self.dialog.general.obj.children[2].children
		and self.dialog.general.obj.children[2].children[1]
		and self.dialog.general.obj.children[2].children[1].label

	if groupTypelabel then
		groupTypelabel:SetText(L["You are in |cFFC80000<text>|r"]:gsub("<text>", ADDON.GetGroupType() == "raid" and L["Raid_decl2"] or L["Party_decl2"]))
	end
end

function ADDON.OnUpdate(self, elapsed)
	if ADDON.reloadSettingsCooldown then
		ADDON.reloadSettingsCooldown = ADDON.reloadSettingsCooldown - elapsed

		if ADDON.reloadSettingsCooldown <= 0 then
			ADDON.reloadSettingsCooldown = nil
			if ADDON.reloadSettingsQueued then
				ADDON.reloadSettingsQueued = nil
				ADDON.ReloadSetting()
			end
		end
	end
	ADDON.ResumeFrames(self, elapsed)
end

function ADDON.ResumeFrames(self, elapsed)
	if ADDON.COROUTINE then
		if InCombatLockdown() then
			ADDON.deferred = true
			ADDON.COROUTINE = nil
			twipe(ADDON.refreshQueue)
			if not ADDON.reloadSettingsCooldown then self:Hide() end
			return
		end
		local frametimeStep = ADDON.FRAMETIME_TARGET - elapsed

		if frametimeStep ~= 0 then
			frametimeStep = frametimeStep * 1000
			ADDON.FRAMETIME_AVAILABLE = math.max(1, math.min(8, ADDON.FRAMETIME_AVAILABLE + frametimeStep))
		end

		ADDON.COROUTINE_TIMESTAMP = debugprofilestop()

		local isInCombatLockDown = InCombatLockdown()
		local groupType = ADDON.GetGroupType()
		local status, err = coroutine.resume(ADDON.COROUTINE, groupType, isInCombatLockDown)

		if not status then
			ADDON.COROUTINE = nil
			if not ADDON.reloadSettingsCooldown then self:Hide() end
			geterrorhandler()(err)
		elseif coroutine.status(ADDON.COROUTINE) == "dead" then
			ADDON.COROUTINE = nil
			if not ADDON.reloadSettingsCooldown then self:Hide() end
		end
	elseif not ADDON.reloadSettingsCooldown then
		self:Hide()
	end
end

function ADDON.RefrashCoroutine(groupType, isInCombatLockdown)
	local frame, fType = next(ADDON.refreshQueue)
	while frame do
		if fType == "frame" then
			ADDON:LayoutFrame(frame, groupType, isInCombatLockdown)
			if ADDON.IsFrameOk(frame) then ADDON.MasqueSupport(frame) end
		elseif fType == "group" then
			ADDON:LayoutGroup(frame, groupType, isInCombatLockdown)
		end

		if (debugprofilestop() - ADDON.COROUTINE_TIMESTAMP) > ADDON.FRAMETIME_AVAILABLE then
			groupType, isInCombatLockdown = coroutine.yield()
		end

		frame, fType = next(ADDON.refreshQueue)
	end
end

function ADDON:RefreshConfig(virtualGroupType)
	if ADDON.DeferLayout() then return end
	local groupType = self.GetGroupType()

	if self.virtual.shown then
		self:ShowVirtual(virtualGroupType)
	end

	twipe(self.refreshQueue)
	for group in self.IterateCompactGroups(groupType) do
		self.refreshQueue[group] = "group"
	end

	for frame in self.IterateCompactFrames(groupType) do
		self.refreshQueue[frame] = "frame"
	end

	self:CoroutineUpdateFrames()
end

function ADDON:CoroutineUpdateFrames()
	if ADDON.DeferLayout() then return end
	if not self.COROUTINE and next(self.refreshQueue) then
		self.COROUTINE = coroutine.create(self.RefrashCoroutine)

		local framerate = math.max(1, GetFramerate())
		self.FRAMETIME_TARGET = framerate > 63 and (1 / 60) or (1 / 55)
		self.FRAMETIME_AVAILABLE = math.max(1, math.min(8, 1000 / framerate - self.FRAMETIME_RESERVE))
		self.UpdateHandler:Show()
		self.ResumeFrames(self.UpdateHandler, self.FRAMETIME_TARGET)
		return self.COROUTINE ~= nil
	end
end

function ADDON:SafeRefresh(virtualGroupType)
	ADDON:RefreshConfig(virtualGroupType)
end

-- Settings
function ADDON:Defaults()
	return CopyTable(PRIVATE.DEFAULTS)
end

function ADDON:RestoreDefaults(groupType, frameType, subType)
	if InCombatLockdown() then
		self:Print(L["Can not refresh settings while in combat"])
		return
	end

	local defaults_settings = subType and self:Defaults()["profile"][groupType][frameType][subType] or self:Defaults()["profile"][groupType][frameType]

	for k, v in pairs(defaults_settings) do
		if subType then
			self.db.profile[groupType][frameType][subType][k] = v
		else
			self.db.profile[groupType][frameType][k] = v
		end
	end

	self.ReloadSetting()
end

function ADDON:CopySettings(dbFrom, dbTo)
	if InCombatLockdown() then
		self:Print(L["Can not refresh settings while in combat"])
		return
	end

	for k, v in pairs(dbFrom) do
		if dbTo[k] ~= nil then
			dbTo[k] = type(v) == "table" and CopyTable(v) or v
		end
	end

	self.ReloadSetting()
end

function ADDON:RestoreDefaultsByTable(groupType, frameType, subType, vars)
	if InCombatLockdown() then
		self:Print(L["Can not refresh settings while in combat"])
		return
	end

	local defaults_settings = subType and self:Defaults()["profile"][groupType][frameType][subType] or self:Defaults()["profile"][groupType][frameType]

	for _, v in ipairs(vars) do
		self.db.profile[groupType][frameType][v] = defaults_settings[v]
	end

	self.ReloadSetting()
end

function ADDON:CopySettingsByTable(dbFrom, dbTo, vars)
	if InCombatLockdown() then
		self:Print(L["Can not refresh settings while in combat"])
		return
	end

	for _, v in ipairs(vars) do
		if dbFrom[v] ~= nil then
			dbTo[v] = type(dbFrom[v]) == "table" and CopyTable(dbFrom[v]) or dbFrom[v]
		end
	end

	self.ReloadSetting()
end