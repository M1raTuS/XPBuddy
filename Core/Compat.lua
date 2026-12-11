-- Core/Compat.lua: the only place that touches client-specific Blizzard APIs.
-- Every function picks its branch by feature detection at call time.
local _, XB = ...

local C = {}
XB.Compat = C

function C.After(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec, fn) end
end

function C.Ticker(sec, fn)
  if C_Timer and C_Timer.NewTicker then return C_Timer.NewTicker(sec, fn) end
end

function C.HasBNet()
  return (C_BattleNet and C_BattleNet.SendGameData and true)
    or (type(BNSendGameData) == "function")
end

function C.RegisterPrefix(prefix)
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
  elseif RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, prefix)
  end
end

local function normTag(s)
  return ((s or ""):gsub("%s", "")):lower()
end

function C.IsValidTag(s)
  return type(s) == "string" and s:match("^[^#%s]+#%d+$") ~= nil
end

-- A game account counts as WoW if it is online and its client starts with "WoW"
-- (Classic-family clients report different suffixes).
local function isWoW(g)
  return g and g.isOnline and type(g.clientProgram) == "string" and g.clientProgram:find("^WoW") ~= nil
end

-- A friend can have several game accounts online (the Battle.net app, another game, WoW).
-- Prefer the WoW one.
local function pickGame(i, info)
  if isWoW(info.gameAccountInfo) then return info.gameAccountInfo end
  if C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
    for j = 1, (C_BattleNet.GetFriendNumGameAccounts(i) or 0) do
      local g = C_BattleNet.GetFriendGameAccountInfo(i, j)
      if isWoW(g) then return g end
    end
  end
  return info.gameAccountInfo
end

-- Finds the friend by BattleTag.
-- -> nil if not a friend, otherwise { accountID, battleTag, gameAccountID?, charName?, level? }
-- gameAccountID is set only while the friend is online in WoW.
function C.FindBuddy(tag)
  tag = normTag(tag)
  if tag == "" or not BNGetNumFriends then return nil end
  local total = BNGetNumFriends()
  for i = 1, (total) do
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo then
      local info = C_BattleNet.GetFriendAccountInfo(i)
      if info and normTag(info.battleTag) == tag then
        local res = { accountID = info.bnetAccountID, battleTag = info.battleTag }
        local g = pickGame(i, info)
        XB.Debug("friend matched: online=%s client=%s gameAccountID=%s char=%s level=%s",
          tostring(g and g.isOnline), tostring(g and g.clientProgram), tostring(g and g.gameAccountID),
          tostring(g and g.characterName), tostring(g and g.characterLevel))
        if isWoW(g) then
          res.gameAccountID = g.gameAccountID
          res.charName = g.characterName
          res.level = g.characterLevel
        end
        return res
      end
    elseif BNGetFriendInfo then
      -- legacy API
      local presenceID, _, battleTag, _, toonName, toonID, client, isOnline = BNGetFriendInfo(i)
      if battleTag and normTag(battleTag) == tag then
        local res = { accountID = presenceID, battleTag = battleTag }
        XB.Debug("friend matched (legacy): online=%s client=%s toonID=%s char=%s",
          tostring(isOnline), tostring(client), tostring(toonID), tostring(toonName))
        if isOnline and type(client) == "string" and client:find("^WoW") then
          res.gameAccountID = toonID
          res.charName = toonName
          if BNGetGameAccountInfo and toonID then
            res.level = tonumber((select(11, BNGetGameAccountInfo(toonID))))
          end
        end
        return res
      end
    end
  end
  XB.Debug("no friend with tag '%s' among %d Battle.net friends", tag, total or 0)
  return nil
end

