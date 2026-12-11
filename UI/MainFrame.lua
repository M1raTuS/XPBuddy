-- UI/MainFrame.lua: the status window: both XP bars, sync status, log panel, version in the corner.
-- Layout is computed from the font size (XB.db.fontSize), so every size stays readable.
local _, XB = ...

local UI = {}
XB.UI = UI

local LOG_ROWS = 4
UI.FONT_MIN, UI.FONT_MAX, UI.FONT_DEFAULT = 9, 20, 12

local STATUS_COLOR = {
  synced   = { 0.3, 1, 0.3 },
  waiting  = { 1, 0.82, 0.2 },
  noaddon  = { 1, 0.25, 0.25 },
  apart    = { 0.7, 0.7, 0.7 },
  offline  = { 0.7, 0.7, 0.7 },
  notfriend = { 1, 0.5, 0.2 },
  watching = { 0.5, 0.85, 0.75 },
  idle     = { 0.7, 0.7, 0.7 },
}

-- log entry kinds: marker colour and text colour
local LOG_STYLE = {
  alert = { mark = { 1, 0.25, 0.25 }, text = { 1, 0.78, 0.78 } },
  ok    = { mark = { 0.3, 0.9, 0.4 }, text = { 0.82, 1, 0.85 } },
  info  = { mark = { 0.45, 0.6, 0.85 }, text = { 0.86, 0.86, 0.86 } },
}

local function savePosition(f)
  local point, _, relPoint, x, y = f:GetPoint()
  local w = XB.db.window
  w.point, w.relPoint, w.x, w.y = point, relPoint, x, y
end

local function createRow(parent, color)
  local row = {}
  row.name = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.info = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")

  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar:SetStatusBarColor(color[1], color[2], color[3])
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.5)
  -- numbers and percent live inside the bar
  row.barText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.barText:SetPoint("CENTER", bar, "CENTER", 0, 0)
  row.barText:SetShadowOffset(1, -1)
  row.bar = bar
  row.color = color
  return row
end

-- 12345 -> "12,345"
local function fmtNum(n)
  local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- level difference, coloured: ahead of the other player green, behind red, equal grey
local function fmtDiff(d)
  if d == nil then return "" end
  if d > 0 then return string.format("  |cff55ff55(+%d)|r", d) end
  if d < 0 then return string.format("  |cffff6666(%d)|r", d) end
  return "  |cff999999(±0)|r"
end

-- diff: this player's level minus the other player's level (nil when the other one is unknown)
local function setRow(row, name, level, xp, xpMax, live, diff)
  if not name then
    row.name:SetText("")
    row.info:SetText(XB.L.NO_DATA)
    row.bar:SetValue(0)
    row.barText:SetText("")
    return
  end
  local p = XB.Logic.Progress(level, xp, xpMax)
  local _, frac = XB.Logic.Split(p)
  row.name:SetText(name)
  row.info:SetText(string.format(XB.L.FMT_LEVEL, level or 0) .. fmtDiff(diff))
  row.bar:SetValue(frac)
  if (xpMax or 0) > 0 then
    row.barText:SetText(string.format("%s / %s  ·  %.1f%%", fmtNum(xp), fmtNum(xpMax), frac * 100))
  else
    row.barText:SetText("—")   -- only the level is known (max level, or no addon on the other side)
  end
  local c = row.color
  if live == false then
    row.bar:SetStatusBarColor(0.5, 0.5, 0.5)
  else
    row.bar:SetStatusBarColor(c[1], c[2], c[3])
  end
end

-- One line of the log: coloured marker, time, text that may wrap onto a second line.
local function createLogRow(panel)
  local r = CreateFrame("Frame", nil, panel)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.bg:SetColorTexture(1, 1, 1, 0)
  r.mark = r:CreateTexture(nil, "ARTWORK")
  r.mark:SetWidth(3)
  r.mark:SetPoint("TOPLEFT", 0, -2)
  r.mark:SetPoint("BOTTOMLEFT", 0, 2)
  r.time = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.time:SetJustifyH("LEFT")
  r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.text:SetJustifyH("LEFT")
  r.text:SetJustifyV("TOP")
  r.text:SetWordWrap(true)
  if r.text.SetMaxLines then r.text:SetMaxLines(2) end
  return r
