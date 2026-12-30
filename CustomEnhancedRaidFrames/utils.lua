local ADDON_NAME, PRIVATE = ...
local ADDON = PRIVATE.ADDON
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

local LCG = LibStub("LibCustomGlow-1.0")

local _G = _G
local ipairs = ipairs
local pairs = pairs
local select = select
local tostring = tostring
local min = math.min
local tremove = table.remove
local twipe = table.wipe
local strfind, strformat, strgmatch, strgsub, strlower, strmatch, strtrim = string.find, string.format, string.gmatch, string.gsub, string.lower, string.match, string.trim

local CreateFrame = CreateFrame
local GetRaidRosterInfo = GetRaidRosterInfo
local UnitClass = UnitClass
local UnitExists = UnitExists
local UnitGroupRolesAssigned = UnitGroupRolesAssigned
local UnitHasVehicleUI = UnitHasVehicleUI
local UnitInRaid = UnitInRaid
local UnitInVehicle = UnitInVehicle

local RAID_CLASS_COLORS = RAID_CLASS_COLORS

-- GLOBALS: CompactUnitFrame_IsPvpFrame, DefaultCompactMiniFrameOptions, DefaultCompactUnitFrameSetupOptions, LibStub, UIParent

local subFrameTypes = {"debuffFrames", "buffFrames", "dispelDebuffFrames"}

ADDON.NATIVE_UNIT_FRAME_HEIGHT = 36
ADDON.NATIVE_UNIT_FRAME_WIDTH = 72
ADDON.CUF_AURA_BOTTOM_OFFSET = 2

ADDON.debuffsColors = {
	magic = {0.2, 0.6, 1.0, 1},
	curse = {0.6, 0.0, 1.0, 1},
	disease = {0.6, 0.4, 0.0, 1},
	poison = {0.0, 0.6, 0.0, 1},
	physical = {1, 1, 1, 1}
}

ADDON.mirrorPositions = {
	["LEFT"] = {"BOTTOMRIGHT", "BOTTOMLEFT"},
	["BOTTOM"] = {"TOPLEFT", "BOTTOMLEFT"},
	["RIGHT"] = {"BOTTOMLEFT", "BOTTOMRIGHT"},
	["TOP"] = {"BOTTOMLEFT", "TOPLEFT"},
}

ADDON.smartAnchoring = {
	["BOTTOM"] = {"LEFT", "RIGHT"},
	["TOP"] = {"LEFT", "RIGHT"},
	["RIGHT"] = {"BOTTOM", "TOP"},
	["LEFT"] = {"BOTTOM", "TOP"},
}

ADDON.smartAnchoringRowsPositions = {
	["LEFT"] = {
		["BOTTOM"] = {"TOPRIGHT", "TOPLEFT"},
		["TOP"] = {"BOTTOMRIGHT", "BOTTOMLEFT"},
	},
	["BOTTOM"] = {
		["LEFT"] = {"TOPRIGHT", "BOTTOMRIGHT"},
		["RIGHT"] = {"TOPLEFT", "BOTTOMLEFT"},
	},
	["RIGHT"] = {
		["BOTTOM"] = {"TOPLEFT", "TOPRIGHT"},
		["TOP"] = {"BOTTOMLEFT", "BOTTOMRIGHT"},
	},
	["TOP"] ={
		["LEFT"] = {"BOTTOMRIGHT", "TOPRIGHT"},
		["RIGHT"] = {"BOTTOMLEFT", "TOPLEFT"},
	},
}

ADDON.rowsPositions = {
	["LEFT"] = {"TOPRIGHT", "TOPLEFT"},
	["BOTTOM"] = {"TOPRIGHT", "BOTTOMRIGHT"},
	["RIGHT"] = {"BOTTOMLEFT", "BOTTOMRIGHT"},
	["TOP"] = {"BOTTOMLEFT", "TOPLEFT"},
}

