--[[
Core.lua - Mr. Mythical: Gradient Grinder

Records your characters' Mythic+ scores as you log in to them, and opens the
Gradient Grinder window (/gg, /gradient, the addon compartment or a key
binding). /gg Name-Realm, or /gg target, shows another player's public
profile from mrmythical.com, when the shipped data has it.
]]

local ADDON_NAME = ...
local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

GG.ADDON_NAME = ADDON_NAME or "MrMythicalGradientGrinder"
GG.lib = LibStub("LibMrMythicalUI-1.0")

local lib = GG.lib
local Recorder = GG.Recorder
local Format = GG.Format

-- Unit-derived values can be secret in Midnight (combat, instances); they
-- cannot be compared, joined or used as keys.
local function isSecret(v)
	return issecretvalue and issecretvalue(v) or false
end
GG.IsSecret = isSecret

local function print(...)
	DEFAULT_CHAT_FRAME:AddMessage("|cffd9b340Gradient Grinder|r: " .. table.concat({ ... }, " "))
end
GG.Print = print

--- The colour bar for the shipped tiers (nil when the data is broken).
function GG.GetBar()
	local tiers = GG.ScoreTiers and GG.ScoreTiers.tiers
	return tiers and GG.Gradient.Bar(tiers) or nil
end

--- The current level cap for your account (nil when unknown).
function GG.MaxLevel()
	if GetMaxLevelForPlayerExpansion then
		local level = GetMaxLevelForPlayerExpansion()
		if type(level) == "number" and level > 0 then
			return level
		end
	end
	return nil
end

--- The game's current Mythic+ season number (nil until the game knows it).
function GG.Season()
	if C_MythicPlus and C_MythicPlus.GetCurrentSeason then
		local season = C_MythicPlus.GetCurrentSeason()
		if type(season) == "number" and season > 0 then
			return season
		end
	end
	return nil
end

--[[ Recording ]]

local function readPlayer()
	local name = UnitName("player")
	if isSecret(name) or type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then
		return nil
	end
	local realm = GetNormalizedRealmName and GetNormalizedRealmName()
	if isSecret(realm) or not realm or realm == "" then
		return nil
	end
	local className, classFile = UnitClass("player")
	local level = UnitLevel("player")
	if isSecret(classFile) or isSecret(level) then
		return nil
	end
	local score = C_ChallengeMode and C_ChallengeMode.GetOverallDungeonScore and C_ChallengeMode.GetOverallDungeonScore()
	if isSecret(score) then
		score = nil
	end
	return {
		name = name,
		realm = realm,
		region = lib:RegionSlug(),
		class = classFile,
		className = className,
		level = level,
		maxLevel = GG.MaxLevel(),
		score = score,
		season = GG.Season(),
	}
end

function GG.RecordPlayer()
	local db = GG.db
	if not db then
		return
	end
	local info = readPlayer()
	if not info then
		return
	end
	local key = Recorder.Record(db, info, time())
	GG.playerKey = key
	if GG.Window and GG.Window.OnRecorded then
		GG.Window.OnRecorded()
	end
end

-- Several events come together after a run or at login: record once.
local pending = false
local function recordSoon(delay)
	if pending then
		return
	end
	pending = true
	C_Timer.After(delay or 1, function()
		pending = false
		GG.RecordPlayer()
	end)
end

local function requestScores()
	if C_MythicPlus and C_MythicPlus.RequestMapInfo then
		C_MythicPlus.RequestMapInfo()
	end
end

--[[ Events ]]

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("CHALLENGE_MODE_COMPLETED")
events:RegisterEvent("CHALLENGE_MODE_MAPS_UPDATE")
events:RegisterEvent("MYTHIC_PLUS_NEW_WEEKLY_RECORD")

