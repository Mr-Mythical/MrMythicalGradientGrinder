-- The index from character keys to public profiles (ProfileIndex.lua).
--   lua tests/profile_index_test.lua

local T = dofile("tests/helper.lua")
local W = dofile("tests/wow.lua")
local GG = W.load("Data/Profiles.lua", "ProfileIndex.lua")
local Index = GG.ProfileIndex

T.test("shipped placeholder", function()
	T.eq(GG.Profiles.generatedAt, 0, "generatedAt")
	T.eq(#GG.Profiles.profiles, 0, "no profiles")
	local index = Index.Get()
	T.eq(index.count, 0, "empty index")
	T.eq(Index.Find("Braunerr", "TarrenMill", "eu"), nil, "nothing found")
end)

local data = {
	generatedAt = 1796820000,
	profiles = {
		{
			region = "eu",
			main = "Braunerr",
			realm = "tarren-mill",
			class = "Mage",
			gradient = 0.7213,
			characters = {
				{ realm = "tarren-mill", name = "braunerr", score = 3125 },
				{ realm = "aggra-português", name = "ëlf", score = 2900 },
				{ realm = "kel-thuzad", name = "алекс", score = 2500 },
			},
		},
		{
			region = "us",
			main = "Other",
			realm = "area-52",
			class = "Death Knight",
			gradient = 0.5,
			characters = {
				{ realm = "area-52", name = "other", score = 3000 },
				-- Also listed in the first profile's region? No: another region, another key.
				{ realm = "tarren-mill", name = "braunerr", score = 1000 },
			},
		},
		{
			region = "eu",
			main = "Late",
			realm = "tarren-mill",
			gradient = 0.1,
			-- A character in two profiles stays with the first (highest gradient).
			characters = { { realm = "tarren-mill", name = "braunerr", score = 500 } },
		},
	},
}

T.test("build", function()
	local index = Index.Build(data, W.lib)
	T.eq(index.generatedAt, 1796820000, "generatedAt")
	T.eq(index.byKey["eu:tarrenmill:braunerr"], 1, "main's character")
	T.eq(index.byKey["eu:aggraportugues:ëlf"], 1, "accented realm and name")
	T.eq(index.byKey["eu:kelthuzad:алекс"], 1, "Cyrillic name")
	T.eq(index.byKey["us:area52:other"], 2, "other region")
	T.eq(index.byKey["us:tarrenmill:braunerr"], 2, "same name, other region")
	T.eq(index.byKey["eu:tarrenmill:late"], 3, "main of the third, by its main")
	T.eq(index.byKey["eu:aggraportugues:elf"], nil, "accents kept in names")
end)

T.test("find", function()
	local index = Index.Build(data, W.lib)
	local profile, number = Index.Find("Braunerr", "TarrenMill", "eu", index)
	T.eq(number, 1, "Braunerr-TarrenMill")
	T.eq(profile and profile.main, "Braunerr", "profile main")
	T.eq(select(2, Index.Find("BRAUNERR", nil, nil, index)), 1, "own realm and region by default")
	T.eq(select(2, Index.Find("Ëlf", "AggraPortuguês", "eu", index)), 1, "game spelling of an accented realm")
	T.eq(select(2, Index.Find("Алекс", "Kel'Thuzad", "eu", index)), 1, "Cyrillic upper case")
	T.eq(select(2, Index.FindFullName("Other-Area52", "us", index)), 2, "Name-Realm")
	T.eq(select(2, Index.FindFullName("Braunerr", nil, index)), 1, "Name only")
	T.eq(Index.FindFullName("Nobody-TarrenMill", nil, index), nil, "unknown")
	T.eq(Index.FindFullName("", nil, index), nil, "empty")
	T.eq(Index.FindFullName(nil, nil, index), nil, "nil")
	T.eq(Index.Find("Braunerr", "TarrenMill", "cn", index), nil, "unsupported region")
end)

T.test("broken data", function()
	T.eq(Index.Build(nil, W.lib).count, 0, "nil")
	T.eq(Index.Build({ profiles = { { region = "eu" } } }, W.lib).count, 0, "profile without characters")
end)

T.test("the shipped index is built once", function()
	Index.Reset()
	GG.Profiles = data
	local first = Index.Get()
	T.ok(first == Index.Get(), "kept")
	T.eq(select(2, Index.Find("Braunerr")), 1, "uses GG.Profiles")
end)

T.done("profile_index_test")
