-- TimerHub smoke test: loads the whole addon against a mocked WoW frame API, then opens the
-- settings window, clicks through every page and control, runs test mode and the display update.
-- It only catches runtime errors (nil calls, bad fields); it does not check how things look.
-- Run from the repo root:  lua5.1 tests/smoke.lua

------------------------------------------------------------------------
-- Mock API
------------------------------------------------------------------------
local noop = function() end
local frames = {}

local Methods = {}
local function NewObject(kind, parent)
	local o = { _kind = kind, _scripts = {}, _shown = true, _w = 100, _h = 20, _events = {}, _parent = parent,
		_value = 0, _min = 0, _max = 1, _text = "" }
	-- Unknown methods (capitalized, like the WoW API) are no-ops; unknown data fields stay nil.
	setmetatable(o, { __index = function(_, k)
		if Methods[k] then return Methods[k] end
		if type(k) == "string" and k:match("^%u") then return noop end
	end })
	frames[#frames + 1] = o
	return o
end
function Methods:CreateTexture() return NewObject("Texture", self) end
function Methods:CreateFontString() return NewObject("FontString", self) end
function Methods:SetSize(w, h) self._w, self._h = w, h end
function Methods:SetWidth(w) self._w = w end
function Methods:SetHeight(h) self._h = h end
function Methods:GetWidth() return self._w end
function Methods:GetHeight() return self._h end
function Methods:Show() self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end
function Methods:Hide()
	local was = self._shown
	self._shown = false
	if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Methods:SetShown(v) if v then self:Show() else self:Hide() end end
function Methods:IsShown() return self._shown end
function Methods:IsVisible()
	local o = self
	while o do if not o._shown then return false end o = o._parent end
	return true
end
function Methods:SetParent(p) self._parent = p end
function Methods:SetScript(name, fn) self._scripts[name] = fn end
function Methods:GetScript(name) return self._scripts[name] end
function Methods:HookScript(name, fn)
	local old = self._scripts[name]
	self._scripts[name] = old and function(...) old(...); fn(...) end or fn
end
function Methods:RegisterEvent(e) self._events[e] = true end
function Methods:UnregisterEvent(e) self._events[e] = nil end
function Methods:GetCenter() return 0, 0 end
function Methods:GetEffectiveScale() return 1 end
function Methods:GetFrameLevel() return 1 end
function Methods:SetFont() return true end
function Methods:GetStringWidth() return 50 end
function Methods:GetStringHeight() return 14 end
function Methods:GetStatusBarTexture() self._bar = self._bar or NewObject("Texture", self); return self._bar end
function Methods:GetVerticalScroll() return 0 end
function Methods:SetText(t) self._text = t end
function Methods:GetText() return self._text end
function Methods:HasFocus() return self._focus == true end
function Methods:SetFocus()
	if self._focus then return end
	self._focus = true
	if self._scripts.OnEditFocusGained then self._scripts.OnEditFocusGained(self) end
end
function Methods:ClearFocus()
	if not self._focus then return end
	self._focus = false
	if self._scripts.OnEditFocusLost then self._scripts.OnEditFocusLost(self) end
end
local inCombat = false
local function NoCombat(what) if inCombat then error(what .. " is protected in combat", 3) end end
function Methods:EnableKeyboard(on) self._keyboard = on and true or false end
function Methods:IsKeyboardEnabled() return self._keyboard == true end
function Methods:SetPropagateKeyboardInput(on) NoCombat("SetPropagateKeyboardInput"); self._propagate = on and true or false end
function Methods:GetPropagateKeyboardInput() return self._propagate == true end
function Methods:GetObjectType() return self._kind end
function Methods:SetValue(v) self._value = v; if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v, false) end end
function Methods:GetValue() return self._value end
function Methods:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Methods:GetChildren() return end

CreateFrame = function(kind, name, parent)
	local f = NewObject(kind, parent)
	if name then _G[name] = f end
	return f
end
UIParent = NewObject("Frame")
GetTime = function() return 1000 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
unpack = unpack
hooksecurefunc = noop
InCombatLockdown = function() return inCombat end
IsShiftKeyDown = function() return false end
MouseIsOver = function() return false end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UISpecialFrames = {}
StaticPopupDialogs = {}
StaticPopup_Show = function(name) StaticPopupDialogs[name].OnAccept() end
YES, NO = "Yes", "No"
SlashCmdList = {}
GameTooltip = NewObject("GameTooltip")
function GameTooltip:SetText(t) -- like the real one: errors on anything but a string or number
	if type(t) ~= "string" and type(t) ~= "number" then
		error("bad argument #1 to 'SetText' (Usage: self:SetText(text [, color, alpha, wrap]))", 2)
	end
	self._text = t
