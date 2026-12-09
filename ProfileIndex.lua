--[[
ProfileIndex.lua - Find other players' public profiles from Data/Profiles.lua.

The leaderboard server writes the public Gradient Grinder profiles of
mrmythical.com into Data/Profiles.lua at each release. This builds an index
from character keys (region:realm:name, the same everywhere; see
LibMrMythicalUI's Mythical.lua) to the profile, the first time it is needed.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Index = {}
GG.ProfileIndex = Index

local function getLib()
	return LibStub("LibMrMythicalUI-1.0")
end

--- An index for a profiles table ({ generatedAt, profiles }).
--- @return table { byKey = { [key] = profileNumber }, profiles, generatedAt, count }
function Index.Build(data, lib)
	lib = lib or getLib()
	local byKey = {}
	local profiles = (type(data) == "table" and type(data.profiles) == "table") and data.profiles or {}
	local count = 0
	for number, profile in ipairs(profiles) do
		local region = profile.region
		if type(profile.characters) == "table" then
			for _, character in ipairs(profile.characters) do
				local key = lib:CharacterKey(character.name, character.realm, region)
				-- The list is highest gradient first; a character in two profiles keeps the first.
				if key and not byKey[key] then
					byKey[key] = number
					count = count + 1
				end
			end
		end
		-- The main, as Battle.net spells it, finds the profile too.
		local mainKey = profile.main and lib:CharacterKey(profile.main, profile.realm, region)
		if mainKey and not byKey[mainKey] then
			byKey[mainKey] = number
			count = count + 1
		end
	end
	return {
		byKey = byKey,
		profiles = profiles,
		generatedAt = (type(data) == "table" and tonumber(data.generatedAt)) or 0,
		count = count,
	}
end

local built

--- The index of the shipped Data/Profiles.lua, built on first use.
function Index.Get()
	if not built then
		built = Index.Build(GG.Profiles)
	end
	return built
end

--- Forget the built index (tests, or a new data table).
function Index.Reset()
	built = nil
end

--- The profile of a character, and its number in the list; nil when it has none.
--- `realm` defaults to your realm and `region` to the current one.
function Index.Find(name, realm, region, index)
	index = index or Index.Get()
	local key = getLib():CharacterKey(name, realm, region)
	local number = key and index.byKey[key]
	if not number then
		return nil
	end
	return index.profiles[number], number
end

--- The profile of "Name-Realm" or "Name" (your realm).
function Index.FindFullName(fullName, region, index)
	local name, realm = getLib():SplitFullName(fullName)
	if not name then
		return nil
	end
	return Index.Find(name, realm, region, index)
end

return Index
