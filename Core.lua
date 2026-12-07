-- TimerHub: Core
-- Shared data model. Each source (bigwigs/exboss/nsrt) submits "handles";
-- identical timers are merged into one "entry" that is shown as one bar.
local _, ns = ...
local TH = {}
ns.TH = TH
_G.TimerHub = TH

local GetTime, ipairs, pairs, type, tonumber, tremove = GetTime, ipairs, pairs, type, tonumber, table.remove
local issecretvalue = issecretvalue or function() return false end

TH.DB_VERSION = 2
TH.defaults = {
	version = 2,
	locked = true,
	scale = 1,
	font = "Friz Quadrata TT",     -- name in LibSharedMedia
	texture = "Blizzard",          -- name in LibSharedMedia
	mergeWindow = 2.5,             -- how close in time identical timers must be
	snap = true, gridSize = 16, showGrid = true,  -- positioning
	onePerAbility = true,     -- show only one addon's timer when several have the same ability
	preferSource = "bigwigs", -- which addon wins (bigwigs/exboss)
	respectBW = true,         -- hide abilities you disabled in BigWigs, from other addons too
	bars = {
		point = { "CENTER", "CENTER", 320, 60 },
		width = 240, height = 20, spacing = 2, max = 8, growUp = false,
		fontSize = 12, emphasize = 5, showTags = true,
	},
	casts = {
		enabled = true,
		point = { "CENTER", "CENTER", 0, -140 },
		width = 220, height = 18, spacing = 2, max = 4, growUp = false,
		fontSize = 11, emphasize = 0, showTags = false,
	},
	-- Timers move here from "bars" when they have <= threshold seconds left (like BigWigs' emphasized bars).
	emph = {
		enabled = true, threshold = 10,
		point = { "CENTER", "CENTER", 0, 30 },
		width = 300, height = 26, spacing = 3, max = 5, growUp = false,
		fontSize = 16, emphasize = 5, showTags = true,
	},
	warn = {
		point = { "CENTER", "CENTER", 0, 180 },
		fontSize = 22, duration = 3, merge = 2, max = 4, blizzard = true,
	},
	countdown = {
		enabled = true,
		point = { "CENTER", "CENTER", 0, 90 },
		threshold = 5, fontSize = 44, showName = true, includeAssign = true,
	},
	-- Hide the original display (data and sound keep coming).
	hide = {
		bwBars = false, bwMessages = false, bwCountdown = false,
		exBars = false, exText = false, exCountdown = false, exCasts = false,
		nsFrames = false,
		blizzTimeline = false, blizzWarnings = false,
	},
}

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
