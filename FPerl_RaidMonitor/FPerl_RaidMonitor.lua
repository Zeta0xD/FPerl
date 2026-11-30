-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

FPerl.DefaultPoints.FPerl_RaidMonitor_Anchor = {{"CENTER", "UIParent", "CENTER", 0, 0}}

-- FPerl.RaidMonitor.Enable(on): on is 1 or false; SetFrameSizes shows the monitor only in a raid and defers in combat
function FPerl.RaidMonitor.Enable(on)
	FPerlRaidMonitorDB.enabled = on
	FPerl_RaidMonitor_Frame:SetFrameSizes()
end

tinsert(FPerl.MinimapEntries, {
	text = FPERL_MINIMENU_CASTMON,
	shown = function() return FPerl_RaidMonitor_Frame and not FPerl_RaidMonitor_Frame:IsShown() end,
	func = function() FPerl.RaidMonitor.Enable(1) end,
})

-- SlashCmdList.FPERLMON(): /fpmon toggles the monitor in a raid; outside one it enables it for the next raid
SlashCmdList["FPERLMON"] = function()
	if (not IsInRaid()) then
		FPerl.RaidMonitor.Enable(1)
		DEFAULT_CHAT_FRAME:AddMessage(FPERL_RAID_MONITOR_RAIDONLY)
	else
		FPerl.RaidMonitor.Enable(not FPerl_RaidMonitor_Frame:IsShown() and 1)
	end
end
SLASH_FPERLMON1 = "/fpmon"

local cast
local MonUnits = {}			-- Fixed list of all monitor units
local TableUnits = {}			-- Dynamic list of units indexed by raid id, changed on attr change
FPerlRaidMonitorDB = {}
local config = FPerlRaidMonitorDB

local GetNumGroupMembers = GetNumGroupMembers

local castColours = {
	main    = {r = 1.0, g = 0.7, b = 0.0},
	channel = {r = 0.0, g = 1.0, b = 0.0},
	success = {r = 0.0, g = 1.0, b = 0.0},
	failure = {r = 1.0, g = 0.0, b = 0.0}
}

-- FPerl.RaidMonitor.OnLoad
function FPerl.RaidMonitor.OnLoad(self)
	cast = self
	FPerl.RaidMonitor.Init(self)

	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	self:RegisterEvent("GROUP_ROSTER_UPDATE")
	self:SetScript("OnEvent", FPerl.RaidMonitor.OnEvent)
	self:SetScript("OnUpdate", self.OnUpdate)

	if (FPerl.RegisterPerlFrames) then
		FPerl.RegisterPerlFrames(FPerl_RaidMonitor_Frame)
	end

	FPerl.RegisterScalableFrame(self, FPerl_RaidMonitor_Anchor)

	FPerl.RaidMonitor.OnLoad = nil
end

-- ScaleBarColour
local function ScaleBarColour(self, perc, cOrder)
	if (not cOrder) then
		cOrder = "rgb"
	end

	local c = {0, 0, 0}
	if (perc < 0.5) then
		c[strfind(cOrder, "r")] = 1
		c[strfind(cOrder, "g")] = 2 * perc
		c[strfind(cOrder, "b")] = 0
	else
		c[strfind(cOrder, "r")] = 2 * (1 - perc)
		c[strfind(cOrder, "g")] = 1
		c[strfind(cOrder, "b")] = 0
	end

	self:SetStatusBarColor(unpack(c))
	self.bg:SetVertexColor(c[1], c[2], c[3], 0.5)
end

