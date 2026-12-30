local ADDON_NAME, PRIVATE = ...
local ADDON = PRIVATE.ADDON

local GetUnitAuras = C_UnitAuras.GetUnitAuras
local blocked = CompactUnitFrame_IsAuraInstanceIDBlocked
local blacklist = CUF_SPELL_VISIBILITY_BLACKLIST or {}
local dispellable = AuraUtil.DispellableDebuffTypes
local empty = {}

local function Allowed(frame, aura, key)
	if not aura.spellId or blacklist[aura.spellId] or blocked(frame, aura.auraInstanceID) then return false end
	return ADDON:FilterAuras(aura.name, aura.dispelName, aura.spellId, key)
end

local function ShouldDisplay(aura)
	if ADDON:AdditionalAura(aura.name, aura.dispelName, aura.spellId, aura.sourceUnit) then
		return true
	end
	if aura.isHelpful then
		return not aura.shouldConsolidate and AuraUtil.ShouldDisplayBuff(aura.sourceUnit, aura.spellId, aura.canApplyAura)
	end
	return AuraUtil.ShouldDisplayDebuff(aura.sourceUnit, aura.spellId)
end

local function UpdateGlow(button, aura, key, selected)
	local db = ADDON.db.profile.glows
	local iconGlow = db.auraGlow[key]
	local frameGlow = db.frameGlow[key]
	if not iconGlow.enabled and not frameGlow.enabled then
		ADDON.StopGlow(button, iconGlow, key, "auraGlow")
		return selected
	end

	local name = ADDON.SanitazeString(aura.name)
	local kind = aura.dispelName and aura.dispelName:lower() or "physical"
	local spell = tostring(aura.spellId)
	if iconGlow.enabled and ADDON:TrackAuras(name, kind, spell, iconGlow.tracking) then
		local color = iconGlow.useDefaultsColors and db.auraGlow.defaultColors[kind]
		ADDON.StartGlow(button, iconGlow, color, key, "auraGlow")
	else
		ADDON.StopGlow(button, iconGlow, key, "auraGlow")
	end
	if not selected and frameGlow.enabled and ADDON:TrackAuras(name, kind, spell, frameGlow.tracking) then
		selected = kind
	end
	return selected
end

local function UpdateFrameGlow(frame, buff, debuff)
	local db = ADDON.db.profile.glows.frameGlow
	local key = buff and "buffFrames" or debuff and "debuffFrames"
	if key ~= "buffFrames" then
		ADDON.StopGlow(frame, db.buffFrames, "buffFrames", "frameGlow")
	end
	if key ~= "debuffFrames" then
		ADDON.StopGlow(frame, db.debuffFrames, "debuffFrames", "frameGlow")
	end
	if key then
		local color = db[key].useDefaultsColors and db.defaultColors[buff or debuff]
		ADDON.StartGlow(frame, db[key], color, key, "frameGlow")
	end
end

local function HideUnused(buttons, used, key)
	local glow = ADDON.db.profile.glows.auraGlow[key]
	for i = used + 1, #buttons do
		local button = buttons[i]
		button:Hide()
		button.auraInstanceID = nil
		if glow then ADDON.StopGlow(button, glow, key, "auraGlow") end
	end
end

local function UpdateMasque(button, key, size)
	if not ADDON.Masque or not ADDON.db.profile.Masque then return end
	if ADDON.DeferLayout() then return end
	SetParentFrameLevel(button, 4)
	if size and button.erfMasqueSize ~= size then
		button.erfMasqueSize = size
		ADDON.Masque[key]:RemoveButton(button, true)
		ADDON.Masque[key]:AddButton(button)
	end
end

local function ShowDebuff(button, aura, size, big)
	button.baseSize = button.baseSize or size
	button.maxHeight = button.maxHeight or size
	CompactUnitFrame_UtilSetDebuff(button, aura)
	button.isBossAura = big
	button.isBossBuff = big and aura.isHelpful
	button:SetSize(size, size)
	local skinned = ADDON.Masque and ADDON.db.profile.Masque
	button.border:SetShown(not skinned)
	UpdateMasque(button, "debuffFrames", size)
end

