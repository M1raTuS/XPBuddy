-- Core/Logic.lua: pure functions (no WoW API): progress maths, wire format, comparison.
-- Kept free of game calls so it can be tested outside the client (tests/test_logic.lua).
local _, XB = ...
XB = XB or {}

local Logic = {}
XB.Logic = Logic

Logic.PROTOCOL = 1
Logic.EPS = 0.005 -- below ~0.5% of a level we call it measurement noise

-- Progress = level + fraction of the current level. Comparable across level-ups.
function Logic.Progress(level, xp, xpMax)
  level = tonumber(level) or 0
  xp = tonumber(xp) or 0
  xpMax = tonumber(xpMax) or 0
  if xpMax > 0 then return level + math.min(xp / xpMax, 1) end
  return level
end

-- Wire format: "<proto>|<kind>|<char>|<level>|<xp>|<xpMax>"
-- kind: H = hello (please answer), R = reply, U = update.
function Logic.Encode(kind, charName, level, xp, xpMax)
  return string.format("%d|%s|%s|%d|%d|%d", Logic.PROTOCOL, kind, (charName or ""):gsub("|", ""),
    level or 0, xp or 0, xpMax or 0)
end

function Logic.Decode(text)
  if type(text) ~= "string" then return nil end
  local ver, kind, name, level, xp, xpMax = text:match("^(%d+)|(%a)|([^|]*)|(%d+)|(%d+)|(%d+)$")
  if not ver or tonumber(ver) ~= Logic.PROTOCOL then return nil end
  if kind ~= "H" and kind ~= "R" and kind ~= "U" then return nil end
  level, xp, xpMax = tonumber(level), tonumber(xp), tonumber(xpMax)
  return {
    kind = kind, name = name, level = level, xp = xp, xpMax = xpMax,
    progress = Logic.Progress(level, xp, xpMax),
  }
end

-- snap: what we saw at the end of the last shared session (nil if never); cur: what the buddy reports now.
-- -> { result = "first" | "clean" | "solo", delta = number }
function Logic.Evaluate(snap, cur)
  if not snap then return { result = "first", delta = 0 } end
  local d = cur.progress - snap.progress
  if d > Logic.EPS then return { result = "solo", delta = d } end
  return { result = "clean", delta = d }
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
