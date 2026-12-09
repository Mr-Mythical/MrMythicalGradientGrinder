-- Recording your characters (Recorder.lua): max level only, scores that do
-- not drop within a season, leaving characters out.
--   lua tests/recorder_test.lua

local T = dofile("tests/helper.lua")
local W = dofile("tests/wow.lua")
local GG = W.load("Gradient.lua", "Recorder.lua")
local R = GG.Recorder

local function info(overrides)
	local base = {
		name = "Braunerr",
		realm = "TarrenMill",
		region = "eu",
		class = "MAGE",
		className = "Mage",
		level = 90,
		maxLevel = 90,
		score = 3125,
		season = 17,
	}
	for k, v in pairs(overrides or {}) do
		base[k] = v
	end
	return base
end

T.test("prepare", function()
	local db = R.Prepare(nil)
	T.ok(type(db.characters) == "table" and type(db.excluded) == "table" and type(db.window) == "table", "tables")
	local old = { characters = { a = 1 }, excluded = "broken" }
	db = R.Prepare(old)
	T.eq(db.characters.a, 1, "keeps characters")
	T.ok(type(db.excluded) == "table", "repairs a broken field")
end)

T.test("max level only", function()
	local db = R.Prepare({})
	local key, record, why = R.Record(db, info({ level = 89 }), 100)
	T.eq(key, "eu:tarrenmill:braunerr", "key")
	T.eq(record, nil, "below max not recorded")
	T.eq(why, "below max level", "reason")
	T.eq(db.characters[key], nil, "nothing saved")

	key, record = R.Record(db, info(), 200)
	T.ok(record ~= nil, "max level recorded")
	T.eq(db.characters[key].score, 3125, "score")
	T.eq(db.characters[key].updatedAt, 200, "updatedAt")
	T.eq(db.characters[key].class, "MAGE", "class")
	T.eq(db.characters[key].level, 90, "level")

	-- A new cap: the character is below it now and leaves the list.
	R.Record(db, info({ level = 90, maxLevel = 100 }), 300)
	T.eq(db.characters[key], nil, "removed below a new cap")

	local noCap = info()
	noCap.maxLevel = nil
	T.eq(select(3, R.Record(db, noCap, 1)), "below max level", "unknown cap")
	T.eq(select(3, R.Record(db, info({ name = "" }), 1)), "no character", "no name")
end)

T.test("scores do not drop within a season", function()
	local db = R.Prepare({})
	local key = R.Record(db, info({ score = 3125 }), 100)
	R.Record(db, info({ score = 0 }), 110)
	T.eq(db.characters[key].score, 3125, "0 just after login keeps the score")
	T.eq(db.characters[key].updatedAt, 110, "still marked as seen")
	local noSeason = info({ score = 0 })
	noSeason.season = nil
	R.Record(db, noSeason, 120)
	T.eq(db.characters[key].score, 3125, "unknown season keeps it")
	T.eq(db.characters[key].season, 17, "and keeps the season")
	R.Record(db, info({ score = 3200 }), 130)
	T.eq(db.characters[key].score, 3200, "a higher score is taken")
	R.Record(db, info({ score = 0 / 0 }), 140)
	T.eq(db.characters[key].score, 3200, "NaN ignored")
	R.Record(db, info({ score = 150, season = 18 }), 150)
	T.eq(db.characters[key].score, 150, "a new season starts over")
	T.eq(db.characters[key].season, 18, "new season")
end)

T.test("list and exclude", function()
	local db = R.Prepare({})
	local a = R.Record(db, info({ name = "Alpha", score = 3000 }), 100)
	local b = R.Record(db, info({ name = "Beta", score = 3300 }), 200)
	local c = R.Record(db, info({ name = "Gamma", score = 0 }), 300)
	local d = R.Record(db, info({ name = "Delta", score = 2000, season = 16 }), 50)
	local e = R.Record(db, info({ name = "Echo", realm = "Kazzak", score = 2500 }), 400)

	local scores, entries = R.CountedScores(db, 90, 17)
	T.eq(#scores, 3, "three count")
	T.eq(scores[1], 3300, "highest first")
	T.eq(entries[1].key, b, "Beta first")
	T.eq(scores[3], 2500, "Echo third")

	local list = R.List(db, 90, 17)
	local why = {}
	for _, entry in ipairs(list) do
		why[entry.key] = entry.why
	end
	T.eq(why[c], "noscore", "no score")
	T.eq(why[d], "season", "older season")
	T.eq(why[a], nil, "counted")

	R.SetExcluded(db, a, true)
	T.ok(R.IsExcluded(db, a), "excluded")
	scores = R.CountedScores(db, 90, 17)
	T.eq(#scores, 2, "left out")
	-- Recording again does not count it again.
	R.Record(db, info({ name = "Alpha", score = 3050 }), 500)
	T.eq(#R.CountedScores(db, 90, 17), 2, "still left out after a login")
	R.SetExcluded(db, a, false)
	T.eq(#R.CountedScores(db, 90, 17), 3, "counted again")

	-- Unknown season: every season counts.
	T.eq(#R.CountedScores(db, 90, nil), 4, "season unknown")
	-- A higher cap drops everyone recorded below it.
	T.eq(#R.CountedScores(db, 100, 17), 0, "new cap")

	local oldest = R.OldestUpdate(entries)
	T.eq(oldest.record.name, "Alpha", "oldest counted")

	R.Forget(db, e)
	T.eq(db.characters[e], nil, "forgotten")
end)

T.test("region the site does not cover", function()
	local db = R.Prepare({})
	local noRegion = info()
	noRegion.region = nil
	local key = R.Record(db, noRegion, 1)
	T.eq(key, "?:tarrenmill:braunerr", "kept under ?")
end)

T.done("recorder_test")
