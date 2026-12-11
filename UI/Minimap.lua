-- UI/Minimap.lua: minimap button (LibDBIcon when available, otherwise a plain draggable button).
local _, XB = ...

local M = {}
XB.MinimapButton = M

local ICON = "Interface\\Icons\\INV_Misc_GroupLooking"

local function onTooltip(tt)
  tt:AddLine("XPBuddy |cff888888v" .. tostring(XB.version) .. "|r")
  tt:AddLine(XB.L.MINIMAP_TT, 1, 1, 1)
  local st = XB.Sync.state.status
  tt:AddLine(XB.L["STATUS_" .. st:upper()], 0.7, 0.7, 0.7)
end

local function createPlain()
  local b = CreateFrame("Button", "XPBuddyMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local icon = b:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 7, -5)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")

  local function place()
    local angle = math.rad(XB.db.minimap.angle or 200)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * 80, math.sin(angle) * 80)
  end
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale()
      local cx, cy = GetCursorPosition()
      XB.db.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
      place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", function() XB.UI.Toggle() end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); onTooltip(GameTooltip); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  place()
  return b
end

function M.Apply()
  if M.dbicon then
    if XB.db.minimap.hide then M.dbicon:Hide("XPBuddy") else M.dbicon:Show("XPBuddy") end
  elseif M.button then
    if XB.db.minimap.hide then M.button:Hide() else M.button:Show() end
  end
end

local mod = XB:NewModule("Minimap")
function mod:Init()
  local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
  local dbicon = LibStub and LibStub("LibDBIcon-1.0", true)
  if ldb and dbicon then
    local obj = ldb:NewDataObject("XPBuddy", {
      type = "launcher", icon = ICON,
      OnClick = function() XB.UI.Toggle() end,
      OnTooltipShow = onTooltip,
    })
    dbicon:Register("XPBuddy", obj, XB.db.minimap)
    M.dbicon = dbicon
  else
    M.button = createPlain()
  end
  M.Apply()
end

