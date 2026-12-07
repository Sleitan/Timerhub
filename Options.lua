-- TimerHub: settings in Blizzard's Options menu (Esc > Options > AddOns > TimerHub)
local _, ns = ...
local TH = ns.TH

local function Build()
	local db = TH.db
	local root, rootLayout = Settings.RegisterVerticalLayoutCategory("TimerHub")
	TH.settingsCategory = root

	local function onChange() TH:ApplySettings() end

	local paths = { [db] = "root", [db.bars] = "bars", [db.emph] = "emph", [db.casts] = "casts", [db.warn] = "warn",
		[db.countdown] = "countdown", [db.hide] = "hide",
		[db.bars.point] = "barsPoint", [db.emph.point] = "emphPoint", [db.casts.point] = "castsPoint",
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

	-- General
	Header(rootLayout, "General")
	Button(rootLayout, "Position", "Unlock / lock", function()
		TH:SetLocked(not db.locked)
	end, "Shows the boxes for timers, casts, warnings and countdown so you can drag them.")
	Button(rootLayout, "Preview", "Test", function() TH:RunTest() end)
	Slider(root, db, "scale", "Scale", 0.5, 2, 0.05)
	Dropdown(root, db, "font", "Font", "font")
	Dropdown(root, db, "texture", "Bar texture", "statusbar")
	Slider(root, db, "mergeWindow", "Merge window (sec)", 0.5, 6, 0.5,
		"How close in time two identical timers must be to become one bar, when they don't share a Blizzard ID.")

	-- Duplicates
	local dup, dupLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Duplicates")
	Header(dupLayout, "Same ability from several addons")
	Check(dup, db, "onePerAbility", "Show only one addon's timer per ability",
		"When BigWigs and EXBoss both have a timer for the same ability, only the preferred one is shown – even if the times differ.")
	Choice(dup, db, "preferSource", "Preferred addon", { { "bigwigs", "BigWigs" }, { "exboss", "EXBoss" } },
		"Wins when several addons have the same ability. Also decides which name and icon are used.")
	Header(dupLayout, "Respect settings")
	Check(dup, db, "respectBW", "Respect what you have disabled in BigWigs",
		"If you have turned off the bar or message for an ability in BigWigs, it is hidden from EXBoss too.")

	-- Position
	local pos, posLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Position")
	Header(posLayout, "Move with mouse and keyboard")
	Button(posLayout, "Move the boxes", "Unlock / lock", function() TH:SetLocked(not db.locked) end,
		"When unlocked: drag a box, or click it and use the arrow keys (Shift = 10 px). "
		.. "Right-click centers horizontally, Shift+right-click resets to default.")
	Check(pos, db, "snap", "Snap to grid while dragging")
	Check(pos, db, "showGrid", "Show grid when the boxes are unlocked")
	Slider(pos, db, "gridSize", "Grid size (px)", 4, 64, 4)
	TH.positionSettings = {}
	local areas = {
		{ db.bars.point, "Timers" }, { db.emph.point, "Emphasized timers" }, { db.casts.point, "Cast alerts" },
		{ db.warn.point, "Text warnings" }, { db.countdown.point, "Countdown" },
	}
	for _, a in ipairs(areas) do
		Header(posLayout, a[2] .. " (offset from screen center)")
		TH.positionSettings[a[1]] = {
			[3] = Slider(pos, a[1], 3, a[2] .. " – X", -2000, 2000, 1),
			[4] = Slider(pos, a[1], 4, a[2] .. " – Y", -1200, 1200, 1),
		}
	end

	-- Timers
	local bars, barsLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Timers")
	Slider(bars, db.bars, "width", "Width", 120, 500, 5)
	Slider(bars, db.bars, "height", "Height", 12, 40, 1)
	Slider(bars, db.bars, "spacing", "Spacing", 0, 10, 1)
	Slider(bars, db.bars, "max", "Max bars", 1, 15, 1)
	Slider(bars, db.bars, "fontSize", "Font size", 8, 24, 1)
	Slider(bars, db.bars, "emphasize", "Red when fewer sec left", 0, 15, 1)
	Check(bars, db.bars, "growUp", "Grow upwards")
	Check(bars, db.bars, "showTags", "Show source tags (BW/EX/NS)")

	-- Emphasized timers
	local emph = Settings.RegisterVerticalLayoutSubcategory(root, "Emphasized timers")
	Check(emph, db.emph, "enabled", "Show emphasized group",
		"Timers move from the Timers group to this one when they are about to happen. Off: all timers stay in Timers.")
	Slider(emph, db.emph, "threshold", "Moves at (sec)", 3, 30, 1)
	Slider(emph, db.emph, "width", "Width", 120, 600, 5)
	Slider(emph, db.emph, "height", "Height", 12, 60, 1)
	Slider(emph, db.emph, "spacing", "Spacing", 0, 10, 1)
	Slider(emph, db.emph, "max", "Max bars", 1, 15, 1)
	Slider(emph, db.emph, "fontSize", "Font size", 8, 32, 1)
	Slider(emph, db.emph, "emphasize", "Red when fewer sec left", 0, 15, 1)
	Check(emph, db.emph, "growUp", "Grow upwards")
	Check(emph, db.emph, "showTags", "Show source tags (BW/EX/NS)")

	-- Casts
	local casts = Settings.RegisterVerticalLayoutSubcategory(root, "Cast alerts")
	Check(casts, db.casts, "enabled", "Show cast alerts", "Casts detected by EXBoss (including trash in M+).")
	Slider(casts, db.casts, "width", "Width", 120, 500, 5)
	Slider(casts, db.casts, "height", "Height", 12, 40, 1)
	Slider(casts, db.casts, "max", "Max count", 1, 10, 1)
	Slider(casts, db.casts, "fontSize", "Font size", 8, 24, 1)
	Check(casts, db.casts, "growUp", "Grow upwards")

	-- Warnings
	local warn = Settings.RegisterVerticalLayoutSubcategory(root, "Text warnings")
	Slider(warn, db.warn, "fontSize", "Font size", 12, 48, 1)
	Slider(warn, db.warn, "duration", "Shown for (sec)", 1, 8, 0.5)
	Slider(warn, db.warn, "max", "Max lines", 1, 8, 1)
	Check(warn, db.warn, "blizzard", "Show Blizzard's own boss warnings",
		"Warnings that come straight from the game in Midnight. May give a double line if BigWigs warns about the same thing.")

	-- Countdown
	local cd = Settings.RegisterVerticalLayoutSubcategory(root, "Countdown")
	Check(cd, db.countdown, "enabled", "Show countdown")
	Slider(cd, db.countdown, "threshold", "Starts at (sec)", 2, 10, 1)
	Slider(cd, db.countdown, "fontSize", "Number size", 20, 96, 2)
	Check(cd, db.countdown, "showName", "Show name below the number")
	Check(cd, db.countdown, "includeAssign", "Include NSRT assignments")

	-- Hide originals
	local hide, hideLayout = Settings.RegisterVerticalLayoutSubcategory(root, "Hide originals")
	Header(hideLayout, "BigWigs")
	Check(hide, db.hide, "bwBars", "Hide BigWigs bars")
	Check(hide, db.hide, "bwMessages", "Hide BigWigs messages")
	Check(hide, db.hide, "bwCountdown", "Hide BigWigs countdown (sound is kept)")
	Header(hideLayout, "EXBoss")
	Check(hide, db.hide, "exBars", "Hide EXBoss timer bars", "EXBoss's own bars must still be turned ON in EXBoss.")
	Check(hide, db.hide, "exText", "Hide EXBoss centered text")
	Check(hide, db.hide, "exCountdown", "Hide EXBoss countdown")
	Check(hide, db.hide, "exCasts", "Hide EXBoss cast icon/ring/castbar")
	Header(hideLayout, "Northern Sky")
	Check(hide, db.hide, "nsFrames", "Hide NSRT reminder frames (experimental)")
	Header(hideLayout, "Blizzard (built into the game)")
	Check(hide, db.hide, "blizzTimeline", "Hide Blizzard's boss timeline",
		"The built-in timeline bar from Midnight. The timers still reach BigWigs/EXBoss and TimerHub.")
	Check(hide, db.hide, "blizzWarnings", "Hide Blizzard's boss warnings",
		"The built-in warning text. BigWigs still picks them up and passes them on.")

	Settings.RegisterAddOnCategory(root)
end

function TH:InitOptions()
	if not Settings or not Settings.RegisterVerticalLayoutCategory then return end
	local ok, err = pcall(Build)
	if not ok then
		self:Print("Could not build the settings menu (use /th instead):", err)
	end
end

function TH:OpenOptions()
	if self.settingsCategory then
		Settings.OpenToCategory(self.settingsCategory:GetID())
	else
		self:Print("The settings menu is not available. Type /th for commands.")
	end
end
