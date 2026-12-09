--[[
Format.lua - Numbers, ages and dates as the window says them.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Format = {}
GG.Format = Format

--- A score as a whole number with thousands commas: 2900.4 is "2,900".
function Format.Whole(n)
	local whole = math.floor((tonumber(n) or 0) + 0.5)
	local text = tostring(math.abs(whole))
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return (whole < 0 and "-" or "") .. formatted
end

local function count(n, one, many)
	return ("%d %s"):format(n, n == 1 and one or many)
end
Format.Count = count

--- How long ago an epoch time was, like the site: "just now", "5 minutes ago", "3 days ago".
function Format.Ago(at, now)
	if not at or at <= 0 then
		return "never"
	end
	local minutes = math.floor(((now or 0) - at) / 60)
	if minutes < 1 then
		return "just now"
	end
	if minutes < 60 then
		return count(minutes, "minute", "minutes") .. " ago"
	end
	local hours = math.floor(minutes / 60)
	if hours < 48 then
		return count(hours, "hour", "hours") .. " ago"
	end
	return ("%d days ago"):format(math.floor(hours / 24))
end

--- An epoch time as a date: "9 Dec 2026".
function Format.Date(at)
	if not at or at <= 0 then
		return "unknown"
	end
	local text = date("%d %b %Y", at)
	return (text:gsub("^0", ""))
end

--- A name from the site (lowercase) with its first letter up, when that is plain ASCII.
function Format.Capitalize(name)
	if type(name) ~= "string" then
		return ""
	end
	return (name:gsub("^%l", string.upper))
end

--- "|cffrrggbb" .. text .. "|r"
function Format.Colored(hex, text)
	if not hex then
		return text
	end
	return ("|cff%s%s|r"):format(hex, text)
end

return Format
