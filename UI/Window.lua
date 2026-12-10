--[[
UI/Window.lua - The Gradient Grinder window.

Your gradient: the score out of 100, the colour bar with a tick per
character, the push that pays best, and your characters highest first with
what each lights. Or, read-only, another player's public profile from
mrmythical.com (/gg Name-Realm).
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Window = {}
GG.Window = Window

local WIDTH, HEIGHT = 640, 610
local PAD = 20
local CONTENT = WIDTH - PAD * 2
local ROW_HEIGHT = 24
local LIST_TOP = 290

local ACCENT = "d9b340"
local MUTED = "999999"

local frame -- built on first show
local state = { mode = "own" }

local function lib()
	return GG.lib
end

local function classHex(classFile)
	local colors = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
	if colors and colors.GenerateHexColor then
		return colors:GenerateHexColor():sub(3)
	end
	if colors then
		return ("%02x%02x%02x"):format(colors.r * 255, colors.g * 255, colors.b * 255)
	end
	return nil
end

local function text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

--[[ Rows ]]

local function createRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(CONTENT - 16, ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:EnableMouse(true)

	local bg = row:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.03 or 0.06)

	row.Check = lib():CreateCheckbox(row, {
		width = 22,
		onClick = function(_, checked)
			if row.key then
				GG.Recorder.SetExcluded(GG.db, row.key, not checked)
				Window.Refresh()
			end
		end,
	})
	row.Check:SetPoint("LEFT", 2, 0)
	row.Check:SetHeight(ROW_HEIGHT)
	lib():AttachTooltip(row.Check, "Count this character in your gradient")

	row.Name = text(row)
	row.Name:SetPoint("LEFT", 32, 0)
	row.Name:SetWidth(300)

	row.Score = text(row, "GameFontHighlight", "RIGHT")
	row.Score:SetPoint("LEFT", 340, 0)
	row.Score:SetWidth(70)

	row.Lights = text(row, "GameFontHighlightSmall")
	row.Lights:SetPoint("LEFT", 430, 0)
	row.Lights:SetWidth(CONTENT - 16 - 430)

	row:SetScript("OnEnter", function(self)
		if not self.tip then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		for i, line in ipairs(self.tip) do
			if i == 1 then
				GameTooltip:SetText(line, 1, 1, 1)
			else
				GameTooltip:AddLine(line, nil, nil, nil, true)
			end
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return row
end

local function fillRows(entries)
	local child = frame.ListChild
	for i, entry in ipairs(entries) do
		local row = frame.Rows[i] or createRow(child, i)
		frame.Rows[i] = row
		row.key = entry.key
		row.tip = entry.tip
		row.Name:SetText(entry.name)
		row.Score:SetText(entry.score)
		row.Lights:SetText(entry.lights)
		if entry.checkable then
			row.Check:Show()
			row.Check:SetChecked(entry.checked)
		else
			row.Check:Hide()
		end
		row:SetAlpha(entry.dim and 0.55 or 1)
		row:Show()
	end
	for i = #entries + 1, #frame.Rows do
		frame.Rows[i]:Hide()
	end
	child:SetHeight(math.max(1, #entries * ROW_HEIGHT))
	frame.List:SetScrollChild(child)
	frame.Empty:SetShown(#entries == 0)
end

--[[ What a character lights ]]

local WHY = {
	excluded = "left out",
	level = "below max level",
	season = "older season",
	noscore = "no score yet",
}

local function lightsText(stretch, bar)
	local G, Format = GG.Gradient, GG.Format
	if not stretch then
		return "", nil
	end
	if stretch.to > stretch.from then
		local from = Format.Whole(G.ScoreAtPlace(bar, stretch.from))
		local to = Format.Whole(G.ScoreAtPlace(bar, stretch.to))
		local below = stretch.to < stretch.own - 1e-9
		local tip = {
			("Lights %s to %s: %s of 100"):format(from, to, G.Points(stretch.worth)),
		}
		if below then
			tip[#tip + 1] = "A higher character already lit its own colours, so it lights the next free ones below."
		end
		return Format.Colored(ACCENT, "lights " .. G.Points(stretch.worth)), tip
	end
	return Format.Colored(MUTED, "no colour left"),
		{ "No colour is left for it: the characters above light everything below them." }
end

local function scoreText(bar, score)
	local Format = GG.Format
	if not score or score <= 0 then
		return Format.Colored(MUTED, "-")
	end
	return Format.Colored(GG.Gradient.ScoreColor(bar, score), Format.Whole(score))
end

--[[ Views ]]

local function showGradient(bar, scores)
	local G = GG.Gradient
	local lit = G.Stretches(bar, scores)
	local byIndex, marks = {}, {}
	local lighting = 0
	for _, stretch in ipairs(lit) do
		byIndex[stretch.index] = stretch
		marks[#marks + 1] = stretch.own
		if stretch.to > stretch.from then
			lighting = lighting + 1
		end
	end
	frame.Bar:SetData(bar, G.LitParts(lit), marks)
	return G.Score(bar, scores), byIndex, lighting
end

local function setScore(score, note)
	local G, Format = GG.Gradient, GG.Format
	local bar = GG.GetBar()
	local points = G.Points(score)
	if bar then
		local r, g, b = G.RgbAtPlace(bar, score)
		points = Format.Colored(("%02x%02x%02x"):format(r, g, b), points)
	end
	frame.ScoreValue:SetText(points)
	frame.ScoreNote:SetText(note)
end

local function refreshOwn(bar)
	local G, Format, Recorder = GG.Gradient, GG.Format, GG.Recorder
	local db = GG.db
	local list = Recorder.List(db, GG.MaxLevel(), GG.Season())
	local scores, counted = {}, {}
	for _, entry in ipairs(list) do
		if entry.counted then
			scores[#scores + 1] = entry.record.score
			counted[#counted + 1] = entry
		end
	end

	local score, byIndex, lighting = showGradient(bar, scores)
	if #scores == 0 then
		setScore(0, "No max-level character with a Mythic+ score is recorded yet.")
	else
		setScore(
			score,
			("%s the bar. A full bar takes %d."):format(
				Format.Count(lighting, "character lights", "characters light"),
				G.FULL_BAR_CHARACTERS
			)
		)
	end

	frame.Heading:SetText("Your gradient")

	local push = #scores > 0 and G.BestPush(bar, scores)
	if push then
		local who = counted[push.index].record.name
		frame.Push:SetText(
			("%s Take %s from %s to %s: %s"):format(
				Format.Colored(ACCENT, "Best push:"),
				who,
				Format.Whole(push.from),
				Format.Whole(push.to),
				Format.Colored(ACCENT, G.GainPoints(push.gain))
			)
		)
	elseif #scores > 0 then
		frame.Push:SetText(Format.Colored(MUTED, "No push within 400 points adds to your gradient."))
	else
		frame.Push:SetText("")
	end

	local oldest = Recorder.OldestUpdate(counted)
	local status = "Characters are recorded as you log in to them: log in to each max-level character once."
	if oldest then
		status = ("Characters are recorded as you log in to them. Oldest score: %s, %s."):format(
			oldest.record.name,
			Format.Ago(oldest.record.updatedAt, time())
		)
	end
	frame.Status:SetText(status)

	local rows = {}
	local countedIndex = 0
	for _, entry in ipairs(list) do
		local record = entry.record
		local lights, tip
		if entry.counted then
			countedIndex = countedIndex + 1
			lights, tip = lightsText(byIndex[countedIndex], bar)
		else
			lights = Format.Colored(MUTED, WHY[entry.why] or "")
		end
		tip = tip or {}
		table.insert(tip, 1, ("%s - %s"):format(record.name or "?", record.realm or "?"))
		tip[#tip + 1] = Format.Colored(MUTED, "Recorded " .. Format.Ago(record.updatedAt, time()))
		rows[#rows + 1] = {
			key = entry.key,
			name = ("%s %s"):format(
				Format.Colored(classHex(record.class), record.name or "?"),
				Format.Colored(MUTED, record.realm or "")
			),
			score = scoreText(bar, record.score),
			lights = lights,
			checkable = true,
			checked = entry.why ~= "excluded",
			dim = not entry.counted,
			tip = tip,
		}
	end
	fillRows(rows)
	frame.EmptyText:SetText("No characters yet. Log in to each of your max-level characters once to record it.")

	frame.ShareButton:SetLabel("Copy share link")
	frame.ShareButton:Show()
	frame.BackButton:Hide()
	frame._share = function()
		if #scores == 0 then
			GG.Print("Record a character with a Mythic+ score first.")
			return
		end
		lib():ShowCopyDialog("Share your gradient", lib():GradientURL(scores, "grinder"))
	end
end

local function refreshProfile(bar)
	local G, Format = GG.Gradient, GG.Format
	local profile = state.profile
	local scores = {}
	for i, character in ipairs(profile.characters or {}) do
		scores[i] = tonumber(character.score) or 0
	end
	local _, byIndex, lighting = showGradient(bar, scores)
	local mainHex = classHex(profile.class and profile.class:upper():gsub("%s", ""))
	frame.Heading:SetText(("%s's gradient"):format(Format.Colored(mainHex, profile.main or "?")))
	setScore(
		tonumber(profile.gradient) or G.Score(bar, scores),
		("%s the bar. A full bar takes %d."):format(
			Format.Count(lighting, "character lights", "characters light"),
			G.FULL_BAR_CHARACTERS
		)
	)
	frame.Push:SetText("")
	frame.Status:SetText(
		("Public profile on mrmythical.com, as of %s. Read only."):format(Format.Date(GG.Profiles.generatedAt))
	)

	local rows = {}
	for i, character in ipairs(profile.characters or {}) do
		local lights, tip = lightsText(byIndex[i], bar)
		tip = tip or {}
		table.insert(tip, 1, ("%s - %s"):format(Format.Capitalize(character.name), character.realm or "?"))
		rows[#rows + 1] = {
			name = ("%s %s"):format(Format.Capitalize(character.name), Format.Colored(MUTED, character.realm or "")),
			score = scoreText(bar, character.score),
			lights = lights,
			checkable = false,
			tip = tip,
		}
	end
	fillRows(rows)
	frame.EmptyText:SetText("This profile lists no characters with a score.")

	frame.ShareButton:SetLabel("Copy Mr. Mythical link")
	frame.ShareButton:Show()
	frame.BackButton:Show()
	frame._share = function()
		local url = lib():CharacterURL(profile.main, profile.realm, profile.region, "grinder")
		if url then
			lib():ShowCopyDialog(("%s on Mr. Mythical"):format(profile.main or "?"), url)
		end
	end
end

function Window.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	local bar = GG.GetBar()
	if not bar then
		frame.Heading:SetText("The score colours are missing")
		frame.Status:SetText("Data/ScoreTiers.lua holds no usable tiers. Reinstall the addon.")
		return
	end
	if state.mode == "profile" and state.profile then
		refreshProfile(bar)
	else
		refreshOwn(bar)
	end
	frame.Links:SetShown(state.links == true)
	frame.List:SetShown(state.links ~= true)
	frame.ListHeader:SetShown(state.links ~= true)
	frame.Empty:SetShown(state.links ~= true and frame.Empty:IsShown())
	frame.LinksButton:SetLabel(state.links and "Characters" or "Mr. Mythical links")
end

--[[ Building ]]

local function build()
	local L = lib()
	frame = L:CreatePanel(UIParent, {
		name = "MrMythicalGradientGrinderFrame",
		title = "Mr. Mythical: Gradient Grinder",
		width = WIDTH,
		height = HEIGHT,
		frameStrata = "DIALOG",
	})
	frame:SetPoint("CENTER")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:Hide()
	L:RegisterMovable(frame, {
		get = function()
			return GG.db and GG.db.window.pos
		end,
		set = function(pos)
			if GG.db then
				GG.db.window.pos = pos
			end
		end,
	})
	tinsert(UISpecialFrames, "MrMythicalGradientGrinderFrame")

	local close = L:CreateCloseButton(frame, function()
		frame:Hide()
	end)
	close:SetPoint("TOPRIGHT", -10, -10)

	frame.Heading = text(frame, "GameFontNormalLarge")
	frame.Heading:SetPoint("TOPLEFT", PAD, -48)
	frame.Heading:SetWidth(CONTENT)

	frame.ScoreValue = text(frame, "GameFontNormalHuge")
	frame.ScoreValue:SetPoint("TOPLEFT", PAD, -76)
	local of = text(frame, "GameFontHighlight")
	of:SetPoint("BOTTOMLEFT", frame.ScoreValue, "BOTTOMRIGHT", 6, 2)
	of:SetText("of 100")
	frame.ScoreNote = text(frame, "GameFontHighlightSmall")
	frame.ScoreNote:SetPoint("LEFT", of, "RIGHT", 16, 0)
	frame.ScoreNote:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
	frame.ScoreNote:SetWordWrap(true)

	frame.Bar = GG.BarWidget.Create(frame, CONTENT, 22)
	frame.Bar:SetPoint("TOPLEFT", PAD, -122)

	frame.Push = text(frame, "GameFontHighlight")
	frame.Push:SetPoint("TOPLEFT", PAD, -172)
	frame.Push:SetWidth(CONTENT)

	frame.ShareButton = L:CreateButton(frame, {
		text = "Copy share link",
		width = 170,
		height = 26,
		onClick = function()
			if frame._share then
				frame._share()
			end
		end,
	})
	frame.ShareButton:SetPoint("TOPLEFT", PAD, -198)

	frame.BackButton = L:CreateButton(frame, {
		text = "Your gradient",
		width = 130,
		height = 26,
		onClick = function()
			Window.ShowOwn()
		end,
	})
	frame.BackButton:SetPoint("LEFT", frame.ShareButton, "RIGHT", 8, 0)

	frame.LinksButton = L:CreateButton(frame, {
		text = "Mr. Mythical links",
		width = 150,
		height = 26,
		onClick = function()
			state.links = not state.links
			Window.Refresh()
		end,
	})
	frame.LinksButton:SetPoint("TOPRIGHT", -PAD, -198)

	frame.Status = text(frame, "GameFontHighlightSmall")
	frame.Status:SetPoint("TOPLEFT", PAD, -236)
	frame.Status:SetWidth(CONTENT)
	frame.Status:SetWordWrap(true)
	frame.Status:SetTextColor(0.75, 0.75, 0.75)

	local header = CreateFrame("Frame", nil, frame)
	header:SetSize(CONTENT, 18)
	header:SetPoint("TOPLEFT", PAD, -(LIST_TOP - 22))
	local function headerText(label, x, w, justify)
		local fs = text(header, "GameFontNormalSmall", justify)
		fs:SetPoint("LEFT", x, 0)
		fs:SetWidth(w)
		fs:SetText(label)
	end
	headerText("Character", 32, 300)
	headerText("Score", 340, 70, "RIGHT")
	headerText("Share of the bar", 430, 160)
	frame.ListHeader = header

	frame.List = L:CreateScrollFrame(frame, { width = CONTENT, height = HEIGHT - LIST_TOP - PAD })
	frame.List:SetPoint("TOPLEFT", PAD, -LIST_TOP)
	frame.ListChild = CreateFrame("Frame", nil, frame.List)
	frame.ListChild:SetSize(CONTENT - 16, 1)
	frame.Rows = {}

	frame.Empty = CreateFrame("Frame", nil, frame)
	frame.Empty:SetPoint("TOPLEFT", PAD, -LIST_TOP - 8)
	frame.Empty:SetSize(CONTENT, 40)
	frame.EmptyText = text(frame.Empty, "GameFontHighlight")
	frame.EmptyText:SetPoint("TOPLEFT")
	frame.EmptyText:SetWidth(CONTENT)
	frame.EmptyText:SetWordWrap(true)

	frame.Links = L:CreateLinksPanel(frame, {
		width = CONTENT,
		intro = "Gradient Grinder on mrmythical.com reads every character on your Battle.net account, keeps a public leaderboard, and makes share images.",
	})
	frame.Links:SetPoint("TOPLEFT", PAD, -(LIST_TOP - 22))
	frame.Links:Hide()

	frame:SetScript("OnShow", function()
		Window.Refresh()
	end)
end

--[[ Opening ]]

function Window.ShowOwn()
	if not frame then
		build()
	end
	state.mode, state.profile = "own", nil
	frame:Show()
	GG.RecordPlayer()
	Window.Refresh()
end

function Window.ShowProfile(profile)
	if not frame then
		build()
	end
	state.mode, state.profile = "profile", profile
	frame:Show()
	Window.Refresh()
end

function Window.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		Window.ShowOwn()
	end
end

function Window.OnRecorded()
	if frame and frame:IsShown() and state.mode == "own" then
		Window.Refresh()
	end
end

return Window
