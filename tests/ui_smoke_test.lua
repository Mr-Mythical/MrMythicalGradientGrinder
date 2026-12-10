-- Loads the whole addon (the .toc's files, the embedded library included)
-- against a stand-in for the game's frame API, then logs in, opens the
-- window, shows a profile, runs the slash commands and the tooltip hooks.
-- It does not draw anything; it catches nil errors and wrong call paths.
--   lua tests/ui_smoke_test.lua

local T = dofile("tests/helper.lua")

--[[ Stand-in objects: methods the code calls are no-ops unless given here. ]]

local methodNames = {}
local function scan(path)
	local f = assert(io.open(path, "rb"))
	local source = f:read("*a")
	f:close()
	for name in source:gmatch(":(%u[%w_]*)%(") do
		methodNames[name] = true
	end
	return source
end

local Object = {}
local special = {}
local Meta = {
	__index = function(t, k)
		local m = special[k]
		if m then
			return m
		end
		if methodNames[k] then
			return function() end
		end
		return nil
	end,
}

local function new(kind, name, parent)
	local o = setmetatable({ _kind = kind, _name = name, _parent = parent, _shown = true, _w = 100, _h = 20, _scripts = {}, _text = "" }, Meta)
	if name then
		_G[name] = o
	end
	return o
end
Object.new = new

function special:Show()
	self._shown = true
	local onShow = self._scripts.OnShow
	if onShow then
		onShow(self)
	end
end
function special:Hide()
	self._shown = false
end
function special:SetShown(v)
	if v then
		self:Show()
	else
		self:Hide()
	end
end
function special:IsShown()
	return self._shown
end
function special:IsVisible()
	return self._shown
end
function special:SetSize(w, h)
	self._w, self._h = w, h
end
function special:SetWidth(w)
	self._w = w
end
function special:SetHeight(h)
	self._h = h
end
function special:GetWidth()
	return self._w
end
function special:GetHeight()
	return self._h
end
function special:GetSize()
	return self._w, self._h
end
function special:SetScript(event, fn)
	self._scripts[event] = fn
end
function special:GetScript(event)
	return self._scripts[event]
end
function special:HookScript(event, fn)
	local old = self._scripts[event]
	self._scripts[event] = function(...)
		if old then
			old(...)
		end
		fn(...)
	end
end
function special:CreateTexture(name)
	return new("Texture", name, self)
end
special.CreateMaskTexture = special.CreateTexture
function special:CreateFontString(name)
	return new("FontString", name, self)
end
function special:CreateAnimationGroup()
	return new("AnimationGroup", nil, self)
end
function special:CreateAnimation()
	return new("Animation", nil, self)
end
function special:SetText(text)
	self._text = text
end
function special:GetText()
	return self._text
end
function special:GetStringHeight()
	return 14
end
function special:GetStringWidth()
	return 50
end
function special:GetParent()
	return self._parent
end
function special:GetName()
	return self._name
end
function special:GetObjectType()
	return self._kind
end
function special:GetVerticalScroll()
	return 0
end
function special:GetTop()
	return 500
end
function special:GetEffectiveScale()
	return 1
end
function special:GetNumPoints()
	return 0
end
function special:IsOwned()
	return true
end
function special:RegisterEvent(event)
	self._events = self._events or {}
	self._events[event] = true
end

--[[ Game globals ]]

local W = { region = 3, secret = {}, chat = {}, timers = {}, hooks = {}, tooltipCalls = {} }

function issecretvalue(v)
	return W.secret[v] == true
end
function CreateFrame(kind, name, parent)
	local frame = new(kind, name, parent)
	frame._shown = true
	W.frames = W.frames or {}
	W.frames[#W.frames + 1] = frame
	return frame
end
UIParent = new("Frame", "UIParent")
GameTooltip = new("GameTooltip", "GameTooltip")
GameTooltip._lines = {}
function GameTooltip:AddLine(text)
	self._lines[#self._lines + 1] = text
end
function GameTooltip:GetUnit()
	return W.tooltipUnitName, W.tooltipUnit
end
UISpecialFrames = {}
DEFAULT_CHAT_FRAME = {
	AddMessage = function(_, text)
		W.chat[#W.chat + 1] = text
	end,
}
SlashCmdList = {}
tinsert = table.insert
strmatch = string.match
date = os.date
time = os.time
C_Timer = {
	After = function(_, fn)
		W.timers[#W.timers + 1] = fn
	end,
}
local function runTimers()
	while #W.timers > 0 do
		local fn = table.remove(W.timers, 1)
		fn()
	end
end
function hooksecurefunc(a, b, c)
	if type(a) == "string" then
		local name, fn = a, b
		local old = _G[name]
		_G[name] = function(...)
			old(...)
			fn(...)
		end
		W.hooks[name] = true
	else
		local old = a[b]
		a[b] = function(...)
			old(...)
			c(...)
		end
	end
end
function CreateColor(r, g, b, a)
	return { r = r, g = g, b = b, a = a }
end
Enum = { TooltipDataType = { Unit = 2 } }
TooltipDataProcessor = {
	AddTooltipPostCall = function(kind, fn)
		W.tooltipCalls[kind] = fn
	end,
}
RAID_CLASS_COLORS = {
	MAGE = { r = 0.25, g = 0.78, b = 0.92, GenerateHexColor = function()
		return "ff3fc7eb"
	end },
}
function GetCurrentRegion()
	return W.region
end
function GetNormalizedRealmName()
	return "TarrenMill"
end
function GetRealmName()
	return "Tarren Mill"
end
function GetMaxLevelForPlayerExpansion()
	return 90
end
function GetCursorPosition()
	return 0, 0
end
function IsControlKeyDown()
	return false
end
function UnitName(unit)
	return W.units[unit] and W.units[unit].name
end
function UnitFullName(unit)
	local u = W.units[unit]
	return u and u.name, u and u.realm
end
function UnitClass(unit)
	return "Mage", "MAGE", 8
end
function UnitLevel(unit)
	return W.units[unit] and W.units[unit].level or 0
end
function UnitIsPlayer(unit)
	return W.units[unit] ~= nil
end
function UnitExists(unit)
	return W.units[unit] ~= nil
end
W.units = { player = { name = "Braunerr", level = 90 } }
C_ChallengeMode = {
	GetOverallDungeonScore = function()
		return W.score
	end,
}
W.score = 3125
C_MythicPlus = {
	GetCurrentSeason = function()
		return 17
	end,
	RequestMapInfo = function()
		W.requested = (W.requested or 0) + 1
	end,
}
C_LFGList = {
	GetSearchResultInfo = function()
		return { leaderName = W.leaderName }
	end,
	GetApplicantMemberInfo = function()
		return W.applicantName
	end,
}
function LFGListUtil_SetSearchEntryTooltip() end
function LFGListApplicantMember_OnEnter() end

--[[ Load the addon as the game would ]]

local ADDON = "MrMythicalGradientGrinder"
local ns = {}
local function loadLua(path)
	scan(path)
end
local function scriptsOf(xmlPath, base)
	local files = {}
	local xml = scan(xmlPath)
	for tag, file in xml:gmatch("<(%a+) file=\"([^\"]+)\"") do
		file = base .. file:gsub("\\", "/")
		if tag == "Script" then
			files[#files + 1] = file
		elseif tag == "Include" then
			local dir = file:match("^(.*/)") or ""
			for _, f in ipairs(scriptsOf(file, dir)) do
				files[#files + 1] = f
			end
		end
	end
	return files
end

local files = {}
for line in io.lines(ADDON .. ".toc") do
	line = line:gsub("\r", "")
	if line ~= "" and not line:match("^#") then
		local path = line:gsub("\\", "/")
		if path:match("%.xml$") then
			local dir = path:match("^(.*/)") or ""
			for _, f in ipairs(scriptsOf(path, dir)) do
				files[#files + 1] = f
			end
		else
			files[#files + 1] = path
		end
	end
end
for _, path in ipairs(files) do
	loadLua(path)
end
for _, path in ipairs(files) do
	local chunk = assert(loadfile(path))
	local ok, err = pcall(chunk, ADDON, ns)
	T.ok(ok, "load " .. path .. ": " .. tostring(err))
end
T.ok(#files > 30, "toc lists the library and the addon (" .. #files .. " files)")

local GG = MrMythicalGradientGrinder
local lib = LibStub("LibMrMythicalUI-1.0")
local _, minor = lib:GetVersion()
T.eq(minor, 12, "embedded library minor")

-- The event frame Core.lua made.
local events
for _, frame in ipairs(W.frames) do
	if frame._events and frame._events.CHALLENGE_MODE_COMPLETED then
		events = frame
	end
end
T.ok(events ~= nil, "event frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "CHALLENGE_MODE_MAPS_UPDATE", "MYTHIC_PLUS_NEW_WEEKLY_RECORD" }) do
	T.ok(events._events[event], "registers " .. event)
end
local function fire(event, ...)
	events._scripts.OnEvent(events, event, ...)
	runTimers()
end

local function step(name, fn)
	local ok, err = pcall(fn)
	T.ok(ok, name .. ": " .. tostring(err))
end

step("login", function()
	fire("ADDON_LOADED", ADDON)
	T.ok(type(MrMythicalGradientGrinderDB) == "table", "saved variables")
	fire("PLAYER_ENTERING_WORLD", true, false)
	T.eq(W.requested, 1, "asks for the score")
	local record = MrMythicalGradientGrinderDB.characters["eu:tarrenmill:braunerr"]
	T.ok(record ~= nil, "recorded on login")
	T.eq(record and record.score, 3125, "score")
end)

step("an alt and a low character", function()
	W.units.player = { name = "Altchar", level = 90 }
	W.score = 2900
	fire("CHALLENGE_MODE_COMPLETED")
	W.units.player = { name = "Lowbie", level = 40 }
	W.score = 0
	fire("PLAYER_LEVEL_UP", 41)
	T.eq(MrMythicalGradientGrinderDB.characters["eu:tarrenmill:lowbie"], nil, "a low character is not recorded")
	W.units.player = { name = "Braunerr", level = 90 }
	W.score = 3125
end)

step("window", function()
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("")
	local frame = _G.MrMythicalGradientGrinderFrame
	T.ok(frame and frame:IsShown(), "window shown")
	T.ok(frame.ScoreValue._text:find("of") == nil and frame.ScoreValue._text ~= "", "score shown")
	T.ok(frame.Push._text:find("Take ") ~= nil, "best push: " .. tostring(frame.Push._text))
	T.ok(frame.Status._text:find("recorded as you log in") ~= nil, "says how characters are recorded")
	T.ok(frame.Rows[1] and frame.Rows[1]:IsShown(), "character rows")
	T.ok(frame.Rows[1].Name._text:find("Braunerr") ~= nil, "highest first")
	frame.ShareButton._scripts.OnClick(frame.ShareButton)
	local dialog = _G.LibMrMythicalUICopyDialog
	T.ok(dialog and dialog._text == "https://mrmythical.com/gradient?scores=3125,2900&src=grinder", "share link " .. tostring(dialog and dialog._text))
	-- Leave Altchar out.
	frame.Rows[2].Check._scripts.OnClick(frame.Rows[2].Check)
	T.ok(MrMythicalGradientGrinderDB.excluded["eu:tarrenmill:altchar"], "excluded")
	frame.LinksButton._scripts.OnClick(frame.LinksButton)
	T.ok(frame.Links:IsShown() and not frame.List:IsShown(), "links panel")
	frame.LinksButton._scripts.OnClick(frame.LinksButton)
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("")
	T.ok(not frame:IsShown(), "toggles closed")
end)

step("profiles", function()
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("Nobody-Kazzak")
	T.ok(W.chat[#W.chat]:find("no public profile on mrmythical.com") ~= nil, "not found: " .. W.chat[#W.chat])
	T.ok(W.chat[#W.chat]:find("no profile data yet") ~= nil, "says there is no data yet")

	GG.Profiles = {
		generatedAt = 1796820000,
		profiles = {
			{ region = "eu", main = "Someone", realm = "kazzak", class = "Mage", gradient = 0.7213,
			  characters = { { realm = "kazzak", name = "someone", score = 3125 }, { realm = "kazzak", name = "alt", score = 2500 } } },
		},
	}
	GG.ProfileIndex.Reset()
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("Alt-Kazzak")
	local frame = _G.MrMythicalGradientGrinderFrame
	T.ok(frame:IsShown(), "profile shown")
	T.ok(frame.Heading._text:find("Someone") ~= nil, "main's name")
	T.eq(frame.ScoreValue._text:match("(%d+%.%d)"), "72.1", "site's gradient")
	T.ok(not frame.Rows[1].Check:IsShown(), "read only")
	frame.ShareButton._scripts.OnClick(frame.ShareButton)
	T.eq(_G.LibMrMythicalUICopyDialog._text, "https://mrmythical.com/character/eu/kazzak/someone?src=grinder", "character link")
	frame.BackButton._scripts.OnClick(frame.BackButton)
	T.ok(frame.Heading._text == "Your gradient", "back to own")

	SlashCmdList.MRMYTHICALGRADIENTGRINDER("Nobody-Kazzak")
	T.ok(W.chat[#W.chat]:find("from 9 Dec 2026") ~= nil or W.chat[#W.chat]:find("from %d+ %a+ %d+") ~= nil, "data date: " .. W.chat[#W.chat])

	W.units.target = { name = "Someone", realm = "Kazzak" }
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("target")
	T.ok(frame.Heading._text:find("Someone") ~= nil, "target's profile")
	W.secret.Someone = true
	frame:Hide()
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("target")
	T.ok(not frame:IsShown(), "a secret target name is not used")
	W.secret.Someone = nil
end)

step("tooltips", function()
	local onUnit = W.tooltipCalls[Enum.TooltipDataType.Unit]
	T.ok(onUnit ~= nil, "unit tooltip hook")
	W.units.mouseover = { name = "Someone", realm = "Kazzak" }
	W.tooltipUnit = "mouseover"
	GameTooltip._lines = {}
	onUnit(GameTooltip, {})
	T.ok(GameTooltip._lines[1] and GameTooltip._lines[1]:find("Gradient Grinder") and GameTooltip._lines[1]:find("main Someone"), "unit line: " .. tostring(GameTooltip._lines[1]))
	T.ok(GameTooltip._lines[1] and GameTooltip._lines[1]:find("72.1") ~= nil, "gradient points")

	GameTooltip._lines = {}
	W.secret.Someone = true
	onUnit(GameTooltip, {})
	T.eq(#GameTooltip._lines, 0, "secret name skipped")
	W.secret.Someone = nil
	W.secret.mouseover = true
	onUnit(GameTooltip, {})
	T.eq(#GameTooltip._lines, 0, "secret unit skipped")
	W.secret.mouseover = nil

	T.ok(W.hooks.LFGListUtil_SetSearchEntryTooltip and W.hooks.LFGListApplicantMember_OnEnter, "group finder hooks")
	W.leaderName = "Someone-Kazzak"
	GameTooltip._lines = {}
	LFGListUtil_SetSearchEntryTooltip(GameTooltip, 1)
	T.ok(GameTooltip._lines[1] and GameTooltip._lines[1]:find("^Leader: ") ~= nil, "leader line")

	W.applicantName = "Alt-Kazzak"
	GameTooltip._lines = {}
	local parent = new("Frame")
	parent.applicantID = 5
	local member = new("Frame", nil, parent)
	member.memberIdx = 1
	LFGListApplicantMember_OnEnter(member)
	T.ok(GameTooltip._lines[1] and GameTooltip._lines[1]:find("main Someone") ~= nil, "applicant line")
	W.secret["Alt-Kazzak"] = true
	GameTooltip._lines = {}
	LFGListApplicantMember_OnEnter(member)
	T.eq(#GameTooltip._lines, 0, "secret applicant skipped")
end)

step("compartment and forget", function()
	MrMythicalGradientGrinder_OnAddonCompartmentClick()
	T.ok(_G.MrMythicalGradientGrinderFrame:IsShown(), "compartment opens it")
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("forget Altchar-TarrenMill")
	T.eq(MrMythicalGradientGrinderDB.characters["eu:tarrenmill:altchar"], nil, "forgotten")
	SlashCmdList.MRMYTHICALGRADIENTGRINDER("help")
end)

T.done("ui_smoke_test")
