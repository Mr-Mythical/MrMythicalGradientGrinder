-- The few game functions the pure parts of the addon touch, and the
-- embedded library's key rules, for tests outside the game.

local W = { region = 3, realm = "TarrenMill" }

function GetCurrentRegion()
	return W.region
end
function GetNormalizedRealmName()
	return W.realm
end
strmatch = string.match

local LIB = "Libs/LibMrMythicalUI/"
dofile(LIB .. "LibStub/LibStub.lua")
assert(loadfile(LIB .. "Core.lua"))("MrMythicalGradientGrinder")
dofile(LIB .. "Mythical.lua")
W.lib = LibStub("LibMrMythicalUI-1.0")

MrMythicalGradientGrinder = nil
--- Load addon files in .toc order (only the ones that need no frames).
function W.load(...)
	for _, file in ipairs({ ... }) do
		dofile(file)
	end
	return MrMythicalGradientGrinder
end

return W
