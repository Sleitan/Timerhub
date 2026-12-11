-- TimerHub: widget kit for the settings window (style inspired by EllesmereUI, own colors).
-- Pages are described as data (see Options.lua). A "spec" is one control:
--   { type = "toggle"|"slider"|"dropdown"|"color"|"input"|"button", text = "Label",
--     path = "bars.width" (into TH.db) or get = fn() / set = fn(v),
--     tip, disabled = fn(), disabledTip, hidden = fn(), rerender = true, cog = { specs... },
--     slider: min, max, step; dropdown: options = { {value, label}, ... } or fn(), fontPreview;
--     color: alpha = true; button: onClick = fn() }
-- Page items: { type = "header", text } | { type = "note", text } | { spec, spec } (a two-column row)
--   | { spec, full = true } (one control across the row).
local _, ns = ...
local TH = ns.TH

local UI = {}
TH.UI = UI

-- Palette (TimerHub's own: dark slate with the addon's light blue)
local C = {
	bg       = { 0.071, 0.078, 0.094, 0.97 },
	panel    = { 0.055, 0.060, 0.074, 1 },
	header   = { 0.047, 0.051, 0.063, 1 },
	row      = { 1, 1, 1, 0.025 },
	line     = { 1, 1, 1, 0.07 },
	control  = { 0.13, 0.145, 0.175, 1 },
	hover    = { 0.17, 0.19, 0.23, 1 },
	accent   = { 0.31, 0.765, 0.969, 1 },  -- #4fc3f7
	accentDim = { 0.31, 0.765, 0.969, 0.25 },
	text     = { 0.90, 0.92, 0.95, 1 },
	dim      = { 0.58, 0.62, 0.68, 1 },
	off      = { 0.26, 0.28, 0.32, 1 },
}
UI.C = C
UI.ROW_H = 44
UI.FONT = "Fonts\\ARIALN.TTF"

------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------
function UI.Solid(parent, layer, color, sub)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
	t:SetColorTexture(unpack(color))
	return t
end

function UI.Text(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	if not fs:SetFont(UI.FONT, size or 13, "") then fs:SetFont(STANDARD_TEXT_FONT, size or 13, "") end
	fs:SetTextColor(unpack(color or C.text))
	fs:SetShadowColor(0, 0, 0, 0.8)
	fs:SetShadowOffset(1, -1)
	fs:SetWordWrap(false)
	return fs
end

-- A label or tip can be a string or a function returning one (labels that change, like
-- "Unlock boxes" / "Lock boxes"). Anything else counts as no text.
local function TextOf(v)
	if type(v) == "function" then v = v() end
	if type(v) == "function" then v = v() end
	if type(v) == "number" then v = tostring(v) end
	return type(v) == "string" and v or nil
end
UI.TextOf = TextOf

local function Tooltip(frame, title, text)
	frame:HookScript("OnEnter", function(self)
		local b = TextOf(text)
		if not b or b == "" then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(TextOf(title) or "", 1, 1, 1)
		GameTooltip:AddLine(b, nil, nil, nil, true)
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
UI.Tooltip = Tooltip

-- A thin 1px border made of four textures.
function UI.Border(f, color)
	local e = {}
	for i = 1, 4 do e[i] = UI.Solid(f, "BORDER", color or C.line) end
	e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
	e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
	e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
	e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
	f.borderEdges = e
	return e
end
local function BorderColor(f, color)
	for _, t in ipairs(f.borderEdges) do t:SetColorTexture(unpack(color)) end
end

-- Flat button. style: "accent" for the filled blue look.
function UI.Button(parent, text, w, h, onClick, style)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w or 120, h or 26)
	b.bg = UI.Solid(b, "BACKGROUND", style == "accent" and C.accentDim or C.control)
	b.bg:SetAllPoints()
	UI.Border(b, style == "accent" and C.accent or C.line)
	b.text = UI.Text(b, 13, C.text)
	b.text:SetPoint("CENTER")
	b.text:SetText(text or "")
	b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(unpack(style == "accent" and C.accentDim or C.hover)); BorderColor(self, C.accent) end)
	b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(unpack(style == "accent" and C.accentDim or C.control)); BorderColor(self, style == "accent" and C.accent or C.line) end)
	b:SetScript("OnClick", function(self, ...) if self.onClick then self.onClick(self, ...) end end)
	b.onClick = onClick
	function b:SetLabel(t) self.text:SetText(t) end
	return b
