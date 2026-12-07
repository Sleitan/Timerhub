-- TimerHub: display
-- Five movable areas: timers, emphasized timers, cast alerts, text warnings and countdown.
local _, ns = ...
local TH = ns.TH

local GetTime, floor, ceil, format, pcall = GetTime, math.floor, math.ceil, string.format, pcall
local MAX_POOL = 15

TH.COLORS = {
	boss   = { 0.20, 0.55, 0.90 },
	assign = { 0.62, 0.38, 0.92 },
	cast   = { 0.95, 0.60, 0.15 },
	urgent = { 0.90, 0.22, 0.20 },
}

------------------------------------------------------------------------
-- Media (LibSharedMedia if BigWigs/NSRT has loaded it)
------------------------------------------------------------------------
local function LSM() return LibStub and LibStub("LibSharedMedia-3.0", true) end
function TH:Font()
	local l = LSM()
	return (l and l:Fetch("font", self.db.font, true)) or STANDARD_TEXT_FONT
end
function TH:Texture()
	local l = LSM()
	return (l and l:Fetch("statusbar", self.db.texture, true)) or "Interface\\TargetingFrame\\UI-StatusBar"
end
function TH:MediaList(kind)
	local l = LSM()
	if l then return l:List(kind) end
	return { kind == "font" and "Friz Quadrata TT" or "Blizzard" }
end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function SafeSetTexture(tex, icon)
	if type(icon) == "nil" then tex:Hide() return end
	local ok = pcall(tex.SetTexture, tex, icon)
	tex:SetShown(ok)
end

local function SourceTag(set, show)
	if not show then return "" end
	local s = ""
	for _, src in ipairs({ "bigwigs", "exboss", "nsrt" }) do
		if set[src] then s = s .. (s == "" and "" or " ") .. TH.tags[src] end
	end
	return s
end

local function FormatTime(r)
	if r >= 60 then return format("%d:%02d", floor(r / 60), floor(r % 60)) end
	if r >= 10 then return format("%d", floor(r)) end
	return format("%.1f", r > 0 and r or 0)
end

------------------------------------------------------------------------
-- Positioning: dragging, arrow keys, grid and snapping
-- All positions are stored as offsets from the screen center (CENTER/CENTER),
-- so the X/Y values in the settings mean the same as what you see.
------------------------------------------------------------------------
local function PlaceMover(f)
	local pt = f.cfg.point
	f:ClearAllPoints()
	f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
end

local function Snap(v)
	local g = TH.db.gridSize
	if TH.db.snap and g and g > 0 then return floor(v / g + 0.5) * g end
	return floor(v + 0.5)
end

-- Convert the frame's current position to center coordinates (in the frame's own scale).
local function Normalize(f, snap)
	local fx, fy = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (fx and ux) then return end
	local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local x, y = fx - ux / s, fy - uy / s
	if snap then x, y = Snap(x), Snap(y) else x, y = floor(x + 0.5), floor(y + 0.5) end
	local pt = f.cfg.point -- modify the table in place, so the settings still point to it
	pt[1], pt[2], pt[3], pt[4] = "CENTER", "CENTER", x, y
	PlaceMover(f)
end

local function UpdateMoverLabel(f)
	local pt = f.cfg.point
	f.label:SetText(("%s\n|cffaaaaaa%d, %d|r"):format(f.title, pt[3], pt[4]))
	f:SetBackdropColor(0.1, 0.6, 1, TH.selectedMover == f and 0.6 or 0.35)
end

function TH:SyncPositionSettings(f)
	local refs = self.positionSettings and self.positionSettings[f.cfg.point]
	if refs then
		for i = 3, 4 do
			if refs[i] and refs[i].SetValue then pcall(refs[i].SetValue, refs[i], f.cfg.point[i]) end
		end
	end
end

function TH:Nudge(f, dx, dy)
	local pt = f.cfg.point
	pt[3], pt[4] = pt[3] + dx, pt[4] + dy
	PlaceMover(f)
	UpdateMoverLabel(f)
	self:SyncPositionSettings(f)