-- For /xb friends: everything the client knows about each Battle.net friend.
function C.ListFriends()
  local out = {}
  if not BNGetNumFriends then return out end
  for i = 1, (BNGetNumFriends()) do
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo then
      local info = C_BattleNet.GetFriendAccountInfo(i)
      if info then
        local g = pickGame(i, info)
        out[#out + 1] = {
          tag = info.battleTag or "?", online = g and g.isOnline or false,
          client = g and g.clientProgram or "", char = g and g.characterName or "",
          level = g and g.characterLevel or 0, wow = isWoW(g) and true or false,
        }
      end
    elseif BNGetFriendInfo then
      local _, _, battleTag, _, toonName, _, client, isOnline = BNGetFriendInfo(i)
      out[#out + 1] = {
        tag = battleTag or "?", online = isOnline or false, client = client or "", char = toonName or "",
        level = 0, wow = (isOnline and type(client) == "string" and client:find("^WoW") ~= nil) or false,
      }
    end
  end
  return out
end

-- res comes from FindBuddy and must have gameAccountID. Returns ok, err.
function C.SendGameData(res, prefix, data)
  if not res or not res.gameAccountID then return false, "no gameAccountID" end
  local ok, err
  if C_BattleNet and C_BattleNet.SendGameData then
    ok, err = pcall(C_BattleNet.SendGameData, res.gameAccountID, prefix, data)
  elseif BNSendGameData then
    ok, err = pcall(BNSendGameData, res.accountID, prefix, data)
  else
    return false, "no send API"
  end
  XB.Debug("SendGameData(%s, %s, '%s') -> ok=%s result=%s", tostring(res.gameAccountID), prefix, data,
    tostring(ok), tostring(err))
  return ok and true or false, err
end

-- Is the character with this name in our party or raid? (name nil: any group counts)
-- lenient: the name came from Battle.net and may be spelt differently, so in a duo accept the other player.
-- Names from Battle.net and from UnitName can differ in realm suffix, case and the kind of space.
local function normName(n)
  if not n then return "" end
  n = n:gsub("%-.*$", ""):gsub("\194\160", " "):gsub("%s+", " ")
  return n:lower()
end

-- Forever characters have a first name and a surname ("Oõ Ax"). Battle.net gives the full name,
-- UnitName may give only the first one. The first word is the part both agree on.
function C.NameKey(n)
  return normName(n):match("^%s*(%S+)") or ""
end

function C.NormName(n) return normName(n) end

local function isFull(n) return normName(n):find(" ", 1, true) ~= nil end
C.IsFullName = isFull

-- Two full names must be equal ("Vasya Pupkin" is not "Vasya Ivanov"); if either side has only
-- the first name, the first words decide.
function C.NamesMatch(a, b)
  local na, nb = normName(a), normName(b)
  if na == "" or nb == "" then return false end
  if na == nb then return true end
  if isFull(na) and isFull(nb) then return false end
  return C.NameKey(na) == C.NameKey(nb)
end

-- The unit token ("party2") of that character in our group, or nil.
function C.FindGroupUnit(name, lenient)
  if not (IsInGroup and IsInGroup()) then return nil end
  local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
  local seen, firstUnit = {}, nil
  for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
    local unit = prefix .. i
    local n = UnitName(unit)
    if n then
      seen[#seen + 1] = n
      firstUnit = firstUnit or unit
      if C.NamesMatch(n, name) then return unit end
    end
  end
  XB.Debug("FindGroupUnit('%s'): not found among %s members [%s]", tostring(name), prefix, table.concat(seen, ", "))
  -- A duo: if exactly one other player is in the party, he is the buddy, whatever his name looks like.
  if lenient and prefix == "party" and #seen == 1 then
    XB.Debug("  duo party: taking '%s' as the buddy", seen[1])
    return firstUnit
  end
  return nil
end

function C.IsInGroupWith(name, lenient)
  if not (IsInGroup and IsInGroup()) then
    XB.Debug("IsInGroupWith('%s'): we are not in any group", tostring(name))
    return false
  end
  if not name or name == "" then return true end
  return C.FindGroupUnit(name, lenient) ~= nil
end

-- Loud on-screen alert: sound and a raid-warning style banner.
function C.Banner(text, withSound)
  if withSound then
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
  end
  if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
  end
end