events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == GG.ADDON_NAME then
			MrMythicalGradientGrinderDB = Recorder.Prepare(MrMythicalGradientGrinderDB)
			GG.db = MrMythicalGradientGrinderDB
			if GG.Tooltip then
				GG.Tooltip.Install()
			end
		elseif GG.Tooltip then
			-- The Group Finder may load after us.
			GG.Tooltip.OnAddonLoaded(arg1)
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		-- The score may not be loaded yet: ask for it, record what there is,
		-- and record again when CHALLENGE_MODE_MAPS_UPDATE says it arrived.
		requestScores()
		recordSoon(2)
	elseif event == "CHALLENGE_MODE_COMPLETED" then
		-- The new score comes a moment after the run ends.
		requestScores()
		recordSoon(3)
	else
		recordSoon(1)
	end
end)

--[[ Opening the window ]]

function GG.Toggle()
	if GG.Window then
		GG.Window.Toggle()
	end
end

function GG.ShowOwn()
	if GG.Window then
		GG.Window.ShowOwn()
	end
end

local function profileDataNote()
	local generatedAt = GG.Profiles and GG.Profiles.generatedAt or 0
	if generatedAt <= 0 then
		return "this version of the addon has no profile data yet (it comes with the next release)"
	end
	return "the profile data is from " .. Format.Date(generatedAt)
end
GG.ProfileDataNote = profileDataNote

--- Open another player's public profile ("Name-Realm" or "Name"); says so in chat when there is none.
function GG.ShowPlayer(fullName)
	if isSecret(fullName) or type(fullName) ~= "string" or fullName == "" then
		return
	end
	local name, realm = lib:SplitFullName(fullName)
	local profile = GG.ProfileIndex.Find(name, realm)
	if not profile then
		print(("%s has no public profile on mrmythical.com, or %s."):format(fullName, profileDataNote()))
		return
	end
	if GG.Window then
		GG.Window.ShowProfile(profile, name, realm)
	end
end

local function targetName()
	if not UnitExists("target") then
		return nil
	end
	local isPlayer = UnitIsPlayer("target")
	if isSecret(isPlayer) or not isPlayer then
		return nil
	end
	local name, realm = UnitFullName("target")
	if isSecret(name) or isSecret(realm) or not name then
		return nil
	end
	if realm and realm ~= "" then
		return name .. "-" .. realm
	end
	return name
end

local HELP = {
	"/gg - open or close your gradient",
	"/gg Name-Realm - a player's public profile from mrmythical.com",
	"/gg target - the profile of your target",
	"/gg forget Name-Realm - remove one of your characters from the list",
}

local function onSlash(input)
	local text = (input or ""):match("^%s*(.-)%s*$")
	local lower = text:lower()
	if text == "" then
		GG.Toggle()
	elseif lower == "help" or lower == "?" then
		for _, line in ipairs(HELP) do
			print(line)
		end
	elseif lower == "target" then
		local fullName = targetName()
		if fullName then
			GG.ShowPlayer(fullName)
		else
			print("Target a player first.")
		end
	elseif lower:match("^forget%s") then
		local who = text:match("^%S+%s+(.+)$")
		local name, realm = lib:SplitFullName(who)
		local key = name and Recorder.KeyOf(name, realm, lib:RegionSlug())
		if key and GG.db.characters[key] then
			Recorder.Forget(GG.db, key)
			print(("Removed %s from your characters."):format(who))
			if GG.Window and GG.Window.OnRecorded then
				GG.Window.OnRecorded()
			end
		else
			print(("No recorded character called %s."):format(who or "?"))
		end
	else
		GG.ShowPlayer(text)
	end
end

SLASH_MRMYTHICALGRADIENTGRINDER1 = "/gg"
SLASH_MRMYTHICALGRADIENTGRINDER2 = "/gradient"
SlashCmdList.MRMYTHICALGRADIENTGRINDER = onSlash

--- The addon compartment (the button under the minimap's calendar) opens the window.
function MrMythicalGradientGrinder_OnAddonCompartmentClick()
	GG.Toggle()
end

-- Key binding (Bindings.xml), under Key Bindings > AddOns > Mr. Mythical.
BINDING_NAME_MRMYTHICALGRADIENTGRINDER_TOGGLE = "Toggle Gradient Grinder"
