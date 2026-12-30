local ADDON_NAME, PRIVATE = ...
local ADDON = PRIVATE.ADDON

local min, max = math.min, math.max
local GetTime, UnitGetIncomingHeals = GetTime, UnitGetIncomingHeals
local compactFrames = setmetatable({}, {__mode = "k"})
local standardFrames = {"PlayerFrame", "PetFrame", "TargetFrame", "FocusFrame", "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4"}
local standardNames = {}
for _, name in ipairs(standardFrames) do standardNames[name] = true end
local casts = {}
local watcher

local function UpdateShadow(shadow, visible, texture, side, offset)
	if not shadow then return end
	if visible and texture then
		shadow:SetPoint("TOPLEFT", texture, "TOP"..side, offset, 0)
		shadow:SetPoint("BOTTOMLEFT", texture, "BOTTOM"..side, offset, 0)
	end
	shadow:SetShown(visible)
end

local function UpdateBars(frame, compact)
	local unit = compact and frame.displayedUnit or frame.unit
	local healthBar = compact and frame.healthBar or frame.healthbar
	if not unit or not healthBar then return end

	local db = ADDON.db.profile.healPrediction
	if db.heal and not next(casts) and db.healMaxOverflowPercent == (compact and 1.05 or 1) then
		if not compact or (UnitGetTotalHealAbsorbs(unit) or 0) <= 0 then return end
	end

	local _, maximum = healthBar:GetMinMaxValues()
	if maximum <= 0 then return end
	local health = healthBar:GetValue()
	local incoming = UnitGetIncomingHeals(unit) or 0
	if incoming <= 0 then return end
	local mine = UnitGetIncomingHeals(unit, "player") or 0

	if not db.heal then
		incoming, mine = 0, 0
	elseif next(casts) then
		local now = GetTime()
		for caster, cast in pairs(casts) do
			if cast.due > now then
				if caster == "player" then
					incoming, mine = incoming - mine, 0
				else
					incoming = incoming - (UnitGetIncomingHeals(unit, caster) or 0)
				end
			end
		end
	end

	local function Fill(previous, bar, amount, offset)
		if not bar then return previous end
		if compact then
			return CompactUnitFrameUtil_UpdateFillBar(frame, previous, bar, amount, offset)
		end
		return bar:UpdateFillPosition(previous, amount, offset)
	end

	local absorb = compact and frame.myHealAbsorb or frame.healAbsorbBar
	local debt = absorb and min(health, UnitGetTotalHealAbsorbs(unit) or 0) or 0
	incoming = max(0, min(incoming, maximum * db.healMaxOverflowPercent - health + debt))
	mine = min(mine, incoming)
	local remaining = max(0, debt - incoming)
	local shield = UnitGetTotalAbsorbs(unit) or 0
	local space = max(0, maximum - health - max(0, incoming - debt))
	if frame.overAbsorbGlow then
		frame.overAbsorbGlow:SetShown(shield > 0 and shield >= space)
	end
	shield = min(shield, space)

	local texture = healthBar:GetStatusBarTexture()
	local blocked = Fill(texture, absorb, remaining, -remaining / maximum)
	if absorb then
		local anchor = compact and blocked or nil
		UpdateShadow(compact and frame.myHealAbsorbLeftShadow or absorb.LeftShadow, remaining > 0 and incoming == 0, anchor, "LEFT", 0)
		UpdateShadow(compact and frame.myHealAbsorbRightShadow or absorb.RightShadow, remaining > 0 and shield > 0, anchor, "RIGHT", -8)
	end
	local cursor = Fill(texture, compact and frame.myHealPrediction or frame.myHealPredictionBar, mine, -debt / maximum)
	cursor = Fill(cursor, compact and frame.otherHealPrediction or frame.otherHealPredictionBar, incoming - mine, mine > 0 and 0 or -debt / maximum)
	Fill(remaining > 0 and blocked or cursor, compact and frame.totalAbsorb or frame.totalAbsorbBar, shield)
end

