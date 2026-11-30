-- Author: Resike
-- License: GNU GPL v3, 29 June 2007 (see LICENSE.txt)

-- FPerl.RaidHelper.MTListUnitOnEnter
function FPerl.RaidHelper.MTListUnitOnEnter(self)

	local conf = FPerlRaidHelperDB
	-- both sides in screen pixels: the frame's center is in its own scale, the screen width in UIParent's
	local x = FPerl_RaidHelper_Frame:GetCenter() * FPerl_RaidHelper_Frame:GetEffectiveScale()
	local a1, a2 = "ANCHOR_LEFT", "ANCHOR_TOPLEFT"
	if (x < GetScreenWidth() * UIParent:GetEffectiveScale() / 2) then
		a1, a2 = "ANCHOR_RIGHT", "ANCHOR_TOPRIGHT"
	end

	if (conf.Tooltips == 1) then
		local partyid = SecureButton_GetUnit(self)

		if (partyid and UnitName(partyid) and conf.TooltipsWhich == 2) then
			GameTooltip:SetOwner(self, a1)
			GameTooltip:SetUnit(partyid)

			if (self.type == "MTT" and conf.TooltipsWhich == 2) then
				local parentID = SecureButton_GetUnit(self:GetParent())
				if (parentID) then
					FPerl_BottomTip:SetOwner(GameTooltip, a2, 0, 10)
					FPerl_BottomTip:SetUnit(parentID)

					FPerl_BottomTip.NineSlice:SetCenterColor(0.1, 0.4, 0.1, 0.75)
				end
			end
		else
			if (conf.TooltipsWhich == 0) then
				GameTooltip:SetOwner(self, a1)
				GameTooltip:SetUnit(partyid)
			else
				if (self.type == "MTT") then
					partyid = SecureButton_GetUnit(self:GetParent())
				end

				GameTooltip:SetOwner(self, a1)
				GameTooltip:SetUnit(partyid)

				GameTooltip.NineSlice:SetCenterColor(0.1, 0.4, 0.1, 0.75)
			end
		end
	end
end
