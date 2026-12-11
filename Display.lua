-- TimerHub: display
-- Five movable areas: timers, emphasized timers, cast alerts, text warnings and countdown.
local _, ns = ...
local TH = ns.TH

local GetTime, floor, ceil, format, pcall = GetTime, math.floor, math.ceil, string.format, pcall
local MAX_POOL = 15

------------------------------------------------------------------------
-- Media (LibSharedMedia if BigWigs/NSRT has loaded it)
------------------------------------------------------------------------
local function LSM() return LibStub and LibStub("LibSharedMedia-3.0", true) end
TH.LSM = LSM
function TH:Font(name)
	local l = LSM()
	return (l and l:Fetch("font", name or self.db.style.font, true)) or STANDARD_TEXT_FONT
end
function TH:Texture(name)
	local l = LSM()
	return (l and l:Fetch("statusbar", name or self.db.style.texture, true)) or "Interface\\TargetingFrame\\UI-StatusBar"
end
function TH:MediaList(kind)
	local l = LSM()
	if l then return l:List(kind) end
	return { kind == "font" and "Friz Quadrata TT" or "Blizzard" }
end

-- Font flags for the outline setting. "shadow" is separate, so it can be combined with an outline.
local OUTLINE = { none = "", outline = "OUTLINE", thick = "THICKOUTLINE", mono = "OUTLINE, MONOCHROME" }
function TH:ApplyFont(fs, style, size)
	size = math.max(floor((size or 12) + 0.5), 6)
	if not fs:SetFont(self:Font(style.font), size, OUTLINE[style.outline] or "OUTLINE") then
		fs:SetFont(STANDARD_TEXT_FONT, size, OUTLINE[style.outline] or "OUTLINE")
	end
	if style.shadow then
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
	else
		fs:SetShadowOffset(0, 0)
	end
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

-- The grid you see and the grid boxes snap to are the same size.
local function GridSize() return math.max(TH.db.gridSize or 16, 8) end

local function Snap(v)
	local g = GridSize()
	if TH.db.snap then return floor(v / g + 0.5) * g end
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

-- A box moved: update its label and the settings window, if it is open.
function TH:PositionChanged(f)
	UpdateMoverLabel(f)
	if self.RefreshOptions then self:RefreshOptions() end
end

function TH:Nudge(f, dx, dy)
	local pt = f.cfg.point
	pt[3], pt[4] = pt[3] + dx, pt[4] + dy
	PlaceMover(f)
	self:PositionChanged(f)
end

-- Set an area's position (offset from the screen center). nil keeps that axis.
function TH:SetPosition(key, x, y)
	local f = self.moverByKey and self.moverByKey[key]
	if not f then return end
	local pt = f.cfg.point
	pt[1], pt[2] = "CENTER", "CENTER"
	if x then pt[3] = floor(x + 0.5) end
	if y then pt[4] = floor(y + 0.5) end
	PlaceMover(f)
	self:PositionChanged(f)
end

function TH:ResetPosition(key)
	local def = self.defaults[key].point
	self:SetPosition(key, def[3], def[4])
end

