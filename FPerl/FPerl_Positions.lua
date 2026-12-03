-- Frame positions. The active layout's `positions` (FPerl.layout.positions, FPerl.SavePosition) is the only store and
-- FPerl.DefaultPoints (below) the only default; the client's layout cache is not used
-- (SetDontSavePosition), so a frame is where FPerl.PlaceFrame puts it.

-- FPerl.FramePointUI(frame)
-- The frame's top-left times its own scale, and that scale. GetLeft/GetTop and SetPoint offsets are
-- in the frame's own units; these are UIParent units for a frame parented to UIParent. A frame
-- under another parent (the minimap button, the pet target) keeps the units of its saved entries
-- from before they were scaled by the parent. nil if unanchored.
function FPerl.FramePointUI(frame)
	local left, top = frame:GetLeft(), frame:GetTop()
	if (not left or not top) then
		return
	end
	local ratio = frame:GetScale()
	return left * ratio, top * ratio, ratio
end

-- FPerl.SetPointUI(frame, left, top)
-- Anchor the frame's top-left at a point in FPerl.FramePointUI's units (its inverse).
function FPerl.SetPointUI(frame, left, top)
	local ratio = frame:GetScale()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / ratio, top / ratio)
end

-- FPerl.SetScale(frame, scale)
-- SetScale that keeps the frame's anchor points where they are on screen. SetPoint offsets are in the
-- frame's own units, so a bare SetScale moves the frame toward or away from what it is anchored to.
-- A root frame's position is saved too: its default offsets would place it elsewhere at the new scale.
function FPerl.SetScale(frame, scale)
	local old = frame:GetScale()
	if (math.abs(old - scale) < 1e-6) then
		return
	end
	local points = {}
	for i = 1, frame:GetNumPoints() do
		points[i] = {frame:GetPoint(i)}
	end
	frame:SetScale(scale)
	if (#points == 0) then
		return
	end
	local k = old / scale
	frame:ClearAllPoints()
	for _, p in ipairs(points) do
		frame:SetPoint(p[1], p[2], p[3], (p[4] or 0) * k, (p[5] or 0) * k)
	end
	local name = frame:GetName()
	if (name and FPerl.DefaultPoints[name]) then
		-- not snapped: a slider step would move the frame to the grid
		FPerl.AlignmentGridHold(true)
		FPerl.SavePosition(frame)
		FPerl.AlignmentGridHold(false)
		FPerl.PlaceFrame(frame) -- the same spot, anchored as a load anchors it
	end
end

-- FPerl.AfterPlace[name](frame, pos): run in place of the saved size when a frame of that name gets its saved
-- position; an addon that keeps a frame's size elsewhere sets it.
FPerl.AfterPlace = {}

-- FPerl.PlaceFrame(frame)
-- The saved position, else the default point; sizes of a resizable frame come with the saved one.
-- A protected frame is queued in combat (the unit frames are secure); others are placed at once.
function FPerl.PlaceFrame(frame)
	if (InCombatLockdown() and frame:IsProtected()) then
		FPerl.AfterCombatFor(FPerl.PlaceFrame, frame)
		return
	end
	frame:SetDontSavePosition(true)

	local name = frame:GetName()
	local saved = FPerl.GetSavePositionTable()
	local pos = saved and saved[name]
	if (pos and pos.left and pos.top) then
		FPerl.SetPointUI(frame, pos.left, pos.top)
		if (FPerl.AfterPlace[name]) then
			FPerl.AfterPlace[name](frame, pos)
		elseif (pos.height and pos.width) then
			if (frame:IsResizable()) then
				frame:SetHeight(pos.height)
				frame:SetWidth(pos.width)
			else
				pos.height, pos.width = nil, nil
			end
		end
	elseif (FPerl.DefaultPoints[name]) then
		frame:ClearAllPoints()
		for _, p in ipairs(FPerl.DefaultPoints[name]) do
			frame:SetPoint(unpack(p))
		end
	end
end

-- FPerl.PlaceNewFrames
-- Every default frame that exists and has no anchor yet: each F-Perl addon's ADDON_LOADED. Frames
-- created in Lua place themselves.
function FPerl.PlaceNewFrames()
	for name in pairs(FPerl.DefaultPoints) do
		local frame = _G[name]
		if (frame and frame:GetNumPoints() == 0) then
			FPerl.PlaceFrame(frame)
		end
	end
end

-- Upvalues for the code below
local _G = _G
local ipairs = ipairs
local max = max
local min = min
local pairs = pairs
local unpack = unpack
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsShiftKeyDown = IsShiftKeyDown
local GameTooltip = GameTooltip
local UIParent = UIParent

-- FPerl.GetSavePositionTable(create)
-- The active layout's positions, {[frameName] = {left, top, width, height}}; nil when it has none, unless create.
function FPerl.GetSavePositionTable(create)
	if (not FPerl.layout) then
		return
	end
	if (not FPerl.layout.positions and create) then
		FPerl.layout.positions = {}
	end
	return FPerl.layout.positions
end


-- The only default layout: FPerl.PlaceFrame applies it to a frame with no saved position. The
-- frames have no XML anchors. Entries are {point, relativeTo, relativePoint, x, y}; relativeTo is
-- a frame name.
local function TopLeft(x, y) return {{"TOPLEFT", "UIParent", "TOPLEFT", x, y}} end
FPerl.DefaultPoints = {
	FPerl_Player = TopLeft(35, -16),
	FPerl_Player_Pet = TopLeft(92, -156),
	FPerl_Target = TopLeft(300, -16),
	FPerl_Focus = TopLeft(701, -360),
	FPerl_TargetTarget = TopLeft(593, -16),
	FPerl_Party_Anchor = TopLeft(38, -330),
	FPerl_Raid_TitlePets = TopLeft(680, -500),
	FPerl_MinimapButton_Frame = {{"CENTER", "Minimap", "RIGHT", 0, 0}},
	-- Created in FPerl.TargetTarget.SetBits.
	FPerl_TargetTargetTarget = {{"TOPLEFT", "FPerl_TargetTargetstatsFrame", "TOPRIGHT", 44, 0}},
	FPerl_FocusTarget = {{"TOPLEFT", "FPerl_FocuslevelFrame", "TOPRIGHT", 48, 0}},
	FPerl_PetTarget = {{"TOPLEFT", "FPerl_Player_PetnameFrame", "TOPRIGHT", 57, 0}},
}
for i, x in ipairs({0, 80, 160, 240, 320, 400, 480, 560, 640, 720, 800, 880, 880}) do
	FPerl.DefaultPoints["FPerl_Raid_Title"..i] = TopLeft(x, -715)
end
-- The defaults keep clear of Blizzard's default HUD (minimap, buffs and tracker top right, chat bottom left, bars bottom,
-- widgets top centre): unit frames top left, party down the left side above the chat, Focus below the target of target.
-- Raid groups 1-4 in a row right of the party column, 5-8 under them (a group is 80 x 226); titles 9-13 hold no members and
-- keep the row above.
for i = 1, 8 do
	FPerl.DefaultPoints["FPerl_Raid_Title"..i] = TopLeft(350 + (i - 1) % 4 * 80, i <= 4 and -405 or -635)
