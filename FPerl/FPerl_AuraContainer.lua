-- Author: Resike
-- License: GNU GPL v3, 18 October 2014

-- Blizzard's AuraContainer as F-Perl uses it: loading it, the reconfigure gate while auras are secret, building
-- a frame's containers and initialising their buttons.

-- FPerl.HasAuraContainerNow()
-- Blizzard_AuraContainer is load-on-demand, so the one-shot check in FPerl_Values.lua
-- can run before it exists and freeze the flag false for the session.
-- Checks again on demand and loads it.
function FPerl.HasAuraContainerNow()
	if (not C_XMLUtil or type(C_XMLUtil.GetTemplateInfo) ~= "function") then
		return false
	end
	if (C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate") ~= nil) then
		FPerl.ForeverAPI.auraContainer = true
		return true
	end
	-- LoadAddOn is not safe to call in combat lockdown; try again once out.
	if (InCombatLockdown()) then
		return false
	end
	local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
	if (type(loader) == "function") then
		FPerl.Pcall(loader, "Blizzard_AuraContainer")
	end
	local present = C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate") ~= nil
	FPerl.ForeverAPI.auraContainer = present
	return present
end

-- Room under an aura row for its duration text (GameFontNormalSmall), used
-- between rows and between a frame's buff and debuff containers.
FPerl.AuraTextGap = 12

-- FPerl.AuraGap(c): the room under an aura line for its duration text; 0 while duration text is off
-- (the global buffs.countdown, or c.auraText == false for the frame whose options are c).
function FPerl.AuraGap(c)
	if (c and c.auraText == false) then
		return 0
	end
	return FPerl.layout.buffs.countdown and FPerl.AuraTextGap or 0
end

-- FPerl.AuraContainerSafeToReconfigure()
-- An already-adopted group/button can reject reconfiguration while secret.
-- Creating one fresh is fine; touching a live one must defer.
function FPerl.AuraContainerSafeToReconfigure()
	return not FPerl.AurasSecret()
end

-- FPerl.AuraContainerGate(frame)
-- The one gate for reconfiguring a live container or its buttons (AddAuraGroup on a live container
-- included): while auras are secret the client rejects it ("forbidden object"), so nothing is touched,
-- the frame is marked pending, and the next FPerl.AurasUpdate with auras readable applies the spec.
-- Returns true when it is safe to go on.
function FPerl.AuraContainerGate(frame)
	if (FPerl.AuraContainerSafeToReconfigure()) then
		return true
	end
	frame.auraContainerPending = true
	return false
end

local function sameFilters(a, b)
	a, b = a or {}, b or {}
	for k, v in pairs(a) do
		if (b[k] ~= v) then
			return false
		end
	end
	for k in pairs(b) do
		if (a[k] == nil) then
			return false
		end
	end
	return true
end

local function groupLayout(g)
	return {
		elementWidth = g.size,
		elementHeight = g.size,
		elementSpacing = 3,
		lineSpacing = g.gap or FPerl.AuraGap(),
		layoutIndex = g.layoutIndex,
	}
end

-- FPerl.AuraContainerCreate(self, holderKey, name, groups, lineSize)
-- Builds a holder + AuraContainer pair holding the groups of FPerl.AurasGroups; caller positions the
-- holder. Every frame goes through here so the setup steps that each silently break rendering when
-- missing live in one place.
function FPerl.AuraContainerCreate(self, holderKey, name, groups, lineSize)
	local level = self:GetFrameLevel() + 10
	local holder = self[holderKey]
	if (not holder) then
		holder = CreateFrame("Frame", nil, self, "DisableUntrustedLayoutScriptsTemplate")
		self[holderKey] = holder
	end
	holder:SetFrameLevel(level)
	holder:Show()

	-- cfg[key] is the group's current spec; its buttons' init reads it
	local container = name and _G[name]
	local cfg
	-- on a frame that sets auraCancel (Target, the player's buffs), right-click on a buff button cancels the player's own buff
	local cancel = holderKey == "buffHalfFrame" and self.auraCancel or false
	-- on a frame that sets auraSteal (target, focus), buff buttons get the StealMe ring while buffs.stealAnim is
	-- on; read on every rebuild, so the option applies without a reload
	local bconf = self.conf and self.conf.buffs
	local steal = holderKey == "buffHalfFrame" and self.auraSteal and bconf and bconf.stealAnim and true or false
	local function addGroup(g)
		cfg[g.key] = g
		container:AddAuraGroup(g.key, g.filter, {
			maxFrameCount = g.maxFrameCount,
			layout = groupLayout(g),
			candidateFilters = g.candidateFilters,
			initializeFrame = function(button)
				local cg = cfg[g.key]
				FPerl.AuraContainerInitButtonCommon(button, cg, cancel, container.fperlSteal)
			end,
		})
	end

	-- Frames cannot be destroyed, so a rebuild reconfigures the existing container;
	-- creating a new one each time would leak its frames on every reset.
	if (container and container.fperlAuraCfg) then
		if (not FPerl.AuraContainerGate(self)) then
			return container, holder
		end
		cfg = container.fperlAuraCfg
		container.fperlSteal = steal
		container:SetFrameLevel(level)
		container:SetUnit(self.partyid)
		-- groups are never removed: those the spec does not ask for are disabled
		local wanted = {}
		for _, g in ipairs(groups) do
			wanted[g.key] = true
		end
		for key in pairs(cfg) do
			if (not wanted[key] and container:IsAuraGroupEnabled(key)) then
				container:SetAuraGroupEnabled(key, false)
			end
		end
		for _, g in ipairs(groups) do
			if (not container:HasAuraGroup(g.key)) then
				addGroup(g)
			else
				local old = cfg[g.key]
				cfg[g.key] = g
				if (not container:IsAuraGroupEnabled(g.key)) then
					container:SetAuraGroupEnabled(g.key, true)
				end
				container:SetAuraGroupFilterString(g.key, g.filter)
				if (not sameFilters(old and old.candidateFilters, g.candidateFilters)) then
					container:SetAuraGroupCandidateFilters(g.key, g.candidateFilters or {})
				end
				container:SetAuraGroupMaxFrameCount(g.key, g.maxFrameCount)
				container:SetAuraGroupLayout(g.key, groupLayout(g))
				for i = 1, container:GetAuraGroupFrameCount(g.key) do
					FPerl.AuraContainerInitButtonCommon(container:GetAuraGroupFrame(g.key, i), g, cancel, steal)
				end
			end
		end
		if (container.SetFlowLayoutMaximumLineSize) then
			container:SetFlowLayoutMaximumLineSize(lineSize)
		end
		return container, holder
	end

	cfg = {}
	container = CreateFrame("AuraContainer", name, holder, "CustomAuraContainerTemplate,DisableUntrustedLayoutScriptsTemplate")
	container.fperlAuraCfg = cfg
	container.fperlSteal = steal
	container:ClearAllPoints()
	container:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	container:SetFrameLevel(level)
	container:SetSize(1, 1)
	container:SetUnit(self.partyid)
	for _, g in ipairs(groups) do
		addGroup(g)
	end
	if (container.SetFlowLayoutMaximumLineSize) then
		container:SetFlowLayoutMaximumLineSize(lineSize)
	end
	return container, holder
end

-- The StealMe ring's options for AddDispelTypeTexture: shown on stealable buffs only, whatever their dispel
-- type. The container decides per aura (isStealable may be secret), so the ring's shown state is Blizzard's.
local stealOptions
local function getStealOptions()
	if (not stealOptions) then
		local asset = {asset = "Interface\\AddOns\\FPerl\\Images\\StealMe"} -- the container sets it on every show
		stealOptions = {
			showWhenHarmful = false,
			showWhenHelpful = true,
			showWithoutDispelType = true,
			stealableFilter = Enum.CustomAuraButtonDispelTypeStealableFilter.Stealable,
			style = Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset,
			customDispelAssetMap = {None = asset, Magic = asset, Curse = asset, Disease = asset, Poison = asset, Enrage = asset},
		}
	end
	return stealOptions
end

-- The ring turns once in 4 seconds, clockwise. An aura button blocks untrusted OnShow scripts on itself and
-- its children, and while auras are secret it and all it holds are forbidden to addon code, so the animation
-- starts at creation and one shared driver restarts any that stopped (a hidden region's animation stops)
-- only while auras are readable: a ring first shown, or shown again, in combat stands still until combat ends.
local stealAnims = {}
local stealDriver
local stealElapsed = 0
local function stealDriverOnUpdate(_, elapsed)
	stealElapsed = stealElapsed + elapsed
	if (stealElapsed < 0.5) then
		return
	end
	stealElapsed = 0
	if (not FPerl.AuraContainerSafeToReconfigure()) then
		return
	end
	for anim in pairs(stealAnims) do
		if (not anim:IsPlaying()) then
			anim:Play()
		end
	end
end

local function addStealRing(button)
	local carrier = CreateFrame("Frame", nil, button)
	carrier:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
	carrier:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
	local tex = carrier:CreateTexture(nil, "OVERLAY")
	tex:SetAllPoints(carrier)
	tex:Hide()
	local anim = tex:CreateAnimationGroup()
	local rot = anim:CreateAnimation("Rotation")
	rot:SetDuration(4)
	rot:SetDegrees(-360)
	rot:SetOrigin("CENTER", 0, 0)
	anim:SetLooping("REPEAT")
	anim:Play()
	stealAnims[anim] = true
	if (not stealDriver) then
		stealDriver = CreateFrame("Frame")
		stealDriver:SetScript("OnUpdate", stealDriverOnUpdate)
	end
	button.stealCarrier = carrier
	button.stealAnim = anim
	button:AddDispelTypeTexture(tex, getStealOptions())
end

-- The container keeps the ring once given, so turning buffs.stealAnim off hides its carrier (the container
-- still shows or hides the texture inside it) and stops its animation
local function setStealRingShown(button, shown)
	local anim = button.stealAnim
	button.stealCarrier:SetShown(shown)
	if (shown) then
		stealAnims[anim] = true
		if (not anim:IsPlaying()) then
			anim:Play()
		end
	else
		stealAnims[anim] = nil
		anim:Stop()
	end
end

-- FPerl.AuraContainerInitButtonCommon(button, g, cancel, steal)
-- g is the group spec of FPerl.AurasGroups: size, cooldown (swipe) and countdown (duration text).
-- cancel: right-click cancels the aura. steal: the spinning StealMe ring marks stealable buffs (false hides a
-- ring made earlier). Runs again on every reconfigure.
-- An aura button arrives blank: no icon texture, no cooldown. Skip creating them
-- and it still sizes, lays out and tooltips correctly while drawing nothing at
-- all. Per-aura detail stays Blizzard's to draw.
function FPerl.AuraContainerInitButtonCommon(button, g, cancel, steal)
	if (not button) then
		return
	end
	local size, showSwipe = g.size, g.cooldown
	if (size) then
		button:SetSize(size, size)
	end
	if (not button.icon and button.SetIcon) then
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetAllPoints(button)
		button:SetIcon(button.icon)
	end
	if (not button.cooldown and button.SetDurationCooldown) then
		button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
		button.cooldown:SetAllPoints(button)
		button.cooldown:SetReverse(true)
		button:SetDurationCooldown(button.cooldown)
	end
	-- Blizzard fills both strings, secret values included: the buff bar's gold
	-- duration text under the icon and its stack count.
	if (not button.fperlDuration and button.SetDurationText) then
		button.fperlDuration = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		button.fperlDuration:SetPoint("TOP", button, "BOTTOM")
	end
	if (button.fperlDuration) then
		if (g.countdown) then
			button.fperlDuration:Show()
			button:SetDurationText(button.fperlDuration)
		elseif (button.ClearDurationText) then
			button:ClearDurationText()
			button.fperlDuration:Hide()
		end
	end
	-- tooltips off: the button ignores the mouse, and right-click cancel goes with it (the game shows a
	-- tooltip on every aura button that has the mouse)
	button:EnableMouse((FPerl.layout and FPerl.layout.tooltip and FPerl.layout.tooltip.enableBuffs) and true or false)
	if (cancel and button.SetCancelAuraButtons) then
		button:SetCancelAuraButtons("RightButtonUp")
	end
	if (not button.countText and button.SetApplicationCount) then
		-- A region draws under every child frame of its parent, so the count sits
		-- on a frame above the cooldown swipe.
		local carrier = CreateFrame("Frame", nil, button)
		carrier:SetAllPoints(button)
		button.countCarrier = carrier
		button.countText = carrier:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		button.countText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
		button:SetApplicationCount(button.countText)
	end
	if (steal and not button.stealCarrier and button.AddDispelTypeTexture) then
		addStealRing(button)
	end
	if (button.stealCarrier) then
		setStealRingShown(button, steal and true or false)
	end
	-- the container moves its buttons to its own level when it is reconfigured: the children follow;
	-- the ring draws over the swipe, the count over the ring
	if (button.cooldown) then
		button.cooldown:SetFrameLevel(button:GetFrameLevel() + 1)
	end
	if (button.stealCarrier) then
		button.stealCarrier:SetFrameLevel(button:GetFrameLevel() + 2)
	end
	if (button.countCarrier) then
		button.countCarrier:SetFrameLevel(button:GetFrameLevel() + 3)
	end
	if (button.cooldown) then
		if (button.cooldown.SetDrawEdge) then
			button.cooldown:SetDrawEdge(false)
		end
		if (button.cooldown.SetDrawSwipe) then
			button.cooldown:SetDrawSwipe(showSwipe and true or false)
		end
		-- Countdown-text handling for container buttons:
		-- without it every icon force-shows Blizzard's
		-- numbers whatever the option says, and OmniCC-style addons attach too
		-- (F-Perl does not support them: noCooldownCount keeps them off).
		local bconf = FPerl.layout and FPerl.layout.buffs
		if (button.cooldown.SetHideCountdownNumbers) then
			button.cooldown:SetHideCountdownNumbers(not (bconf and bconf.blizzard))
		end
		button.cooldown.noCooldownCount = true
	end
end