-- Only the selected box takes keyboard input, and only out of combat. Keys other than the
-- arrows always pass through to the game (set when the box is selected, since keyboard
-- propagation can't be changed in combat).
function TH:SelectMover(f)
	self.selectedMover = f
	local combat = InCombatLockdown()
	for _, m in ipairs(self.movers) do
		local on = (m == f) and not combat and not self.db.locked
		if not combat then m:SetPropagateKeyboardInput(true) end
		m:EnableKeyboard(on)
		UpdateMoverLabel(m)
	end
end

-- Combat starting: release the keyboard on every box (PLAYER_REGEN_DISABLED comes just before
-- the lockdown, so propagation can still be set). Afterwards the selected box gets it back.
local combatWatch = CreateFrame("Frame")
combatWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatch:SetScript("OnEvent", function(_, event)
	if not TH.movers then return end
	if event == "PLAYER_REGEN_DISABLED" then
		for _, m in ipairs(TH.movers) do
			m:SetPropagateKeyboardInput(true)
			m:EnableKeyboard(false)
		end
	elseif TH.selectedMover and not TH.db.locked then
		TH:SelectMover(TH.selectedMover)
	end
end)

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
		TH:PositionChanged(self)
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
				TH:ResetPosition(self.cfgKey)
			else -- right-click: center horizontally
				TH:SetPosition(self.cfgKey, 0, nil)
			end
		end
	end)
	-- Arrow keys move the selected box (Shift = 10 px). Other keys pass through to the game.
	f:SetScript("OnKeyDown", function(self, k)
		if InCombatLockdown() then return end -- keyboard is off in combat; this is a safety net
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
	TH.moverByKey = TH.moverByKey or {}
	TH.moverByKey[f.cfgKey] = f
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
	local size = GridSize()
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
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.spark = b:CreateTexture(nil, "OVERLAY")
	b.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	b.spark:SetBlendMode("ADD")
	b.time = b:CreateFontString(nil, "OVERLAY")
	b.tag = b:CreateFontString(nil, "OVERLAY")
	b.tag:SetTextColor(0.75, 0.75, 0.75)
	b.name = b:CreateFontString(nil, "OVERLAY")
	b.name:SetWordWrap(false)
	-- Border: four edges around bar + icon, created now so nothing is made mid-combat.
	b.edges = {}
	for i = 1, 4 do b.edges[i] = b:CreateTexture(nil, "BORDER") end
	b:Hide()
	return b
end

-- Lay out one bar from the group's settings (cfg) and resolved style (st).
local function StyleBar(b, cfg, st, tex)
	local h = cfg.height
	local icon = st.showIcon
	local iconRight = icon and st.iconSide == "right"
	b:SetSize(icon and cfg.width - h or cfg.width, h)
	b:SetStatusBarTexture(tex)
	b.bg:SetColorTexture(unpack(st.bgColor))

	b.icon:ClearAllPoints()
	b.icon:SetSize(h, h)
	if iconRight then b.icon:SetPoint("LEFT", b, "RIGHT") else b.icon:SetPoint("RIGHT", b, "LEFT") end
	b.showIcon = icon

	local bar = b:GetStatusBarTexture()
	b.spark:ClearAllPoints()
	b.spark:SetSize(math.max(h * 0.6, 8), h * 2.2)
	if bar then b.spark:SetPoint("CENTER", bar, "RIGHT") end
	b.showSpark = st.spark

	TH:ApplyFont(b.name, st, cfg.fontSize)
	TH:ApplyFont(b.time, st, cfg.timeSize or cfg.fontSize)
	TH:ApplyFont(b.tag, st, math.max(cfg.fontSize - 3, 7))
	b.time:ClearAllPoints()
	b.time:SetPoint("RIGHT", -4 + (cfg.timeX or 0), cfg.timeY or 0)
	b.time:SetShown(cfg.showTime ~= false)
	b.tag:ClearAllPoints()
	if cfg.showTime ~= false then b.tag:SetPoint("RIGHT", b.time, "LEFT", -6, 0)
	else b.tag:SetPoint("RIGHT", -4, 0) end
	b.name:ClearAllPoints()
	b.name:SetPoint("LEFT", 4 + (cfg.nameX or 0), cfg.nameY or 0)
	-- Both name anchors use the name's own Y (the tag sits at the time text's Y, or 0).
	local tagY = cfg.showTime ~= false and (cfg.timeY or 0) or 0
	b.name:SetPoint("RIGHT", b.tag, "LEFT", -4, (cfg.nameY or 0) - tagY)
	b.name:SetJustifyH(cfg.nameJustify or "LEFT")

	-- Border around the whole row (bar plus icon)
	local n = st.border or 0
	local left = (icon and not iconRight) and b.icon or b
	local right = iconRight and b.icon or b
	local e = b.edges
	for i = 1, 4 do
		e[i]:ClearAllPoints()
		e[i]:SetColorTexture(unpack(st.borderColor))
		e[i]:SetShown(n > 0)
	end
	if n > 0 then
		e[1]:SetPoint("BOTTOMLEFT", left, "TOPLEFT", -n, 0); e[1]:SetPoint("BOTTOMRIGHT", right, "TOPRIGHT", n, 0); e[1]:SetHeight(n)
		e[2]:SetPoint("TOPLEFT", left, "BOTTOMLEFT", -n, 0); e[2]:SetPoint("TOPRIGHT", right, "BOTTOMRIGHT", n, 0); e[2]:SetHeight(n)
		e[3]:SetPoint("TOPRIGHT", left, "TOPLEFT"); e[3]:SetPoint("BOTTOMRIGHT", left, "BOTTOMLEFT"); e[3]:SetWidth(n)
		e[4]:SetPoint("TOPLEFT", right, "TOPRIGHT"); e[4]:SetPoint("BOTTOMLEFT", right, "BOTTOMRIGHT"); e[4]:SetWidth(n)
	end
end

local function StyleGroup(g)
	local cfg = g.cfg
	local st = TH:Style(g.key)
	g.style = st
	local tex = TH:Texture(st.texture)
	g.anchor:SetSize(cfg.width, cfg.height)
	local iconRight = st.showIcon and st.iconSide == "right"
	for i, b in ipairs(g.bars) do
		StyleBar(b, cfg, st, tex)
		b.version = nil
		b:ClearAllPoints()
		local off = (i - 1) * (cfg.height + cfg.spacing)
		-- The bar sits on the side away from the icon, so bar + icon fill the group's width.
		local side = iconRight and "LEFT" or "RIGHT"
		if cfg.growUp then
			b:SetPoint("BOTTOM" .. side, g.anchor, "TOP" .. side, 0, off)
		else
			b:SetPoint("TOP" .. side, g.anchor, "BOTTOM" .. side, 0, -off)
		end
	end
end