end

-- Russian text needs a font that has Cyrillic in every client; ARIALN does.
function UI.FontPath()
  if XB.Locale and XB.Locale.Current() == "ru" then return "Fonts\\ARIALN.TTF" end
  return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

function UI.FontSize()
  local size = tonumber(XB.db.fontSize) or UI.FONT_DEFAULT
  return math.max(UI.FONT_MIN, math.min(UI.FONT_MAX, math.floor(size + 0.5)))
end

-- Applies the font size to every text of the window and lays the window out again.
function UI.ApplyFont()
  local f = UI.frame
  if not f then return end
  local size = UI.FontSize()
  local path = UI.FontPath()
  local function set(fs, delta) fs:SetFont(path, size + (delta or 0), "") end

  set(f.title, 2)
  for _, row in ipairs({ f.me, f.buddy }) do set(row.name, 1); set(row.info); set(row.barText, -1) end
  set(f.status, 1)
  set(f.gain, -1)
  set(f.warn, 0)
  set(f.counter, -2)
  set(f.logTitle, -1)
  set(f.version, -3)
  for _, r in ipairs(f.logRows) do set(r.time, -2); set(r.text, -1) end
  f.clear.label:SetFont(path, math.max(size - 3, 8), "")

  -- layout, top to bottom
  local width = math.max(340, 340 + (size - 12) * 14)
  local barH = size + 2
  local y = -(size + 30)
  for _, row in ipairs({ f.me, f.buddy }) do
    row.name:ClearAllPoints(); row.name:SetPoint("TOPLEFT", 18, y)
    row.info:ClearAllPoints(); row.info:SetPoint("TOPRIGHT", -18, y)
    row.bar:ClearAllPoints(); row.bar:SetPoint("TOPLEFT", 18, y - (size + 7))
    row.bar:SetSize(width - 36, barH)
    y = y - (size + 7) - barH - 10
  end

  f.gain:ClearAllPoints()
  f.gain:SetPoint("TOPLEFT", 18, y + 4)
  f.gain:SetPoint("TOPRIGHT", -18, y + 4)
  y = y - (size + 3)

  f.status:ClearAllPoints()
  f.status:SetPoint("TOPLEFT", 18, y)
  f.status:SetPoint("TOPRIGHT", -18, y)
  y = y - (size + 6)

  f.warn:ClearAllPoints()
  f.warn:SetPoint("TOPLEFT", 18, y)
  f.warn:SetPoint("TOPRIGHT", -18, y)
  y = y - (size + 6)

  f.sync:ClearAllPoints(); f.sync:SetPoint("TOPRIGHT", -16, y)
  f.counter:ClearAllPoints(); f.counter:SetPoint("TOPLEFT", 18, y - 4)
  y = y - 34

  -- log header: title, a thin line, "clear"
  f.logTitle:ClearAllPoints(); f.logTitle:SetPoint("TOPLEFT", 18, y)
  f.clear:ClearAllPoints(); f.clear:SetPoint("TOPRIGHT", -16, y + 2)
  f.clear:SetSize(math.max(size * 5, 56), size + 2)
  f.rule:ClearAllPoints()
  f.rule:SetPoint("TOPLEFT", f.logTitle, "BOTTOMLEFT", 0, -3)
  f.rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, y - (size + 5))
  y = y - (size + 9)

  -- log panel
  local rowH = (size - 1) * 2 + 8
  f.logPanel:ClearAllPoints()
  f.logPanel:SetPoint("TOPLEFT", 14, y)
  f.logPanel:SetPoint("TOPRIGHT", -14, y)
  f.logPanel:SetHeight(LOG_ROWS * rowH + 8)
  local timeW = (size - 2) * 3.4
  for i, r in ipairs(f.logRows) do
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f.logPanel, "TOPLEFT", 4, -4 - (i - 1) * rowH)
    r:SetPoint("TOPRIGHT", f.logPanel, "TOPRIGHT", -4, -4 - (i - 1) * rowH)
    r:SetHeight(rowH)
    r.time:ClearAllPoints(); r.time:SetPoint("TOPLEFT", 9, -3)
    r.text:ClearAllPoints()
    r.text:SetPoint("TOPLEFT", 12 + timeW, -3)
    r.text:SetPoint("TOPRIGHT", -4, -3)
  end
  y = y - (LOG_ROWS * rowH + 8)

  f:SetSize(width, -y + 26)
  UI.laidOut = true
  UI.Refresh()
