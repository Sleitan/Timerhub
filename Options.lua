-- TimerHub: innstillinger i Blizzards Options-meny (Esc > Options > AddOns > TimerHub)
local _, ns = ...
local TH = ns.TH

local function Build()
	local db = TH.db
	local root, rootLayout = Settings.RegisterVerticalLayoutCategory("TimerHub")
	TH.settingsCategory = root

	local function onChange() TH:ApplySettings() end

	local paths = { [db] = "root", [db.bars] = "bars", [db.casts] = "casts", [db.warn] = "warn",
		[db.countdown] = "countdown", [db.hide] = "hide",
		[db.bars.point] = "barsPoint", [db.casts.point] = "castsPoint",
		[db.warn.point] = "warnPoint", [db.countdown.point] = "countdownPoint" }
	local function Setting(cat, tbl, key, name)
		local var = "TimerHub_" .. paths[tbl] .. "_" .. key
		local s = Settings.RegisterAddOnSetting(cat, var, key, tbl, type(tbl[key]), name, tbl[key])
		s:SetValueChangedCallback(onChange)
		return s
	end
	local function Check(cat, tbl, key, name, tip)
		Settings.CreateCheckbox(cat, Setting(cat, tbl, key, name), tip)
	end
	local function Slider(cat, tbl, key, name, min, max, step, tip)
		local o = Settings.CreateSliderOptions(min, max, step)
		o:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
		local s = Setting(cat, tbl, key, name)
		Settings.CreateSlider(cat, s, o, tip)
		return s
	end
	local function Dropdown(cat, tbl, key, name, kind, tip)
		Settings.CreateDropdown(cat, Setting(cat, tbl, key, name), function()
			local c = Settings.CreateControlTextContainer()
			for _, v in ipairs(TH:MediaList(kind)) do c:Add(v, v) end
			return c:GetData()
		end, tip)
	end
	local function Choice(cat, tbl, key, name, list, tip)
		Settings.CreateDropdown(cat, Setting(cat, tbl, key, name), function()
			local c = Settings.CreateControlTextContainer()
			for _, v in ipairs(list) do c:Add(v[1], v[2]) end
			return c:GetData()
		end, tip)
	end
	local function Header(layout, text)
		layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
	end
	local function Button(layout, label, text, fn, tip)
		layout:AddInitializer(CreateSettingsButtonInitializer(label, text, fn, tip, true))
	end

	-- Generelt
	Header(rootLayout, "Generelt")
	Button(rootLayout, "Plassering", "Lås opp / lås", function()
		TH:SetLocked(not db.locked)
	end, "Viser boksene for timere, casts, varsler og nedtelling, så du kan dra dem.")
	Button(rootLayout, "Forhåndsvisning", "Test", function() TH:RunTest() end)
	Slider(root, db, "scale", "Skala", 0.5, 2, 0.05)
	Dropdown(root, db, "font", "Font", "font")
	Dropdown(root, db, "texture", "Bar-tekstur", "statusbar")
	Slider(root, db, "mergeWindow", "Sammenslåingsvindu (sek)", 0.5, 6, 0.5,
		"Hvor tett i tid to like timere må være for å bli én bar, når de ikke har samme Blizzard-ID.")

	-- Duplikater
	local dup, dupLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Duplikater")
	Header(dupLayout, "Samme evne fra flere addons")
	Check(dup, db, "onePerAbility", "Vis bare én addons timer per evne",
		"Når BigWigs og EXBoss begge har timer for samme evne, vises bare den foretrukne – også om tidene er ulike.")
	Choice(dup, db, "preferSource", "Foretrukket addon", { { "bigwigs", "BigWigs" }, { "exboss", "EXBoss" } },
		"Vinner når flere addons har samme evne. Bestemmer også hvilket navn og ikon som brukes.")
	Header(dupLayout, "Respekter innstillinger")
	Check(dup, db, "respectBW", "Respekter det du har slått av i BigWigs",
		"Har du slått av baren eller meldingen for en evne i BigWigs, skjules den også fra EXBoss.")

	-- Plassering
	local pos, posLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Plassering")
	Header(posLayout, "Flytte med mus og tastatur")
	Button(posLayout, "Flytt boksene", "Lås opp / lås", function() TH:SetLocked(not db.locked) end,
		"Når låst opp: dra en boks, eller klikk på den og bruk piltastene (Shift = 10 px). "
		.. "Høyreklikk sentrerer vannrett, Shift+høyreklikk setter tilbake til standard.")
	Check(pos, db, "snap", "Fest til rutenett ved dra")
	Check(pos, db, "showGrid", "Vis rutenett når boksene er låst opp")
	Slider(pos, db, "gridSize", "Rutenett-størrelse (px)", 4, 64, 4)
	TH.positionSettings = {}
	local areas = {
		{ db.bars.point, "Timere" }, { db.casts.point, "Cast-varsler" },
		{ db.warn.point, "Tekstvarsler" }, { db.countdown.point, "Nedtelling" },
	}
	for _, a in ipairs(areas) do
		Header(posLayout, a[2] .. " (avstand fra skjermens midtpunkt)")
		TH.positionSettings[a[1]] = {
			[3] = Slider(pos, a[1], 3, a[2] .. " – X", -2000, 2000, 1),
			[4] = Slider(pos, a[1], 4, a[2] .. " – Y", -1200, 1200, 1),
		}
	end

	-- Timere
	local bars, barsLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Timere")
	Slider(bars, db.bars, "width", "Bredde", 120, 500, 5)
	Slider(bars, db.bars, "height", "Høyde", 12, 40, 1)
	Slider(bars, db.bars, "spacing", "Avstand", 0, 10, 1)
	Slider(bars, db.bars, "max", "Maks antall barer", 1, 15, 1)
	Slider(bars, db.bars, "fontSize", "Tekststørrelse", 8, 24, 1)
	Slider(bars, db.bars, "emphasize", "Rød når færre sek igjen", 0, 15, 1)
	Check(bars, db.bars, "growUp", "Voks oppover")
	Check(bars, db.bars, "showTags", "Vis kildemerker (BW/EX/NS)")

	-- Casts
	local casts = Settings.RegisterVerticalLayoutSubcategory(root, "Cast-varsler")
	Check(casts, db.casts, "enabled", "Vis cast-varsler", "Casts som EXBoss oppdager (bl.a. trash i M+).")
	Slider(casts, db.casts, "width", "Bredde", 120, 500, 5)
	Slider(casts, db.casts, "height", "Høyde", 12, 40, 1)
	Slider(casts, db.casts, "max", "Maks antall", 1, 10, 1)
	Slider(casts, db.casts, "fontSize", "Tekststørrelse", 8, 24, 1)
	Check(casts, db.casts, "growUp", "Voks oppover")

	-- Varsler
	local warn = Settings.RegisterVerticalLayoutSubcategory(root, "Tekstvarsler")
	Slider(warn, db.warn, "fontSize", "Tekststørrelse", 12, 48, 1)
	Slider(warn, db.warn, "duration", "Vises i (sek)", 1, 8, 0.5)
	Slider(warn, db.warn, "max", "Maks linjer", 1, 8, 1)
	Check(warn, db.warn, "blizzard", "Vis Blizzards egne boss-varsler",
		"Varsler som kommer rett fra spillet i Midnight. Kan gi dobbel linje hvis BigWigs også varsler om det samme.")

	-- Nedtelling
	local cd = Settings.RegisterVerticalLayoutSubcategory(root, "Nedtelling")
	Check(cd, db.countdown, "enabled", "Vis nedtelling")
	Slider(cd, db.countdown, "threshold", "Starter ved (sek)", 2, 10, 1)
	Slider(cd, db.countdown, "fontSize", "Tallstørrelse", 20, 96, 2)
	Check(cd, db.countdown, "showName", "Vis navn under tallet")
	Check(cd, db.countdown, "includeAssign", "Ta med NSRT-assignments")

	-- Skjul originaler
	local hide, hideLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Skjul originaler")
	Header(hideLayout, "BigWigs")
	Check(hide, db.hide, "bwBars", "Skjul BigWigs-barer")
	Check(hide, db.hide, "bwMessages", "Skjul BigWigs-meldinger")
	Check(hide, db.hide, "bwCountdown", "Skjul BigWigs-nedtelling (lyd beholdes)")
	Header(hideLayout, "EXBoss")
	Check(hide, db.hide, "exBars", "Skjul EXBoss-timerbarer", "EXBoss sine barer må fortsatt være slått PÅ i EXBoss.")
	Check(hide, db.hide, "exText", "Skjul EXBoss sentrert tekst")
	Check(hide, db.hide, "exCountdown", "Skjul EXBoss-nedtelling")
	Check(hide, db.hide, "exCasts", "Skjul EXBoss cast-ikon/ring/castbar")
	Header(hideLayout, "Northern Sky")
	Check(hide, db.hide, "nsFrames", "Skjul NSRT reminder-frames (eksperimentelt)")
	Header(hideLayout, "Blizzard (innebygd i spillet)")
	Check(hide, db.hide, "blizzTimeline", "Skjul Blizzards boss-timeline",
		"Den innebygde timeline-baren fra Midnight. Timerne kommer fortsatt til BigWigs/EXBoss og TimerHub.")
	Check(hide, db.hide, "blizzWarnings", "Skjul Blizzards boss-varsler",
		"Den innebygde varselteksten. BigWigs fanger dem fortsatt opp og sender dem videre.")

	Settings.RegisterAddOnCategory(root)
end

function TH:InitOptions()
	if not Settings or not Settings.RegisterVerticalLayoutCategory then return end
	local ok, err = pcall(Build)
	if not ok then
		self:Print("Klarte ikke å lage innstillingsmenyen (bruk /th i stedet):", err)
	end
end

function TH:OpenOptions()
	if self.settingsCategory then
		Settings.OpenToCategory(self.settingsCategory:GetID())
	else
		self:Print("Innstillingsmenyen er ikke tilgjengelig. Skriv /th for kommandoer.")
	end
end
