-- TimerHub: Blizzard's own boss warnings (ENCOUNTER_WARNING)
-- In Midnight many boss warnings come straight from the game. BigWigs shows them without
-- sending a message we can listen to, so we read the event directly.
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
		TH.stats["Blizzard warnings"] = TH.stats["Blizzard warnings"] or { calls = 0, hidden = 0 }
		TH.stats["Blizzard warnings"].calls = TH.stats["Blizzard warnings"].calls + 1
		local text = info.text
		if not TH.Has(text) then return end
		-- The text is a template with slots for caster/target (secret, but format is allowed).
		local ok, formatted = pcall(string.format, text, info.casterName, info.targetName)
		TH:AddWarning("blizzard", {
			text = ok and formatted or text,
			icon = info.iconFileID,
			color = SEVERITY[TH.PlainNumber(info.severity) or 0],
		})
	end)
	return true
end
