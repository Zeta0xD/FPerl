-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

local AddonName = ...

FPerl.DefaultPoints.FPerl_AdminFrameAnchor = {{"CENTER", "UIParent", "CENTER", 0, 0}}
FPerl.DefaultPoints.FPerl_RosterTextAnchor = {{"CENTER", "UIParent", "CENTER", 0, -270}}

local function MenuEntry(text, frameName)
	tinsert(FPerl.MinimapEntries, {
		text = text,
		shown = function() return _G[frameName] and not _G[frameName]:IsShown() end,
		func = function() _G[frameName]:Show() end,
	})
end
MenuEntry(FPERL_MINIMENU_RAIDAD, "FPerl_AdminFrame")
MenuEntry(FPERL_MINIMENU_ROSTERTEXT, "FPerl_RosterText")

local SavedRoster -- the roster being loaded, nil when no load runs
local Pending -- the last move: {name, group (before the move), time}, until the client reports it
local LOAD_TIMEOUT = 5 -- seconds a move may stay unreported before the load stops

-- AdminCommands
local function AdminCommands(msg)
	local args = {}
	for value in string.gmatch(msg, "[^ ]+") do
		tinsert(args, value)
	end
	if (args[1]) then
		args[1] = string.lower(args[1])
	end

	if (not args[1]) then
			FPerl_AdminFrame:Show()
	else
		if (not FPerl.RaidAdmin.AdminCommands[args[1]] or not FPerl.RaidAdmin.AdminCommands[args[1]](args[2], args[3], args[4])) then
			FPerl.RaidAdmin.AdminCommands.help()
		end
	end
end

-- DefaultVar
local function DefaultVar(name, value)
	if (FPerlRaidAdminDB[name] == nil or (type(value) ~= type(FPerlRaidAdminDB[name]))) then
		FPerlRaidAdminDB[name] = value
	end
end

-- Defaults
local function Defaults()

	if (not FPerlRaidAdminDB) then
		FPerlRaidAdminDB = {}
	end

	DefaultVar("AutoHideShow",	1)
	DefaultVar("SavedRosters",	{})
	DefaultVar("Transparency",	0.8)

	FPerlRaidAdminDB.Scale_ItemCheck = nil
	FPerlRaidAdminDB.Scale_Admin = nil
end

-- FPerl.RaidAdmin.AdminOnLoad
function FPerl.RaidAdmin.AdminOnLoad(self)
	self:RegisterForDrag("LeftButton")

	FPerlRaidAdminDB = { }

	SlashCmdList["FPERLRAIDADMIN"] = AdminCommands
	SLASH_FPERLRAIDADMIN1 = "/rad"
	SLASH_FPERLRAIDADMIN2 = "/fpadmin"

	self:RegisterEvent("ADDON_LOADED")
	self:RegisterEvent("GROUP_ROSTER_UPDATE")

	self:OnBackdropLoaded()
	self:SetBackdropColor(0, 0, 0, 1)
	self:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)

	self.Expand = function()
		FPerl_AdminFrame_Controls:Show()
		FPerl_AdminFrame_TitleBar_LockOpen:Show()
		self:SetWidth(140)
		self:SetHeight(150)
	end

	self.Collapse = function()
		FPerl_AdminFrame_Controls:Hide()
		FPerl_AdminFrame_TitleBar_LockOpen:Hide()
		self:SetWidth(140)
		self:SetHeight(18)
	end
	self:SetScript("OnEvent", FPerl.RaidAdmin.AdminOnEvent)

	FPerl.RaidAdmin.AdminOnLoad = nil
end

-- AdminStartup
local function AdminStartup(self)
	FPerl.MigrateSavedNames(AddonName)
	Defaults()
	FPerl_AdminFrame_TitleBar_Pin:SetButtonTex()

	FPerl.RaidAdmin.AdminSetupFrames()

	FPerl.RegisterScalableFrame(self, FPerl_AdminFrameAnchor)
	self.corner:SetParent(FPerl_AdminFrame_Controls)

	self:SetWidth(140)
	self:SetHeight(18)

	AdminStartup = nil
