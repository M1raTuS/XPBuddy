-- Core/DB.lua: SavedVariables (XPBuddyDB). Unknown versions are discarded.
local _, XB = ...

local DB = {}
XB.DB = DB

local VERSION = 1

local function defaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      defaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

local GLOBAL_DEFAULTS = {
  dbVersion = VERSION,
  buddy = "",                 -- BattleTag of the friend we level with
  lang = (GetLocale and GetLocale() == "enUS") and "en" or "ru",
  sound = true,
  debug = false,
  fontSize = 12,
  watchApart = true,          -- keep following the buddy's XP while he is not in our group
  gapAlert = 0.10,            -- alert when one of us gains this much more (fraction of a level) in a session; 0 = off
  scale = 1,
  minimap = { hide = false },
  window = { point = "CENTER", x = 0, y = 0 },
  xpTable = {},               -- [level] = xp needed for it, learnt from the game (for sanity checks)
  snaps = {},                 -- [buddy character] = { level, xp, xpMax, progress, t }
  log = {},                   -- newest first
  noAddonCount = 0,
}

function DB.Init()
  local db = _G.XPBuddyDB
  if type(db) ~= "table" or db.dbVersion ~= VERSION then db = {} end
  defaults(db, GLOBAL_DEFAULTS)
  _G.XPBuddyDB = db
  XB.db = db
end

local mod = XB:NewModule("DB")
function mod:Init() DB.Init() end
