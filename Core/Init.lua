-- Core/Init.lua: addon namespace, module registry, internal event bus.
local ADDON_NAME, XB = ...
_G.XPBuddy = XB

XB.name = ADDON_NAME
do
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local ok, v = pcall(getMeta or function() end, ADDON_NAME, "Version")
  XB.version = (ok and v) or "?"
end
XB.modules = {}      -- ordered list of modules
XB.modulesByName = {}
XB.listeners = {}

function XB:NewModule(name)
  local m = { name = name }
  self.modules[#self.modules + 1] = m
  self.modulesByName[name] = m
  return m
end

function XB:On(event, fn)
  local list = self.listeners[event]
  if not list then list = {}; self.listeners[event] = list end
  list[#list + 1] = fn
end

function XB:Fire(event, ...)
  local list = self.listeners[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then XB.Print("|cffff4040error|r in " .. event .. ": " .. tostring(err)) end
  end
end

function XB.Print(msg)
  print("|cff33ccffXPBuddy|r: " .. tostring(msg))
end

-- Step-by-step trace, switched on with /xb debug.
function XB.Debug(fmt, ...)
  if not (XB.db and XB.db.debug) then return end
  local ok, msg = pcall(string.format, fmt, ...)
  print("|cff888888[xb-debug]|r " .. (ok and msg or tostring(fmt)))
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
  if name ~= ADDON_NAME then return end
  self:UnregisterEvent("ADDON_LOADED")
  for _, m in ipairs(XB.modules) do
    if m.Init then
      local ok, err = pcall(m.Init, m)
      if not ok then XB.Print(string.format("failed to initialise %s: %s", m.name, tostring(err))) end
    end
  end
  XB:Fire("READY")
end)