function ADDON.CompactUnitFrame_UpdateAuras(frame)
	if ADDON.SkipFrame(frame) or ADDON.IsMiniFrame(frame) then return end

	local groupType = ADDON.GetGroupType()
	local db = ADDON.db.profile[groupType]
	local buffs = ADDON.GetAuraFrames(frame, "buffFrames") or empty
	local debuffs = ADDON.GetAuraFrames(frame, "debuffFrames") or empty
	local dispels = ADDON.GetAuraFrames(frame, "dispelDebuffFrames") or empty
	local unit, options = frame.displayedUnit, frame.optionTable
	local available = unit and UnitExists(unit)
	local maxBuffs = available and options.displayBuffs and math.min(db.buffFrames.num, #buffs) or 0
	local maxDebuffs = available and options.displayDebuffs and math.min(db.debuffFrames.num, #debuffs) or 0
	local maxDispels = available and options.displayDispelDebuffs and math.min(db.dispelDebuffFrames.num, #dispels) or 0
	local onlyDispel = options.displayOnlyDispellableDebuffs
	local big = db.debuffFrames.showBigDebuffs
	local buffCount, debuffCount, dispelCount = 0, 0, 0
	local buffGlow, debuffGlow
	local bosses, priority, normal = {}, {}, {}

	if maxDebuffs > 0 then
		for _, aura in ipairs(GetUnitAuras(unit, "HARMFUL")) do
			if Allowed(frame, aura, "debuffFrames") then
				if big and aura.isBossAura then
					bosses[#bosses + 1] = aura
				elseif AuraUtil.IsPriorityDebuff(aura.spellId) then
					priority[#priority + 1] = aura
				elseif not onlyDispel and ShouldDisplay(aura) then
					normal[#normal + 1] = aura
				end
			end
		end
	end

	if maxBuffs > 0 or big and maxDebuffs > 0 then
		local helpful = GetUnitAuras(unit, "HELPFUL")
		table.sort(helpful, AuraUtil.DefaultAuraCompare)
		for _, aura in ipairs(helpful) do
			if big and aura.isBossAura then
				if maxDebuffs > 0 and Allowed(frame, aura, "debuffFrames") then
					bosses[#bosses + 1] = aura
				end
			elseif buffCount < maxBuffs and Allowed(frame, aura, "buffFrames") and ShouldDisplay(aura) then
				buffCount = buffCount + 1
				local button = buffs[buffCount]
				CompactUnitFrame_UtilSetBuff(button, aura)
				UpdateMasque(button, "buffFrames")
				buffGlow = UpdateGlow(button, aura, "buffFrames", buffGlow)
			end
		end
	end

	if maxDispels > 0 or onlyDispel and maxDebuffs > 0 then
		local seen = {}
		for _, aura in ipairs(GetUnitAuras(unit, "HARMFUL|RAID")) do
			if onlyDispel and maxDebuffs > 0 and not (big and aura.isBossAura)
				and not AuraUtil.IsPriorityDebuff(aura.spellId) and Allowed(frame, aura, "debuffFrames") and ShouldDisplay(aura) then
				normal[#normal + 1] = aura
			end
			local kind = aura.dispelName
			if dispelCount < maxDispels and dispellable[kind] and not seen[kind] and Allowed(frame, aura, "dispelDebuffFrames") then
				seen[kind] = true
				dispelCount = dispelCount + 1
				CompactUnitFrame_UtilSetDispelDebuff(dispels[dispelCount], aura)
			end
		end
	end

	local scale = ADDON.ComponentScale(groupType)
	local settings = db.debuffFrames
	for _, list in ipairs({bosses, priority, normal}) do
		for _, aura in ipairs(list) do
			if debuffCount + 1 > maxDebuffs then break end
			debuffCount = debuffCount + 1
			local button = debuffs[debuffCount]
			local isBig = list == bosses
			local size = isBig and settings.bigDebuffSize or settings.size
			ShowDebuff(button, aura, size * scale, isBig)
			debuffGlow = UpdateGlow(button, aura, "debuffFrames", debuffGlow)
			if isBig and not settings.smartAnchoring then
				maxDebuffs = maxDebuffs - math.max(0, size / math.max(settings.size, 1) - 1)
			end
		end
	end

	HideUnused(buffs, buffCount, "buffFrames")
	HideUnused(debuffs, debuffCount, "debuffFrames")
	HideUnused(dispels, dispelCount, "dispelDebuffFrames")
	if debuffCount > 0 and big and settings.smartAnchoring then
		ADDON:SmartAnchoring(frame, groupType)
	end
	UpdateFrameGlow(frame, buffGlow, debuffGlow)
end