-- CastBar_OnUpdate
local function CastBar_OnUpdate(self)
	if (self.casting) then
		local status = GetTime()
		if (status > self.maxValue) then
			self.castBar:SetStatusBarColor(castColours.success.r, castColours.success.g, castColours.success.b)
			self.casting = nil

			status = self.maxValue
			self.castBar:SetValue(status)

			self.fadeOut = 1
			return
		end
		self.castBar:SetValue(status)

		local sparkPosition = ((status - self.startTime) / (self.maxValue - self.startTime)) * self.castBar:GetWidth()
		if ( sparkPosition < 0 ) then
			sparkPosition = 0
		end
		self.castBar.spark:SetPoint("CENTER", self.castBar, "LEFT", sparkPosition, 1)

	elseif (self.channeling) then
		local time = GetTime()
		if (time >= self.endTime) then
			FPerl.RaidMonitor.ChannelDone(self)
			return
		end
		local barValue = self.startTime + (self.endTime - time)
		self.castBar:SetValue( barValue )

		local sparkPosition = ((barValue - self.startTime) / (self.endTime - self.startTime)) * self.castBar:GetWidth()
		self.castBar.spark:SetPoint("CENTER", self.castBar, "LEFT", sparkPosition, 1)

	elseif (self.fadeOut) then
		local alpha = self.castBar:GetAlpha() - (CASTING_BAR_ALPHA_STEP or 0.02)
		if (alpha > 0) then
			self.castBar:SetAlpha(alpha)
			self.bar.name:SetAlpha(1 - alpha)
			self.bar.name:Show()
		else
			self.bar.name:SetAlpha(1)
			self.bar.name:Show()
			self.fadeOut = nil
			self.castBar:Hide()
		end
	end
end

-- UpdateTarget
local function UpdateTarget(self)
	local id = SecureButton_GetUnit(self)
	if (id) then
		local subid = strmatch(id, "^(raid%d+)")
		if (FPerl.SafeBool(UnitIsUnit("player", subid), false)) then
			id = "target"
		end

		local name, reason
		if (not UnitIsConnected(subid)) then
			reason = FPERL_LOC_OFFLINE
		elseif (UnitIsDead(subid)) then
			reason = FPERL_LOC_DEAD
		elseif (UnitIsGhost(subid)) then
			reason = FPERL_LOC_GHOST
		elseif (not UnitIsVisible(subid)) then
			reason = FPERL_LOC_OOR
		else
			name = UnitName(id)
			if (not name) then
				reason = FPERL_NO_TARGET
			end
		end

		if (not name) then
			self.statusBar.name:SetText(reason)
			self.statusBar.name:SetTextColor(0.5, 0.5, 0.5)

			self.statusBar:SetMinMaxValues(0, 1)
			self.statusBar:SetValue(0)
			self.statusBar:SetStatusBarColor(0, 0, 0)
			self.statusBar.bg:SetVertexColor(0, 0, 0, 0.5)
		else
			self.statusBar.name:SetText(name)
			if (FPerl.SafeBool(UnitIsUnit("target", id), false)) then
				self.statusBar.name:SetTextColor(0, 1, 0)
			else
				self.statusBar.name:SetTextColor(0.5, 0.5, 0.5)
			end

			-- secret health goes straight into the bar
			local hp, hpMax = UnitHealth(id), UnitHealthMax(id)
			if (FPerl.CanAccess(hp)) then
				hp = UnitIsGhost(id) and 1 or (UnitIsDead(id) and 0 or hp)
			end
			self.statusBar:SetMinMaxValues(0, hpMax)
			self.statusBar:SetValue(hp)

			local _, class = UnitClass(id)
			if (class and FPerl.CanAccess(class)) then
				local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
				if (c) then
					self.statusBar:SetStatusBarColor(c.r, c.g, c.b)
					self.statusBar.bg:SetVertexColor(c.r, c.g, c.b, 0.5)
				end
			end
		end
	end
end

-- UpdateUnit
local function UpdateUnit(self)
	local id = SecureButton_GetUnit(self)
	if (id) then
		-- full "First Last" display name (FPerl.UnitFullName)
		self.bar.name:SetText(FPerl.UnitFullName(id))

		self.powerType = UnitPowerType(id)
		self.mana, self.manaMax = UnitPower(id), UnitPowerMax(id)
		self.bar:SetMinMaxValues(0, self.manaMax)
		self.bar:SetValue(self.mana)

		if (UnitInParty(id)) then
			self.groupedIcon:Show()
		else
			self.groupedIcon:Hide()
		end

		if (not UnitIsConnected(id) or UnitIsDeadOrGhost(id) or not UnitIsVisible(id)) then
			self.bar:SetStatusBarColor(0.5, 0.5, 0.5)
			self.bar.bg:SetVertexColor(0.5, 0.5, 0.5, 0.5)
		elseif (FPerl.CanAccess(self.mana) and FPerl.CanAccess(self.manaMax) and self.manaMax > 0) then
			ScaleBarColour(self.bar, self.mana / self.manaMax, "rbg")
		else
			-- secret power cannot be graded, use the mana colour
			self.bar:SetStatusBarColor(0, 0, 1)
			self.bar.bg:SetVertexColor(0, 0, 1, 0.5)
		end

		local _, class = UnitClass(id)
		if (class and FPerl.CanAccess(class)) then
			local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
			if (c) then
				self.bar.name:SetTextColor(c.r, c.g, c.b)
			end
		end

		UpdateTarget(self.target)
	end
