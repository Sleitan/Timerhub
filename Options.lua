-- TimerHub: settings window (/th). Pages are plain data; Widgets.lua draws them.
-- Esc > Options > AddOns > TimerHub has a small page with a button that opens this window.
local _, ns = ...
local TH = ns.TH
local UI = TH.UI
local C = UI.C

local WIN_W, WIN_H, SIDE_W, HEAD_H = 920, 640, 190, 56
local PAD = 24
local CONTENT_W = WIN_W - SIDE_W - PAD - 26

------------------------------------------------------------------------
-- Spec helpers
------------------------------------------------------------------------
local function With(s, extra)
	if extra then for k, v in pairs(extra) do s[k] = v end end
	return s
end
local function Toggle(text, path, tip, extra) return With({ type = "toggle", text = text, path = path, tip = tip }, extra) end
local function Slider(text, path, min, max, step, tip, extra)
	return With({ type = "slider", text = text, path = path, min = min, max = max, step = step or 1, tip = tip }, extra)
end
local function Drop(text, path, options, tip, extra) return With({ type = "dropdown", text = text, path = path, options = options, tip = tip }, extra) end
local function Color(text, path, alpha, tip, extra) return With({ type = "color", text = text, path = path, alpha = alpha, tip = tip }, extra) end
local function Button(text, onClick, tip) return { type = "button", text = text, onClick = onClick, tip = tip } end
local function Header(text, extra) return With({ type = "header", text = text }, extra) end
local function Note(text) return { type = "note", text = text } end

