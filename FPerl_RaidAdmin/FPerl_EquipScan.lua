-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

-- Equipment Scan: raid members in inspect range, do they wear one item. Based on the Item Check scan of Zek and Nymbia.

FPerl.DefaultPoints.FPerl_EquipScanAnchor = {{"CENTER", "UIParent", "CENTER", 0, 0}}

tinsert(FPerl.MinimapEntries, {
	text = FPERL_MINIMENU_EQUIPSCAN,
	shown = function() return FPerl_EquipScan and not FPerl_EquipScan:IsShown() end,
	func = function() FPerl_EquipScan:Show() end,
})

local STATES = {"notequipped", "equipped", "otherzone", "outofrange", "offline"} -- list order
local TEXT = {
	equipped = FPERL_SCAN_EQUIPPED, notequipped = FPERL_SCAN_NOTEQUIPPED, offline = FPERL_SCAN_OFFLINE,
	otherzone = FPERL_SCAN_OTHERZONE, outofrange = FPERL_SCAN_OUTOFRANGE,
}
local ORDER = {}
for i, k in ipairs(STATES) do ORDER[k] = i end

local ES = {State = {}, Totals = {}}
FPerl.RaidAdmin.EquipScan = ES

local itemId -- the item being scanned, nil when stopped
local changed = {} -- names whose gear changed since their last scan
local elapsedTotal = 0
local rows = {}
local selected -- name of the selected member, for the member report
local reportLink -- the scanned item as written in reports
local typedLink -- the edit box held a link: reports use it as written
local channel = {channel = "RAID"} -- the output channel

-- ItemIdFrom: an item link, "item:123" or a plain number
local function ItemIdFrom(text)
	if (not FPerl.CanAccess(text)) then
		return
	end
	return tonumber(strmatch(text, "item:(%d+)") or strmatch(text, "^%s*(%d+)%s*$"))
end

-- Wears: the unit has the item in any of the equipment slots 1-19
local function Wears(unit)
	for slot = 1, 19 do
		if (ItemIdFrom(GetInventoryItemLink(unit, slot)) == itemId) then
			return true
		end
	end
end

-- ReportOutput: sends a scan summary or one member's result to the output channel
local function ReportOutput(msg)
	(SendChatMessage or C_ChatInfo.SendChatMessage)("<F-Perl> "..msg, channel.channel, nil, channel.index)
end

local function GetChannelList()
	local list = {}
	for _, v in ipairs({"RAID", "OFFICER", "GUILD", "PARTY", "SAY"}) do
		tinsert(list, {display = _G["CHAT_MSG_"..v], channel = v})
	end
	for i = 1, 10 do
		local id, name = GetChannelName(i)
		if (name and id ~= 0) then
			tinsert(list, {display = name, channel = "CHANNEL", index = id})
		end
	end
	return list
end

function ES.UpdateButtons()
	local known = ES.State[selected]
	FPerl_EquipScanReport:SetEnabled(next(ES.State) ~= nil and IsInRaid())
	FPerl_EquipScanReportPlayer:SetEnabled(known == "equipped" or known == "notequipped")
	FPerl_EquipScanChannel:SetText(channel.display or _G["CHAT_MSG_"..channel.channel] or channel.channel)
end

function ES.NextChannel()
	local list = GetChannelList()
	local nextIndex = 1
	for i, v in ipairs(list) do
		if (v.channel == channel.channel and v.index == channel.index) then
			nextIndex = i % #list + 1
		end
	end
	channel = list[nextIndex]
	ES.UpdateButtons()
end