end

-- UpdateAllUnits()
local function UpdateAllUnits()
	for k, v in pairs(MonUnits) do
		UpdateUnit(v)
	end
end

-- SetTableUnit(value, self)
local function SetTableUnit(value, self)
	for k, v in pairs(TableUnits) do
		if (v == self) then
			TableUnits[k] = nil
			break
		end
	end

	TableUnits[value] = self
end

-- onAttrChanged
local function onAttrChanged(self, name, value)
	if (name == "unit") then
		if (value) then
			SetTableUnit(value, self)
			UpdateUnit(self)
		end
	end
end

-- FPerl.RaidMonitor.CastMonChildUnits
function FPerl.RaidMonitor.CastMonChildUnits(self)
	self.mana, self.manaMax = 1, 1

	self:SetScript("OnShow", UpdateUnit)
	FPerl.RegisterHighlight(self, 3)
	FPerl.RegisterClickCastFrame(self)
	FPerl.RegisterClickCastFrame(self.target)

	self:SetScript("OnAttributeChanged", onAttrChanged)

	local _, class = UnitClass("player")
	if (class == "DRUID") then
		self:SetAttribute("type2", "spell")
		self:SetAttribute("spell2", FPERL_MONITOR_INNERVATE)
	elseif (class == "SHAMAN") then
		self:SetAttribute("type2", "spell")
		self:SetAttribute("spell2", FPERL_MONITOR_MANATIDE)
	end

	self.target:SetWidth(config.TargetWidth)
	self.target:SetHeight(config.UnitHeight)

	tinsert(MonUnits, self)
end

-- FPerl.RaidMonitor.OnEvent
function FPerl.RaidMonitor.OnEvent(self, event, ...)
	local e = self[event]
	if (e) then
		e(self, ...)
	end
end

-- FPerl.RaidMonitor.MonitorMakeAction
function FPerl.RaidMonitor.MonitorMakeAction(self, str, type)
	if (str == "target") then
		return FPERL_MONITOR_CLICKTARGET
	elseif (str == "spell") then
		local b
		if (type == 1) then
			b = "LeftButton"
		else
			b = "RightButton"
		end
		local spell = SecureButton_GetModifiedAttribute(self, "spell", b)
		if (spell) then
			return string.format(FPERL_MONITOR_CLICKCAST, spell)
		end
	end
end

