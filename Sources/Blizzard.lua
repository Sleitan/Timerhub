-- TimerHub: Blizzards egne boss-varsler (ENCOUNTER_WARNING)
-- I Midnight kommer mange boss-varsler rett fra spillet. BigWigs viser dem uten å
-- sende en melding vi kan lytte på, så vi leser hendelsen direkte.
local _, ns = ...
local TH = ns.TH

local SEVERITY = { [0] = { 1, 0.9, 0.2 }, [1] = { 1, 0.6, 0.1 }, [2] = { 1, 0.25, 0.25 } }

function TH:InitBlizzard()
	if self.blizzHooked then return end
	self.blizzHooked = true
	local f = CreateFrame("Frame")
	f:RegisterEvent("ENCOUNTER_WARNING")
	f:SetScript("OnEvent", function(_, _, info)
		if not TH.db.warn.blizzard or type(info) ~= "table" then return end
		TH.stats["Blizzard varsler"] = TH.stats["Blizzard varsler"] or { calls = 0, hidden = 0 }
		TH.stats["Blizzard varsler"].calls = TH.stats["Blizzard varsler"].calls + 1
		local text = info.text
		if not TH.Has(text) then return end
		-- Teksten er en mal med plass til kaster/mål (secret, men format er lov).
		local ok, formatted = pcall(string.format, text, info.casterName, info.targetName)
		TH:AddWarning("blizzard", {
			text = ok and formatted or text,
			icon = info.iconFileID,
			color = SEVERITY[TH.PlainNumber(info.severity) or 0],
		})
	end)
	return true
end
