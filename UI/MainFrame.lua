-- UI/MainFrame.lua: the status window: both XP bars, sync status, last alerts.
-- Layout is computed from the font size (XB.db.fontSize), so every size stays readable.
local _, XB = ...

local UI = {}
XB.UI = UI

local LOG_LINES = 5
UI.FONT_MIN, UI.FONT_MAX, UI.FONT_DEFAULT = 9, 20, 12

local STATUS_COLOR = {
  synced   = { 0.3, 1, 0.3 },
  waiting  = { 1, 0.82, 0.2 },
  noaddon  = { 1, 0.25, 0.25 },
  apart    = { 0.7, 0.7, 0.7 },
  offline  = { 0.7, 0.7, 0.7 },
  notfriend = { 1, 0.5, 0.2 },
  idle     = { 0.7, 0.7, 0.7 },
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
  row.bar = bar
  row.color = color
  return row
end

local function setRow(row, name, level, xp, xpMax, live)
  if not name then
    row.name:SetText("")
    row.info:SetText(XB.L.NO_DATA)
    row.bar:SetValue(0)
    return
  end
  local p = XB.Logic.Progress(level, xp, xpMax)
  local _, frac = XB.Logic.Split(p)
  row.name:SetText(name)
  row.info:SetText(XB.Format.Progress(p))
  row.bar:SetValue(frac)
  local c = row.color
  if live == false then
    row.bar:SetStatusBarColor(0.5, 0.5, 0.5)
  else
    row.bar:SetStatusBarColor(c[1], c[2], c[3])
  end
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
  local path = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  local function set(fs, delta) fs:SetFont(path, size + (delta or 0), "") end

  set(f.title, 2)
  for _, row in ipairs({ f.me, f.buddy }) do set(row.name, 1); set(row.info) end
  set(f.status, 1)
  set(f.counter, -2)
  for _, fs in ipairs(f.logLines) do set(fs, -1) end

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

  f.status:ClearAllPoints()
  f.status:SetPoint("TOPLEFT", 18, y)
  f.status:SetPoint("TOPRIGHT", -18, y)
  y = y - (size + 10)

  f.sync:ClearAllPoints(); f.sync:SetPoint("TOPRIGHT", -16, y)
  f.counter:ClearAllPoints(); f.counter:SetPoint("TOPLEFT", 18, y - 4)
  y = y - 32

  for _, fs in ipairs(f.logLines) do
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 18, y)
    fs:SetPoint("TOPRIGHT", -18, y)
    y = y - (size + 3)
  end

  f:SetSize(width, -y + 14)
  UI.Refresh()
end

local function create()
  local w = XB.db.window
  local f = CreateFrame("Frame", "XPBuddyFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(340, 250)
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

  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.status:SetJustifyH("LEFT")
  f.status:SetWordWrap(false)

  f.sync = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.sync:SetSize(120, 22)
  f.sync:SetScript("OnClick", function() XB.Sync.Check(true) end)

  f.counter = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

  f.logLines = {}
  for i = 1, LOG_LINES do
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    f.logLines[i] = fs
  end

  f:SetScript("OnShow", function() UI.Refresh() end)
  f:Hide()
  UI.frame = f
  UI.ApplyFont()
end

function UI.Refresh()
  local f = UI.frame
  if not f or not f:IsShown() then return end
  local L = XB.L
  local st = XB.Sync.state

  f.title:SetText(L.TITLE)
  f.sync:SetText(L.SYNC_NOW)

  setRow(f.me, UnitName("player"), UnitLevel("player"), UnitXP("player"), UnitXPMax("player"), true)

  local view = XB.Sync.GetBuddyView()
  if view then
    setRow(f.buddy, view.name, view.level, view.xp, view.xpMax, view.live)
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
  f.counter:SetText((XB.db.noAddonCount or 0) > 0 and string.format(L.NOADDON_COUNT, XB.db.noAddonCount) or "")

  local log = XB.db.log
  for i = 1, LOG_LINES do
    local e, fs = log[i], f.logLines[i]
    if e then
      fs:SetText((e.warn and "|cffff6060" or "|cffcccccc") .. date("%H:%M", e.t) .. "|r  " .. e.text)
    else
      fs:SetText(i == 1 and ("|cff888888" .. L.LOG_EMPTY .. "|r") or "")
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
XB:On("LOCALE_CHANGED", UI.Refresh)

local mod = XB:NewModule("UI")
function mod:Init()
  create()
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_XP_UPDATE")
  ev:RegisterEvent("PLAYER_LEVEL_UP")
  ev:SetScript("OnEvent", function() UI.Refresh() end)
end
