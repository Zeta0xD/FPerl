-- Author: Resike
-- License: GNU GPL v3, 18 October 2014

-- Fading bars, flashing, portraits, level and tooltip updates, the health prediction bars and the threat display.

local conf

FPerl.RequestConfig(function(New)
	conf = New
end)

local abs = abs
local cos = cos
local error = error
local max = max
local min = min
local next = next
local pairs = pairs
local sin = sin
local strmatch = strmatch
local tinsert = tinsert
local tonumber = tonumber
local tremove = tremove
local type = type
local CreateFrame = CreateFrame
local GetDifficultyColor = GetCreatureDifficultyColor or GetQuestDifficultyColor
local GetNumGroupMembers = GetNumGroupMembers
local GetNumSubgroupMembers = GetNumSubgroupMembers
local GetRaidRosterInfo = GetRaidRosterInfo
local GetRaidTargetIndex = GetRaidTargetIndex
local GetReadyCheckStatus = GetReadyCheckStatus
local GetRealZoneText = GetRealZoneText
local IsInRaid = IsInRaid
local SetPortraitTexture = SetPortraitTexture
local SetPortraitToTexture = SetPortraitToTexture or function(texture, asset)
	-- where SetPortraitToTexture is missing, a plain texture swap stands in
	texture:SetTexture(asset)
	texture:SetTexCoord(0, 1, 0, 1)
end
local SetRaidTargetIconTexture = SetRaidTargetIconTexture
local UnitAffectingCombat = UnitAffectingCombat
local UnitCanAttack = UnitCanAttack
local UnitClass = UnitClass
local UnitDetailedThreatSituation = UnitDetailedThreatSituation
local UnitExists = UnitExists
local UnitGetIncomingHeals = UnitGetIncomingHeals
local UnitGetTotalAbsorbs = UnitGetTotalAbsorbs
local UnitGUID = UnitGUID
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitIsAFK = UnitIsAFK
local UnitIsConnected = UnitIsConnected
local UnitIsDead = UnitIsDead
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsGhost = UnitIsGhost
local UnitIsPlayer = UnitIsPlayer
local UnitIsVisible = UnitIsVisible
local UnitLevel = UnitLevel
local UnitName = UnitName
local UIParent = UIParent

local CanAccess, IsSecret = FPerl.CanAccess, FPerl.IsSecret
local colourCurves = FPerl.colourCurves

local function rotate(angle)
	local A = cos(angle)
	local B = sin(angle)
	local ULx, ULy = -0.5 * A - -0.5 * B, -0.5 * B + -0.5 * A
	local LLx, LLy = -0.5 * A - 0.5 * B, -0.5 * B + 0.5 * A
	local URx, URy = 0.5 * A - -0.5 * B, 0.5 * B + -0.5 * A
	local LRx, LRy = 0.5 * A - 0.5 * B, 0.5 * B + 0.5 * A
	return ULx + 0.5, ULy + 0.5, LLx + 0.5, LLy + 0.5, URx + 0.5, URy + 0.5, LRx + 0.5, LRy + 0.5
end

-- smoothColor
local function smoothColor(percentage)
	local r, g, b
	if (percentage < 0.5) then
		r = 1
		g = min(1, max(0, 2 * percentage))
		b = 0
	else
		g = 1
		r = min(1, max(0, 2 * (1 - percentage)))
		b = 0
	end

	return r, g, b
end

----------------------
-- Fading Bar Stuff --
----------------------
local fadeBars = {}
local freeFadeBars = {}
local tempDisableFadeBars

function FPerl.NoFadeBars(tempDisable)
	tempDisableFadeBars = tempDisable
end

-- CheckOnUpdate
local function CheckOnUpdate()
	if (next(fadeBars)) then
		FPerl_Globals:SetScript("OnUpdate", FPerl.BarUpdate)
	else
		FPerl_Globals:SetScript("OnUpdate", nil)
	end
end

-- FPerl.BarUpdate
function FPerl.BarUpdate(self, arg1)
	local did
	for k, v in pairs(fadeBars) do
		if (k:IsShown()) then
			v:SetAlpha(k.fadeAlpha)
			k.fadeAlpha = k.fadeAlpha - (arg1 / conf.bar.fadeTime)

			local r, g, b = v.tex:GetVertexColor()
			v:SetStatusBarColor(r, g, b)
		else
			-- Not shown, so end it
			k.fadeAlpha = 0
		end

		if (k.fadeAlpha <= 0) then
			tinsert(freeFadeBars, v)
			fadeBars[k] = nil
			k.fadeAlpha = nil
			k.fadeBar = nil
			v:SetValue(0)
			v:Hide()
			v.tex = nil
			did = true
		end
	end

	if (did) then
		CheckOnUpdate()
	end