end

-- FPerl.SavePosition
-- The saved position is the frame's top-left in UIParent units (FPerl.FramePointUI).
function FPerl.SavePosition(self)
	local name = self:GetName()
	if (name) then
		local l, t = FPerl.FramePointUI(self)
		local h = self:IsResizable() and self:GetHeight()
		local w = self:IsResizable() and self:GetWidth()

		local table = FPerl.GetSavePositionTable(true)
		if (table) then
			if (t and l) then
				if (not table[name]) then
					table[name] = {}
				end
				table[name].top = t
				table[name].left = l
				table[name].height = h
				table[name].width = w
			else
				table[name] = nil
			end
		end
	end
	FPerl.AlignmentGridSnapSaved(self)
end

-- FPerl.RestoreAllPositions
-- Places every default frame and every frame with a saved position.
function FPerl.RestoreAllPositions()
	if (InCombatLockdown()) then
		FPerl.AfterCombat(FPerl.RestoreAllPositions)
		return
	end
	local names = {}
	for name in pairs(FPerl.DefaultPoints) do
		names[name] = true
	end
	local table = FPerl.GetSavePositionTable()
	if (table) then
		for k in pairs(table) do
			if (k == "FPerl_Runes" or k == "FPerl_RaidHelper_Frame" or k == "FPerl_RaidMonitor_Frame" or k == "FPerl_Check"
				or k == "FPerl_CheckAnchor" or k == "FPerl_AdminFrame" or k == "FPerl_Assists_Frame") then
				-- An entry under one of these names is stale: these frames are placed through their
				-- anchors (FPerl_MTList_Anchor, FPerl_RaidMonitor_Anchor, FPerl_AdminFrameAnchor,
				-- FPerl_Assists_FrameAnchor), and F-Perl has no FPerl_Runes, FPerl_Check or FPerl_CheckAnchor frame.
				table[k] = nil
			else
				names[k] = true
			end
		end
	end
	for name in pairs(names) do
		local frame = _G[name]
		if (frame) then
			FPerl.PlaceFrame(frame)
		end
	end
	-- The login alignment ran before this placed the title.
	if (FPerl.RaidPets.Align) then
		FPerl.RaidPets.Align()
	end
