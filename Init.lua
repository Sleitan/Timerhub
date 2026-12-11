-- TimerHub: startup, events and /th commands
local _, ns = ...
local TH = ns.TH
local GetTime = GetTime

local function HookSources()
	local hooked = {}
	if TH:InitBigWigs() or TH.bwHooked then hooked[#hooked + 1] = TH.bwPluginsWrapped and "BigWigs" or "BigWigs (display hooks in on entering an instance)" end
	if TH:InitEXBoss() or TH.exHooked then hooked[#hooked + 1] = "EXBoss" end
	if TH:InitNSRT() or TH.nsHooked then hooked[#hooked + 1] = "NSRT" end
	TH:InitBlizzard()
	return hooked
end

------------------------------------------------------------------------
-- Blizzard's built-in timeline/warnings (controlled via CVars, as BigWigs also does)
------------------------------------------------------------------------
-- Which CVars we turned off is saved (db.cvarOwned), so they can be turned back on after a /reload.
local CVARS = { blizzTimeline = "encounterTimelineEnabled", blizzWarnings = "encounterWarningsEnabled" }
function TH:ApplyBlizzard()
	if not (C_CVar and C_CVar.SetCVar) then return end
	local owned = self.db.cvarOwned
	for key, cvar in pairs(CVARS) do
		if self.db.hide[key] then
			if C_CVar.GetCVar(cvar) ~= "0" then
				pcall(C_CVar.SetCVar, cvar, "0")
				if C_CVar.GetCVar(cvar) == "0" then
					owned[cvar] = true
				elseif not self.cvarWarned then
					self.cvarWarned = true
					self:Print("Could not change", cvar, "– the game or another addon is overriding it.")
				end
			end
		elseif owned[cvar] then
			pcall(C_CVar.SetCVar, cvar, "1")
			owned[cvar] = nil
		end
	end
end

-- LibSharedMedia may load (or get new fonts/textures) after we styled everything.
function TH:WatchMedia()
	if self.lsmWatched then return end
	local lsm = self.LSM and self.LSM()
	if not lsm or not lsm.RegisterCallback then return end
	self.lsmWatched = true
	lsm.RegisterCallback(self, "LibSharedMedia_Registered", function() self:ApplySettingsSoon() end)
	self:ApplySettingsSoon()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ENCOUNTER_END")
f:RegisterEvent("ENCOUNTER_START")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == "TimerHub" then
			TimerHubDB = TH.Migrate(TimerHubDB)
			TH.db = TH.MergeDefaults(TH.defaults, TimerHubDB)
			TH:InitDisplay()
			TH:InitOptions()
		elseif TH.db then
			HookSources() -- in case a source loads after us
			TH:WatchMedia()
		end
	elseif event == "PLAYER_LOGIN" then
		HookSources()
		TH:WatchMedia()
		TH:ApplySettings()
	elseif event == "ENCOUNTER_START" or event == "PLAYER_ENTERING_WORLD" then
		HookSources()
		TH:CheckWraps()
		TH:ApplyBlizzard()
	elseif event == "ENCOUNTER_END" then
		C_Timer.After(1, function() TH:Clear() end)
	end
end)

------------------------------------------------------------------------
-- Test mode
------------------------------------------------------------------------
function TH:RunTest()
	self:Clear()
	local now = GetTime()
	local function icon(id) return C_Spell and C_Spell.GetSpellTexture(id) or 134400 end
	-- Same Blizzard event from BigWigs and EXBoss -> one bar (BW EX)
	self:Upsert("bigwigs", "test1", { eventId = 990001, text = "Void Slam", icon = icon(5782), expires = now + 12, duration = 12 })
	self:Upsert("exboss", "test1", { eventId = 990001, text = "Void Slam (EX)", icon = icon(5782), expires = now + 12.3, duration = 12 })
	-- Same spell, almost the same time -> one bar
	self:Upsert("bigwigs", "test2", { spellId = 1449, text = "Arcane Orbs", icon = icon(1449), expires = now + 20, duration = 25 })
	self:Upsert("exboss", "test2", { spellId = 1449, text = "Orbs", icon = icon(1449), expires = now + 21, duration = 25 })
	-- Soon -> emphasized group, red bar and countdown
	self:Upsert("exboss", "test3", { text = "Shadow Crash", icon = icon(118), expires = now + 7, duration = 10 })
	self:Upsert("bigwigs", "test5", { spellId = 2139, text = "Interrupt", icon = icon(2139), expires = now + 9.5, duration = 15 })
	-- Your NSRT assignment (purple)
	self:Upsert("nsrt", "test4", { category = "assign", spellId = 740, text = "Tranquility", icon = icon(740), expires = now + 15, duration = 15 })
	-- Cast alert from EXBoss
	self:Upsert("exboss", "cast:test", { category = "cast", spellId = 116, text = "Frostbolt (trash)", icon = icon(116), expires = now + 3, duration = 3 })
	-- Same warning from two sources -> one line
	self:AddWarning("bigwigs", { text = "Soak now!", spellId = 1449, icon = icon(1449), color = { 1, 0.6, 0.1 } })
	self:AddWarning("exboss", { text = "Soak", spellId = 1449, icon = icon(1449) })
	self:Print("Test mode: identical timers and warnings are merged (see the BW/EX tags).")
end

SLASH_TIMERHUB1 = "/th"
SLASH_TIMERHUB2 = "/timerhub"
SlashCmdList.TIMERHUB = function(msg)
	local cmd = (msg or ""):lower():match("^(%S*)")
	if cmd == "" or cmd == "config" or cmd == "options" then
		TH:OpenOptions()
	elseif cmd == "unlock" or cmd == "lock" then
		TH:SetLocked(cmd == "lock")
		TH:RefreshOptions()
		TH:Print(cmd == "lock" and "Locked." or "Unlocked – drag the boxes where you want them.")
	elseif cmd == "grid" then
		TH.db.showGrid = not TH.db.showGrid
		TH:ShowGrid(not TH.db.locked and TH.db.showGrid)
		TH:RefreshOptions()
		TH:Print("Grid", TH.db.showGrid and "on (shown when the boxes are unlocked)." or "off.")
	elseif cmd == "test" then
		TH:RunTest()
	elseif cmd == "clear" then
		TH:Clear()
	elseif cmd == "status" then
		local h = HookSources()
		TH:Print("Hooked into:", #h > 0 and table.concat(h, ", ") or "none", "| active timers:", #TH.entries)
	elseif cmd == "debug" then
		TH:Debug()
	elseif cmd == "reset" then
		TH:ResetSettings()
		TH:RefreshOptions(true)
		TH:Print("All settings are back to their defaults.")
	else
		TH:Print("/th (settings) | unlock | lock | grid | test | clear | status | debug | reset")
	end
end

------------------------------------------------------------------------
-- Troubleshooting: /th debug
------------------------------------------------------------------------
function TH:Debug()
	HookSources()
	local fixed = self:CheckWraps()
	local y, n = "|cff55ff55", "|cffff5555"
	self:Print("---- debug ----")
	self:Print("BigWigs loader:", BigWigsLoader and (y .. "yes|r") or (n .. "no|r"),
		"| display:", self.BigWigsPluginsFound and self.BigWigsPluginsFound() or "?")
	self:Print("EXBoss:", (ExBoss and ExBoss.UI and ExBoss.UI.TimerBar) and (y .. "yes|r") or (n .. "no|r"),
		"| NSRT:", NSAPI and (y .. "yes|r") or (n .. "no|r"))
	local hides = {}
	for k, v in pairs(self.db.hide) do if v then hides[#hides + 1] = k end end
	table.sort(hides)
	self:Print("Hide on:", #hides > 0 and table.concat(hides, ", ") or (n .. "none|r"))
	if fixed > 0 then self:Print(n .. fixed .. " wrap(s) had been replaced and were reapplied|r") end
	self:Print("Hooks (calls / hidden):")
	for _, w in ipairs(self.wraps) do
		local ok = w.tbl[w.name] == w.func
		if ok and w.label:find("%(") then -- helper hooks are only shown if they fail
		else print(("   %s%s|r  %d / %d"):format(ok and y or n, w.label, w.stat.calls, w.stat.hidden)) end
	end
	for _, label in ipairs({ "BigWigs messages", "Blizzard warnings" }) do
		local st = self.stats[label]
		if st then print(("   %s%s|r  %d / %d"):format(y, label, st.calls, st.hidden)) end
	end
	local nsr = self.stats["NSRT reminders"]
	print(("   %sNSRT reminders|r  %d / %d"):format(nsr and y or n, nsr and nsr.calls or 0, nsr and nsr.hidden or 0))
	if #self.wraps == 0 then print("   " .. n .. "none – nothing is hooked yet|r") end
	if C_CVar then
		self:Print("Blizzard timeline:", C_CVar.GetCVar("encounterTimelineEnabled"), "| Blizzard warnings:", C_CVar.GetCVar("encounterWarningsEnabled"))
	end
end