function ES.Report()
	local t = ES.Totals
	if (not reportLink or not next(ES.State)) then
		return
	end
	if (t.outofrange == 0 and t.otherzone == 0 and t.notequipped == 0) then
		if (t.offline == 0) then
			ReportOutput(format(FPERL_SCAN_REPORT_ALLEQUIPPED, reportLink))
		else
			ReportOutput(format(FPERL_SCAN_REPORT_ALLEQUIPPEDOFF, reportLink, t.offline))
		end
		return
	end
	local msg = reportLink.." "
	local function Out(txt, num)
		if (num > 0) then
			msg = msg..format(txt, num)
		end
	end
	Out(FPERL_SCAN_REPORT_EQUIPPED, t.equipped)
	Out(FPERL_SCAN_REPORT_NOTEQUIPPED, t.notequipped)
	Out(FPERL_SCAN_REPORT_OFFLINE, t.offline)
	Out(FPERL_SCAN_REPORT_UNCHECKED, t.outofrange + t.otherzone)
	ReportOutput(msg)
end

function ES.ReportPlayer()
	local state = ES.State[selected]
	if (state == "equipped") then
		ReportOutput(format(FPERL_SCAN_REPORT_PEQUIPPED, selected, reportLink))
	elseif (state == "notequipped") then
		ReportOutput(format(FPERL_SCAN_REPORT_PNOTEQUIPPED, selected, reportLink))
	end
end

local function Show()
	local list = {}
	for name, state in pairs(ES.State) do
		tinsert(list, {name = name, state = state})
	end
	sort(list, function(a, b)
		if (a.state ~= b.state) then
			return ORDER[a.state] < ORDER[b.state]
		end
		return a.name < b.name
	end)
	local parent = FPerl_EquipScanscrolllist
	for i, v in ipairs(list) do
		local row = rows[i]
		if (not row) then
			row = CreateFrame("Button", nil, parent)
			row:SetSize(255, 12)
			row:SetPoint("TOPLEFT", 0, -(i - 1) * 12)
			row.text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
			row.text:SetPoint("LEFT")
			row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
			row:SetScript("OnClick", function(self) ES.Select(self.name) end)
			rows[i] = row
		end
		row.name = v.name
		row.text:SetFormattedText("%s - %s", v.name, TEXT[v.state])
		if (v.name == selected) then
			row:LockHighlight()
		else
			row:UnlockHighlight()
		end
		row:Show()
	end
	for i = #list + 1, #rows do
		rows[i]:Hide()
	end
	local t = ES.Totals
	FPerl_EquipScantotals:SetFormattedText(FPERL_SCAN_TOTALS, t.equipped or 0, t.notequipped or 0, t.outofrange or 0,
		t.otherzone or 0, t.offline or 0)
	ES.UpdateButtons()
end

function ES.Select(name)
	selected = (selected ~= name) and name or nil
	Show()
end

-- Scan: one pass over the raid or party. A member known to wear or not wear the item is read again only after
-- UNIT_INVENTORY_CHANGED; the others are tried again every pass, so a member who comes into range is picked up.
local function Scan()
	local zone = GetRealZoneText()
	local totals = {equipped = 0, notequipped = 0, offline = 0, otherzone = 0, outofrange = 0}
	local old, state = ES.State, {}
	local raid = IsInRaid()
	-- In a party: the player and the party units. The party API has no zone, so a member out of range is "outofrange".
	for i = 1, GetNumGroupMembers() do
		local name, rzone, unit
		if (raid) then
			name, _, _, _, _, _, rzone = GetRaidRosterInfo(i)
			unit = "raid"..i
		else
			unit = i == 1 and "player" or "party"..(i - 1)
			name, rzone = UnitName(unit), zone
		end
		if (FPerl.CanAccess(name)) then
			local s = old[name]
			if ((s ~= "equipped" and s ~= "notequipped") or changed[name]) then
				if (not UnitIsConnected(unit)) then
					s = "offline"
				elseif (unit == "player" or CheckInteractDistance(unit, 1)) then
					s = Wears(unit) and "equipped" or "notequipped"
					changed[name] = nil
				elseif (FPerl.IsSecret(rzone) or rzone ~= zone) then
					s = "otherzone"
				else
					s = "outofrange"
				end
			end
			state[name] = s
			totals[s] = totals[s] + 1
		end
	end
	ES.State, ES.Totals = state, totals
	FPerl_EquipScaninfo:SetFormattedText(FPERL_SCAN_RUNNING, totals.outofrange)
	Show()
