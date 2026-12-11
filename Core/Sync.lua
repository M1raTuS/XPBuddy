-- Core/Sync.lua: talks to the buddy over Battle.net, compares progress, raises alerts.
--
-- Flow: we are grouped with the buddy -> send "H" (hello) -> buddy answers "R" -> first message of a
-- session is compared with the snapshot saved at the end of the last shared session. Afterwards both
-- sides send "U" on every XP change, which keeps the snapshot fresh. No answer within REPLY_WAIT seconds
-- while the buddy is in our group means his addon is off: we shout, and fall back to comparing levels.
local _, XB = ...

local Logic, C = XB.Logic, XB.Compat

local S = {}
XB.Sync = S

local PREFIX = "XPBUDDY"
local HELLO_GAP = 5     -- min seconds between hellos
local REPLY_WAIT = 10   -- how long we wait for an answer
local NAG_GAP = 55      -- min seconds between "no addon" alerts
local UPDATE_GAP = 1    -- min seconds between XP updates we send
local RETRY_EVERY = 60  -- how often we retry while waiting / no addon

-- status: idle | notfriend | offline | apart | waiting | synced | noaddon
S.state = { status = "idle", synced = false, buddy = nil }

local lastHello, lastNag, lastUpdate = -1000, -1000, -1000
local updatePending = false

local function setStatus(status)
  S.state.status = status
  XB:Fire("STATE")
end

local function mineTriple()
  return UnitLevel("player") or 0, UnitXP("player") or 0, UnitXPMax("player") or 0
end

function S.MyProgress()
  return Logic.Progress(mineTriple())
end

-- ===== log and alerts =====

-- kind: "alert" (red), "ok" (green), "info" (default)
function S.Log(text, kind)
  if kind == true then kind = "alert" elseif not kind then kind = "info" end
  local log = XB.db.log
  table.insert(log, 1, { t = time(), text = text, kind = kind })
  while #log > 30 do table.remove(log) end
  XB:Fire("LOG")
end

function S.Info(text, kind)
  XB.Print(text)
  S.Log(text, kind or "info")
end

function S.Alert(text)
  XB.Print("|cffff4040!|r " .. text)
  S.Log(text, "alert")
  C.Banner(text, XB.db.sound)
end

function S.ClearLog()
  XB.db.log = {}
  XB:Fire("LOG")
end

-- ===== snapshots =====

-- Snapshots are keyed by the normalised full name ("vasya pupkin"), so two characters with the same
-- first name stay apart. A name that has only the first word joins the single snapshot it matches,
-- and a short key is upgraded to the full one as soon as we learn the surname.
local function resolveKey(name)
  local full = C.NormName(name)
  if full == "" then return full end
  local snaps = XB.db.snaps
  if snaps[full] then return full end

  local found, count = nil, 0
  for k, s in pairs(snaps) do
    if C.NamesMatch(s.name or k, name) then count = count + 1; found = k end
  end
  if count == 1 then
    if C.IsFullName(full) and not C.IsFullName(found) then
      snaps[full] = snaps[found]
      snaps[found] = nil
      snaps[full].name = name
      if XB.db.lastBuddyChar == found then XB.db.lastBuddyChar = full end
      return full
    end
    return found
  elseif count > 1 then
    local last = XB.db.lastBuddyChar
    if last and snaps[last] and C.NamesMatch(snaps[last].name or last, name) then return last end
  end
  return full
end

local function getSnap(name) return XB.db.snaps[resolveKey(name)] end

local function saveSnap(name, level, xp, xpMax)
  local key = resolveKey(name)
  local old = XB.db.snaps[key]
  local display = name
  -- do not lose a surname we already know
  if old and old.name and C.IsFullName(old.name) and not C.IsFullName(name) then display = old.name end
  XB.db.snaps[key] = {
    name = display, level = level, xp = xp, xpMax = xpMax,
    progress = Logic.Progress(level, xp, xpMax), t = time(),
  }
  XB.db.lastBuddyChar = key
end

