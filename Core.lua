-- TimerHub: Core
-- Shared data model. Each source (bigwigs/exboss/nsrt) submits "handles";
-- identical timers are merged into one "entry" that is shown as one bar.
local _, ns = ...
local TH = {}
ns.TH = TH
_G.TimerHub = TH

local GetTime, ipairs, pairs, type, tonumber, tremove = GetTime, ipairs, pairs, type, tonumber, table.remove
local issecretvalue = issecretvalue or function() return false end

TH.DB_VERSION = 3
-- Bar groups share these text/layout keys: fontSize is the name text, timeSize the time text.
local function BarGroup(t)
	t.style = { override = false }
	t.nameX, t.nameY, t.nameJustify = 0, 0, "LEFT"
	t.showTime, t.timeX, t.timeY = true, 0, 0
	t.timeSize = t.timeSize or t.fontSize
	return t
end
TH.defaults = {
	version = 3,
	locked = true,
	scale = 1,
	mergeWindow = 2.5,             -- how close in time identical timers must be
	snap = true, gridSize = 16, showGrid = true,  -- positioning
	onePerAbility = true,     -- show only one addon's timer when several have the same ability
	preferSource = "bigwigs", -- which addon wins (bigwigs/exboss)
	respectBW = true,         -- hide abilities you disabled in BigWigs, from other addons too
	cvarOwned = {},           -- Blizzard CVars TimerHub turned off (so it can turn them back on)
	-- Shared look. Each area can override these in its own "style" table (see TH:Style).
	style = {
		font = "Friz Quadrata TT",     -- name in LibSharedMedia
		outline = "outline",           -- none / outline / thick / mono
		shadow = false,
		texture = "Blizzard",          -- name in LibSharedMedia
		bgColor = { 0, 0, 0, 0.55 },
		border = 0, borderColor = { 0, 0, 0, 1 },
		showIcon = true, iconSide = "left",
		spark = false,
		fill = "drain",                -- drain: the bar empties; fill: it fills up
		colors = {
			boss   = { 0.20, 0.55, 0.90 },
			assign = { 0.62, 0.38, 0.92 },
			cast   = { 0.95, 0.60, 0.15 },
			urgent = { 0.90, 0.22, 0.20 },
		},
	},
	bars = BarGroup({
		point = { "CENTER", "CENTER", 320, 60 },
		width = 240, height = 20, spacing = 2, max = 8, growUp = false,
		fontSize = 12, emphasize = 5, showTags = true,
	}),
	casts = BarGroup({
		enabled = true,
		point = { "CENTER", "CENTER", 0, -140 },
		width = 220, height = 18, spacing = 2, max = 4, growUp = false,
		fontSize = 11, emphasize = 0, showTags = false,
	}),
	-- Timers move here from "bars" when they have <= threshold seconds left (like BigWigs' emphasized bars).
	emph = BarGroup({
		enabled = true, threshold = 10,
		point = { "CENTER", "CENTER", 0, 30 },
		width = 300, height = 26, spacing = 3, max = 5, growUp = false,
		fontSize = 16, emphasize = 5, showTags = true,
	}),
	warn = {
		point = { "CENTER", "CENTER", 0, 180 },
		fontSize = 22, duration = 3, merge = 2, max = 4, blizzard = true,
		showTags = true, showIcon = true,
		style = { override = false },
	},
	countdown = {
		enabled = true,
		point = { "CENTER", "CENTER", 0, 90 },
		threshold = 5, fontSize = 44, showName = true, nameSize = 15, showIcon = true, includeAssign = true,
		style = { override = false },
	},
	-- Hide the original display (data and sound keep coming).
	hide = {
		bwBars = false, bwMessages = false, bwCountdown = false,
		exBars = false, exText = false, exCountdown = false, exCasts = false,
		nsFrames = false,
		blizzTimeline = false, blizzWarnings = false,
	},
}

-- Style keys an area can override. Text areas (warnings, countdown) only use the font ones.
TH.TEXT_STYLE_KEYS = { "font", "outline", "shadow" }
TH.STYLE_KEYS = { "font", "outline", "shadow", "texture", "bgColor", "border", "borderColor",
	"showIcon", "iconSide", "spark", "fill" }

local function Copy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = Copy(x) end
	return t
end
TH.Copy = Copy

-- The look of one area: its own value when it overrides the style, otherwise the shared one.
function TH:Style(key)
	local shared, cfg = self.db.style, self.db[key]
	local own = cfg and cfg.style
	local out = {}
	for _, k in ipairs(self.STYLE_KEYS) do
		local v
		if own and own.override then v = own[k] end
		if v == nil then v = shared[k] end
		out[k] = v
	end
	out.colors = shared.colors
	return out
end

-- Turn an area's override on or off. Turning it on fills fields the area has never set from the
-- shared values; values it had before (from an earlier time it was on) come back as they were.
function TH:SetStyleOverride(key, on)
	local own = self.db[key].style
	own.override = on and true or false
	if on then
		for _, k in ipairs(self.STYLE_KEYS) do
			if own[k] == nil then own[k] = Copy(self.db.style[k]) end
		end
	end
end

-- Upgrade saved settings from older versions. Returns the table to use.
function TH.Migrate(db)
	if type(db) ~= "table" or type(db.version) ~= "number" or db.version < 2 then return {} end
	if db.version == 2 then
		db.style = type(db.style) == "table" and db.style or {}
		if db.font ~= nil then db.style.font = db.font end
		if db.texture ~= nil then db.style.texture = db.texture end
		db.font, db.texture = nil, nil
		for _, k in ipairs({ "bars", "emph", "casts" }) do
			local t = db[k]
			if type(t) == "table" and t.fontSize and t.timeSize == nil then t.timeSize = t.fontSize end
		end
		-- 0.5 did not remember which CVars it turned off; if a hide option is on, it was us.
		db.cvarOwned = {}
		local hide = type(db.hide) == "table" and db.hide or {}
		if hide.blizzTimeline then db.cvarOwned.encounterTimelineEnabled = true end
		if hide.blizzWarnings then db.cvarOwned.encounterWarningsEnabled = true end
		-- 0.5 sized the countdown name from the number size, and warning tags followed Timers.
		local cd = type(db.countdown) == "table" and db.countdown
		if cd and type(cd.fontSize) == "number" and cd.nameSize == nil then
			cd.nameSize = math.max(math.floor(cd.fontSize * 0.35), 10)
		end
		local bars, warn = type(db.bars) == "table" and db.bars, type(db.warn) == "table" and db.warn
		if bars and bars.showTags ~= nil then
			if not warn then warn = {}; db.warn = warn end
			if warn.showTags == nil then warn.showTags = bars.showTags end
		end
	end
	-- A save from a newer TimerHub keeps its version, so that version's own steps still run later.
	if db.version < TH.DB_VERSION then db.version = TH.DB_VERSION end
	return db
end

-- Source priority: highest wins when text/icon/time are picked for a merged timer.
TH.priority = { bigwigs = 3, exboss = 2, nsrt = 1, blizzard = 0 }
TH.tags = { bigwigs = "BW", exboss = "EX", nsrt = "NS", blizzard = "BL" }

-- Secret values can be displayed (SetText/SetTexture), but not compared or used in arithmetic.
-- type() is safe to call on secret values, so we use it instead of == nil.
local function Has(v) return type(v) ~= "nil" end
TH.Has = Has
function TH.IsSecret(v) return Has(v) and issecretvalue(v) or false end
function TH.Plain(v)
	if not Has(v) or issecretvalue(v) then return nil end
	return v
end
local Plain = TH.Plain
local function PlainNumber(v)
	v = Plain(v)
	if type(v) == "number" then return v end
	if type(v) == "string" then return tonumber(v) end
end
TH.PlainNumber = PlainNumber

TH.entries = {}
TH.handles = { bigwigs = {}, exboss = {}, nsrt = {}, blizzard = {} }

local function KeyText(text)
	text = Plain(text)
	if type(text) == "string" and text ~= "" then return text:lower() end
end

-- Find an existing entry that is "the same" timer.
function TH:FindMatch(d)
	if d.eventId then
		for _, e in ipairs(self.entries) do
			if e.eventIds[d.eventId] then return e end
		end
	end
	if not d.expires then return end
	local w = self.db.mergeWindow
	local sid, txt = d.spellId, d.keyText
	if not (sid or txt) then return end
	for _, e in ipairs(self.entries) do
		if e.category == d.category and e.expires and not e.paused
			and math.abs(e.expires - d.expires) <= w then
			if sid and e.spellIds[sid] then return e end
			if txt and e.keyTexts[txt] then return e end
		end
	end
end

-- Pick display fields from the highest-priority source.
function TH:Resolve(e)
	local best, bestP
	e.eventIds, e.spellIds, e.keyTexts, e.srcSet = {}, {}, {}, {}
	e.text, e.icon = nil, nil
	local textP, iconP = -1, -1
	for _, d in pairs(e.data) do
		local p = self.priority[d.source] or 0
		e.srcSet[d.source] = true
		if d.eventId then e.eventIds[d.eventId] = true end
		if d.spellId then e.spellIds[d.spellId] = true end
		if d.keyText then e.keyTexts[d.keyText] = true end
		if Has(d.text) and p > textP then e.text, textP = d.text, p end
		if Has(d.icon) and p > iconP then e.icon, iconP = d.icon, p end
		if d.expires and (not bestP or p > bestP) then best, bestP = d, p end
	end
	if best then
		e.expires = best.expires
		e.paused, e.pausedRemaining = best.paused, best.pausedRemaining
		if best.duration and best.duration > (e.duration or 0) then e.duration = best.duration end
	end
	e.version = (e.version or 0) + 1
	self.dirty = true
end

-- d: { eventId, spellId, text, icon, expires, duration, category, paused, pausedRemaining }
function TH:Upsert(source, handle, d)
	if handle == nil then return end
	d.source = source
	d.category = d.category or "boss"
	d.eventId = PlainNumber(d.eventId)
	d.spellId = PlainNumber(d.spellId)
	d.keyText = KeyText(d.text)
	if Plain(d.text) == "" then d.text = nil end
	local now = GetTime()
	if d.expires and not d.duration then d.duration = math.max(d.expires - now, 0.1) end

	local key = source .. "\001" .. tostring(handle)
	local e = self.handles[source][handle]
	if not e then
		e = self:FindMatch(d)
		if not e then
			e = { data = {}, category = d.category, duration = d.duration }
			self.entries[#self.entries + 1] = e
		end
		self.handles[source][handle] = e
	end
	e.data[key] = d
	self:Resolve(e)
	return e
end

local function RemoveEntry(self, e)
	for i, x in ipairs(self.entries) do
		if x == e then tremove(self.entries, i) break end
	end
	for _, list in pairs(self.handles) do
		for h, x in pairs(list) do if x == e then list[h] = nil end end
	end
	self.dirty = true
end

function TH:Remove(source, handle)
	local e = handle ~= nil and self.handles[source][handle]
	if not e then return end
	self.handles[source][handle] = nil
	e.data[source .. "\001" .. tostring(handle)] = nil
	if next(e.data) then self:Resolve(e) else RemoveEntry(self, e) end
end

-- Remove all handles from a source (optionally filtered).
function TH:RemoveWhere(source, filter)
	local list = {}
	for h in pairs(self.handles[source]) do
		if not filter or filter(h) then list[#list + 1] = h end
	end
	for _, h in ipairs(list) do self:Remove(source, h) end
end

function TH:Clear()
	wipe(self.entries)
	for _, l in pairs(self.handles) do wipe(l) end
	self.dirty = true
end

function TH:Remaining(e, now)
	if e.paused then return e.pausedRemaining or 0 end
	return (e.expires or now) - now
end

-- Clean up expired timers (in case a source never sent a stop).
function TH:Prune(now)
	for i = #self.entries, 1, -1 do
		local e = self.entries[i]
		if not e.paused and e.expires and e.expires < now - 0.5 then RemoveEntry(self, e) end
	end
end

------------------------------------------------------------------------
-- Warnings (centered text)
------------------------------------------------------------------------
TH.warnings = {}

-- d: { text, spellId, icon, color, emphasized }
function TH:AddWarning(source, d)
	local now = GetTime()
	local sid, txt = PlainNumber(d.spellId), KeyText(d.text)
	if source ~= "bigwigs" and sid and self:BWDisabledSpell(sid, "MESSAGE") then return end
	for _, w in ipairs(self.warnings) do
		if now - w.time <= self.db.warn.merge and ((sid and w.spellId == sid) or (txt and w.keyText == txt)) then
			w.srcSet[source] = true
			w.version = w.version + 1
			if (self.priority[source] or 0) > w.prio then
				w.text, w.prio = d.text, self.priority[source] or 0
				if Has(d.icon) then w.icon = d.icon end
				if d.color then w.color = d.color end
			end
			self.dirty = true
			return
		end
	end
	table.insert(self.warnings, 1, {
		time = now, text = d.text, icon = d.icon, color = d.color, spellId = sid, keyText = txt,
		prio = self.priority[source] or 0, srcSet = { [source] = true }, version = 1,
	})
	while #self.warnings > self.db.warn.max do tremove(self.warnings) end
	self.dirty = true
end

function TH:PruneWarnings(now)
	for i = #self.warnings, 1, -1 do
		if now - self.warnings[i].time > self.db.warn.duration + 0.5 then tremove(self.warnings, i); self.dirty = true end
	end
end

------------------------------------------------------------------------
-- Duplicates and respecting the source addons' settings
------------------------------------------------------------------------
function TH:ApplyPriority()
	if self.db.preferSource == "exboss" then
		self.priority.exboss, self.priority.bigwigs = 3, 2
	else
		self.priority.bigwigs, self.priority.exboss = 3, 2
	end
	for _, e in ipairs(self.entries) do self:Resolve(e) end
end

local function BestPrio(e)
	local b = -1
	for src in pairs(e.srcSet) do
		local p = TH.priority[src] or 0
		if p > b then b = p end
	end
	return b
end

-- Have you disabled this flag (BAR/MESSAGE) for the ability in the active BigWigs module?
function TH:BWDisabledSpell(sid, flag)
	local m = self.bwModule
	if not (m and sid and self.db.respectBW) then return false end
	local ok, toggles = pcall(m.GetOption, m, sid)
	if not ok or toggles == nil then return false end -- BigWigs does not know the ability
	local ok2, on = pcall(m.CheckOption, m, sid, flag)
	return ok2 and not on
end

-- Who "owns" each ability right now (highest source priority among active timers)?
function TH:BuildOwners()
	local ev, sp = {}, {}
	for _, e in ipairs(self.entries) do
		if e.category == "boss" then
			local p = BestPrio(e)
			for id in pairs(e.eventIds) do if p > (ev[id] or -1) then ev[id] = p end end
			for id in pairs(e.spellIds) do if p > (sp[id] or -1) then sp[id] = p end end
		end
	end
	return { ev = ev, sp = sp }
end

function TH:IsHidden(e, owners)
	if e.category ~= "boss" and e.category ~= "cd" then return false end
	if not e.srcSet.bigwigs then
		for id in pairs(e.spellIds) do
			if self:BWDisabledSpell(id, "BAR") then return true end
		end
	end
	if self.db.onePerAbility and owners then
		local p = BestPrio(e)
		for id in pairs(e.eventIds) do if (owners.ev[id] or -1) > p then return true end end
		for id in pairs(e.spellIds) do if (owners.sp[id] or -1) > p then return true end end
	end
	return false
end

function TH.MergeDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" or k == "point" and #dst[k] ~= 4 then dst[k] = {} end
			if k == "point" and #dst[k] == 4 then -- keep saved position
			else TH.MergeDefaults(v, dst[k]) end
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

-- Put the defaults back IN PLACE, so tables other code holds (positions, area configs) stay valid.
-- Keys that are not in the defaults are removed. skip: keys to leave alone.
function TH.ResetTable(dst, def, skip)
	for k in pairs(dst) do
		if def[k] == nil and not (skip and skip[k]) then dst[k] = nil end
	end
	for k, v in pairs(def) do
		if not (skip and skip[k]) then
			if type(v) == "table" then
				if type(dst[k]) ~= "table" then dst[k] = {} end
				TH.ResetTable(dst[k], v)
			else
				dst[k] = v
			end
		end
	end
	return dst
end

-- Reset one area ("bars", "warn", ...) or, with no key, everything.
function TH:ResetSettings(key, keepPosition)
	if key then
		TH.ResetTable(self.db[key], self.defaults[key], keepPosition and { point = true } or nil)
	else
		TH.ResetTable(self.db, self.defaults, { cvarOwned = true })
	end
	if self.ApplySettings then self:ApplySettings() end
end

-- Helper to place ourselves "in front of" a function in another addon.
-- fn(orig, ...) decides itself whether the original is called. All wraps are registered
-- so they can be checked (/th debug) and reapplied if something has replaced them.
TH.wraps = {}
TH.stats = {}
function TH.Wrap(tbl, name, fn, label)
	local orig = type(tbl) == "table" and tbl[name]
	if type(orig) ~= "function" then return false end
	label = label or name
	local stat = TH.stats[label] or { calls = 0, hidden = 0 }
	TH.stats[label] = stat
	local w = { tbl = tbl, name = name, label = label, stat = stat }
	w.orig = orig
	w.func = function(...)
		stat.calls = stat.calls + 1
		return fn(w.orig, ...)
	end
	tbl[name] = w.func
	TH.wraps[#TH.wraps + 1] = w
	return true
end

-- Counts hidden calls (used by the sources)
function TH.Hidden(label)
	local s = TH.stats[label]
	if s then s.hidden = s.hidden + 1 end
end

-- Reapply the wrap if an addon has replaced the function after us.
function TH:CheckWraps()
	local fixed = 0
	for _, w in ipairs(self.wraps) do
		local cur = w.tbl[w.name]
		if cur ~= w.func and type(cur) == "function" then
			w.orig = cur
			w.tbl[w.name] = w.func
			fixed = fixed + 1
		end
	end
	return fixed
end

function TH:Print(...)
	print("|cff4fc3f7TimerHub|r:", ...)
end
