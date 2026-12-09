--[[
UI/Bar.lua - The colour bar drawn with textures.

Each tier step of Raider.IO's scale is a texture with a horizontal gradient
between the two tier colours (SetGradient + CreateColor), the way the site's
CSS gradient blends them. Where a lit part starts or ends inside a step, the
step is cut there. Unlit parts are dimmed; each character has a tick where
its own score stands, and score labels run under the bar.
]]

local GG = MrMythicalGradientGrinder or {}
MrMythicalGradientGrinder = GG

local Bar = {}
GG.BarWidget = Bar

local DIM = 0.22 -- unlit colour brightness
local TOUCH = 1e-9

local BarMixin = {}

local function acquire(pool, used, make)
	local item = pool[used]
	if not item then
		item = make()
		pool[used] = item
	end
	item:Show()
	return item
end

local function hideFrom(pool, first)
	for i = first, #pool do
		pool[i]:Hide()
	end
end

local function isLit(parts, from, to)
	local mid = (from + to) / 2
	for _, part in ipairs(parts) do
		if mid >= part[1] - TOUCH and mid <= part[2] + TOUCH then
			return true
		end
	end
	return false
end

--- Draw a bar.
--- @param bar table the colour bar (GG.Gradient.Bar)
--- @param parts table lit parts { { from, to }, ... }
--- @param marks table|nil places of characters { place, ... }
function BarMixin:SetData(bar, parts, marks)
	local G = GG.Gradient
	local width, height = self.Track:GetWidth(), self.Track:GetHeight()
	self._bar, self._parts, self._marks = bar, parts, marks

	-- Every place where the colour or the lighting changes.
	local cuts, seen = {}, {}
	local function cut(place)
		place = math.min(1, math.max(0, place))
		local k = ("%.12f"):format(place)
		if not seen[k] then
			seen[k] = true
			cuts[#cuts + 1] = place
		end
	end
	cut(0)
	cut(1)
	for _, place in ipairs(bar.places) do
		cut(place)
	end
	for _, part in ipairs(parts or {}) do
		cut(part[1])
		cut(part[2])
	end
	table.sort(cuts)

	local used = 0
	for i = 1, #cuts - 1 do
		local from, to = cuts[i], cuts[i + 1]
		if to - from > 1e-6 then
			used = used + 1
			local tex = acquire(self.Pieces, used, function()
				local t = self.Track:CreateTexture(nil, "ARTWORK")
				t:SetColorTexture(1, 1, 1, 1)
				return t
			end)
			local lit = isLit(parts or {}, from, to)
			local k = lit and 1 or DIM
			local r1, g1, b1 = G.RgbAtPlace(bar, from)
			local r2, g2, b2 = G.RgbAtPlace(bar, to)
			tex:ClearAllPoints()
			tex:SetPoint("TOPLEFT", self.Track, "TOPLEFT", from * width, 0)
			tex:SetSize(math.max(0.5, (to - from) * width), height)
			tex:SetGradient(
				"HORIZONTAL",
				CreateColor(r1 / 255 * k, g1 / 255 * k, b1 / 255 * k, 1),
				CreateColor(r2 / 255 * k, g2 / 255 * k, b2 / 255 * k, 1)
			)
		end
	end
	hideFrom(self.Pieces, used + 1)

	-- A tick per character, where its own score stands.
	local ticks = 0
	for _, place in ipairs(marks or {}) do
		ticks = ticks + 1
		local tick = acquire(self.Ticks, ticks, function()
			local holder = {}
			holder.shadow = self.Track:CreateTexture(nil, "OVERLAY", nil, 1)
			holder.shadow:SetColorTexture(0, 0, 0, 0.85)
			holder.line = self.Track:CreateTexture(nil, "OVERLAY", nil, 2)
			holder.line:SetColorTexture(1, 1, 1, 1)
			function holder:Show()
				self.shadow:Show()
				self.line:Show()
			end
			function holder:Hide()
				self.shadow:Hide()
				self.line:Hide()
			end
			return holder
		end)
		local x = place * width
		tick.shadow:ClearAllPoints()
		tick.shadow:SetPoint("CENTER", self.Track, "LEFT", x, 0)
		tick.shadow:SetSize(4, height + 8)
		tick.line:ClearAllPoints()
		tick.line:SetPoint("CENTER", self.Track, "LEFT", x, 0)
		tick.line:SetSize(2, height + 6)
	end
	hideFrom(self.Ticks, ticks + 1)

	-- Score labels under the bar.
	local labels = 0
	local axis = G.AxisMarks(bar)
	for i, mark in ipairs(axis) do
		labels = labels + 1
		local label = acquire(self.Labels, labels, function()
			local fs = self:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
			return fs
		end)
		label:ClearAllPoints()
		local anchor = i == 1 and "TOPLEFT" or (i == #axis and "TOPRIGHT" or "TOP")
		label:SetPoint(anchor, self.Track, "BOTTOMLEFT", mark.place * width, -5)
		label:SetText(GG.Format.Whole(mark.score))
	end
	hideFrom(self.Labels, labels + 1)
end

--- @param parent Frame
--- @param width number
--- @param height number height of the colour track; labels take 16 more below it
function Bar.Create(parent, width, height)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetSize(width, height + 20)
	local track = CreateFrame("Frame", nil, frame)
	track:SetPoint("TOPLEFT")
	track:SetSize(width, height)
	local bg = track:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)
	frame.Track = track
	frame.Pieces, frame.Ticks, frame.Labels = {}, {}, {}
	for k, v in pairs(BarMixin) do
		frame[k] = v
	end
	return frame
end

return Bar