end

-- GetFreeFader
local function GetFreeFader(parent)
	local bar = freeFadeBars[1]
	if (bar) then
		tremove(freeFadeBars, 1)
		bar:SetParent(parent)
	else
		-- Creates only when the pool is empty: the pool grows to the most bars fading at once and is
		-- never freed, so a steady state creates nothing. Frames cannot be destroyed, so pooling is the bound.
		bar = CreateFrame("StatusBar", nil, parent)
	end

	if (bar) then
		fadeBars[parent] = bar
		CheckOnUpdate()

		bar.tex = parent.tex

		local tex = parent:GetStatusBarTexture()
		if (tex:GetTexture()) then
			bar:SetStatusBarTexture(tex:GetTexture())
			bar:GetStatusBarTexture():SetHorizTile(false)
			bar:GetStatusBarTexture():SetVertTile(false)
		end

		local r, g, b = bar.tex:GetVertexColor()
		bar:SetStatusBarColor(r, g, b)

		bar:SetFrameLevel(parent:GetFrameLevel())

		bar:ClearAllPoints()
		bar:SetPoint("TOPLEFT", 0, 0)
		bar:SetPoint("BOTTOMRIGHT", 0, 0)
		bar:SetAlpha(1)

		return bar
	end
end

-- FPerl.StatusBarSetValue
function FPerl.StatusBarSetValue(self, val)
	if (not tempDisableFadeBars and conf.bar.fading and self:GetName()) then
		local min, max = self:GetMinMaxValues()
		local current = self:GetValue()

		-- secret values cannot be compared, so every update fades
		-- from the old value; after a gain the fader lies inside the bar's own fill and does not show
		local readable = CanAccess(val) and CanAccess(current) and CanAccess(max)
		if (not readable or (val < current and val <= max and val >= min)) then
			local bar = fadeBars[self]

			if (not bar) then
				bar = GetFreeFader(self)
			end

			if (bar) then
				if (not self.fadeAlpha) then
					-- the party range fade sets a secret alpha, which BarUpdate cannot count down
					local alpha = self:GetParent():GetAlpha()
					self.fadeAlpha = CanAccess(alpha) and alpha or 1
					bar:SetValue(current)
				end

				bar:SetMinMaxValues(min, max)
				bar:SetAlpha(self.fadeAlpha)
				bar:Show()
			end
		end
	end

	FPerl.OldStatusBarSetValue(self, val)
end

-- FPerl.RegisterClickCastFrame
function FPerl.RegisterClickCastFrame(self)
	if (not ClickCastFrames) then
		ClickCastFrames = { }
	end
	ClickCastFrames[self] = true
end

-- FPerl.SecureUnitButtonOnLoad
function FPerl.SecureUnitButtonOnLoad(self, unit, menufunc, m1, m2, toggledisabled)
	self:SetAttribute("*type1", "target")
	if (toggledisabled) then
		self:SetAttribute("type2", "menu")
	else
		self:SetAttribute("type2", "togglemenu")
	end

	if (unit) then
		self:SetAttribute("unit", unit)
	end

	FPerl.RegisterClickCastFrame(self)
end

local roleIcons = {
	TANK = "Interface\\AddOns\\FPerl\\Images\\FPerl_RoleTank",
	HEALER = "Interface\\AddOns\\FPerl\\Images\\FPerl_RoleHealer",
	DAMAGER = "Interface\\AddOns\\FPerl\\Images\\FPerl_RoleDamage",
}
local oldRoleIcons = {
	TANK = "Interface\\GroupFrame\\UI-Group-MainTankIcon",
	HEALER = "Interface\\AddOns\\FPerl\\Images\\FPerl_RoleHealer_old",
	DAMAGER = "Interface\\GroupFrame\\UI-Group-MainAssistIcon",
}