ADDON.rowsGrows = {
	["TOPLEFT"] = {
		["LEFT"] = "BOTTOM",
		["BOTTOM"] = "RIGHT",
		["RIGHT"] = "BOTTOM",
		["TOP"] = "RIGHT",
	},
	["LEFT"] = {
		["LEFT"] = "BOTTOM",
		["BOTTOM"] = "RIGHT",
		["RIGHT"] = "BOTTOM",
		["TOP"] = "RIGHT",
	},
	["BOTTOMLEFT"] = {
		["LEFT"] = "TOP",
		["BOTTOM"] = "RIGHT",
		["RIGHT"] = "TOP",
		["TOP"] = "RIGHT",
	},
	["BOTTOM"] = {
		["LEFT"] = "TOP",
		["BOTTOM"] = "RIGHT",
		["RIGHT"] = "TOP",
		["TOP"] = "RIGHT",
	},
	["BOTTOMRIGHT"] = {
		["LEFT"] = "TOP",
		["BOTTOM"] = "LEFT",
		["RIGHT"] = "TOP",
		["TOP"] = "LEFT",
	},
	["RIGHT"] = {
		["LEFT"] = "TOP",
		["BOTTOM"] = "LEFT",
		["RIGHT"] = "TOP",
		["TOP"] = "LEFT",
	},
	["TOPRIGHT"] = {
		["LEFT"] = "BOTTOM",
		["BOTTOM"] = "LEFT",
		["RIGHT"] = "BOTTOM",
		["TOP"] = "LEFT",
	},
	["TOP"] = {
		["LEFT"] = "BOTTOM",
		["BOTTOM"] = "LEFT",
		["RIGHT"] = "BOTTOM",
		["TOP"] = "LEFT",
	},
	["CENTER"] = {
		["LEFT"] = "TOP",
		["BOTTOM"] = "RIGHT",
		["RIGHT"] = "TOP",
		["TOP"] = "RIGHT",
	}
}

function ADDON.GetUnitRole(unit)
	if not unit or not UnitExists(unit) then return "NONE" end
	if UnitInVehicle(unit) and UnitHasVehicleUI(unit) then
		return "VEHICLE"
	end

	local raidID = UnitInRaid(unit)
	local assigned = raidID and select(10, GetRaidRosterInfo(raidID))
	if assigned == "MAINTANK" or assigned == "MAINASSIST" then
		return assigned, true
	end
	local role = UnitGroupRolesAssigned(unit)
	if role == "TANK" or role == "HEALER" or role == "DAMAGER" then return role end
	return "NONE"
end

function ADDON.GetAuraFrames(frame, subFrameType)
	local blizzardFrames = frame[subFrameType]
	if not blizzardFrames then return end

	local auraFrames = frame.ERFAuraFrames
	if not auraFrames then
		auraFrames = {}
		frame.ERFAuraFrames = auraFrames
	end

	local typedFrames = auraFrames[subFrameType]
	if not typedFrames then
		typedFrames = {}
		for i = 1, #blizzardFrames do
			typedFrames[i] = blizzardFrames[i]
		end
		auraFrames[subFrameType] = typedFrames
	end

	return typedFrames
end

function ADDON:SetUpSubFramesPositionsAndSize(frame, subFrameType, groupType)
	local frameNum = 1
	local typedframe, anchor1, anchor2, relativeFrame, xOffset, yOffset
	local db = self.db.profile[groupType][subFrameType]
	local perRow = math.max(1, db.numInRow)
	local size = db.size * (subFrameType ~= "dispelDebuffFrames" and self.ComponentScale(groupType) or 1)
	local typedframes = self.GetAuraFrames(frame, subFrameType)
	if not typedframes then return end
	while frameNum <= #typedframes do
		if frameNum == 1 then
			anchor1, relativeFrame, anchor2 = db.anchorPoint, frame, db.anchorPoint
		elseif (frameNum - 1) % perRow == 0 then
			anchor1, relativeFrame, anchor2 = self.rowsPositions[db.rowsGrowDirection][1], typedframes[frameNum - perRow], self.rowsPositions[db.rowsGrowDirection][2]
		else
			anchor1, relativeFrame, anchor2 = self.mirrorPositions[db.growDirection][1], typedframes[frameNum - 1], self.mirrorPositions[db.growDirection][2]
		end

		if frameNum == 1 then
			xOffset, yOffset = self:Offsets(anchor1, frame, groupType)
			xOffset = xOffset + db.xOffset
			yOffset = yOffset + db.yOffset
		else
			xOffset, yOffset = 0, 0
		end

		typedframe = typedframes[frameNum]
		typedframe:ClearAllPoints()
		typedframe:SetPoint(anchor1, relativeFrame, anchor2, xOffset, yOffset)

		typedframe:SetSize(size, size)
		typedframe:SetAlpha(db.alpha)

		if self.db.profile[groupType].frames.clickThrough then
			typedframe:EnableMouse(false)
		else
			typedframe:EnableMouse(true)
		end

		frameNum = frameNum + 1
	end
