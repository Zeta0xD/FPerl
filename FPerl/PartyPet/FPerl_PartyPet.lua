-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

local Events = { } -- unit events, one set per frame (element PartyPet)
local Bus = { } -- events no frame owns (FPerl.On)
FPerl.Elements.PartyPet = {events = Events}
local EnableEvents
local conf, pconf, petconf
local PartyPetFrames = { }
local AllPetFrames = {}
FPerl.RequestConfig(function(New)
	conf = New
	pconf = New.party
	petconf = New.partypet
	for _, v in ipairs(AllPetFrames) do -- every frame: one without a unit keeps its table too
		v.conf = petconf
	end
end)


local UnitExists = UnitExists
local UnitGUID = UnitGUID
local UnitIsDead = UnitIsDead
local UnitIsPVP = UnitIsPVP
local UnitName = UnitName

-- secret value helpers from FPerl_Values.lua
local CanAccess = FPerl.CanAccess
local SafeBool = FPerl.SafeBool

----------------------
-- Loading Function --
----------------------
function FPerl.PartyPet.OnLoadEvents(self)
	for event, fn in pairs(Bus) do
		FPerl.On(event, fn)
	end

	FPerl.RegisterOptionChanger(FPerl.PartyPet.SetBits, nil, "partypet")

	FPerl_Highlight:Register(FPerl.PartyPet.HighlightCallback, self)

	FPerl.PartyPet.SetBits()

	FPerl.PartyPet.OnLoadEvents = nil
end

local guids = { }
-- UpdateGUIDs
local function UpdateGUIDs()
	wipe(guids)
	-- never key the table with a nil or secret GUID
	if (pconf.showPlayer) then
		local guid = UnitGUID("player")
		if (guid and CanAccess(guid)) then
			guids[guid] = PartyPetFrames["pet"]
		end
	end
	for i = 1, GetNumSubgroupMembers() do
		local id = "partypet"..i
		if (UnitExists(id)) then
			local guid = UnitGUID(id)
			if (guid and CanAccess(guid)) then
				guids[guid] = PartyPetFrames[id]
			end
		end
	end
end

