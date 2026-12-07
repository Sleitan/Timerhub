-- TimerHub: Core
-- Felles datamodell. Hver kilde (bigwigs/exboss/nsrt) sender inn "handles";
-- like timere slås sammen til én "entry" som vises som én bar.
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
	font = "Friz Quadrata TT",     -- navn i LibSharedMedia
	texture = "Blizzard",          -- navn i LibSharedMedia
	mergeWindow = 2.5,             -- hvor tett i tid like timere må være
	snap = true, gridSize = 16, showGrid = true,  -- plassering
	onePerAbility = true,     -- vis bare én addons timer når flere har samme evne
	preferSource = "bigwigs", -- hvilken addon som vinner (bigwigs/exboss)
	respectBW = true,         -- skjul evner du har slått av i BigWigs, også fra andre addons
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
	warn = {
		point = { "CENTER", "CENTER", 0, 180 },
		fontSize = 22, duration = 3, merge = 2, max = 4, blizzard = true,
	},
	countdown = {
		enabled = true,
		point = { "CENTER", "CENTER", 0, 90 },
		threshold = 5, fontSize = 44, showName = true, includeAssign = true,
	},
	-- Skjul originalvisningen (data og lyd fortsetter å komme).
	hide = {
		bwBars = false, bwMessages = false, bwCountdown = false,
		exBars = false, exText = false, exCountdown = false, exCasts = false,
		nsFrames = false,
		blizzTimeline = false, blizzWarnings = false,
	},
}

-- Kildeprioritet: høyest vinner når tekst/ikon/tid skal velges for en sammenslått timer.
TH.priority = { bigwigs = 3, exboss = 2, nsrt = 1, blizzard = 0 }
TH.tags = { bigwigs = "BW", exboss = "EX", nsrt = "NS", blizzard = "BL" }

-- Secret values kan vises (SetText/SetTexture), men ikke sammenlignes eller regnes på.
-- type() er trygt å kalle på secret values, så vi bruker det i stedet for == nil.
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

-- Finn en eksisterende entry som er "den samme" timeren.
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

-- Velg visningsfelter fra kilden med høyest prioritet.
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

-- Fjern alle handles fra en kilde (valgfritt filtrert).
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

-- Rydd bort utløpte timere (i tilfelle en kilde ikke sendte stopp).
function TH:Prune(now)
	for i = #self.entries, 1, -1 do
		local e = self.entries[i]
		if not e.paused and e.expires and e.expires < now - 0.5 then RemoveEntry(self, e) end
	end
end

------------------------------------------------------------------------
-- Varsler (sentrert tekst)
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
-- Duplikater og respekt for innstillinger i kildeaddonene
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

-- Har du slått av dette flagget (BAR/MESSAGE) for evnen i den aktive BigWigs-modulen?
function TH:BWDisabledSpell(sid, flag)
	local m = self.bwModule
	if not (m and sid and self.db.respectBW) then return false end
	local ok, toggles = pcall(m.GetOption, m, sid)
	if not ok or toggles == nil then return false end -- BigWigs kjenner ikke evnen
	local ok2, on = pcall(m.CheckOption, m, sid, flag)
	return ok2 and not on
end

-- Hvem "eier" hver evne akkurat nå (høyeste kildeprioritet blant aktive timere)?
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
			if k == "point" and #dst[k] == 4 then -- behold lagret posisjon
			else TH.MergeDefaults(v, dst[k]) end
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

-- Hjelper for å legge seg "foran" en funksjon i en annen addon.
-- fn(orig, ...) bestemmer selv om originalen kalles. Alle wraps registreres,
-- så de kan sjekkes (/th debug) og legges på igjen hvis noe har byttet dem ut.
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

-- Teller skjulte kall (brukes av kildene)
function TH.Hidden(label)
	local s = TH.stats[label]
	if s then s.hidden = s.hidden + 1 end
end

-- Legg wrappen på igjen hvis en addon har erstattet funksjonen etter oss.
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