end

function ADDON.StartGlow(frame, db, color, key, gType)
	if not db.enabled then return end

	local glowType = db.type
	local glowOptions = db.options[glowType]
	local options = glowOptions.options
	color = color or options.color

	local glowing = ADDON.glowingFrames[gType][key][frame]
	if glowing == color then return end
	if glowing then
		ADDON.StopGlow(frame, db, key, gType)
	end

	if glowType == "button" then
		LCG.ButtonGlow_Start(frame, color, options.frequency)
	elseif glowType == "pixel" then
		LCG.PixelGlow_Start(frame, color, options.N, options.frequency, options.length, options.th, options.xOffset, options.yOffset, options.border, key or "")
	elseif glowType == "auto" then
		LCG.AutoCastGlow_Start(frame, color, options.N, options.frequency, options.scale, options.xOffset, options.yOffset, key or "")
	end

	ADDON.glowingFrames[gType][key][frame] = color
end

function ADDON.StopGlow(frame, db, key, gType)
	local glowing = ADDON.glowingFrames[gType][key]
	if not glowing[frame] then return end

	LCG.ButtonGlow_Stop(frame)
	LCG.PixelGlow_Stop(frame, key)
	LCG.AutoCastGlow_Stop(frame, key)

	glowing[frame] = nil
end

function ADDON.MasqueSupport(frame)
	if not ADDON.Masque or not ADDON.IsFrameOk(frame) then return end
	if ADDON.DeferLayout() then return end
	local enabled = ADDON.db.profile.Masque

	for _, typedframe in ipairs(ADDON.GetAuraFrames(frame, "buffFrames") or {}) do
		if enabled then
			ADDON.Masque.buffFrames:AddButton(typedframe)
		else
			ADDON.Masque.buffFrames:RemoveButton(typedframe)
		end
	end

	for _, typedframe in ipairs(ADDON.GetAuraFrames(frame, "debuffFrames") or {}) do
		if enabled then
			ADDON.Masque.debuffFrames:AddButton(typedframe)
		else
			ADDON.Masque.debuffFrames:RemoveButton(typedframe)
		end
	end
end

function ADDON:SetUpMainSubFramePosition(frame, subFrameType, groupType)
	if not frame[subFrameType] or not frame[subFrameType][1] then return end

	local db = self.db.profile[groupType][subFrameType]

	local anchor1, relativeFrame, anchor2 = db.anchorPoint, frame, db.anchorPoint

	local xOffset, yOffset = self:Offsets(anchor1, frame, groupType)
	xOffset = xOffset + db.xOffset
	yOffset = yOffset + db.yOffset

	frame[subFrameType][1]:ClearAllPoints()
	frame[subFrameType][1]:SetPoint(anchor1, relativeFrame, anchor2, xOffset, yOffset)
end

