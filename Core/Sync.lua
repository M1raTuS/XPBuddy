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
-- together: we and the buddy are in one group right now (nil = unknown yet)
-- session:  { mine, his } progress when this shared session began (for the XP gap check)
S.state = { status = "idle", synced = false, buddy = nil, warnings = {}, peerVersion = nil,
            together = nil, session = nil, gapState = nil, apartAlerted = nil }

local lastHello, lastNag, lastUpdate = -1000, -1000, -1000
local updatePending = false

-- Code fingerprint: the same version of the addon must produce the same value on both machines.
local fingerprint
function S.Fingerprint()
  if not fingerprint then
    local consts = table.concat({ PREFIX, HELLO_GAP, REPLY_WAIT, NAG_GAP, UPDATE_GAP, RETRY_EVERY }, ",")
    fingerprint = Logic.Checksum(Logic.SelfTestString() .. "|" .. consts)
  end
  return fingerprint
end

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
  local ok = C.SendGameData(res, PREFIX,
    Logic.Encode(kind, UnitName("player"), level, xp, xpMax, XB.version, S.Fingerprint()))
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
    S.Alert(string.format(L.ALERT_SOLO, msg.name, F.Num(Logic.XpBetween(snap, msg, XB.db.xpTable)), F.Delta(r.delta), F.Progress(snap.progress), F.Progress(msg.progress)))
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

-- ===== versions, tampering, sanity =====

local WARN_ORDER = { "tamper", "level", "xpmax", "xp_over", "backwards", "version" }

-- One alert per kind per shared session (a new group starts clean).
local function warn(kind, short, long)
  local st = S.state
  if st.warnings[kind] then return end
  st.warnings[kind] = { short = short, long = long }
  S.Alert(XB.L.WARN_PREFIX .. ": " .. long)
  XB:Fire("STATE")
end

-- Most serious warning for the window, plus how many there are.
function S.TopWarning()
  local n, top = 0, nil
  for _, kind in ipairs(WARN_ORDER) do
    local w = S.state.warnings[kind]
    if w then n = n + 1; top = top or w.short end
  end
  return top, n
end

local function learnMine()
  local level, _, xpMax = mineTriple()
  if level > 0 and xpMax > 0 then XB.db.xpTable[level] = xpMax end
end

-- The first release spoke another dialect; all we can say about it is that it is old.
local function verifyAncient(res)
  S.state.peerVersion = "<1.0"
  warn("version", XB.L.WARN_SHORT_ANCIENT, string.format(XB.L.WARN_ANCIENT, res.charName or XB.db.buddy))
end

-- prev: the snapshot of this character from before this message.
local function verify(msg, res, prev)
  local L, F, st = XB.L, XB.Format, S.state
  st.peerVersion = msg.legacy and "<1.1" or msg.version

  if msg.legacy then
    warn("version", L.WARN_SHORT_LEGACY, string.format(L.WARN_LEGACY, msg.name))
  elseif msg.version ~= XB.version then
    warn("version", string.format(L.WARN_SHORT_VERSION, tostring(msg.version), tostring(XB.version)),
      string.format(L.WARN_VERSION, msg.name, tostring(msg.version), tostring(XB.version)))
  elseif msg.fp ~= S.Fingerprint() then
    warn("tamper", L.WARN_SHORT_TAMPER,
      string.format(L.WARN_TAMPER, msg.name, tostring(msg.version), tostring(msg.fp), S.Fingerprint()))
  end

  -- he fixed it (updated the addon / restored the files): the warning has served its purpose
  local cleared
  if not msg.legacy and msg.version == XB.version and st.warnings.version then
    st.warnings.version, cleared = nil, true
    S.Info(string.format(L.WARN_VERSION_FIXED, msg.name, tostring(msg.version)), "ok")
  end
  if not msg.legacy and msg.version == XB.version and msg.fp == S.Fingerprint() and st.warnings.tamper then
    st.warnings.tamper, cleared = nil, true
  end
  if cleared then XB:Fire("STATE") end

  -- facts the game knows by itself, whatever his addon says
  local unit = C.FindGroupUnit(res.charName or msg.name, true)
  local problems = Logic.Sanity(msg, {
    groupLevel = unit and UnitLevel(unit) or nil,
    xpTable = XB.db.xpTable,
    prevProgress = prev and prev.progress,
  })
  for _, p in ipairs(problems) do
    local long
    if p.code == "xp_over" then
      long = string.format(L.WARN_XP_OVER, msg.name, msg.xp, msg.xpMax)
    elseif p.code == "xpmax" then
      long = string.format(L.WARN_XPMAX, msg.name, msg.xpMax, msg.level, p.a)
    elseif p.code == "level" then
      -- right after a level-up the two sides can disagree for a moment: believe it only the second time
      local key = msg.level .. "/" .. p.a
      if st.levelSuspect ~= key then st.levelSuspect = key; long = nil
      else long = string.format(L.WARN_LEVEL, msg.name, msg.level, p.a) end
    elseif p.code == "backwards" then
      long = string.format(L.WARN_BACKWARDS, msg.name, F.Progress(p.a), F.Progress(msg.progress))
    end
    if long then warn(p.code, L.WARN_SHORT_FAKE, long) end
  end
  if #problems == 0 and msg.xpMax > 0 and not XB.db.xpTable[msg.level] then
    XB.db.xpTable[msg.level] = msg.xpMax -- first sight of this level: remember what it needs
  end
  -- numbers that failed the checks must never become the baseline: otherwise a lie would
  -- lower the bar for the next comparison and hide real solo levelling
  return #problems == 0