local OUTLINES = { { "none", "None" }, { "outline", "Outline" }, { "thick", "Thick outline" }, { "mono", "Monochrome" } }
local SIDES = { { "left", "Left" }, { "right", "Right" } }
local FILLS = { { "drain", "Drain (empties)" }, { "fill", "Fill up" } }
local JUSTIFY = { { "LEFT", "Left" }, { "CENTER", "Center" }, { "RIGHT", "Right" } }
local function Media(kind)
	return function()
		local t = {}
		for _, v in ipairs(TH:MediaList(kind)) do t[#t + 1] = { v, v } end
		return t
	end
end

------------------------------------------------------------------------
-- Shared sections
------------------------------------------------------------------------
-- The style fields, either shared (prefix "style") or an area's override (prefix "bars.style").
local function StyleFields(prefix, barKind, hidden)
	local function H(extra) return With({ hidden = hidden }, extra) end
	local items = {
		{ Drop("Font", prefix .. ".font", Media("font"), nil, H({ fontPreview = true })),
		  Drop("Outline", prefix .. ".outline", OUTLINES, nil, H()) },
		{ Toggle("Text shadow", prefix .. ".shadow", nil, H()) },
	}
	if barKind then
		local iconOff = prefix == "style" and function() return not TH.db.style.showIcon end
			or function() return not TH.db[barKind].style.showIcon end
		items[#items + 1] = { Drop("Bar texture", prefix .. ".texture", Media("statusbar"), nil, H()),
			Color("Background", prefix .. ".bgColor", true, nil, H()) }
		items[#items + 1] = { Slider("Border size", prefix .. ".border", 0, 3, 1, "0 = no border.", H()),
			Color("Border color", prefix .. ".borderColor", true, nil, H()) }
		items[#items + 1] = { Toggle("Show icon", prefix .. ".showIcon", nil, H()),
			Drop("Icon side", prefix .. ".iconSide", SIDES, nil, H({ disabled = iconOff, disabledTip = "Turn on Show icon first." })) }
		items[#items + 1] = { Toggle("Spark", prefix .. ".spark", "A bright line at the end of the bar.", H()),
			Drop("Bar fill", prefix .. ".fill", FILLS, "Drain: the bar empties as time runs out. Fill up: it fills.", H()) }
	end
	return items
end

local function Append(dst, src) for _, v in ipairs(src) do dst[#dst + 1] = v end return dst end

-- STYLE section of an area: "use own style" plus the override fields (shown only when on).
local function AreaStyle(key, isBar)
	local own = function() return TH.db[key].style end
	local items = {
		Header("Style"),
		{ Toggle("Use own style", nil,
			"Off: this area uses the Appearance page. On: set font, outline"
			.. (isBar and ", texture, border and icon" or "") .. " for this area only.",
			{ get = function() return own().override end,
			  set = function(v) TH:SetStyleOverride(key, v) end, rerender = true }) },
	}
	return Append(items, StyleFields(key .. ".style", isBar and key, function() return not own().override end))
end

local function AreaPosition(key)
	local function pt() return TH.db[key].point end
	return {
		Header("Position"),
		Note("Offset from the screen center. You can also unlock the boxes and drag them, "
			.. "or click one and use the arrow keys (Shift = 10 px)."),
		{ { type = "input", text = "X", apply = false, get = function() return pt()[3] end,
		    set = function(v) TH:SetPosition(key, v, nil) end },
		  { type = "input", text = "Y", apply = false, get = function() return pt()[4] end,
		    set = function(v) TH:SetPosition(key, nil, v) end } },
		{ Button("Center horizontally", function() TH:SetPosition(key, 0, nil) end),
		  Button("Default position", function() TH:ResetPosition(key) end) },
	}
end

-- Layout and text of a bar group (Timers, Emphasized timers, Cast alerts)
local function BarGroupItems(key, maxW, maxH, maxFont, extraText)
	local p = key .. "."
	local items = {
		Header("Layout"),
		{ Slider("Width", p .. "width", 120, maxW, 5), Slider("Height", p .. "height", 12, maxH, 1) },
		{ Slider("Spacing", p .. "spacing", 0, 10, 1), Slider("Max bars", p .. "max", 1, 15, 1) },
		{ Toggle("Grow upwards", p .. "growUp"), Toggle("Source tags (BW/EX/NS)", p .. "showTags",
			"Shows which addons sent the timer.") },
		Header("Text"),
		{ Slider("Name size", p .. "fontSize", 8, maxFont, 1, "Click the cog for position and alignment.", {
			cog = {
				Slider("Name X offset", p .. "nameX", -60, 60, 1),
				Slider("Name Y offset", p .. "nameY", -20, 20, 1),
				Drop("Alignment", p .. "nameJustify", JUSTIFY),
			} }),
		  Toggle("Show time", p .. "showTime", "Click the cog for size and position.", {
			cog = {
				Slider("Time size", p .. "timeSize", 8, maxFont, 1),
				Slider("Time X offset", p .. "timeX", -60, 60, 1),
				Slider("Time Y offset", p .. "timeY", -20, 20, 1),
			} }) },
	}
	if extraText then items[#items + 1] = extraText end
	return items
end

------------------------------------------------------------------------
-- Pages
------------------------------------------------------------------------
local function db() return TH.db end

StaticPopupDialogs.TIMERHUB_RESET_ALL = {
	text = "Reset all TimerHub settings, including positions?",
	button1 = YES, button2 = NO,
	OnAccept = function() TH:ResetSettings(); TH:RefreshOptions(true) end,
	timeout = 0, whileDead = true, hideOnEscape = true,
}

local PAGES = {
	{ key = "general", label = "General", desc = "Moving the boxes, test mode, scale and merging.",
	  build = function() return {
		Header("Boxes"),
		{ Button(function() return db().locked and "Unlock boxes" or "Lock boxes" end,
			function() TH:SetLocked(not db().locked) end,
			"Shows the boxes for all five areas so you can drag them."),
		  Button("Test", function() TH:RunTest() end, "Shows example timers, casts, warnings and a countdown.") },
		{ Slider("Scale", "scale", 0.5, 2, 0.05, "Size of every TimerHub area."),
		  Slider("Merge window (sec)", "mergeWindow", 0.5, 6, 0.5,
			"How close in time two identical timers must be to become one bar, when they don't share a Blizzard ID.") },
		Header("Grid"),
		{ Toggle("Snap to grid while dragging", "snap"), Toggle("Show grid while unlocked", "showGrid") },
		{ Slider("Grid size (px)", "gridSize", 8, 64, 4) },
		Header("Reset"),
		{ Button("Reset all settings", function() StaticPopup_Show("TIMERHUB_RESET_ALL") end,
			"Every setting and position back to the defaults.") },
	  } end },

	{ key = "appearance", label = "Appearance", desc = "The look shared by every area. An area can use its own style on its page.",
	  reset = function() TH.ResetTable(db().style, TH.defaults.style); TH:ApplySettings() end,
	  build = function()
		local items = { Header("Font and bars") }
		Append(items, StyleFields("style", true))
		Append(items, {
			Header("Colors"),
			{ Color("Boss timers", "style.colors.boss"), Color("Your assignments (NSRT)", "style.colors.assign") },
			{ Color("Cast alerts", "style.colors.cast"), Color("Urgent (about to happen)", "style.colors.urgent",
				false, "Used for bars in their last seconds and for the countdown.") },
		})
		return items
	  end },

	{ key = "bars", label = "Timers", desc = "Boss timers and NSRT assignments.",
	  build = function()
		local function caught() return db().emph.enabled and db().bars.emphasize <= db().emph.threshold end
		local items = BarGroupItems("bars", 500, 40, 24,
			{ Slider("Urgent color at (sec)", "bars.emphasize", 0, 15, 1, "The bar turns urgent-colored with this many seconds left. 0 = never.", {
				disabled = caught,
				disabledTip = "Timers move to the Emphasized group before this, so they never turn urgent here. "
					.. "Set this higher than the Emphasized group's \"Moves at\", or turn that group off." }) })
		Append(items, AreaStyle("bars", true))
		return Append(items, AreaPosition("bars"))
	  end },

	{ key = "emph", label = "Emphasized", desc = "Timers move here from Timers when they are about to happen.",
	  build = function()
		local function off() return not db().emph.enabled end
		local items = {
			Header("Emphasized group"),
			{ Toggle("Show emphasized group", "emph.enabled", "Off: all timers stay in Timers."),
			  Slider("Moves at (sec)", "emph.threshold", 3, 30, 1, "Timers with this many seconds left move here.", { disabled = off }) },
		}
		Append(items, BarGroupItems("emph", 600, 60, 32,
			{ Slider("Urgent color at (sec)", "emph.emphasize", 0, 15, 1, "0 = never.") }))
		Append(items, AreaStyle("emph", true))
		return Append(items, AreaPosition("emph"))
	  end },

	{ key = "casts", label = "Cast alerts", desc = "Casts detected by EXBoss, including trash in M+.",
	  build = function()
		local items = {
			Header("Cast alerts"),
			{ Toggle("Show cast alerts", "casts.enabled") },
		}
		Append(items, BarGroupItems("casts", 500, 40, 24,
			{ Slider("Urgent color at (sec)", "casts.emphasize", 0, 15, 1, "0 = never.") }))
		Append(items, AreaStyle("casts", true))
		return Append(items, AreaPosition("casts"))
	  end },

	{ key = "warn", label = "Text warnings", desc = "BigWigs messages, EXBoss text and Blizzard's warnings, merged.",
	  build = function()
		local items = {
			Header("Warnings"),
			{ Slider("Font size", "warn.fontSize", 12, 48, 1), Slider("Shown for (sec)", "warn.duration", 1, 8, 0.5) },
			{ Slider("Max lines", "warn.max", 1, 8, 1),
			  Slider("Merge window (sec)", "warn.merge", 0.5, 5, 0.5, "The same warning from several addons within this time becomes one line.") },
			{ Toggle("Show icon", "warn.showIcon"), Toggle("Source tags (BW/EX)", "warn.showTags") },
			{ Toggle("Include Blizzard's own warnings", "warn.blizzard",
				"Warnings that come straight from the game in Midnight. May give a double line if BigWigs warns about the same thing.") },
		}
		Append(items, AreaStyle("warn", false))
		return Append(items, AreaPosition("warn"))
	  end },

	{ key = "countdown", label = "Countdown", desc = "Big numbers for whatever happens in the next few seconds.",
	  build = function()
		local function off() return not db().countdown.enabled end
		local items = {
			Header("Countdown"),
			{ Toggle("Show countdown", "countdown.enabled"),
			  Slider("Starts at (sec)", "countdown.threshold", 2, 10, 1, nil, { disabled = off }) },
			{ Slider("Number size", "countdown.fontSize", 20, 96, 2), Toggle("Show icon", "countdown.showIcon") },
			{ Toggle("Show name", "countdown.showName", "The ability's name below the number. Click the cog for its size.", {
				cog = { Slider("Name size", "countdown.nameSize", 8, 40, 1) } }),
			  Toggle("Include NSRT assignments", "countdown.includeAssign") },
		}
		Append(items, AreaStyle("countdown", false))
		return Append(items, AreaPosition("countdown"))
	  end },

	{ key = "sources", label = "Sources", desc = "Duplicates between addons, and hiding the addons' own displays.",
	  reset = function()
		local d, def = db(), TH.defaults
		d.onePerAbility, d.preferSource, d.respectBW = def.onePerAbility, def.preferSource, def.respectBW
		TH.ResetTable(d.hide, def.hide)
		TH:ApplySettings()
	  end,
	  build = function() return {
		Header("Duplicates"),
		{ Toggle("One timer per ability", "onePerAbility",
			"When BigWigs and EXBoss both have a timer for the same ability, only the preferred one is shown, even if the times differ."),
		  Drop("Preferred addon", "preferSource", { { "bigwigs", "BigWigs" }, { "exboss", "EXBoss" } },
			"Wins when several addons have the same ability. Also decides which name and icon are used.") },
		{ Toggle("Respect BigWigs' settings", "respectBW",
			"If you have turned off the bar or message for an ability in BigWigs, it is hidden from EXBoss too.") },
		Note("Hiding an addon's display keeps its data, sound and voices. Don't turn bars or warnings off inside "
			.. "BigWigs or EXBoss: then they send nothing."),
		Header("Hide BigWigs"),
		{ Toggle("Bars", "hide.bwBars"), Toggle("Messages", "hide.bwMessages") },
		{ Toggle("Countdown (sound is kept)", "hide.bwCountdown") },
		Header("Hide EXBoss"),
		{ Toggle("Timer bars", "hide.exBars", "EXBoss's own bars must still be turned ON in EXBoss."),
		  Toggle("Centered text", "hide.exText") },
		{ Toggle("Countdown", "hide.exCountdown"), Toggle("Cast icon / ring / castbar", "hide.exCasts") },
		Header("Hide Northern Sky"),
		{ Toggle("Reminder frames (experimental)", "hide.nsFrames") },
		Header("Hide Blizzard"),
		{ Toggle("Boss timeline", "hide.blizzTimeline", "The built-in timeline bar. The timers still reach BigWigs, EXBoss and TimerHub."),
		  Toggle("Boss warnings", "hide.blizzWarnings", "The built-in warning text. BigWigs still picks them up and passes them on.") },
	  } end },
}
for _, p in ipairs(PAGES) do
	if not p.reset and TH.defaults[p.key] then
		p.reset = function() TH:ResetSettings(p.key, true) end -- area pages: keep the position
	end
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local win

local function SelectPage(key)
	local page
	for _, p in ipairs(PAGES) do if p.key == key then page = p end end
	page = page or PAGES[1]
	win.page = page
	TH.optionsPage = page.key
	UI.CloseFloating()
	for _, b in ipairs(win.navButtons) do
		local on = b.page == page
		b.bar:SetShown(on)
		b.bg:SetShown(on)
		b.text:SetTextColor(unpack(on and C.accent or C.text))
	end
	win.title:SetText(page.label)
	win.desc:SetText(page.desc or "")
	win.reset:SetShown(page.reset ~= nil)
	win.container:Render(page.build())
	win.scroll:SetVerticalScroll(0)
	win.scroll.UpdateThumb()
end

local function Build()
	win = CreateFrame("Frame", "TimerHubOptions", UIParent)
	win:Hide()
	win:SetSize(WIN_W, WIN_H)
	win:SetPoint("CENTER")
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	UI.Solid(win, "BACKGROUND", C.bg):SetAllPoints()
	UI.Border(win, C.line)
	tinsert(UISpecialFrames, "TimerHubOptions") -- Esc closes it

	-- Header (drag to move)
	local head = CreateFrame("Frame", nil, win)
	head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
	head:SetHeight(HEAD_H)
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	head:SetScript("OnDragStart", function() win:StartMoving() end)
	head:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
	UI.Solid(head, "BACKGROUND", C.header):SetAllPoints()
	local accent = UI.Solid(head, "ARTWORK", C.accent)
	accent:SetHeight(2)
	accent:SetPoint("BOTTOMLEFT"); accent:SetPoint("BOTTOMRIGHT")
	local title = UI.Text(head, 20, C.text)
	title:SetPoint("LEFT", 20, 0)
	title:SetText("Timer|cff4fc3f7Hub|r")
	local ver = UI.Text(head, 12, C.dim)
	ver:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 2)
	local v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("TimerHub", "Version")
	ver:SetText(v and ("v" .. v) or "")

	local close = UI.Button(head, "X", 32, 28, function() win:Hide() end)
	close:SetPoint("RIGHT", -14, 0)
	local test = UI.Button(head, "Test", 80, 28, function() TH:RunTest() end)
	test:SetPoint("RIGHT", close, "LEFT", -8, 0)
	win.lock = UI.Button(head, "", 120, 28, function()
		TH:SetLocked(not TH.db.locked)
		TH:RefreshOptions()
	end, "accent")
	win.lock:SetPoint("RIGHT", test, "LEFT", -8, 0)

	-- Sidebar
	local side = CreateFrame("Frame", nil, win)
	side:SetPoint("TOPLEFT", 0, -HEAD_H)
	side:SetPoint("BOTTOMLEFT")
	side:SetWidth(SIDE_W)
	UI.Solid(side, "BACKGROUND", C.panel):SetAllPoints()
	local sep = UI.Solid(side, "BORDER", C.line)
	sep:SetWidth(1)
	sep:SetPoint("TOPRIGHT"); sep:SetPoint("BOTTOMRIGHT")
	win.navButtons = {}
	for i, page in ipairs(PAGES) do
		local b = CreateFrame("Button", nil, side)
		b:SetSize(SIDE_W, 36)
		b:SetPoint("TOPLEFT", 0, -12 - (i - 1) * 36)
		b.bg = UI.Solid(b, "BACKGROUND", C.row)
		b.bg:SetAllPoints()
		b.hover = UI.Solid(b, "BACKGROUND", C.row)
		b.hover:SetAllPoints()
		b.hover:Hide()
		b.bar = UI.Solid(b, "ARTWORK", C.accent)
		b.bar:SetWidth(3)
		b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT")
		b.text = UI.Text(b, 14)
		b.text:SetPoint("LEFT", 20, 0)
		b.text:SetText(page.label)
		b.page = page
		b:SetScript("OnEnter", function(self) self.hover:Show() end)
		b:SetScript("OnLeave", function(self) self.hover:Hide() end)
		b:SetScript("OnClick", function() SelectPage(page.key) end)
		win.navButtons[i] = b
	end

	-- Page title, description and reset
	win.title = UI.Text(win, 20, C.text)
	win.title:SetPoint("TOPLEFT", SIDE_W + PAD, -HEAD_H - 18)
	win.desc = UI.Text(win, 12, C.dim)
	win.desc:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -4)
	win.reset = UI.Button(win, "Reset page", 100, 24, function()
		if win.page and win.page.reset then win.page.reset() end
		TH:RefreshOptions(true)
	end)
	win.reset:SetPoint("TOPRIGHT", -26, -HEAD_H - 18)
	UI.Tooltip(win.reset, "Reset page", "Puts this page's settings back to the defaults (positions are kept).")

	-- Content
	win.scroll, win.child = UI.Scroll(win)
	win.scroll:SetPoint("TOPLEFT", SIDE_W + PAD, -HEAD_H - 68)
	win.scroll:SetPoint("BOTTOMRIGHT", -14, 14)
	win.child:SetWidth(CONTENT_W)
	win.container = UI.Container(win.child, CONTENT_W, 2)
	win.container.onRerender = function() win.scroll.UpdateThumb() end
	win.scroll:HookScript("OnMouseWheel", function() UI.CloseFloating() end) -- popups would drift

	win:SetScript("OnShow", function() TH:RefreshOptions(true) end)
	win:SetScript("OnHide", function() UI.CloseFloating() end)
	SelectPage(TH.optionsPage or "general")
end

-- Refresh what the open window shows (values, disabled state, header). rerender: rebuild the page.
function TH:RefreshOptions(rerender)
	if not (win and win:IsShown()) then return end
	win.lock:SetLabel(self.db.locked and "Unlock boxes" or "Lock boxes")
	if rerender then
		UI.CloseFloating() -- an open popup would keep showing old values
		win.container:Rerender()
	else
		UI.RefreshAll()
	end
end

function TH:OpenOptions(page)
	if not win then Build() end
	if win:IsShown() and not page then win:Hide() return end
	win:Show()
	if page then SelectPage(page) end
end

-- A small page in Blizzard's AddOns settings that opens the window.
function TH:InitOptions()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
	local ok, err = pcall(function()
		local panel = CreateFrame("Frame")
		local t = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
		t:SetPoint("TOPLEFT", 16, -16)
		t:SetText("TimerHub")
		local d = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
		d:SetText("TimerHub has its own settings window. You can also type /th.")
		local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
		b:SetSize(220, 28)
		b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -16)
		b:SetText("Open TimerHub settings")
		b:SetScript("OnClick", function()
			if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
			TH:OpenOptions(TH.optionsPage or "general")
		end)
		local cat = Settings.RegisterCanvasLayoutCategory(panel, "TimerHub")
		Settings.RegisterAddOnCategory(cat)
	end)
	if not ok then self:Print("Could not add TimerHub to the AddOns settings (use /th instead):", err) end
end
