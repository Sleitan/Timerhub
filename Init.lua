-- TimerHub: oppstart, hendelser og /th-kommandoer
local _, ns = ...
local TH = ns.TH
local GetTime = GetTime

local function HookSources()
	local hooked = {}
	if TH:InitBigWigs() or TH.bwHooked then hooked[#hooked + 1] = TH.bwPluginsWrapped and "BigWigs" or "BigWigs (visning kobles på i instans)" end
	if TH:InitEXBoss() or TH.exHooked then hooked[#hooked + 1] = "EXBoss" end
	if TH:InitNSRT() or TH.nsHooked then hooked[#hooked + 1] = "NSRT" end
	TH:InitBlizzard()
	return hooked
end

------------------------------------------------------------------------
-- Blizzards innebygde timeline/varsler (styres via CVars, slik BigWigs også gjør)
------------------------------------------------------------------------
local CVARS = { blizzTimeline = "encounterTimelineEnabled", blizzWarnings = "encounterWarningsEnabled" }
local changedByUs = {}
function TH:ApplyBlizzard()
	if not (C_CVar and C_CVar.SetCVar) then return end
	for key, cvar in pairs(CVARS) do
		if self.db.hide[key] then
			if C_CVar.GetCVar(cvar) ~= "0" then
				pcall(C_CVar.SetCVar, cvar, "0")
				changedByUs[cvar] = true
				if C_CVar.GetCVar(cvar) ~= "0" and not self.cvarWarned then
					self.cvarWarned = true
					self:Print("Fikk ikke endret", cvar, "– spillet eller en annen addon overstyrer den.")
				end
			end
		elseif changedByUs[cvar] then
			C_CVar.SetCVar(cvar, "1")
			changedByUs[cvar] = nil
		end
	end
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
			if type(TimerHubDB) ~= "table" or TimerHubDB.version ~= TH.DB_VERSION then
				TimerHubDB = {} -- nytt format fra 0.2
			end
			TH.db = TH.MergeDefaults(TH.defaults, TimerHubDB)
			TH:InitDisplay()
			TH:InitOptions()
		elseif TH.db then
			HookSources() -- i tilfelle en kilde lastes etter oss
		end
	elseif event == "PLAYER_LOGIN" then
		HookSources()
	elseif event == "ENCOUNTER_START" or event == "PLAYER_ENTERING_WORLD" then
		HookSources()
		TH:CheckWraps()
		TH:ApplyBlizzard()
	elseif event == "ENCOUNTER_END" then
		C_Timer.After(1, function() TH:Clear() end)
	end
end)

------------------------------------------------------------------------
-- Testmodus
------------------------------------------------------------------------
function TH:RunTest()
	self:Clear()
	local now = GetTime()
	local function icon(id) return C_Spell and C_Spell.GetSpellTexture(id) or 134400 end
	-- Samme Blizzard-event fra BigWigs og EXBoss -> én bar (BW EX)
	self:Upsert("bigwigs", "test1", { eventId = 990001, text = "Void Slam", icon = icon(5782), expires = now + 12, duration = 12 })
	self:Upsert("exboss", "test1", { eventId = 990001, text = "Void Slam (EX)", icon = icon(5782), expires = now + 12.3, duration = 12 })
	-- Samme spell, nesten samme tid -> én bar
	self:Upsert("bigwigs", "test2", { spellId = 1449, text = "Arcane Orbs", icon = icon(1449), expires = now + 20, duration = 25 })
	self:Upsert("exboss", "test2", { spellId = 1449, text = "Orbs", icon = icon(1449), expires = now + 21, duration = 25 })
	-- Snart -> rød bar og nedtelling
	self:Upsert("exboss", "test3", { text = "Shadow Crash", icon = icon(118), expires = now + 7, duration = 10 })
	-- Din NSRT-assignment (lilla)
	self:Upsert("nsrt", "test4", { category = "assign", spellId = 740, text = "Tranquility", icon = icon(740), expires = now + 15, duration = 15 })
	-- Cast-varsel fra EXBoss
	self:Upsert("exboss", "cast:test", { category = "cast", spellId = 116, text = "Frostbolt (trash)", icon = icon(116), expires = now + 3, duration = 3 })
	-- Samme varsel fra to kilder -> én linje
	self:AddWarning("bigwigs", { text = "Soak nå!", spellId = 1449, icon = icon(1449), color = { 1, 0.6, 0.1 } })
	self:AddWarning("exboss", { text = "Soak", spellId = 1449, icon = icon(1449) })
	self:Print("Testmodus: like timere og varsler er slått sammen (se BW/EX-merkene).")
end

SLASH_TIMERHUB1 = "/th"
SLASH_TIMERHUB2 = "/timerhub"
SlashCmdList.TIMERHUB = function(msg)
	local cmd = (msg or ""):lower():match("^(%S*)")
	if cmd == "" or cmd == "config" or cmd == "options" then
		TH:OpenOptions()
	elseif cmd == "unlock" or cmd == "lock" then
		TH:SetLocked(cmd == "lock")
		TH:Print(cmd == "lock" and "Låst." or "Låst opp – dra boksene dit du vil ha dem.")
	elseif cmd == "grid" then
		TH.db.showGrid = not TH.db.showGrid
		TH:ShowGrid(not TH.db.locked and TH.db.showGrid)
		TH:Print("Rutenett", TH.db.showGrid and "på (vises når boksene er låst opp)." or "av.")
	elseif cmd == "test" then
		TH:RunTest()
	elseif cmd == "clear" then
		TH:Clear()
	elseif cmd == "status" then
		local h = HookSources()
		TH:Print("Koblet til:", #h > 0 and table.concat(h, ", ") or "ingen", "| aktive timere:", #TH.entries)
	elseif cmd == "debug" then
		TH:Debug()
	elseif cmd == "reset" then
		TimerHubDB = nil
		TH:Print("Innstillinger nullstilt. Skriv /reload.")
	else
		TH:Print("/th (innstillinger) | unlock | lock | grid | test | clear | status | debug | reset")
	end
end

------------------------------------------------------------------------
-- Feilsøking: /th debug
------------------------------------------------------------------------
function TH:Debug()
	HookSources()
	local fixed = self:CheckWraps()
	local y, n = "|cff55ff55", "|cffff5555"
	self:Print("---- debug ----")
	self:Print("BigWigs loader:", BigWigsLoader and (y .. "ja|r") or (n .. "nei|r"),
		"| visning:", self.BigWigsPluginsFound and self.BigWigsPluginsFound() or "?")
	self:Print("EXBoss:", (ExBoss and ExBoss.UI and ExBoss.UI.TimerBar) and (y .. "ja|r") or (n .. "nei|r"),
		"| NSRT:", NSAPI and (y .. "ja|r") or (n .. "nei|r"))
	local hides = {}
	for k, v in pairs(self.db.hide) do if v then hides[#hides + 1] = k end end
	table.sort(hides)
	self:Print("Skjul på:", #hides > 0 and table.concat(hides, ", ") or (n .. "ingen|r"))
	if fixed > 0 then self:Print(n .. fixed .. " wrap(s) var byttet ut og er lagt på igjen|r") end
	self:Print("Koblinger (kall / skjult):")
	for _, w in ipairs(self.wraps) do
		local ok = w.tbl[w.name] == w.func
		if ok and w.label:find("%(") then -- hjelpekoblinger vises bare hvis de feiler
		else print(("   %s%s|r  %d / %d"):format(ok and y or n, w.label, w.stat.calls, w.stat.hidden)) end
	end
	for _, label in ipairs({ "BigWigs meldinger", "Blizzard varsler" }) do
		local st = self.stats[label]
		if st then print(("   %s%s|r  %d / %d"):format(y, label, st.calls, st.hidden)) end
	end
	local nsr = self.stats["NSRT reminders"]
	print(("   %sNSRT reminders|r  %d / %d"):format(nsr and y or n, nsr and nsr.calls or 0, nsr and nsr.hidden or 0))
	if #self.wraps == 0 then print("   " .. n .. "ingen – ingenting er koblet på ennå|r") end
	if C_CVar then
		self:Print("Blizzard timeline:", C_CVar.GetCVar("encounterTimelineEnabled"), "| Blizzard varsler:", C_CVar.GetCVar("encounterWarningsEnabled"))
	end
end