-- What the UI shows about the buddy: live data if we have it, else the last snapshot.
function S.GetBuddyView()
  local live = S.state.buddy
  if live and S.state.synced then
    return { name = live.name, level = live.level, xp = live.xp, xpMax = live.xpMax, live = true }
  end
  local key = XB.db.lastBuddyChar
  local snap = key and XB.db.snaps[key]
  if snap then
    return { name = snap.name or key, level = snap.level, xp = snap.xp, xpMax = snap.xpMax, live = false, t = snap.t }
  end
end

-- ===== sending =====

function S.Send(kind)
  local res = C.FindBuddy(XB.db.buddy)
  if not res or not res.gameAccountID then
    XB.Debug("Send(%s) skipped: buddy %s", kind, res and "is not online in WoW" or "not found among friends")
    return false
  end
  local level, xp, xpMax = mineTriple()
  local ok = C.SendGameData(res, PREFIX, Logic.Encode(kind, UnitName("player"), level, xp, xpMax))
  return ok
end

local function sendUpdate()
  if not S.state.synced then return end
  local t = GetTime()
  if t - lastUpdate < UPDATE_GAP then
    -- keep the last tick of a burst: send once when the gap has passed
    if not updatePending then
      updatePending = true
      C.After(UPDATE_GAP, function() updatePending = false; sendUpdate() end)
    end
    return
  end
  lastUpdate = t
  S.Send("U")
end

-- ===== the comparison itself =====

local function firstSync(msg)
  local L, F = XB.L, XB.Format
  local snap = getSnap(msg.name)
  local r = Logic.Evaluate(snap, msg)
  local mine = S.MyProgress()

  if r.result == "first" then
    S.Info(string.format(L.ALERT_FIRST, msg.name, F.Progress(msg.progress), F.Progress(mine)))
  elseif r.result == "solo" then
    S.Alert(string.format(L.ALERT_SOLO, msg.name, F.Delta(r.delta), F.Progress(snap.progress), F.Progress(msg.progress)))
  else
    S.Info(string.format(L.ALERT_CLEAN, msg.name, F.Progress(msg.progress)), "ok")
  end

  local gap = Logic.Gap(mine, msg.progress)
  if gap > Logic.EPS then
    S.Info(string.format(L.ALERT_AHEAD, msg.name, F.Delta(gap)))
  elseif gap < -Logic.EPS then
    S.Info(string.format(L.ALERT_BEHIND, msg.name, F.Delta(-gap)))
  elseif r.result ~= "first" then
    S.Info(L.ALERT_EVEN)
  end
end

local function onMessage(prefix, text, _, senderID)
  XB.Debug("BN_CHAT_MSG_ADDON prefix=%s sender=%s text='%s'", tostring(prefix), tostring(senderID), tostring(text))
  if prefix ~= PREFIX then return end
  local msg = Logic.Decode(text)
  if not msg then XB.Debug("  rejected: cannot decode"); return end

  -- only our buddy may talk to us, and only while he is really in our group
  local res = C.FindBuddy(XB.db.buddy)
  if not res then XB.Debug("  rejected: buddy not found among friends"); return end
  if senderID and senderID ~= res.accountID and senderID ~= res.gameAccountID then
    XB.Debug("  rejected: sender %s is neither account %s nor game account %s",
      tostring(senderID), tostring(res.accountID), tostring(res.gameAccountID))
    return
  end
  if not C.IsInGroupWith(msg.name) then
    XB.Debug("  rejected: '%s' is not in our group", tostring(msg.name))
    return
  end
  -- the message may carry only the first name; Battle.net knows the full one of his current character
  if res.charName and C.IsFullName(res.charName) and not C.IsFullName(msg.name)
    and C.NamesMatch(res.charName, msg.name) then
    msg.name = res.charName
  end
  XB.Debug("  accepted %s from %s: lvl %d xp %d/%d", msg.kind, msg.name, msg.level, msg.xp, msg.xpMax)

  S.state.buddy = msg
  if not S.state.synced then
    S.state.synced = true
    firstSync(msg)
  end
  saveSnap(msg.name, msg.level, msg.xp, msg.xpMax)
  setStatus("synced")
  if msg.kind == "H" then S.Send("R") end
end

-- ===== buddy without the addon =====

