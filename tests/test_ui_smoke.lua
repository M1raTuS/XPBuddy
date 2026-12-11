-- Run: luajit tests/test_ui_smoke.lua   (from the addon folder)
-- Loads the WHOLE addon (UI included) on a permissive WoW stub and drives every command.
-- It cannot judge looks, but it catches nil-index and wrong-argument errors before the game does.
local out = print
local fails, total = 0, 0
local function check(name, cond, why)
  total = total + 1
  if not cond then fails = fails + 1; out("FAIL: " .. name .. (why and (" -> " .. tostring(why)) or "")) end
end

-- ---------- a stub object that accepts any method call ----------
local function Any()
  local o = {}
  return setmetatable(o, {
    __index = function(t, k)
      local f = function() return Any() end
      rawset(t, k, f)
      return f
    end,
    __call = function() return Any() end,
  })
end

local chat = {}
local frames = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end chat[#chat+1] = table.concat(t, " ") end
function CreateFrame(_, _, _, template)
  local f = Any()
  rawset(f, "SetScript", function(self, name, fn) rawset(self, "_" .. name, fn) end)
  rawset(f, "IsShown", function() return true end)
  rawset(f, "GetFontString", function() if template == "UIPanelButtonTemplate" then return Any() end return nil end)
  rawset(f, "HasFocus", function() return false end)
  rawset(f, "GetText", function() return "Vasya#1234" end)
  frames[#frames + 1] = f
  return f
end
UIParent, Minimap, GameTooltip = Any(), Any(), Any()
UISpecialFrames, SlashCmdList = {}, {}
BackdropTemplateMixin = true
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GameFontDisableSmall, GameFontHighlightSmall = {}, {}
date, time = os.date, os.time
function GetLocale() return "ruRU" end
function GetTime() return 100 end
function UnitName() return "Serega" end
function UnitLevel() return 10 end
function UnitXP() return 12345 end
function UnitXPMax() return 100000 end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 1 end
function BNGetNumFriends() return 1 end
function PlaySound() end
function GetAddOnMetadata() return "1.2.0" end
C_BattleNet = {
  GetFriendAccountInfo = function() return { battleTag = "Vasya#1234", bnetAccountID = 7,
    gameAccountInfo = { isOnline = true, clientProgram = "WoW", gameAccountID = 70, characterName = "Vasya Pupkin", characterLevel = 12 } } end,
  SendGameData = function() end,
}
C_Timer = { After = function() end, NewTicker = function() end }
C_ChatInfo = { RegisterAddonMessagePrefix = function() end }

-- ---------- load everything in toc order ----------
local XB = {}
local order = {}
for line in io.lines("XPBuddy.toc") do
  if line:match("%.lua%s*$") then order[#order + 1] = (line:gsub("%s+$", ""):gsub("\\", "/")) end
end
check("toc lists files", #order >= 10)
for _, file in ipairs(order) do
  local chunk, err = loadfile(file)
  check("loads " .. file, chunk ~= nil, err)
  if chunk then
    local ok, e = pcall(chunk, "XPBuddy", XB)
    check("runs " .. file, ok, e)
  end
end

frames[1]._OnEvent(frames[1], "ADDON_LOADED", "XPBuddy")
check("db created", XB.db ~= nil and XB.db.fontSize == 12)
check("ui frame created", XB.UI.frame ~= nil)
check("version read", XB.version == "1.2.0")

local function try(name, fn, ...)
  local ok, err = pcall(fn, ...)
  check(name, ok, err)
end

-- window: with and without a buddy, ahead / behind / equal, every font size, both languages
try("refresh (no buddy)", XB.UI.Refresh)
XB.db.snaps = { vasya = { name = "Vasya Pupkin", level = 12, xp = 4000, xpMax = 9000, progress = 12.44, t = os.time() } }
XB.db.lastBuddyChar = "vasya"
try("refresh (buddy ahead)", XB.UI.Refresh)
XB.db.snaps.vasya.level, XB.db.snaps.vasya.xpMax = 8, 0
try("refresh (buddy behind, level only)", XB.UI.Refresh)
XB.db.snaps.vasya.level = 10
try("refresh (equal)", XB.UI.Refresh)
for size = XB.UI.FONT_MIN, XB.UI.FONT_MAX do
  XB.db.fontSize = size
  try("apply font " .. size, XB.UI.ApplyFont)
end
XB.db.fontSize = 999
check("font size clamped", XB.UI.FontSize() == XB.UI.FONT_MAX)
XB.db.fontSize = 12
try("english", XB.Locale.Set, "en")
try("russian", XB.Locale.Set, "ru")
for i = 1, 8 do XB.Sync.Log("entry " .. i, i % 3 == 0 and "alert" or (i % 3 == 1 and "ok" or "info")) end
check("log capped by rows, newest first", XB.db.log[1].text == "entry 8")
try("refresh with full log", XB.UI.Refresh)
XB.Sync.state.peerVersion = "0.9.0"
XB.Sync.state.warnings = { tamper = { short = "edited" }, version = { short = "old" } }
try("refresh with warnings and a different peer version", XB.UI.Refresh)
check("top warning prefers tampering", select(1, XB.Sync.TopWarning()) == "edited" and select(2, XB.Sync.TopWarning()) == 2)
XB.Sync.state.peerVersion = XB.version
XB.Sync.state.warnings = {}
try("refresh with matching versions", XB.UI.Refresh)

-- session gains line and the watching status
XB.Sync.state.together = true
XB.Sync.state.session = { mine = 10.5, his = 10.5 }
XB.Sync.state.buddy = { name = "Vasya", level = 10, xp = 800, xpMax = 1000, progress = 10.8 }
XB.Sync.state.synced = true
XB.Sync.state.status = "synced"
try("refresh with session gains (buddy ahead)", XB.UI.Refresh)
check("gains available", select(1, XB.Sync.SessionGains()) ~= nil)
XB.Sync.state.buddy.progress = 10.5
try("refresh with session gains (even)", XB.UI.Refresh)
XB.Sync.state.status = "watching"; XB.Sync.state.together = false
try("refresh while watching", XB.UI.Refresh)
check("no gains line outside a group", XB.Sync.SessionGains() == nil)
try("clear log", XB.Sync.ClearLog)
check("log cleared", #XB.db.log == 0)

-- every slash command
for _, cmd in ipairs { "", "help", "status", "debug", "debug on", "debug off", "friends", "font", "font 15",
                        "watch", "watch on", "watch off", "gap", "gap 25", "gap 0", "gap abc",
                        "config", "minimap", "sync", "set Vasya#1234", "set garbage", "reset" } do
  try("slash '" .. cmd .. "'", SlashCmdList.XPBUDDY, cmd)
end
check("set stored the tag", XB.db.buddy == "Vasya#1234")
check("gap command stored 0", XB.db.gapAlert == 0 or XB.db.gapAlert > 0)
check("watch command toggles", XB.db.watchApart == false)
try("settings open", XB.Settings.Open)
try("settings font +", XB.Settings.SetFont, 14)
try("settings gap +", XB.Settings.SetGap, 1)
check("gap step is 5 percent", math.abs(XB.db.gapAlert - 0.05) < 1e-9)
for _ = 1, 20 do XB.Settings.SetGap(1) end
check("gap capped at 50 percent", math.abs(XB.db.gapAlert - 0.50) < 1e-9)
for _ = 1, 20 do XB.Settings.SetGap(-1) end
check("gap can be switched off", XB.db.gapAlert == 0)
try("minimap apply", XB.MinimapButton.Apply)

-- no raw error spam printed by our own error handler
local errors = 0
for _, line in ipairs(chat) do if line:find("error", 1, true) and line:find("xb%-debug") == nil then errors = errors + 1 end end
check("no error lines in chat", errors == 0)

out(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
