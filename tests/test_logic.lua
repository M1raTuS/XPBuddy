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

-- Wire format
local s = L.Encode("H", "Serega", 12, 340, 900)
check("encode shape", s == "1|H|Serega|12|340|900")
local m = L.Decode(s)
check("decode roundtrip", m and m.kind == "H" and m.name == "Serega" and m.level == 12 and m.xp == 340 and m.xpMax == 900)
check("decode progress", m and near(m.progress, 12 + 340 / 900))
check("pipe stripped from name", L.Encode("U", "A|B", 1, 2, 3) == "1|U|AB|1|2|3")
check("decode empty name ok", L.Decode("1|R||5|0|100") ~= nil)
check("decode rejects other protocol", L.Decode("2|H|X|1|1|1") == nil)
check("decode rejects bad kind", L.Decode("1|Z|X|1|1|1") == nil)
check("decode rejects garbage", L.Decode("hello") == nil)
check("decode rejects non-string", L.Decode(nil) == nil and L.Decode(42) == nil)
check("decode rejects negative", L.Decode("1|H|X|-1|1|1") == nil)
check("decode rejects trailing junk", L.Decode("1|H|X|1|1|1|9") == nil)

-- Evaluate
local snap = { progress = 10.5 }
check("first sync", L.Evaluate(nil, { progress = 10 }).result == "first")
check("clean: same", L.Evaluate(snap, { progress = 10.5 }).result == "clean")
check("clean: noise below EPS", L.Evaluate(snap, { progress = 10.503 }).result == "clean")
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

print(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
