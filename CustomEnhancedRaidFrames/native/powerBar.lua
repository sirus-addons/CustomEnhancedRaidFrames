local ADDON_NAME, PRIVATE = ...
local ADDON = PRIVATE.ADDON


function ADDON.PowerBar_Setup(frame, groupType, refresh)
	if ADDON.DeferLayout() then return end
	if not frame.powerBar or not ADDON.IsFrameOk(frame) then return end
	local db = ADDON.db.profile[groupType].frames

	local show = ADDON.displayPowerBar and (not ADDON:ShowResourceOnlyForHealers(groupType) or UnitGroupRolesAssigned(frame.unit) == "HEALER")
	if show then
		frame.powerBar:SetPoint("TOPLEFT", frame.healthBar, "BOTTOMLEFT", 0, ADDON.displayBorder and -2 or 0)
		frame.powerBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
		frame.powerBar:Show()
		frame.healthBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, db.powerBarHeight + 1)

		if ADDON.displayBorder then
			frame.horizDivider:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 1 + db.powerBarHeight)
			frame.horizDivider:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 1 + db.powerBarHeight)
			frame.horizDivider:Show()
		else
			frame.horizDivider:Hide()
		end
	else
		frame.powerBar:Hide()
		frame.healthBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)

		frame.horizDivider:Hide()
	end

	if not refresh then
		ADDON:SetUpMainSubFramePosition(frame, "buffFrames", groupType)

		if ADDON.db.profile[groupType].debuffFrames.smartAnchoring and ADDON.db.profile[groupType].debuffFrames.showBigDebuffs then
			ADDON:SmartAnchoring(frame, groupType)
		else
			ADDON:SetUpMainSubFramePosition(frame, "debuffFrames", groupType)
		end

		ADDON:SetUpMainSubFramePosition(frame, "dispelDebuffFrames", groupType)
	end
end

function ADDON.PowerBar_Update(frame, groupType)
	ADDON.PowerBar_Setup(frame, groupType)
end

function ADDON.PowerBar_Revert()
	if ADDON.DeferLayout() then return end
	local groupType = ADDON.GetGroupType()
	for frame in ADDON.IterateCompactFrames(groupType) do
		ADDON.PowerBar_Setup(frame, groupType, true)
	end
end