end
local function Hover(f) for _, name in ipairs({ "OnEnter", "OnLeave" }) do if f._scripts[name] then f._scripts[name](f) end end end
local pickerCalls = 0
ColorPickerFrame = NewObject("Frame")
function ColorPickerFrame:SetupColorPickerAndShow(info)
	pickerCalls = pickerCalls + 1
	info.swatchFunc(); info.opacityFunc(); info.cancelFunc()
end
function ColorPickerFrame:GetColorRGB() return 0.1, 0.2, 0.3 end
function ColorPickerFrame:GetColorAlpha() return 0.4 end
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = noop } end }
local cvars = { encounterTimelineEnabled = "1", encounterWarningsEnabled = "1" }
C_CVar = { GetCVar = function(k) return cvars[k] end, SetCVar = function(k, v) cvars[k] = v end }
C_Spell = { GetSpellTexture = function() return 134400 end }
C_AddOns = { GetAddOnMetadata = function() return "0.6.0" end, IsAddOnLoaded = function() return false end }
Settings = {
	RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end,
	RegisterAddOnCategory = noop,
}
-- A small LibSharedMedia so the font/texture dropdowns and the media callback are exercised
local lsmCallback
LibStub = function(name)
	if name ~= "LibSharedMedia-3.0" then return end
	return {
		Fetch = function(_, kind, n) return "path/" .. kind .. "/" .. tostring(n) end,
		List = function(_, kind) return kind == "font" and { "Friz Quadrata TT", "Expressway" } or { "Blizzard", "Flat" } end,
		RegisterCallback = function(_, _, fn) lsmCallback = fn end,
	}
end

local function Fire(event, ...)
	for _, f in ipairs(frames) do
		if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
	end
end

------------------------------------------------------------------------
-- Load the addon in toc order
------------------------------------------------------------------------
local ns = {}
for line in io.lines("TimerHub.toc") do
	if line:match("%.lua%s*$") then
		local path = line:gsub("\\", "/"):gsub("%s+$", "")
		assert(loadfile(path))("TimerHub", ns)
	end
end
local TH = ns.TH

local steps, failures = 0, 0
local function step(name, fn)
	steps = steps + 1
	local ok, err = pcall(fn)
	if not ok then failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

-- A saved 0.5 layout, to exercise the upgrade path
TimerHubDB = { version = 2, font = "Expressway", texture = "Flat", bars = { point = { "CENTER", "CENTER", 5, 6 }, fontSize = 13 },
	hide = { blizzTimeline = true } }

step("ADDON_LOADED", function() Fire("ADDON_LOADED", "TimerHub") end)
step("PLAYER_LOGIN", function() Fire("PLAYER_LOGIN") end)
step("upgrade kept the layout", function()
	assert(TH.db.style.font == "Expressway", "font")
	assert(TH.db.bars.point[3] == 5, "position")
	assert(TH.db.bars.timeSize == 13, "time size")
end)
step("media callback", function() assert(lsmCallback, "registered"); lsmCallback() end)

step("open window", function() TH:OpenOptions() end)
local win = _G.TimerHubOptions
step("window shown", function() assert(win and win:IsShown(), "window should be shown after /th") end)

