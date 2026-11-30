-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

local MainTanks = {}			-- raid unit ids the header lists, in raid index order
local tankRoleFilter, tankGroupFilter = "MAINTANK,MAINASSIST" -- header attributes of the chosen tank source
local Events = {}
local XUnits = {}
local UpdateTime = 0
local XGaps = 0
local pendingTankListChange -- If in combat when tank list changes, then we'll defer it till next time we're out of combat
local conf

local GetNumGroupMembers = GetNumGroupMembers

-- Dup colours: tanks with the same target share a colour
local MTdupColours = {
	{r = "0.8", g = "0.2", b = "0.2"},
	{r = "0.2", g = "0.2", b = "0.8"},
	{r = "0.8", g = "0.2", b = "0.8"},
	{r = "0.2", g = "0.8", b = "0.2"},
	{r = "0.2", g = "0.8", b = "0.8"}
}

local GAP_SPACING = 10

-- Although your own "target" is updated immediately, any reference to ourself via our raid id is updated via the server
-- So, to cure the slow response times, we check if anything is 'me'. Only direct targets are updated immedately,
-- so we don't bother with target's target onwards.
local function SpecialCaseUnit(self)
	local id
	if (self.type == "MTT") then
		id = self:GetParent():GetAttribute("unit")
		if (id) then
			if (FPerl.SafeBool(UnitIsUnit("player", id), false)) then
				return "target"
			end
			return id.."target"
		end

	elseif (self.type == "MT") then
		id = self:GetAttribute("unit")
		if (id and FPerl.SafeBool(UnitIsUnit("player", id), false)) then
			return "player"
		end
		return id
	end

	return SecureButton_GetUnit(self)
end