-- FPerl.SetRoleIcon(icon, role)
-- Shows the texture icon for role (TANK, HEALER, DAMAGER), from the X-Perl set when oldRoleIcons is on;
-- hides it for any other role, or a secret one.
function FPerl.SetRoleIcon(icon, role)
	local path = CanAccess(role) and (conf.oldRoleIcons and oldRoleIcons or roleIcons)[role]
	if (path) then
		icon:SetTexture(path)
		icon:Show()
	else
		icon:Hide()
	end
end

-- FPerl.IsMasterLooter(unit)
-- True when the group uses master loot and unit is the master looter; a secret answer reads false.
function FPerl.IsMasterLooter(unit)
	local method, partyIndex, raidIndex = C_PartyInfo.GetLootMethod()
	if (method ~= Enum.LootMethod.Masterlooter) then
		return false
	end
	if (raidIndex) then
		return FPerl.SafeBool(UnitIsUnit("raid"..raidIndex, unit), false)
	elseif (partyIndex == 0) then
		return FPerl.SafeBool(UnitIsUnit("player", unit), false)
	elseif (partyIndex) then
		return FPerl.SafeBool(UnitIsUnit("party"..partyIndex, unit), false)
	end
	return false
end

-- FPerl.IsCharmedPlayer(unit)
-- True for a visible player unit under another's control (the warning icon); a secret flag reads false.
function FPerl.IsCharmedPlayer(unit)
	local SafeBool = FPerl.SafeBool
	return SafeBool(UnitIsVisible(unit), false) and SafeBool(UnitIsCharmed(unit), false) and SafeBool(UnitIsPlayer(unit), false)
end

-- FPerl.UpdateRaidIcon
-- GetRaidTargetIndex returns a mark's index secret and no mark as nil: the index is tested for truth only,
-- and SetRaidTargetIconTexture hands it to SetSpriteSheetCell, which takes a secret.
function FPerl.UpdateRaidIcon(self, unit)
	local index = GetRaidTargetIndex(unit)
	if (index) then
		local mark
		if (unit == "player" or unit == "vehicle" or unit == "target" or unit == "focus") then
			if (self.texture) then
				mark = self.texture
			else
				mark = self
			end
		else
			mark = self
		end
		SetRaidTargetIconTexture(mark, index)
		self:Show()
	else
		self:Hide()
	end
end

-- FPerl.UpdatePrediction(self, uconf, holder)
-- The absorb and heal prediction bars of a frame: drawn while uconf.absorbs / uconf.healprediction is on,
-- else hidden. holder holds expectedAbsorbs and expectedHealth (the stats frame, or the frame itself).
function FPerl.UpdatePrediction(self, uconf, holder)
	if (uconf.absorbs) then
		FPerl.SetExpectedAbsorbs(self)
	else
		holder.expectedAbsorbs:Hide()
	end
	if (uconf.healprediction) then
		FPerl.SetExpectedHealth(self)
	else
		holder.expectedHealth:Hide()
	end
end

-- FPerl.UpdateResurrect(self, icon)
-- Shows icon while the frame's unit has a resurrection incoming. The flag can be secret for an
-- indirect unit: then the icon hides.
function FPerl.UpdateResurrect(self, icon)
	if (FPerl.SafeBool(UnitHasIncomingResurrection(self.partyid), false)) then
		icon:Show()
	else
		icon:Hide()
	end
end

