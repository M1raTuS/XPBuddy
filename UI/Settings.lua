-- UI/Settings.lua: small settings window (buddy BattleTag, language, minimap button, sound).
local _, XB = ...

local S = {}
XB.Settings = S

local function label(parent, template)
  return parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
end

local function checkbox(parent, y, onClick)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetPoint("TOPLEFT", 16, y)
  c.label = label(parent)
  c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
  c:SetScript("OnClick", onClick)
  return c
end

local function button(parent, w, text, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function saveTag()
  local f = S.frame
  local text = (f.tag:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
  f.tag:ClearFocus()
  if XB.Compat.IsValidTag(text) then
    XB.Sync.SetBuddy(text)
    XB.Print(string.format(XB.L.SET_OK, text))
  else
    XB.Print(XB.L.SET_BAD)
  end
end

local function create()
  local f = CreateFrame("Frame", "XPBuddySettingsFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(320, 240)
  f:SetPoint("CENTER", 0, 120)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 24,
      insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
  end
  table.insert(UISpecialFrames, "XPBuddySettingsFrame")
  CreateFrame("Button", nil, f, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -4, -4)

  f.title = label(f, "GameFontNormal")
  f.title:SetPoint("TOP", 0, -12)

  f.tagLabel = label(f, "GameFontNormalSmall")
  f.tagLabel:SetPoint("TOPLEFT", 18, -40)
  f.tag = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.tag:SetSize(180, 26)
  f.tag:SetPoint("TOPLEFT", 24, -56)
  f.tag:SetAutoFocus(false)
  f.tag:SetMaxLetters(64)
  f.tag:SetScript("OnEnterPressed", saveTag)
  f.tag:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  f.save = button(f, 70, "", saveTag)
  f.save:SetPoint("LEFT", f.tag, "RIGHT", 8, 0)

  f.langLabel = label(f, "GameFontNormalSmall")
  f.langLabel:SetPoint("TOPLEFT", 18, -88)
  f.langEn = button(f, 100, "English", function() XB.Locale.Set("en") end)
  f.langEn:SetPoint("TOPLEFT", 18, -104)
  f.langRu = button(f, 100, "Русский", function() XB.Locale.Set("ru") end)
  f.langRu:SetPoint("LEFT", f.langEn, "RIGHT", 8, 0)

  f.minimap = checkbox(f, -136, function()
    XB.db.minimap.hide = not XB.db.minimap.hide
    if XB.MinimapButton then XB.MinimapButton.Apply() end
    S.Update()
  end)
  f.sound = checkbox(f, -160, function()
    XB.db.sound = not XB.db.sound
    S.Update()
  end)

  f.fontLabel = label(f, "GameFontNormalSmall")
  f.watch = checkbox(f, -184, function()
    XB.db.watchApart = not XB.db.watchApart
    XB.Sync.Check(true)
    S.Update()
  end)

  f.gapLabel = label(f, "GameFontNormalSmall")
  f.gapLabel:SetPoint("TOPLEFT", 18, -218)
  f.gapDown = button(f, 30, "-", function() S.SetGap(-1) end)
  f.gapDown:SetPoint("TOPLEFT", 18, -234)
  f.gapValue = label(f)
  f.gapValue:SetPoint("LEFT", f.gapDown, "RIGHT", 10, 0)
  f.gapUp = button(f, 30, "+", function() S.SetGap(1) end)
  f.gapUp:SetPoint("LEFT", f.gapDown, "RIGHT", 70, 0)

  f.fontLabel = label(f, "GameFontNormalSmall")
  f.fontLabel:SetPoint("TOPLEFT", 18, -268)
  f.fontDown = button(f, 30, "-", function() S.SetFont(XB.UI.FontSize() - 1) end)
  f.fontDown:SetPoint("TOPLEFT", 18, -284)
  f.fontValue = label(f)
  f.fontValue:SetPoint("LEFT", f.fontDown, "RIGHT", 10, 0)
  f.fontUp = button(f, 30, "+", function() S.SetFont(XB.UI.FontSize() + 1) end)
  f.fontUp:SetPoint("LEFT", f.fontDown, "RIGHT", 50, 0)

  f:SetHeight(322)
  f:Hide()
  S.frame = f
end

-- step: +1 / -1 = 5 percent of a level; 0 switches the alert off
function S.SetGap(step)
  local pct = math.floor((XB.db.gapAlert or 0) * 100 + 0.5) + step * 5
  XB.db.gapAlert = math.max(0, math.min(50, pct)) / 100
  S.Update()
end

function S.SetFont(value)
  XB.db.fontSize = math.max(XB.UI.FONT_MIN, math.min(XB.UI.FONT_MAX, math.floor(value + 0.5)))
  XB.UI.ApplyFont()
  S.Update()
end

function S.Update()
  local f = S.frame
  if not f then return end
  local L = XB.L
  f.title:SetText(L.SETTINGS)
  f.tagLabel:SetText(L.BUDDY_TAG)
  f.save:SetText(L.SAVE)
  -- the BattleTag is the one thing typed here, keep it comfortably larger than the window text
  f.tag:SetFont(XB.UI.FontPath(), XB.UI.FontSize() + 3, "")
  if not f.tag:HasFocus() then f.tag:SetText(XB.db.buddy or "") end
  f.langLabel:SetText(L.LANGUAGE)
  f.minimap.label:SetText(L.OPT_MINIMAP)
  f.minimap:SetChecked(not XB.db.minimap.hide)
  f.sound.label:SetText(L.OPT_SOUND)
  f.sound:SetChecked(XB.db.sound)
  f.watch.label:SetText(L.OPT_WATCH)
  f.watch:SetChecked(XB.db.watchApart)
  f.gapLabel:SetText(L.OPT_GAP)
  local gap = math.floor((XB.db.gapAlert or 0) * 100 + 0.5)
  f.gapValue:SetText(gap > 0 and (gap .. "%") or "off")
  f.fontLabel:SetText(L.OPT_FONT)
  f.fontValue:SetText(tostring(XB.UI.FontSize()))

  -- Russian labels need a font with Cyrillic; keep each label's own size
  local path = XB.UI.FontPath()
  for _, fs in ipairs({ f.title, f.tagLabel, f.langLabel, f.fontLabel, f.fontValue, f.gapLabel, f.gapValue, f.watch.label,
                        f.minimap.label, f.sound.label, f.save:GetFontString() }) do
    local _, size = fs:GetFont()
    fs:SetFont(path, tonumber(size) or 12, "")
  end
  if XB.Locale.Current() == "ru" then f.langRu:Disable(); f.langEn:Enable() else f.langEn:Disable(); f.langRu:Enable() end
end

function S.Open()
  if not S.frame then create() end
  S.Update()
  S.frame:Show()
end

function S.Toggle()
  if S.frame and S.frame:IsShown() then S.frame:Hide() else S.Open() end
end

XB:On("LOCALE_CHANGED", S.Update)
