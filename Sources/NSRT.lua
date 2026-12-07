-- TimerHub: Northern Sky Raid Tools source
-- NSRT reminders are your own assignments and are not merged with boss timers,
-- but are shown in the same list with their own color.
local _, ns = ...
local TH = ns.TH
local PlainNumber = TH.PlainNumber
local GetTime = GetTime

-- NSAPI.RegisterCallback always passes an extra (empty) argument, so
-- CallbackHandler calls us with (nil, event, info, frame). If we register
-- directly on NSRT we get (event, info, frame). We handle both.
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
			frame:SetAlpha(1) -- frames are reused; make them visible again if the option is off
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
	-- When Timeline Reminders take over the display, NSRT sends these instead.
	register("NSRT_ALERT_WOULD_SHOW", Show)
	register("NSRT_ALERT_WOULD_HIDE", Hide)
	register("NSRT_HIDE_REMINDERS", function() TH:RemoveWhere("nsrt") end)
	if NSI and NSI.HideReminder then
		hooksecurefunc(NSI, "HideReminder", function(_, info) if type(info) == "table" then TH:Remove("nsrt", info) end end)
	end
	return true
end