local sorted = {}
local function ByRemaining(a, b) return a._rem < b._rem end

local function RefreshGroup(g, entries, now, accept, owners)
	local cfg, st = g.cfg, g.style
	local colors = TH.db.style.colors
	local fill = st.fill == "fill"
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
				if b.showIcon then SafeSetTexture(b.icon, e.icon) else b.icon:Hide() end
				b.tag:SetText(SourceTag(e.srcSet, cfg.showTags))
			end
			local rem = e._rem
			local max = e.duration and e.duration > 0 and e.duration or math.max(rem, 1)
			local left = rem > 0 and rem or 0
			local value = fill and math.max(max - left, 0) or left
			b:SetMinMaxValues(0, max)
			b:SetValue(value)
			b.spark:SetShown(b.showSpark and value > 0 and value < max)
			b.time:SetText(e.paused and "||" or FormatTime(rem))
			local c = (cfg.emphasize > 0 and rem <= cfg.emphasize and not e.paused) and colors.urgent
				or colors[e.category] or colors.boss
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
				if wc.showIcon then SafeSetTexture(w.icon, d.icon) else w.icon:Hide() end
				-- Center text plus icon together; without an icon the text alone is centered.
				w.text:SetPoint("CENTER", w.icon:IsShown() and (wc.fontSize + 10) / 2 or 0, 0)
				w.tag:SetText(SourceTag(d.srcSet, wc.showTags))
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
			if cc.showIcon then SafeSetTexture(cd.icon, best.icon) else cd.icon:Hide() end
			cd.name:SetText(cc.showName and TH.Has(best.text) and best.text or "")
		end
		cd.num:SetText(ceil(best._cd))
		local colors = db.style.colors
		local c = best.category == "assign" and colors.assign or colors.urgent
		cd.num:SetTextColor(math.min(c[1] + 0.1, 1), math.min(c[2] + 0.1, 1), math.min(c[3] + 0.1, 1))
		cd:Show()
	else
		cd.entry = nil
		cd:Hide()
	end
end

-- Called when settings change
function TH:ApplySettings()
	local db = self.db
	for _, m in ipairs(self.movers) do
		m:SetScale(db.scale)
		PlaceMover(m)
	end
	for _, g in pairs(self.groups) do StyleGroup(g) end

	local ws = self:Style("warn")
	self.warnAnchor:SetSize(300, db.warn.fontSize + 8)
	for i, w in ipairs(self.warnFrames) do
		w:SetSize(600, db.warn.fontSize + 8)
		self:ApplyFont(w.text, ws, db.warn.fontSize)
		self:ApplyFont(w.tag, ws, 9)
		w.icon:SetSize(db.warn.fontSize + 4, db.warn.fontSize + 4)
		w.version = nil
		w:ClearAllPoints()
		w:SetPoint("TOP", self.warnAnchor, "BOTTOM", 0, -(i - 1) * (db.warn.fontSize + 10))
	end

	local cc = db.countdown
	self.cdAnchor:SetSize(cc.fontSize * 2.5, cc.fontSize + 4)
	local cs = self:Style("countdown")
	self:ApplyFont(self.countdown.num, cs, cc.fontSize)
	self:ApplyFont(self.countdown.name, cs, cc.nameSize or 15)
	self.countdown.icon:SetSize(cc.fontSize, cc.fontSize)
	self.countdown.version = nil

	self:ApplyPriority()
	self:SetLocked(db.locked)
	if self.ApplyBlizzard then self:ApplyBlizzard() end
	self.dirty = true
end

-- Re-apply soon (fonts/textures that LibSharedMedia registers after we styled everything).
function TH:ApplySettingsSoon()
	if self.applyPending or not self.movers then return end
	self.applyPending = true
	C_Timer.After(0.2, function()
		self.applyPending = false
		self:ApplySettings()
	end)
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
	local function NewGroup(key, anchor, cfg, enabled)
		local g = { key = key, anchor = anchor, cfg = cfg, bars = {}, enabled = enabled }
		for i = 1, MAX_POOL do g.bars[i] = CreateBar(anchor) end
		return g
	end
	self.groups.bars = NewGroup("bars", barsAnchor, db.bars)
	self.groups.emph = NewGroup("emph", emphAnchor, db.emph, function() return db.emph.enabled end)
	self.groups.casts = NewGroup("casts", castAnchor, db.casts, function() return db.casts.enabled end)
	self.warnFrames = {}
	for i = 1, 8 do self.warnFrames[i] = CreateWarning(self.warnAnchor) end
	self.countdown = CreateCountdown(self.cdAnchor)
	self:ApplySettings()
	for _, m in ipairs(self.movers) do
		if m.cfg.point[1] ~= "CENTER" or m.cfg.point[2] ~= "CENTER" then Normalize(m, false) end
	end

	local acc = 0
	barsAnchor:HookScript("OnUpdate", function(_, elapsed) -- hook: the box's own OnUpdate shows drag coordinates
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