-- FPerl.RaidMonitor.Init
function FPerl.RaidMonitor.Init(self)
	self.updateTimer = 0

	-- cast:DoButtons
	function cast:DoButtons(disable)
		if (disable or InCombatLockdown()) then
			self.Buttons.Close:Disable()
			self.corner:EnableMouse(false)
		else
			self.Buttons.Close:Enable()
			self.corner:EnableMouse(true)
		end

		self.Buttons.Pin:SetButtonTex()
	end

	-- cast:GROUP_ROSTER_UPDATE
	function cast:GROUP_ROSTER_UPDATE()
		if (not config.classes) then
			return		-- config is still the placeholder until PLAYER_ENTERING_WORLD
		end
		self:SetFrameSizes()

		if (self:IsShown()) then
			UpdateAllUnits()
		end
	end

	-- UpdatePower(self, unit): UNIT_POWER_FREQUENT and UNIT_MAXPOWER
	local function UpdatePower(self, unit)
		if (not unit or not strfind(unit, "^raid%d+$")) then
			return
		end
		local u = TableUnits[unit]
		if (u) then
			local id = SecureButton_GetUnit(u)
			if (id) then
				u.powerType = UnitPowerType(id)
				u.mana, u.manaMax = UnitPower(id), UnitPowerMax(id)
				u.bar:SetMinMaxValues(0, u.manaMax)
				u.bar:SetValue(u.mana)
				if (FPerl.CanAccess(u.mana) and FPerl.CanAccess(u.manaMax) and u.manaMax > 0) then
					ScaleBarColour(u.bar, u.mana / u.manaMax, "rbg")
				end
			end
		end
	end
	cast.UNIT_POWER_FREQUENT = UpdatePower
	cast.UNIT_MAXPOWER = UpdatePower

	-- cast:PLAYER_REGEN_DISABLED
	function cast:PLAYER_REGEN_DISABLED()
		self:DoButtons(true)
	end

	-- cast:PLAYER_REGEN_ENABLED
	function cast:PLAYER_REGEN_ENABLED()
		self:DoButtons()
	end

	-- cast:PLAYER_ENTERING_WORLD
	function cast:PLAYER_ENTERING_WORLD()
		FPerl.MigrateSavedNames("FPerl_RaidMonitor")
		config = FPerlRaidMonitorDB
		self:Vars()
		self:DoButtons()
		self:SetupAlpha()

		-- The header is protected: set it up now, or after combat
		FPerl.AfterCombat(self.SetupHeader, self)
	end

	-- cast:SetupHeader
	function cast:SetupHeader()
		self.area:UnregisterEvent("UNIT_NAME_UPDATE")

		self.area = _G[self:GetName().."Area"]

		if (config.GrowUp) then
			self.area:SetAttribute("point", "BOTTOM")
		else
			self.area:SetAttribute("point", nil)
		end

		self.area:SetAttribute("template", "FPerl_RaidMonitor_UnitTemplate")
		self.area:SetAttribute("templateType", "Button")
		self.area:SetAttribute("sortMethod", "NAME")
		self.area:SetAttribute("sortDir", "ASC")
		self.area:SetAttribute("groupBy", "CLASS")		-- For API version 20003
		self.area:SetAttribute("groupingOrder", "PRIEST,DRUID,SHAMAN,PALADIN,MAGE,WARLOCK,HUNTER,ROGUE,WARRIOR")

		self:SetAttribute("type", "target")
		self.area:SetAttribute("initialConfigFunction", format("self:SetWidth(%d) self:SetHeight(%d)", config.UnitWidth, config.UnitHeight))

		local classes = {}
		for k, v in pairs(config.classes) do
			if (v) then
				tinsert(classes, k)
			end
		end

		self.area:SetAttribute("groupFilter", table.concat(classes, ","))

		if (config.enabled == 1) then
			self:Show()
			self.area:Show()
			self:SetFrameSizes()
		else
			self:Hide()
		end

		-- Fix Secure Header taint in combat: startingIndex at -maxUnits + 1 and back makes the header
		-- create all maxUnits buttons now, out of combat
		local maxColumns = self.area:GetAttribute("maxColumns") or 1
		local unitsPerColumn = self.area:GetAttribute("unitsPerColumn") or 40
		local startingIndex = self.area:GetAttribute("startingIndex") or 1
		local maxUnits = maxColumns * unitsPerColumn

		self.area:Show()
		self.area:SetAttribute("startingIndex", - maxUnits + 1)
		self.area:SetAttribute("startingIndex", startingIndex)

		self:SetFrameSizes()

		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	end

	FPerl.RaidMonitor.InitCast(cast, TableUnits, castColours, UpdateTarget)

	-- cast:PLAYER_TARGET_CHANGED
	function cast:PLAYER_TARGET_CHANGED()
		self:OnUpdate(1)
	end

	-- cast:UNIT_HEALTH
	function cast:UNIT_HEALTH(unit)
		if (not unit or not strfind(unit, "^raid%d+$")) then
			return
		end

		local bar = self:GetTarget(unit)
		if (bar and bar:IsShown()) then
			UpdateTarget(bar)
		end
	end
	cast.UNIT_MAXHEALTH = cast.UNIT_HEALTH

	-- cast:OnUpdate
	function cast:OnUpdate(elapsed)
		for k, v in pairs(MonUnits) do
			CastBar_OnUpdate(v)
		end

		self.updateTimer = self.updateTimer + elapsed
		if (self.updateTimer > 1) then
			self.updateTimer = 0
			for k, v in pairs(MonUnits) do
				UpdateTarget(v.target)
			end
		end

	end

	-- cast:Vars
	function cast:Vars()

		local function DefaultVar(name, value)
			if (config[name] == nil or (type(value) ~= type(config[name]))) then
				config[name] = value
			end
		end

		if (type(config.classes) ~= "table") then
			config.classes = {PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true}
		end

		DefaultVar("UnitWidth", 120)
		DefaultVar("UnitHeight", 12)
		DefaultVar("TargetWidth", 80)

		DefaultVar("Tooltips", 1)
		DefaultVar("Alpha", 1)
		DefaultVar("BackgroundAlpha", 0.8)
	end

	-- cast:GetTarget
	function cast:GetTarget(unit)
		for k, v in pairs(MonUnits) do
			local id = v:GetAttribute("unit")
			if (id and FPerl.SafeBool(UnitIsUnit(id.."target", unit), false)) then
				return v.target
			end
		end
	end

	-- cast:EnableDisable()
	function cast:EnableDisable()
		local events = {
			"UNIT_POWER_FREQUENT",
			"UNIT_MAXPOWER",
			"UNIT_HEALTH",
			"UNIT_MAXHEALTH",
			"UNIT_TARGET",
			"UNIT_SPELLCAST_START",
			"UNIT_SPELLCAST_STOP",
			"UNIT_SPELLCAST_FAILED",
			"UNIT_SPELLCAST_INTERRUPTED",
			"UNIT_SPELLCAST_DELAYED",
			"UNIT_SPELLCAST_CHANNEL_START",
			"UNIT_SPELLCAST_SUCCEEDED",
			"UNIT_SPELLCAST_CHANNEL_UPDATE",
			"UNIT_SPELLCAST_CHANNEL_STOP",
			"PLAYER_TARGET_CHANGED",
			"PLAYER_REGEN_ENABLED",
			"PLAYER_REGEN_DISABLED",
		}

		for k, v in pairs(events) do
			-- never error on an event this client does not have
			if (self:IsShown()) then
				FPerl.RegisterEventSafe(self, v)
			else
				FPerl.UnregisterEventSafe(self, v)
			end
		end
	end

	-- cast:SetupAlpha
	function cast:SetupAlpha()
		self:SetAlpha(config.Alpha)
		self:OnBackdropLoaded()
		self:SetBackdropColor(0, 0, 0, config.BackgroundAlpha)
		self:SetBackdropBorderColor(0.5, 0.5, 0.5, config.BackgroundAlpha)
	end

	-- cast:SetFrameSizes
	function cast:SetFrameSizes()
		if (not config.classes) then
			return
		end
		if (InCombatLockdown()) then
			FPerl.AfterCombat(cast.SetFrameSizes, self)
			return
		end

		local count = 0
		for i = 1, GetNumGroupMembers() do
			local _, class = UnitClass("raid"..i)
			if (FPerl.CanAccess(class) and config.classes[class]) then
				count = count + 1
			end
		end

		self.area:SetHeight(config.UnitHeight * count)
		self:SetWidth(config.UnitWidth + config.TargetWidth + 8)

		self:SetHeight(config.UnitHeight * count + 20)

		FPerl.RegisterScalableFrame(self, FPerl_RaidMonitor_Anchor, nil, nil, config.GrowUp)

		self:ClearAllPoints()
		self.area:ClearAllPoints()
		self.titleBar:ClearAllPoints()
		if (config.GrowUp) then
			FPerl.SwitchAnchor(FPerl_RaidMonitor_Anchor, "BOTTOMLEFT")
			self:SetPoint("BOTTOMLEFT", 0, 0)
			self.titleBar:SetPoint("BOTTOMLEFT", 3, 3)
			self.titleBar:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", -3, 13)
			self.area:SetPoint("BOTTOMLEFT", 4, 15)
		else
			FPerl.SwitchAnchor(FPerl_RaidMonitor_Anchor, "TOPLEFT")
			self:SetPoint("TOPLEFT", 0, 0)
			self.titleBar:SetPoint("TOPLEFT", 3, -3)
			self.titleBar:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", -3, -13)
			self.area:SetPoint("TOPLEFT", 4, -15)
		end

		if (count > 0 and config.enabled == 1) then
			self:Show()
			self.area:Show()
		else
			self:Hide()
		end

		self:EnableDisable()
	end


	FPerl.RaidMonitor.Init = nil
end
