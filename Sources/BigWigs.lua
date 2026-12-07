-- TimerHub: BigWigs-kilde
-- Bruker BigWigs sitt offentlige meldingssystem (BigWigsLoader.RegisterMessage),
-- som alltid er lastet selv om BigWigs-kjernen er load-on-demand.
local _, ns = ...
local TH = ns.TH
local Plain, PlainNumber = TH.Plain, TH.PlainNumber
local GetTime = GetTime

local owner = {}  -- egen "modul"-nøkkel hos BigWigs

-- BigWigs sine fargenavn -> RGB
local BW_COLORS = {
	red = { 1, 0.25, 0.25 }, orange = { 1, 0.6, 0.1 }, yellow = { 1, 0.9, 0.2 },
	green = { 0.3, 1, 0.3 }, cyan = { 0.3, 0.9, 1 }, blue = { 0.4, 0.6, 1 },
	purple = { 0.75, 0.45, 1 },
}

-- Boss-moduler sender eventId på plass 9, Timeline-pluginen på plass 8.
-- Handle: modul+tekst når det finnes (det er det StopBar bruker), ellers eventId.
local function Handles(module, text, eventId)
	local mh = module and Plain(text) and ("m:" .. tostring(module) .. ":" .. text) or nil
	local eh = eventId and ("e:" .. eventId) or nil
	return mh, eh
end

local WrapPlugins -- defineres lenger ned

local function StartBar(_, module, key, text, time, icon, _, maxTime, arg8, arg9)
	if not TH.bwPluginsWrapped then WrapPlugins() end
	local eventId = PlainNumber(arg8) or PlainNumber(arg9)
	time = PlainNumber(time)
	if not time then return end
	local mh, eh = Handles(module, text, eventId)
	local handle = mh or eh
	if not handle then return end
	local now = GetTime()
	TH:Upsert("bigwigs", handle, {
		eventId = eventId,
		spellId = PlainNumber(key) or PlainNumber(icon),
		text = text, icon = icon,
		expires = now + time,
		duration = PlainNumber(maxTime) or time,
	})
end

local function StopBar(_, module, text, eventId)
	local mh, eh = Handles(module, text, PlainNumber(eventId))
	if mh then TH:Remove("bigwigs", mh) end
	if eh then TH:Remove("bigwigs", eh) end
end

local function SetPaused(paused)
	return function(_, module, text, eventId)
		local mh, eh = Handles(module, text, PlainNumber(eventId))
		local e = (mh and TH.handles.bigwigs[mh]) or (eh and TH.handles.bigwigs[eh])
		if not e then return end
		local now = GetTime()
		for _, d in pairs(e.data) do
			if d.source == "bigwigs" then
				if paused and not d.paused then
					d.paused, d.pausedRemaining = true, math.max((d.expires or now) - now, 0)
				elseif not paused and d.paused then
					d.paused, d.expires = false, now + (d.pausedRemaining or 0)
				end
			end
		end
		TH:Resolve(e)
	end
end

