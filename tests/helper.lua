-- Tiny test helper for plain Lua (5.1 to 5.4), run from the repo root:
--   lua tests/<name>_test.lua

local T = { passed = 0, failed = 0, checks = 0, maxDiff = 0 }

local function describe(value)
	if type(value) == "string" then
		return ("%q"):format(value)
	end
	return tostring(value)
end

function T.fail(message)
	T.failed = T.failed + 1
	if T.failed <= 25 then
		print("FAIL " .. message)
	end
end

function T.ok(condition, message)
	T.checks = T.checks + 1
	if not condition then
		T.fail(message or "expected true")
	end
end

function T.eq(actual, expected, message)
	T.checks = T.checks + 1
	if actual ~= expected then
		T.fail(("%s: expected %s, got %s"):format(message or "eq", describe(expected), describe(actual)))
	end
end

--- Numbers within `tolerance` (default 1e-9); NaN equals NaN, infinities equal themselves.
function T.near(actual, expected, message, tolerance)
	T.checks = T.checks + 1
	tolerance = tolerance or 1e-9
	if type(actual) ~= "number" or type(expected) ~= "number" then
		if actual ~= expected then
			T.fail(("%s: expected %s, got %s"):format(message or "near", describe(expected), describe(actual)))
		end
		return
	end
	if expected ~= expected then
		if actual == actual then
			T.fail(("%s: expected NaN, got %s"):format(message or "near", describe(actual)))
		end
		return
	end
	if actual == expected then
		return
	end
	if math.abs(actual - expected) > T.maxDiff then
		T.maxDiff = math.abs(actual - expected)
	end
	if not (math.abs(actual - expected) <= tolerance) then
		T.fail(("%s: expected %.17g, got %.17g"):format(message or "near", expected, actual))
	end
end

function T.test(name, fn)
	local ok, err = pcall(fn)
	if not ok then
		T.fail(name .. ": " .. tostring(err))
	end
end

function T.done(name)
	print(("%s: %d checks, %d failed, largest number difference %.3g"):format(name, T.checks, T.failed, T.maxDiff))
	if T.failed > 0 then
		os.exit(1)
	end
end

return T