function FPerl.PartyPet.SetFrame(id, unit, owner)
	if (not _G["FPerl_partypet"..id].__unitEvents) then
		return -- its OnLoad has not run yet (the party frames' OnLoad ran first)
	end
	PartyPetFrames[unit] = _G["FPerl_partypet"..id]
	PartyPetFrames[unit].partyid = unit
	PartyPetFrames[unit].ownerid = owner
	FPerl.UnitFrameSetUnit(PartyPetFrames[unit], unit)
end

function FPerl.PartyPet.ClearFrame(unit)
	if (not PartyPetFrames[unit]) then
		return
	end

	PartyPetFrames[unit].partyid = nil
	PartyPetFrames[unit].ownerid = nil
	FPerl.UnitFrameSetUnit(PartyPetFrames[unit], nil)
	PartyPetFrames[unit] = nil
end

-- FPerl.PartyPet.HighlightCallback
function FPerl.PartyPet.HighlightCallback(self, updateGUID)
	if (not updateGUID or not CanAccess(updateGUID)) then
		return
	end
	local f = guids and guids[updateGUID]
	if (f) then
		FPerl_Highlight:SetHighlight(f, updateGUID)
	end
end


-- FPerl.PartyPet.OnLoad
function FPerl.PartyPet.OnLoad(self)
	FPerl.SetChildMembers(self)
	-- a child of its owner's party frame, whose range fader sets that frame's alpha: the pet runs its own
	-- range fader and must not fade with its owner as well
	if (self.SetIgnoreParentAlpha) then
		self:SetIgnoreParentAlpha(true)
	end
	-- the aura colour highlight is for party and raid frames; this frame shows only the HoT highlight
	self.hotHighlightOnly = true
	self.fatBarStep = 7 -- fat bars: the offset per secondary bar on this smaller frame

	tinsert(AllPetFrames, self)

	if (self:GetParent():GetParent():GetAttribute("showPlayer")) then
		if (self:GetID() == 1) then
			self.partyid = "pet"
			self.ownerid = "player"
		else
			self.partyid = "partypet"..self:GetID() - 1
			self.ownerid = "party"..self:GetID() - 1
		end
	else
		self.partyid = "partypet"..self:GetID()
		self.ownerid = "party"..self:GetID()
	end
	EnableEvents(self)

	self:SetAttribute("*type1", "target")
	self:SetAttribute("type2", "togglemenu")
	self.nameFrame:SetAttribute("*type1", "target")
	self.nameFrame:SetAttribute("type2", "togglemenu")

	self:SetAttribute("useparent-unit", true)
	self:SetAttribute("unitsuffix", "pet")
	self.nameFrame:SetAttribute("useparent-unit", true)
	self.nameFrame:SetAttribute("unitsuffix", "pet")

	FPerl.RegisterClickCastFrame(self.nameFrame)
	FPerl.RegisterClickCastFrame(self)

	FPerl.RegisterHighlight(self.highlight, 2)
	FPerl.RegisterPerlFrames(self, {self.nameFrame, self.statsFrame})

	self.FlashFrames = {self.nameFrame, self.statsFrame}

	self:SetScript("OnShow", function(self)
		if (not self.conf) then
			self.conf = conf.partypet
		end
		FPerl.PartyPet.UpdateDisplay(self)
		if (self.perlOwner) then
			FPerl.Party.PlaceAuras(self.perlOwner)
		end
	end)

	if (FPerl.layout) then
		self.conf = conf.partypet
	end

	FPerl.PartyPet.SetBits1(self)
end

-- UpdateName
local function UpdateName(self)
	if (not self.partyid) then
		self.petName = nil
		return
	end

	self.petName = UnitName(self.partyid)

	if (not petconf.name) then
		return
	end

	local unitName = UnitName(self.partyid)
	if (unitName) then
		self.nameFrame.text:SetText(unitName)
		if (UnitIsPVP(self.ownerid)) then
			self.nameFrame.text:SetTextColor(0, 1, 0)
		else
			self.nameFrame.text:SetTextColor(0.5, 0.5, 1)
		end
	end
end

local function UpdateResurrectionStatus(self)
	FPerl.UpdateResurrect(self, self.statsFrame.resurrect)
end

-- UpdateHealth
local function UpdateHealth(self)
	local partyid = self.partyid
	if (not partyid) then
		return
	end

	local _, hpMax, missing = FPerl.HealthSetBar(self.statsFrame.healthBar, partyid, true)
	FPerl.ColourHealthBar(self, partyid)

	FPerl.UpdatePrediction(self, pconf, self.statsFrame)
	UpdateResurrectionStatus(self)

	local text = self.statsFrame.healthBar.text
	if (SafeBool(UnitIsDead(partyid), false)) then
		self.statsFrame:SetGrey()
		text:SetText(FPERL_LOC_DEAD)
	else
		if (pconf.healerMode.enable) then
			if (pconf.healerMode.type == 1) then
				FPerl.SetDeficitPair(text, missing, hpMax, "full")
			else
				FPerl.SetDeficitText(text, missing, "full")
			end
		else
			FPerl.FormatPercent(text, UnitHealthPercent(partyid, true, CurveConstants.ScaleTo100), "whole")
		end

		text:Show()

		if (self.statsFrame.greyMana) then
			self.statsFrame.greyMana = nil
			FPerl.SetManaBarType(self)
		end
	end
end

-- UpdateMana
local powerStyle = {percent = "%.0f%%", inText = true, clampMax = true}
local function UpdateMana(self)
	if (self.partyid) then
		FPerl.PowerUpdate(self, powerStyle)
	end
end

-- FPerl.PartyPet.UpdateDisplayAll
function FPerl.PartyPet.UpdateDisplayAll()
	for k, frame in pairs(PartyPetFrames) do
		if (frame:IsShown()) then
			FPerl.PartyPet.UpdateDisplay(frame)
		end
	end
end

-- FPerl.PartyPet.UpdateDisplay
function FPerl.PartyPet.UpdateDisplay(self)
	local partyid = self.partyid
	if (not partyid) then
		self.guid = nil
		return
	end

	self.guid = UnitGUID(partyid)

	UpdateName(self)
	UpdateHealth(self)
	FPerl.UnitUpdateLevel(self)
	FPerl.SetManaBarType(self)
	UpdateMana(self)
	FPerl.PartyPet.UpdateCombat(self)
	FPerl.AurasRebuild(self)
	FPerl.AurasUpdate(self)
	FPerl.CheckDebuffs(self, partyid)
	FPerl.UpdateSpellRange(self, self.partyid)

	self.guid = UnitGUID(partyid)
end

-- UpdateControl
local function UpdateControl(self)
	local partyid = self.partyid
	self.nameFrame.warningIcon:SetShown(partyid and FPerl.IsCharmedPlayer(partyid) or false)
end

-- FPerl.PartyPet.UpdateCombat
function FPerl.PartyPet.UpdateCombat(self)
	local partyid = self.partyid
	if (partyid and UnitIsVisible(partyid) and UnitAffectingCombat(partyid)) then
		self.nameFrame.level:Hide()
		self.nameFrame.combatIcon:Show()
	else
		self.nameFrame.combatIcon:Hide()
		if (petconf.level) then
			self.nameFrame.level:Show()
		end
	end
	UpdateControl(self)
end

-- CombatFlash
local function CombatFlash(self, elapsed, argNew, argGreen)
	if (FPerl.CombatFlashSet(self, elapsed, argNew, argGreen)) then
		FPerl.CombatFlashSetFrames(self)
	end
end

-- OnUpdate: the combat flash only; the range poll is on the scheduler below.
local function OnUpdate(self, elapsed)
	if (not self:IsShown() or not self.partyid) then
		return
	end

	if (self.PlayerFlash) then
		CombatFlash(self, elapsed, false)
	end
	FPerl.OnUpdateIdle(self)
end

-- The range poll of the pet frames, on the scheduler, every 0.2 s (no event covers range). Health and auras
-- follow UNIT_HEALTH / UNIT_MAXHEALTH / UNIT_AURA (elements Health, Auras), a changed pet or name
-- UNIT_PET / UNIT_NAME_UPDATE (below).
local function PollFrames()
	if (not conf.rangeFinder.enabled) then
		return
	end
	for _, self in ipairs(AllPetFrames) do
		local partyid = self.partyid
		if (partyid and self:IsVisible()) then
			FPerl.UpdateSpellRange(self, partyid)
		end
	end
end

FPerl.Every(0.2, PollFrames)

-------------------
-- Event Handler --
-------------------

-- EnableEvents: called by OnLoad. The unit events follow the frame's unit (FPerl.UnitFrameSetUnit,
-- from FPerl.PartyPet.SetFrame / FPerl.PartyPet.ClearFrame, which the Party frames call).
EnableEvents = function(self)
	self.updateHealth = UpdateHealth
	self.updatePower = UpdateMana
	self.updatePowerType = FPerl.SetManaBarType
	self.auraDebuffsNeedBuffs = true
	FPerl.UnitFrameInit(self, {self.partyid}, {"Health", "Power", "PartyPet", "Auras"})
