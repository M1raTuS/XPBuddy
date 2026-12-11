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

-- Finds the friend by BattleTag.
-- -> nil if not a friend, otherwise { accountID, battleTag, gameAccountID?, charName?, level? }
-- gameAccountID is set only while the friend is online in WoW.
function C.FindBuddy(tag)
  tag = normTag(tag)
  if tag == "" or not BNGetNumFriends then return nil end
  for i = 1, (BNGetNumFriends()) do
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo then
      local info = C_BattleNet.GetFriendAccountInfo(i)
      if info and normTag(info.battleTag) == tag then
        local res = { accountID = info.bnetAccountID, battleTag = info.battleTag }
        local g = info.gameAccountInfo
        if g and g.isOnline and g.clientProgram == "WoW" then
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
        if isOnline and client == "WoW" then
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
  return nil
end

-- res comes from FindBuddy and must have gameAccountID.
function C.SendGameData(res, prefix, data)
  if not res or not res.gameAccountID then return false end
  if C_BattleNet and C_BattleNet.SendGameData then
    return pcall(C_BattleNet.SendGameData, res.gameAccountID, prefix, data) and true or false
  elseif BNSendGameData then
    return pcall(BNSendGameData, res.accountID, prefix, data) and true or false
  end
  return false
end

-- Is the character with this name in our party or raid? (name nil: any group counts)
function C.IsInGroupWith(name)
  if not (IsInGroup and IsInGroup()) then return false end
  if not name or name == "" then return true end
  local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
  for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
    local n = UnitName(prefix .. i)
    if n and n == name then return true end
  end
  return false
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
