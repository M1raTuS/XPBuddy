-- Core/Logic.lua: pure functions (no WoW API): progress maths, wire format, comparison, sanity checks.
-- Kept free of game calls so it can be tested outside the client (tests/test_logic.lua).
local _, XB = ...
XB = XB or {}

local Logic = {}
XB.Logic = Logic

Logic.PROTOCOL = 2
Logic.EPS = 0.0001 -- 0.01% of a level: any real kill counts, only float dust is ignored

-- Progress = level + fraction of the current level. Comparable across level-ups.
function Logic.Progress(level, xp, xpMax)
  level = tonumber(level) or 0
  xp = tonumber(xp) or 0
  xpMax = tonumber(xpMax) or 0
  if xpMax > 0 then return level + math.min(xp / xpMax, 1) end
  return level
end

-- Small deterministic checksum (no bit library needed): returns 8 hex digits.
function Logic.Checksum(str)
  local h = 5381
  for i = 1, #str do
    h = (h * 33 + str:byte(i)) % 4294967296
  end
  return string.format("%08x", h)
end

-- Wire format v2: "2|<kind>|<char>|<level>|<xp>|<xpMax>|<version>|<fingerprint>"
-- kind: H = hello (please answer), R = reply, U = update.
function Logic.Encode(kind, charName, level, xp, xpMax, version, fingerprint)
  return string.format("%d|%s|%s|%d|%d|%d|%s|%s", Logic.PROTOCOL, kind, (charName or ""):gsub("|", ""),
    level or 0, xp or 0, xpMax or 0, (tostring(version or "")):gsub("|", ""), fingerprint or "")
end

-- The very first release sent "H:10.5" (kind and progress only).
function Logic.IsAncient(text)
  return type(text) == "string" and text:match("^%a:[%d%.]+$") ~= nil
end

local function finish(kind, name, level, xp, xpMax, version, fp)
  if kind ~= "H" and kind ~= "R" and kind ~= "U" then return nil end
  level, xp, xpMax = tonumber(level), tonumber(xp), tonumber(xpMax)
  return {
    kind = kind, name = name, level = level, xp = xp, xpMax = xpMax,
    version = version, fp = fp, legacy = (version == nil) or nil,
    progress = Logic.Progress(level, xp, xpMax),
  }
end

function Logic.Decode(text)
  if type(text) ~= "string" then return nil end
  local ver, kind, name, level, xp, xpMax, version, fp =
    text:match("^(%d+)|(%a)|([^|]*)|(%d+)|(%d+)|(%d+)|([^|]*)|(%x*)$")
  if ver then
    if tonumber(ver) ~= Logic.PROTOCOL then return nil end
    return finish(kind, name, level, xp, xpMax, version, fp)
  end
  -- protocol 1 (no version, no fingerprint)
  ver, kind, name, level, xp, xpMax = text:match("^(1)|(%a)|([^|]*)|(%d+)|(%d+)|(%d+)$")
  if ver then return finish(kind, name, level, xp, xpMax, nil, nil) end
  return nil
end

-- Text fed into the code fingerprint: results of the logic on fixed inputs. A copy whose logic was edited
-- (say, Evaluate always answering "clean") produces another string. This is tamper-EVIDENT against careless
-- edits, not tamper-proof: whoever reads the code can fake it.
function Logic.SelfTestString()
  local parts = {
    Logic.PROTOCOL, Logic.EPS,
    Logic.Progress(10, 5, 10), Logic.Progress(60, 0, 0), Logic.Progress(10, 20, 10),
    Logic.Evaluate(nil, { progress = 1 }).result,
    Logic.Evaluate({ progress = 10 }, { progress = 11 }).result,
    Logic.Evaluate({ progress = 10 }, { progress = 10.001 }).result,
    Logic.Evaluate({ progress = 10 }, { progress = 9 }).result,
    Logic.EvaluateLevel(10, 11), Logic.EvaluateLevel(10, 10), Logic.EvaluateLevel(nil, 5),
    Logic.Gap(10, 12),
    Logic.Split(12.5),
    #Logic.Sanity({ level = 5, xp = 99, xpMax = 10, progress = 5 }, { xpTable = { [5] = 20 }, groupLevel = 6, prevProgress = 9 }),
  }
  for i, v in ipairs(parts) do parts[i] = tostring(v) end
  return table.concat(parts, ";")
end

-- snap: what we saw at the end of the last shared session (nil if never); cur: what the buddy reports now.
-- -> { result = "first" | "clean" | "solo", delta = number }
function Logic.Evaluate(snap, cur)
  if not snap then return { result = "first", delta = 0 } end
  local d = cur.progress - snap.progress
  if d > Logic.EPS then return { result = "solo", delta = d } end
  return { result = "clean", delta = d }
end


-- Raw XP between two points (a earlier, b later). Whole levels in between are taken from the learned
-- xpTable; an unknown level falls back to b.xpMax (close enough for an alert text).
function Logic.XpBetween(a, b, xpTable)
  if not a or not b then return 0 end
  if b.level == a.level then return math.max(0, (b.xp or 0) - (a.xp or 0)) end
  if b.level < a.level then return 0 end
  local total = math.max(0, (a.xpMax or 0) - (a.xp or 0)) + (b.xp or 0)
  for l = a.level + 1, b.level - 1 do total = total + ((xpTable and xpTable[l]) or b.xpMax or 0) end
  return total
end

-- Fallback when the buddy has no addon: only the level is known (from Battle.net).
function Logic.EvaluateLevel(snapLevel, curLevel)
  if not snapLevel or not curLevel or curLevel <= 0 then return "unknown" end
  if curLevel > snapLevel then return "solo" end
  return "same"
end

-- Positive: buddy is ahead of you.
function Logic.Gap(mine, theirs)
  return theirs - mine
end

function Logic.Split(progress)
  local level = math.floor(progress + 1e-9)
  return level, progress - level
end

-- Checks the buddy's report against facts the GAME knows, independent of his addon.
-- ctx: { groupLevel = level of that player as the game shows it, xpTable = { [level] = xpMax we know },
--        prevProgress = his progress at the end of the last shared session }
-- -> list of { code = "xp_over" | "xpmax" | "level" | "backwards", a = expected / previous value }
function Logic.Sanity(msg, ctx)
  local out = {}
  ctx = ctx or {}
  if msg.xpMax > 0 and msg.xp > msg.xpMax then
    out[#out + 1] = { code = "xp_over" }
  end
  local known = ctx.xpTable and ctx.xpTable[msg.level]
  if known and msg.xpMax > 0 and msg.xpMax ~= known then
    out[#out + 1] = { code = "xpmax", a = known }
  end
  if ctx.groupLevel and ctx.groupLevel > 0 and msg.level ~= ctx.groupLevel then
    out[#out + 1] = { code = "level", a = ctx.groupLevel }
  end
  if ctx.prevProgress and msg.progress < ctx.prevProgress - Logic.EPS then
    out[#out + 1] = { code = "backwards", a = ctx.prevProgress }
  end
  return out
end
