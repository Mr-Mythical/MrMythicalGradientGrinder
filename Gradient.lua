--[[
Gradient.lua - The Gradient Grinder rules, ported from the site.

A faithful Lua 5.1 port of the site's src/lib/calculations/gradient.ts (and
the OKLab code it uses from scoreColor.ts, and axisMarks/points from
gradientView.ts). tests/gradient_test.lua checks it against the site's own
results (tests/fixtures/gradient-parity.lua, made by scripts/gradient-parity.ts).

The bar is Raider.IO's scale laid out by colour: every visible change takes
the same room. Each character lights one stretch of the bar ending at its own
colour; a character whose stretch a better one already lit takes the highest
free stretch below it. Colour is worth 1 at the bottom of the bar, rising
evenly to TOP_WORTH at the top. The gradient score is the worth lit as a share
of the whole bar.

Differences from the TypeScript, all of them Lua conventions:
- Indexes are 1-based (`index`, `push.index`).
- Tiers come as { { score = 0, color = "ffffff" }, ... } (any order) or as the
  site's { { 0, "ffffff" }, ... }.
- A list of scores may hold nils; pass its length as `scores.n` (or rely on
  the highest numeric key).

No WoW API is used here, so the file runs in plain Lua for the tests.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Gradient = {}
GG.Gradient = Gradient

local floor, sqrt, huge = math.floor, math.sqrt, math.huge

--- Characters it takes to light the whole bar.
Gradient.FULL_BAR_CHARACTERS = 13
--- How many times more the highest colour is worth than the lowest.
Gradient.TOP_WORTH = 5
--- The share of the bar one character lights.
Gradient.STRETCH = 1 / Gradient.FULL_BAR_CHARACTERS
--- What rounding leaves at the bottom of a full bar; less than this is not lit.
Gradient.LEFTOVER = 1e-9

--- Scores a push is tried at: every PUSH_STEP points, up to PUSH_REACH above the character.
Gradient.PUSH_STEP = 20
Gradient.PUSH_REACH = 400
--- A push goes as far as its gain per point stays at this share of the character's best.
Gradient.PUSH_KEEPS = 0.9
--- The best gain per point is read this far from the character or further.
Gradient.PUSH_STEADY = 60

local FULL_BAR_CHARACTERS = Gradient.FULL_BAR_CHARACTERS
local TOP_WORTH = Gradient.TOP_WORTH
local STRETCH = Gradient.STRETCH
local LEFTOVER = Gradient.LEFTOVER

-- JavaScript's Math.round: halves go up.
local function round(x)
	return floor(x + 0.5)
end
Gradient.Round = round

-- Math.cbrt: the power, then one Newton step so it lands where V8's does.
local function cbrt(x)
	if x == 0 or x ~= x then
		return x
	end
	local sign = 1
	if x < 0 then
		sign, x = -1, -x
	end
	local y = x ^ (1 / 3)
	y = y - (y * y * y - x) / (3 * y * y)
	return sign * y
end

-- Math.hypot of three numbers as V8 works it out: scaled by the largest,
-- summed with Kahan compensation.
local function hypot3(a, b, c)
	a, b, c = math.abs(a), math.abs(b), math.abs(c)
	local max = math.max(a, b, c)
	if max == 0 then
		return 0
	end
	local sum, compensation = 0, 0
	for _, v in ipairs({ a, b, c }) do
		local n = v / max
		local summand = n * n - compensation
		local preliminary = sum + summand
		compensation = (preliminary - sum) - summand
		sum = preliminary
	end
	return sqrt(sum) * max
end

-- A finite number (Number.isFinite).
local function isFinite(x)
	return type(x) == "number" and x == x and x ~= huge and x ~= -huge
end
Gradient.IsFinite = isFinite

--- How many entries a list of scores has, nils included.
local function lengthOf(list)
	if list.n then
		return list.n
	end
	local n = 0
	for k in pairs(list) do
		if type(k) == "number" and k > n and k == floor(k) then
			n = k
		end
	end
	return n
end
Gradient.Length = lengthOf

--[[ Colour: OKLab, as scoreColor.ts ]]

local function toLinear(c)
	if c <= 0.04045 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function hexByte(hex, at)
	return tonumber(hex:sub(at, at + 1), 16)
end

--- OKLab lightness, a and b of an `rrggbb` colour.
function Gradient.OklabOf(color)
	local r = toLinear(hexByte(color, 1) / 255)
	local g = toLinear(hexByte(color, 3) / 255)
	local b = toLinear(hexByte(color, 5) / 255)
	local l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
	local m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
	local s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
	return 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
end

--[[ The bar ]]

local bars = setmetatable({}, { __mode = "k" })
local NO_BAR = {}

local function tierParts(tier)
	if tier.score ~= nil then
		return tier.score, tier.color
	end
	return tier[1], tier[2]
end

--- The bar for a colour scale: each tier placed by how far its colour is
--- along the scale (OKLab distance). Nil without two tiers or more.
--- @return table|nil { scores, colors, places } lowest first
function Gradient.Bar(tiers)
	if type(tiers) ~= "table" or #tiers < 2 then
		return nil
	end
	local known = bars[tiers]
	if known then
		return known ~= NO_BAR and known or nil
	end

	local sorted = {}
	for i, tier in ipairs(tiers) do
		local score, color = tierParts(tier)
		sorted[i] = { score = score, color = color, i = i }
	end
	-- Stable, like Array.prototype.sort.
	table.sort(sorted, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.i < b.i
	end)

	local along = { 0 }
	local L0, A0, B0 = Gradient.OklabOf(sorted[1].color)
	for i = 2, #sorted do
		local L, A, B = Gradient.OklabOf(sorted[i].color)
		along[i] = along[i - 1] + hypot3(L - L0, A - A0, B - B0)
		L0, A0, B0 = L, A, B
	end
	local length = along[#along]
	local bar
	if length > 0 then
		bar = { scores = {}, colors = {}, places = {} }
		for i, tier in ipairs(sorted) do
			bar.scores[i] = tier.score
			bar.colors[i] = tier.color
			bar.places[i] = along[i] / length
		end
	end
	bars[tiers] = bar or NO_BAR
	return bar
end

--- Index of the last entry that is not above `value` (the list rises; the first is not above it).
local function lastNotAbove(list, value)
	local low, high = 1, #list
	while low < high do
		local mid = floor((low + high + 1) / 2)
		if list[mid] <= value then
			low = mid
		else
			high = mid - 1
		end
	end
	return low
end

--- Where a score stands on the bar. Under the scale 0, above it 1.
function Gradient.PlaceOf(bar, score)
	local scores, places = bar.scores, bar.places
	local last = #scores
	if not (score > scores[1]) then
		return 0
	end
	if score >= scores[last] then
		return 1
	end
	local i = lastNotAbove(scores, score)
	local part = (score - scores[i]) / (scores[i + 1] - scores[i])
	return places[i] + part * (places[i + 1] - places[i])
end

--- The score that stands at a place on the bar.
function Gradient.ScoreAtPlace(bar, place)
	local scores, places = bar.scores, bar.places
	local last = #scores
	if not (place > 0) then
		return scores[1]
	end
	if place >= 1 then
		return scores[last]
	end
	local i = math.min(lastNotAbove(places, place), last - 1)
	local room = places[i + 1] - places[i]
	local part = room > 0 and (place - places[i]) / room or 0
	return scores[i] + part * (scores[i + 1] - scores[i])
end

local function clamp01(x)
	return math.min(1, math.max(0, x))
end

--- The colour at a place on the bar, as `rrggbb`.
function Gradient.ColorAtPlace(bar, place)
	return bar.colors[lastNotAbove(bar.places, clamp01(place))]
end

--- The colour at a place as red, green and blue (0..255), blended between
--- the tiers around it the way the site's CSS gradient blends them.
function Gradient.RgbAtPlace(bar, place)
	local places, colors = bar.places, bar.colors
	local at = clamp01(place)
	local i = math.min(lastNotAbove(places, at), #places - 1)
	local room = places[i + 1] - places[i]
	local part = room > 0 and math.min(1, (at - places[i]) / room) or 0
	local low, high = colors[i], colors[i + 1]
	local function blend(at2)
		local from = hexByte(low, at2)
		return round(from + (hexByte(high, at2) - from) * part)
	end
	return blend(1), blend(3), blend(5)
end

local function worthUpTo(place)
	return place + ((TOP_WORTH - 1) * place * place) / 2
end

--- The share of the whole bar's worth between two places.
function Gradient.WorthBetween(from, to)
	return (worthUpTo(to) - worthUpTo(from)) / worthUpTo(1)
end
local worthBetween = Gradient.WorthBetween

--[[ What each character lights ]]

--- What each character lights, highest score first. Characters without a
--- score (nil, 0, not a number) are left out.
--- @return table list of { index, score, own, from, to, worth }
function Gradient.Stretches(bar, scores)
	local ranked = {}
	for index = 1, lengthOf(scores) do
		local score = scores[index]
		if isFinite(score) and score > 0 then
			ranked[#ranked + 1] = { score = score, index = index }
		end
	end
	table.sort(ranked, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.index < b.index
	end)

	-- The top of the bar that is still free for the next character.
	local free = 1
	local result = {}
	for k, entry in ipairs(ranked) do
		local own = Gradient.PlaceOf(bar, entry.score)
		local top = math.min(own, free)
		local to = top > LEFTOVER and top or 0
		local from = math.max(0, to - STRETCH)
		free = top - STRETCH
		result[k] = {
			index = entry.index,
			score = entry.score,
			own = own,
			from = from,
			to = to,
			worth = worthBetween(from, to),
		}
	end
	return result
end

--- The lit parts of the bar, lowest first, stretches that touch joined.
--- @return table list of { from, to }
function Gradient.LitParts(lit)
	local rising = {}
	for i, s in ipairs(lit) do
		if s.to > s.from then
			rising[#rising + 1] = { s = s, i = i }
		end
	end
	table.sort(rising, function(a, b)
		if a.s.from ~= b.s.from then
			return a.s.from < b.s.from
		end
		return a.i < b.i
	end)
	local parts = {}
	for _, entry in ipairs(rising) do
		local stretch = entry.s
		local last = parts[#parts]
		if last and stretch.from <= last[2] + 1e-9 then
			last[2] = math.max(last[2], stretch.to)
		else
			parts[#parts + 1] = { stretch.from, stretch.to }
		end
	end
	return parts
end

--- The gradient score: 0 with nothing lit, 1 for the whole bar.
function Gradient.Score(bar, scores)
	local sum = 0
	for _, stretch in ipairs(Gradient.Stretches(bar, scores)) do
		sum = sum + stretch.worth
	end
	return sum
end

--- The stretches of a full bar, highest first: one character at the top of each lights it all.
function Gradient.Ladder(bar)
	local steps = {}
	for i = 0, FULL_BAR_CHARACTERS - 1 do
		local from = (FULL_BAR_CHARACTERS - 1 - i) * STRETCH
		local to = i == 0 and 1 or from + STRETCH
		steps[i + 1] = {
			from = from,
			to = to,
			fromScore = Gradient.ScoreAtPlace(bar, from),
			toScore = Gradient.ScoreAtPlace(bar, to),
			worth = worthBetween(from, to),
		}
	end
	return steps
end

local function copyScores(scores)
	local n = lengthOf(scores)
	local copy = { n = n }
	for i = 1, n do
		copy[i] = scores[i]
	end
	return copy
end

--- What the gradient gains when the character at `index` reaches `score`.
function Gradient.GainAt(bar, scores, index, score)
	local after = copyScores(scores)
	after[index] = score
	if index > after.n then
		after.n = index
	end
	return Gradient.Score(bar, after) - Gradient.Score(bar, scores)
end

--- What the gradient gains from one more character with this score.
function Gradient.GainFromNew(bar, scores, score)
	local after = copyScores(scores)
	after.n = after.n + 1
	after[after.n] = score
	return Gradient.Score(bar, after) - Gradient.Score(bar, scores)
end

--- The push that pays best for each point of score: which character to take
--- to which score. Nil when no push within reach adds anything.
--- @return table|nil { index, from, to, gain }
function Gradient.BestPush(bar, scores)
	local STEP, REACH, KEEPS, STEADY =
		Gradient.PUSH_STEP, Gradient.PUSH_REACH, Gradient.PUSH_KEEPS, Gradient.PUSH_STEADY
	local top = bar.scores[#bar.scores]
	local now = Gradient.Score(bar, scores)
	local best, bestRate = nil, 0
	local n = lengthOf(scores)

	for index = 1, n do
		local score = scores[index]
		if isFinite(score) and score > 0 and score < top then
			local targets = {}
			local target = (floor(score / STEP) + 1) * STEP
			while target <= score + REACH and target < top do
				targets[#targets + 1] = target
				target = target + STEP
			end
			if score + REACH >= top then
				targets[#targets + 1] = top
			end

			local after = copyScores(scores)
			local gains, rates = {}, {}
			for k, t in ipairs(targets) do
				after[index] = t
				gains[k] = Gradient.Score(bar, after) - now
				rates[k] = gains[k] / (t - score)
			end
			local fastest, anySteady = -huge, false
			for k, rate in ipairs(rates) do
				if targets[k] - score >= STEADY then
					anySteady = true
					if rate > fastest then
						fastest = rate
					end
				end
			end
			if not anySteady then
				for _, rate in ipairs(rates) do
					if rate > fastest then
						fastest = rate
					end
				end
			end
			if fastest > 1e-9 then
				local last = #rates
				while rates[last] < fastest * KEEPS do
					last = last - 1
				end
				if rates[last] > bestRate then
					bestRate = rates[last]
					best = { index = index, from = score, to = targets[last], gain = gains[last] }
				end
			end
		end
	end
	return best
end

--[[ From gradientView.ts ]]

--- A worth or a gain as points out of 100: 0.0664 is "6.6".
function Gradient.Points(share)
	return ("%.1f"):format(round(share * 1000) / 10)
end

--- A gain as points with its sign: "+6.6".
function Gradient.GainPoints(share)
	return "+" .. Gradient.Points(math.max(0, share))
end

local AXIS_STEP, AXIS_GAP, AXIS_GAP_NARROW = 500, 0.07, 0.16

--- Score labels under the bar: both ends and the round scores between that have room.
--- @return table list of { score, place, narrow }, lowest first
function Gradient.AxisMarks(bar)
	local bottom = bar.scores[1]
	local top = bar.scores[#bar.scores]
	local roundScores = {}
	local score = floor(top / AXIS_STEP) * AXIS_STEP
	while score > bottom do
		if score < top then
			roundScores[#roundScores + 1] = score
		end
		score = score - AXIS_STEP
	end
	local function pick(gap)
		local kept = { 0, 1 }
		local set = { [bottom] = true, [top] = true }
		for _, s in ipairs(roundScores) do
			local place = Gradient.PlaceOf(bar, s)
			local fits = true
			for _, other in ipairs(kept) do
				if math.abs(other - place) < gap then
					fits = false
					break
				end
			end
			if fits then
				kept[#kept + 1] = place
				set[s] = true
			end
		end
		return set
	end
	local wide, narrow = pick(AXIS_GAP), pick(AXIS_GAP_NARROW)
	local list = {}
	for s in pairs(wide) do
		list[#list + 1] = s
	end
	table.sort(list)
	local marks = {}
	for i, s in ipairs(list) do
		marks[i] = { score = s, place = Gradient.PlaceOf(bar, s), narrow = narrow[s] == true }
	end
	return marks
end

--- The unlit parts of the bar, lowest first.
function Gradient.UnlitParts(parts)
	local TOUCH = 1e-9
	local unlit = {}
	local from = 0
	for _, part in ipairs(parts) do
		if part[1] > from + TOUCH then
			unlit[#unlit + 1] = { from, part[1] }
		end
		from = math.max(from, part[2])
	end
	if from < 1 - TOUCH then
		unlit[#unlit + 1] = { from, 1 }
	end
	return unlit
end

--- Raider.IO's colour for a score as `rrggbb` (a score under the lowest tier
--- takes the lowest colour); nil without a score.
function Gradient.ScoreColor(bar, score)
	if not bar or not isFinite(score) or score <= 0 then
		return nil
	end
	return bar.colors[lastNotAbove(bar.scores, score)]
end

return Gradient