end

-- SetupFrameSimple: FPerl.RaidHelper.SetupFrameSimple defaults alpha to 0.8, this one to 1
local function SetupFrameSimple(self, alpha)
	self:OnBackdropLoaded()
	self:SetBackdropColor(0, 0, 0, alpha or 1)
	self:SetBackdropBorderColor(0.5, 0.5, 0.5, alpha or 1)
end

-- FPerl.RaidAdmin.AdminSetupFrames()
function FPerl.RaidAdmin.AdminSetupFrames()
	SetupFrameSimple(FPerl_AdminFrame)

	FPerl_AdminFrame:SetAlpha(FPerlRaidAdminDB.Transparency)

	FPerl.RaidAdmin.AdminSetupFrames = nil
end

-- Help
local function Help()
	FPerl.Message("/rad [save | load name] [auto]")
end

-- FPerl.RaidAdmin.AdminCheckMyRank
function FPerl.RaidAdmin.AdminCheckMyRank()
	if (FPerlRaidAdminDB.AutoHideShow == 1) then
		if (IsInRaid()) then
			local me = UnitName("player")
			for i = 1, GetNumGroupMembers() do
				local name, rank = GetRaidRosterInfo(i)
				if (name == me) then
					if (rank > 0) then
						FPerl_AdminFrame:Show()
					else
						FPerl_AdminFrame:Hide()
					end
					break
				end
			end
		else
			FPerl_AdminFrame:Hide()
		end
	end
end

-- ToggleAuto
local function ToggleAuto()
	if (FPerlRaidAdminDB.AutoHideShow == 1) then
		FPerlRaidAdminDB.AutoHideShow = 0
	else
		FPerlRaidAdminDB.AutoHideShow = 1
	end
	FPerl.RaidAdmin.AdminCheckMyRank()
	return true
end

-- FPerl.RaidAdmin.SaveRoster
function FPerl.RaidAdmin.SaveRoster(saveName)

	if (not saveName or saveName == "") then
		local hours, mins = GetGameTime()
		saveName = format("%02d:%02d", hours, mins)
	end

	local Roster = {}

	for i = 1, GetNumGroupMembers() do
		local name, _, subgroup, _, _, fileName = GetRaidRosterInfo(i)
		if (name) then
			Roster[name] = {group = subgroup, class = fileName}
		end
	end

	if (not FPerlRaidAdminDB.SavedRosters) then
		FPerlRaidAdminDB.SavedRosters = {}
	end
	FPerlRaidAdminDB.SavedRosters[saveName] = Roster

	FPerl.Message(format(FPERL_SAVED_ROSTER, saveName))

	return true
end