end

-- Scrolling area: returns scrollFrame, child. Mouse wheel scrolls; a thin thumb shows where you are.
function UI.Scroll(parent)
	local s = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, s)
	child:SetSize(1, 1)
	s:SetScrollChild(child)
	local thumb = UI.Solid(s, "OVERLAY", C.accentDim)
	thumb:SetWidth(3)
	local function Update()
		local h, ch = s:GetHeight(), child:GetHeight()
		local max = math.max(ch - h, 0)
		if s:GetVerticalScroll() > max then s:SetVerticalScroll(max) end
		if max <= 0 or h <= 0 then thumb:Hide() return end
		local th = math.max(h * h / ch, 24)
		thumb:ClearAllPoints()
		thumb:SetHeight(th)
		thumb:SetPoint("TOPRIGHT", s, "TOPRIGHT", -2, -(h - th) * s:GetVerticalScroll() / max)
		thumb:Show()
	end
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(child:GetHeight() - self:GetHeight(), 0)
		self:SetVerticalScroll(math.min(math.max(self:GetVerticalScroll() - delta * 60, 0), max))
		Update()
	end)
	s:SetScript("OnSizeChanged", Update)
	s.UpdateThumb = Update
	return s, child
end

------------------------------------------------------------------------
-- Reading and writing settings
------------------------------------------------------------------------
local function Resolve(path)
	local t, last = TH.db, nil
	local keys = {}
	for k in path:gmatch("[^.]+") do keys[#keys + 1] = tonumber(k) or k end
	for i = 1, #keys - 1 do t = t[keys[i]] end
	last = keys[#keys]
	return t, last
end

function UI.Get(spec)
	if spec.get then return spec.get() end
	if spec.path then
		local t, k = Resolve(spec.path)
		return t[k]
	end
end

-- deferred: the value is saved now, but restyling and refreshing the window wait for the
-- next frame, so dragging a slider restyles once per frame instead of once per step.
local pending
local function Flush()
	local p = pending
	pending = nil
	if not p then return end
	if p.apply then TH:ApplySettings() end
	UI.Changed(p.spec)
end

function UI.Set(spec, v, deferred)
	if spec.set then
		spec.set(v)
	elseif spec.path then
		local t, k = Resolve(spec.path)
		t[k] = v
	end
	if spec.onSet then spec.onSet(v) end
	if deferred then
		local first = not pending
		pending = pending or {}
		pending.spec = spec
		pending.apply = pending.apply or spec.apply ~= false
		if first then C_Timer.After(0, Flush) end
		return
	end
	if pending then pending = nil end
	if spec.apply ~= false then TH:ApplySettings() end
	UI.Changed(spec)
end

-- Containers (page content, cog popup) register here, so a change refreshes everything visible.
local containers = {}
function UI.Changed(spec)
	for _, c in ipairs(containers) do
		if c.frame:IsVisible() then
			if spec and spec.rerender then c:Rerender() else c:Refresh() end
		end
	end
end
function UI.RefreshAll() UI.Changed(nil) end

------------------------------------------------------------------------
-- Dropdown list and cog popup (one of each, shared)
------------------------------------------------------------------------
local list, popup

local function ClickOutside(frame, keep)
	frame:SetScript("OnEvent", function(self)
		if not self:IsShown() then return end
		if MouseIsOver(self) then return end
		for _, k in ipairs(keep()) do if k and k:IsVisible() and MouseIsOver(k) then return end end
		self:Hide()
	end)
	frame:HookScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	frame:HookScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
end

-- Esc closes just this floating frame, not the whole settings window. (Keyboard
-- propagation can't be changed in combat; there Esc falls through and closes everything.)
local function EscCloses(frame)
	frame:HookScript("OnShow", function(self)
		if InCombatLockdown() then return end
		self:SetPropagateKeyboardInput(true) -- every other key still reaches the game
		self:EnableKeyboard(true)
	end)
	frame:HookScript("OnHide", function(self)
		if not InCombatLockdown() then self:EnableKeyboard(false) end
	end)
	frame:SetScript("OnKeyDown", function(self, key)
		if InCombatLockdown() then return end
		if key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			self:Hide()
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
end

local LIST_ITEM_H = 22
local function GetList()
	if list then return list end
	list = CreateFrame("Frame", "TimerHubDropdownList", UIParent)
	list:SetFrameStrata("FULLSCREEN_DIALOG")
	list:SetToplevel(true)
	list:SetClampedToScreen(true)
	list:EnableMouse(true)
	UI.Solid(list, "BACKGROUND", C.panel):SetAllPoints()
	UI.Border(list, C.accentDim)
	list.scroll, list.child = UI.Scroll(list)
	list.scroll:SetPoint("TOPLEFT", 1, -1)
	list.scroll:SetPoint("BOTTOMRIGHT", -1, 1)
	list.buttons = {}
	list:Hide()
	ClickOutside(list, function() return { list.owner } end)
	EscCloses(list)
	list:HookScript("OnHide", function(self) self.owner = nil end)
	return list
end

local function OpenList(owner, spec)
	local l = GetList()
	if l:IsShown() and l.owner == owner then l:Hide() return end
	local options = type(spec.options) == "function" and spec.options() or spec.options
	local current = UI.Get(spec)
	local w = math.max(owner:GetWidth(), 160)
	l.owner = owner
	l:SetWidth(w)
	l:SetHeight(math.min(#options, 13) * LIST_ITEM_H + 2)
	l.child:SetSize(w - 2, #options * LIST_ITEM_H)
	for i, opt in ipairs(options) do
		local b = l.buttons[i]
		if not b then
			b = CreateFrame("Button", nil, l.child)
			b:SetHeight(LIST_ITEM_H)
			b.hl = UI.Solid(b, "BACKGROUND", C.hover)
			b.hl:SetAllPoints()
			b.text = UI.Text(b, 13)
			b.text:SetPoint("LEFT", 10, 0)
			b.text:SetPoint("RIGHT", -10, 0)
			b.text:SetJustifyH("LEFT")
			b:SetScript("OnEnter", function(self) self.hl:Show() end)
			b:SetScript("OnLeave", function(self) if not self.selected then self.hl:Hide() end end)
			b:SetScript("OnClick", function(self)
				l:Hide()
				UI.Set(self.spec, self.value)
			end)
			l.buttons[i] = b
		end
		b:SetPoint("TOPLEFT", 0, -(i - 1) * LIST_ITEM_H)
		b:SetPoint("RIGHT", l.child, "RIGHT")
		b.spec, b.value = spec, opt[1]
		local font = spec.fontPreview and TH:Font(opt[1]) or UI.FONT
		if not b.text:SetFont(font, 13, "") then b.text:SetFont(STANDARD_TEXT_FONT, 13, "") end
		b.text:SetText(opt[2])
		b.selected = opt[1] == current
		b.text:SetTextColor(unpack(b.selected and C.accent or C.text))
		b.hl:SetShown(b.selected)
		b:Show()
	end
	for i = #options + 1, #l.buttons do l.buttons[i]:Hide() end
	l:ClearAllPoints()
	l:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
	l:Show()
	l:Raise() -- above the cog popup when it opens from one
	-- Scroll so the current choice is visible
	for i, opt in ipairs(options) do
		if opt[1] == current then
			l.scroll:SetVerticalScroll(math.max(math.min((i - 4) * LIST_ITEM_H, #options * LIST_ITEM_H - l.scroll:GetHeight()), 0))
		end
	end
	l.scroll.UpdateThumb()
end

local function GetPopup()
	if popup then return popup end
	popup = CreateFrame("Frame", "TimerHubCogPopup", UIParent)
	popup:SetFrameStrata("FULLSCREEN_DIALOG")
	popup:SetToplevel(true)
	popup:SetClampedToScreen(true)
	popup:EnableMouse(true)
	popup:SetWidth(340)
	UI.Solid(popup, "BACKGROUND", C.panel):SetAllPoints()
	UI.Border(popup, C.accentDim)
	popup.title = UI.Text(popup, 12, C.accent)
	popup.title:SetPoint("TOPLEFT", 14, -10)
	popup.body = CreateFrame("Frame", nil, popup)
	popup.body:SetPoint("TOPLEFT", 0, -26)
	popup.body:SetSize(340, 10)
	popup.container = UI.Container(popup.body, 340, 1, 38)
	popup:Hide()
	ClickOutside(popup, function() return { popup.owner, list } end)
	EscCloses(popup)
	popup:HookScript("OnHide", function(self) self.owner = nil; if list then list:Hide() end end)
	return popup
end

local function OpenPopup(owner, spec)
	local p = GetPopup()
	if p:IsShown() and p.owner == owner then p:Hide() return end
	p.owner = owner
	p.title:SetText((TextOf(spec.text) or ""):upper())
	local items = {}
	for _, s in ipairs(spec.cog) do items[#items + 1] = { s, full = true } end
	local h = p.container:Render(items)
	p:SetHeight(h + 34)
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", owner, "BOTTOMRIGHT", 4, -4)
	p:Show()
end

function UI.CloseFloating()
	if list then list:Hide() end
	if popup then popup:Hide() end
end

------------------------------------------------------------------------
-- Controls. Each is a frame (one half of a row) with a label on the left and the control
-- on the right. Setup(spec) binds it; Refresh() reads the value and the disabled state.
------------------------------------------------------------------------
local Kinds = {}

local function Fmt(v, step)
	if type(v) ~= "number" then return "" end
	if not step or step >= 1 then return tostring(math.floor(v + 0.5)) end
	local s = ("%.2f"):format(v):gsub("0+$", ""):gsub("%.$", "")
	return s
end

local function RoundStep(v, step, min, max)
	if step and step > 0 then v = math.floor((v - min) / step + 0.5) * step + min end
	v = math.min(math.max(v, min), max)
	return tonumber(("%.2f"):format(v))
end

local function NumberBox(parent, w)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(w, 24)
	e:SetAutoFocus(false)
	if not e:SetFont(UI.FONT, 13, "") then e:SetFont(STANDARD_TEXT_FONT, 13, "") end
	e:SetTextColor(unpack(C.text))
	e:SetJustifyH("CENTER")
	e.bg = UI.Solid(e, "BACKGROUND", C.control)
	e.bg:SetAllPoints()
	UI.Border(e, C.line)
	-- A typed value is saved when the field loses focus (Enter, a click elsewhere, Tab);
	-- Esc throws it away. WoW doesn't take focus away on outside clicks, so we do that here.
	e:SetScript("OnEditFocusGained", function(self)
		self.cancel = nil
		BorderColor(self, C.accent)
		self:HighlightText()
		self:RegisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	e:SetScript("OnEditFocusLost", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		BorderColor(self, C.line)
		self:HighlightText(0, 0)
		local cancel = self.cancel
		self.cancel = nil
		if not cancel and self.commit then self.commit(tonumber(self:GetText())) end
		if self.revert then self.revert() end
	end)
	e:SetScript("OnEvent", function(self)
		if self:HasFocus() and not MouseIsOver(self) then self:ClearFocus() end
	end)
	e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	e:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
	e:SetScript("OnEscapePressed", function(self) self.cancel = true; self:ClearFocus() end)
	return e
end

Kinds.toggle = function(f)
	local sw = CreateFrame("Button", nil, f)
	sw:SetSize(36, 18)
	sw.bg = UI.Solid(sw, "BACKGROUND", C.off)
	sw.bg:SetAllPoints()
	sw.knob = UI.Solid(sw, "ARTWORK", C.text)
	sw.knob:SetSize(14, 14)
	sw:SetScript("OnClick", function() UI.Set(f.spec, not UI.Get(f.spec)) end)
	f.control = sw
	function f:Update(v)
		sw.bg:SetColorTexture(unpack(v and C.accent or C.off))
		sw.knob:ClearAllPoints()
		sw.knob:SetPoint(v and "RIGHT" or "LEFT", v and -2 or 2, 0)
	end
end

Kinds.slider = function(f)
	local box = NumberBox(f, 48)
	local s = CreateFrame("Slider", nil, f)
	s:SetOrientation("HORIZONTAL")
	s:SetSize(110, 16)
	s:SetPoint("RIGHT", box, "LEFT", -10, 0)
	s:SetObeyStepOnDrag(true)
	s:SetHitRectInsets(0, 0, -6, -6)
	local track = UI.Solid(s, "BACKGROUND", C.off)
	track:SetHeight(4)
	track:SetPoint("LEFT"); track:SetPoint("RIGHT")
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(unpack(C.text))
	thumb:SetSize(8, 16)
	s:SetThumbTexture(thumb)
	local fill = UI.Solid(s, "ARTWORK", C.accent)
	fill:SetHeight(4)
	fill:SetPoint("LEFT", track, "LEFT")
	fill:SetPoint("RIGHT", thumb, "CENTER")
	s:SetScript("OnValueChanged", function(self, v, user)
		if f.updating or not user then return end
		local spec = f.spec
		v = RoundStep(v, spec.step, spec.min, spec.max)
		box:SetText(Fmt(v, spec.step))
		if v ~= UI.Get(spec) then UI.Set(spec, v, true) end
	end)
	box.commit = function(v)
		local spec = f.spec
		if not (v and spec) then return end
		v = RoundStep(v, spec.step, spec.min, spec.max)
		if v ~= UI.Get(spec) then UI.Set(spec, v) end
	end
	box.revert = function() if f.spec then f:Refresh() end end
	f.control = s
	f.box = box
	f.extra = box
	function f:Update(v)
		local spec = self.spec
		self.updating = true
		s:SetMinMaxValues(spec.min, spec.max)
		s:SetValueStep(spec.step or 1)
		s:SetValue(v or spec.min)
		self.updating = false
		if not box:HasFocus() then box:SetText(Fmt(v, spec.step)) end
	end
end

Kinds.dropdown = function(f)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(180, 26)
	b.bg = UI.Solid(b, "BACKGROUND", C.control)
	b.bg:SetAllPoints()
	UI.Border(b, C.line)
	b.text = UI.Text(b, 13)
	b.text:SetPoint("LEFT", 10, 0)
	b.text:SetPoint("RIGHT", -24, 0)
	b.text:SetJustifyH("LEFT")
	b.arrow = b:CreateTexture(nil, "ARTWORK")
	b.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
	b.arrow:SetTexCoord(0.25, 0.75, 0.25, 0.75)
	b.arrow:SetVertexColor(unpack(C.dim))
	b.arrow:SetSize(12, 12)
	b.arrow:SetPoint("RIGHT", -8, 0)
	b:SetScript("OnEnter", function(self) BorderColor(self, C.accent) end)
	b:SetScript("OnLeave", function(self) BorderColor(self, C.line) end)
	b:SetScript("OnClick", function(self) OpenList(self, f.spec) end)
	f.control = b
	function f:Update(v)
		local spec = self.spec
		local options = type(spec.options) == "function" and spec.options() or spec.options
		local label = v ~= nil and tostring(v) or ""
		for _, o in ipairs(options) do if o[1] == v then label = o[2] end end
		local font = spec.fontPreview and v and TH:Font(v) or UI.FONT
		if not b.text:SetFont(font, 13, "") then b.text:SetFont(STANDARD_TEXT_FONT, 13, "") end
		b.text:SetText(label)
	end
end

Kinds.color = function(f)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(40, 20)
	UI.Solid(b, "BACKGROUND", { 0, 0, 0, 1 }):SetAllPoints()
	-- checker behind the swatch so opacity is visible
	local chk = b:CreateTexture(nil, "BORDER")
	chk:SetTexture("Interface\\Buttons\\WHITE8x8")
	chk:SetVertexColor(0.35, 0.35, 0.35)
	chk:SetPoint("TOPLEFT", 1, -1); chk:SetPoint("BOTTOMRIGHT", -1, 1)
	b.swatch = b:CreateTexture(nil, "ARTWORK")
	b.swatch:SetPoint("TOPLEFT", 1, -1); b.swatch:SetPoint("BOTTOMRIGHT", -1, 1)
	b:SetScript("OnClick", function()
		local spec = f.spec
		local c = UI.Get(spec)
		local r, g, bl, a = c[1], c[2], c[3], c[4] or 1
		local function Apply(nr, ng, nb, na)
			local v = { nr, ng, nb }
			if spec.alpha then v[4] = na end
			UI.Set(spec, v)
		end
		ColorPickerFrame:SetupColorPickerAndShow({
			r = r, g = g, b = bl, opacity = a, hasOpacity = spec.alpha and true or false,
			swatchFunc = function()
				local nr, ng, nb = ColorPickerFrame:GetColorRGB()
				Apply(nr, ng, nb, ColorPickerFrame:GetColorAlpha())
			end,
			opacityFunc = function()
				local nr, ng, nb = ColorPickerFrame:GetColorRGB()
				Apply(nr, ng, nb, ColorPickerFrame:GetColorAlpha())
			end,
			cancelFunc = function() Apply(r, g, bl, a) end,
		})
	end)
	f.control = b
	function f:Update(v)
		if type(v) == "table" then b.swatch:SetColorTexture(v[1], v[2], v[3], v[4] or 1) end
	end
end

Kinds.input = function(f)
	local e = NumberBox(f, 70)
	e.commit = function(v)
		if v and f.spec and v ~= UI.Get(f.spec) then UI.Set(f.spec, v) end
	end
	e.revert = function() if f.spec then f:Refresh() end end
	f.control = e
	function f:Update(v)
		if not e:HasFocus() then e:SetText(Fmt(v, 1)) end
	end
end

Kinds.button = function(f)
	local b = UI.Button(f, "", 160, 26, function() if f.spec.onClick then f.spec.onClick() end; TH:RefreshOptions() end)
	f.control = b
	f.noLabel = true -- the button carries its own text
	function f:Update()
		local t = self.spec.text
		b:SetLabel(type(t) == "function" and t() or t)
		b:SetWidth(math.max(b.text:GetStringWidth() + 32, 120))
	end
end

local function NewControl(kind, parent)
	local f = CreateFrame("Frame", nil, parent)
	f.kind = kind
	f.label = UI.Text(f, 13)
	f.label:SetPoint("LEFT", 16, 0)
	f.label:SetJustifyH("LEFT")
	Kinds[kind](f)
	if f.noLabel then
		f.control:SetPoint("LEFT", 16, 0)
	elseif f.extra then
		f.extra:SetPoint("RIGHT", -16, 0) -- the control is anchored to its extra part (slider -> number box)
	else
		f.control:SetPoint("RIGHT", -16, 0)
	end
	f.label:SetPoint("RIGHT", f.control, "LEFT", -8, 0)
	-- cog button (sub-options popup)
	f.cog = CreateFrame("Button", nil, f)
	f.cog:SetSize(18, 18)
	f.cog.icon = f.cog:CreateTexture(nil, "ARTWORK")
	f.cog.icon:SetAllPoints()
	f.cog.icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
	f.cog.icon:SetVertexColor(unpack(C.dim))
	f.cog:SetScript("OnEnter", function(self) self.icon:SetVertexColor(unpack(C.accent)) end)
	f.cog:SetScript("OnLeave", function(self) self.icon:SetVertexColor(unpack(C.dim)) end)
	f.cog:SetScript("OnClick", function(self) OpenPopup(self, f.spec) end)
	-- Blocker: covers the control while disabled, and explains why on hover.
	f.blocker = CreateFrame("Frame", nil, f)
	f.blocker:SetAllPoints()
	f.blocker:SetFrameLevel(f:GetFrameLevel() + 10)
	f.blocker:EnableMouse(true)
	Tooltip(f.blocker, function() return f.spec and f.spec.text end,
		function() return f.spec and (f.spec.disabledTip or f.spec.tip) end)
	-- Tooltip on the label area
	f:EnableMouse(true)
	local function Title() return f.spec and TextOf(f.spec.text) end
	local function Tip() return f.spec and f.spec.tip end
	Tooltip(f, Title, Tip)
	Tooltip(f.control, Title, Tip)
	if f.extra then Tooltip(f.extra, Title, Tip) end

	function f:Setup(spec)
		self.spec = spec
		local t = spec.text
		self.label:SetText(not self.noLabel and (type(t) == "function" and t() or t) or "")
		self.cog:SetShown(spec.cog ~= nil)
		self.cog:ClearAllPoints()
		self.cog:SetPoint("RIGHT", self.control, "LEFT", -8, 0)
		if not self.noLabel then -- the label ends before the cog (or the control)
			self.label:ClearAllPoints()
			self.label:SetPoint("LEFT", 16, 0)
			self.label:SetPoint("RIGHT", spec.cog and self.cog or self.control, "LEFT", -8, 0)
		end
		self:Refresh()
	end
	function f:Refresh()
		local spec = self.spec
		if not spec then return end
		self:Update(UI.Get(spec))
		local off = spec.disabled and spec.disabled() or false
		self.blocker:SetShown(off)
		self:SetAlpha(off and 0.4 or 1)
	end
	return f
end

------------------------------------------------------------------------
-- Container: lays out page items into rows, with pooled controls.
------------------------------------------------------------------------
local Container = {}
Container.__index = Container

function UI.Container(frame, width, cols, rowH)
	local c = setmetatable({ frame = frame, width = width, cols = cols or 2, rowH = rowH or UI.ROW_H,
		pools = {}, used = {}, items = nil }, Container)
	containers[#containers + 1] = c
	return c
end

function Container:Acquire(kind)
	local pool = self.pools[kind]
	if not pool then pool = {}; self.pools[kind] = pool end
	local f = tremove(pool)
	if not f then
		if kind == "row" then
			f = CreateFrame("Frame", nil, self.frame)
			f.bg = UI.Solid(f, "BACKGROUND", C.row)
			f.bg:SetAllPoints()
		elseif kind == "header" then
			f = CreateFrame("Frame", nil, self.frame)
			f.text = UI.Text(f, 12, C.accent)
			f.text:SetPoint("BOTTOMLEFT", 2, 8)
			f.line = UI.Solid(f, "ARTWORK", C.line)
			f.line:SetHeight(1)
			f.line:SetPoint("BOTTOMLEFT", 0, 2); f.line:SetPoint("BOTTOMRIGHT", 0, 2)
		elseif kind == "note" then
			f = CreateFrame("Frame", nil, self.frame)
			f.text = UI.Text(f, 12, C.dim)
			f.text:SetWordWrap(true)
			f.text:SetJustifyH("LEFT")
			f.text:SetPoint("TOPLEFT", 4, -4)
			f.text:SetPoint("RIGHT", -4, 0)
		else
			f = NewControl(kind, self.frame)
		end
	end
	f.poolKind = kind
	f:SetParent(self.frame)
	self.used[#self.used + 1] = f
	f:Show()
	return f
end

function Container:Release()
	for _, f in ipairs(self.used) do
		f:Hide()
		f:ClearAllPoints()
		f.spec = nil
		tinsert(self.pools[f.poolKind], f)
	end
	wipe(self.used)
end

local function Hidden(spec) return spec and spec.hidden and spec.hidden() end

-- Lays out items; returns the total height.
function Container:Render(items)
	self:Release()
	self.items = items
	local y, W, rowH = 0, self.width, self.rowH
	local stripe = 0
	for _, item in ipairs(items) do
		if item.type == "header" then
			if not Hidden(item) then
				local h = self:Acquire("header")
				h:SetSize(W, 34)
				h:SetPoint("TOPLEFT", 0, -y - (y > 0 and 10 or 0))
				h.text:SetText(item.text:upper())
				y = y + 34 + (y > 0 and 10 or 0)
				stripe = 0
			end
		elseif item.type == "note" then
			if not Hidden(item) then
				local n = self:Acquire("note")
				n:SetWidth(W)
				n.text:SetText(item.text)
				local h = math.max(n.text:GetStringHeight(), 14) + 10
				n:SetHeight(h)
				n:SetPoint("TOPLEFT", 0, -y)
				y = y + h
			end
		else
			local specs = {}
			for _, s in ipairs(item) do if not Hidden(s) then specs[#specs + 1] = s end end
			-- In a one-column container, or for "full" rows, each control gets the whole width.
			local perRow = (self.cols == 1 or item.full) and 1 or 2
			for i = 1, #specs, perRow do
				local row = self:Acquire("row")
				row:SetSize(W, rowH)
				row:SetPoint("TOPLEFT", 0, -y)
				row.bg:SetShown(stripe % 2 == 0)
				stripe = stripe + 1
				for j = 0, perRow - 1 do
					local spec = specs[i + j]
					if spec then
						local f = self:Acquire(spec.type)
						f:SetSize(W / perRow, rowH)
						f:SetPoint("TOPLEFT", row, "TOPLEFT", j * W / perRow, 0)
						f:SetFrameLevel(row:GetFrameLevel() + 1)
						f.blocker:SetFrameLevel(f:GetFrameLevel() + 10)
						f.cog:SetFrameLevel(f:GetFrameLevel() + 2)
						f:Setup(spec)
					end
				end
				y = y + rowH
			end
		end
	end
	self.frame:SetHeight(math.max(y, 1))
	return y
end

function Container:Refresh()
	for _, f in ipairs(self.used) do if f.Refresh then f:Refresh() end end
end

function Container:Rerender()
	if self.items then self:Render(self.items) end
	if self.onRerender then self.onRerender() end
end
