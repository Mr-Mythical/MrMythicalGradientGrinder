--[[
Mythical.lua - What every Mr. Mythical addon shares about the site

- Links to mrmythical.com and Discord, and a panel that lists them. The
  panel asks for no support and links to no support page: Blizzard's addon
  policy allows no donation requests or advertisements in game, and a link
  that is only copied counts too.
- Character keys: the one spelling of region, realm and name that the site,
  the leaderboard server and the addons all use to match a character.
- Site addresses for a character or a gradient, and a dialog to copy them,
  since an addon cannot open a browser. Each carries a tag (`?src=addon`)
  so the site can count the visits that addon links bring.
- The supporter badge text for tooltips.

The key rules must match the site's `squash` and the leaderboard server; see
the addon data contract in the Leaderboard-server README.
]]

local MAJOR = "LibMrMythicalUI-1.0"
local lib = LibStub(MAJOR)

lib.Links = {
	SITE = "https://mrmythical.com",
	DISCORD = "https://discord.gg/hvREYuvJ6w",
}

local REGIONS = { [1] = "us", [2] = "kr", [3] = "eu", [4] = "tw" }

--- "us", "kr", "eu" or "tw" for a WoW region id (default: the current region); nil otherwise.
function lib:RegionSlug(regionId)
	if regionId == nil and GetCurrentRegion then
		regionId = GetCurrentRegion()
	end
	return REGIONS[regionId]
end

local byte, char, gsub, lower = string.byte, string.char, string.gsub, string.lower

-- Two-byte UTF-8 letters: their lowercase, as a table from upper to lower.
local LOWER2 = {}
-- Latin-1 Supplement: À..Þ (U+00C0..U+00DE) except × (U+00D7).
for b = 0x80, 0x9E do
	if b ~= 0x97 then
		LOWER2[char(0xC3, b)] = char(0xC3, b + 0x20)
	end
end
-- Cyrillic: Ѐ..Џ (U+0400..U+040F) -> ѐ..џ, А..П -> а..п, Р..Я -> р..я.
for b = 0x80, 0x8F do
	LOWER2[char(0xD0, b)] = char(0xD1, b + 0x10)
end
for b = 0x90, 0x9F do
	LOWER2[char(0xD0, b)] = char(0xD0, b + 0x20)
end
for b = 0xA0, 0xAF do
	LOWER2[char(0xD0, b)] = char(0xD1, b - 0x20)
end

