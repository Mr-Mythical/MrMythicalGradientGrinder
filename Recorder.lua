--[[
Recorder.lua - Your account's characters and their Mythic+ scores.

An addon only sees the character you are logged in to, so each character is
recorded as you log in to it (and when its score can change) into the
account-wide SavedVariables MrMythicalGradientGrinderDB. As on the site, only
max-level characters count, and you can leave a character out.

The rules here take plain values so the tests can run them outside the game;
Core.lua reads the values from the game.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Recorder = {}
GG.Recorder = Recorder

local function getLib()
	return LibStub("LibMrMythicalUI-1.0")
end

local function isNumber(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

--- Fill in a saved-variables table with what the addon expects.
function Recorder.Prepare(db)
	db = type(db) == "table" and db or {}
	db.version = db.version or 1
	db.characters = type(db.characters) == "table" and db.characters or {}
	db.excluded = type(db.excluded) == "table" and db.excluded or {}
	db.window = type(db.window) == "table" and db.window or {}
	return db
end

--- The key a character is saved under: the shared character key, or (in a
--- region the site does not cover) the same shape with the region left as "?".
function Recorder.KeyOf(name, realm, region, lib)
	lib = lib or getLib()
	local key = lib:CharacterKey(name, realm, region or "?")
	return key
end

--- Record the logged-in character.
--- info: { name, realm, region, class, className, level, maxLevel, score, season }
---   season: the game's season number, nil while unknown.
--- @return string|nil key, table|nil record, string reason
function Recorder.Record(db, info, now)
	if type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then
		return nil, nil, "no character"
	end
	local key = Recorder.KeyOf(info.name, info.realm, info.region)
	if not key then
		return nil, nil, "no key"
	end
	local characters = db.characters
	local old = characters[key]

	-- Only max-level characters count, as on the site. One below (a new
	-- expansion raised the cap, or a fresh character) is taken off the list.
	if not isNumber(info.level) or not isNumber(info.maxLevel) or info.level < info.maxLevel then
		characters[key] = nil
		return key, nil, "below max level"
	end

	local season = isNumber(info.season) and info.season > 0 and info.season or nil
	local score = isNumber(info.score) and info.score >= 0 and info.score or nil
	if old then
		local sameSeason = season == nil or old.season == nil or season == old.season
		-- A season's score never drops. A lower one is the game not having
		-- loaded it yet (just after login): keep the one we have.
		if score == nil or (sameSeason and old.score and score < old.score) then
			score = old.score
		end
		if season == nil then
			season = old.season
		end
	end

	local record = {
		name = info.name,
		realm = info.realm,
		region = info.region,
		class = info.class,
		className = info.className,
		level = info.level,
		score = score or 0,
		season = season,
		updatedAt = now or (old and old.updatedAt) or 0,
	}
	characters[key] = record
	return key, record, "recorded"
end

--- Leave a character out of the gradient (true) or count it again (false).
function Recorder.SetExcluded(db, key, excluded)
	db.excluded[key] = excluded and true or nil
end

function Recorder.IsExcluded(db, key)
	return db.excluded[key] == true
end

--- Forget a character entirely.
function Recorder.Forget(db, key)
	db.characters[key] = nil
	db.excluded[key] = nil
end

--- The saved characters sorted for the window: highest score first.
--- Each entry: { key, record, counted, why } where why says why one is not counted:
---   "excluded", "level" (below the current max level), "season" (an older season), "noscore".
--- maxLevel and season are the current ones (either may be nil when unknown).
function Recorder.List(db, maxLevel, season)
	local list = {}
	for key, record in pairs(db.characters) do
		local why
		if db.excluded[key] then
			why = "excluded"
		elseif isNumber(maxLevel) and (not isNumber(record.level) or record.level < maxLevel) then
			why = "level"
		elseif isNumber(season) and season > 0 and record.season and record.season ~= season then
			why = "season"
		elseif not isNumber(record.score) or record.score <= 0 then
			why = "noscore"
		end
		list[#list + 1] = { key = key, record = record, counted = why == nil, why = why }
	end
	table.sort(list, function(a, b)
		local sa, sb = a.record.score or 0, b.record.score or 0
		if sa ~= sb then
			return sa > sb
		end
		return a.key < b.key
	end)
	return list
end

--- The scores that count, highest first, and the entries they belong to (same order).
function Recorder.CountedScores(db, maxLevel, season)
	local scores, entries = {}, {}
	for _, entry in ipairs(Recorder.List(db, maxLevel, season)) do
		if entry.counted then
			scores[#scores + 1] = entry.record.score
			entries[#entries + 1] = entry
		end
	end
	return scores, entries
end

--- The oldest updatedAt among the counted characters (nil without any).
function Recorder.OldestUpdate(entries)
	local oldest
	for _, entry in ipairs(entries) do
		local at = entry.record.updatedAt
		if at and (not oldest or at < oldest.record.updatedAt) then
			oldest = entry
		end
	end
	return oldest
end

return Recorder
