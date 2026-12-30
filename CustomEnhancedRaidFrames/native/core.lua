local ADDON_NAME, PRIVATE = ...
local ADDON = PRIVATE.ADDON

local SharedMedia = LibStub("LibSharedMedia-3.0")

local InCombatLockdown = InCombatLockdown
local UnitExists = UnitExists

local strfind = string.find

-- GLOBALS: CompactRaidGroup_UpdateLayout

function ADDON:CompactUnitFrame_UpdateAll(frame)
	if self.SkipFrame(frame) or self.IsMiniFrame(frame) then return end
	if ADDON.DeferLayout() then return end

	local groupType = ADDON.GetGroupType()
	if groupType ~= self.currentGroup then
		self:RefreshProfileSettings()
	end

	local name = frame:GetName()
	if not name then return end
	if not frame.displayedUnit or not UnitExists(frame.displayedUnit) then return end

	if groupType ~= self.processedFrames[name] then
		local inCombat = InCombatLockdown()
		self:LayoutFrame(frame, groupType, inCombat)
	end
end

function ADDON:CompactRaidFrameContainer_LayoutFrames()
	local groupType = ADDON.GetGroupType()
	local inCombat = InCombatLockdown()
	if inCombat then
		self.deferred = true
		self.hidePlayerPending = true
		return
	end
	for group in self.IterateCompactGroups(groupType) do
		self:LayoutGroup(group, groupType, inCombat)
	end

	if CompactPartyFrame then
		self:AssignPartyUnits(CompactPartyFrame)
	end
	self:RemovePlayerFromContainer(CompactRaidFrameContainer)
end

local originalTitleHeight = {}
function ADDON:LayoutGroup(frame, groupType, isInCombatLockDown)
	self.refreshQueue[frame] = nil
	if isInCombatLockDown or InCombatLockdown() then
		self.deferred = true
		return
	end
	if not frame.title then return end
	if self.db.profile[groupType].frames.hideGroupTitles then
		if not originalTitleHeight[frame] then
			originalTitleHeight[frame] = frame.title:GetHeight()
		end
		frame.title:Hide()
		frame.title:SetHeight(0)
	else
		if originalTitleHeight[frame] then
			frame.title:SetHeight(originalTitleHeight[frame])
			originalTitleHeight[frame] = nil
		end
		frame.title:Show()
	end

	if frame.updateLayoutFunc then
		frame:updateLayoutFunc()
	elseif CompactRaidGroup_UpdateLayout then
		CompactRaidGroup_UpdateLayout(frame)
	end
end

function ADDON:LayoutFrame(frame, groupType, isInCombatLockDown)
	self.refreshQueue[frame] = nil
	if isInCombatLockDown or InCombatLockdown() then
		self.deferred = true
		return
	end
	if not self.IsFrameOk(frame) then return end
	self:AddSubFrames(frame, groupType)
	self.processedFrames[frame:GetName()] = groupType
	local db = self.db.profile[groupType]

	do
		local texture = SharedMedia:Fetch("statusbar", db.frames.texture)
		frame.healthBar:SetStatusBarTexture(texture, "BORDER")

		if frame.powerBar then
			frame.powerBar:SetStatusBarTexture(SharedMedia:Fetch("statusbar", db.frames.powerBarTexture), "BORDER")
			frame.powerBar:SetAlpha(db.frames.alpha)
			self.PowerBar_Setup(frame, groupType, true)
		end

		frame.background:SetAlpha(db.frames.backgoundAlpha)
		frame.healthBar:SetAlpha(db.frames.alpha)
		frame.healthBar.background:SetAlpha(db.frames.backgoundAlpha)
	end

	self:SetUpSubFramesPositionsAndSize(frame, "buffFrames", groupType)
	self:SetUpSubFramesPositionsAndSize(frame, "debuffFrames", groupType)
	self:SetUpSubFramesPositionsAndSize(frame, "dispelDebuffFrames", groupType)

	if db.nameAndIcons.name.enabled then
		self.Name_Setup(frame, groupType)
	end

	if db.nameAndIcons.statusText.enabled then
		self.StatusText_Setup(frame, groupType)
	end

	if db.nameAndIcons.raidTargetIcon.enabled then
		self.RaidTargetIcon_Setup(frame, groupType)
	end

	if db.nameAndIcons.roleGroupIcon.enabled then
		self.RoleGroupIcon_Setup(frame, groupType)
	end

	if db.nameAndIcons.roleIcon.enabled then
		self.RoleIcon_Setup(frame, groupType)
	end

	if db.nameAndIcons.readyCheckIcon.enabled then
		self.ReadyCheckIcon_Setup(frame, groupType)
	end

	if db.nameAndIcons.centerStatusIcon.enabled then
		self.CenterStatusIcon_Setup(frame, groupType)
	end

	if db.frames.colorEnabled then
		self.HealthBar_Setup(frame, groupType)
	end

	self.CompactUnitFrame_UpdateAuras(frame)
end