-- Lowercase letters that lose a mark when decomposed (what the site's squash drops).
local BASE2 = {}
local function base(letters, to)
	for i = 1, #letters, 2 do
		BASE2[letters:sub(i, i + 1)] = to
	end
end
base("àáâãäå", "a")
base("ç", "c")
base("èéêë", "e")
base("ìíîï", "i")
base("ñ", "n")
base("òóôõö", "o")
base("ùúûü", "u")
base("ýÿ", "y")
base("й", "и")
base("ё", "е")

--- Lowercase for ASCII, Latin-1 Supplement and Cyrillic letters.
function lib:Utf8Lower(text)
	if type(text) ~= "string" then
		return ""
	end
	return (gsub(lower(text), "[\192-\223][\128-\191]", LOWER2))
end

--- The realm part of a character key: accents dropped, lowercase, letters and digits only.
--- "Tarren Mill", "TarrenMill" and "tarren-mill" all give "tarrenmill".
function lib:RealmKey(realm)
	local text = gsub(self:Utf8Lower(realm), "[\192-\223][\128-\191]", BASE2)
	-- Drop ASCII that is not a letter or digit; letters outside ASCII stay.
	return (gsub(text, "[\1-\47\58-\96\123-\127]", ""))
end

--- The name part of a character key: lowercase, accents kept.
function lib:NameKey(name)
	return self:Utf8Lower(name)
end

local function currentRealm()
	return (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or nil
end

--- "Name-Realm" -> "Name", "Realm"; a name without a realm gives nil for the realm.
function lib:SplitFullName(fullName)
	if type(fullName) ~= "string" or fullName == "" then
		return nil, nil
	end
	local name, realm = fullName:match("^([^%-]+)%-(.+)$")
	if name then
		return name, realm
	end
	return fullName, nil
end

--- region:realm:name, the key the site and the data files use; nil when any part is unknown.
function lib:CharacterKey(name, realm, region)
	region = region or self:RegionSlug()
	realm = realm and realm ~= "" and realm or currentRealm()
	if not region or not realm or not name or name == "" then
		return nil
	end
	local realmKey, nameKey = self:RealmKey(realm), self:NameKey(name)
	if realmKey == "" or nameKey == "" then
		return nil
	end
	return region .. ":" .. realmKey .. ":" .. nameKey
end

--- Percent-encode everything but unreserved URL characters (UTF-8 bytes included).
function lib:UrlEncode(text)
	return (gsub(tostring(text or ""), "[^%w%-%._~]", function(c)
		return ("%%%02X"):format(byte(c))
	end))
end

-- The tag a copied link carries so the site can count visits that came from
-- an addon: "addon", unless the addon names itself (Gradient Grinder passes
-- "grinder"). The site counts only the sources it knows (ARRIVAL_SOURCES in
-- its usage counters) and takes the tag out of the address bar.
local function sourceTag(source)
	local tag = type(source) == "string" and gsub(lower(source), "[^%l%d%-]", "") or ""
	if tag == "" then
		tag = "addon"
	end
	return "src=" .. tag
end

--- An address on mrmythical.com for copying, tagged with where it came from.
--- @param path string|nil "/addons"; nil or "" for the front page
--- @param source string|nil see sourceTag
function lib:SiteURL(path, source)
	path = path or ""
	if path == "" then
		path = "/"
	end
	return ("%s%s%s%s"):format(self.Links.SITE, path, path:find("?", 1, true) and "&" or "?", sourceTag(source))
end

--- The character's page on mrmythical.com; nil when the region is not one the site covers.
--- The site turns the realm key into the realm's address.
function lib:CharacterURL(name, realm, region, source)
	local key = self:CharacterKey(name, realm, region)
	if not key then
		return nil
	end
	local r, realmKey, nameKey = key:match("^([^:]+):([^:]+):(.+)$")
	return self:SiteURL(("/character/%s/%s/%s"):format(r, self:UrlEncode(realmKey), self:UrlEncode(nameKey)), source)
end

--- Gradient Grinder on mrmythical.com with these scores (whole, highest first, at most 30).
function lib:GradientURL(scores, source)
	local list = {}
	for _, score in ipairs(scores or {}) do
		local whole = math.floor((tonumber(score) or 0) + 0.5)
		if whole > 0 then
			list[#list + 1] = whole
		end
	end
	table.sort(list, function(a, b)
		return a > b
	end)
	while #list > 30 do
		table.remove(list)
	end
	return self:SiteURL("/gradient?scores=" .. table.concat(list, ","), source)
end

--- Tooltip text for a character whose player supports Mr. Mythical on Patreon.
function lib:SupporterBadgeText()
	return ("|T%sicons\\logo:14:14|t Mr. Mythical supporter"):format(self:GetAssetRoot())
end

--[[ Copy dialog: one for all addons that embed this version. ]]

local copyDialog

local function buildCopyDialog()
	local Theme = lib.Theme
	local pad = Theme.LAYOUT.LARGE_PADDING or 20
	local frame = lib:CreatePanel(UIParent, {
		name = "LibMrMythicalUICopyDialog",
		title = "Copy link",
		width = 420,
		height = 150,
		frameStrata = "FULLSCREEN_DIALOG",
	})
	frame:SetFrameLevel(500)
	frame:SetPoint("CENTER", 0, 120)
	frame:EnableMouse(true)
	frame:Hide()

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", pad, -44)
	hint:SetPoint("TOPRIGHT", -pad, -44)
	hint:SetJustifyH("LEFT")
	Theme.ApplyVertexColor(hint, Theme.COLORS.INFO_TEXT)
	frame.Hint = hint

	local box = lib:CreateEditBox(frame, { width = 420 - pad * 2 })
	box:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
	frame.Box = box

	local edit = box.EditBox
	local function selectAll()
		edit:SetFocus()
		edit:HighlightText()
	end
	-- Read-only: any edit puts the link back.
	edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput and self:GetText() ~= frame._text then
			self:SetText(frame._text or "")
			self:HighlightText()
		end
	end)
	edit:SetScript("OnMouseUp", selectAll)
	edit:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	edit:SetScript("OnEnterPressed", function()
		frame:Hide()
	end)
	-- Close once the link is copied.
	edit:SetScript("OnKeyDown", function(_, key)
		if (key == "C" or key == "X") and IsControlKeyDown and IsControlKeyDown() then
			if C_Timer and C_Timer.After then
				C_Timer.After(0.1, function()
					frame:Hide()
				end)
			end
		end
	end)

	local done = lib:CreateButton(frame, {
		text = "Done",
		width = 90,
		onClick = function()
			frame:Hide()
		end,
	})
	done:SetPoint("BOTTOMRIGHT", -(Theme.LAYOUT.PADDING or 10), Theme.LAYOUT.PADDING or 10)

	frame:SetScript("OnShow", selectAll)
	frame.SelectAll = selectAll
	-- Escape closes it like any other dialog.
	if UISpecialFrames then
		table.insert(UISpecialFrames, "LibMrMythicalUICopyDialog")
	end
	return frame
end

--- Show a link (or any text) selected and ready for Ctrl+C.
function lib:ShowCopyDialog(title, text, hint)
	copyDialog = copyDialog or buildCopyDialog()
	copyDialog:SetTitle(title or "Copy link")
	copyDialog.Hint:SetText(hint or "Press Ctrl+C to copy, then paste it in your browser.")
	copyDialog._text = text or ""
	copyDialog.Box:SetText(copyDialog._text)
	copyDialog:Show()
	copyDialog:Raise()
	copyDialog.SelectAll()
	return copyDialog
end

--[[ Links panel: the site and Discord, each with a Copy button.
No row may ask for support or donations; see the note at the top of this file. ]]

local LINK_ROWS = {
	{ label = "Website", key = "SITE", path = "/", note = "Score calculator, character pages, Gradient Grinder" },
	{ label = "Discord", key = "DISCORD", note = "Questions, ideas and weekly reset posts" },
}

--- @param parent Frame
--- @param opts table|nil { width, intro }
function lib:CreateLinksPanel(parent, opts)
	opts = opts or {}
	local Theme = self.Theme
	local width = opts.width or 420
	local rowHeight = 44
	local frame = CreateFrame("Frame", nil, parent)
	local top = 0

	if opts.intro then
		local intro = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		intro:SetPoint("TOPLEFT", 0, 0)
		intro:SetWidth(width)
		intro:SetJustifyH("LEFT")
		intro:SetWordWrap(true)
		intro:SetText(opts.intro)
		Theme.ApplyVertexColor(intro, Theme.COLORS.INFO_TEXT)
		top = (intro:GetStringHeight() or 14) + 10
		frame.Intro = intro
	end

	frame.Rows = {}
	for i, link in ipairs(LINK_ROWS) do
		-- Links to the site are copied with the source tag.
		local url = link.path and self:SiteURL(link.path) or self.Links[link.key]
		local row = CreateFrame("Frame", nil, frame)
		row:SetSize(width, rowHeight)
		row:SetPoint("TOPLEFT", 0, -top - (i - 1) * rowHeight)

		local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("TOPLEFT", 0, -4)
		label:SetText(link.label)
		Theme.ApplyVertexColor(label, Theme.COLORS.ACCENT)

		local note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		note:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
		note:SetPoint("RIGHT", row, "RIGHT", -100, 0)
		note:SetJustifyH("LEFT")
		note:SetText(link.note)
		Theme.ApplyVertexColor(note, Theme.COLORS.INFO_TEXT)

		local copy = self:CreateButton(row, {
			text = "Copy link",
			width = 90,
			height = 24,
			onClick = function()
				lib:ShowCopyDialog(link.label, url)
			end,
		})
		copy:SetPoint("RIGHT", row, "RIGHT", 0, 0)
		row.Copy = copy
		frame.Rows[i] = row
	end

	frame:SetSize(width, top + #LINK_ROWS * rowHeight)
	return frame
end
