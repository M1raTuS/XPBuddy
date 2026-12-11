-- Core/Locale.lua: UI strings in English and Russian, switchable at runtime (XB.db.lang).
local _, XB = ...

local en = {
  TITLE = "XPBuddy",
  SETTINGS = "XPBuddy settings",
  LANGUAGE = "Language",
  OPT_MINIMAP = "Show minimap button",
  OPT_SOUND = "Alert sound",
  OPT_FONT = "Font size",
  BUDDY_TAG = "Buddy's BattleTag",
  DEBUG_ON = "Debug ON: every step is printed to chat. /xb debug to switch off.",
  DEBUG_OFF = "Debug off.",
  FRIENDS_HEADER = "Battle.net friends as the game sees them (tag | in WoW | client | character):",
  FRIENDS_EMPTY = "The game returned no Battle.net friends.",
  FONT_SET = "Font size: %d",
  CMD_DEBUG = "print every step to chat (on / off)",
  CMD_FRIENDS = "list Battle.net friends as the game sees them",
  CMD_FONT = "set the font size (9–20)",
  SAVE = "Save",
  YOU = "You",
  BUDDY = "Buddy",
  LAST_SEEN = "last seen",
  SYNC_NOW = "Sync now",
  NO_DATA = "no data yet",
  LOG_EMPTY = "Nothing yet. Alerts will show up here.",
  LOG_TITLE = "Log",
  LOG_CLEAR = "Clear",
  NOADDON_COUNT = "Times seen without the addon: %d",

  STATUS_IDLE = "Set your buddy's BattleTag: /xb set Name#1234",
  STATUS_NOTFRIEND = "Not in your Battle.net friends",
  STATUS_OFFLINE = "Buddy is not in WoW",
  STATUS_APART = "Buddy is online, not in your group",
  STATUS_WAITING = "Waiting for the buddy's addon…",
  STATUS_SYNCED = "Synced",
  STATUS_NOADDON = "Buddy is in your group WITHOUT XPBuddy!",

  FMT_LEVEL = "lvl %d",
  FMT_PROGRESS = "lvl %d + %d%%",
  FMT_DELTA_LEVELS = "%.2f levels",
  FMT_DELTA_PCT = "%.1f%% of a level",

  ALERT_FIRST = "First sync: %s is %s, you are %s.",
  ALERT_SOLO = "%s levelled %s WITHOUT you (was %s, now %s)!",
  ALERT_CLEAN = "%s did not level without you (%s).",
  ALERT_AHEAD = "%s is ahead of you by %s.",
  ALERT_BEHIND = "You are ahead of %s by %s.",
  ALERT_EVEN = "You are even.",
  ALERT_NOADDON = "%s is in your group but XPBuddy does not answer: the addon is off or not installed.",
  ALERT_NOADDON_LEVEL = "By level: %s went from %d to %d without you.",
  ALERT_NOADDON_SAME = "Level unchanged (%d), but XP inside the level cannot be checked without the addon.",

  SET_OK = "Buddy set: %s",
  SET_BAD = "That does not look like a BattleTag (Name#1234).",
  RESET_OK = "Saved snapshots cleared.",
  COMMANDS = "commands:",
  CMD_TOGGLE = "open / close the window",
  CMD_SET = "set the buddy's BattleTag",
  CMD_SYNC = "ask the buddy for XP right now",
  CMD_STATUS = "print the current state",
  CMD_CONFIG = "open settings",
  CMD_MINIMAP = "show / hide the minimap button",
  CMD_RESET = "forget saved snapshots",
  MINIMAP_TT = "Click: open window",
  NO_BNET = "Battle.net API not found in this client: XPBuddy cannot work here.",
}