-- FPerl.RaidAdmin.CanMoveMembers
-- The leader and assistants may move members (Blizzard_RaidUI's RaidGroupButton_OnDragStart); no move in combat.
function FPerl.RaidAdmin.CanMoveMembers()
	return (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) and not InCombatLockdown()
end

local function MemberGroup(name)
	for i = 1, GetNumGroupMembers() do
		local n, _, subgroup = GetRaidRosterInfo(i)
		if (n == name) then
			return subgroup
		end
	end
end

-- NextMove
-- The first saved member, in raid order, not in its saved group: into that group if it has room, else swapped with
-- one of its members who is misplaced or not saved, one whose saved group is the mover's own first. A placed member is
-- never moved again, so each move places one more. Returns mover, swap partner (nil for a move into room), or nil.
local function NextMove()
	local members, count, present = {}, {}, {}
	for i = 1, GetNumGroupMembers() do
		local name, _, subgroup, _, _, class = GetRaidRosterInfo(i)
		if (name) then
			local saved = SavedRoster[name]
			tinsert(members, {index = i, name = name, group = subgroup, class = class, want = saved and saved.group, free = not saved})
			count[subgroup] = (count[subgroup] or 0) + 1
			present[name] = true
		end
	end
	-- A saved player not in the raid gives the place to an unsaved member of the same class. Saved names in name order,
	-- members in raid order, so the pairing is the same at every step.
	local absent = {}
	for name, saved in pairs(SavedRoster) do
		if (not present[name]) then
			tinsert(absent, name)
		end
	end
	sort(absent)
	for _, name in ipairs(absent) do
		local saved = SavedRoster[name]
		for _, m in ipairs(members) do
			if (m.free and saved.class and m.class == saved.class) then
				m.free = nil
				m.want = saved.group
				break
			end
		end
	end
	for _, m in ipairs(members) do
		if (m.want and m.want ~= m.group) then
			if ((count[m.want] or 0) < 5) then
				return m
			end
			local other
			for _, o in ipairs(members) do
				if (o.group == m.want and o.want ~= m.want) then
					if (o.want == m.group) then
						return m, o
					end
					other = other or o
				end
			end
			if (other) then
				return m, other
			end
		end
	end
end

-- LoadStep
-- Makes one move; the next waits for GROUP_ROSTER_UPDATE showing it, since the client answers after a server round trip.
local function LoadStep()
	local m, other
	if (FPerl.RaidAdmin.CanMoveMembers()) then
		m, other = NextMove()
	end
	if (not m) then
		FPerl.RaidAdmin.StopLoad()
		return
	end
	Pending = {name = m.name, group = m.group, time = GetTime()}
	C_Timer.After(LOAD_TIMEOUT + 0.1, FPerl.RaidAdmin.LoadTimeout) -- a timer, so the timeout also runs while the admin frame is hidden
	if (other) then
		SwapRaidSubgroup(m.index, other.index)
	else
		SetRaidSubgroup(m.index, m.want)
	end
end

-- FPerl.RaidAdmin.AdminOnEvent
function FPerl.RaidAdmin.AdminOnEvent(self, event, ...)
	FPerl.RaidAdmin.AdminCheckMyRank()

	if (event == "GROUP_ROSTER_UPDATE") then
		FPerl_AdminFrame_Controls:Details()

		-- Other roster changes fire this too: step only once the pending move shows, so a swap is not sent twice.
		if (Pending and MemberGroup(Pending.name) ~= Pending.group) then
			LoadStep()
		end

	elseif (event == "ADDON_LOADED") then
		local addon = ...

		if (addon == AddonName) then
			AdminStartup(self)

			self:UnregisterEvent(event)
		end
	end
end

-- FPerl.RaidAdmin.LoadTimeout
function FPerl.RaidAdmin.LoadTimeout()
	if (Pending and GetTime() > Pending.time + LOAD_TIMEOUT) then
		FPerl.RaidAdmin.StopLoad()
	end
end

-- FPerl.RaidAdmin.LoadRoster
function FPerl.RaidAdmin.LoadRoster(loadName)
	if (not FPerlRaidAdminDB.SavedRosters) then
		return
	end

	SavedRoster = FPerlRaidAdminDB.SavedRosters[loadName]
	if (not SavedRoster and loadName) then
		local lower = string.lower(loadName)
		for name, roster in pairs(FPerlRaidAdminDB.SavedRosters) do
			if (string.lower(name) == lower) then
				SavedRoster = roster
				break
			end
		end
	end
	if (SavedRoster) then
		FPerl_AdminFrame_Controls_StopLoad:Show()
		FPerl_AdminFrame_Controls_LoadRoster:Hide()
		LoadStep()
	else
		if (not loadName) then
			FPerl.Message(FPERL_NO_ROSTER_NAME_GIVEN)
		else
			FPerl.Message(format(FPERL_NO_ROSTER_CALLED, loadName))
		end
	end

	return true
end

-- FPerl.RaidAdmin.StopLoad
function FPerl.RaidAdmin.StopLoad()
	FPerl_AdminFrame_Controls_StopLoad:Hide()
	FPerl_AdminFrame_Controls_LoadRoster:Show()

	Pending = nil
	SavedRoster = nil

	FPerl_AdminFrame_Controls:Details()
end

function FPerl.Message(...)
	DEFAULT_CHAT_FRAME:AddMessage(FPERL_MSG_PREFIX.."- "..format(...))
end

FPerl.RaidAdmin.AdminCommands = {
	save = FPerl.RaidAdmin.SaveRoster,
	load = FPerl.RaidAdmin.LoadRoster,
	auto = ToggleAuto,
	help = Help
}

-- FPerl.RaidAdmin.AdminCountDifferences
function FPerl.RaidAdmin.AdminCountDifferences(rosterName)
	if (not FPerlRaidAdminDB.SavedRosters) then
		return
	end

	local count = 0

	local roster = FPerlRaidAdminDB.SavedRosters[rosterName]
	if (roster) then
		for i = 1, GetNumGroupMembers() do
			local name, _, subgroup = GetRaidRosterInfo(i)
			if (roster[name]) then
				if (roster[name].group ~= subgroup) then
					count = count + 1
				end
			else
				count = count + 1
			end
		end

		return count
	end
end

function FPerl.RaidAdmin.AdminControlsOnLoad(self)
	self.Details = function(self)
		local name = FPerl_AdminFrame_Controls_Edit:GetText()
		local diff
		if (name) then
			diff = FPerl.RaidAdmin.AdminCountDifferences(name)
		end

		if (diff) then
			FPerl_AdminFrame_Controls_DetailsText:SetFormattedText(FPERL_ADMIN_DIFFERENCES, diff)
			FPerl_AdminFrame_Controls_Details:Show()
		else
			FPerl_AdminFrame_Controls_Details:Hide()
		end
	end

	self.MakeList = function(self)
		local index = 1
		local line = 1
		local find = FPerl_AdminFrame_Controls_Edit:GetText()

		local Offset = FPerl_AdminFrame_Controls_RosterScrollBarScrollBar:GetValue() + 1
		for name, roster in pairs(FPerlRaidAdminDB.SavedRosters) do
			if (index >= Offset) then
				local f = _G["FPerl_AdminFrame_Controls_Roster"..line]
				if (f) then
					if (name == find) then
						f:LockHighlight()
					else
						f:UnlockHighlight()
					end
					f:SetText(name)
					f:Show()
				end
				line = line + 1
			end
			index = index + 1
		end
		for i = line, 5 do
			local f = _G["FPerl_AdminFrame_Controls_Roster"..i]
			if (f) then
				f:SetText("")
				f:UnlockHighlight()
				f:Hide()
			end
		end

		if (FauxScrollFrame_Update(FPerl_AdminFrame_Controls_RosterScrollBar, index - 1, 5, 1)) then
			FPerl_AdminFrame_Controls_RosterScrollBar:Show()
		else
			FPerl_AdminFrame_Controls_RosterScrollBar:Hide()
		end

		FPerl_AdminFrame_Controls:Details()
	end

	self.Validate = function(self)
		FPerl_AdminFrame.Valid = false
		FPerl_AdminFrame_Controls_LoadRoster:Disable()
		FPerl_AdminFrame_Controls_DeleteRoster:Disable()

		local index = 1
		local line = 1
		local find = FPerl_AdminFrame_Controls_Edit:GetText()
		local Offset = FPerl_AdminFrame_Controls_RosterScrollBarScrollBar:GetValue()
			for name, roster in pairs(FPerlRaidAdminDB.SavedRosters) do
				if (index - 1 >= Offset) then
					local f = _G["FPerl_AdminFrame_Controls_Roster"..line]
					if (not f) then
						break
					end
					if (name == find) then
						f:LockHighlight()
						FPerl_AdminFrame.Valid = true
						if (FPerl.RaidAdmin.CanMoveMembers()) then
							FPerl_AdminFrame_Controls_LoadRoster:Enable()
						end
						FPerl_AdminFrame_Controls_DeleteRoster:Enable()
					else
						f:UnlockHighlight()
					end
				line = line + 1
			end
		   index = index + 1
		end
	end
end
