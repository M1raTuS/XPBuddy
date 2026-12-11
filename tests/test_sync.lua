-- Run: luajit tests/test_sync.lua   (from the addon folder)
-- Loads Core/* against a mocked WoW API and plays the whole buddy protocol.

local out = print
local fails, total = 0, 0
local function check(name, cond)
  total = total + 1
  if not cond then fails = fails + 1; out("FAIL: " .. name) end
end

-- ---------- mock WoW ----------
local now, timers, sent, printed, frames = 1000, {}, {}, {}, {}
local world = {
  me = { name = "Serega", level = 10, xp = 500, xpMax = 1000 },
  grouped = { Vasya = true },           -- who is in our party
  friend = { battleTag = "Vasya#1234", bnetAccountID = 7, online = true, gameAccountID = 70,
             charName = "Vasya", level = 10 },
}
function GetTime() return now end
function GetLocale() return "enUS" end
time = function() return 1700000000 + now end
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end printed[#printed+1] = table.concat(t, " ") end
function UnitName(u) if u == "player" then return world.me.name end local n = u:match("^party(%d)$"); if n then local i = 0; for name in pairs(world.grouped) do i = i + 1; if i == tonumber(n) then return name end end end end
function UnitLevel(u) if u == "player" then return world.me.level end return (world.partyLevels and world.partyLevels[UnitName(u)]) or 0 end
function UnitXP() return world.me.xp end
function UnitXPMax() return world.me.xpMax end
function IsInGroup() return next(world.grouped) ~= nil end
function IsInRaid() return false end
function GetNumGroupMembers() local c = 0 for _ in pairs(world.grouped) do c = c + 1 end return c + 1 end
function BNGetNumFriends() return 1, 1 end
function PlaySound() end
C_BattleNet = {
  GetFriendAccountInfo = function(i)
    local f = world.friend
    return { battleTag = f.battleTag, bnetAccountID = f.bnetAccountID,
      gameAccountInfo = { isOnline = f.online, clientProgram = f.client or "WoW", gameAccountID = f.gameAccountID,
                          characterName = f.charName, characterLevel = f.level } }
  end,
  SendGameData = function(id, prefix, data) sent[#sent+1] = { id = id, prefix = prefix, data = data } end,
}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end }
C_Timer = {
  After = function(sec, fn) timers[#timers+1] = { at = now + sec, fn = fn } end,
  NewTicker = function(sec, fn) timers[#timers+1] = { at = now + sec, fn = fn, every = sec } end,
}
local function advance(sec)
  local target = now + sec
  while true do
    local nextT, idx
    for i, t in ipairs(timers) do if t.at <= target and (not nextT or t.at < nextT) then nextT, idx = t.at, i end end
    if not idx then break end
    local t = timers[idx]
    now = t.at
    if t.every then t.at = t.at + t.every else table.remove(timers, idx) end
    t.fn()
  end
  now = target
end
function CreateFrame()
  local f = { events = {} }
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:SetScript(name, fn) self[name] = fn end
  frames[#frames+1] = f
  return f
end

-- ---------- load addon ----------
local XB = {}
for _, file in ipairs { "Init", "Logic", "DB", "Locale", "Compat", "Sync" } do
  assert(loadfile("Core/" .. file .. ".lua"))("XPBuddy", XB)
end
frames[1].OnEvent(frames[1], "ADDON_LOADED", "XPBuddy")

local bnFrame
for _, f in ipairs(frames) do if f.events.BN_CHAT_MSG_ADDON then bnFrame = f end end
check("event frame registered", bnFrame ~= nil)
XB.db.watchApart = false   -- sections 1-9 test the in-group behaviour; section 10 turns watching on
XB.db.gapAlert = 0         -- the XP gap alert has its own section

local S, Logic = XB.Sync, XB.Logic
local function encV(kind, name, level, xp, xpMax, version, fp) return Logic.Encode(kind, name, level, xp, xpMax, version, fp) end
local function enc(kind, name, level, xp, xpMax) return encV(kind, name, level, xp, xpMax, XB.version, S.Fingerprint()) end
local function deliver(text, sender)
  bnFrame.OnEvent(bnFrame, "BN_CHAT_MSG_ADDON", "XPBUDDY", text, "WHISPER", sender or 7)
end
local function lastSent() return sent[#sent] and Logic.Decode(sent[#sent].data) end
local function alerts() local n = 0 for _, e in ipairs(XB.db.log) do if e.kind == "alert" then n = n + 1 end end return n end

-- ---------- scenarios ----------
-- 0. no buddy set
S.Check(true)
check("idle without buddy", S.state.status == "idle")

-- 1. first ever session: buddy answers
S.SetBuddy("Vasya#1234")
check("hello sent", lastSent() and lastSent().kind == "H")
check("hello goes to the game account", sent[#sent].id == 70)
check("hello carries my progress", lastSent().name == "Serega" and lastSent().level == 10 and lastSent().xp == 500)
check("status waiting", S.state.status == "waiting")
deliver(enc("R", "Vasya", 10, 500, 1000))
check("synced after reply", S.state.status == "synced" and S.state.synced)
check("snapshot saved", XB.db.snaps.vasya and math.abs(XB.db.snaps.vasya.progress - 10.5) < 1e-6)
check("first sync is not an alert", alerts() == 0)

-- 2. in-session updates keep the snapshot fresh, never alert
advance(2)
deliver(enc("U", "Vasya", 10, 700, 1000))
check("update refreshes snapshot", math.abs(XB.db.snaps.vasya.progress - 10.7) < 1e-6)
check("no alert on update", alerts() == 0)

-- 3. his hello gets an answer
local before = #sent
deliver(enc("H", "Vasya", 10, 700, 1000))
check("reply to hello", #sent == before + 1 and lastSent().kind == "R")

-- 4. group disbands, then he levels alone
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
check("apart when not grouped", S.state.status == "apart" and not S.state.synced)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
check("new hello on regroup", lastSent().kind == "H")
deliver(enc("R", "Vasya", 11, 300, 1100))
check("solo levelling raises an alert", alerts() == 1)
check("alert names the culprit", XB.db.log[1].text:find("Vasya", 1, true) ~= nil)
check("snapshot moved forward", XB.db.snaps.vasya.level == 11)

-- 5. clean session: nothing gained alone
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
deliver(enc("R", "Vasya", 11, 300, 1100))
check("clean session: still one alert", alerts() == 1)

-- 6. spoofing: stranger / not in group / garbage
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
local snapBefore = XB.db.snaps.vasya.progress
deliver(enc("R", "Vasya", 40, 0, 1000), 999)       -- wrong sender
check("wrong sender ignored", XB.db.snaps.vasya.progress == snapBefore and not S.state.synced)
deliver(enc("R", "Stranger", 40, 0, 1000))          -- not in our group
check("non-group character ignored", XB.db.snaps.stranger == nil)
deliver("garbage")
check("garbage ignored", not S.state.synced)

-- 7. buddy in group WITHOUT addon: no reply -> shout + level fallback
world.friend.level = 12
advance(11)
check("noaddon status", S.state.status == "noaddon")
check("noaddon counted", XB.db.noAddonCount == 1)
check("noaddon + level-up alerts", alerts() == 3)     -- solo(1) + noaddon + level fallback
check("level snapshot updated", XB.db.snaps.vasya.level == 12)
advance(30)
check("nag is throttled", XB.db.noAddonCount == 1)
advance(40)
check("retry resends hello", lastSent().kind == "H")
advance(70)
check("nag repeats after a minute", XB.db.noAddonCount == 2)

-- 7b. Classic-family clients report a suffixed program id
world.friend.client = "WoWC"
S.Check(true)
check("WoW-family client id accepted", S.state.status ~= "offline" and S.state.status ~= "notfriend")
world.friend.client = "BSAp"
S.Check(true)
check("Battle.net app only counts as offline", S.state.status == "offline")
world.friend.client = nil

-- 7c. name quirks: realm suffix, case, non-breaking space; and a duo with a different name
world.friend.charName = "Va\194\160sya-Realm"
world.grouped = { ["va sya"] = true }
S.Check(true)
check("nbsp/case/realm tolerated", S.state.status == "waiting")
world.friend.charName = "Totally Different"
world.grouped = { Vasya = true }
S.Check(true)
check("duo accepted despite name mismatch", S.state.status == "waiting" or S.state.status == "synced" or S.state.status == "noaddon")
world.friend.charName = "Vasya"

-- 7d. Forever names: Battle.net says "Vasya Pupkin", the group says "Vasya"; three players, no duo shortcut
world.friend.charName = "Vasya Pupkin"
world.grouped = { Vasya = true, Petya = true }
S.Check(true)
check("surname: first-word match in a 3-man group", S.state.status == "waiting")
world.grouped = { Kolya = true, Petya = true }
S.Check(true)
check("surname: stranger group is not the buddy", S.state.status == "apart")
world.friend.charName = "Vasya"
world.grouped = { Vasya = true }

-- 7e. two alts with the same first name keep separate snapshots
world.friend.charName = "Vasya Pupkin"
world.grouped = { Vasya = true }
world.me.level = 10
S.Check(true)
deliver(enc("R", "Vasya", 20, 100, 1000))
check("short name promoted to the full Battle.net name", XB.db.snaps["vasya pupkin"] and XB.db.snaps["vasya pupkin"].name == "Vasya Pupkin")
check("old short snapshot upgraded, not duplicated", XB.db.snaps.vasya == nil)
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.friend.charName = "Vasya Ivanov"
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
local alertsBefore = alerts()
deliver(enc("R", "Vasya", 5, 0, 500))
check("second alt gets its own snapshot", XB.db.snaps["vasya ivanov"] ~= nil and XB.db.snaps["vasya pupkin"].level == 20)
check("new alt is a first sync, not an alert", alerts() == alertsBefore)
world.friend.charName = "Vasya"
world.grouped = { Vasya = true }

-- 8. offline / not a friend
world.friend.online = false
bnFrame.OnEvent(bnFrame, "BN_FRIEND_INFO_CHANGED"); advance(3)
check("offline status", S.state.status == "offline")
world.friend.battleTag = "Other#1"
S.Check(true)
check("not a friend status", S.state.status == "notfriend")


-- 9. versions, tampering, sanity ------------------------------------------------------------
world.friend.battleTag, world.friend.online, world.friend.charName, world.friend.client = "Vasya#1234", true, "Vasya", nil
world.partyLevels = nil
local function newSession()
  world.grouped = {}
  bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
  world.grouped = { Vasya = true }
  bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
end
local function warnings() local n = 0 for _ in pairs(S.state.warnings) do n = n + 1 end return n end

newSession()
-- start section 9 from clean snapshots (earlier scenarios fed the mock inconsistent levels on purpose)
XB.db.snaps, XB.db.lastBuddyChar = {}, nil
newSession()
deliver(enc("R", "Vasya", 11, 300, 1100))
check("same version, same code: no warnings", warnings() == 0 and S.state.peerVersion == XB.version)

-- different version
newSession()
check("warnings reset after leaving the group", warnings() == 0)
deliver(encV("R", "Vasya", 11, 300, 1100, "0.9.0", S.Fingerprint()))
check("version mismatch shouted", S.state.warnings.version ~= nil and S.state.peerVersion == "0.9.0")
local a = alerts()
deliver(encV("U", "Vasya", 11, 310, 1100, "0.9.0", S.Fingerprint()))
check("same warning is not repeated", alerts() == a)
check("window gets a short text", select(1, S.TopWarning()) ~= nil and select(2, S.TopWarning()) == 1)

-- same version, different code fingerprint = edited addon
newSession()
deliver(encV("R", "Vasya", 11, 300, 1100, XB.version, "deadbeef"))
check("edited code shouted", S.state.warnings.tamper ~= nil and S.state.warnings.version == nil)
check("tamper outranks other warnings", select(1, S.TopWarning()) == XB.L.WARN_SHORT_TAMPER)

-- old dialects
newSession()
deliver("1|R|Vasya|11|300|1100")
check("protocol 1 reported as old", S.state.warnings.version ~= nil and S.state.peerVersion == "<1.1")
newSession()
deliver("R:11.27")
check("first release reported", S.state.warnings.version ~= nil and S.state.peerVersion == "<1.0")

-- numbers that contradict the game
newSession()
deliver(enc("R", "Vasya", 11, 2000, 1100))
check("xp above max is fake", S.state.warnings.xp_over ~= nil)
newSession()
deliver(enc("R", "Vasya", 11, 300, 999))
check("wrong xpMax for a known level is fake", S.state.warnings.xpmax ~= nil)

world.partyLevels = { Vasya = 12 }
newSession()
deliver(enc("R", "Vasya", 11, 300, 1100))
check("level mismatch needs a second look (level-up lag)", S.state.warnings.level == nil)
deliver(enc("U", "Vasya", 11, 310, 1100))
check("level mismatch confirmed", S.state.warnings.level ~= nil)
world.partyLevels = nil

-- a lie must not become the new baseline
newSession()
local snapBefore = XB.db.snaps.vasya.progress
deliver(enc("R", "Vasya", 10, 0, 1000))   -- progress 10.0 is BELOW the saved 11.x
check("backwards progress is fake", S.state.warnings.backwards ~= nil)
check("fake numbers do not overwrite the snapshot", XB.db.snaps.vasya.progress == snapBefore)

-- the baseline survives the lie: real solo levelling is still caught next time
newSession()

deliver(enc("R", "Vasya", 13, 100, 1300))
local caught = false
for i = 1, 4 do local e = XB.db.log[i]; if e and e.kind == "alert" and e.text:find("WITHOUT", 1, true) then caught = true end end
check("real solo levelling still caught after a lie", caught and S.state.warnings.backwards == nil)

-- /xb status needs the fingerprint to be a stable 8-digit value
check("fingerprint is 8 hex digits", S.Fingerprint():match("^%x%x%x%x%x%x%x%x$") ~= nil)


-- 10. following him outside the group; XP gap inside a session --------------------------------
XB.db.watchApart = true
XB.db.gapAlert = 0.10
XB.db.snaps, XB.db.lastBuddyChar, XB.db.log = {}, nil, {}
world.partyLevels = nil
world.me.level, world.me.xp, world.me.xpMax = 10, 500, 1000          -- progress 10.5
world.friend.battleTag, world.friend.online, world.friend.charName, world.friend.client = "Vasya#1234", true, "Vasya", nil
world.friend.level = 10
local function countLog(sub)
  local n = 0
  for _, e in ipairs(XB.db.log) do if e.text:find(sub, 1, true) then n = n + 1 end end
  return n
end
local function part()
  world.grouped = {}
  bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
end
local function regroup()
  world.grouped = { Vasya = true }
  bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
end

part(); regroup()
deliver(enc("R", "Vasya", 10, 500, 1000))
local gm, gh = S.SessionGains()
check("session starts level", gm and gh and math.abs(gm) < 1e-9 and math.abs(gh) < 1e-9)
check("synced while grouped", S.state.status == "synced" and S.state.together == true)

-- he earns XP and I do not: the gap alert fires once
deliver(enc("U", "Vasya", 10, 700, 1000))
check("gap alert when he gains more", countLog("more than you") == 1)
deliver(enc("U", "Vasya", 10, 750, 1000))
check("gap alert is not repeated", countLog("more than you") == 1)
-- I catch up: the alert is armed again
world.me.xp = 750
bnFrame.OnEvent(bnFrame, "PLAYER_XP_UPDATE")
deliver(enc("U", "Vasya", 10, 750, 1000))
deliver(enc("U", "Vasya", 10, 950, 1000))
check("gap alert fires again after catching up", countLog("more than you") == 2)
-- I run ahead: friendly note only
world.me.level, world.me.xp, world.me.xpMax = 11, 500, 1100   -- I jump a whole level ahead
bnFrame.OnEvent(bnFrame, "PLAYER_XP_UPDATE")
check("note when I gain more", countLog("you gained") == 1)
check("that note is not an alert", XB.db.log[1].kind == "info")
-- switching it off
XB.db.gapAlert = 0
local before = countLog("more than you")
deliver(enc("U", "Vasya", 10, 960, 1000))
check("gap alert off", countLog("more than you") == before)
XB.db.gapAlert = 0.10

-- we part: his XP now is XP without us
local snapAtParting = XB.db.snaps.vasya.progress
part()
check("hello sent while apart", lastSent().kind == "H" and S.state.together == false)
deliver(enc("R", "Vasya", 10, 990, 1000))
check("watching status while apart", S.state.status == "watching")
local base = countLog("since you parted")
check("gain while apart is shouted", base == 1)
deliver(enc("U", "Vasya", 10, 995, 1000))
check("small extra gain is not re-shouted", countLog("since you parted") == base)
deliver(enc("U", "Vasya", 11, 400, 1100))
check("big extra gain is shouted again", countLog("since you parted") == base + 1)
check("snapshot stays at the moment we parted", XB.db.snaps.vasya.progress == snapAtParting)

-- we meet again: the summary compares with the moment we parted
regroup()
check("new handshake on regroup", lastSent().kind == "H")
deliver(enc("R", "Vasya", 11, 450, 1100))
check("summary on regroup", countLog("WITHOUT you (was") >= 1)
check("snapshot moves on once together", XB.db.snaps.vasya.progress > snapAtParting)

-- watching outside the group switched off: apart means ignored
XB.db.watchApart = false
part()
check("apart status when not watching", S.state.status == "apart")
local alertsBefore = countLog("since you parted")
deliver(enc("U", "Vasya", 12, 0, 1200))
check("messages outside the group ignored when not watching", countLog("since you parted") == alertsBefore and S.state.status == "apart")


-- 11. the version warning goes away once he updates -------------------------------------------
XB.db.watchApart = true
regroup()
local oldMsg = enc("U", "Vasya", 12, 10, 1200):gsub("|[^|]*|[^|]*$", "|0.9.0|deadbeef")
deliver(oldMsg)
check("version warning raised", S.state.warnings.version ~= nil)
deliver(enc("U", "Vasya", 12, 20, 1200))
check("version warning cleared after he updates", S.state.warnings.version == nil and select(2, S.TopWarning()) == 0)

out(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