----------------------------
------- DISPLAY ------------
----------------------------
local function UpdateUnit(self, forcedUpdate)
	if (not self or self.hidden) then
		return
	end

	if (forcedUpdate) then
		local time = GetTime()
		if (self.update and time < self.update + 0.2) then
			-- Since we catch UNIT_HEALTH changes, we don't need to update always
			return
		end
	end

	self.update = GetTime()

	local xunit = SpecialCaseUnit(self)
	if (not xunit) then
		return
	end

	local name = UnitName(xunit)
	local grey
	-- creature names and health are secret inside instances
	local nameReadable = FPerl.CanAccess(name)

	self.healthBar.bg:Show()

	if (name and (not nameReadable or name ~= UNKNOWNOBJECT)) then
		-- Name
		self.text:SetText(name)
		self.text:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", 0, -12)

		if (nameReadable) then
			local remCount = 1
			while (string.len(name) > remCount) do
				-- GetStringWidth() can be secret even for plain text; leave the name untrimmed then
				local width = self.text:GetStringWidth()
				if (FPerl.IsSecret(width) or width < self:GetWidth() - 2) then
					break
				end
				local cut = string.len(name) - remCount
				while (cut > 0 and string.find(string.sub(name, cut + 1, cut + 1), "[\128-\191]")) do
					cut = cut - 1 -- the cut fell inside a UTF-8 character
				end
				name = string.sub(name, 1, cut)..".."
				remCount = 3
				self.text:SetText(name)
			end
		end

		if (UnitPlayerControlled(xunit)) then
			FPerl.ColourFriendlyUnit(self.text, xunit)
		else
			FPerl.SetUnitNameColor(self.text, xunit)
		end

		-- Health
		local _, healthMax, missing = FPerl.HealthSetBar(self.healthBar, xunit, true)
		if (FPerl.CanAccess(healthMax) and healthMax == 0) then
			grey = true
		end

		if (UnitIsDeadOrGhost(xunit)) then
			self.healthBar.text:SetText(FPERL_LOC_DEAD)
			grey = true
		elseif (not FPerl.SafeBool(UnitIsConnected(xunit), true)) then
			self.healthBar.text:SetText(FPERL_LOC_OFFLINE)
			grey = true
		else
			if (conf.HealerMode == 1 and FPerl.SafeBool(UnitInRaid(xunit), false)) then
				if (conf.HealerModeType == 1 and FPerl.CanAccess(missing)) then
					self.healthBar.text:SetFormattedText("%d/%d", -missing, healthMax)
				else
					FPerl.SetDeficitText(self.healthBar.text, missing, "full")
				end
			else
				FPerl.FormatPercent(self.healthBar.text, UnitHealthPercent(xunit, true, CurveConstants.ScaleTo100), "whole")
			end
		end
		if (conf.UnitHeight < 23) then
			self.healthBar.text:Hide()
		else
			self.healthBar.text:Show()
		end

		if (self.type == "MTT") then
			FPerl.UpdateRaidIcon(self.raidIcon, xunit)
		else
			self.raidIcon:Hide()
		end

		if (FPerl.SafeBool(UnitAffectingCombat(xunit), false)) then
			self.combatIcon:Show()
		else
			self.combatIcon:Hide()
		end

		-- indirect units can return secret flags; no icon in that case
		if (FPerl.SafeBool(UnitIsCharmed(xunit), false) and FPerl.SafeBool(UnitIsPlayer(xunit), false)) then
			self.warningIcon:Show()
		else
			self.warningIcon:Hide()
		end
	else
		self.text:SetPoint("BOTTOMRIGHT", -2, 1)

		if (self.type == "MTT") then
			local id = SecureButton_GetUnit(self:GetParent())
			name = UnitName(id)

			if (name) then
				FPerl.ColourFriendlyUnit(self.text, id)
				self.text:SetFormattedText(FPERL_XS_TARGET, name)
				self.healthBar.bg:Hide()
			end
		else
			self.text:SetText(FPERL_NO_TARGET)
			self.text:SetTextColor(0.5, 0.5, 0.5, 1)
		end
		self.healthBar:SetMinMaxValues(0, 1)
		self.healthBar:SetValue(0)
		grey = true
		self.healthBar.text:Hide()
		self.raidIcon:Hide()
		self.combatIcon:Hide()
		self.warningIcon:Hide()
	end

	if (FPerl.UpdateSpellRange and FPerl.layout.rangeFinder.enabled) then
		FPerl.UpdateSpellRange(self)
	else
		self:SetAlpha(1)
	end

	if (grey) then
		self.healthBar:SetStatusBarColor(0.5, 0.5, 0.5, 1)
		self.healthBar.bg:SetVertexColor(0.5, 0.5, 0.5, 0.5)
	else
		if (FPerl.layout and FPerl.layout.colour.classbar and UnitIsFriend("player", xunit)) then
			local bar = self.healthBar
			local _, class = UnitClass(xunit)
			if (class and FPerl.CanAccess(class)) then
				local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]

				bar:SetStatusBarColor(c.r, c.g, c.b)
				if (bar.bg) then
					bar.bg:SetVertexColor(c.r, c.g, c.b, 0.25)
				end
				return
			end
		end

		FPerl.SetSmoothBarColor(self.healthBar, xunit)
	end
end

-- FPerl.RaidHelper.RaidHelpShow
function FPerl.RaidHelper.RaidHelpShow()
	if (not conf) then
		return
	end
	conf.RaidHelper = 1
	FPerl_RaidHelperCheck:Show() -- its OnUpdate calls FPerl.RaidHelper.EnableDisable()
	return true
end

-- FPerl.RaidHelper.SetupFrameSimple
function FPerl.RaidHelper.SetupFrameSimple(self, alpha)
	if (self.backdropInfo) then
		self:OnBackdropLoaded()
	end
	self:SetBackdropBorderColor(0.5, 0.5, 0.5, alpha or 0.8)
	self:SetBackdropColor(0, 0, 0, alpha or 0.8)
end

local function inBattlegrounds()
	for i = 1, 50 do
		local r = GetBattlefieldStatus(i)
		if (not r or r == "active") then
			return r
		end
	end
end

