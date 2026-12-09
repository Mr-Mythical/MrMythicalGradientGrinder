-- Parity: the Lua port (Gradient.lua) against the site's own results
-- (tests/fixtures/gradient-parity.lua, made by scripts/gradient-parity.mts).
--   lua tests/gradient_test.lua

local T = dofile("tests/helper.lua")
MrMythicalGradientGrinder = nil
dofile("Gradient.lua")
local G = MrMythicalGradientGrinder.Gradient
local F = dofile("tests/fixtures/gradient-parity.lua")

local function nearList(actual, expected, label)
	T.eq(#actual, expected.n or #expected, label .. " length")
	for i = 1, expected.n or #expected do
		T.near(actual[i], expected[i], label .. "[" .. i .. "]")
	end
end

T.test("constants", function()
	T.eq(G.FULL_BAR_CHARACTERS, F.constants.FULL_BAR_CHARACTERS, "FULL_BAR_CHARACTERS")
	T.eq(G.TOP_WORTH, F.constants.TOP_WORTH, "TOP_WORTH")
	T.near(G.STRETCH, F.constants.STRETCH, "STRETCH")
	T.near(G.LEFTOVER, F.constants.LEFTOVER, "LEFTOVER")
end)

T.test("points", function()
	for _, row in ipairs(F.points) do
		T.eq(G.Points(row[1]), row[2], "Points(" .. row[1] .. ")")
		T.eq(G.GainPoints(row[1]), row[3], "GainPoints(" .. row[1] .. ")")
	end
end)

T.test("oklab", function()
	for _, row in ipairs(F.oklab) do
		local l, a, b = G.OklabOf(row[1])
		nearList({ l, a, b }, row[2], "OklabOf(" .. row[1] .. ")")
	end
end)

T.test("no bar", function()
	for name, case in pairs(F.noBars) do
		T.eq(G.Bar(case.tiers) == nil, case.isNull, "Bar(" .. name .. ") is nil")
	end
	T.eq(G.Bar(nil), nil, "Bar(nil)")
end)

local function checkStretch(actual, expected, label)
	T.eq(actual.index, expected.index + 1, label .. ".index")
	T.near(actual.score, expected.score, label .. ".score")
	T.near(actual.own, expected.own, label .. ".own")
	T.near(actual.from, expected.from, label .. ".from")
	T.near(actual.to, expected.to, label .. ".to")
	T.near(actual.worth, expected.worth, label .. ".worth")
end

local function checkCase(bar, case, label)
	local scores = case.scores
	T.near(G.Score(bar, scores), case.score, label .. " score")
	T.eq(G.Points(G.Score(bar, scores)), case.points, label .. " points")

	local lit = G.Stretches(bar, scores)
	T.eq(#lit, case.stretches.n, label .. " stretch count")
	for i = 1, case.stretches.n do
		checkStretch(lit[i], case.stretches[i], label .. " stretch " .. i)
	end

	local parts = G.LitParts(lit)
	T.eq(#parts, case.parts.n, label .. " part count")
	for i = 1, case.parts.n do
		nearList(parts[i], case.parts[i], label .. " part " .. i)
	end
	local unlit = G.UnlitParts(parts)
	T.eq(#unlit, case.unlit.n, label .. " unlit count")
	for i = 1, case.unlit.n do
		nearList(unlit[i], case.unlit[i], label .. " unlit " .. i)
	end

	local push = G.BestPush(bar, scores)
	if case.push == nil then
		T.eq(push, nil, label .. " push")
	else
		T.ok(push ~= nil, label .. " push expected")
		if push then
			T.eq(push.index, case.push.index + 1, label .. " push.index")
			T.near(push.from, case.push.from, label .. " push.from")
			T.near(push.to, case.push.to, label .. " push.to")
			T.near(push.gain, case.push.gain, label .. " push.gain")
		end
	end

	local news = { 2000, 2500, 3000 }
	for i, s in ipairs(news) do
		T.near(G.GainFromNew(bar, scores, s), case.gainFromNew[i], label .. " gainFromNew " .. s)
	end
	for i = 1, case.gainAt.n do
		local expected = case.gainAt[i]
		if expected ~= nil then
			T.near(G.GainAt(bar, scores, i, scores[i] + 100), expected, label .. " gainAt " .. i)
		end
	end
end

local cases = 0
-- Probes exactly on a tier's place that fell on the other side of it.
local boundaries = 0
for barName, B in pairs(F.bars) do
	T.test("bar " .. barName, function()
		local bar = G.Bar(B.tiers)
		T.ok(bar ~= nil, barName .. " bar")
		nearList(bar.scores, B.bar.scores, barName .. " scores")
		nearList(bar.places, B.bar.places, barName .. " places")
		for i = 1, B.bar.colors.n do
			T.eq(bar.colors[i], B.bar.colors[i], barName .. " colors[" .. i .. "]")
		end
		T.ok(G.Bar(B.tiers) == bar, barName .. " bar is kept")

		-- The site's own tier form (highest first, { score, color }) gives the same bar.
		local siteForm = {}
		for i = #B.tiers, 1, -1 do
			siteForm[#siteForm + 1] = { B.tiers[i].score, B.tiers[i].color }
		end
		nearList(G.Bar(siteForm).places, B.bar.places, barName .. " places from site form")

		for _, row in ipairs(B.placeOf) do
			T.near(G.PlaceOf(bar, row[1]), row[2], barName .. " PlaceOf(" .. row[1] .. ")")
		end
		for _, row in ipairs(B.at) do
			local p = row.place
			T.near(G.ScoreAtPlace(bar, p), row.score, barName .. " ScoreAtPlace(" .. p .. ")")
			-- Exactly at a tier's place the colour steps; there the places of the
			-- two languages can be a rounding (1e-16) apart and fall either side.
			local color = G.ColorAtPlace(bar, p)
			local boundary
			for k = 2, #bar.places do
				if math.abs(bar.places[k] - p) < 1e-12 then
					boundary = k
				end
			end
			if boundary and color ~= row.color then
				boundaries = boundaries + 1
				T.ok(
					(color == bar.colors[boundary] or color == bar.colors[boundary - 1])
						and (row.color == bar.colors[boundary] or row.color == bar.colors[boundary - 1]),
					barName .. " ColorAtPlace at tier " .. boundary
				)
			else
				T.eq(color, row.color, barName .. " ColorAtPlace(" .. p .. ")")
			end
			local r, g, b = G.RgbAtPlace(bar, p)
			nearList({ r, g, b }, row.rgb, barName .. " RgbAtPlace(" .. p .. ")")
		end
		for _, row in ipairs(B.worth) do
			T.near(G.WorthBetween(row[1], row[2]), row[3], barName .. " WorthBetween")
		end

		local ladder = G.Ladder(bar)
		T.eq(#ladder, B.ladder.n, barName .. " ladder length")
		for i = 1, B.ladder.n do
			for _, key in ipairs({ "from", "to", "fromScore", "toScore", "worth" }) do
				T.near(ladder[i][key], B.ladder[i][key], barName .. " ladder " .. i .. "." .. key)
			end
		end

		local axis = G.AxisMarks(bar)
		T.eq(#axis, B.axis.n, barName .. " axis length")
		for i = 1, B.axis.n do
			T.near(axis[i].score, B.axis[i].score, barName .. " axis " .. i .. ".score")
			T.near(axis[i].place, B.axis[i].place, barName .. " axis " .. i .. ".place")
			T.eq(axis[i].narrow, B.axis[i].narrow, barName .. " axis " .. i .. ".narrow")
		end

		for name, case in pairs(B.cases) do
			cases = cases + 1
			checkCase(bar, case, barName .. "/" .. name)
		end
	end)
end

T.test("score colour", function()
	local bar = G.Bar({ { score = 0, color = "ffffff" }, { score = 1000, color = "00ff00" }, { score = 2000, color = "ff8000" } })
	T.eq(G.ScoreColor(bar, nil), nil, "no score")
	T.eq(G.ScoreColor(bar, 0), nil, "zero")
	T.eq(G.ScoreColor(bar, 999), "ffffff", "999")
	T.eq(G.ScoreColor(bar, 1000), "00ff00", "1000")
	T.eq(G.ScoreColor(bar, 5000), "ff8000", "above")
end)

print(("gradient parity: %d score lists; %d colour probes exactly on a tier boundary fell on the other side"):format(cases, boundaries))
T.done("gradient_test")