end

-- ===== XP gap inside a shared session, and following him while apart =====

local APART_STEP = 0.01   -- while he levels alone, shout again each time he gains this much more (1% of a level)

-- Progress each of us gained since this shared session began. nil when there is no session.
function S.SessionGains()
  local st = S.state
  if not (st.session and st.buddy and st.together) then return nil end
  return S.MyProgress() - st.session.mine, st.buddy.progress - st.session.his
end

-- In one group we should gain about the same. A growing gap means one of us earns outside the party.
local function checkGap()
  local st = S.state
  local threshold = XB.db.gapAlert or 0
  if threshold <= 0 then return end
  local mine, his = S.SessionGains()
  if not mine then return end
  local L, F = XB.L, XB.Format
  local function pct(d) return string.format("%+.1f%%", d * 100) end
  local diff = his - mine
  if diff >= threshold then
    if st.gapState ~= "buddy" then
      st.gapState = "buddy"
      S.Alert(string.format(L.ALERT_GAP_BUDDY, st.buddy.name, F.Delta(diff), pct(his), pct(mine)))
    end
  elseif diff <= -threshold then
    if st.gapState ~= "me" then
      st.gapState = "me"
      S.Info(string.format(L.ALERT_GAP_ME, F.Delta(-diff), st.buddy.name, pct(mine), pct(his)))
    end
  elseif math.abs(diff) < threshold / 2 then
    st.gapState = nil   -- back to even: arm the alert again
  end
  XB:Fire("STATE")
end

-- He is online but not in our group: any XP he gains now is XP he gains WITHOUT us.
-- The snapshot is left as it was when we parted, so the summary on the next regroup still works.
local function handleApart(msg, trusted)
  local st = S.state
  local snap = getSnap(msg.name)
  if not snap then
    if trusted then saveSnap(msg.name, msg.level, msg.xp, msg.xpMax) end  -- nothing to compare yet
    return
  end
  if not trusted then return end
  local d = msg.progress - snap.progress
  if d > Logic.EPS and (st.apartAlerted == nil or d - st.apartAlerted >= APART_STEP) then
    st.apartAlerted = d
    S.Alert(string.format(XB.L.ALERT_APART, msg.name, XB.Format.Num(Logic.XpBetween(snap, msg, XB.db.xpTable)), XB.Format.Delta(d)))
  end
end

