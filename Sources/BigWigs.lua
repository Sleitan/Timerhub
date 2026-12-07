-- TimerHub: BigWigs source
-- Uses BigWigs' public message system (BigWigsLoader.RegisterMessage),
-- which is always loaded even though the BigWigs core is load-on-demand.
local _, ns = ...
local TH = ns.TH
local Plain, PlainNumber = TH.Plain, TH.PlainNumber
local GetTime = GetTime

local owner = {}  -- our own "module" key in BigWigs

-- BigWigs color names -> RGB
local BW_COLORS = {
	red = { 1, 0.25, 0.25 }, orange = { 1, 0.6, 0.1 }, yellow = { 1, 0.9, 0.2 },
	green = { 0.3, 1, 0.3 }, cyan = { 0.3, 0.9, 1 }, blue = { 0.4, 0.6, 1 },
	purple = { 0.75, 0.45, 1 },
}

-- Boss modules send eventId in position 9, the Timeline plugin in position 8.
-- Handle: module+text when available (that is what StopBar uses), otherwise eventId.
local function Handles(module, text, eventId)
	local mh = module and Plain(text) and ("m:" .. tostring(module) .. ":" .. text) or nil
	local eh = eventId and ("e:" .. eventId) or nil
	return mh, eh
end

local WrapPlugins -- defined further down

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

-- Hide BigWigs' own displays by placing ourselves in front of the plugin functions.
-- BigWigs looks the function up again for every message, so this works without
-- unregistering anything. Data still reaches us, and sound/voices play as before.
-- BigWigs:GetPlugin() only returns a COPY with a few fields, not the plugin itself.
-- So we find the real plugins/displays in other ways:
--   Bars:      the BigWigs_BarCreated message contains the real bar plugin
--   Countdown: the real plugin sits as "handler" in BigWigs' options
--   Messages:  no route to the plugin, so we stop the two text frames it uses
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
		if TH.db.hide.bwBars then TH.Hidden("BigWigs bars") return end
		return orig(...)
	end, "BigWigs bars") then
		TH.bw.bars = true
	end
end

local function WrapCountdown()
	if TH.bw.countdown or not (BigWigs and BigWigs.GetPluginOptions) then return end
	local ok, opts = pcall(BigWigs.GetPluginOptions, BigWigs)
	if not ok or type(opts) ~= "table" then return end
	local plugin = FindHandler(opts.Countdown, "Countdown", {}, 0)
	if not plugin then return end
	-- The countdown plugin has an "audioOnly" flag: numbers are hidden, the voice is kept.
	if TH.Wrap(plugin, "BigWigs_StartCountdown", function(orig, self, ev, module, key, text, time, guid, voice, start, audioOnly, audioStart)
		if TH.db.hide.bwCountdown and not audioOnly then audioOnly = true; TH.Hidden("BigWigs countdown") end
		return orig(self, ev, module, key, text, time, guid, voice, start, audioOnly, audioStart)
	end, "BigWigs countdown") then
		TH.bw.countdown = true
	end
end

-- BigWigs' message frames have no name, but a very particular setup:
-- 2000x80, strata FULLSCREEN_DIALOG, fixed frame level 20 (normal) or 30 (emphasized).
-- Check one frame. Some Blizzard frames are "forbidden" (shop, payment, etc.):
-- we never ask those anything other than IsForbidden, and everything is wrapped in pcall.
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
	if TH.bw.msgFrames >= 2 or scanAttempts >= 5 then return end -- max 5 scans per session
	if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("BigWigs_Plugins")) then return end
	scanAttempts = scanAttempts + 1
	TH.bw.hookedFrames = TH.bw.hookedFrames or {}
	TH.stats["BigWigs messages"] = TH.stats["BigWigs messages"] or { calls = 0, hidden = 0 }
	local st = TH.stats["BigWigs messages"]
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
	if not BigWigs or not BigWigs.GetPlugin then return "BigWigs core is not loaded (loads in instances)" end
	local y, n = "|cff55ff55", "|cffff5555"
	return ("bars %s|r, countdown %s|r, message frames %s%d/2|r"):format(
		TH.bw.bars and (y .. "hooked") or (n .. "waiting for first BigWigs bar"),
		TH.bw.countdown and (y .. "hooked") or (n .. "not found"),
		TH.bw.msgFrames >= 2 and y or n, TH.bw.msgFrames)
end

local function BarCreated(_, plugin, bar)
	if TH.bw.bars then return end
	WrapBars(plugin)
	UpdateDone()
	-- This one bar was created before we got hold of the plugin: stop it.
	if TH.bw.bars and TH.db.hide.bwBars and bar and bar.Stop then
		TH.Hidden("BigWigs bars")
		C_Timer.After(0, function() pcall(bar.Stop, bar) end)
	end
end

function TH:InitBigWigs()
	WrapPlugins()
	local L = BigWigsLoader
	if not L or self.bwHooked then return end
	self.bwHooked = true
	-- The BigWigs core only loads when you enter an instance.
	-- The plugins load right AFTER the core reports ready, so we retry
	-- every half second for a while, and on the first message/bar that arrives.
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
	-- The boss module holds your per-ability choices (bars, messages, etc.).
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
