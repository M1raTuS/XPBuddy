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
end)

XB:AddCommand("config", "CMD_CONFIG", function() XB.Settings.Open() end)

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