function ADDON:Offsets(anchor, frame, groupType, force)
	local displayPowerBar, powerBarUsedHeight

	if not force then
		if self:ShowResourceOnlyForHealers(groupType) and self.displayPowerBar then
			displayPowerBar = frame.unit and UnitGroupRolesAssigned(frame.unit) == "HEALER"
		else
			displayPowerBar = self.displayPowerBar
		end

		powerBarUsedHeight = (displayPowerBar and self.db.profile[groupType].frames.powerBarHeight or 0) + self.CUF_AURA_BOTTOM_OFFSET
	else
		powerBarUsedHeight = (self.displayPowerBar and self.db.profile[groupType].frames.powerBarHeight or 0) + self.CUF_AURA_BOTTOM_OFFSET
	end

	local xOffset, yOffset = 0, 0

	if anchor == "LEFT" then
		xOffset, yOffset = 3, 0
	elseif anchor == "RIGHT" then
		xOffset, yOffset = -3, 0
	elseif anchor == "TOP" then
		xOffset, yOffset = 0, -3
	elseif anchor == "BOTTOM" then
		xOffset, yOffset = 0, powerBarUsedHeight
	elseif anchor == "BOTTOMLEFT" then
		xOffset, yOffset = 3, powerBarUsedHeight
	elseif anchor == "BOTTOMRIGHT" then
		xOffset, yOffset = -3, powerBarUsedHeight
	elseif anchor == "TOPLEFT" then
		xOffset, yOffset = 3, -3
	elseif anchor == "TOPRIGHT" then
		xOffset, yOffset = -3, -3
	end

	return xOffset, yOffset
end