end

---------------------------------
-- Scaling frame corner thingy --
---------------------------------
-- Seems a convoluted way of doing things, rather than just anchoring bottomleft, topright.. but
-- doing that introduces a really ugly latency between the anchor moving and the frame scaling because
-- the OnSizeChanged event is fired on the frame after the actual resize took place.

local scaleIndication

local function scaleMouseDown(self)

	GameTooltip:Hide()

	if (self.resizable and IsShiftKeyDown()) then
		self.sizing = true
	elseif (self.scalable) then
		self.scaling = true
	end

	if (not scaleIndication) then
		scaleIndication = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate")
		scaleIndication:SetWidth(100)
		scaleIndication:SetHeight(18)
		scaleIndication.text = scaleIndication:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		scaleIndication.text:SetAllPoints()
		scaleIndication.text:SetJustifyH("LEFT")
	end

	scaleIndication:Show()
	scaleIndication:ClearAllPoints()
	scaleIndication:SetPoint("LEFT", self, "RIGHT", 4, 0)

	if (self.scaling) then
		scaleIndication.text:SetFormattedText("%.1f%%", self.frame:GetScale() * 100)
	else
		scaleIndication.text:SetFormattedText("%dx%d", self.frame:GetWidth(), self.frame:GetHeight())
	end

	self.anchor:StartSizing(self.resizeTop and "TOPRIGHT" or nil)

	self.oldBdBorder = {self.frame:GetBackdropBorderColor()}
	self.frame:SetBackdropBorderColor(1, 1, 0.5, 1)
end

local function scaleMouseUp(self)
	self.anchor:StopMovingOrSizing()

	scaleIndication:Hide()

	FPerl.SavePosition(self.anchor)

	if (self.resizeTop) then
		FPerl.SwitchAnchor(self.anchor, "BOTTOMLEFT")
	end

	if (self.scaling) then
		if (self.onScaleChanged) then
			self:onScaleChanged(self.frame:GetScale())
		end
	end

	if (self.sizing) then
		if (self.onSizeChanged) then
			self:onSizeChanged(self.frame:GetWidth(), self.frame:GetHeight())
		end
	end

	if (self.oldBdBorder) then
		self.frame:SetBackdropBorderColor(unpack(self.oldBdBorder))
		self.oldBdBorder = nil
	end

	self.scaling = nil
	self.sizing = nil
end