local function StopModule(_, module)
	if module ~= nil and module == TH.bwModule then TH.bwModule = nil end
	if module == nil then
		TH:RemoveWhere("bigwigs")
		return
	end
	local prefix = "m:" .. tostring(module) .. ":"
	TH:RemoveWhere("bigwigs", function(h) return h:sub(1, #prefix) == prefix end)
end

local function Message(_, _, key, text, color, icon, emphasized)
	if not TH.bwPluginsWrapped and WrapPlugins then WrapPlugins() end
	if not TH.Has(text) then return end
	TH:AddWarning("bigwigs", {
		text = text, icon = icon,
		spellId = PlainNumber(key),
		color = BW_COLORS[Plain(color) or ""],
		emphasized = emphasized,
	})
end

-- Skjul BigWigs sine egne visninger ved å legge oss foran plugin-funksjonene.
-- BigWigs slår opp funksjonen på nytt for hver melding, så dette virker uten å
-- avregistrere noe. Data kommer fortsatt til oss, og lyd/stemmer spilles som før.
-- BigWigs:GetPlugin() gir bare en KOPI med noen få felter, ikke selve plugin-en.
-- Derfor finner vi de ekte plugin-ene/visningene på andre måter:
--   Barer:      BigWigs_BarCreated-meldingen inneholder den ekte bar-plugin-en
--   Nedtelling: den ekte plugin-en ligger som "handler" i BigWigs sine innstillinger
--   Meldinger:  ingen vei til plugin-en, så vi stopper de to tekstrammene den bruker
TH.bw = { bars = false, countdown = false, msgFrames = 0 }

local function FindHandler(tbl, name, seen, depth)
	if type(tbl) ~= "table" or seen[tbl] or depth > 10 then return end
	seen[tbl] = true
	for k, v in pairs(tbl) do
		if k == "handler" then
			if type(v) == "table" and v.moduleName == name then return v end
		elseif type(v) == "table" then
			local r = FindHandler(v, name, seen, depth + 1)
			if r then return r end
		end
	end
end

local function WrapBars(plugin)
	if TH.bw.bars or type(plugin) ~= "table" or plugin.moduleName ~= "Bars" then return end
	if TH.Wrap(plugin, "BigWigs_StartBar", function(orig, ...)
		if TH.db.hide.bwBars then TH.Hidden("BigWigs barer") return end
		return orig(...)
	end, "BigWigs barer") then
		TH.bw.bars = true
	end
end

local function WrapCountdown()
	if TH.bw.countdown or not (BigWigs and BigWigs.GetPluginOptions) then return end
	local ok, opts = pcall(BigWigs.GetPluginOptions, BigWigs)
	if not ok or type(opts) ~= "table" then return end
	local plugin = FindHandler(opts.Countdown, "Countdown", {}, 0)
	if not plugin then return end
	-- Nedtellings-pluginen har et "audioOnly"-flagg: tallene skjules, stemmen beholdes.
	if TH.Wrap(plugin, "BigWigs_StartCountdown", function(orig, self, ev, module, key, text, time, guid, voice, start, audioOnly, audioStart)
		if TH.db.hide.bwCountdown and not audioOnly then audioOnly = true; TH.Hidden("BigWigs nedtelling") end
		return orig(self, ev, module, key, text, time, guid, voice, start, audioOnly, audioStart)
	end, "BigWigs nedtelling") then
		TH.bw.countdown = true
	end
end

-- Meldingsrammene til BigWigs har ingen navn, men et svært spesielt oppsett:
-- 2000x80, strata FULLSCREEN_DIALOG, fast frame level 20 (vanlig) eller 30 (uthevet).
-- Sjekk én ramme. Noen Blizzard-rammer er "forbidden" (butikk, betaling o.l.):
-- dem spør vi aldri om noe annet enn IsForbidden, og alt er pakket i pcall.
local function IsBigWigsMessageFrame(f)
	if f.IsForbidden and f:IsForbidden() then return false end
	if f:GetObjectType() ~= "Frame" or f:GetName() then return false end
	if f:GetFrameStrata() ~= "FULLSCREEN_DIALOG" then return false end
	if math.floor(f:GetWidth() + 0.5) ~= 2000 or math.floor(f:GetHeight() + 0.5) ~= 80 then return false end
	local lvl = f:GetFrameLevel()
	return lvl == 20 or lvl == 30
end

local scanAttempts = 0
local function HookMessageFrames()
	if TH.bw.msgFrames >= 2 or scanAttempts >= 5 then return end -- maks 5 søk per økt
	if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("BigWigs_Plugins")) then return end
	scanAttempts = scanAttempts + 1
	TH.bw.hookedFrames = TH.bw.hookedFrames or {}
	TH.stats["BigWigs meldinger"] = TH.stats["BigWigs meldinger"] or { calls = 0, hidden = 0 }
	local st = TH.stats["BigWigs meldinger"]
	for _, f in ipairs({ UIParent:GetChildren() }) do
		if not TH.bw.hookedFrames[f] then
			local ok, match = pcall(IsBigWigsMessageFrame, f)
			if ok and match then
				TH.bw.hookedFrames[f] = true
				TH.bw.msgFrames = TH.bw.msgFrames + 1
				f:HookScript("OnShow", function(self)
					st.calls = st.calls + 1
					if TH.db.hide.bwMessages then
						st.hidden = st.hidden + 1
						self:Hide()
					end
				end)
			end
		end
	end
end

local function UpdateDone()
	TH.bwPluginsWrapped = TH.bw.bars and TH.bw.countdown and TH.bw.msgFrames >= 2
end

WrapPlugins = function()
	if TH.bwPluginsWrapped or not BigWigs then return end
	WrapCountdown()
	HookMessageFrames()
	UpdateDone()
end

function TH.BigWigsPluginsFound()
	if not BigWigs or not BigWigs.GetPlugin then return "BigWigs-kjernen er ikke lastet (lastes i instans)" end
	local y, n = "|cff55ff55", "|cffff5555"
	return ("barer %s|r, nedtelling %s|r, meldingsrammer %s%d/2|r"):format(
		TH.bw.bars and (y .. "koblet") or (n .. "venter på første BigWigs-bar"),
		TH.bw.countdown and (y .. "koblet") or (n .. "ikke funnet"),
		TH.bw.msgFrames >= 2 and y or n, TH.bw.msgFrames)
end

local function BarCreated(_, plugin, bar)
	if TH.bw.bars then return end
	WrapBars(plugin)
	UpdateDone()
	-- Denne ene baren rakk å bli laget før vi fikk tak i plugin-en: stopp den.
	if TH.bw.bars and TH.db.hide.bwBars and bar and bar.Stop then
		TH.Hidden("BigWigs barer")
		C_Timer.After(0, function() pcall(bar.Stop, bar) end)
	end
end

function TH:InitBigWigs()
	WrapPlugins()
	local L = BigWigsLoader
	if not L or self.bwHooked then return end
	self.bwHooked = true
	-- BigWigs-kjernen lastes først når du går inn i en instans.
	-- Plugin-ene lastes rett ETTER at kjernen melder seg klar, så vi prøver igjen
	-- hvert halve sekund en liten stund, og ved første melding/bar som kommer.
	L.RegisterMessage(owner, "BigWigs_CoreEnabled", function()
		local tries = 0
		local ticker
		ticker = C_Timer.NewTicker(0.5, function()
			tries = tries + 1
			WrapPlugins()
			if TH.bwPluginsWrapped or tries > 60 then ticker:Cancel() end
		end)
	end)
	L.RegisterMessage(owner, "BigWigs_StartCountdown", function() if not TH.bwPluginsWrapped then WrapPlugins() end end)
	L.RegisterMessage(owner, "BigWigs_StartConfigureMode", function() if not TH.bwPluginsWrapped then WrapPlugins() end end)
	L.RegisterMessage(owner, "BigWigs_BarCreated", BarCreated)
	-- Boss-modulen inneholder valgene dine per evne (barer, meldinger osv.).
	L.RegisterMessage(owner, "BigWigs_OnBossEngage", function(_, module)
		WrapPlugins()
		if type(module) == "table" and module.CheckOption then TH.bwModule = module end
	end)
	L.RegisterMessage(owner, "BigWigs_OnPluginEnable", WrapPlugins)
	L.RegisterMessage(owner, "BigWigs_StartBar", StartBar)
	L.RegisterMessage(owner, "BigWigs_StopBar", StopBar)
	L.RegisterMessage(owner, "BigWigs_PauseBar", SetPaused(true))
	L.RegisterMessage(owner, "BigWigs_ResumeBar", SetPaused(false))
	L.RegisterMessage(owner, "BigWigs_StopBars", StopModule)
	L.RegisterMessage(owner, "BigWigs_OnBossDisable", StopModule)
	L.RegisterMessage(owner, "BigWigs_Message", Message)
	return true
end