function ADDON:AddSubFrames(frame, groupType)
	if ADDON.DeferLayout() then return end
	if not self.IsFrameOk(frame) then return end

	local created
	for subFrameType in self.IterateSubFrameTypes() do
		local frameName, template
		local db = self.db.profile[groupType][subFrameType]

		if subFrameType == "buffFrames" then
			template = "CompactBuffTemplate"
			frameName = frame:GetName().."Buff"
		elseif subFrameType == "debuffFrames" then
			template = "CompactDebuffTemplate"
			frameName = frame:GetName().."Debuff"
		elseif subFrameType == "dispelDebuffFrames" then
			template = "CompactDispelDebuffTemplate"
			frameName = frame:GetName().."DispelDebuff"
		end

		local typedFrames = self.GetAuraFrames(frame, subFrameType)
		for i = typedFrames and #typedFrames + 1 or db.num + 1, db.num do
			local typedFrame = _G[frameName..i]
			if not typedFrame then
				typedFrame = CreateFrame("Button", frameName..i, frame, template)
				local native = frame[subFrameType]
				if native[#native] == typedFrame then
					tremove(native)
				end
			end
			typedFrames[i] = typedFrame
			created = true

			typedFrame:ClearAllPoints()
			typedFrame:Hide()
		end
	end

	return created
end

function ADDON.UpdateAllCompactFrames(func)
	if ADDON.DeferLayout() then return end
	local groupType = ADDON.GetGroupType()
	if type(func) == "function" then
		for frame in ADDON.IterateCompactFrames(groupType) do
			func(frame, groupType)
		end

		if ADDON.virtual.shown then
			ADDON:ShowVirtual()
		end
	else
		ADDON:SafeRefresh(groupType)
	end
end

function ADDON:FilterAuras(name, debuffType, spellId, frameType)
	local groupType = ADDON.GetGroupType()
	local db = self.db.profile[groupType][frameType]

	local excluded = self:FilterAurasInternal(name, debuffType, spellId, db.exclude)
	if excluded then
		return false
	else
		return true
	end
end

function ADDON:FilterAurasInternal(name, debuffType, spellId, db)
	if #db == 0 then return false end

	name = name and self.SanitazeString(name)
	debuffType = debuffType and self.SanitazeString(debuffType)
	spellId = tostring(spellId)

	for _, aura in ipairs(db) do
		if aura ~= nil and (aura == name or aura == debuffType or (spellId ~= nil and aura == spellId)) then
			return true
		end
	end

	return false
end

function ADDON:AdditionalAura(name, debuffType, spellId, unitCaster)
	local groupType = ADDON.GetGroupType()
	local db = self.db.profile[groupType].frames.tracking
	if #db == 0 then return false end

	name = name and self.SanitazeString(name)
	debuffType = debuffType and self.SanitazeString(debuffType)
	spellId = tostring(spellId)

	for _, auraData in ipairs(db) do
		local aura = auraData[1]
		if aura == name or aura == debuffType or aura == spellId then
			local unit = auraData[3] or auraData[2]
			if not unit then
				return true
			elseif unit == unitCaster then
				return true
			end
		end
	end

	return false
end

function ADDON:SmartAnchoring(frame, groupType)
	local db = self.db.profile[groupType].debuffFrames
	local typedframes = self.GetAuraFrames(frame, "debuffFrames")
	if not typedframes then return end
	local frameNum = 1
	local typedframe, anchor1, anchor2, relativeFrame, xOffset, yOffset

	local size = db.size * self.ComponentScale(groupType)
	local bigSize = size * 2
	local rowStart = 1

	while frameNum <= #typedframes do
		local rowLen = math.max(1, db.numInRow)
		local index = 1
		local bigs = 0

		if typedframe and not typedframe:IsShown() then
			break
		end

		while true do
			if frameNum > #typedframes then break end

			typedframe = typedframes[frameNum]

			if typedframe and not typedframe:IsShown() then
				break
			end

			typedframe:ClearAllPoints()

			if frameNum == 1 then
				anchor1, relativeFrame, anchor2 = db.anchorPoint, frame, db.anchorPoint
			elseif index == 1 then
				anchor1, relativeFrame, anchor2 = self.smartAnchoringRowsPositions[db.rowsGrowDirection][db.growDirection][1], typedframes[rowStart], self.smartAnchoringRowsPositions[db.rowsGrowDirection][db.growDirection][2]
				rowStart = frameNum
			elseif index > rowLen then
				if bigs > 0 and rowLen > bigs then
					for j=1, rowLen - (bigs * 2) do
						if frameNum > #typedframes then break end

						typedframe = typedframes[frameNum]
						anchor1, relativeFrame, anchor2 = self.smartAnchoring[db.growDirection][1], typedframes[frameNum - (rowLen - (bigs * 2))], self.smartAnchoring[db.growDirection][2]

						typedframe:ClearAllPoints()
						typedframe:SetPoint(anchor1, relativeFrame, anchor2, xOffset, yOffset)
						typedframe:SetSize(typedframe.isBossAura and bigSize or size, typedframe.isBossAura and bigSize or size)

						frameNum = frameNum + 1
					end
				end
				break
			else
				anchor1, relativeFrame, anchor2 = self.mirrorPositions[db.growDirection][1], typedframes[frameNum - 1], self.mirrorPositions[db.growDirection][2]
			end

			if frameNum == 1 then
				xOffset, yOffset = self:Offsets(anchor1, frame, groupType)
				xOffset = xOffset + db.xOffset
				yOffset = yOffset + db.yOffset
			else
				xOffset, yOffset = 0, 0
			end

			typedframe:SetPoint(anchor1, relativeFrame, anchor2, xOffset, yOffset)
			typedframe:SetSize(typedframe.isBossAura and bigSize or size, typedframe.isBossAura and bigSize or size)

			frameNum = frameNum + 1

			if typedframe.isBossAura then
				index = index + 2
				bigs = bigs + 1

				if index > rowLen then break end
			else
				index = index + 1
			end
		end
	end
end

function ADDON.ColorByClass(unit)
	local _, class = UnitClass(unit)

	return RAID_CLASS_COLORS[class] or RAID_CLASS_COLORS.PRIEST
end

function ADDON.ReverseGroupType(groupType)
	return groupType == "party" and "raid" or "party"
end

function ADDON.IterateCompactFrames(groupType, includeMini)
	local index = 0
	local groupIndex = 1
	local frame, doneRaid, doneParty, doneOldStyle

	if groupType then
		if groupType == "raid" then
			doneParty = true
		else
			doneRaid = true
			doneOldStyle = true
		end
	end

	return function()
		while not doneRaid do
			index = index + 1

			if index > 5 then
				index = 1
				groupIndex = groupIndex + 1
			end

			frame = _G["CompactRaidGroup"..groupIndex.."Member"..index]

			if frame then
				return frame
			else
				if groupIndex >= 8 then
					doneRaid = true
					index = 0
					break
				end
			end
		end

		while not doneParty do
			index = index + 1
			frame = _G["CompactPartyFrameMember"..index]

			if frame then
				return frame
			else
				index = 0
				doneParty = true
				break
			end
		end

		while not doneOldStyle do
			index = index + 1
			frame = _G["CompactRaidFrame"..index]
			if not frame then
				doneOldStyle = true
				break
			elseif includeMini or not ADDON.IsMiniFrame(frame) then
				return frame
			end
		end
	end
end

function ADDON.IterateCompactGroups(isInRaid)
	local groupIndex = 0
	local groupFrame

	return function()
		while groupIndex < 8 do
			groupIndex = groupIndex + 1

			if isInRaid == "raid" then
				groupFrame = _G["CompactRaidGroup"..groupIndex]
			else
				groupFrame = _G["CompactPartyFrame"]
				groupIndex = 9
			end

			if groupFrame then
				return groupFrame
			end
		end
	end
end

function ADDON.IterateSubFrameTypes(exclude)
	local index = 0
	local len = #subFrameTypes

	return function()
		index = index + 1
		if index <= len and subFrameTypes[index] ~= exclude then
			return subFrameTypes[index]
		end
	end
end

function ADDON.SanitazeString(str)
	local key = strmatch(str, "^(.-)%s*%-%-") or str

	key = strtrim(key)
	if key == "" then return end
	key = strlower(key)
	key = strgsub(key, "\"", "")
	key = strgsub(key, ",", "")

	return key
end

function ADDON.SanitizeStrings(str)
	local t = {}
	local index = 1

	for value in strgmatch(str, "[^\n]+") do
		local key = ADDON.SanitazeString(value)
		if key then
			t[index] = key
			index = index + 1
		end
	end

	return t
end

function ADDON.SanitizeStringsByUnit(str)
	local t = {}
	local index = 1

	for value in strgmatch(str, "[^\n]+") do
		local key = ADDON.SanitazeString(value)
		if key then
			local aura, unit = strmatch(key, "^(.-)::(.+)$")
			t[index] = {aura or key, unit}
			index = index + 1
		end
	end

	return t
end

function ADDON:TrackAuras(name, debuffType, spellID, db)
	for _, aura in ipairs(db) do
		if aura == name or aura == debuffType or aura == spellID then
			if not self:ExcludeAuras(name, debuffType, spellID) then
				return true
			end
		end
	end
end

function ADDON:ExcludeAuras(name, debuffType, spellID)
	for _, exclude in ipairs(self.db.profile.glows.glowBlockList.tracking) do
		if exclude == name or exclude == debuffType or exclude == spellID then
			return true
		end
	end
end

function ADDON:CompressData(data)
	local LibDeflate = LibStub("LibDeflate")
	local LibAceSerializer = LibStub("AceSerializer-3.0")

	if LibDeflate and LibAceSerializer then
		local dataSerialized = LibAceSerializer:Serialize(data)
		if dataSerialized then
			local dataCompressed = LibDeflate:CompressDeflate(dataSerialized, {level = 9})
			if dataCompressed then
				local dataEncoded = LibDeflate:EncodeForPrint(dataCompressed)
				return dataEncoded
			end
		end
	end
end

function ADDON:DecompressData(data)
	local LibDeflate = LibStub("LibDeflate")
	local LibAceSerializer = LibStub("AceSerializer-3.0")

	if LibDeflate and LibAceSerializer then
		local dataCompressed = LibDeflate:DecodeForPrint(data)
		if not dataCompressed then
			self:Print(L["Couldn't decode the data"])
			return false
		end

		local dataSerialized, trailing = LibDeflate:DecompressDeflate(dataCompressed)
		if not dataSerialized or trailing ~= 0 then
			self:Print(L["Couldn't uncompress the data"])
			return false
		end

		local success, result, extra = LibAceSerializer:Deserialize(dataSerialized)
		if not success or extra ~= nil then
			self:Print(L["Couldn't unserialize the data"])
			return false
		end

		return result
	end
end

function ADDON:ExportProfileToString()
	local profile = self.db.profile

	local data = self:CompressData(profile)
	if not data then
		self:Print(L["Failed to compress the profile"])
	end

	return data
end

function ADDON:ExportCurrentProfile(text)
	if not self.ProfileFrame then
		local frame = CreateFrame("Frame", strformat("%sProfileFrame", ADDON_NAME), UIParent, "UIPanelDialogTemplate")
		frame:SetSize(700, 300)
		frame:SetPoint("CENTER")
		frame:EnableMouse(true)
		frame:SetClampedToScreen(true)

		local title = frame:CreateFontString("$parentTitle", "OVERLAY", "ChatFontNormal")
		title:SetPoint("TOP", 0, -7)
		title:SetPoint("LEFT", 60, 0)
		title:SetPoint("RIGHT", -60, 0)
		title:SetWordWrap(false)
		title:SetText(L["Export Profile"])
		frame.title = title

		local scrollFrame = CreateFrame("ScrollFrame", "$parentScrollFrame", frame, "UIPanelScrollFrameTemplate")
		scrollFrame:SetPoint("TOPLEFT", 16, -32)
		scrollFrame:SetPoint("RIGHT", -32, -8)
		frame.scrollFrame = scrollFrame

		local editbox = CreateFrame("EditBox", "$parentEditBox", scrollFrame)
		editbox:SetSize(scrollFrame:GetSize())
		editbox:SetMultiLine(true)
		editbox:SetAutoFocus(true)
		editbox:SetFontObject("ChatFontNormal")
		editbox:SetScript("OnEscapePressed", function() frame:Hide() end)
		scrollFrame:SetScrollChild(editbox)
		frame.editbox = editbox

		self.ProfileFrame = frame
	end

	self.ProfileFrame.editbox:SetText(text)
	self.ProfileFrame.editbox:HighlightText()
	self.ProfileFrame:Show()
end

local importRanges = {
	num = {0, 10, true}, numInRow = {1, 10, true}, size = {1, 64, true}, bigDebuffSize = {1, 100, true},
	powerBarHeight = {1, 50, true}, precision = {1, 3, true}, xOffset = {-200, 200, true}, yOffset = {-200, 200, true},
	alpha = {0.1, 1}, backgoundAlpha = {0.1, 1}, healThresholdSeconds = {0, 6}, healMaxOverflowPercent = {1, 2},
	N = {1, 20, true}, th = {0.1, 10}, frequency = {-1, 1}, scale = {1, 1},
}

local function ValidProfileNumber(key, value, settings)
	if type(key) == "number" then return value >= 0 and value <= 1 end
	if settings.frequency and (key == "xOffset" or key == "yOffset") and (value < -100 or value > 100) then return false end
	local range = importRanges[key == "size" and settings.num and "bigDebuffSize" or key]
	return range and value >= range[1] and value <= range[2] and (not range[3] or value % 1 == 0)
end

local function ValidProfileString(key, value, default)
	if strfind(value, "%z") then return false end
	if type(key) == "number" then return value == default end
	if key == "anchorPoint" then return ADDON.rowsGrows[value] end
	if key == "growDirection" or key == "rowsGrowDirection" then return ADDON.rowsPositions[value] end
	if key == "type" then return PRIVATE.DEFAULTS_GLOW[value] end
	if key == "flag" then return value == "None" or value == "OUTLINE" or value == "THICKOUTLINE" or value == "MONOCHROME" end
	if key == "hJustify" then return value == "LEFT" or value == "CENTER" or value == "RIGHT" end
	if key == "texture" or key == "powerBarTexture" or key == "font" then return strtrim(value) ~= "" end
	return true
end

local function CopyProfileSettings(source, settings, section)
	if type(source) ~= "table" then return false end
	if section == "saved_profiles" then
		local original = settings.default
		for name, profile in pairs(source) do
			if type(name) ~= "string" or name == "" or strfind(name, "%z") or type(profile) ~= "table" then return false end
			settings[name] = CopyTable(original)
			if profile.useClassColors ~= nil then settings[name].useClassColors = false end
		end
	elseif settings.tracking then
		local text = source.trackingStr
		if section == "glowBlockList" and source.excludeStr ~= nil then
			settings.excludeStr = ""
			text = source.excludeStr
		end
		if type(text) ~= "string" then return false end
		settings.tracking = section == "frames" and ADDON.SanitizeStringsByUnit(text) or ADDON.SanitizeStrings(text)
	elseif settings.exclude then
		if type(source.excludeStr) ~= "string" then return false end
		settings.exclude = ADDON.SanitizeStrings(source.excludeStr)
	end

	for key in pairs(source) do
		if settings[key] == nil then return false end
	end
	for key, default in pairs(settings) do
		local value = source[key]
		local kind = type(default)
		if type(value) ~= kind then return false end
		if kind == "table" then
			if not CopyProfileSettings(value, default, section ~= "saved_profiles" and key) then return false end
		else
			if kind == "number" and not ValidProfileNumber(key, value, settings) then return false end
			if kind == "string" and not ValidProfileString(key, value, default) then return false end
			if key == "length" and value then return false end
			settings[key] = value
		end
	end
	if type(settings.growDirection) == "string" then
		return ADDON.rowsGrows[settings.anchorPoint][settings.growDirection] == settings.rowsGrowDirection
	end
	return true
end

function ADDON:ImportCurrentProfile(text)
	if InCombatLockdown() then
		self:Print(L["Can not refresh settings while in combat"])
		return
	end
	local ok, source = pcall(self.DecompressData, self, text)
	if ok and source == false then return end
	local profile = self:Defaults().profile
	if not ok or not CopyProfileSettings(source, profile) or not profile.saved_profiles[profile.current_profile] then
		self:Print(L["Couldn't unserialize the data"])
		return
	end

	for key, value in pairs(profile) do
		self.db.profile[key] = value
	end
	return true
end

function ADDON.SkipFrame(frame)
	return not frame or not frame:GetName() or frame.isNamePlate or not frame.healthBar
		or not frame.optionTable or (CompactUnitFrame_IsPvpFrame and CompactUnitFrame_IsPvpFrame(frame))
end

function ADDON.IsMiniFrame(frame)
	return frame.optionTable == DefaultCompactMiniFrameOptions or (frame.unit and strfind(frame.unit, "pet", 1, true))
end

function ADDON:ShowResourceOnlyForHealers(groupType)
	return self.db.profile[groupType].frames.showResourceOnlyForHealers or self.displayOnlyHealerPowerBars
end

function ADDON.IsFrameOk(frame)
	return not ADDON.SkipFrame(frame) and frame.displayedUnit and UnitExists(frame.displayedUnit) and not ADDON.IsMiniFrame(frame)
end

local ABBREVIATE_FORMAT = {
	[1] = "%.1f%s",
	[2] = "%.2f%s",
	[3] = "%.3f%s",
}

function ADDON.Abbreviate(num, precision)
	if precision == 0 or num < 1000 then
		return num
	elseif num < 1000000 then
		return strformat(ABBREVIATE_FORMAT[precision], num / 1000, "K")
	else
		return strformat(ABBREVIATE_FORMAT[precision], num / 1000000, "M")
	end
end

function ADDON.ComponentScale(groupType)
	if not ADDON.db.profile[groupType].frames.autoScaling then
		return 1
	end

	return ADDON.NativeComponentScale(groupType)
end

local componentScales = {}

function ADDON.NativeComponentScale(groupType)
	local scale = componentScales[groupType]
	if scale then
		return scale
	end

	local width, height = ADDON.GetUnitFrameSize(groupType)
	scale = min(
		height / ADDON.NATIVE_UNIT_FRAME_HEIGHT,
		width / ADDON.NATIVE_UNIT_FRAME_WIDTH
	)

	if scale > 0 then
		componentScales[groupType] = scale
		return scale
	end

	return 1
end

function ADDON.ResetComponentScale()
	twipe(componentScales)
end

function ADDON.GetUnitFrameSystemIndex(groupType)
	return groupType == "party" and CompactRaidGroupTypeEnum.Party or CompactRaidGroupTypeEnum.Raid
end

function ADDON.GetUnitFrameSize(groupType)
	local options = DefaultCompactUnitFrameSetupOptions
	if options.width and options.height then
		return options.width, options.height
	end

	local systemIndex = ADDON.GetUnitFrameSystemIndex(groupType)
	return EditModeManagerFrame:GetRaidFrameWidth(systemIndex), EditModeManagerFrame:GetRaidFrameHeight(systemIndex)
end

function ADDON.GetGroupType()
	return IsInRaid() and "raid" or GetNumSubgroupMembers() > 0 and "party" or "raid"
end

function ADDON.GetGroupTypeDB()
	return ADDON.db.profile[ADDON.GetGroupType()]
end