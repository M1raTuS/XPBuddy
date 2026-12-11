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
function UnitLevel() return world.me.level end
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

local S, Logic = XB.Sync, XB.Logic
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
deliver(Logic.Encode("R", "Vasya", 10, 500, 1000))
check("synced after reply", S.state.status == "synced" and S.state.synced)
check("snapshot saved", XB.db.snaps.vasya and math.abs(XB.db.snaps.vasya.progress - 10.5) < 1e-6)
check("first sync is not an alert", alerts() == 0)

-- 2. in-session updates keep the snapshot fresh, never alert
advance(2)
deliver(Logic.Encode("U", "Vasya", 10, 700, 1000))
check("update refreshes snapshot", math.abs(XB.db.snaps.vasya.progress - 10.7) < 1e-6)
check("no alert on update", alerts() == 0)

-- 3. his hello gets an answer
local before = #sent
deliver(Logic.Encode("H", "Vasya", 10, 700, 1000))
check("reply to hello", #sent == before + 1 and lastSent().kind == "R")

-- 4. group disbands, then he levels alone
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
check("apart when not grouped", S.state.status == "apart" and not S.state.synced)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
check("new hello on regroup", lastSent().kind == "H")
deliver(Logic.Encode("R", "Vasya", 11, 300, 1100))
check("solo levelling raises an alert", alerts() == 1)
check("alert names the culprit", XB.db.log[1].text:find("Vasya", 1, true) ~= nil)
check("snapshot moved forward", XB.db.snaps.vasya.level == 11)

-- 5. clean session: nothing gained alone
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
deliver(Logic.Encode("R", "Vasya", 11, 300, 1100))
check("clean session: still one alert", alerts() == 1)

-- 6. spoofing: stranger / not in group / garbage
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
local snapBefore = XB.db.snaps.vasya.progress
deliver(Logic.Encode("R", "Vasya", 40, 0, 1000), 999)       -- wrong sender
check("wrong sender ignored", XB.db.snaps.vasya.progress == snapBefore and not S.state.synced)
deliver(Logic.Encode("R", "Stranger", 40, 0, 1000))          -- not in our group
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
deliver(Logic.Encode("R", "Vasya", 20, 100, 1000))
check("short name promoted to the full Battle.net name", XB.db.snaps["vasya pupkin"] and XB.db.snaps["vasya pupkin"].name == "Vasya Pupkin")
check("old short snapshot upgraded, not duplicated", XB.db.snaps.vasya == nil)
world.grouped = {}
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
world.friend.charName = "Vasya Ivanov"
world.grouped = { Vasya = true }
bnFrame.OnEvent(bnFrame, "GROUP_ROSTER_UPDATE"); advance(3)
local alertsBefore = alerts()
deliver(Logic.Encode("R", "Vasya", 5, 0, 500))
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

out(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