local function levelFallback(res)
  local L = XB.L
  local name, level = res.charName, res.level
  if not name or not level or level <= 0 then return end
  local snap = getSnap(name)
  local verdict = Logic.EvaluateLevel(snap and snap.level, level)
  if verdict == "solo" then
    S.Alert(string.format(L.ALERT_NOADDON_LEVEL, name, snap.level, level))
  elseif verdict == "same" then
    S.Info(string.format(L.ALERT_NOADDON_SAME, level))
  end
  if not snap or level > snap.level then
    -- we only know the level, so the snapshot is the start of that level
    local key = resolveKey(name)
    XB.db.snaps[key] = { name = name, level = level, xp = 0, xpMax = 0, progress = level, t = time() }
    XB.db.lastBuddyChar = key
  else
    XB.db.lastBuddyChar = resolveKey(name)
  end
end

local function noReply()
  XB.Debug("noReply check: synced=%s", tostring(S.state.synced))
  if S.state.synced then return end
  local res = C.FindBuddy(XB.db.buddy)
  if not res or not res.gameAccountID or not C.IsInGroupWith(res.charName, true) then return end
  setStatus("noaddon")
  if GetTime() - lastNag < NAG_GAP then return end
  lastNag = GetTime()
  XB.db.noAddonCount = (XB.db.noAddonCount or 0) + 1
  S.Alert(string.format(XB.L.ALERT_NOADDON, res.charName or XB.db.buddy))
  levelFallback(res)
end

-- ===== state machine =====

-- force: ignore the hello throttle (the "Sync now" button and the retry ticker)
function S.Check(force)
  local st = S.state
  XB.Debug("Check(force=%s) buddy='%s'", tostring(force), tostring(XB.db.buddy))
  if not XB.db.buddy or XB.db.buddy == "" then st.synced = false; return setStatus("idle") end

  local res = C.FindBuddy(XB.db.buddy)
  if not res then st.synced = false; return setStatus("notfriend") end
  if not res.gameAccountID then st.synced = false; return setStatus("offline") end
  if not C.IsInGroupWith(res.charName, true) then
    XB.Debug("buddy character '%s' is not in our group", tostring(res.charName))
    st.synced = false
    return setStatus("apart")
  end

  if st.synced and not force then return end
  if not force and GetTime() - lastHello < HELLO_GAP then return end
  lastHello = GetTime()
  st.synced = false
  if S.Send("H") then
    setStatus("waiting")
    C.After(REPLY_WAIT, noReply)
  else
    XB.Debug("hello was not sent, staying in the previous status")
  end
end

local function checkSoon(delay)
  C.After(delay or 2, function() S.Check(false) end)
end

function S.SetBuddy(tag)
  XB.db.buddy = tag
  S.state.synced = false
  S.state.buddy = nil
  S.Check(true)
end

function S.Reset()
  XB.db.snaps = {}
  XB.db.lastBuddyChar = nil
  S.state.synced = false
  S.state.buddy = nil
  XB:Fire("STATE")
end

local mod = XB:NewModule("Sync")
function mod:Init()
  if not C.HasBNet() then
    XB.Print("|cffff4040" .. XB.L.NO_BNET .. "|r")
    return
  end
  C.RegisterPrefix(PREFIX)

  local f = CreateFrame("Frame")
  f:RegisterEvent("BN_CHAT_MSG_ADDON")
  f:RegisterEvent("GROUP_ROSTER_UPDATE")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("PLAYER_XP_UPDATE")
  f:RegisterEvent("PLAYER_LEVEL_UP")
  pcall(f.RegisterEvent, f, "BN_FRIEND_INFO_CHANGED")
  pcall(f.RegisterEvent, f, "BN_FRIEND_ACCOUNT_ONLINE")
  f:SetScript("OnEvent", function(_, event, ...)
    if event == "BN_CHAT_MSG_ADDON" then
      onMessage(...)
    elseif event == "PLAYER_XP_UPDATE" then
      sendUpdate()
    elseif event == "PLAYER_LEVEL_UP" then
      C.After(1, sendUpdate)
    elseif event == "PLAYER_ENTERING_WORLD" then
      checkSoon(3)
    else
      checkSoon(2)
    end
  end)

  -- while he has not answered (or has no addon) keep asking and keep nagging
  C.Ticker(RETRY_EVERY, function()
    local s = S.state.status
    if s == "waiting" or s == "noaddon" then S.Check(true) end
  end)
end