end

-- PARTY_MEMBER_ENABLE / PARTY_MEMBER_DISABLE carry the owner unit; the frames are keyed by pet unit
function Bus.PARTY_MEMBER_ENABLE(event, unit)
	local pet = string.gsub(unit, "(%a+)(%d+)", "%1pet%2")
	local frame = PartyPetFrames[pet]
	if (frame) then
		local owner
		local unitID = frame.partyid
		if (unitID == "pet" or unitID == "playerpet") then
			owner = "player"
		else
			owner = string.gsub(unitID, "(%a+)pet(%d+)", "%1%2")
		end

		if (owner ~= "player") then
			if (not SafeBool(UnitIsUnit(owner, unit), true)) then
				return
			end
		else
			return
		end

		FPerl.PartyPet.UpdateDisplay(frame)
	end
end
Bus.PARTY_MEMBER_DISABLE = Bus.PARTY_MEMBER_ENABLE

-- UNIT_COMBAT
function Events:UNIT_COMBAT(unit, action, descriptor, damage, damageType)
	if (unit ~= self.partyid) then
		return
	end
	-- set first: the flash and hit text animate even when a later line raises on a secret amount
	self:SetScript("OnUpdate", OnUpdate)

	if (action == "HEAL") then
		CombatFlash(self, 0, true, true)
	elseif (FPerl.IsHit(action, damage)) then
		CombatFlash(self, 0, true)
	end
end

-- PLAYER_ENTERING_WORLD
function Bus.PLAYER_ENTERING_WORLD()
	UpdateGUIDs()
	FPerl.PartyPet.UpdateDisplayAll()
end
-- Full refresh of every shown frame on purpose: a roster change moves members, and so their pets,
-- between unit tokens, a secret GUID cannot be compared, and UpdateDisplay is the only path that
-- re-applies name, health, power, auras and debuff highlight together. At most 5 frames, once per
-- video frame with roster events.
local rosterRedraw
local function RosterRedraw()
	rosterRedraw = nil
	FPerl.PartyPet.UpdateDisplayAll()
end

function Bus.GROUP_ROSTER_UPDATE()
	UpdateGUIDs()
	if (not rosterRedraw) then -- many roster events can occur in one video frame: one redraw after them
		rosterRedraw = true
		C_Timer.After(0, RosterRedraw)
	end
