--[[
Tooltip.lua - "Gradient Grinder 72.1 · main Braunerr" on players who have a
public profile on mrmythical.com (as shipped in Data/Profiles.lua):

- unit tooltips (players you mouse over, target, party frames),
- the leader of a group in the Group Finder's search results,
- applicants to your group.

Names of units can be secret values in Midnight (combat, instances, chat
lockdown); every one is checked before it is used.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Tooltip = {}
GG.Tooltip = Tooltip

local isSecret = function(v)
	return issecretvalue and issecretvalue(v) or false
end

--- The tooltip text for a profile: "Gradient Grinder 72.1 · main Braunerr", coloured.
function Tooltip.LineFor(profile, prefix)
	local G, Format = GG.Gradient, GG.Format
	local gradient = tonumber(profile.gradient) or 0
	local points = G.Points(gradient)
	local bar = GG.GetBar()
	local value = points
	if bar then
		local r, g, b = G.RgbAtPlace(bar, gradient)
		value = Format.Colored(("%02x%02x%02x"):format(r, g, b), points)
	end
	local text = ("|cffd9b340Gradient Grinder|r %s |cff999999·|r main %s"):format(value, profile.main or "?")
	if prefix then
		text = prefix .. text
	end
	return text
end

local function addFor(tooltip, fullName, prefix)
	if isSecret(fullName) or type(fullName) ~= "string" or fullName == "" then
		return false
	end
	local profile = GG.ProfileIndex.FindFullName(fullName)
	if not profile then
		return false
	end
	tooltip:AddLine(Tooltip.LineFor(profile, prefix))
	return true
end

local function onUnitTooltip(tooltip)
	if tooltip ~= GameTooltip or not tooltip.GetUnit then
		return
	end
	local _, unit = tooltip:GetUnit()
	if isSecret(unit) or not unit then
		return
	end
	local isPlayer = UnitIsPlayer(unit)
	if isSecret(isPlayer) or not isPlayer then
		return
	end
	local name, realm = UnitFullName(unit)
	if isSecret(name) or isSecret(realm) or not name then
		return
	end
	if realm and realm ~= "" then
		name = name .. "-" .. realm
	end
	addFor(tooltip, name)
end

-- Group Finder search result: the leader of the group.
local function onSearchEntryTooltip(tooltip, resultID)
	if not tooltip or not resultID or not C_LFGList or not C_LFGList.GetSearchResultInfo then
		return
	end
	local info = C_LFGList.GetSearchResultInfo(resultID)
	if isSecret(info) or type(info) ~= "table" then
		return
	end
	local leader = info.leaderName
	if addFor(tooltip, leader, "Leader: ") then
		tooltip:Show()
	end
end

-- Group Finder applicant to your group.
local function onApplicantMemberEnter(member)
	if not member or not C_LFGList or not C_LFGList.GetApplicantMemberInfo then
		return
	end
	local parent = member:GetParent()
	local applicantID = parent and parent.applicantID
	local memberIdx = member.memberIdx
	if not applicantID or not memberIdx then
		return
	end
	local name = C_LFGList.GetApplicantMemberInfo(applicantID, memberIdx)
	if GameTooltip:IsOwned(member) and addFor(GameTooltip, name) then
		GameTooltip:Show()
	end
end

local unitHooked, lfgHooked = false, false

local function hookGroupFinder()
	if lfgHooked then
		return
	end
	if type(LFGListUtil_SetSearchEntryTooltip) == "function" and type(LFGListApplicantMember_OnEnter) == "function" then
		hooksecurefunc("LFGListUtil_SetSearchEntryTooltip", onSearchEntryTooltip)
		hooksecurefunc("LFGListApplicantMember_OnEnter", onApplicantMemberEnter)
		lfgHooked = true
	end
end

--- Called once the saved variables are loaded.
function Tooltip.Install()
	if not unitHooked and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnitTooltip)
		unitHooked = true
	end
	hookGroupFinder()
end

function Tooltip.OnAddonLoaded(name)
	if name == "Blizzard_GroupFinder" then
		hookGroupFinder()
	end
end

return Tooltip
