-- Run: luajit tests/test_logic.lua   (from the addon folder)
local XB = {}
assert(loadfile("Core/Logic.lua"))("XPBuddy", XB)
local L = XB.Logic

local fails, total = 0, 0
local function check(name, cond)
  total = total + 1
  if not cond then fails = fails + 1; print("FAIL: " .. name) end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Progress
check("progress mid level", near(L.Progress(10, 500, 1000), 10.5))
check("progress xpMax 0 (max level)", near(L.Progress(60, 0, 0), 60))
check("progress clamps overflow", near(L.Progress(10, 2000, 1000), 11))
check("progress nil safe", near(L.Progress(nil, nil, nil), 0))
check("level-up is monotonic", L.Progress(11, 0, 1200) > L.Progress(10, 999, 1000))

-- Wire format v2
local s = L.Encode("H", "Serega", 12, 340, 900, "1.1.0", "abc123")
check("encode shape", s == "2|H|Serega|12|340|900|1.1.0|abc123")
local m = L.Decode(s)
check("decode roundtrip", m and m.kind == "H" and m.name == "Serega" and m.level == 12 and m.xp == 340 and m.xpMax == 900)
check("decode carries version and fingerprint", m and m.version == "1.1.0" and m.fp == "abc123" and not m.legacy)
check("decode progress", m and near(m.progress, 12 + 340 / 900))
check("pipe stripped from name", L.Encode("U", "A|B", 1, 2, 3, "v", "f") == "2|U|AB|1|2|3|v|f")
check("decode empty name ok", L.Decode("2|R||5|0|100|1.1.0|ff") ~= nil)
check("decode rejects unknown protocol", L.Decode("9|H|X|1|1|1|v|f") == nil)
check("decode rejects bad kind", L.Decode("2|Z|X|1|1|1|v|f") == nil)
check("decode rejects garbage", L.Decode("hello") == nil)
check("decode rejects non-string", L.Decode(nil) == nil and L.Decode(42) == nil)
check("decode rejects negative", L.Decode("2|H|X|-1|1|1|v|f") == nil)
check("decode rejects trailing junk", L.Decode("2|H|X|1|1|1|v|f|9") == nil)

-- Older dialects
local old = L.Decode("1|R|Vasya|11|300|1100")
check("protocol 1 decodes as legacy", old and old.legacy and old.version == nil and old.name == "Vasya")
check("protocol 1 bad kind rejected", L.Decode("1|Z|Vasya|11|300|1100") == nil)
check("first release detected", L.IsAncient("H:10.5") and L.IsAncient("R:11.27") and L.IsAncient("U:60"))
check("modern message is not ancient", not L.IsAncient("2|H|X|1|1|1|v|f") and not L.IsAncient("hello") and not L.IsAncient(nil))