local function scaleMouseChange(self)
	if (self.corner.sizing) then
		self.corner.frame:SetWidth(self:GetWidth() / self.corner.frame:GetScale())
		self.corner.frame:SetHeight(self:GetHeight() / self.corner.frame:GetScale())

		self.corner.startSize.w = self.corner.frame:GetWidth()
		self.corner.startSize.h = self.corner.frame:GetHeight()

		if (scaleIndication and scaleIndication:IsShown()) then
			scaleIndication.text:SetFormattedText("|c00FFFF80%d|c00808080x|c00FFFF80%d", self.corner.frame:GetWidth(),
				self.corner.frame:GetHeight())
		end

	elseif (self.corner.scaling) then
		local w = self:GetWidth()
		if (w) then
			self.corner.scaling = nil
			local ratio = self.corner.frame:GetWidth() / self.corner.frame:GetHeight()
			local s = min(self.corner.maxScale, max(self.corner.minScale, w / self.corner.startSize.w))	-- New Scale

			w = self.corner.startSize.w * s		-- Set height and width of anchor window to match ratio of actual
			if (self.corner.resizeTop) then
				FPerl.SwitchAnchor(self, "BOTTOMLEFT")
				self:SetWidth(w)
				self:SetHeight(w / ratio)
			else
				self:SetWidth(w)
				self:SetHeight(w / ratio)
			end

			if (scaleIndication and scaleIndication:IsShown()) then
				scaleIndication.text:SetFormattedText("%.1f%%", s * 100)
			end

			self.corner.frame:SetScale(s)
			self.corner.scaling = true
		end
	end
end

-- scaleMouseEnter
local function scaleMouseEnter(self)
	self.tex:SetVertexColor(1, 1, 1, 1)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if (self.scalable) then
		GameTooltip:SetText(FPERL_DRAGHINT1, nil, nil, nil, nil, true)
	end
	if (self.resizable) then
		GameTooltip:AddLine(FPERL_DRAGHINT2, nil, nil, nil, true)
	end
	GameTooltip:Show()
end

-- scaleMouseLeave
local function scaleMouseLeave(self)
	self.tex:SetVertexColor(1, 1, 1, 0.5)
	GameTooltip:Hide()
end

-- FPerl.RegisterScalableFrame
function FPerl.RegisterScalableFrame(self, anchorFrame, minScale, maxScale, resizeTop, resizable, scalable)
	if (scalable == nil) then
		scalable = true
	end

	if (not self.corner) then
		self.corner = CreateFrame("Frame", nil, self)
		self.corner:SetFrameLevel(self:GetFrameLevel() + 3)
		self.corner:EnableMouse(true)
		self.corner:SetScript("OnMouseDown", scaleMouseDown)
		self.corner:SetScript("OnMouseUp", scaleMouseUp)
		self.corner:SetScript("OnEnter", scaleMouseEnter)
		self.corner:SetScript("OnLeave", scaleMouseLeave)
		self.corner:SetHeight(12)
		self.corner:SetWidth(12)

		anchorFrame:SetScript("OnSizeChanged", scaleMouseChange)
		anchorFrame.corner = self.corner

		self.corner.tex = self.corner:CreateTexture(nil, "BORDER")
		self.corner.tex:SetTexture("Interface\\AddOns\\FPerl\\Images\\FPerl_Elements")
		self.corner.tex:SetAllPoints()
		self.corner.tex:SetVertexColor(1, 1, 1, 0.5)

		self.corner.anchor = anchorFrame
		self.corner.frame = self
	end

	if (self.SetResizeBounds) then
		self:SetResizeBounds(10, 10)
	else
		self:SetMinResize(10, 10)
	end

	self.corner.scalable = scalable
	self.corner.resizable = resizable
	self.corner.resizeTop = resizeTop
	self.corner.minScale = minScale or 0.4
	self.corner.maxScale = maxScale or 5
	self.corner.startSize = {w = self:GetWidth(), h = self:GetHeight()}

	local bgDef = self:GetBackdrop()

	self.corner:ClearAllPoints()
	if (resizeTop) then
		self.corner.tex:SetTexCoord(0.78125, 1, 0.5, 0.703125)
		self.corner:SetPoint("TOPRIGHT", -bgDef.insets.right, -bgDef.insets.top)
		self.corner:SetHitRectInsets(0, -6, -6, 0)		-- So the click area extends over the tooltip border
	else
		self.corner.tex:SetTexCoord(0.78125, 1, 0.78125, 1)
		self.corner:SetPoint("BOTTOMRIGHT", -bgDef.insets.right, bgDef.insets.bottom)
		self.corner:SetHitRectInsets(0, -6, 0, -6)		-- So the click area extends over the tooltip border
	end

	self.corner.scaling = true
	scaleMouseChange(anchorFrame)
	self.corner.scaling = nil
end