end

local function Stop()
	itemId = nil
	FPerl_EquipScan:UnregisterEvent("UNIT_INVENTORY_CHANGED")
	FPerl_EquipScan:UnregisterEvent("UNIT_MODEL_CHANGED")
	FPerl_EquipScan:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
	FPerl_EquipScanStart:SetText(FPERL_SCAN_START)
	FPerl_EquipScaninfo:SetText("")
end

function ES.Toggle()
	if (itemId) then
		Stop()
		return
	end
	local text = FPerl_EquipScanEdit:GetText()
	itemId = ItemIdFrom(text)
	if (not itemId) then
		FPerl_EquipScaninfo:SetText(FPERL_SCAN_NOITEM)
		return
	end
	local _, link = C_Item.GetItemInfo(itemId)
	typedLink = strsub(text, 1, 1) == "|"
	reportLink = typedLink and text or link or "item:"..itemId
	selected = nil
	ES.State, ES.Totals = {}, {}
	changed = {}
	elapsedTotal = 0.5 -- the first pass at the next update
	FPerl_EquipScan:RegisterEvent("UNIT_INVENTORY_CHANGED")
	FPerl_EquipScan:RegisterEvent("UNIT_MODEL_CHANGED")
	FPerl_EquipScan:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	FPerl_EquipScanStart:SetText(FPERL_SCAN_STOP)
end

function FPerl.RaidAdmin.EquipScanInit(self)
	self:OnBackdropLoaded()
	self:SetBackdropColor(0, 0, 0, 0.8)
	self:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
	self:RegisterForDrag("LeftButton")
	FPerl.RegisterScalableFrame(self, FPerl_EquipScanAnchor)

	FPerl_EquipScanStart:SetText(FPERL_SCAN_START)
	FPerl_EquipScanReport:SetText(FPERL_SCAN_REPORT)
	FPerl_EquipScanReportPlayer:SetText(FPERL_SCAN_REPORTPLAYER)
	ES.UpdateButtons()

	self:SetScript("OnEvent", function(_, event, arg1)
		if (event == "GET_ITEM_INFO_RECEIVED") then
			-- The item cache was cold when the scan started: the link is known now. arg1 is the item id.
			if (arg1 == itemId and not typedLink) then
				local _, link = C_Item.GetItemInfo(itemId)
				reportLink = link or reportLink
			end
			return
		end
		local unit = arg1
		local name = unit and UnitName(unit)
		if (FPerl.CanAccess(name)) then
			changed[name] = true
		end
	end)
	self:SetScript("OnUpdate", function(_, elapsed)
		if (not itemId) then
			return
		end
		elapsedTotal = elapsedTotal + elapsed
		if (elapsedTotal < 0.5) then
			return
		end
		elapsedTotal = 0
		if (not InCombatLockdown()) then
			Scan()
		end
	end)

	-- A shift-clicked item goes into the edit box while it has focus.
	local function Insert(link)
		if (link and FPerl_EquipScanEdit:HasFocus()) then
			FPerl_EquipScanEdit:SetText(link)
		end
	end
	if (ChatFrameUtil and ChatFrameUtil.InsertLink) then
		hooksecurefunc(ChatFrameUtil, "InsertLink", Insert)
	elseif (ChatEdit_InsertLink) then
		hooksecurefunc("ChatEdit_InsertLink", Insert)
	end

	SlashCmdList["FPERLEQUIPSCAN"] = function() self:Show() end
	SLASH_FPERLEQUIPSCAN1 = "/fpscan"

	FPerl.RaidAdmin.EquipScanInit = nil
end