end

local function create()
  local w = XB.db.window
  local f = CreateFrame("Frame", "XPBuddyFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(340, 330)
  f:SetPoint(w.point or "CENTER", UIParent, w.relPoint or w.point or "CENTER", w.x or 0, w.y or 0)
  f:SetFrameStrata("MEDIUM")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePosition(self) end)
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 24,
      insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
  end
  f:SetScale(XB.db.scale or 1)
  table.insert(UISpecialFrames, "XPBuddyFrame")

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOP", 0, -12)

  local gear = CreateFrame("Button", nil, f)
  gear:SetSize(18, 18)
  gear:SetPoint("TOPLEFT", 12, -10)
  gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
  gear:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  gear:SetScript("OnClick", function() XB.Settings.Toggle() end)
  gear:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(XB.L.SETTINGS); GameTooltip:Show()
  end)
  gear:SetScript("OnLeave", function() GameTooltip:Hide() end)

  CreateFrame("Button", nil, f, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -4, -4)

  f.me = createRow(f, { 0.25, 0.55, 1 })
  f.buddy = createRow(f, { 0.3, 0.85, 0.35 })

  f.gain = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.gain:SetJustifyH("LEFT")
  f.gain:SetWordWrap(false)

  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.status:SetJustifyH("LEFT")
  f.status:SetWordWrap(false)

  -- tampering / version warnings: always red, right under the status
  f.warn = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.warn:SetJustifyH("LEFT")
  f.warn:SetWordWrap(false)
  f.warn:SetTextColor(1, 0.25, 0.25)

  f.sync = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.sync:SetSize(120, 22)
  f.sync:SetScript("OnClick", function() XB.Sync.Check(true) end)

  f.counter = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

  -- log: header with a thin rule, then a dark panel with rows
  f.logTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.rule = f:CreateTexture(nil, "ARTWORK")
  f.rule:SetHeight(1)
  f.rule:SetColorTexture(1, 0.82, 0, 0.35)

  f.clear = CreateFrame("Button", nil, f)
  f.clear.label = f.clear:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.clear.label:SetAllPoints()
  f.clear.label:SetJustifyH("RIGHT")
  f.clear:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
  f.clear:SetScript("OnLeave", function(self) self.label:SetTextColor(0.5, 0.5, 0.5) end)
  f.clear:SetScript("OnClick", function() XB.Sync.ClearLog() end)

  f.logPanel = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  if f.logPanel.SetBackdrop then
    f.logPanel:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f.logPanel:SetBackdropColor(0, 0, 0, 0.55)
    f.logPanel:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.8)
  end
  f.logRows = {}
  for i = 1, LOG_ROWS do f.logRows[i] = createLogRow(f.logPanel) end

  -- version in the bottom-right corner
  f.version = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.version:SetPoint("BOTTOMRIGHT", -14, 12)
  f.version:SetText("v" .. tostring(XB.version))

  f:SetScript("OnShow", function()
    if not UI.laidOut then pcall(UI.ApplyFont) end
    UI.Refresh()
  end)
  f:Hide()
  UI.frame = f
  local ok, err = pcall(UI.ApplyFont)
  if not ok then XB.Print("|cffff4040window layout failed:|r " .. tostring(err)) end
end

local function logTime(t)
  if date("%d%m%y", t) == date("%d%m%y") then return date("%H:%M", t) end
  return date("%d.%m", t)
end