end

function TH:SelectMover(f)
	self.selectedMover = f
	for _, m in ipairs(self.movers) do
		local on = (m == f) and not InCombatLockdown()
		m:EnableKeyboard(on)
		UpdateMoverLabel(m)
	end
end

local function MakeMover(key, label, cfg)
	local f = CreateFrame("Frame", "TimerHub" .. key .. "Anchor", UIParent, "BackdropTemplate")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		TH:SelectMover(self)
		self:StartMoving()
		self.moving = true
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self.moving = nil
		Normalize(self, true)
		UpdateMoverLabel(self)
		TH:SyncPositionSettings(self)
	end)
	f:SetScript("OnUpdate", function(self)
		if self.moving then -- show coordinates while dragging
			local fx, fy = self:GetCenter()
			local ux, uy = UIParent:GetCenter()
			if fx and ux then
				local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
				self.label:SetText(("%s\n|cffffd100%d, %d|r"):format(self.title, floor(fx - ux / s + 0.5), floor(fy - uy / s + 0.5)))
			end
		end
	end)
	f:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" then
			TH:SelectMover(self)
		elseif button == "RightButton" then
			if IsShiftKeyDown() then -- Shift+right-click: back to the default position
				local def = TH.defaults[self.cfgKey].point
				local pt = self.cfg.point
				pt[1], pt[2], pt[3], pt[4] = def[1], def[2], def[3], def[4]
			else -- right-click: center horizontally
				self.cfg.point[3] = 0
			end
			PlaceMover(self)
			UpdateMoverLabel(self)
			TH:SyncPositionSettings(self)
		end
	end)
	-- Arrow keys move the selected box (Shift = 10 px). Other keys pass through to the game.
	f:SetScript("OnKeyDown", function(self, k)
		if InCombatLockdown() then return end
		local step = IsShiftKeyDown() and 10 or 1
		local d = ({ UP = { 0, step }, DOWN = { 0, -step }, LEFT = { -step, 0 }, RIGHT = { step, 0 } })[k]
		if d then
			self:SetPropagateKeyboardInput(false)
			TH:Nudge(self, d[1], d[2])
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
	f:EnableKeyboard(false)
	f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
	f.label = f:CreateFontString(nil, "OVERLAY")
	f.label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
	f.label:SetPoint("CENTER")
	f.title = label
	f.label:SetText(label)
	f.cfg = cfg
	f.cfgKey = key == "Bars" and "bars" or key == "Emph" and "emph" or key == "Casts" and "casts"
		or key == "Warn" and "warn" or "countdown"
	return f
end

------------------------------------------------------------------------
-- Grid
------------------------------------------------------------------------
function TH:ShowGrid(show)
	if show and InCombatLockdown() then return end
	if not self.grid then
		if not show then return end
		self.grid = CreateFrame("Frame", nil, UIParent)
		self.grid:SetAllPoints(UIParent)
		self.grid:SetFrameStrata("BACKGROUND")
		self.grid.lines = {}
	end
	local g = self.grid
	for _, l in ipairs(g.lines) do l:Hide() end
	if not show then g:Hide() return end
	local size = math.max(self.db.gridSize or 16, 8)
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	local n = 0
	local function Line(vertical, offset, center)
		n = n + 1
		local l = g.lines[n] or g:CreateTexture(nil, "BACKGROUND")
		g.lines[n] = l
		l:ClearAllPoints()
		if center then l:SetColorTexture(1, 0.2, 0.2, 0.7) else l:SetColorTexture(1, 1, 1, 0.12) end
		if vertical then
			l:SetSize(1, h)
			l:SetPoint("CENTER", g, "CENTER", offset, 0)
		else
			l:SetSize(w, 1)
			l:SetPoint("CENTER", g, "CENTER", 0, offset)
		end
		l:Show()
	end
	for x = 0, w / 2, size do Line(true, x, x == 0); if x > 0 then Line(true, -x) end end
	for y = 0, h / 2, size do Line(false, y, y == 0); if y > 0 then Line(false, -y) end end
	g:Show()
end

------------------------------------------------------------------------
-- Bar groups (timers, emphasized timers and casts)
------------------------------------------------------------------------
local function CreateBar(parent)
	local b = CreateFrame("StatusBar", nil, parent)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetColorTexture(0, 0, 0, 0.55)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("RIGHT", b, "LEFT")
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.time = b:CreateFontString(nil, "OVERLAY")
	b.time:SetPoint("RIGHT", -4, 0)
	b.tag = b:CreateFontString(nil, "OVERLAY")
	b.tag:SetPoint("RIGHT", b.time, "LEFT", -6, 0)
	b.tag:SetTextColor(0.75, 0.75, 0.75)
	b.name = b:CreateFontString(nil, "OVERLAY")
	b.name:SetPoint("LEFT", 4, 0)
	b.name:SetPoint("RIGHT", b.tag, "LEFT", -4, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b:Hide()
	return b
end

local function StyleGroup(g)
	local cfg, font, tex = g.cfg, TH:Font(), TH:Texture()
	g.anchor:SetSize(cfg.width, cfg.height)
	for i, b in ipairs(g.bars) do
		b:SetSize(cfg.width - cfg.height, cfg.height)
		b:SetStatusBarTexture(tex)
		b.icon:SetSize(cfg.height, cfg.height)
		b.name:SetFont(font, cfg.fontSize, "OUTLINE")
		b.time:SetFont(font, cfg.fontSize, "OUTLINE")
		b.tag:SetFont(font, math.max(cfg.fontSize - 3, 7), "OUTLINE")
		b.version = nil
		b:ClearAllPoints()
		local off = (i - 1) * (cfg.height + cfg.spacing)
		if cfg.growUp then
			b:SetPoint("BOTTOMRIGHT", g.anchor, "TOPRIGHT", 0, off)
		else
			b:SetPoint("TOPRIGHT", g.anchor, "BOTTOMRIGHT", 0, -off)
		end
	end
end

local sorted = {}
local function ByRemaining(a, b) return a._rem < b._rem end

local function RefreshGroup(g, entries, now, accept, owners)
	local cfg = g.cfg
	wipe(sorted)
	for _, e in ipairs(entries) do
		local rem = TH:Remaining(e, now)
		if accept(e, rem) and not TH:IsHidden(e, owners) then
			e._rem = rem
			sorted[#sorted + 1] = e
		end
	end
	table.sort(sorted, ByRemaining)
	for i, b in ipairs(g.bars) do
		local e = sorted[i]
		if e and i <= cfg.max and (g.enabled == nil or g.enabled()) then
			if b.entry ~= e or b.version ~= e.version then
				b.entry, b.version = e, e.version
				b.name:SetText(TH.Has(e.text) and e.text or "?")  -- secret text is OK in SetText
				SafeSetTexture(b.icon, e.icon)
				b.tag:SetText(SourceTag(e.srcSet, cfg.showTags))
			end
			local rem = e._rem
			local max = e.duration and e.duration > 0 and e.duration or math.max(rem, 1)
			b:SetMinMaxValues(0, max)
			b:SetValue(rem > 0 and rem or 0)
			b.time:SetText(e.paused and "||" or FormatTime(rem))
			local c = (cfg.emphasize > 0 and rem <= cfg.emphasize and not e.paused) and TH.COLORS.urgent
				or TH.COLORS[e.category] or TH.COLORS.boss
			b:SetStatusBarColor(c[1], c[2], c[3])
			b:Show()
		else
			b.entry = nil
			b:Hide()
		end
	end
end

------------------------------------------------------------------------
-- Text warnings
------------------------------------------------------------------------
local function CreateWarning(parent)
	local w = CreateFrame("Frame", nil, parent)
	w.icon = w:CreateTexture(nil, "ARTWORK")
	w.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	w.text = w:CreateFontString(nil, "OVERLAY")
	w.text:SetPoint("CENTER", 14, 0)
	w.icon:SetPoint("RIGHT", w.text, "LEFT", -6, 0)
	w.tag = w:CreateFontString(nil, "OVERLAY")
	w.tag:SetPoint("LEFT", w.text, "RIGHT", 6, 0)
	w.tag:SetTextColor(0.75, 0.75, 0.75)
	w:Hide()
	return w
end

------------------------------------------------------------------------
-- Countdown (big numbers for what happens soon)
------------------------------------------------------------------------
local function CreateCountdown(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:SetAllPoints(parent)
	c.num = c:CreateFontString(nil, "OVERLAY")
	c.num:SetPoint("CENTER")
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.icon:SetPoint("RIGHT", c.num, "LEFT", -8, 0)
	c.name = c:CreateFontString(nil, "OVERLAY")
	c.name:SetPoint("TOP", c.num, "BOTTOM", 0, -2)
	c:Hide()
	return c
end

------------------------------------------------------------------------
-- Updating
------------------------------------------------------------------------
-- Which entries each bar group shows. A boss/assign timer is in either "bars" or "emph",
-- depending on time left; paused timers stay in "bars".
local BAR_CATS = { boss = true, assign = true }
local function IsEmph(e, rem)
	local c = TH.db.emph
	return c.enabled and not e.paused and rem <= c.threshold
end
local function AcceptBars(e, rem) return BAR_CATS[e.category] and not IsEmph(e, rem) end
local function AcceptEmph(e, rem) return BAR_CATS[e.category] and IsEmph(e, rem) end
local function AcceptCasts(e) return e.category == "cast" end

function TH:RefreshDisplay()
	local now, db = GetTime(), self.db
	local owners = self:BuildOwners()
	RefreshGroup(self.groups.bars, self.entries, now, AcceptBars, owners)
	RefreshGroup(self.groups.emph, self.entries, now, AcceptEmph, owners)
	RefreshGroup(self.groups.casts, self.entries, now, AcceptCasts, owners)

	-- Warnings
	local wc = db.warn
	for i, w in ipairs(self.warnFrames) do
		local d = i <= wc.max and self.warnings[i]
		if d then
			if w.data ~= d or w.version ~= d.version then
				w.data, w.version = d, d.version
				w.text:SetText(TH.Has(d.text) and d.text or "")
				SafeSetTexture(w.icon, d.icon)
				w.tag:SetText(SourceTag(d.srcSet, db.bars.showTags))
				local c = type(d.color) == "table" and d.color or nil
				if c then w.text:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
				else w.text:SetTextColor(1, 0.85, 0.2) end
			end
			local fade = wc.duration - (now - d.time)
			w:SetAlpha(fade < 0.5 and math.max(fade / 0.5, 0) or 1)
			w:Show()
		else
			w.data = nil
			w:Hide()
		end
	end

	-- Countdown: the nearest timer within the threshold
	local cd, cc = self.countdown, db.countdown
	local best
	if cc.enabled then
		for _, e in ipairs(self.entries) do
			if (e.category == "boss" or e.category == "cd" or (cc.includeAssign and e.category == "assign"))
				and not e.paused and not self:IsHidden(e, owners) then
				local r = self:Remaining(e, now)
				if r > 0 and r <= cc.threshold and (not best or r < best._cd) then best = e; e._cd = r end
			end
		end
	end
	if best then
		if cd.entry ~= best or cd.version ~= best.version then
			cd.entry, cd.version = best, best.version
			SafeSetTexture(cd.icon, best.icon)
			cd.name:SetText(cc.showName and TH.Has(best.text) and best.text or "")
		end
		cd.num:SetText(ceil(best._cd))
		local c = best.category == "assign" and TH.COLORS.assign or TH.COLORS.urgent
		cd.num:SetTextColor(c[1] + 0.1, c[2] + 0.1, c[3] + 0.1)
		cd:Show()
	else
		cd.entry = nil
		cd:Hide()
	end
end

-- Called when settings change
function TH:ApplySettings()
	local db, font = self.db, self:Font()
	for _, m in ipairs(self.movers) do
		m:SetScale(db.scale)
		PlaceMover(m)
	end
	for _, g in pairs(self.groups) do StyleGroup(g) end

	self.warnAnchor:SetSize(300, db.warn.fontSize + 8)
	for i, w in ipairs(self.warnFrames) do
		w:SetSize(600, db.warn.fontSize + 8)
		w.text:SetFont(font, db.warn.fontSize, "OUTLINE")
		w.tag:SetFont(font, 9, "OUTLINE")
		w.icon:SetSize(db.warn.fontSize + 4, db.warn.fontSize + 4)
		w.version = nil
		w:ClearAllPoints()
		w:SetPoint("TOP", self.warnAnchor, "BOTTOM", 0, -(i - 1) * (db.warn.fontSize + 10))
	end

	local cc = db.countdown
	self.cdAnchor:SetSize(cc.fontSize * 2.5, cc.fontSize + 4)
	self.countdown.num:SetFont(font, cc.fontSize, "OUTLINE")
	self.countdown.name:SetFont(font, math.max(floor(cc.fontSize * 0.35), 10), "OUTLINE")
	self.countdown.icon:SetSize(cc.fontSize, cc.fontSize)
	self.countdown.version = nil

	self:ApplyPriority()
	self:SetLocked(db.locked)
	if self.ApplyBlizzard then self:ApplyBlizzard() end
	self.dirty = true
end

function TH:SetLocked(locked)
	self.db.locked = locked
	if locked then self.selectedMover = nil end
	for _, f in ipairs(self.movers) do
		f:EnableMouse(not locked)
		if locked then f:EnableKeyboard(false) end
		f:SetBackdropColor(0.1, 0.6, 1, locked and 0 or 0.35)
		f.label:SetShown(not locked)
		if not locked then UpdateMoverLabel(f) end
	end
	self:ShowGrid(not locked and self.db.showGrid)
end

function TH:InitDisplay()
	local db = self.db
	self.groups = {}
	local barsAnchor = MakeMover("Bars", "TimerHub – timers", db.bars)
	local emphAnchor = MakeMover("Emph", "TimerHub – emphasized", db.emph)
	local castAnchor = MakeMover("Casts", "TimerHub – casts", db.casts)
	self.warnAnchor = MakeMover("Warn", "TimerHub – warnings", db.warn)
	self.cdAnchor = MakeMover("Countdown", "TimerHub – countdown", db.countdown)
	self.movers = { barsAnchor, emphAnchor, castAnchor, self.warnAnchor, self.cdAnchor }

	-- All frames are created up front, so we never create anything mid-combat.
	local function NewGroup(anchor, cfg, enabled)
		local g = { anchor = anchor, cfg = cfg, bars = {}, enabled = enabled }
		for i = 1, MAX_POOL do g.bars[i] = CreateBar(anchor) end
		return g
	end
	self.groups.bars = NewGroup(barsAnchor, db.bars)
	self.groups.emph = NewGroup(emphAnchor, db.emph, function() return db.emph.enabled end)
	self.groups.casts = NewGroup(castAnchor, db.casts, function() return db.casts.enabled end)
	self.warnFrames = {}
	for i = 1, 8 do self.warnFrames[i] = CreateWarning(self.warnAnchor) end
	self.countdown = CreateCountdown(self.cdAnchor)
	self:ApplySettings()
	for _, m in ipairs(self.movers) do
		if m.cfg.point[1] ~= "CENTER" or m.cfg.point[2] ~= "CENTER" then Normalize(m, false) end
	end

	local acc = 0
	barsAnchor:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < 0.05 then return end
		acc = 0
		local now = GetTime()
		self:Prune(now)
		self:PruneWarnings(now)
		if #self.entries > 0 or #self.warnings > 0 or self.dirty then
			self.dirty = false
			self:RefreshDisplay()
		end
	end)
end
