-- TimerHub tests: plain Lua 5.1, no game needed.
-- Run from the repo root:  lua5.1 tests/run.lua
-- Only Core.lua is loaded; the few WoW API functions it touches are mocked here.

GetTime = function() return 100 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
print = print

local ns = {}
local chunk = assert(loadfile("Core.lua"))
chunk("TimerHub", ns)
local TH = ns.TH

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
	if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function Fresh(saved)
	return TH.MergeDefaults(TH.defaults, TH.Migrate(saved))
end

test("new install gets every default", function()
	local db = Fresh(nil)
	eq(db.version, TH.DB_VERSION)
	eq(db.style.font, "Friz Quadrata TT")
	eq(db.bars.timeSize, 12)
	eq(db.emph.timeSize, 16)
	eq(db.warn.showTags, true)
	eq(db.countdown.style.override, false)
	eq(#db.bars.point, 4)
end)

test("defaults are not shared with the saved table", function()
	local db = Fresh(nil)
	db.style.colors.boss[1] = 0.5
	db.bars.point[3] = 1
	eq(TH.defaults.style.colors.boss[1], 0.20)
	eq(TH.defaults.bars.point[3], 320)
end)

test("v2 settings migrate and keep layout", function()
	local v2 = {
		version = 2, font = "Expressway", texture = "Flat",
		bars = { point = { "CENTER", "CENTER", 11, -22 }, fontSize = 14, width = 300 },
		hide = { blizzTimeline = true, blizzWarnings = false },
	}
	local db = Fresh(v2)
	eq(db.version, 3)
	eq(db.style.font, "Expressway")
	eq(db.style.texture, "Flat")
	eq(db.font, nil)
	eq(db.texture, nil)
	eq(db.bars.point[3], 11)
	eq(db.bars.point[4], -22)
	eq(db.bars.width, 300)
	eq(db.bars.fontSize, 14)
	eq(db.bars.timeSize, 14, "time text follows the old font size")
	eq(db.cvarOwned.encounterTimelineEnabled, true)
	eq(db.cvarOwned.encounterWarningsEnabled, nil)
end)

test("v2 upgrade keeps the countdown name size and warning tags", function()
	local db = Fresh({ version = 2, countdown = { fontSize = 80 }, bars = { showTags = false } })
	eq(db.countdown.nameSize, 28, "name size from 0.5's 35% rule")
	eq(db.warn.showTags, false, "warning tags followed Timers in 0.5")
	local d = Fresh({ version = 2 })
	eq(d.countdown.nameSize, 15)
	eq(d.warn.showTags, true)
end)

test("a save from a newer version keeps its version number", function()
	local db = Fresh({ version = TH.DB_VERSION + 1, scale = 1.5 })
	eq(db.version, TH.DB_VERSION + 1)
	eq(db.scale, 1.5)
end)

test("very old or broken settings start over", function()
	eq(next(TH.Migrate({ version = 1, scale = 2 })), nil)
	eq(next(TH.Migrate("junk")), nil)
	eq(next(TH.Migrate({ scale = 2 })), nil)
end)

test("v3 settings pass through unchanged", function()
	local db = Fresh(nil)
	db.scale = 1.5
	local again = Fresh(db)
	eq(again, db)
	eq(again.scale, 1.5)
end)

test("reset keeps table identity and removes extra keys", function()
	local db = Fresh(nil)
	TH.db = db
	local bars, point = db.bars, db.bars.point
	db.bars.width = 999
	point[3] = 5
	TH:SetStyleOverride("bars", true)
	db.bars.style.font = "Other"
	TH:ResetSettings()
	eq(db.bars, bars, "area table kept")
	eq(db.bars.point, point, "point table kept")
	eq(db.bars.width, 240)
	eq(point[3], 320)
	eq(db.bars.style.override, false)
	eq(db.bars.style.font, nil, "override values removed")
end)

test("reset all keeps CVar ownership", function()
	local db = Fresh(nil)
	TH.db = db
	db.cvarOwned.encounterTimelineEnabled = true
	db.hide.blizzTimeline = true
	TH:ResetSettings()
	eq(db.hide.blizzTimeline, false)
	eq(db.cvarOwned.encounterTimelineEnabled, true)
end)

test("reset one area can keep its position", function()
	local db = Fresh(nil)
	TH.db = db
	db.warn.point[3], db.warn.fontSize = 77, 40
	TH:ResetSettings("warn", true)
	eq(db.warn.fontSize, 22)
	eq(db.warn.point[3], 77)
	TH:ResetSettings("warn")
	eq(db.warn.point[3], 0)
end)

test("style falls back to shared unless overridden", function()
	local db = Fresh(nil)
	TH.db = db
	db.style.font, db.style.shadow = "Shared", true
	eq(TH:Style("bars").font, "Shared")
	TH:SetStyleOverride("bars", true)
	eq(db.bars.style.font, "Shared", "override starts from the shared value")
	db.bars.style.font, db.bars.style.shadow = "Own", false
	eq(TH:Style("bars").font, "Own")
	eq(TH:Style("bars").shadow, false, "false is a real override, not a fallback")
	eq(TH:Style("emph").font, "Shared")
	TH:SetStyleOverride("bars", false)
	eq(TH:Style("bars").font, "Shared")
	eq(db.bars.style.font, "Own", "turning it off remembers the override")
end)

test("override copies tables instead of sharing them", function()
	local db = Fresh(nil)
	TH.db = db
	TH:SetStyleOverride("casts", true)
	db.casts.style.bgColor[4] = 1
	eq(db.style.bgColor[4], 0.55)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
