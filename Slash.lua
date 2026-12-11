-- Slash.lua: /xb [command] [args]   (alias /xpbuddy)
local _, XB = ...

XB.commands = {}
XB.commandOrder = {}

function XB:AddCommand(name, help, fn)
  if not self.commands[name] then self.commandOrder[#self.commandOrder + 1] = name end
  self.commands[name] = { help = help, fn = fn }
end

local function help()
  local L = XB.L
  XB.Print(L.COMMANDS)
  print("  /xb — " .. L.CMD_TOGGLE)
  for _, name in ipairs(XB.commandOrder) do
    print("  /xb " .. name .. " — " .. L[XB.commands[name].help])
  end
end

XB:AddCommand("set", "CMD_SET", function(arg)
  arg = (arg or ""):match("^%s*(.-)%s*$")
  if XB.Compat.IsValidTag(arg) then
    XB.Sync.SetBuddy(arg)
    XB.Print(string.format(XB.L.SET_OK, arg))
  else
    XB.Print(XB.L.SET_BAD)
  end
end)

XB:AddCommand("sync", "CMD_SYNC", function() XB.Sync.Check(true) end)

XB:AddCommand("status", "CMD_STATUS", function()
  local L, st = XB.L, XB.Sync.state
  XB.Print(L.BUDDY .. ": " .. (XB.db.buddy ~= "" and XB.db.buddy or "-") .. " — " .. L["STATUS_" .. st.status:upper()])
  XB.Print(L.YOU .. ": " .. XB.Format.Progress(XB.Sync.MyProgress()))
  local v = XB.Sync.GetBuddyView()
  if v then
    XB.Print(v.name .. ": " .. XB.Format.Progress(XB.Logic.Progress(v.level, v.xp, v.xpMax)) ..
      (v.live and "" or (" (" .. L.LAST_SEEN .. ")")))
  end
  XB.Print(string.format(L.NOADDON_COUNT, XB.db.noAddonCount or 0))
  XB.Print("v" .. tostring(XB.version) .. " [" .. XB.Sync.Fingerprint() .. "]" ..
    (st.peerVersion and ("  " .. L.PEER .. ": v" .. tostring(st.peerVersion)) or ""))
end)

XB:AddCommand("config", "CMD_CONFIG", function() XB.Settings.Open() end)

XB:AddCommand("debug", "CMD_DEBUG", function(arg)
  arg = (arg or ""):lower()
  if arg == "on" then XB.db.debug = true
  elseif arg == "off" then XB.db.debug = false
  else XB.db.debug = not XB.db.debug end
  XB.Print(XB.db.debug and XB.L.DEBUG_ON or XB.L.DEBUG_OFF)
end)

XB:AddCommand("friends", "CMD_FRIENDS", function()
  local list = XB.Compat.ListFriends()
  if #list == 0 then return XB.Print(XB.L.FRIENDS_EMPTY) end
  XB.Print(XB.L.FRIENDS_HEADER)
  local mine = (XB.db.buddy or ""):gsub("%s", ""):lower()
  for _, fr in ipairs(list) do
    local mark = (fr.tag:gsub("%s", ""):lower() == mine) and "|cff33ff33>|r " or "  "
    print(string.format("%s%s | %s | %s | %s%s", mark, fr.tag, fr.wow and "WoW" or (fr.online and "online" or "offline"),
      fr.client ~= "" and fr.client or "-", fr.char ~= "" and fr.char or "-",
      fr.level > 0 and (" " .. fr.level) or ""))
  end
end)


XB:AddCommand("watch", "CMD_WATCH", function(arg)
  arg = (arg or ""):lower()
  if arg == "on" then XB.db.watchApart = true
  elseif arg == "off" then XB.db.watchApart = false
  else XB.db.watchApart = not XB.db.watchApart end
  XB.Print(XB.db.watchApart and XB.L.WATCH_ON or XB.L.WATCH_OFF)
  XB.Sync.Check(true)
end)

XB:AddCommand("gap", "CMD_GAP", function(arg)
  local n = tonumber(arg)
  if not n then n = math.floor((XB.db.gapAlert or 0) * 100 + 0.5) end
  n = math.max(0, math.min(100, math.floor(n)))
  XB.db.gapAlert = n / 100
  XB.Print(n > 0 and string.format(XB.L.GAP_SET, n) or XB.L.GAP_OFF)
end)

XB:AddCommand("font", "CMD_FONT", function(arg)
  local n = tonumber(arg)
  if not n then return XB.Print(string.format(XB.L.FONT_SET, XB.UI.FontSize())) end
  XB.Settings.SetFont(n)
  XB.Print(string.format(XB.L.FONT_SET, XB.UI.FontSize()))
end)

XB:AddCommand("minimap", "CMD_MINIMAP", function()
  XB.db.minimap.hide = not XB.db.minimap.hide
  XB.MinimapButton.Apply()
end)

XB:AddCommand("reset", "CMD_RESET", function()
  XB.Sync.Reset()
  XB.Print(XB.L.RESET_OK)
end)

SLASH_XPBUDDY1 = "/xb"
SLASH_XPBUDDY2 = "/xpbuddy"
SlashCmdList["XPBUDDY"] = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local cmd, rest = msg:match("^(%S+)%s*(.-)$")
  if not cmd then
    if XB.UI and XB.UI.Toggle then XB.UI.Toggle() else help() end
    return
  end
  local entry = XB.commands[cmd:lower()]
  if entry then entry.fn(rest) else help() end
end