-- Click every control on the current page (and inside cog popups)
-- Walks the live list by index: a toggle with "rerender" rebuilds the page in the same order.
local exercised = {}
local function Exercise(container, depth)
	local i = 0
	while i < #container.used do
		i = i + 1
		local f = container.used[i]
		local spec = f.spec
		if spec then exercised[f.kind] = (exercised[f.kind] or 0) + 1 end
		if spec then
			-- hovering anything must not error (labels can be functions)
			Hover(f); Hover(f.control); Hover(f.blocker); if f.extra then Hover(f.extra) end
			local k = f.kind
			if k == "toggle" then
				f.control._scripts.OnClick(f.control); f.control._scripts.OnClick(f.control)
			elseif k == "slider" then
				f.control._scripts.OnValueChanged(f.control, spec.max, true)
				f.control._scripts.OnValueChanged(f.control, spec.min, true)
				f.box:SetFocus()
				f.box._text = tostring(spec.max + 100) -- out of range: must clamp
				f.box._scripts.OnEnterPressed(f.box)
				assert(not f.box:HasFocus(), "Enter should clear focus")
				assert(UI_Get(spec) <= spec.max, "slider not clamped: " .. tostring(spec.text))
			elseif k == "dropdown" then
				f.control._scripts.OnClick(f.control)
				local list = _G.TimerHubDropdownList
				assert(list:IsShown(), "dropdown list")
				local b = list.buttons[#list.buttons]
				b._scripts.OnClick(b)
			elseif k == "color" then
				f.control._scripts.OnClick(f.control)
			elseif k == "input" then
				f.control:SetFocus()
				f.control._text = "42"
				f.control._scripts.OnEnterPressed(f.control)
				assert(UI_Get(spec) == 42, "input not saved on Enter: " .. tostring(spec.text))
			elseif k == "button" and not (type(spec.text) == "string" and spec.text:find("Reset all")) then
				f.control._scripts.OnClick(f.control)
			end
			if spec.cog and f.cog and depth == 0 then
				f.cog._scripts.OnClick(f.cog)
				local popup = _G.TimerHubCogPopup
				assert(popup:IsShown(), "cog popup")
				Exercise(popup.container, 1)
				popup:Hide()
			end
		end
	end
end
UI_Get = function(spec) return TH.UI.Get(spec) end

-- Start with every area's own style on, so the override fields are shown and exercised too.
for _, k in ipairs({ "bars", "emph", "casts", "warn", "countdown" }) do TH:SetStyleOverride(k, true) end
for i, b in ipairs(win.navButtons) do
	step("page " .. b.page.key, function()
		b._scripts.OnClick(b)
		assert(#win.container.used > 0, "page rendered nothing")
		Exercise(win.container, 0)
		if b.page.reset then win.reset._scripts.OnClick(win.reset) end
	end)
end

step("every control kind was exercised", function()
	for _, k in ipairs({ "toggle", "slider", "dropdown", "color", "input", "button" }) do
		assert((exercised[k] or 0) > 0, "never exercised: " .. k)
	end
	print(("exercised: %d toggles, %d sliders, %d dropdowns, %d colors, %d inputs, %d buttons"):format(
		exercised.toggle, exercised.slider, exercised.dropdown, exercised.color, exercised.input, exercised.button))
end)
step("button tooltips have their tip on the button itself", function()
	TH:OpenOptions("general")
	local found
	for _, f in ipairs(win.container.used) do
		if f.kind == "button" and f.spec and f.spec.tip then
			GameTooltip._text = nil
			f.control._scripts.OnEnter(f.control)
			assert(GameTooltip._text ~= nil, "no tooltip on button")
			found = true
		end
	end
	assert(found, "no button with a tip on General")
end)
local function FindInput(text)
	for _, f in ipairs(win.container.used) do
		if f.kind == "input" and f.spec and f.spec.text == text then return f end
	end
end
step("typed X is saved when you click elsewhere", function()
	TH:OpenOptions("warn")
	local f = assert(FindInput("X"), "X field")
	f.control:SetFocus()
	f.control._text = "250"
	Fire("GLOBAL_MOUSE_DOWN") -- click outside the field
	assert(not f.control:HasFocus(), "outside click should clear focus")
	assert(TH.db.warn.point[3] == 250, "typed X lost, got " .. tostring(TH.db.warn.point[3]))
end)
step("Esc throws a typed value away", function()
	local f = assert(FindInput("Y"), "Y field")
	local before = TH.db.warn.point[4]
	f.control:SetFocus()
	f.control._text = "999"
	f.control._scripts.OnEscapePressed(f.control)
	assert(TH.db.warn.point[4] == before, "Esc should not save")
	assert(f.control._text == tostring(before), "field should show the saved value again")
end)
step("typed X then Default position: the reset wins", function()
	local f = assert(FindInput("X"), "X field")
	f.control:SetFocus()
	f.control._text = "77"
	Fire("GLOBAL_MOUSE_DOWN") -- the click on the button takes focus first
	TH:ResetPosition("warn")
	f.control._scripts.OnEnterPressed(f.control) -- a late Enter must not bring 77 back
	assert(TH.db.warn.point[3] == TH.defaults.warn.point[3], "reset overwritten")
end)
step("dragging the Timers box updates its coordinates", function()
	TH:SetLocked(false)
	local m = TH.moverByKey.bars
	m._scripts.OnDragStart(m)
	m.label._text = ""
	m._scripts.OnUpdate(m, 0.1)
	assert(m.label._text:find("%d, %d") or m.label._text:find("0, 0"), "no live coordinates: " .. tostring(m.label._text))
	m._scripts.OnDragStop(m)
end)
step("combat releases the keyboard on the boxes", function()
	local m = TH.moverByKey.bars
	TH:SelectMover(m)
	assert(m:IsKeyboardEnabled(), "selected box should take arrow keys")
	assert(m:GetPropagateKeyboardInput(), "other keys must pass through")
	m._scripts.OnKeyDown(m, "UP") -- an arrow key stops propagation...
	Fire("PLAYER_REGEN_DISABLED")
	inCombat = true
	for _, b in ipairs(TH.movers) do
		assert(not b:IsKeyboardEnabled(), "box still takes keyboard in combat")
		assert(b:GetPropagateKeyboardInput(), "box blocks keys in combat")
	end
	m._scripts.OnKeyDown(m, "W") -- must not error in combat
	inCombat = false
	Fire("PLAYER_REGEN_ENABLED")
	assert(m:IsKeyboardEnabled(), "selected box gets the keyboard back after combat")
	TH:SetLocked(true)
end)
step("Esc in a dropdown closes only the dropdown", function()
	TH:OpenOptions("appearance")
	for _, f in ipairs(win.container.used) do
		if f.kind == "dropdown" then f.control._scripts.OnClick(f.control) break end
	end
	local list = _G.TimerHubDropdownList
	assert(list:IsShown() and list:IsKeyboardEnabled(), "list should take Esc")
	list._scripts.OnKeyDown(list, "ESCAPE")
	assert(not list:IsShown(), "Esc should close the list")
	assert(not list:GetPropagateKeyboardInput(), "Esc should not reach the window")
	assert(win:IsShown(), "window should stay open")
end)
step("style override on/off", function()
	TH:SetStyleOverride("bars", true)
	TH.db.bars.style.iconSide = "right"
	TH.db.bars.style.border = 2
	TH:ApplySettings()
	TH:SetStyleOverride("bars", false)
	TH:ApplySettings()
end)
step("position fields", function()
	TH:SetPosition("warn", 12, -34)
	assert(TH.db.warn.point[3] == 12 and TH.db.warn.point[4] == -34)
	TH:ResetPosition("warn")
	assert(TH.db.warn.point[3] == TH.defaults.warn.point[3])
end)
step("test mode + display update", function()
	TH.db.style.fill, TH.db.style.spark = "fill", true
	TH:ApplySettings()
	TH:RunTest()
	TH:RefreshDisplay()
	TH.db.style.showIcon = false
	TH.db.warn.showIcon, TH.db.countdown.showIcon = false, false
	TH:ApplySettings()
	TH:RefreshDisplay()
end)
step("CVar is restored after a reload", function()
	-- the v2 save had blizzTimeline on, so the upgrade marked it as ours
	TH.db.hide.blizzTimeline = true
	TH:ApplyBlizzard()
	assert(cvars.encounterTimelineEnabled == "0")
	TH.db.hide.blizzTimeline = false
	TH:ApplyBlizzard()
	assert(cvars.encounterTimelineEnabled == "1", "timeline CVar not restored")
end)
step("slash commands", function()
	for _, c in ipairs({ "unlock", "lock", "grid", "grid", "test", "clear", "status", "debug", "help", "reset" }) do
		SlashCmdList.TIMERHUB(c)
	end
	assert(TH.db.bars.width == TH.defaults.bars.width, "reset is live")
end)
step("reset all from the window", function()
	TH:OpenOptions("general")
	StaticPopup_Show("TIMERHUB_RESET_ALL")
end)
step("toggle closes", function()
	TH:OpenOptions()
	assert(not win:IsShown(), "second /th should close the window")
end)
step("color picker used", function() assert(pickerCalls > 0) end)

print(("%d steps, %d failed"):format(steps, failures))
os.exit(failures == 0 and 0 or 1)