local function UpdateCompact(frame)
	if ADDON.SkipFrame(frame) or not frame.optionTable.displayHealPrediction then return end
	compactFrames[frame] = true
	UpdateBars(frame, true)
end

local function UpdateStandard(frame)
	if standardNames[frame:GetName()] and (frame.myHealPredictionBar or frame.otherHealPredictionBar) then
		UpdateBars(frame, false)
	end
end

local function RefreshVisible()
	for frame in pairs(compactFrames) do
		if frame.displayedUnit and frame:IsVisible() and UnitExists(frame.displayedUnit) then
			CompactUnitFrame_UpdateHealPrediction(frame)
		end
	end
	for _, name in ipairs(standardFrames) do
		local frame = _G[name]
		if frame and frame.unit and frame:IsVisible() and UnitExists(frame.unit) then
			UnitFrameHealPredictionBars_Update(frame)
		end
	end
end

local function CheckCast(unit, endedID)
	local cast = casts[unit]
	if endedID and cast and cast.id and cast.id ~= endedID then return end
	local db = ADDON.db.profile.healPrediction
	local due, id
	if db.heal and UnitExists(unit) then
		local finish, _, currentID = select(6, UnitCastingInfo(unit))
		if finish and (not endedID or currentID ~= endedID) and finish / 1000 - db.healThresholdSeconds > GetTime() then
			due = finish / 1000 - db.healThresholdSeconds
			id = currentID
		end
	end
	if due ~= (cast and cast.due) or id ~= (cast and cast.id) then
		casts[unit] = due and {due = due, id = id}
		watcher.refresh = true
		watcher:Show()
	end
end

local function CheckRoster()
	table.wipe(casts)
	CheckCast("player")
	local raid = IsInRaid()
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local unit = (raid and "raid" or "party")..i
		if not UnitIsUnit(unit, "player") then CheckCast(unit) end
	end
end

local function CastEvent(self, event, unit, _, _, castID)
	if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
		CheckRoster()
		self.refresh = true
		self:Show()
	elseif unit and (unit == "player" or (unit:match(IsInRaid() and "^raid%d+$" or "^party%d+$") and not UnitIsUnit(unit, "player"))) then
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
			CheckCast(unit)
		elseif casts[unit] then
			CheckCast(unit, castID)
		end
	end
end

local function CastUpdate(self)
	local now = GetTime()
	if not self.refresh and self.nextDue and self.nextDue > now then return end
	self.nextDue = nil
	for unit, cast in pairs(casts) do
		local due = cast.due
		if due <= now then
			casts[unit] = nil
			self.refresh = true
		elseif not self.nextDue or due < self.nextDue then
			self.nextDue = due
		end
	end
	if not next(casts) then self:Hide() end
	if self.refresh then
		self.refresh = nil
		RefreshVisible()
	end
end

function ADDON.HealPredictionUpdateAll()
	if not watcher then return end
	CheckRoster()
	watcher.nextDue = nil
	watcher.refresh = nil
	RefreshVisible()
end

function ADDON:InitializeBars()
	if watcher then return end
	watcher = CreateFrame("Frame")
	watcher:Hide()
	watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
	watcher:RegisterEvent("GROUP_ROSTER_UPDATE")
	watcher:RegisterEvent("UNIT_SPELLCAST_START")
	watcher:RegisterEvent("UNIT_SPELLCAST_DELAYED")
	watcher:RegisterEvent("UNIT_SPELLCAST_STOP")
	watcher:RegisterEvent("UNIT_SPELLCAST_FAILED")
	watcher:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
	watcher:SetScript("OnEvent", CastEvent)
	watcher:SetScript("OnUpdate", CastUpdate)
	hooksecurefunc("CompactUnitFrame_UpdateHealPrediction", UpdateCompact)
	hooksecurefunc("UnitFrameHealPredictionBars_Update", UpdateStandard)
	for frame in self.IterateCompactFrames(nil, true) do
		if not self.SkipFrame(frame) then compactFrames[frame] = true end
	end
	self.HealPredictionUpdateAll()
end