end

-- The pet frame of an owner token: player and partyN by name, raidN through the party member it is.
local function OwnerPetFrame(unit)
	if (unit == "player") then
		return PartyPetFrames["pet"]
	end
	local n = unit:match("^party(%d)$")
	if (n) then
		return PartyPetFrames["partypet"..n]
	end
	if (unit:find("^raid%d")) then
		for i = 1, GetNumSubgroupMembers() do
			if (SafeBool(UnitIsUnit(unit, "party"..i), false)) then
				return PartyPetFrames["partypet"..i]
			end
		end
	end
end

-- UNIT_PET puts a different pet (or none) on the owner's pet token, a vehicle swap a different unit:
-- redraw that owner's frame only. The bus delivers these for every unit in the world.
function Bus.UNIT_PET(event, unit)
	local frame = OwnerPetFrame(unit)
	if (frame) then
		UpdateGUIDs()
		if (frame:IsShown()) then
			FPerl.PartyPet.UpdateDisplay(frame)
		end
	end
end
Bus.UNIT_ENTERED_VEHICLE = Bus.UNIT_PET
Bus.UNIT_EXITED_VEHICLE = Bus.UNIT_PET

-- UNIT_FLAGS
function Events:UNIT_FLAGS()
	FPerl.PartyPet.UpdateCombat(self)
end

-- UNIT_NAME_UPDATE
function Events:UNIT_NAME_UPDATE()
	UpdateGUIDs()
	UpdateName(self)
end

-- UNIT_FACTION
function Events:UNIT_FACTION()
	UpdateName(self)
	FPerl.PartyPet.UpdateCombat(self)
end

-- UNIT_LEVEL
function Events:UNIT_LEVEL()
	FPerl.UnitUpdateLevel(self)
end

-- UNIT_AURA
function Events:UNIT_AURA()
	FPerl.CheckDebuffs(self, self.partyid)
end

function Events:UNIT_HEAL_PREDICTION(unit)
	if (pconf.healprediction and unit == self.partyid) then
		FPerl.SetExpectedHealth(self)
	end
end

function Events:UNIT_ABSORB_AMOUNT_CHANGED(unit)
	if (pconf.absorbs) then
		FPerl.SetExpectedAbsorbs(self)
	end
end

function Events:INCOMING_RESURRECT_CHANGED(unit)
	if (unit == self.partyid) then
		UpdateResurrectionStatus(self)
	end
end


-- EnableDisable
local function EnableDisable(self)
	if (petconf.enable) then
		RegisterUnitWatch(self)
	else
		UnregisterUnitWatch(self)
		self:Hide()
	end
end

-- ApplyLayout: the protected part of SetBits1; reads the config when it runs
local function ApplyLayout(self)
	if (not self:GetParent()) then
		self:SetParent(_G["FPerl_party"..self:GetID()])
	end

	if (petconf.name) then
		self.nameFrame:Show()
		self.nameFrame:SetHeight(20)
	else
		self.nameFrame:Hide()
		self.nameFrame:SetHeight(4)
	end

	self:SetHeight(petconf.mana and 50 or 40)
	FPerl.SetScale(self, petconf.scale)
	-- a RIGHT aura block of the member frame sits past this frame
	local member = _G["FPerl_party"..self:GetID()]
	if (member and member.buffContainer) then
		FPerl.AurasPlace(member)
	end
end

-- FPerl.PartyPet.SetBits1
function FPerl.PartyPet.SetBits1(self)
	FPerl.AfterCombatFor(ApplyLayout, self)

	if (petconf.mana) then
		self.statsFrame:SetHeight(33)
		self.statsFrame.manaBar:Show()
		if (petconf.percent) then
			self.statsFrame.manaBar.text:Show()
		else
			self.statsFrame.manaBar.text:Hide()
		end
	else
		self.statsFrame:SetHeight(23)
		self.statsFrame.manaBar:Hide()
	end

	if (petconf.level) then
		self.nameFrame.level:Show()
	else
		self.nameFrame.level:Hide()
	end

	FPerl.StatsFrameSetup(self)

	if (self:IsShown()) then
		FPerl.PartyPet.UpdateDisplay(self)
	end

	FPerl.AfterCombatFor(EnableDisable, self)
end

-- FPerl.PartyPet.SetBits
function FPerl.PartyPet.SetBits()
	local d = FPerl.Dev; if (d and d.listener) then d.Emit("redisplay.partypet") end
	for k, v in pairs(AllPetFrames) do
		FPerl.PartyPet.SetBits1(v)
	end
end