-- Checksum
check("checksum stable", L.Checksum("abc") == L.Checksum("abc"))
check("checksum 8 hex digits", L.Checksum("anything at all"):match("^%x%x%x%x%x%x%x%x$") ~= nil)
check("checksum differs", L.Checksum("abc") ~= L.Checksum("abd"))
check("checksum handles long input", #L.Checksum(string.rep("x", 100000)) == 8)

-- Evaluate
local snap = { progress = 10.5 }
check("first sync", L.Evaluate(nil, { progress = 10 }).result == "first")
check("clean: same", L.Evaluate(snap, { progress = 10.5 }).result == "clean")
check("clean: noise below EPS", L.Evaluate(snap, { progress = 10.50005 }).result == "clean")
check("5 kills (0.3%) already count", L.Evaluate(snap, { progress = 10.503 }).result == "solo")
check("xp between, same level", L.XpBetween({level=10,xp=500,xpMax=1000},{level=10,xp=620,xpMax=1000}) == 120)
check("xp between, level up", L.XpBetween({level=10,xp=900,xpMax=1000},{level=11,xp=50,xpMax=1100}) == 150)
check("xp between, two levels", L.XpBetween({level=10,xp=900,xpMax=1000},{level=12,xp=10,xpMax=1200},{[11]=1100}) == 1210)
local r = L.Evaluate(snap, { progress = 11.25 })
check("solo detected", r.result == "solo" and near(r.delta, 0.75))
check("clean: went backwards", L.Evaluate(snap, { progress = 9 }).result == "clean")

-- Level fallback
check("level solo", L.EvaluateLevel(10, 11) == "solo")
check("level same", L.EvaluateLevel(10, 10) == "same")
check("level unknown no snap", L.EvaluateLevel(nil, 10) == "unknown")
check("level unknown no cur", L.EvaluateLevel(10, nil) == "unknown" and L.EvaluateLevel(10, 0) == "unknown")

-- Gap / Split
check("gap sign", near(L.Gap(10, 12), 2) and near(L.Gap(12, 10), -2))
local lv, fr = L.Split(12.5)
check("split", lv == 12 and near(fr, 0.5))
lv, fr = L.Split(12.9999999999)
check("split float edge", lv == 13 or (lv == 12 and fr > 0.99))

-- Sanity: facts the game knows against what the buddy's addon claims
local function msg(level, xp, xpMax) return { level = level, xp = xp, xpMax = xpMax, progress = L.Progress(level, xp, xpMax) } end
local function codes(list) local t = {} for _, p in ipairs(list) do t[#t + 1] = p.code end return table.concat(t, ",") end
check("honest report is clean", #L.Sanity(msg(10, 500, 1000), { groupLevel = 10, xpTable = { [10] = 1000 }, prevProgress = 10.4 }) == 0)
check("no context, nothing to flag", #L.Sanity(msg(10, 500, 1000), {}) == 0 and #L.Sanity(msg(10, 500, 1000)) == 0)
check("xp above the level cap", codes(L.Sanity(msg(10, 1500, 1000), {})) == "xp_over")
check("wrong xpMax for the level", codes(L.Sanity(msg(10, 500, 900), { xpTable = { [10] = 1000 } })) == "xpmax")
check("unknown level is not flagged", #L.Sanity(msg(33, 500, 900), { xpTable = { [10] = 1000 } }) == 0)
check("level differs from the game's", codes(L.Sanity(msg(10, 500, 1000), { groupLevel = 12 })) == "level")
check("unknown group level ignored", #L.Sanity(msg(10, 500, 1000), { groupLevel = 0 }) == 0)
check("progress backwards", codes(L.Sanity(msg(10, 100, 1000), { prevProgress = 10.9 })) == "backwards")
check("tiny dip is noise", #L.Sanity(msg(10, 500, 1000), { prevProgress = 10.50005 }) == 0)
check("several problems at once", codes(L.Sanity(msg(10, 1500, 900), { groupLevel = 12, xpTable = { [10] = 1000 }, prevProgress = 12 })) == "xp_over,xpmax,level,backwards")
check("max level (xpMax 0) is not xp_over", #L.Sanity(msg(60, 0, 0), {}) == 0)

-- Fingerprint: same code -> same text; edited logic -> different text
local before = L.Checksum(L.SelfTestString())
check("self-test text is deterministic", L.SelfTestString() == L.SelfTestString())
local realEvaluate = L.Evaluate
L.Evaluate = function() return { result = "clean", delta = 0 } end   -- a "cheat": never report solo levelling
check("editing Evaluate changes the fingerprint", L.Checksum(L.SelfTestString()) ~= before)
L.Evaluate = realEvaluate
local realEps = L.EPS
L.EPS = 5                                                               -- a "cheat": huge tolerance
check("editing EPS changes the fingerprint", L.Checksum(L.SelfTestString()) ~= before)
L.EPS = realEps
local realSanity = L.Sanity
L.Sanity = function() return {} end                                     -- a "cheat": switch the checks off
check("editing Sanity changes the fingerprint", L.Checksum(L.SelfTestString()) ~= before)
L.Sanity = realSanity
check("restored code gives the original fingerprint", L.Checksum(L.SelfTestString()) == before)

print(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