local ru = {
  SETTINGS = "Настройки XPBuddy",
  LANGUAGE = "Язык",
  OPT_MINIMAP = "Кнопка у миникарты",
  OPT_SOUND = "Звук оповещения",
  OPT_FONT = "Размер шрифта",
  BUDDY_TAG = "BattleTag напарника",
  DEBUG_ON = "Отладка ВКЛ: каждый шаг пишется в чат. /xb debug — выключить.",
  DEBUG_OFF = "Отладка выключена.",
  FRIENDS_HEADER = "Друзья Battle.net глазами игры (тег | в WoW | клиент | персонаж):",
  FRIENDS_EMPTY = "Игра не вернула ни одного друга Battle.net.",
  FONT_SET = "Размер шрифта: %d",
  CMD_DEBUG = "писать каждый шаг в чат (on / off)",
  CMD_FRIENDS = "показать друзей Battle.net глазами игры",
  CMD_FONT = "задать размер шрифта (9–20)",
  SAVE = "Сохранить",
  YOU = "Ты",
  BUDDY = "Напарник",
  LAST_SEEN = "видели в последний раз",
  SYNC_NOW = "Сверить сейчас",
  NO_DATA = "данных пока нет",
  LOG_EMPTY = "Пока пусто. Сюда попадут оповещения.",
  LOG_TITLE = "Журнал",
  LOG_CLEAR = "Очистить",
  NOADDON_COUNT = "Раз без аддона: %d",

  STATUS_IDLE = "Задай BattleTag напарника: /xb set Имя#1234",
  STATUS_NOTFRIEND = "Его нет в друзьях Battle.net",
  STATUS_OFFLINE = "Напарник не в WoW",
  STATUS_APART = "Напарник онлайн, но не в твоей группе",
  STATUS_WAITING = "Ждём аддон напарника…",
  STATUS_SYNCED = "Сверено",
  STATUS_NOADDON = "Напарник в группе БЕЗ XPBuddy!",

  FMT_LEVEL = "ур. %d",
  FMT_PROGRESS = "ур. %d + %d%%",
  FMT_DELTA_LEVELS = "%.2f уровня",
  FMT_DELTA_PCT = "%.1f%% уровня",

  ALERT_FIRST = "Первая сверка: %s — %s, ты — %s.",
  ALERT_SOLO = "%s накачал %s БЕЗ тебя (было %s, стало %s)!",
  ALERT_CLEAN = "%s без тебя не качался (%s).",
  ALERT_AHEAD = "%s впереди тебя на %s.",
  ALERT_BEHIND = "Ты впереди %s на %s.",
  ALERT_EVEN = "Вы идёте ровно.",
  ALERT_NOADDON = "%s в твоей группе, но XPBuddy молчит: аддон выключен или не стоит.",
  ALERT_NOADDON_LEVEL = "По уровню видно: %s вырос с %d до %d без тебя.",
  ALERT_NOADDON_SAME = "Уровень тот же (%d), но опыт внутри уровня без аддона не проверить.",

  SET_OK = "Напарник задан: %s",
  SET_BAD = "Это не похоже на BattleTag (Имя#1234).",
  RESET_OK = "Сохранённые снимки очищены.",
  COMMANDS = "команды:",
  CMD_TOGGLE = "открыть / закрыть окно",
  CMD_SET = "задать BattleTag напарника",
  CMD_SYNC = "запросить опыт у напарника прямо сейчас",
  CMD_STATUS = "показать текущее состояние",
  CMD_CONFIG = "открыть настройки",
  CMD_MINIMAP = "показать / скрыть кнопку у миникарты",
  CMD_RESET = "забыть сохранённые снимки",
  MINIMAP_TT = "Клик: открыть окно",
  NO_BNET = "В этом клиенте нет API Battle.net: XPBuddy тут работать не будет.",
}

local Locale = {}
XB.Locale = Locale

local tables = { en = en, ru = ru }
local current = "en"

-- Missing Russian keys fall back to English.
setmetatable(ru, { __index = en })

XB.L = setmetatable({}, { __index = function(_, key)
  return tables[current][key] or key
end })

function Locale.Current() return current end

function Locale.Set(lang)
  if not tables[lang] then lang = "en" end
  current = lang
  if XB.db then XB.db.lang = lang end
  XB:Fire("LOCALE_CHANGED", lang)
end

-- "lvl 12 + 34%"
XB.Format = {}
function XB.Format.Progress(p)
  local level, frac = XB.Logic.Split(p)
  return string.format(XB.L.FMT_PROGRESS, level, math.floor(frac * 100))
end

function XB.Format.Delta(d)
  if d >= 1 then return string.format(XB.L.FMT_DELTA_LEVELS, d) end
  return string.format(XB.L.FMT_DELTA_PCT, d * 100)
end

local mod = XB:NewModule("Locale")
function mod:Init()
  current = tables[XB.db.lang] and XB.db.lang or "en"
end
