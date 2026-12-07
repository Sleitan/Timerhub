-- TimerHub: Northern Sky Raid Tools-kilde
-- NSRT-remindere er dine egne assignments og slås ikke sammen med boss-timere,
-- men vises i samme liste med egen farge.
local _, ns = ...
local TH = ns.TH
local PlainNumber = TH.PlainNumber
local GetTime = GetTime

-- NSAPI.RegisterCallback sender alltid med et ekstra (tomt) argument, så
-- CallbackHandler kaller oss med (nil, event, info, frame). Registrerer vi
-- direkte på NSRT får vi (event, info, frame). Vi håndterer begge.
local function Args(...)
	local a, b, c, d = ...
	if type(a) == "string" then return b, c end
	return c, d
end

local function Show(...)
	local info, frame = Args(...)
	if type(info) ~= "table" or info.isAnchorPreview then return end
	TH.stats["NSRT reminders"] = TH.stats["NSRT reminders"] or { calls = 0, hidden = 0 }
	local st = TH.stats["NSRT reminders"]
	st.calls = st.calls + 1
	local now = GetTime()
	local expires = PlainNumber(info.expires) or (now + (PlainNumber(info.dur) or 8))
	local sid = PlainNumber(info.spellID)
	TH:Upsert("nsrt", info, {
		category = "assign",
		spellId = sid,
		text = info.text,
		icon = sid and C_Spell and C_Spell.GetSpellTexture(sid) or nil,
		expires = expires,
		duration = PlainNumber(info.totalDuration) or PlainNumber(info.dur),
	})
	if frame and frame.SetAlpha then
		if TH.db.hide.nsFrames then
			frame:SetAlpha(0)
			st.hidden = st.hidden + 1
		else
			frame:SetAlpha(1) -- frames gjenbrukes; gjør dem synlige igjen hvis valget er av
		end
	end
end

local function Hide(...)
	local info = Args(...)
	if type(info) == "table" then TH:Remove("nsrt", info) end
end

function TH:InitNSRT()
	local NSI = _G.NorthernSkyRaidTools
	local register = (NSI and NSI.RegisterCallback) and function(ev, fn) NSI.RegisterCallback(TH, ev, fn) end
		or (NSAPI and NSAPI.RegisterCallback) and function(ev, fn) NSAPI.RegisterCallback(TH, ev, fn) end
	if not register or self.nsHooked then return end
	self.nsHooked = true
	register("NSRT_REMINDER_SHOW", Show)
	-- Når Timeline Reminders tar over visningen, sender NSRT disse i stedet.
	register("NSRT_ALERT_WOULD_SHOW", Show)
	register("NSRT_ALERT_WOULD_HIDE", Hide)
	register("NSRT_HIDE_REMINDERS", function() TH:RemoveWhere("nsrt") end)
	if NSI and NSI.HideReminder then
		hooksecurefunc(NSI, "HideReminder", function(_, info) if type(info) == "table" then TH:Remove("nsrt", info) end end)
	end
	return true
end