-- FPerl.UpdatePVPIcon(icon, texture, unit, enabled)
-- The PvP flag icon: free-for-all, else the unit's faction, the other faction for a mercenary. icon is
-- shown or hidden, texture takes the image (the same region, or the icon's child). Secret flags hide it.
function FPerl.UpdatePVPIcon(icon, texture, unit, enabled)
	local pvp
	if (enabled) then
		local SafeBool = FPerl.SafeBool
		if (SafeBool(UnitIsPVPFreeForAll(unit), false)) then
			pvp = "FFA"
		else
			local faction = UnitFactionGroup(unit)
			if (faction and CanAccess(faction) and faction ~= "Neutral" and SafeBool(UnitIsPVP(unit), false)) then
				pvp = faction
				if (UnitIsMercenary and SafeBool(UnitIsMercenary(unit), false)) then
					pvp = (faction == "Horde" and "Alliance") or (faction == "Alliance" and "Horde") or faction
				end
			end
		end
	end
	if (pvp) then
		texture:SetTexture("Interface\\TargetingFrame\\UI-PVP-"..pvp)
		icon:Show()
	else
		icon:Hide()
	end
end

------------------------------------------------------------------------------
-- Flashing frames handler. Is hidden when there's nothing to do.
local FlashFrame = CreateFrame("Frame", "FPerl_FlashFrame", nil, BackdropTemplateMixin and "BackdropTemplate")
FlashFrame.list = { }
FlashFrame:Hide() -- its OnUpdate runs only while a flash is active (FPerl.FrameFlash shows it)

-- FrameFlashOnUpdate(self, elapsed)
local function FrameFlashOnUpdate(self, elapsed)
	for k, v in pairs(self.list) do
		if (k.frameFlash.out) then
			k.frameFlash.alpha = k.frameFlash.alpha - elapsed
			if (k.frameFlash.alpha < 0.2) then
				k.frameFlash.alpha = 0.2
				k.frameFlash.out = nil

				if (k.frameFlash.method == "out") then
					FPerl.FrameFlashStop(k)
				end
			end
		else
			k.frameFlash.alpha = k.frameFlash.alpha + elapsed
			if (k.frameFlash.alpha > 1) then
				k.frameFlash.alpha = 1
				k.frameFlash.out = true

				if (k.frameFlash.method == "in") then
					FPerl.FrameFlashStop(k)
				end
			end
		end

		if (k.frameFlash) then
			k:SetAlpha(k.frameFlash.alpha)
		end
	end
end

FlashFrame:SetScript("OnUpdate", FrameFlashOnUpdate)

-- FPerl.FrameFlash
function FPerl.FrameFlash(self)
	if (not FlashFrame.list[self]) then
		if (self.frameFlash) then
			error("F-Perl ["..self:GetName()..".frameFlash is set with no entry in FlashFrame.list]")
		end

		self.frameFlash = {out = true, alpha = 1, shown = self:IsShown()}

		FlashFrame.list[self] = true
		FlashFrame:Show()
		self:Show()
	end
end

-- FPerl.FrameFlashStop
function FPerl.FrameFlashStop(self, method)
	if (not self.frameFlash) then
		return
	end

	if (method) then
		self.frameFlash.method = method
		return
	end

	if (not self.frameFlash.shown) then
		self:Hide()
	end

	self.frameFlash = nil

	self:SetAlpha(1)

	FlashFrame.list[self] = nil

	if (not next(FlashFrame.list)) then
		FlashFrame:Hide()
	end
end

-- FPerl.ProtectedCall
function FPerl.ProtectedCall(func, self)
	if (func) then
		FPerl.AfterCombat(func, self)
	end
end

-- FPerl.NextMember(_, last)
function FPerl.NextMember(_, last)
	if (last) then
		local raidCount = GetNumGroupMembers()
		if (raidCount > 0) then
			if (IsInRaid()) then
				local i = tonumber(strmatch(last, "^raid(%d+)"))
				if (i and i < raidCount) then
					i = i + 1
					local unitName, _, group, _, _, unitClass, zone, online, dead = GetRaidRosterInfo(i)
					return "raid"..i, unitName, unitClass, group, zone, online, dead
				end
			else
				local partyCount = GetNumSubgroupMembers()
				if (partyCount > 0) then
					local id
					if (last == "player") then
						id = "party1"
					else
						local i = tonumber(strmatch(last, "^party(%d+)"))
						if (i and i < partyCount) then
							i = i + 1
							id = "party"..i
						end
					end

					if (id) then
						local _, class = UnitClass(id)
						return id, UnitName(id), class, 1, "", UnitIsConnected(id), UnitIsDeadOrGhost(id)
					end
				end
			end
		end
	else
		if (IsInRaid()) then
			local unitName, _, group, _, _, unitClass, zone, online, dead = GetRaidRosterInfo(1)
			return "raid1", unitName, unitClass, group, zone, online, dead
		else
			local _, class = UnitClass("player")
			return "player", UnitName("player"), class, 1, GetRealZoneText(), 1, UnitIsDeadOrGhost("player")
		end
	end
end

-- FPerl.UnitUpdatePortrait
function FPerl.UnitUpdatePortrait(self, force)
	if (self.conf and self.conf.portrait) then
		if (self.conf.classPortrait) then
			local _, englishClass = UnitClass(self.partyid)
			if (FPerl.SafeBool(UnitIsPlayer(self.partyid), false) and englishClass and CanAccess(englishClass)) then
				SetPortraitToTexture(self.portraitFrame.portrait, "Interface\\Icons\\ClassIcon_"..englishClass)
			else
				SetPortraitTexture(self.portraitFrame.portrait, self.partyid)
			end
		else
			SetPortraitTexture(self.portraitFrame.portrait, self.partyid)
		end
		-- If a player moves out of range for a 3D portrait, it will show their proper 2D one.
		-- NPC 3D models inside instances render blank on Forever (ForeverGame.npcPortrait3DInInstances).
		-- Player 3D models render in instances.
		-- Class icon wins over 3D: choosing it leaves portrait3D set
		if (not self.conf.classPortrait and self.conf.portrait3D and FPerl.SafeBool(UnitIsVisible(self.partyid), false)
			and (FPerl.ForeverGame.npcPortrait3DInInstances or not IsInInstance()
				or FPerl.SafeBool(UnitIsPlayer(self.partyid), false))) then
			self.portraitFrame.portrait:Hide()
			local guid = UnitGUID(self.partyid)
			-- A secret GUID cannot be compared, and that includes the *stored*
			-- one from a previous secret-identity target, even when the new guid
			-- is readable. Guard both sides; always refresh if either is unreadable.
			if (force or not CanAccess(guid) or not CanAccess(self.portraitFrame.portrait3D.guid)
				or guid ~= self.portraitFrame.portrait3D.guid or not self.portraitFrame.portrait3D:IsShown()) then
				self.portraitFrame.portrait3D:Show()
				self.portraitFrame.portrait3D:ClearModel()
				self.portraitFrame.portrait3D:SetUnit(self.partyid)
				self.portraitFrame.portrait3D:SetPortraitZoom(0.8)
				self.portraitFrame.portrait3D.guid = guid
			end
		else
			self.portraitFrame.portrait:Show()
			self.portraitFrame.portrait3D:Hide()
		end
	end
end

-- FPerl.UnitUpdateLevel
colourCurves.levelSecret = {r = 1, g = 1, b = 1}
function FPerl.UnitUpdateLevel(self)
	local level = UnitLevel(self.partyid)
	-- creature levels can be secret inside instances
	local readable = CanAccess(level)
	local color = readable and GetDifficultyColor(level) or colourCurves.levelSecret
	if (self.levelFrame) then
		self.levelFrame.text:SetTextColor(color.r, color.g, color.b)
		self.levelFrame.text:SetText(level)
	elseif (self.nameFrame.level) then
		if (readable and level == 0) then
			level = ""
		end
		self.nameFrame.level:SetTextColor(color.r, color.g, color.b)
		self.nameFrame.level:SetText(level)
	end
end

-- FPerl.Differs(a, b): whether a poll must redraw: a or b is secret (it cannot be compared, so the
-- poll redraws every tick) or they differ.
function FPerl.Differs(a, b)
	return IsSecret(a) or IsSecret(b) or a ~= b
end

-- FPerl.UnitOnEnter
function FPerl.UnitOnEnter(self)
	FPerl.PlayerTip(self)
	if (self.highlight) then
		self.highlight:Select()
	end

	if (self.statsFrame and self.statsFrame.healthBar and self.statsFrame.healthBar.text
		and not self.statsFrame.healthBar.text:IsShown()) then
		self.hideValues = true
		self.statsFrame.healthBar.text:Show()
		if (self.statsFrame.manaBar) then
			self.statsFrame.manaBar.text:Show()
		end
		if (self.statsFrame.xpBar and self.statsFrame.xpBar:IsShown()) then
			self.statsFrame.xpBar.text:Show()
		end
		if (self.statsFrame.repBar and self.statsFrame.repBar:IsShown()) then
			self.statsFrame.repBar.text:Show()
		end
	end
end

-- FPerl.UnitOnLeave
function FPerl.UnitOnLeave(self)
	FPerl.PlayerTipHide()
	if (self.highlight) then
		self.highlight:Deselect()
	end

	if (self.hideValues) then
		self.hideValues = nil

		self.statsFrame.healthBar.text:Hide()
		if (self.statsFrame.manaBar) then
			self.statsFrame.manaBar.text:Hide()
		end
		if (self.statsFrame.xpBar and self.statsFrame.xpBar:IsShown()) then
			self.statsFrame.xpBar.text:Hide()
		end
		if (self.statsFrame.repBar and self.statsFrame.repBar:IsShown()) then
			self.statsFrame.repBar.text:Hide()
		end
	end
end

-- SetReadyTexture(texture, name): READY_CHECK_*_TEXTURE can be an atlas name or a file path
local function SetReadyTexture(texture, name)
	if (name and C_Texture.GetAtlasInfo(name)) then
		texture:SetAtlas(name)
	else
		texture:SetTexture(name)
	end
end

-- FPerl.UnitUpdateReadyState
function FPerl.UnitUpdateReadyState(self)
	local status = conf.showReadyCheck and self.partyid and GetReadyCheckStatus(self.partyid)
	if (status) then
		self.statsFrame.ready:Show()
		if (status == "ready") then
			SetReadyTexture(self.statsFrame.ready.check, READY_CHECK_READY_TEXTURE)
		elseif (status == "waiting") then
			SetReadyTexture(self.statsFrame.ready.check, READY_CHECK_WAITING_TEXTURE)
		elseif (status == "notready") then
			SetReadyTexture(self.statsFrame.ready.check, READY_CHECK_NOT_READY_TEXTURE)
		else
			self.statsFrame.ready:Hide()
		end
	else
		self.statsFrame.ready:Hide()
	end
end

-- FPerl.SwitchAnchor(self, new)
-- Changes anchored corner without actually moving the frame
function FPerl.SwitchAnchor(self, New)
	local left, top, ratio = FPerl.FramePointUI(self)
	if (left and not self:GetPoint(2)) then
		local a1, f, a2 = self:GetPoint(1)

		if (a1 == a2 and New ~= a1) then
			local x, y
			local newV =strmatch(New, "TOP") or strmatch(New, "BOTTOM")
			local newH = strmatch(New, "LEFT") or strmatch(New, "RIGHT")

			if (newV == "TOP") then
				y = (top - 768 / UIParent:GetEffectiveScale()) / ratio
			elseif (newV == "BOTTOM") then
				y = self:GetBottom()
			else
				y = self:GetBottom() + self:GetHeight() / 2
			end

			if (newH == "LEFT") then
				x = left / ratio
			elseif (newH == "RIGHT") then
				x = self:GetRight()
			else
				x = self:GetLeft() + self:GetWidth() / 2
			end

			self:ClearAllPoints()
			self:SetPoint(New, f, New, x, y)
		end
	end
end

-- FPerl.SetExpectedAbsorbs
function FPerl.SetExpectedAbsorbs(self)
	local bar
	if (self.statsFrame and self.statsFrame.expectedAbsorbs) then
		bar = self.statsFrame.expectedAbsorbs
	else
		bar = self.expectedAbsorbs
	end
	if (bar) then
		local unit = self.partyid

		if (not unit) then
			unit = self:GetParent().targetid
		end

		local amount = type(UnitGetTotalAbsorbs) == "function" and UnitGetTotalAbsorbs(unit)

		if (IsSecret(amount)) then
			-- the amount cannot be positioned by maths. Draw it as
			-- a reverse-filled overlay on the health bar; Blizzard scales it.
			local healthBar
			if (self.statsFrame and self.statsFrame.healthBar) then
				healthBar = self.statsFrame.healthBar
			else
				healthBar = self.healthBar
			end
			bar:SetStatusBarColor(conf.colour.bar.absorb.r, conf.colour.bar.absorb.g, conf.colour.bar.absorb.b, conf.colour.bar.absorb.a)
			-- Anchored on every call on purpose: the readable path below anchors and fills the same bar
			-- differently, and a secret amount changes with each health event. Setters only, no table.
			if (healthBar) then
				bar:ClearAllPoints()
				bar:SetPoint("TOPLEFT", healthBar, "TOPLEFT", 0, 0)
				bar:SetPoint("BOTTOMRIGHT", healthBar, "BOTTOMRIGHT", 0, 0)
				if (bar.SetFrameLevel and healthBar.GetFrameLevel) then
					bar:SetFrameLevel(healthBar:GetFrameLevel() + 1)
				end
			end
			if (bar.SetReverseFill) then
				bar:SetReverseFill(true)
			end
			bar:SetMinMaxValues(0, UnitHealthMax(unit))
			bar:SetValue(amount)
			bar:Show()
			return
		end

		-- identity-based secrecy for this unit is independent
		-- of amount's own secrecy above -- guard these too.
		if (amount and amount > 0 and not FPerl.SafeBool(UnitIsDeadOrGhost(unit), false)) then
			local healthMax = UnitHealthMax(unit)

			if (FPerl.SafeBool(UnitIsAFK(unit), false)) then
				bar:SetStatusBarColor(0.2, 0.2, 0.2, 0.7)
			else
				bar:SetStatusBarColor(conf.colour.bar.absorb.r, conf.colour.bar.absorb.g, conf.colour.bar.absorb.b,
					conf.colour.bar.absorb.a)
			end

			if (bar.SetReverseFill) then
				bar:SetReverseFill(false)
			end
			bar:Show()
			bar:SetMinMaxValues(0, healthMax)

			local healthBar
			if (self.statsFrame and self.statsFrame.healthBar) then
				healthBar = self.statsFrame.healthBar
			else
				healthBar = self.healthBar
			end
			local _, max = healthBar:GetMinMaxValues()
			local value = healthBar:GetValue()
			if (not CanAccess(max) or not CanAccess(value) or max == 0) then
				bar:Hide()
				return
			end
			local position = ((max - value) / max) * healthBar:GetWidth()

			if (healthBar:GetWidth() <= 0 or healthBar:GetWidth() == position) then
				return
			end

			bar:SetValue(amount * (healthBar:GetWidth() / (healthBar:GetWidth() - position)))

			bar:SetPoint("TopRight", healthBar, "TopRight", -position, 0)
			bar:SetPoint("BottomRight", healthBar, "BottomRight", -position, 0)
			return
		end
		bar:Hide()
	end
end

-- FPerl.SetExpectedHealth
function FPerl.SetExpectedHealth(self)
	local bar
	if (self.statsFrame and self.statsFrame.expectedHealth) then
		bar = self.statsFrame.expectedHealth
	else
		bar = self.expectedHealth
	end
	if (bar) then
		local unit = self.partyid

		if (not unit) then
			unit = self:GetParent().targetid
		end

		-- the client's own incoming heal value
		local amount
		if (type(UnitGetIncomingHeals) == "function") then
			amount = UnitGetIncomingHeals(unit)
		end

		if (IsSecret(amount)) then
			-- Secret heal amount: the bar is set to UnitHealth(unit, true) against UnitHealthMax.
			bar:SetStatusBarColor(conf.colour.bar.healprediction.r, conf.colour.bar.healprediction.g, conf.colour.bar.healprediction.b,
				conf.colour.bar.healprediction.a)
			bar:SetMinMaxValues(0, UnitHealthMax(unit))
			bar:SetValue(UnitHealth(unit, true))
			bar:Show()
			return
		end

		if (amount and amount > 0 and not UnitIsDeadOrGhost(unit)) then
			local healthMax = UnitHealthMax(unit)
			local health = UnitIsGhost(unit) and 1 or (UnitIsDead(unit) and 0 or UnitHealth(unit))
			if (not CanAccess(health) or not CanAccess(healthMax)) then
				bar:Hide()
				return
			end

			bar:SetStatusBarColor(conf.colour.bar.healprediction.r, conf.colour.bar.healprediction.g, conf.colour.bar.healprediction.b,
				conf.colour.bar.healprediction.a)

			bar:Show()
			bar:SetMinMaxValues(0, healthMax)
			bar:SetValue(min(healthMax, health + amount))

			return
		end
		bar:Hide()
	end
end

-- Threat Display
local function DrawHand(self, percent)
	local angle = 360 - (percent * 2.7 - 135)
	local ULx, ULy, LLx, LLy, URx, URy, LRx, LRy = rotate(angle)
	self.needle:SetTexCoord(ULx, ULy, LLx, LLy, URx, URy, LRx, LRy)
end

local function DrawSlider(self, percent)
	local offset = (self:GetWidth() - 9) / 100 * percent
	self.needle:ClearAllPoints()
	self.needle:SetPoint("CENTER", self, "TOPLEFT", offset + 5, -2)

	local r, g, b
	if (percent <= 70) then
		r, g, b = 0, 1, 0
	else
		r, g, b = smoothColor(abs((percent - 100) / 30))
	end

	self.needle:SetVertexColor(r, g, b)
end

-- FPerl.ThreatDisplayOnLoad
function FPerl.ThreatDisplayOnLoad(self, mode)
	FPerl.SetChildMembers(self)
	self:SetFrameLevel(self:GetParent():GetFrameLevel() + 4)
	self.text:SetWidth(100)
	self.current, self.target = 0, 0
	self.mode = mode

	if (mode == "nameFrame") then
		self.Draw = DrawSlider
	else
		self.Draw = DrawHand
	end
	self:Draw(0)
end

-- threatOnUpdate
local function threatOnUpdate(self, elapsed)
	local diff = (self.target - self.current) * 0.2
	self.current = min(100, max(0, self.current + diff))
	if (abs(self.current - self.target) <= 0.01) then
		self.current = self.target
		self:SetScript("OnUpdate", nil)
	end

	self:Draw(self.current)
end

-- FPerl.UnitThreatStatus
function FPerl.UnitThreatStatus(self, relative, immediate)
	if (type(UnitDetailedThreatSituation) ~= "function" or not self.partyid or not self.conf) then
		return
	end

	local mode = self.conf.threatMode or (self.conf.portrait and "portraitFrame" or "nameFrame")
	local t = self.threatFrames and self.threatFrames[mode]
	if (not self.conf.threat) then
		if (t) then
			t:Hide()
		end
		return
	end

	if (not t) then
		if (self.threatFrames) then
			for _, frame in pairs(self.threatFrames) do
				frame:SetScript("OnUpdate", nil)
				frame.current, frame.target = 0, 0
				frame:Hide()
			end
		else
			self.threatFrames = {}
		end
		if (self[mode]) then -- If desired parent frame exists
			-- Once per frame and mode: the `not t` guard above creates it on the first call and every
			-- later call reuses self.threatFrames[mode]; the frame carries the mode's template.
			t = CreateFrame("Frame", self:GetName().."Threat"..mode, self[mode],
				BackdropTemplateMixin and "BackdropTemplate,FPerl_ThreatTemplate"..mode or "FPerl_ThreatTemplate"..mode)
			t:SetAllPoints()
			self.threatFrames[mode] = t
		end

		self.threat = self.threatFrames[mode]
	end

	if (t) then
		local _, scaledPercent
		local one, two
		-- attack/combat flags for compound units can be secret
		if (FPerl.SafeBool(UnitAffectingCombat(self.partyid), false)
			or (relative and FPerl.SafeBool(UnitAffectingCombat(relative), false))) then
			if (relative and FPerl.SafeBool(UnitCanAttack(relative, self.partyid), false)) then
				one, two = relative, self.partyid
			else
				if (UnitExists("target") and FPerl.SafeBool(UnitCanAttack(self.partyid, "target"), false)) then
					one, two = self.partyid, "target"
				elseif (FPerl.SafeBool(UnitCanAttack("player", self.partyid), false)) then
					one, two = "player", self.partyid
				elseif (FPerl.SafeBool(UnitCanAttack(self.partyid, self.partyid.."target"), false)) then
					one, two = self.partyid, self.partyid.."target"
				end
			end

			if (one) then
				-- scaledPercent is 0% - 100%, 100 means you pull agro
				-- rawPercent is before normalization so can go up to 110% or 130% before you pull agro
				_, _, scaledPercent = UnitDetailedThreatSituation(one, two)
			end
		end

		if (scaledPercent) then
			if (CanAccess(scaledPercent)) then
				if (scaledPercent ~= t.target) then
					t.target = scaledPercent
					if (immediate) then
						t.current = scaledPercent
					end
					t.one = one
					t.two = two
					t:SetScript("OnUpdate", threatOnUpdate)
				end

				-- smoothColor takes 0-1 with red at 0; scaledPercent is 0-100 with 100 at aggro
				local r, g, b = smoothColor(1 - scaledPercent / 100)
				t.text:SetTextColor(r, g, b)
			else
				-- the text sink can show a secret percent, but the
				-- needle animation needs maths, so it stays where it is.
				t:SetScript("OnUpdate", nil)
				t.text:SetTextColor(1, 1, 1)
			end

			t.text:SetFormattedText("%d%%", scaledPercent)

			t:Show()
			return
		end

		t:Hide()
	end
end

-- FPerl.RegisterPrediction(self, conf, element)
-- The heal prediction option turns the frame's heal element (UNIT_HEAL_PREDICTION for the frame's
-- units) on or off. The frame must have run FPerl.UnitFrameInit.
function FPerl.RegisterPrediction(self, conf, element)
	if (not self) then
		return
	end

	-- the client's own event drives the bar
	if (conf.healprediction and type(UnitGetIncomingHeals) == "function") then
		FPerl.UnitFrameEnable(self, element)
	else
		FPerl.UnitFrameDisable(self, element)
	end
end