function UI.Refresh()
  local f = UI.frame
  if not f or not f:IsShown() then return end
  local L = XB.L
  local st = XB.Sync.state

  f.title:SetText(L.TITLE)
  f.sync:SetText(L.SYNC_NOW)
  f.logTitle:SetText(L.LOG_TITLE)
  f.clear.label:SetText(L.LOG_CLEAR)

  local view = XB.Sync.GetBuddyView()
  local myLevel = UnitLevel("player")
  setRow(f.me, UnitName("player"), myLevel, UnitXP("player"), UnitXPMax("player"), true,
    view and (myLevel - (view.level or myLevel)) or nil)

  if view then
    setRow(f.buddy, view.name, view.level, view.xp, view.xpMax, view.live, (view.level or myLevel) - myLevel)
    if not view.live and view.t then
      f.buddy.name:SetText(view.name .. "  |cff888888(" .. L.LAST_SEEN .. " " .. date("%d.%m %H:%M", view.t) .. ")|r")
    end
  else
    setRow(f.buddy, nil)
    f.buddy.name:SetText(XB.db.buddy ~= "" and XB.db.buddy or L.BUDDY)
  end

  local text = L["STATUS_" .. st.status:upper()]
  local c = STATUS_COLOR[st.status] or STATUS_COLOR.idle
  f.status:SetText(text)
  f.status:SetTextColor(c[1], c[2], c[3])

  -- XP gained in this shared session: each of us, and who is ahead
  local gm, gh = XB.Sync.SessionGains()
  if gm then
    local function pct(d) return string.format("%+.1f%%", d * 100) end
    local diff = gh - gm
    local mark = ""
    if math.abs(diff) >= XB.Logic.EPS then
      mark = (diff > 0 and "  |cffff6666" or "  |cff66ff66") .. string.format("(%+.1f%%)", diff * 100) .. "|r"
    end
    f.gain:SetText(string.format(L.GAINS, pct(gm), pct(gh)) .. mark)
  else
    f.gain:SetText("")
  end
  f.counter:SetText((XB.db.noAddonCount or 0) > 0 and string.format(L.NOADDON_COUNT, XB.db.noAddonCount) or "")

  local top, count = XB.Sync.TopWarning()
  f.warn:SetText(top and ("! " .. top .. (count > 1 and (" (+" .. (count - 1) .. ")") or "")) or "")

  -- version corner: ours, and his once we have heard from him (red when they differ)
  local ver = "v" .. tostring(XB.version)
  local peer = st.peerVersion
  if peer then
    local same = (peer == XB.version)
    ver = ver .. "  |  " .. L.PEER .. " " .. (same and "|cff55ff55" or "|cffff5555") .. "v" .. tostring(peer) .. "|r"
  end
  f.version:SetText(ver)

  local log = XB.db.log
  f.clear:SetShown(#log > 0)
  for i, r in ipairs(f.logRows) do
    local e = log[i]
    if e then
      local style = LOG_STYLE[e.kind or (e.warn and "alert") or "info"] or LOG_STYLE.info
      r.mark:SetColorTexture(style.mark[1], style.mark[2], style.mark[3], 1)
      r.mark:Show()
      r.time:SetText(logTime(e.t))
      r.text:SetText(e.text)
      r.text:SetTextColor(style.text[1], style.text[2], style.text[3])
      r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.05 or 0)
    elseif i == 1 then
      r.mark:Hide()
      r.time:SetText("")
      r.text:SetText(L.LOG_EMPTY)
      r.text:SetTextColor(0.5, 0.5, 0.5)
      r.bg:SetColorTexture(1, 1, 1, 0)
    else
      r.mark:Hide()
      r.time:SetText("")
      r.text:SetText("")
      r.bg:SetColorTexture(1, 1, 1, 0)
    end
  end
end

function UI.Toggle()
  if not UI.frame then return end
  if UI.frame:IsShown() then UI.frame:Hide() else UI.frame:Show() end
end

function UI.ApplyScale()
  if UI.frame then UI.frame:SetScale(XB.db.scale or 1) end
end

XB:On("STATE", UI.Refresh)
XB:On("LOG", UI.Refresh)
XB:On("LOCALE_CHANGED", function() UI.ApplyFont() end)

local mod = XB:NewModule("UI")
function mod:Init()
  create()
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_XP_UPDATE")
  ev:RegisterEvent("PLAYER_LEVEL_UP")
  ev:SetScript("OnEvent", function() UI.Refresh() end)
end
