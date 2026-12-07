-- TimerHub: EXBoss-kilde
-- EXBoss har ingen generell hendelse for timere/varsler, så vi legger oss foran
-- visningsfunksjonene: vi leser dataene, og kaller originalen bare hvis den ikke
-- skal skjules. Stemmer spilles fra EXBoss sin egen motor og påvirkes ikke.
local _, ns = ...
local TH = ns.TH
local Plain, PlainNumber, Has, Wrap = TH.Plain, TH.PlainNumber, TH.Has, TH.Wrap
local GetTime = GetTime

local function SpellIcon(id)
	id = PlainNumber(id)
	return id and C_Spell and C_Spell.GetSpellTexture(id) or nil
end

local function FromTimer(t)
	local now = GetTime()
	local cast = PlainNumber(t.castTime)
	local dur = PlainNumber(t.timerBarDuration) or PlainNumber(t.duration)
	if not cast and dur then cast = now + dur end
	-- Blizzards timeline-ID (samme som BigWigs bruker) ligger i ett av disse feltene.
	local ev = PlainNumber(t.fixedAITimelineEventID) or PlainNumber(t.timelineEventID)
	if not ev and (Plain(t.timelineManaged) == true or Plain(t.source) == "blizzard") then
		ev = PlainNumber(t.eventID)
	end
	local name = t.timerBarName
	if Plain(name) == "" then name = nil end
	return {
		eventId = ev,
		spellId = t.spellID,
		text = Has(name) and name or t.displayName,
		icon = Has(t.iconFileID) and t.iconFileID or SpellIcon(t.spellID),
		expires = cast,
		duration = dur,
	}
end

local function HookTimeline(TB, label)
	Wrap(TB, "AddTimer", function(orig, self, t)
		if type(t) == "table" and t.id ~= nil then TH:Upsert("exboss", t.id, FromTimer(t)) end
		if TH.db.hide.exBars then TH.Hidden(label) return end
		return orig(self, t)
	end, label)
	Wrap(TB, "RefreshTimer", function(orig, self, t)
		if type(t) == "table" and TH.handles.exboss[t.id] then TH:Upsert("exboss", t.id, FromTimer(t)) end
		return orig(self, t)
	end, label .. " (refresh)")
	Wrap(TB, "OnCast", function(orig, self, t)
		if type(t) == "table" then TH:Remove("exboss", t.id) end
		return orig(self, t)
	end, label .. " (cast)")
	Wrap(TB, "StopExternalTimer", function(orig, self, id)
		TH:Remove("exboss", id)
		return orig(self, id)
	end, label .. " (stopp)")
	Wrap(TB, "ReleaseAll", function(orig, self, ...)
		TH:RemoveWhere("exboss", function(h) return type(h) ~= "string" or not h:find("^cast:") end)
		return orig(self, ...)
	end, label .. " (nullstill)")
end

local castSeq = 0
local function CastHandle(entry)
	local o = entry.owner or entry.key
	if Has(o) and not TH.IsSecret(o) then
		if type(o) == "table" then o = o.key or o.guid or o.unit or o end
		return "cast:" .. tostring(o)
	end
	castSeq = castSeq + 1
	return "cast:anon" .. castSeq
end

local function HookCastDisplay(D, label)
	Wrap(D, "ShowEntry", function(orig, self, entry, forcedRemaining)
		if type(entry) == "table" then
			local now = GetTime()
			local dur = PlainNumber(entry.duration) or 5
			local rem = PlainNumber(forcedRemaining)
			local expires = rem and (now + rem) or PlainNumber(entry.endTime) or PlainNumber(entry.expirationTime) or (now + dur)
			local name = entry.progressDisplayName or entry.displayName or entry.text
			TH:Upsert("exboss", CastHandle(entry), {
				category = "cast",
				spellId = entry.spellID,
				text = name,
				icon = Has(entry.iconFileID) and entry.iconFileID or (Has(entry.icon) and entry.icon) or SpellIcon(entry.spellID),
				expires = expires, duration = dur,
			})
		end
		if TH.db.hide.exCasts then TH.Hidden(label) return nil end
		return orig(self, entry, forcedRemaining)
	end, label)
	Wrap(D, "StopByOwner", function(orig, self, owner, ...)
		if Has(owner) then TH:Remove("exboss", CastHandle({ owner = owner })) end
		return orig(self, owner, ...)
	end, label .. " (stopp)")
end

function TH:InitEXBoss()
	local UI = ExBoss and ExBoss.UI
	if not (UI and UI.TimerBar) or self.exHooked then return end
	self.exHooked = true

	HookTimeline(UI.TimerBar, "EXBoss timerbar")
	if UI.BunBar then HookTimeline(UI.BunBar, "EXBoss bun-bar") end -- EXBoss sin alternative timeline-stil

	-- Sentrert tekst
	Wrap(UI.FlashTextMedium, "Show", function(orig, self, payload, text, duration)
		local p = type(payload) == "table" and payload or {}
		local t = text
		if not Has(t) then t = p.text end
		if Has(t) then
			TH:AddWarning("exboss", { text = t, spellId = p.spellID, icon = p.iconFileID or SpellIcon(p.spellID) })
		end
		if TH.db.hide.exText then TH.Hidden("EXBoss tekst") return end
		return orig(self, payload, text, duration)
	end, "EXBoss tekst")

	-- Nedtelling: brukes bare i TimerHub sin nedtelling ("cd"), aldri som bar.
	-- Da respekteres det om du har slått av baren for evnen i EXBoss.
	local cdSeq = 0
	Wrap(UI.Countdown, "Show", function(orig, self, spec)
		local tid = type(spec) == "table" and Plain(spec.traceTimerID)
		if type(spec) == "table" and not (tid and TH.handles.exboss[tid]) then -- har allerede baren
			local now = GetTime()
			local dur = PlainNumber(spec.duration) or 5
			cdSeq = cdSeq + 1
			TH:Upsert("exboss", "cd:" .. tostring(tid or cdSeq), {
				category = "cd",
				spellId = spec.spellID,
				text = spec.displayName,
				icon = Has(spec.iconFileID) and spec.iconFileID or SpellIcon(spec.spellID),
				expires = PlainNumber(spec.expirationTime) or (now + dur),
				duration = dur,
			})
		end
		if TH.db.hide.exCountdown then TH.Hidden("EXBoss nedtelling") return end
		return orig(self, spec)
	end, "EXBoss nedtelling")

	-- Cast-varsler (ikon, ring og castbar viser samme cast -> én bar hos oss)
	for _, key in ipairs({ "IconAlert", "RingProgress", "CastProgressBar" }) do
		if UI[key] then HookCastDisplay(UI[key], "EXBoss " .. key) end
	end
	return true
end