-- FPerl.RaidHelper.MTRosterChanged()
-- The tank list comes from the first source that has a member: the MAINTANK or MAINASSIST assignment, the
-- group-finder TANK role, then every warrior unless conf.NoAutoList is set or a battleground is active.
-- MakeTankList hands the chosen filter to the header.
function FPerl.RaidHelper.MTRosterChanged()
	if (conf == nil) then return end
	MainTanks = {}
	tankRoleFilter, tankGroupFilter = "MAINTANK,MAINASSIST", nil
	if (IsInRaid()) then
		local assigned, role, warrior = {}, {}, {}  -- unit ids per source
		for i = 1, GetNumGroupMembers() do
			local unit = "raid"..i
			if (GetPartyAssignment("MAINTANK", unit) or GetPartyAssignment("MAINASSIST", unit)) then
				tinsert(assigned, unit)
			end
			if (FPerl.SafeBool(UnitGroupRolesAssigned(unit), nil) == "TANK") then
				tinsert(role, unit)
			end
			local class = select(2, UnitClass(unit))
			if (FPerl.CanAccess(class) and class == "WARRIOR") then
				tinsert(warrior, unit)
			end
		end

		if (#assigned > 0) then
			MainTanks = assigned
		elseif (#role > 0) then
			MainTanks, tankRoleFilter = role, "TANK"
		elseif (conf and conf.NoAutoList == 0 and not inBattlegrounds()) then
			MainTanks, tankRoleFilter, tankGroupFilter = warrior, nil, "WARRIOR"
		end
	end

	FPerl.RaidHelper.MakeTankList()
end

-- FPerl.RaidHelper.OnLoad
function FPerl.RaidHelper.OnLoad(self)
	self:OnBackdropLoaded()
	self:RegisterForDrag("LeftButton")
	self:RegisterEvent("VARIABLES_LOADED")
	self:RegisterEvent("GROUP_ROSTER_UPDATE")
	FPerl.RegisterEventSafe(self, "PLAYER_ROLES_ASSIGNED")

	SlashCmdList["FPERLHELPER"] = FPerl.RaidHelper.Slash
	SLASH_FPERLHELPER1 = "/fphelper"

	if (FPerl.RegisterPerlFrames) then
		FPerl.RegisterPerlFrames(self)
	end

	FPerl.RaidHelper.OnLoad = nil
end

-- FPerl.RaidHelper.OnEvent
function FPerl.RaidHelper.OnEvent(self, event, ...)
	Events[event](self, ...)
end

-- GetUnit
local function GetUnit(unit)
	for i, search in pairs(XUnits) do
		if (search.type == "MTT") then
			local partyid = SecureButton_GetUnit(search:GetParent())
			if (partyid == unit) then
				return search
			end
		end
	end
end

-- ScanForMTDups
-- Check MTs all have unique targets
local function ScanForMTDups()
	local dup = 1
	local dups = { }

	for i, unit in pairs(XUnits) do
		FPerl.RaidHelper.SetupFrameSimple(unit, conf.Background_Transparency)
	end

	for i, t1 in pairs(MainTanks) do
		local any = false

		if (UnitExists(t1.."target") and not UnitIsDeadOrGhost(t1)) then
			for j, t2 in pairs(MainTanks) do
				if (j > i and not dups[t2]) then
					if (FPerl.SafeBool(UnitIsUnit(t1.."target", t2.."target"), false)) then
						dups[t2] = 1

						local unit1 = GetUnit(t1)
						local unit2 = GetUnit(t2)

						if (unit1) then
							unit1:OnBackdropLoaded()
							unit1:SetBackdropColor(MTdupColours[dup].r, MTdupColours[dup].g, MTdupColours[dup].b)
							unit1:SetBackdropBorderColor(MTdupColours[dup].r, MTdupColours[dup].g, MTdupColours[dup].b)
						end
						if (unit2) then
							unit2:OnBackdropLoaded()
							unit2:SetBackdropColor(MTdupColours[dup].r, MTdupColours[dup].g, MTdupColours[dup].b)
							unit2:SetBackdropBorderColor(MTdupColours[dup].r, MTdupColours[dup].g, MTdupColours[dup].b)
						end
						any = true
					end
				end
			end

			if (any and dup < 5) then
				dup = dup + 1
			end
		end
	end
end

-- MoveArrow
local function MoveArrow(unit)
	FPerl_MyTarget:SetParent(unit)
	FPerl_MyTarget:SetPoint("RIGHT", unit, "LEFT", 2 - (conf.MTLabels * 10), 0)
	FPerl_MyTarget:Show()
end

-- OnUpdate
local function OnUpdate(self, elapsed)
	UpdateTime = UpdateTime + elapsed
	if (UpdateTime > 0.5) then
		-- Forced update here for anything we don't receive events for
		UpdateTime = 0
		for k, unit in pairs(XUnits) do
			if (unit.type == "MTT" or unit.type == "MTTT") then
				UpdateUnit(unit, true)
			end
		end
	end
end

-- Start
-- The header's attributes are protected in combat, so a login inside combat starts Raid Helper when combat ends
local function Start()
	if (InCombatLockdown()) then
		FPerl.AfterCombat(Start)
		return
	end

	FPerl_MTTargets:UnregisterEvent("UNIT_NAME_UPDATE")
	FPerl_MTTargets:SetAttribute("template", "FPerl_MTList_UnitTemplate")
	FPerl_MTTargets:SetAttribute("showRaid", true)

	FPerl.RaidHelper.Startup()
	conf = FPerlRaidHelperDB
	FPerl_RaidHelperCheck:Show()		-- its OnUpdate calls FPerl.RaidHelper.EnableDisable()

	FPerl.RegisterOptionChanger(FPerl.RaidHelper.SetFrameSizes, nil, "raidsizes")
	FPerl.RaidHelper.SetFrameSizes()
end

-- VARIABLES_LOADED
function Events:VARIABLES_LOADED()
	self:UnregisterEvent("VARIABLES_LOADED")
	FPerl.MigrateSavedNames("FPerl_RaidHelper")
	Start()
	Events.VARIABLES_LOADED = nil
end

-- Registration
local function Registration()
	local list = {
		"UNIT_HEALTH",
		"UNIT_MAXHEALTH",
		"UNIT_TARGET",
		"UNIT_FACTION",
		"PLAYER_ENTERING_WORLD",
		"PLAYER_TARGET_CHANGED",
		"PLAYER_REGEN_ENABLED",
		"PLAYER_REGEN_DISABLED",
	}

	for i, a in pairs(list) do
		if (not conf) then
			return
		end
		-- never error on an event this client does not have
		if (conf.RaidHelper == 1) then
			FPerl.RegisterEventSafe(FPerl_RaidHelper_Frame, a)
		else
			FPerl.UnregisterEventSafe(FPerl_RaidHelper_Frame, a)
		end
	end
end

-- FPerl.RaidHelper.HelperCheckOnUpdate
function FPerl.RaidHelper.HelperCheckOnUpdate(self)
	self:Hide()
	FPerl.RaidHelper.EnableDisable()
end

-- FPerl.RaidHelper.EnableDisable
function FPerl.RaidHelper.EnableDisable()
	if (InCombatLockdown()) then
		pendingTankListChange = true
		return
	end

	if (FPerlRaidHelperDB and conf and conf.RaidHelper == 1 and IsInRaid()) then
		if (not FPerl_RaidHelper_Frame:IsShown()) then
			FPerl_RaidHelper_Frame:Show()
			FPerl_RaidHelper_Frame:SetScript("OnUpdate", OnUpdate)
		end
	else
		if (FPerl_RaidHelper_Frame:IsShown()) then
			FPerl_RaidHelper_Frame:Hide()
			FPerl_RaidHelper_Frame:SetScript("OnUpdate", nil)
		end
	end

	Registration()
	FPerl.RaidHelper.MTRosterChanged()
end

-- GROUP_ROSTER_UPDATE
-- Raid joins, leaves and MAINTANK or MAINASSIST assignments
function Events:GROUP_ROSTER_UPDATE()
	FPerl.RaidHelper.EnableDisable()
end

-- PLAYER_ROLES_ASSIGNED: group-finder role changes
Events.PLAYER_ROLES_ASSIGNED = Events.GROUP_ROSTER_UPDATE

-- UNIT_HEALTH
function Events:UNIT_HEALTH(unit)
	if (not unit) then
		return
	end

	if (strfind(unit, "^raid%d")) then
		for k, frame in pairs(XUnits) do
			local partyid = SecureButton_GetUnit(frame)
			if (partyid and FPerl.SafeBool(UnitIsUnit(partyid, unit), false)) then
				UpdateUnit(frame)
			end
		end
	end
end

-- UNIT_MAXHEALTH
function Events:UNIT_MAXHEALTH(unit)
	if (not unit) then
		return
	end

	if (strfind(unit, "^raid%d")) then
		for k, frame in pairs(XUnits) do
			local partyid = SecureButton_GetUnit(frame)
			if (partyid and FPerl.SafeBool(UnitIsUnit(partyid, unit), false)) then
				UpdateUnit(frame)
			end
		end
	end
end

-- UNIT_FACTION
function Events:UNIT_FACTION(unit)
	if (not unit) then
		return
	end

	if (strfind(unit, "^raid%d")) then
		for k, frame in pairs(XUnits) do
			if (frame.type == "MT") then
				local partyid = frame:GetAttribute("unit")
				if (partyid and partyid == unit) then
					if (UnitAffectingCombat(partyid)) then
						frame.combatIcon:Show()
					else
						frame.combatIcon:Hide()
					end

					-- a secret flag shows no icon
					if (FPerl.SafeBool(UnitIsCharmed(partyid), false)) then
						frame.warningIcon:Show()
					else
						frame.warningIcon:Hide()
					end
				end
			end
		end
	end
end

-- CheckArrowPosition
local function CheckArrowPosition()
	local arrowDone
	local arrowType = "MTT"
	local arrowExtra = ""
	if (conf.ShowMT == 1) then
		arrowType = "MT"
		arrowExtra = "target"
	end

	FPerl_MyTarget:Hide()

	for i, unit in pairs(XUnits) do
		local xunit = SpecialCaseUnit(unit)
		if (xunit) then
			if (not arrowDone and unit.type == arrowType and FPerl.SafeBool(UnitIsUnit("target", xunit..arrowExtra), false)
				and FPerl.SafeBool(UnitExists("target"), false)) then
				MoveArrow(unit)
				arrowDone = true
			end

			local icon = unit.roleIcon
			icon:Hide()
			if (unit.type == arrowType) then
				local id = (unit.type == "MTT" and unit:GetParent() or unit):GetAttribute("unit")
				if (id and GetPartyAssignment("MAINTANK", id)) then
					icon:SetTexture("Interface\\GroupFrame\\UI-Group-MainTankIcon")
					icon:Show()
				elseif (id and GetPartyAssignment("MAINASSIST", id)) then
					icon:SetTexture("Interface\\GroupFrame\\UI-Group-MainAssistIcon")
					icon:Show()
				end
				icon:ClearAllPoints()
				if (conf.MTLabels == 1) then
					icon:SetPoint("BOTTOMRIGHT", unit, "BOTTOMLEFT", 3, 1)
				else
					icon:SetPoint("BOTTOMRIGHT", -1, 1)
				end
			end
		end
	end
end

-- TargetChanged
local function TargetChanged(xunit)
	local unit, i = FPerl_MTTargets:GetAttribute("child1"), 1
	local any
	while (unit) do
		local id = unit:GetAttribute("unit")
		if (id and FPerl.SafeBool(UnitIsUnit(id, xunit), false)) then
			UpdateUnit(unit.target)
			UpdateUnit(unit.targettarget)
			any = true
			break
		end

		i = i + 1
		unit = FPerl_MTTargets:GetAttribute("child"..i)
	end

	if (any) then
		ScanForMTDups()
		CheckArrowPosition()
	end
end

-- PLAYER_TARGET_CHANGED
function Events:PLAYER_TARGET_CHANGED()
	if (FPerl_RaidHelper_Frame:IsShown()) then
		TargetChanged("player")
	end
end

-- UNIT_TARGET
function Events:UNIT_TARGET(u)
	if (FPerl_RaidHelper_Frame:IsShown() and strmatch(u, "^raid")) then
		TargetChanged(u)
	end
end

-- DoButtons
local function DoButtons(disable)
	if (disable or InCombatLockdown()) then
		FPerl_RaidHelper_Frame_TitleBar_CloseButton:Disable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleShowMT:Disable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleMTTargets:Disable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleLabels:Disable()
		FPerl_RaidHelper_Frame.corner:EnableMouse(false)
	else
		FPerl_RaidHelper_Frame_TitleBar_CloseButton:Enable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleShowMT:Enable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleMTTargets:Enable()
		FPerl_RaidHelper_Frame_TitleBar_ToggleLabels:Enable()
		FPerl_RaidHelper_Frame.corner:EnableMouse(true)
	end

	FPerl_RaidHelper_Frame_TitleBar_ToggleShowMT:SetButtonTex()
	FPerl_RaidHelper_Frame_TitleBar_ToggleMTTargets:SetButtonTex()
	FPerl_RaidHelper_Frame_TitleBar_ToggleLabels:SetButtonTex()
end

-- PLAYER_REGEN_ENABLED
function Events:PLAYER_REGEN_ENABLED()
	if (pendingTankListChange) then
		FPerl.RaidHelper.MTRosterChanged() -- rebuilds the list
	end
	DoButtons()
	FPerl_RaidHelperCheck:Show() -- its OnUpdate calls FPerl.RaidHelper.EnableDisable()
end
Events.PLAYER_ENTERING_WORLD = Events.PLAYER_REGEN_ENABLED

-- PLAYER_REGEN_DISABLED
function Events:PLAYER_REGEN_DISABLED()
	DoButtons(true)

end

-- Number of columns shown: MT targets, plus MTs and MT target's targets when enabled
local function DisplayableColumns()
	return 1 + conf.ShowMT + conf.MTTargetTargets
end

-- FPerl.RaidHelper.SetTitle
function FPerl.RaidHelper.SetTitle()
	local long = DisplayableColumns() > 1 and conf.UnitWidth >= 70
	local warriors = tankGroupFilter
	FPerl_Frame_Title:SetText(long and (warriors and FPERL_TITLE_WARRIOR_LONG or FPERL_TITLE_MT_LONG)
		or (warriors and FPERL_TITLE_WARRIOR_SHORT or FPERL_TITLE_MT_SHORT))
end

local bEdge = {	bgFile = "Interface\\AddOns\\FPerl\\Images\\FPerl_FrameBack",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 9,
		insets = { left = 3, right = 3, top = 3, bottom = 3 }
	}

-- SetVisibility
local function SetVisibility()
	if (InCombatLockdown()) then
		pendingTankListChange = true
		return
	end

	local left = 3 + (conf.MTLabels * 10)
	FPerl_RaidHelper_Frame:ClearAllPoints()
	FPerl_RaidHelper_Frame_TitleBar:ClearAllPoints()
	FPerl_MTTargets:ClearAllPoints()
	if (conf.MTListUpward == 1) then
		FPerl_RaidHelper_Frame:SetPoint("BOTTOMLEFT", FPerl_MTList_Anchor, "BOTTOMLEFT", 0, 0)
		FPerl_RaidHelper_Frame_TitleBar:SetPoint("BOTTOMLEFT", 3, 3)
		FPerl_RaidHelper_Frame_TitleBar:SetPoint("TOPRIGHT", FPerl_RaidHelper_Frame, "BOTTOMRIGHT", -3, 13)
		FPerl_MTTargets:SetAttribute("point", "BOTTOM")
		FPerl_MTTargets:SetPoint("BOTTOMLEFT", left, 13)
	else
		FPerl_RaidHelper_Frame:SetPoint("TOPLEFT", FPerl_MTList_Anchor, "TOPLEFT", 0, 0)
		FPerl_RaidHelper_Frame_TitleBar:SetPoint("TOPLEFT", 3, -3)
		FPerl_RaidHelper_Frame_TitleBar:SetPoint("BOTTOMRIGHT", FPerl_RaidHelper_Frame, "TOPRIGHT", -3, -13)
		FPerl_MTTargets:SetAttribute("point", "TOP")
		FPerl_MTTargets:SetPoint("TOPLEFT", left, -13)
	end

	local v, k = FPerl_MTTargets:GetAttribute("child1"), 1
	while (v) do
		-- We don't actually hide the MT if it's not shown, just make it unclickable and no visible content
		if (conf.ShowMT == 1) then
			if (v.hidden or not v.text:IsShown() or not v.healthBar:IsShown()) then
				v.hidden = false
				v.text:Show()
				v.healthBar:Show()
				v.healthBar.text:Show()
				v:EnableMouse(true)

				v:SetBackdrop(bEdge)

				v.target:SetPoint("TOPLEFT", v, "TOPRIGHT", 0, 0)
			end
		else
			if (not v.hidden or v.text:IsShown() or v.healthBar:IsShown()) then
				v.hidden = true
				v.text:Hide()
				v.healthBar:Hide()
				v.healthBar.text:Hide()
				v.combatIcon:Hide()
				v.warningIcon:Hide()
				v.raidIcon:Hide()
				v:EnableMouse(false)

				v:SetBackdrop(nil)

				v.target:SetPoint("TOPLEFT", v, "TOPLEFT", 0, 0)
			end
		end

		UpdateUnit(v)

		if (conf.MTTargetTargets == 1) then
			v.targettarget:Show()
		else
			v.targettarget:Hide()
		end

		local label = v.label
		if (conf.MTLabels == 1) then
			local u = v:GetAttribute("unit")
			if (u) then
				local lbl
				for i, tank in pairs(MainTanks) do
					if (tank == u) then
						lbl = i
						break
					end
				end

				label:SetText(lbl)
				label:Show()
			end
		else
			label:Hide()
		end

		k = k + 1
		v = FPerl_MTTargets:GetAttribute("child"..k)
	end
end

-- FPerl.RaidHelper.MakeTankList
function FPerl.RaidHelper.MakeTankList()
	if (InCombatLockdown()) then
		pendingTankListChange = true
		return
	else
		pendingTankListChange = nil
	end

	if (not FPerlRaidHelperDB or (conf and conf.RaidHelper == 0) or not IsInRaid()) then
		FPerl.RaidHelper.SetFrameSizes()
		return
	end

	FPerl.RaidHelper.SetTitle()
	FPerl_MyTarget:Hide()
	XGaps = 0

	if (#MainTanks == 0) then
		FPerl_RaidHelper_Frame:Hide()
	else
		FPerl_RaidHelper_Frame:Show()
	end

	-- the header picks the members itself through the filter of the tank source; setting an attribute runs its update
	FPerl_MTTargets:SetAttribute("groupFilter", tankGroupFilter)
	FPerl_MTTargets:SetAttribute("roleFilter", tankRoleFilter)
	FPerl_MTTargets:SetAttribute("unitsPerColumn", conf.MaxMainTanks)
	FPerl_MTTargets:Show()

	-- the header creates a button only for a member it lists, and a button cannot be made in combat:
	-- starting at -max + 1 and back makes it create all of them now
	if (not FPerl_MTTargets:GetAttribute("child"..conf.MaxMainTanks)) then
		local start = FPerl_MTTargets:GetAttribute("startingIndex") or 1
		FPerl_MTTargets:SetAttribute("startingIndex", 1 - conf.MaxMainTanks)
		FPerl_MTTargets:SetAttribute("startingIndex", start)
	end

	if (FPerl.NoFadeBars) then FPerl.NoFadeBars() end

	FPerl.RaidHelper.SetFrameSizes()
end

-- SetUnitSettings
local function SetUnitSettings(self)
	if (not self.roleIcon) then
		-- the MAINTANK or MAINASSIST icon of the row's unit
		self.roleIcon = self.healthBar:CreateTexture(nil, "OVERLAY")
		self.roleIcon:SetSize(12, 12)
		self.roleIcon:Hide()
	end
	self:SetWidth(conf.UnitWidth)
	self:SetHeight(conf.UnitHeight)

	if (FPerl.GetBarTexture) then
		local tex = FPerl.GetBarTexture()
		self.healthBar.tex:SetTexture(tex)

		if (not FPerl.layout or FPerl.layout.bar.background) then
			self.healthBar.bg:SetTexture(tex)
		else
			self.healthBar.bg:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
		end
	end

	self.healthBar:ClearAllPoints()
	if (conf.UnitHeight > 16) then
		self.healthBar:SetPoint("TOPLEFT", 3, -14)
		self.healthBar:SetPoint("BOTTOMRIGHT", -3, 2)
	else
		self.healthBar:SetPoint("TOPLEFT", 4, -4)
		self.healthBar:SetPoint("BOTTOMRIGHT", -4, 4)
	end

	if (FPerl.RegisterHighlight) then
		FPerl.RegisterHighlight(self, 3)
	else
		local tex = self:GetHighlightTexture()
		tex:SetVertexColor(0.86, 0.82, 0.41)
	end
end

-- onAttrChanged
local function onAttrChanged(self, name, value)
	if (name == "unit") then
		if (value) then
			UpdateUnit(self)
			UpdateUnit(self.target)
			UpdateUnit(self.targettarget)
		end
	end
end

-- FPerl.RaidHelper.MTListChildUnits
function FPerl.RaidHelper.MTListChildUnits(self)
	self.type = "MT"
	self.hidden = false
	self:SetAttribute("*type1", "target")
	FPerl.RegisterClickCastFrame(self)
	SetUnitSettings(self)

	local c1 = CreateFrame("Button", self:GetName().."Target", self, "FPerl_MTList_UnitTemplate")
	c1.type = "MTT"
	c1:SetAttribute("useparent-unit", true)
	c1:SetAttribute("unitsuffix", "target")
	c1:SetAttribute("*type1", "target")
	FPerl.RegisterClickCastFrame(c1)

	c1:SetPoint("TOPLEFT", self, "TOPRIGHT", 0, 0)
	SetUnitSettings(c1)

	local c2 = CreateFrame("Button", self:GetName().."TargetTarget", self, "FPerl_MTList_UnitTemplate")
	c2.type = "MTTT"
	c2:SetAttribute("useparent-unit", true)
	c2:SetAttribute("unitsuffix", "targettarget")
	c2:SetAttribute("*type1", "target")
	FPerl.RegisterClickCastFrame(c2)

	c2:SetPoint("TOPLEFT", c1, "TOPRIGHT", 0, 0)
	SetUnitSettings(c2)

	self.target = c1
	self.targettarget = c2

	self:SetScript("OnShow", UpdateUnit)
	c1:SetScript("OnShow", UpdateUnit)
	c2:SetScript("OnShow", UpdateUnit)

	self:SetScript("OnAttributeChanged", onAttrChanged)

	self:Show()
	c1:Show()
	c2:Show()

	tinsert(XUnits, self)
	tinsert(XUnits, c1)
	tinsert(XUnits, c2)
end

-- FPerl.RaidHelper.SetFrameSizes
function FPerl.RaidHelper.SetFrameSizes()
	if (InCombatLockdown()) then
		FPerl.AfterCombat(FPerl.RaidHelper.SetFrameSizes)
		return
	end
	conf = FPerlRaidHelperDB
	local tanks = #MainTanks

	if (FPerlRaidHelperDB) then
		SetVisibility() -- Change which of MT, MTT and MTTT we can see
		ScanForMTDups()

		if (tanks > conf.MaxMainTanks) then
			tanks = conf.MaxMainTanks
		end

		FPerl.SwitchAnchor(FPerl_MTList_Anchor, (conf.MTListUpward == 1 and "BOTTOMLEFT") or "TOPLEFT")

		if (conf) then
			FPerl_MTTargets:SetHeight((conf.UnitHeight * tanks) + (XGaps * GAP_SPACING))

			local ExtraWidth = (conf.MTLabels * 10)	-- 0 for off, 10 for on
			FPerl_RaidHelper_Frame:SetWidth(DisplayableColumns() * conf.UnitWidth + 6 + ExtraWidth)

			FPerl_RaidHelper_Frame:SetHeight((conf.UnitHeight * tanks) + (XGaps * GAP_SPACING) + 6
				+ FPerl_RaidHelper_Frame_TitleBar:GetHeight())

			FPerl.RegisterScalableFrame(FPerl_RaidHelper_Frame, FPerl_MTList_Anchor, nil, nil, conf.MTListUpward == 1)
		end
		FPerl_RaidHelper_Frame_TitleBar_Pin:SetButtonTex()

		CheckArrowPosition()
	end
end

-- FPerl.RaidHelper.ToggleMTTargets
function FPerl.RaidHelper.ToggleMTTargets()
	if (conf.MTTargetTargets == 1) then
		conf.MTTargetTargets = 0
	else
		conf.MTTargetTargets = 1
	end

	FPerl.RaidHelper.SetFrameSizes()

	FPerl_RaidHelper_Frame_TitleBar_ToggleMTTargets:SetButtonTex()
	return true
end

-- FPerl.RaidHelper.ToggleLabels
function FPerl.RaidHelper.ToggleLabels()
	if (conf.MTLabels == 1) then
		conf.MTLabels = 0
	else
		conf.MTLabels = 1
	end

	FPerl.RaidHelper.SetFrameSizes()

	FPerl_RaidHelper_Frame_TitleBar_ToggleLabels:SetButtonTex()

	return true
end

-- FPerl.RaidHelper.ToggleShowMT
function FPerl.RaidHelper.ToggleShowMT()
	if (conf.ShowMT == 1) then
		conf.ShowMT = 0
	else
		conf.ShowMT = 1
	end

	FPerl.RaidHelper.SetFrameSizes()

	FPerl_RaidHelper_Frame_TitleBar_ToggleShowMT:SetButtonTex()

	return true
end