local function onMessage(prefix, text, _, senderID)
  XB.Debug("BN_CHAT_MSG_ADDON prefix=%s sender=%s text='%s'", tostring(prefix), tostring(senderID), tostring(text))
  if prefix ~= PREFIX then return end

  -- only our buddy may talk to us
  local res = C.FindBuddy(XB.db.buddy)
  if not res then XB.Debug("  rejected: buddy not found among friends"); return end
  if senderID and senderID ~= res.accountID and senderID ~= res.gameAccountID then
    XB.Debug("  rejected: sender %s is neither account %s nor game account %s",
      tostring(senderID), tostring(res.accountID), tostring(res.gameAccountID))
    return
  end

  local msg = Logic.Decode(text)
  if not msg then
    if Logic.IsAncient(text) and C.IsInGroupWith(res.charName, true) then verifyAncient(res)
    else XB.Debug("  rejected: cannot decode") end
    return
  end

  -- ... inside our group, or anywhere when we follow him outside it
  local together = C.IsInGroupWith(msg.name)
  if not together and not XB.db.watchApart then
    XB.Debug("  rejected: '%s' is not in our group (watching outside the group is off)", tostring(msg.name))
    return
  end
  -- the message may carry only the first name; Battle.net knows the full one of his current character
  if res.charName and C.IsFullName(res.charName) and not C.IsFullName(msg.name)
    and C.NamesMatch(res.charName, msg.name) then
    msg.name = res.charName
  end
  XB.Debug("  accepted %s from %s: lvl %d xp %d/%d", msg.kind, msg.name, msg.level, msg.xp, msg.xpMax)

  local trusted = verify(msg, res, getSnap(msg.name))

  local st = S.state
  st.buddy = msg
  st.together = together
  if together then
    if not st.synced then
      st.synced = true
      st.session = { mine = S.MyProgress(), his = msg.progress }
      st.gapState = nil
      st.apartAlerted = nil
      firstSync(msg)
    end
    if trusted then
      saveSnap(msg.name, msg.level, msg.xp, msg.xpMax)
    else
      XB.Debug("  numbers failed the sanity checks: snapshot NOT updated")
    end
    checkGap()
    setStatus("synced")
  else
    st.synced = true
    st.session = nil
    handleApart(msg, trusted)
    setStatus("watching")
  end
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

-- Each hello gets a number; a check that belongs to an older hello must not fire during a newer handshake.
local helloId = 0

local function noReply(id)
  if id ~= helloId then return end
  XB.Debug("noReply check: synced=%s", tostring(S.state.synced))
  if S.state.synced then return end
  local res = C.FindBuddy(XB.db.buddy)
  if not res or not res.gameAccountID then return end
  if not XB.db.watchApart and not C.IsInGroupWith(res.charName, true) then return end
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
  -- leaving the shared session: the next one starts with a clean slate of warnings
  local function leave(status)
    st.synced = false
    st.warnings = {}
    st.levelSuspect = nil
    st.together, st.session, st.gapState, st.apartAlerted = nil, nil, nil, nil
    return setStatus(status)
  end
  if not XB.db.buddy or XB.db.buddy == "" then return leave("idle") end

  local res = C.FindBuddy(XB.db.buddy)
  if not res then return leave("notfriend") end
  if not res.gameAccountID then return leave("offline") end

  local together = C.IsInGroupWith(res.charName, true)
  if not together and not XB.db.watchApart then
    XB.Debug("buddy character '%s' is not in our group", tostring(res.charName))
    return leave("apart")
  end
  if st.together ~= nil and st.together ~= together then
    -- we just joined or left his group: shake hands again and compare afresh
    XB.Debug("group state changed: together=%s", tostring(together))
    lastHello = -1000   -- a real change: do not let the anti-spam gap swallow the new handshake
    st.synced = false
    st.apartAlerted = nil
    if not together then st.session = nil end
  end
  st.together = together

  if st.synced and not force then return end
  if not force and GetTime() - lastHello < HELLO_GAP then
    C.After(HELLO_GAP, function() S.Check(false) end)   -- too soon: try again when the gap has passed
    return
  end
  lastHello = GetTime()
  st.synced = false
  if S.Send("H") then
    setStatus("waiting")
    helloId = helloId + 1
    local id = helloId
    C.After(REPLY_WAIT, function() noReply(id) end)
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
  S.state.warnings = {}
  S.state.peerVersion = nil
  S.Check(true)
end

function S.Reset()
  XB.db.snaps = {}
  XB.db.lastBuddyChar = nil
  S.state.synced = false
  S.state.buddy = nil
  S.state.warnings = {}
  XB:Fire("STATE")
end

local mod = XB:NewModule("Sync")
function mod:Init()
  if not C.HasBNet() then
    XB.Print("|cffff4040" .. XB.L.NO_BNET .. "|r")
    return
  end
  C.RegisterPrefix(PREFIX)
  learnMine()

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
      learnMine()
      checkGap()
      sendUpdate()
    elseif event == "PLAYER_LEVEL_UP" then
      C.After(1, function() learnMine(); checkGap(); sendUpdate() end)
    elseif event == "PLAYER_ENTERING_WORLD" then
      learnMine()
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
