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
  STATUS_WATCHING = "Not in your group: watching his XP",
  WARN_VERSION_FIXED = "%s now runs the same version (%s): warning cleared.",
  GAINS = "This session: you %s, buddy %s",
  ALERT_APART = "%s is getting XP WITHOUT you: +%s XP (%s) since you parted!",
  ALERT_GAP_BUDDY = "This session %s gained %s more than you (he %s, you %s)!",
  ALERT_GAP_ME = "This session you gained %s more than %s (you %s, he %s).",
  OPT_WATCH = "Watch him when not in my group",
  OPT_GAP = "Session gap alert (0 = off)",
  WATCH_ON = "Watching the buddy outside the group: ON.",
  WATCH_OFF = "Watching the buddy outside the group: off (only inside a group).",
  GAP_SET = "Session gap alert: %d%% of a level",
  GAP_OFF = "Session gap alert: off",
  CMD_WATCH = "follow the buddy's XP when he is not in your group (on / off)",
  CMD_GAP = "alert when the session XP gap passes N percent of a level (0 = off)",
  STATUS_NOADDON = "Buddy is in your group WITHOUT XPBuddy!",

  FMT_LEVEL = "lvl %d",
  FMT_PROGRESS = "lvl %d + %d%%",
  FMT_DELTA_LEVELS = "%.2f levels",
  FMT_DELTA_PCT = "%.1f%% of a level",

  ALERT_FIRST = "First sync: %s is %s, you are %s.",
  ALERT_SOLO = "%s gained %s XP (%s) WITHOUT you (was %s, now %s)!",
  ALERT_CLEAN = "%s did not level without you (%s).",
  ALERT_AHEAD = "%s is ahead of you by %s.",
  ALERT_BEHIND = "You are ahead of %s by %s.",
  ALERT_EVEN = "You are even.",
  ALERT_NOADDON = "%s is in your group but XPBuddy does not answer: the addon is off or not installed.",
  ALERT_NOADDON_LEVEL = "By level: %s went from %d to %d without you.",
  ALERT_NOADDON_SAME = "Level unchanged (%d), but XP inside the level cannot be checked without the addon.",

  PEER = "buddy",
  WARN_PREFIX = "WARNING",
  WARN_LEGACY = "%s runs an OLD XPBuddy (before 1.1): the check is unreliable. Make him update!",
  WARN_ANCIENT = "%s runs the very FIRST XPBuddy: nothing can be compared. Make him update!",
  WARN_VERSION = "%s runs XPBuddy %s, you run %s. Versions differ: update both!",
  WARN_TAMPER = "%s has the SAME version (%s) but a DIFFERENT code fingerprint (%s vs yours %s): his addon was EDITED!",
  WARN_XP_OVER = "%s reports %d XP while the level needs only %d: the numbers are FAKED.",
  WARN_XPMAX = "%s reports %d XP needed for level %d, but that level needs %d: the numbers are FAKED.",
  WARN_LEVEL = "%s's addon says level %d, but the game shows %d: the numbers are FAKED.",
  WARN_BACKWARDS = "%s's progress went BACKWARDS (%s -> %s): the numbers are FAKED.",
  WARN_SHORT_LEGACY = "Buddy has an old XPBuddy",
  WARN_SHORT_ANCIENT = "Buddy has the first XPBuddy",
  WARN_SHORT_VERSION = "Versions differ: %s vs %s",
  WARN_SHORT_TAMPER = "Buddy's addon was EDITED",
  WARN_SHORT_FAKE = "Buddy's numbers look FAKED",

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
  STATUS_WATCHING = "Не в группе: слежу за его опытом",
  WARN_VERSION_FIXED = "У %s теперь такая же версия (%s): предупреждение снято.",
  GAINS = "За сессию: ты %s, напарник %s",
  ALERT_APART = "%s получает опыт БЕЗ тебя: +%s опыта (%s) с тех пор, как вы разошлись!",
  ALERT_GAP_BUDDY = "За эту сессию %s набрал на %s больше тебя (он %s, ты %s)!",
  ALERT_GAP_ME = "За эту сессию ты набрал на %s больше, чем %s (ты %s, он %s).",
  OPT_WATCH = "Следить, когда он не в группе",
  OPT_GAP = "Порог разрыва за сессию (0 = выкл)",
  WATCH_ON = "Слежу за напарником вне группы: ВКЛ.",
  WATCH_OFF = "Слежу за напарником вне группы: выкл (только в группе).",
  GAP_SET = "Порог разрыва за сессию: %d%% уровня",
  GAP_OFF = "Порог разрыва за сессию: выкл",
  CMD_WATCH = "следить за опытом напарника, когда он не в группе (on / off)",
  CMD_GAP = "тревога, если разрыв по опыту за сессию больше N процентов уровня (0 = выкл)",
  STATUS_NOADDON = "Напарник в группе БЕЗ XPBuddy!",

  FMT_LEVEL = "ур. %d",
  FMT_PROGRESS = "ур. %d + %d%%",
  FMT_DELTA_LEVELS = "%.2f уровня",
  FMT_DELTA_PCT = "%.1f%% уровня",

  ALERT_FIRST = "Первая сверка: %s — %s, ты — %s.",
  ALERT_SOLO = "%s набрал %s опыта (%s) БЕЗ тебя (было %s, стало %s)!",
  ALERT_CLEAN = "%s без тебя не качался (%s).",
  ALERT_AHEAD = "%s впереди тебя на %s.",
  ALERT_BEHIND = "Ты впереди %s на %s.",
  ALERT_EVEN = "Вы идёте ровно.",
  ALERT_NOADDON = "%s в твоей группе, но XPBuddy молчит: аддон выключен или не стоит.",
  ALERT_NOADDON_LEVEL = "По уровню видно: %s вырос с %d до %d без тебя.",
  ALERT_NOADDON_SAME = "Уровень тот же (%d), но опыт внутри уровня без аддона не проверить.",

  PEER = "напарник",
  WARN_PREFIX = "ВНИМАНИЕ",
  WARN_LEGACY = "У %s СТАРЫЙ XPBuddy (до 1.1): проверка ненадёжна. Пусть обновит!",
  WARN_ANCIENT = "У %s самая ПЕРВАЯ версия XPBuddy: сравнивать нечего. Пусть обновит!",
  WARN_VERSION = "У %s XPBuddy %s, у тебя %s. Версии разные: обновите оба!",
  WARN_TAMPER = "У %s ТА ЖЕ версия (%s), но ДРУГОЙ отпечаток кода (%s, у тебя %s): аддон ПРАВИЛИ!",
  WARN_XP_OVER = "%s шлёт %d опыта при максимуме уровня %d: цифры ПОДДЕЛАНЫ.",
  WARN_XPMAX = "%s шлёт %d опыта на уровень %d, а по игре на него нужно %d: цифры ПОДДЕЛАНЫ.",
  WARN_LEVEL = "Аддон %s говорит уровень %d, а игра показывает %d: цифры ПОДДЕЛАНЫ.",
  WARN_BACKWARDS = "Прогресс %s пошёл НАЗАД (%s -> %s): цифры ПОДДЕЛАНЫ.",
  WARN_SHORT_LEGACY = "У напарника старый XPBuddy",
  WARN_SHORT_ANCIENT = "У напарника первая версия XPBuddy",
  WARN_SHORT_VERSION = "Версии разные: %s и %s",
  WARN_SHORT_TAMPER = "Аддон напарника ПРАВИЛИ",
  WARN_SHORT_FAKE = "Цифры напарника похожи на ПОДДЕЛКУ",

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
-- 12345 -> "12 345"
function XB.Format.Num(n)
  local s = tostring(math.floor((n or 0) + 0.5))
  local r = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (r:gsub("^ ", ""))
end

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
