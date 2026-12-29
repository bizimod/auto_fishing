-- ============================================================================
-- Arizona Fishing Suite для MoonLoader
-- Автоловля (мини-игра «Изгиб удилища») и авторазделка рыбы (голова и хвост,
-- брюхо, икра) в одном скрипте. Режимы взаимоисключающие.
-- Работает по пикселям экрана (GDI-захват), память игры не читает.
-- Требования: MoonLoader 0.26+, mimgui, SAMPFUNCS (lib.samp.events), inicfg,
-- encoding, lib.moonloader.
--
-- Управление:
--   /afs menu    - открыть/закрыть меню (также F9)
--   /afs fish    - включить/выключить автоловлю
--   /afs cut     - включить/выключить авторазделку (также F10)
--   /afs [fish|cut|off|menu|stats|reset|resetall|debug|log|help]
--   /afish [...] - совместимость: вкл/выкл ловлю
--   /fc [...]    - совместимость: вкл/выкл разделку
--
-- Файлы:
--   moonloader/config/ArizonaFishingSuite.ini
--   moonloader/config/ArizonaFishingSuite_stats.txt
--   moonloader/config/ArizonaFishingSuite_debug.log (если включён лог)
--
-- Отладочный лог включается/выключается в настройках или командой /afs log.
-- При включении файл дополняется; при старте скрипта с включённым логом
-- файл перезаписывается, чтобы не разрастался.
-- ============================================================================

script_name("Arizona Fishing Suite")
script_author("DeepSeek Harness")
script_version("1.0.1")
script_description("Автоловля и авторазделка рыбы Arizona RP: режимы по выбору, общая статистика и отладочный лог")

require "lib.moonloader"
local imgui = require "mimgui"
local new = imgui.new
local inicfg = require "inicfg"
local encoding = require "encoding"
local ffi = require "ffi"
local bit = require "bit"
local sampev = require "lib.samp.events"

encoding.default = "CP1251"
local u8 = encoding.UTF8

local SUITE_VERSION = "1.0.1"

-- Мини-трасса загрузки: помогает понять, на каком этапе скрипт падает,
-- если moonloader.log обрывается на строке "New script".
local BOOT_LOG_PATH = getWorkingDirectory() .. "\\config\\ArizonaFishingSuite_boot.log"
local boot_fh = io.open(BOOT_LOG_PATH, "w")
local function boot(msg)
    if not boot_fh then return end
    boot_fh:write(os.date("%H:%M:%S"), " ", msg, "\n")
    boot_fh:flush()
end
boot("start")

-- ============================================================================
-- WinAPI через FFI (объявления двух ядер с разными префиксами)
-- ============================================================================
ffi.cdef[[
typedef struct { long left; long top; long right; long bottom; } AFB_RECT;
typedef struct { long x; long y; } AFB_POINT;

typedef struct {
    unsigned int biSize;
    int biWidth;
    int biHeight;
    unsigned short biPlanes;
    unsigned short biBitCount;
    unsigned int biCompression;
    unsigned int biSizeImage;
    int biXPelsPerMeter;
    int biYPelsPerMeter;
    unsigned int biClrUsed;
    unsigned int biClrImportant;
} AFB_BITMAPINFOHEADER;
typedef struct { AFB_BITMAPINFOHEADER bmiHeader; unsigned int bmiColors[3]; } AFB_BITMAPINFO;

void* __stdcall AFB_GetDC(void*) __asm__("GetDC");
int __stdcall AFB_ReleaseDC(void*, void*) __asm__("ReleaseDC");
void* __stdcall AFB_CreateCompatibleDC(void*) __asm__("CreateCompatibleDC");
void* __stdcall AFB_CreateCompatibleBitmap(void*, int, int) __asm__("CreateCompatibleBitmap");
void* __stdcall AFB_SelectObject(void*, void*) __asm__("SelectObject");
int __stdcall AFB_BitBlt(void*, int, int, int, int, void*, int, int, unsigned int) __asm__("BitBlt");
int __stdcall AFB_GetDIBits(void*, void*, unsigned int, unsigned int, void*, AFB_BITMAPINFO*, unsigned int) __asm__("GetDIBits");
int __stdcall AFB_DeleteObject(void*) __asm__("DeleteObject");
int __stdcall AFB_DeleteDC(void*) __asm__("DeleteDC");
void __stdcall AFB_keybd_event(unsigned char, unsigned char, unsigned long, uintptr_t) __asm__("keybd_event");
void __stdcall AFB_mouse_event(unsigned int, unsigned int, unsigned int, unsigned int, uintptr_t) __asm__("mouse_event");
void* __stdcall AFB_GetForegroundWindow(void) __asm__("GetForegroundWindow");
unsigned long __stdcall AFB_GetWindowThreadProcessId(void*, unsigned long*) __asm__("GetWindowThreadProcessId");
unsigned long __stdcall AFB_GetCurrentProcessId(void) __asm__("GetCurrentProcessId");
unsigned long long __stdcall AFB_GetTickCount64(void) __asm__("GetTickCount64");
int __stdcall AFB_GetClientRect(void*, AFB_RECT*) __asm__("GetClientRect");
int __stdcall AFB_ClientToScreen(void*, AFB_POINT*) __asm__("ClientToScreen");
int __stdcall AFB_SetCursorPos(int, int) __asm__("SetCursorPos");
int __stdcall AFB_GetCursorPos(AFB_POINT*) __asm__("GetCursorPos");

typedef struct { long left; long top; long right; long bottom; } AFC_RECT;
typedef struct { long x; long y; } AFC_POINT;

typedef struct {
    unsigned int biSize;
    int biWidth;
    int biHeight;
    unsigned short biPlanes;
    unsigned short biBitCount;
    unsigned int biCompression;
    unsigned int biSizeImage;
    int biXPelsPerMeter;
    int biYPelsPerMeter;
    unsigned int biClrUsed;
    unsigned int biClrImportant;
} AFC_BITMAPINFOHEADER;
typedef struct { AFC_BITMAPINFOHEADER bmiHeader; unsigned int bmiColors[3]; } AFC_BITMAPINFO;

void* __stdcall AFC_GetDC(void*) __asm__("GetDC");
int __stdcall AFC_ReleaseDC(void*, void*) __asm__("ReleaseDC");
void* __stdcall AFC_CreateCompatibleDC(void*) __asm__("CreateCompatibleDC");
void* __stdcall AFC_CreateCompatibleBitmap(void*, int, int) __asm__("CreateCompatibleBitmap");
void* __stdcall AFC_SelectObject(void*, void*) __asm__("SelectObject");
int __stdcall AFC_BitBlt(void*, int, int, int, int, void*, int, int, unsigned int) __asm__("BitBlt");
int __stdcall AFC_GetDIBits(void*, void*, unsigned int, unsigned int, void*, AFC_BITMAPINFO*, unsigned int) __asm__("GetDIBits");
int __stdcall AFC_DeleteObject(void*) __asm__("DeleteObject");
int __stdcall AFC_DeleteDC(void*) __asm__("DeleteDC");
void __stdcall AFC_keybd_event(unsigned char, unsigned char, unsigned long, uintptr_t) __asm__("keybd_event");
void __stdcall AFC_mouse_event(unsigned int, unsigned int, unsigned int, unsigned int, uintptr_t) __asm__("mouse_event");
int __stdcall AFC_SetCursorPos(int, int) __asm__("SetCursorPos");
void* __stdcall AFC_GetForegroundWindow(void) __asm__("GetForegroundWindow");
unsigned long __stdcall AFC_GetWindowThreadProcessId(void*, unsigned long*) __asm__("GetWindowThreadProcessId");
unsigned long __stdcall AFC_GetCurrentProcessId(void) __asm__("GetCurrentProcessId");
unsigned long long __stdcall AFC_GetTickCount64(void) __asm__("GetTickCount64");
int __stdcall AFC_GetClientRect(void*, AFC_RECT*) __asm__("GetClientRect");
int __stdcall AFC_ClientToScreen(void*, AFC_POINT*) __asm__("ClientToScreen");
]]
boot("ffi.cdef done")

local gdi = ffi.load("gdi32")
local user32 = ffi.load("user32")
local kernel32 = ffi.load("kernel32")
local NULL = ffi.cast("void*", 0)
boot("ffi libs done")

local function now_ms()
    return tonumber(kernel32.AFB_GetTickCount64())
end

local function is_game_foreground()
    local hwnd = user32.AFB_GetForegroundWindow()
    if hwnd == NULL then return false end
    local pid = ffi.new("unsigned long[1]")
    user32.AFB_GetWindowThreadProcessId(hwnd, pid)
    return tonumber(pid[0]) == tonumber(kernel32.AFB_GetCurrentProcessId())
end

-- ============================================================================
-- Общие настройки (один INI на весь скрипт)
-- ============================================================================
local DEFAULTS = {
    settings = {
        -- ловля
        fishTarget = 1,          -- 0 = только жёлтая зона, 1 = зелёная + жёлтая
        fishPress = 0,           -- 0 = Пробел, 1 = ЛКМ
        fishHold = false,        -- удерживать клавишу вместо частых нажатий
        fishAutoHook = true,     -- автоподсечка ENTER по сообщению о поклёвке
        fishAutoRecast = true,   -- автоперезаброс после поимки
        fishTapHoldMs = 20,
        fishCooldownMs = 60,
        fishCaptureDelayMs = 2,
        fishHookMinMs = 350,
        fishHookMaxMs = 800,
        fishRecastDelayMs = 1800,
        -- разделка
        cutConfirmModals = true, -- подтверждать «Свежий улов» / «Разделка завершена»
        cutAutoNext = false,     -- запускать следующую разделку по HOTKEY
        cutAutoNextKey = 6,      -- 1..12 = F1..F12
        cutAutoNextDelayMs = 1300,
        cutHoldMs = 2400,
        cutStepDelayMs = 8,
        cutPollIdleMs = 110,
        cutPollActiveMs = 22,
        -- интерфейс и отладка
        showOverlay = true,
        debugOverlay = false,
        debugLog = false,
        -- версия схемы конфига (нужна для однократной миграции старых INI)
        configVersion = 2
    }
}

local function config_has_version_key()
    local f = io.open(getWorkingDirectory() .. "\\config\\ArizonaFishingSuite.ini", "r")
    if not f then return false end
    local found = false
    for line in f:lines() do
        if line:match("^%s*configVersion%s*=") then found = true; break end
    end
    f:close()
    return found
end

local cfg = inicfg.load(DEFAULTS, "ArizonaFishingSuite.ini") or {}
-- Проверяем сам файл, а не таблицу inicfg: некоторые версии inicfg могут
-- заранее подмешивать значения по умолчанию.
local legacy_config = not config_has_version_key()
if type(cfg.settings) ~= "table" then cfg.settings = {} end
for k, v in pairs(DEFAULTS.settings) do
    if cfg.settings[k] == nil or type(cfg.settings[k]) ~= type(v) then
        cfg.settings[k] = v
    end
end
if legacy_config then
    -- Старый дефолт «только жёлтая зона» слишком узкий для новой мини-игры.
    -- Один раз переводим такие конфиги на «зелёная + жёлтая».
    cfg.settings.fishTarget = 1
    cfg.settings.configVersion = 2
end

local f_target = new.int(cfg.settings.fishTarget)
local f_press = new.int(cfg.settings.fishPress)
local f_hold = new.bool(cfg.settings.fishHold)
local f_autohook = new.bool(cfg.settings.fishAutoHook)
local f_autorecast = new.bool(cfg.settings.fishAutoRecast)
local f_tap = new.int(cfg.settings.fishTapHoldMs)
local f_cooldown = new.int(cfg.settings.fishCooldownMs)
local f_capture_delay = new.int(cfg.settings.fishCaptureDelayMs)
local f_hook_min = new.int(cfg.settings.fishHookMinMs)
local f_hook_max = new.int(cfg.settings.fishHookMaxMs)
local f_recast_delay = new.int(cfg.settings.fishRecastDelayMs)

local c_confirm = new.bool(cfg.settings.cutConfirmModals)
local c_autonext = new.bool(cfg.settings.cutAutoNext)
local c_nextkey = new.int(cfg.settings.cutAutoNextKey)
local c_nextdelay = new.int(cfg.settings.cutAutoNextDelayMs)
local c_hold = new.int(cfg.settings.cutHoldMs)
local c_step = new.int(cfg.settings.cutStepDelayMs)
local c_poll_idle = new.int(cfg.settings.cutPollIdleMs)
local c_poll_active = new.int(cfg.settings.cutPollActiveMs)

local show_overlay = new.bool(cfg.settings.showOverlay)
local debug_mode = new.bool(cfg.settings.debugOverlay)
local debug_log = new.bool(cfg.settings.debugLog)

local function clamp_fish()
    if f_target[0] < 0 or f_target[0] > 1 then f_target[0] = 0 end
    if f_press[0] < 0 or f_press[0] > 1 then f_press[0] = 0 end
    if f_tap[0] < 5 then f_tap[0] = 5 end
    if f_tap[0] > 200 then f_tap[0] = 200 end
    if f_cooldown[0] < 30 then f_cooldown[0] = 30 end
    if f_cooldown[0] > 1000 then f_cooldown[0] = 1000 end
    if f_capture_delay[0] < 1 then f_capture_delay[0] = 1 end
    if f_capture_delay[0] > 100 then f_capture_delay[0] = 100 end
    if f_hook_min[0] < 50 then f_hook_min[0] = 50 end
    if f_hook_min[0] > 1500 then f_hook_min[0] = 1500 end
    if f_hook_max[0] < f_hook_min[0] then f_hook_max[0] = f_hook_min[0] end
    if f_hook_max[0] > 2500 then f_hook_max[0] = 2500 end
    if f_recast_delay[0] < 500 then f_recast_delay[0] = 500 end
    if f_recast_delay[0] > 8000 then f_recast_delay[0] = 8000 end
end

local function clamp_cut()
    if c_nextkey[0] < 1 then c_nextkey[0] = 1 end
    if c_nextkey[0] > 12 then c_nextkey[0] = 12 end
    if c_nextdelay[0] < 500 then c_nextdelay[0] = 500 end
    if c_nextdelay[0] > 5000 then c_nextdelay[0] = 5000 end
    if c_hold[0] < 800 then c_hold[0] = 800 end
    if c_hold[0] > 5000 then c_hold[0] = 5000 end
    if c_step[0] < 2 then c_step[0] = 2 end
    if c_step[0] > 40 then c_step[0] = 40 end
    if c_poll_idle[0] < 40 then c_poll_idle[0] = 40 end
    if c_poll_idle[0] > 400 then c_poll_idle[0] = 400 end
    if c_poll_active[0] < 10 then c_poll_active[0] = 10 end
    if c_poll_active[0] > 100 then c_poll_active[0] = 100 end
end
clamp_fish()
clamp_cut()
boot("config done")

local function save_cfg()
    clamp_fish()
    clamp_cut()
    local s = cfg.settings
    s.fishTarget = f_target[0]
    s.fishPress = f_press[0]
    s.fishHold = f_hold[0]
    s.fishAutoHook = f_autohook[0]
    s.fishAutoRecast = f_autorecast[0]
    s.fishTapHoldMs = f_tap[0]
    s.fishCooldownMs = f_cooldown[0]
    s.fishCaptureDelayMs = f_capture_delay[0]
    s.fishHookMinMs = f_hook_min[0]
    s.fishHookMaxMs = f_hook_max[0]
    s.fishRecastDelayMs = f_recast_delay[0]
    s.cutConfirmModals = c_confirm[0]
    s.cutAutoNext = c_autonext[0]
    s.cutAutoNextKey = c_nextkey[0]
    s.cutAutoNextDelayMs = c_nextdelay[0]
    s.cutHoldMs = c_hold[0]
    s.cutStepDelayMs = c_step[0]
    s.cutPollIdleMs = c_poll_idle[0]
    s.cutPollActiveMs = c_poll_active[0]
    s.showOverlay = show_overlay[0]
    s.debugOverlay = debug_mode[0]
    s.debugLog = debug_log[0]
    inicfg.save(cfg, "ArizonaFishingSuite.ini")
end
if legacy_config then save_cfg() end

-- ============================================================================
-- Состояние режима (0 = выкл, 1 = ловля, 2 = разделка)
-- ============================================================================
local suite = { mode = 0 }
local main_win = new.bool(false)

local MODE_NAMES = { [0] = "Выкл", [1] = "Ловля", [2] = "Разделка" }
local function mode_name(m)
    return MODE_NAMES[m] or MODE_NAMES[0]
end

local function chat(msg)
    if isSampAvailable() then
        sampAddChatMessage("{FFD166}[AFS] {FFFFFF}" .. msg, -1)
    end
end

-- ============================================================================
-- Лента действий (показывается на «Главной»)
-- ============================================================================
local activity = {}
local function activity_add(text, kind)
    activity[#activity + 1] = { t = os.date("%H:%M:%S"), text = text, kind = kind or "info" }
    while #activity > 40 do table.remove(activity, 1) end
end

-- ============================================================================
-- Отладочный лог в файл
-- ============================================================================
local DEBUG_LOG_PATH = getWorkingDirectory() .. "\\config\\ArizonaFishingSuite_debug.log"
local log_fh = nil

local function debug_log_close()
    if log_fh then
        local ok = pcall(function()
            log_fh:write(os.date("%H:%M:%S"), " [LOG] ", u8("логирование остановлено"), "\n")
            log_fh:flush()
            log_fh:close()
        end)
        log_fh = nil
    end
end

local function debug_log_open(truncate)
    debug_log_close()
    local f, err = io.open(DEBUG_LOG_PATH, truncate and "w" or "a")
    if not f then return false, err end
    log_fh = f
    f:write(u8(string.format("=== Arizona Fishing Suite v%s | %s | режим=%s | лог запущен ===\n",
        SUITE_VERSION, os.date("%Y-%m-%d %H:%M:%S"), mode_name(suite.mode))))
    f:flush()
    return true
end

local function dlog(tag, fmt, ...)
    if not debug_log[0] then return end
    if not log_fh then
        local ok = debug_log_open(false)
        if not ok then return end
    end
    local okf, msg = pcall(string.format, fmt, ...)
    if not okf then msg = tostring(fmt) end
    local okw = pcall(function()
        log_fh:write(os.date("%H:%M:%S"), " [", tostring(tag), "] ", u8(tostring(msg)), "\n")
        log_fh:flush()
    end)
    if not okw then log_fh = nil end
end

-- ============================================================================
-- Объединённая статистика
-- ============================================================================
local function new_stats()
    return {
        caught = 0, lost = 0, items = 0, money = 0,
        processed = 0, noCaviar = 0, red = 0, black = 0, gold = 0,
        fishCaught = {}, fishCut = {}
    }
end

local sess_stats = new_stats()
local today_stats = new_stats()
local all_stats = new_stats()
local today_key = ""

local STATS_FILE = getWorkingDirectory() .. "\\config\\ArizonaFishingSuite_stats.txt"
local LEGACY_FISH_STATS = getWorkingDirectory() .. "\\config\\ArizonaFishingBot_stats.txt"
local LEGACY_CUT_STATS = getWorkingDirectory() .. "\\config\\ArizonaFishCutter_stats.txt"

local save_stats

-- Игровой день для дневной статистики: сброс в 05:00 МСК = 02:00 UTC.
local function game_day_key()
    return os.date("!%Y%m%d", os.time() - 2 * 3600)
end

local function reset_stats_table(t)
    t.caught, t.lost, t.items, t.money = 0, 0, 0, 0
    t.processed, t.noCaviar, t.red, t.black, t.gold = 0, 0, 0, 0, 0
    t.fishCaught = {}
    t.fishCut = {}
end

local function jars_total(s)
    return (s.red or 0) + (s.black or 0) + (s.gold or 0)
end

local function ensure_day()
    local key = game_day_key()
    if key ~= today_key then
        today_key = key
        reset_stats_table(today_stats)
        if save_stats then save_stats() end
    end
end

local function stats_text(s)
    return string.format("поймано %d, упущено %d, предметов %d, продано $%d, разделано %d, банок %d (кр. %d, чёрн. %d, зол. %d), без икры %d",
        s.caught, s.lost, s.items, s.money, s.processed, jars_total(s), s.red, s.black, s.gold, s.noCaviar)
end

local function stats_summary()
    chat("Сессия: " .. stats_text(sess_stats))
    chat("Сегодня: " .. stats_text(today_stats))
    chat("Всего: " .. stats_text(all_stats))
end

-- Импорт статистики из старых одиночных скриптов (только если нового файла ещё нет).
local function import_legacy_stats()
    local imported = false

    local f = io.open(LEGACY_FISH_STATS, "r")
    if f then
        for line in f:lines() do
            line = line:gsub("\r$", "")
            local k, v = line:match("^([^=]+)=(.*)$")
            if k == "total" then
                all_stats.caught = tonumber(v) or 0
            elseif k == "items" then
                all_stats.items = tonumber(v) or 0
            elseif k == "lost" then
                all_stats.lost = tonumber(v) or 0
            elseif k == "money" then
                all_stats.money = tonumber(v) or 0
            elseif k == "fish" then
                local name, cnt = v:match("^(.-)\t(%d+)$")
                if name and name ~= "" then
                    all_stats.fishCaught[name] = (all_stats.fishCaught[name] or 0) + (tonumber(cnt) or 0)
                end
            end
        end
        f:close()
        imported = true
    end

    local fc = io.open(LEGACY_CUT_STATS, "r")
    if fc then
        local values = {}
        local fish_all, fish_today = {}, {}
        for line in fc:lines() do
            line = line:gsub("\r$", "")
            local k, v = line:match("^([^=]+)=(.*)$")
            if k == "fish" then
                local name, cnt = v:match("^(.-)\t(%d+)$")
                if name and name ~= "" then fish_all[name] = tonumber(cnt) or 0 end
            elseif k == "today_fish" then
                local name, cnt = v:match("^(.-)\t(%d+)$")
                if name and name ~= "" then fish_today[name] = tonumber(cnt) or 0 end
            elseif k then
                values[k] = v
            end
        end
        fc:close()
        local function num(k) return tonumber(values[k]) or 0 end
        all_stats.processed = num("processed")
        all_stats.noCaviar = num("noCaviar")
        all_stats.red = num("red")
        all_stats.black = num("black")
        all_stats.gold = num("gold")
        all_stats.fishCut = fish_all
        if values.today_key == game_day_key() then
            today_stats.processed = num("today_processed")
            today_stats.noCaviar = num("today_noCaviar")
            today_stats.red = num("today_red")
            today_stats.black = num("today_black")
            today_stats.gold = num("today_gold")
            today_stats.fishCut = fish_today
        end
        imported = true
    end

    return imported
end

local function load_stats()
    reset_stats_table(sess_stats)
    reset_stats_table(today_stats)
    reset_stats_table(all_stats)
    today_key = game_day_key()

    local f = io.open(STATS_FILE, "r")
    if not f then
        if import_legacy_stats() then
            if save_stats then save_stats() end
            dlog("STATS", "статистика импортирована из старых файлов ArizonaFishingBot/FishCutter")
        end
        return
    end

    local values = {}
    local fish_all, fish_today = {}, {}
    for line in f:lines() do
        line = line:gsub("\r$", "")
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "fish" then
            local name, c, p = v:match("^(.-)\t(%d+)\t(%d+)$")
            if name and name ~= "" then
                fish_all[name] = { caught = tonumber(c) or 0, cut = tonumber(p) or 0 }
            end
        elseif k == "today_fish" then
            local name, c, p = v:match("^(.-)\t(%d+)\t(%d+)$")
            if name and name ~= "" then
                fish_today[name] = { caught = tonumber(c) or 0, cut = tonumber(p) or 0 }
            end
        elseif k then
            values[k] = v
        end
    end
    f:close()

    local function num(k) return tonumber(values[k]) or 0 end
    all_stats.caught = num("caught")
    all_stats.lost = num("lost")
    all_stats.items = num("items")
    all_stats.money = num("money")
    all_stats.processed = num("processed")
    all_stats.noCaviar = num("noCaviar")
    all_stats.red = num("red")
    all_stats.black = num("black")
    all_stats.gold = num("gold")
    for name, v in pairs(fish_all) do
        if v.caught > 0 then all_stats.fishCaught[name] = v.caught end
        if v.cut > 0 then all_stats.fishCut[name] = v.cut end
    end

    if values.today_key == game_day_key() then
        today_stats.caught = num("today_caught")
        today_stats.lost = num("today_lost")
        today_stats.items = num("today_items")
        today_stats.money = num("today_money")
        today_stats.processed = num("today_processed")
        today_stats.noCaviar = num("today_noCaviar")
        today_stats.red = num("today_red")
        today_stats.black = num("today_black")
        today_stats.gold = num("today_gold")
        for name, v in pairs(fish_today) do
            if v.caught > 0 then today_stats.fishCaught[name] = v.caught end
            if v.cut > 0 then today_stats.fishCut[name] = v.cut end
        end
    else
        reset_stats_table(today_stats)
        today_key = game_day_key()
        if save_stats then save_stats() end
    end
end

save_stats = function()
    local f = io.open(STATS_FILE, "w")
    if not f then
        dlog("STATS", "не удалось записать файл статистики: %s", STATS_FILE)
        return
    end
    f:write("caught=", tostring(all_stats.caught), "\n")
    f:write("lost=", tostring(all_stats.lost), "\n")
    f:write("items=", tostring(all_stats.items), "\n")
    f:write("money=", tostring(all_stats.money), "\n")
    f:write("processed=", tostring(all_stats.processed), "\n")
    f:write("noCaviar=", tostring(all_stats.noCaviar), "\n")
    f:write("red=", tostring(all_stats.red), "\n")
    f:write("black=", tostring(all_stats.black), "\n")
    f:write("gold=", tostring(all_stats.gold), "\n")
    f:write("today_key=", today_key, "\n")
    f:write("today_caught=", tostring(today_stats.caught), "\n")
    f:write("today_lost=", tostring(today_stats.lost), "\n")
    f:write("today_items=", tostring(today_stats.items), "\n")
    f:write("today_money=", tostring(today_stats.money), "\n")
    f:write("today_processed=", tostring(today_stats.processed), "\n")
    f:write("today_noCaviar=", tostring(today_stats.noCaviar), "\n")
    f:write("today_red=", tostring(today_stats.red), "\n")
    f:write("today_black=", tostring(today_stats.black), "\n")
    f:write("today_gold=", tostring(today_stats.gold), "\n")

    local names = {}
    for name in pairs(all_stats.fishCaught) do names[name] = true end
    for name in pairs(all_stats.fishCut) do names[name] = true end
    local list = {}
    for name in pairs(names) do list[#list + 1] = name end
    table.sort(list)
    for _, name in ipairs(list) do
        local c = all_stats.fishCaught[name] or 0
        local p = all_stats.fishCut[name] or 0
        if c > 0 or p > 0 then
            f:write("fish=", name, "\t", tostring(c), "\t", tostring(p), "\n")
        end
    end

    local tnames = {}
    for name in pairs(today_stats.fishCaught) do tnames[name] = true end
    for name in pairs(today_stats.fishCut) do tnames[name] = true end
    local tlist = {}
    for name in pairs(tnames) do tlist[#tlist + 1] = name end
    table.sort(tlist)
    for _, name in ipairs(tlist) do
        local c = today_stats.fishCaught[name] or 0
        local p = today_stats.fishCut[name] or 0
        if c > 0 or p > 0 then
            f:write("today_fish=", name, "\t", tostring(c), "\t", tostring(p), "\n")
        end
    end
    f:close()
end

local function add_caught(name, n)
    n = n or 1
    ensure_day()
    for _, s in ipairs({ sess_stats, today_stats, all_stats }) do
        s.caught = s.caught + n
        s.fishCaught[name] = (s.fishCaught[name] or 0) + n
    end
    save_stats()
end

local function add_item(n)
    n = n or 1
    ensure_day()
    for _, s in ipairs({ sess_stats, today_stats, all_stats }) do
        s.items = s.items + n
    end
    save_stats()
end

local function add_lost(n)
    n = n or 1
    ensure_day()
    for _, s in ipairs({ sess_stats, today_stats, all_stats }) do
        s.lost = s.lost + n
    end
    save_stats()
end

local function add_money(money)
    if not money or money <= 0 then return end
    ensure_day()
    for _, s in ipairs({ sess_stats, today_stats, all_stats }) do
        s.money = s.money + money
    end
    save_stats()
end

local function count_jars(text, kind)
    local pats = {}
    if kind == "red" then
        pats = { "Банка красной икры x(%d+)", "Банка красной икры (%d+)" }
    elseif kind == "black" then
        pats = { "Банка чёрной икры x(%d+)", "Банка черной икры x(%d+)",
                 "Банка чёрной икры (%d+)", "Банка черной икры (%d+)" }
    elseif kind == "gold" then
        pats = { "Банка золотой икры x(%d+)", "Банка золотой икры (%d+)" }
    end
    for _, p in ipairs(pats) do
        local n = tonumber(text:match(p))
        if n then return n end
    end
    return 0
end

local function add_cut(name, jars, noCav)
    ensure_day()
    for _, s in ipairs({ sess_stats, today_stats, all_stats }) do
        s.processed = s.processed + 1
        if noCav then
            s.noCaviar = s.noCaviar + 1
        else
            s.red = s.red + (jars.red or 0)
            s.black = s.black + (jars.black or 0)
            s.gold = s.gold + (jars.gold or 0)
        end
        s.fishCut[name] = (s.fishCut[name] or 0) + 1
    end
    save_stats()
end

-- ============================================================================
-- Единый обработчик чата: статистика + авто-действия ловли
-- ============================================================================
local function process_chat_message(clean)
    local caught = false

    -- 1) Обычная поимка рыбы
    local fishName = clean:match("Вы поймали рыбу%s+'([^']+)'")
    if fishName then
        add_caught(fishName, 1)
        caught = true
        activity_add("Поймана " .. fishName, "ok")
        dlog("CHAT", "поимка: %s", fishName)
    end

    -- 2) Бонусная рыба: "Вы поймали сразу N рыбы!" (первая уже посчитана выше)
    if not caught then
        local n = tonumber(clean:match("Вы поймали сразу (%d+) рыб"))
        if n and n > 1 then
            add_caught("Бонусный улов", n - 1)
            caught = true
            activity_add("Бонусный улов: ещё " .. tostring(n - 1), "ok")
            dlog("CHAT", "бонусный улов: ещё %d", n - 1)
        end
    end

    -- 3) Поимка предмета (не рыбы)
    if not caught then
        local itemName = clean:match("Вы поймали%s+'([^']+)'")
        if itemName then
            add_item(1)
            activity_add("Предмет: " .. itemName, "info")
            dlog("CHAT", "пойман предмет: %s", itemName)
        end
    end

    -- 4) Рыба ушла
    if clean:find("ослабили леску", 1, true)
        or clean:find("сорвалась с крючка", 1, true)
        or clean:find("рыба ушла", 1, true) then
        add_lost(1)
        activity_add("Рыба ушла", "warn")
        dlog("CHAT", "рыба ушла")
    end

    -- 5) Продажа рыбы
    local soldCount, soldMoneyRaw = clean:match("Вы успешно продали рыбу в кол%-ве (%d+) шт%. за%s+.-([%d%,%. ]+)")
    if not soldCount then
        soldCount, soldMoneyRaw = clean:match("продали рыбу.*кол%-ве (%d+).-за%s+([%d%,%. ]+)")
    end
    if soldCount and soldMoneyRaw then
        local money = tonumber((soldMoneyRaw:gsub("[^%d]", "")))
        add_money(money)
        activity_add(string.format("Продано %s шт. за $%d", soldCount, money or 0), "info")
        dlog("CHAT", "продажа: %s шт. за $%s", tostring(soldCount), tostring(money or 0))
    end

    -- 6) Результат разделки
    local cutName = clean:match("Вы разделали рыбу «([^»]+)»")
        or clean:match("Вы разделали рыбу '([^']+)'")
        or clean:match("Вы разделали рыбу \"([^\"]+)\"")
    if cutName then
        local noCav = clean:find("Икры в ней не оказалось", 1, true) ~= nil
        local jars = { red = 0, black = 0, gold = 0 }
        if not noCav then
            jars.red = count_jars(clean, "red")
            jars.black = count_jars(clean, "black")
            jars.gold = count_jars(clean, "gold")
        end
        add_cut(cutName, jars, noCav)
        if noCav then
            activity_add("Разделана «" .. cutName .. "»: икры нет", "info")
            dlog("CHAT", "разделка: %s, икры нет", cutName)
        else
            activity_add(string.format("Разделана «%s»: икра %d шт.", cutName,
                jars.red + jars.black + jars.gold), "ok")
            dlog("CHAT", "разделка: %s, икра %d (кр.%d чёрн.%d зол.%d)",
                cutName, jars.red + jars.black + jars.gold, jars.red, jars.black, jars.gold)
        end
    end

    -- Авто-действия ловли (подсечка/перезаброс) выполняет модуль ловли
    if Fish and Fish.on_chat then
        local ok, err = pcall(Fish.on_chat, clean, caught)
        if not ok then dlog("ERR", "Fish.on_chat: %s", tostring(err)) end
    end
end

function sampev.onServerMessage(color, text)
    if type(text) ~= "string" then return end
    local clean = text:gsub("{[%w]+}", "")
    local ok, err = pcall(process_chat_message, clean)
    if not ok then
        dlog("ERR", "обработка чата: %s | текст: %s", tostring(err), clean)
    end
end

-- ============================================================================
-- Переключение режимов, сброс статистики
-- ============================================================================
local function set_mode(m)
    if m == suite.mode then return false end
    if Fish and Fish.release then pcall(Fish.release) end
    if Cut and Cut.release then pcall(Cut.release) end
    suite.mode = m
    if Fish and Fish.reset then pcall(Fish.reset) end
    if Cut and Cut.reset then pcall(Cut.reset) end
    if m ~= 0 then main_win[0] = false end
    dlog("MODE", "режим -> %s", mode_name(m))
    activity_add("Режим: " .. mode_name(m), m ~= 0 and "info" or "warn")
    return true
end

local function toggle_mode(m)
    if suite.mode == m then set_mode(0) else set_mode(m) end
end

local function mode_suffix()
    if suite.mode == 1 then return "/afs fish - выключить, /afs menu - меню."
    elseif suite.mode == 2 then return "/afs cut - выключить, /afs menu - меню."
    end
    return ""
end

local function switch_mode_chat(m)
    if m == 0 then
        if set_mode(0) then chat("Автоматизация выключена.") end
        return
    end
    toggle_mode(m)
    if suite.mode == 0 then
        chat("Автоматизация выключена.")
    elseif suite.mode == 1 then
        chat("Включена автоловля. " .. mode_suffix())
    else
        chat("Включена авторазделка. " .. mode_suffix())
    end
end

local function reset_session()
    reset_stats_table(sess_stats)
    dlog("STATS", "сброшена статистика сессии")
    chat("Сессионная статистика сброшена.")
end

local function reset_all()
    reset_stats_table(sess_stats)
    reset_stats_table(today_stats)
    reset_stats_table(all_stats)
    save_stats()
    dlog("STATS", "сброшена статистика за всё время")
    chat("Статистика за всё время сброшена.")
end

local function set_debug_log(v, truncate)
    debug_log[0] = v and true or false
    if debug_log[0] then
        local ok, err = debug_log_open(truncate and true or false)
        if not ok then
            debug_log[0] = false
            chat("Не удалось открыть файл лога: " .. tostring(err))
            return false
        end
        dlog("LOG", "файл лога: %s", DEBUG_LOG_PATH)
    else
        debug_log_close()
    end
    save_cfg()
    return true
end

-- ============================================================================
-- Команды чата
-- ============================================================================
local function commands_help()
    chat("Команды: /afs - выкл. режим или меню; /afs fish - ловля; /afs cut - разделка; /afs off - выключить.")
    chat("/afs menu - меню; /afs stats - статистика; /afs reset - сброс сессии; /afs resetall - сброс всего.")
    chat("/afs debug - отладка оверлея; /afs log - файловый лог; /afs help - эта справка.")
    chat("Также работают /afish (ловля) и /fc (разделка) - для совместимости.")
end

local function handle_command(arg, source)
    arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd = arg:lower()
    source = source or "afs"
    dlog("CMD", "команда: /%s %s", tostring(source), cmd)

    if cmd == "" then
        if source == "afish" then
            switch_mode_chat(1)
        elseif source == "fc" then
            switch_mode_chat(2)
        elseif suite.mode == 0 then
            main_win[0] = not main_win[0]
        else
            switch_mode_chat(suite.mode)
        end
        return
    end

    if cmd == "fish" then
        switch_mode_chat(1)
    elseif cmd == "cut" then
        switch_mode_chat(2)
    elseif cmd == "off" or cmd == "stop" then
        switch_mode_chat(0)
    elseif cmd == "on" then
        if source == "afish" then switch_mode_chat(1)
        elseif source == "fc" then switch_mode_chat(2)
        else chat("Укажите режим: /afs fish или /afs cut.") end
    elseif cmd == "menu" then
        main_win[0] = not main_win[0]
    elseif cmd == "stats" then
        stats_summary()
    elseif cmd == "reset" then
        reset_session()
    elseif cmd == "resetall" then
        reset_all()
    elseif cmd == "debug" then
        debug_mode[0] = not debug_mode[0]
        save_cfg()
        chat("Отладка оверлея: " .. (debug_mode[0] and "вкл" or "выкл"))
    elseif cmd == "log" or cmd == "debuglog" then
        if debug_log[0] then
            set_debug_log(false)
            chat("Отладочный лог выключен. Файл: moonloader/config/ArizonaFishingSuite_debug.log")
        else
            if set_debug_log(true) then
                chat("Отладочный лог включён. Файл: moonloader/config/ArizonaFishingSuite_debug.log")
            end
        end
    elseif cmd == "help" then
        commands_help()
    else
        chat("Неизвестная команда. /afs help")
    end
end

-- ============================================================================
-- Загрузка статистики и запуск лога (модули ещё впереди, но лог уже нужен)
-- ============================================================================
load_stats()
if debug_log[0] then
    set_debug_log(true, true)
end
boot("stats/logger done")

-- ============================================================================
-- МОДУЛЬ ЛОВЛИ (ядро перенесено из ArizonaFishingBot без изменения алгоритмов)
-- ============================================================================
do
    -- Настройки ловли и режим из общего состояния
    local enabled = setmetatable({}, { __index = function(_, k)
        if k == 0 then return suite.mode == 1 and not main_win[0] end
    end })
    local mode = f_target
    local press_kind = f_press
    local hold_mode = f_hold
    local tap_hold = f_tap
    local cooldown = f_cooldown
    local capture_delay = f_capture_delay
    local hook_min = f_hook_min
    local hook_max = f_hook_max
    local recast_delay = f_recast_delay
    local clamp_settings = clamp_fish

-- ============================================================================
-- Ввод (клавиатура/мышь через WinAPI)
-- ============================================================================
local VK_SPACE = 0x20
local VK_RETURN = 0x0D

local input_held = false
local input_held_kind = nil

local function send_down(kind)
    if kind == 0 then
        user32.AFB_keybd_event(VK_SPACE, 0, 0, 0)
    else
        user32.AFB_mouse_event(0x0002, 0, 0, 0, 0)
    end
end

local function send_up(kind)
    if kind == 0 then
        user32.AFB_keybd_event(VK_SPACE, 0, 2, 0)
    else
        user32.AFB_mouse_event(0x0004, 0, 0, 0, 0)
    end
end

local function release_held()
    if input_held then
        send_up(input_held_kind)
        input_held = false
        input_held_kind = nil
    end
end

local function lmb_click()
    user32.AFB_mouse_event(0x0002, 0, 0, 0, 0)
    wait(25)
    user32.AFB_mouse_event(0x0004, 0, 0, 0, 0)
end

local function press_enter()
    user32.AFB_keybd_event(VK_RETURN, 0, 0, 0)
    wait(30)
    user32.AFB_keybd_event(VK_RETURN, 0, 2, 0)
end

-- Клик по экранным координатам с возвратом курсора на место.
local function click_screen(x, y)
    local pt = ffi.new("AFB_POINT")
    user32.AFB_GetCursorPos(pt)
    local oldX, oldY = tonumber(pt.x), tonumber(pt.y)
    user32.AFB_SetCursorPos(math.floor(x + 0.5), math.floor(y + 0.5))
    wait(25)
    user32.AFB_mouse_event(0x0001, 0, 0, 0, 0)
    user32.AFB_mouse_event(0x0002, 0, 0, 0, 0)
    wait(35)
    user32.AFB_mouse_event(0x0004, 0, 0, 0, 0)
    wait(20)
    if oldX then
        user32.AFB_SetCursorPos(oldX, oldY)
        user32.AFB_mouse_event(0x0001, 0, 0, 0, 0)
    end
end

-- ============================================================================
-- Захват экрана и распознавание мини-игры
-- ============================================================================
-- Геометрия мини-игры определяется автоматически по цветным секторам дуги.
-- Центр по X — середина клиентской области окна, центр по Y и радиус подбираются
-- так, чтобы расстояния от цветных пикселей до центра имели минимальный разброс.
-- Это позволяет работать при разном масштабе интерфейса и разрешении экрана.

-- Радиусы замера стрелки задаются в долях найденного радиуса цветной дуги.
local NEEDLE_RADII = { 0.25, 0.32, 0.39, 0.46, 0.53, 0.60, 0.67, 0.74, 0.81, 0.88, 0.95 }
local ZONE_SAMPLES = 9
-- Доли высоты клиента для геометрии циферблата. Используются как надёжный
-- резерв, если автокалибровка не дала результат или дала явно ложный.
local FISH_R_RATIO = 0.2715
local FISH_CY_RATIO = 0.6458
local ZONE_TRIM = 0.12

local geom = nil -- { cx, cy, r, rMin, rMax } в пикселях клиентской области окна
local last_calib_attempt = 0
local last_needle_at = 0
local view = { hwnd = nil, cw = 0, ch = 0, x = 0, y = 0 }

local cap = {
    ready = false,
    hwnd = nil,
    clientX = 0, clientY = 0,
    clientW = 0, clientH = 0,
    x0 = 0, y0 = 0, w = 0, h = 0,
    screen_dc = NULL, mem_dc = NULL, bmp = NULL,
    buf = nil, buf32 = nil, bmi = nil,
    needlePixels = {}, needleDegs = {},
    zonePixels = {}, zoneDegs = {}
}

local vision = {
    active = false,
    needle = nil,
    targetLo = nil,
    targetHi = nil,
    yellowLo = nil,
    yellowHi = nil,
    fps = 0,
    frames = 0,
    err = nil,
    calibrated = false,
    geom_info = ""
}

-- Классификация цвета пикселя по палитре мини-игры.
local function color_class(r, g, b)
    local mx = math.max(r, g, b)
    local mn = math.min(r, g, b)
    if mx < 70 or mx - mn < 22 then return nil end
    -- Синие/красные зоны оставляем строгими, чтобы не цеплять фон.
    if b >= 170 and b >= r + 80 and b >= g + 50 then return "B" end
    -- Жёлтая/оранжевая и желтовато-зелёная части разрешённой зоны:
    -- в игре они бывают приглушёнными, а жёлтый может уходить в оранжевый.
    if r >= 130 and g >= 85 and r >= b + 30 and g >= b + 20
        and r >= g - 20 and g >= r - 90 then return "Y" end
    if r >= 150 and r >= g + 70 and r >= b + 60 then return "R" end
    -- Зелёная зона, в том числе приглушённая (в состоянии «ПРОМАХ»).
    if g >= 75 and g >= r + 8 and g >= b + 20 and r < 210 then return "G" end
    return nil
end

local function destroy_capture()
    if cap.bmp ~= NULL then gdi.AFB_DeleteObject(cap.bmp) end
    if cap.mem_dc ~= NULL then gdi.AFB_DeleteDC(cap.mem_dc) end
    if cap.screen_dc ~= NULL then user32.AFB_ReleaseDC(NULL, cap.screen_dc) end
    cap.screen_dc = NULL
    cap.mem_dc = NULL
    cap.bmp = NULL
    cap.buf = nil
    cap.buf32 = nil
    cap.bmi = nil
    cap.ready = false
end

local function get_client_geometry(hwnd)
    local rect = ffi.new("AFB_RECT")
    if user32.AFB_GetClientRect(hwnd, rect) == 0 then return nil end
    local cw = tonumber(rect.right) - tonumber(rect.left)
    local ch = tonumber(rect.bottom) - tonumber(rect.top)
    if cw <= 0 or ch <= 0 then return nil end
    local pt = ffi.new("AFB_POINT")
    pt.x = 0
    pt.y = 0
    if user32.AFB_ClientToScreen(hwnd, pt) == 0 then return nil end
    return cw, ch, tonumber(pt.x), tonumber(pt.y)
end

-- Снимает прямоугольник экрана и возвращает координаты цветных пикселей
-- (в долях от левого верхнего угла прямоугольника).
local function capture_color_points(screenX, screenY, rw, rh, step)
    local screen_dc = user32.AFB_GetDC(NULL)
    if screen_dc == NULL then return nil end
    local mem_dc = gdi.AFB_CreateCompatibleDC(screen_dc)
    if mem_dc == NULL then
        user32.AFB_ReleaseDC(NULL, screen_dc)
        return nil
    end
    local bmp = gdi.AFB_CreateCompatibleBitmap(screen_dc, rw, rh)
    if bmp == NULL then
        gdi.AFB_DeleteDC(mem_dc)
        user32.AFB_ReleaseDC(NULL, screen_dc)
        return nil
    end
    local buf = ffi.new("unsigned char[?]", rw * rh * 4)
    local buf32 = ffi.cast("unsigned int*", buf)
    local bmi = ffi.new("AFB_BITMAPINFO")
    bmi.bmiHeader.biSize = ffi.sizeof("AFB_BITMAPINFOHEADER")
    bmi.bmiHeader.biWidth = rw
    bmi.bmiHeader.biHeight = -rh
    bmi.bmiHeader.biPlanes = 1
    bmi.bmiHeader.biBitCount = 32
    bmi.bmiHeader.biCompression = 0

    local old = gdi.AFB_SelectObject(mem_dc, bmp)
    local ok = gdi.AFB_BitBlt(mem_dc, 0, 0, rw, rh, screen_dc, screenX, screenY, 0x40CC0020)
    if old ~= NULL then gdi.AFB_SelectObject(mem_dc, old) end
    local copied = 0
    if ok ~= 0 then
        copied = gdi.AFB_GetDIBits(mem_dc, bmp, 0, rh, buf, bmi, 0)
    end

    local xs, ys = {}, {}
    if copied ~= 0 then
        for y = 0, rh - 1, step do
            local row = y * rw
            for x = 0, rw - 1, step do
                local px = tonumber(buf32[row + x])
                local r = bit.band(bit.rshift(px, 16), 255)
                local g = bit.band(bit.rshift(px, 8), 255)
                local b = bit.band(px, 255)
                local c = color_class(r, g, b)
                if c == "G" or c == "Y" or c == "B" then
                    xs[#xs + 1] = x
                    ys[#ys + 1] = y
                end
            end
        end
    end

    gdi.AFB_DeleteObject(bmp)
    gdi.AFB_DeleteDC(mem_dc)
    user32.AFB_ReleaseDC(NULL, screen_dc)
    if copied == 0 then return nil end
    return xs, ys
end

-- Автоматическая калибровка по цветным секторам дуги.
-- Возвращает geom или nil, если мини-игра (её цветная дуга) не найдена.
local function calibrate_geometry(cw, ch, cx0, cy0)
    -- Область, где у мини-игры всегда находятся цветные сектора.
    local rx = math.floor(cw * 0.25)
    local ry = math.floor(ch * 0.30)
    local rw = math.ceil(cw * 0.50)
    local rh = math.ceil(ch * 0.32)
    local xs, ys = capture_color_points(cx0 + rx, cy0 + ry, rw, rh, 3)
    if not xs then return nil end
    local n = #xs
    if n < 120 then return nil end

    local minX, maxX, minY, maxY = xs[1], xs[1], ys[1], ys[1]
    for i = 2, n do
        local x, y = xs[i], ys[i]
        if x < minX then minX = x end
        if x > maxX then maxX = x end
        if y < minY then minY = y end
        if y > maxY then maxY = y end
    end
    if maxX - minX < cw * 0.08 or maxY - minY < ch * 0.02 then return nil end

    local centerX = cw * 0.5

    -- Для каждого кандидата по Y считаем разброс расстояний до точек.
    local function eval_cy(cy)
        local sum, sum2, m = 0, 0, 0
        for i = 1, n, 2 do
            local dx = xs[i] + rx - centerX
            local dy = ys[i] + ry - cy
            local d = math.sqrt(dx * dx + dy * dy)
            sum = sum + d
            sum2 = sum2 + d * d
            m = m + 1
        end
        local mean = sum / m
        local var = sum2 / m - mean * mean
        return var, mean
    end

    local bestVar, bestCy, bestMean = math.huge, 0, 0
    for cy = ch * 0.50, ch * 0.80, 2 do
        local var, mean = eval_cy(cy)
        if var < bestVar then
            bestVar, bestCy, bestMean = var, cy, mean
        end
    end
    for cy = bestCy - 2, bestCy + 2, 0.5 do
        local var, mean = eval_cy(cy)
        if var < bestVar then
            bestVar, bestCy, bestMean = var, cy, mean
        end
    end

    -- Полный проход по всем точкам для среднего радиуса и отклонения.
    local sum, sum2 = 0, 0
    for i = 1, n do
        local dx = xs[i] + rx - centerX
        local dy = ys[i] + ry - bestCy
        local d = math.sqrt(dx * dx + dy * dy)
        sum = sum + d
        sum2 = sum2 + d * d
    end
    local mean = sum / n
    local std = math.sqrt(math.max(0, sum2 / n - mean * mean))

    if bestCy < ch * 0.50 or bestCy > ch * 0.80 then return nil end
    if mean < ch * 0.10 or mean > ch * 0.48 then return nil end
    if std > mean * 0.12 then return nil end

    local rMin = math.max(mean * 0.50, mean - 1.6 * std)
    local rMax = math.min(mean * 1.25, mean + 1.6 * std)
    if rMax - rMin < mean * 0.08 then return nil end

    return { cx = centerX, cy = bestCy, r = mean, rMin = rMin, rMax = rMax, std = std }
end

-- Создаёт захват области с циферблатом под найденную геометрию.
local function init_gauge_capture(hwnd, cw, ch, cx0, cy0, g)
    destroy_capture()

    local Rz = g.r
    local cx, cy = g.cx, g.cy
    local pad = math.ceil(Rz * 0.02)
    local halfW = 1.20 * Rz + pad
    local top = 1.24 * Rz + pad
    local bottom = 0.10 * Rz + pad
    local rx = math.floor(cx - halfW)
    local ry = math.floor(cy - top)
    local rw = math.ceil(2 * halfW)
    local rh = math.ceil(top + bottom)
    if rw < 64 or rh < 64 then return false end

    local screen_dc = user32.AFB_GetDC(NULL)
    if screen_dc == NULL then return false end
    local mem_dc = gdi.AFB_CreateCompatibleDC(screen_dc)
    if mem_dc == NULL then
        user32.AFB_ReleaseDC(NULL, screen_dc)
        return false
    end
    local bmp = gdi.AFB_CreateCompatibleBitmap(screen_dc, rw, rh)
    if bmp == NULL then
        gdi.AFB_DeleteDC(mem_dc)
        user32.AFB_ReleaseDC(NULL, screen_dc)
        return false
    end

    local buf = ffi.new("unsigned char[?]", rw * rh * 4)
    local buf32 = ffi.cast("unsigned int*", buf)
    local bmi = ffi.new("AFB_BITMAPINFO")
    bmi.bmiHeader.biSize = ffi.sizeof("AFB_BITMAPINFOHEADER")
    bmi.bmiHeader.biWidth = rw
    bmi.bmiHeader.biHeight = -rh
    bmi.bmiHeader.biPlanes = 1
    bmi.bmiHeader.biBitCount = 32
    bmi.bmiHeader.biCompression = 0

    cap.hwnd = hwnd
    cap.clientX, cap.clientY = cx0, cy0
    cap.clientW, cap.clientH = cw, ch
    cap.x0 = cx0 + rx
    cap.y0 = cy0 + ry
    cap.w = rw
    cap.h = rh
    cap.screen_dc = screen_dc
    cap.mem_dc = mem_dc
    cap.bmp = bmp
    cap.buf = buf
    cap.buf32 = buf32
    cap.bmi = bmi

    local relCx = cx - rx
    local relCy = cy - ry

    -- Точки замера белой стрелки.
    cap.needlePixels = {}
    cap.needleDegs = {}
    for i = 0, 360 do
        local deg = 180 + i * 0.5
        local a = math.rad(deg)
        local cs, sn = math.cos(a), math.sin(a)
        local offs = {}
        for _, f in ipairs(NEEDLE_RADII) do
            local lx = relCx + f * Rz * cs
            local ly = relCy + f * Rz * sn
            local ix = math.floor(lx + 0.5)
            local iy = math.floor(ly + 0.5)
            if ix >= 0 and ix < rw and iy >= 0 and iy < rh then
                offs[#offs + 1] = iy * rw + ix
            end
        end
        cap.needlePixels[#cap.needlePixels + 1] = offs
        cap.needleDegs[#cap.needleDegs + 1] = deg
    end

    -- Радиусы для замера цветной дуги. Берём окно относительно среднего
    -- радиуса R, а не rMin/rMax: автокалибровка может захватить внешний
    -- обод/текст и сильно раздуть границы кольца.
    local zoneRadii = {}
    local zlo = Rz * 0.88
    local zhi = Rz * 1.12
    for k = 0, ZONE_SAMPLES - 1 do
        zoneRadii[#zoneRadii + 1] = zlo + (zhi - zlo) * (k / (ZONE_SAMPLES - 1))
    end

    cap.zonePixels = {}
    cap.zoneDegs = {}
    for deg = 180, 360 do
        local a = math.rad(deg)
        local cs, sn = math.cos(a), math.sin(a)
        local offs = {}
        for _, r in ipairs(zoneRadii) do
            local lx = relCx + r * cs
            local ly = relCy + r * sn
            local ix = math.floor(lx + 0.5)
            local iy = math.floor(ly + 0.5)
            if ix >= 0 and ix < rw and iy >= 0 and iy < rh then
                offs[#offs + 1] = iy * rw + ix
            end
        end
        cap.zonePixels[#cap.zonePixels + 1] = offs
        cap.zoneDegs[#cap.zoneDegs + 1] = deg
    end

    cap.ready = true
    return true
end

-- Возвращает: true, если кадр снят.
local function capture_frame()
    if not cap.ready then return false end
    local old = gdi.AFB_SelectObject(cap.mem_dc, cap.bmp)
    local ok = gdi.AFB_BitBlt(cap.mem_dc, 0, 0, cap.w, cap.h, cap.screen_dc, cap.x0, cap.y0, 0x40CC0020)
    if old ~= NULL then gdi.AFB_SelectObject(cap.mem_dc, old) end
    if ok == 0 then return false end
    local copied = gdi.AFB_GetDIBits(cap.mem_dc, cap.bmp, 0, cap.h, cap.buf, cap.bmi, 0)
    return copied ~= 0
end

-- Модалка «КЛЮЁТ» с кнопкой «Подсечь»: ищем широкую белую кнопку в нижней
-- части области циферблата и кликаем по ней. Это заменяет старую
-- автоподсечку по сообщению чата для нового интерфейса рыбалки.
local starter_guard = 0
local last_starter_scan = 0

local function find_white_button()
    if not cap.ready or cap.buf32 == nil then return nil end
    local w, h = cap.w, cap.h
    local yStart = math.floor(h * 0.50)
    local minCount = math.max(20, math.floor(w * 0.30 / 2))
    local best, bestY, bestMinX, bestMaxX = 0, nil, nil, nil
    for y = yStart, h - 1, 2 do
        local base = y * w
        local cnt, firstX, lastX = 0, nil, nil
        for x = 0, w - 1, 2 do
            local px = tonumber(cap.buf32[base + x])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            if r >= 235 and g >= 235 and b >= 235
                and math.abs(r - g) <= 25 and math.abs(g - b) <= 25 then
                cnt = cnt + 1
                if firstX == nil then firstX = x end
                lastX = x
            end
        end
        if cnt > best then
            best, bestY, bestMinX, bestMaxX = cnt, y, firstX, lastX
        end
    end
    if best >= minCount and bestY ~= nil and bestMinX ~= nil then
        local cxLocal = (bestMinX + bestMaxX) / 2
        return cap.x0 + cxLocal, cap.y0 + bestY
    end
    return nil
end

local function suppress_starter(ms)
    local t = now_ms()
    if t + ms > starter_guard then starter_guard = t + ms end
end

local function try_click_starter()
    local t = now_ms()
    if t < starter_guard then return false end
    if t - last_starter_scan < 100 then return false end
    last_starter_scan = t
    local bx, by = find_white_button()
    if bx == nil then return false end
    starter_guard = t + 1800
    if Fish and Fish.on_note then
        pcall(Fish.on_note, "Автоподсечка: клик по кнопке «Подсечь»")
    end
    click_screen(bx, by)
    return true
end

-- Ищет самый длинный связный участок цветов (с допуском пропусков gap).
local function find_run(cls, n, chars, gap)
    local bestLo, bestHi, bestLen = nil, nil, 0
    local i = 1
    while i <= n do
        local c = cls[i]
        if chars[c] then
            local startIdx = i
            local last = i
            local j = i + 1
            while j <= n do
                if chars[cls[j]] then
                    last = j
                    j = j + 1
                elseif j - last <= gap then
                    j = j + 1
                else
                    break
                end
            end
            local len = last - startIdx + 1
            if len > bestLen then
                bestLo, bestHi, bestLen = startIdx, last, len
            end
            i = last + 1
        else
            i = i + 1
        end
    end
    return bestLo, bestHi, bestLen
end

local GY = { G = true, Y = true }
local ONLY_Y = { Y = true }

-- Анализирует текущий кадр и обновляет vision.
local function analyze()
    local buf32 = cap.buf32
    local np = cap.needlePixels
    local hits = {}
    local best, bestI = 0, 0
    for i = 1, #np do
        local offs = np[i]
        local c = 0
        for j = 1, #offs do
            local px = tonumber(buf32[offs[j]])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            if r >= 185 and g >= 185 and b >= 185
                and r - g <= 35 and g - r <= 35
                and g - b <= 35 and b - g <= 35 then
                c = c + 1
            end
        end
        hits[i] = c
        if c > best then best = c; bestI = i end
    end

    local needle = nil
    if best >= 4 and bestI > 0 then
        local sum, wsum = 0, 0
        local from = math.max(1, bestI - 10)
        local to = math.min(#hits, bestI + 10)
        for i = from, to do
            local c = hits[i]
            if c > 0 then
                sum = sum + cap.needleDegs[i] * c
                wsum = wsum + c
            end
        end
        if wsum > 0 then needle = sum / wsum end
    end

    -- Классы цветов на дуге
    local cls = {}
    local zp = cap.zonePixels
    for i = 1, #zp do
        local offs = zp[i]
        local cg, cy, cb, cr = 0, 0, 0, 0
        for j = 1, #offs do
            local px = tonumber(buf32[offs[j]])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            local c = color_class(r, g, b)
            if c == "G" then cg = cg + 1
            elseif c == "Y" then cy = cy + 1
            elseif c == "B" then cb = cb + 1
            elseif c == "R" then cr = cr + 1
            end
        end
        local bestCls, bc = nil, 1 -- минимум 2 совпадения
        if cg > bc then bestCls, bc = "G", cg end
        if cy > bc then bestCls, bc = "Y", cy end
        if cb > bc then bestCls, bc = "B", cb end
        if cr > bc then bestCls, bc = "R", cr end
        cls[i] = bestCls
    end

    -- Если цветных секторов на дуге почти нет, значит мини-игра не открыта
    -- (или видна только тусклая модалка «КЛЮЁТ»). Не нажимаем в этот момент.
    local coloredAngles = 0
    for i = 1, #cap.zonePixels do
        if cls[i] ~= nil then coloredAngles = coloredAngles + 1 end
    end
    if coloredAngles < 10 then
        vision.needle = nil
        vision.targetLo = nil
        vision.targetHi = nil
        vision.active = false
        vision.yellowLo, vision.yellowHi = nil, nil
        return
    end

    -- #cls для таблицы с пропусками (nil) в Lua не гарантирован: используем
    -- явное количество секторов дуги.
    local zoneCount = #cap.zonePixels
    local bestLo, bestHi, bestLen = find_run(cls, zoneCount, GY, 3)
    local yLo, yHi, yLen = nil, nil, 0
    if bestLo ~= nil then
        -- жёлтая середина внутри найденной зоны
        local sub = {}
        for i = bestLo, bestHi do sub[i - bestLo + 1] = cls[i] end
        local subLen = bestHi - bestLo + 1
        local syLo, syHi = find_run(sub, subLen, ONLY_Y, 2)
        if syLo ~= nil then
            yLo = bestLo + syLo - 1
            yHi = bestLo + syHi - 1
            yLen = yHi - yLo + 1
        end
    end

    local lo, hi = nil, nil
    if bestLo ~= nil and bestLen >= 3 and bestHi <= 181 then
        if mode[0] == 0 then
            if yLo ~= nil and yLen >= 2 then
                -- небольшие допуски в соседнюю зелёную зону, чтобы успеть нажать
                lo = cap.zoneDegs[yLo] - 1.5
                hi = cap.zoneDegs[yHi] + 1.5
            else
                local a = cap.zoneDegs[bestLo]
                local b = cap.zoneDegs[bestHi]
                local mid = (a + b) / 2
                local half = math.max(2.5, (b - a) * 0.12)
                lo, hi = mid - half, mid + half
            end
        else
            lo = cap.zoneDegs[bestLo] + 1.0
            hi = cap.zoneDegs[bestHi] - 1.0
            if hi <= lo then
                lo = cap.zoneDegs[bestLo]
                hi = cap.zoneDegs[bestHi]
            end
        end
    end

    vision.needle = needle
    vision.targetLo = lo
    vision.targetHi = hi
    vision.active = (needle ~= nil and lo ~= nil and hi ~= nil)
    if yLo ~= nil then
        vision.yellowLo = cap.zoneDegs[yLo]
        vision.yellowHi = cap.zoneDegs[yHi]
    else
        vision.yellowLo, vision.yellowHi = nil, nil
    end
end

-- Проверяет окно, при необходимости калибрует геометрию и создаёт захват.
local function ensure_geometry(hwnd, cw, ch, cx0, cy0)
    if view.cw ~= cw or view.ch ~= ch then
        geom = nil
        vision.calibrated = false
        destroy_capture()
    end
    view.hwnd = hwnd
    view.cw, view.ch = cw, ch
    view.x, view.y = cx0, cy0

    if geom == nil then
        local t = now_ms()
        if t - last_calib_attempt < 300 then return false end
        last_calib_attempt = t

        -- Ожидаемая геометрия циферблата по высоте клиента.
        local expectedR = ch * FISH_R_RATIO
        local expectedCy = ch * FISH_CY_RATIO
        local g = calibrate_geometry(cw, ch, cx0, cy0)
        local calibrated = false
        if g ~= nil
            and math.abs(g.r - expectedR) <= expectedR * 0.10
            and math.abs(g.cy - expectedCy) <= ch * 0.035 then
            calibrated = true
        end
        if not calibrated then
            -- Автокалибровка не удалась или дала заведомо ложный результат
            -- (например, из-за текста внутри дуги). Используем расчётную геометрию.
            local R = expectedR
            g = { cx = cw * 0.5, cy = expectedCy, r = R,
                  rMin = R * 0.88, rMax = R * 1.12, std = 0 }
            vision.fallback = true
        else
            vision.fallback = false
        end
        geom = g
        last_needle_at = t
        vision.calibrated = true
        vision.err = nil
        vision.geom_info = string.format("R=%.0f, cy=%.0f, rMin=%.0f, rMax=%.0f%s",
            g.r, g.cy, g.rMin, g.rMax, calibrated and " (авто)" or " (расчет)")
    end

    if (not cap.ready) or cap.hwnd ~= hwnd or cap.clientX ~= cx0 or cap.clientY ~= cy0
        or cap.clientW ~= cw or cap.clientH ~= ch then
        if not init_gauge_capture(hwnd, cw, ch, cx0, cy0, geom) then
            vision.err = "не удалось создать захват экрана"
            return false
        end
    end
    return true
end

local function vision_thread()
    local next_allowed = 0
    local frame_times = {}
    while true do
        wait(1)
        if not enabled[0] then
            release_held()
            vision.active = false
            next_allowed = 0
            wait(35)
        elseif not is_game_foreground() then
            release_held()
            vision.active = false
            wait(35)
        else
            local hwnd = user32.AFB_GetForegroundWindow()
            local cw, ch, cx0, cy0 = nil, nil, nil, nil
            if hwnd ~= NULL then
                cw, ch, cx0, cy0 = get_client_geometry(hwnd)
            end
            if cw == nil then
                release_held()
                vision.active = false
                vision.err = "не удалось получить окно игры"
                wait(100)
            else
                local ready = ensure_geometry(hwnd, cw, ch, cx0, cy0)
                if not ready then
                    release_held()
                    vision.active = false
                    vision.needle = nil
                    vision.targetLo = nil
                    vision.targetHi = nil
                    wait(20)
                else
                    local ok = capture_frame()
                    if not ok then
                        release_held()
                        vision.active = false
                        vision.needle = nil
                        vision.err = "BitBlt не смог снять экран"
                        wait(80)
                    else
                        vision.err = nil
                        analyze()
                        try_click_starter()
                        local t = now_ms()
                        if vision.needle ~= nil then
                            last_needle_at = t
                        elseif geom ~= nil and t - last_needle_at > 2500 then
                            -- Геометрия не подходит (или мини-игра закончилась):
                            -- перекалибруемся при следующем появлении цветной дуги.
                            release_held()
                            geom = nil
                            vision.calibrated = false
                            vision.active = false
                            vision.needle = nil
                            vision.targetLo = nil
                            vision.targetHi = nil
                            destroy_capture()
                            last_calib_attempt = 0
                        end

                        local in_target = false
                        if vision.active and vision.needle then
                            in_target = vision.needle >= vision.targetLo and vision.needle <= vision.targetHi
                        end
                        if in_target then
                            if hold_mode[0] then
                                if not input_held then
                                    local kind = press_kind[0]
                                    send_down(kind)
                                    input_held = true
                                    input_held_kind = kind
                                end
                            else
                                if input_held then release_held() end
                                if t >= next_allowed then
                                    local kind = press_kind[0]
                                    send_down(kind)
                                    wait(tap_hold[0])
                                    send_up(kind)
                                    next_allowed = now_ms() + cooldown[0]
                                end
                            end
                        else
                            if hold_mode[0] and input_held then release_held() end
                        end

                        frame_times[#frame_times + 1] = t
                        while #frame_times > 0 and t - frame_times[1] > 1000 do
                            table.remove(frame_times, 1)
                        end
                        vision.frames = vision.frames + 1
                        vision.fps = #frame_times
                    end
                end
            end
            clamp_settings()
            wait(capture_delay[0])
        end
    end
end


    -- ------------------------------------------------------------------
    -- События чата: автоподсечка и автоперезаброс
    -- ------------------------------------------------------------------
    local hook_guard = 0
    local recast_guard = 0

    local function run_after(ms, fn)
        lua_thread.create(function()
            wait(ms)
            local ok, err = pcall(fn)
            if not ok then
                dlog("ERR", "отложенное действие ловли: %s", tostring(err))
            end
        end)
    end

    local function is_minigame_active()
        return vision.active == true
    end

    local function on_chat(clean, caught)
        -- После поимки не кликаем по белому окну результата: его закрывает
        -- автоперезаброс через Enter.
        if caught then
            suppress_starter(5000)
        end

        -- Автоподсечка по сообщению о поклёвке
        if f_autohook[0] and enabled[0] and not caught then
            if clean:find("Клюёт", 1, true) or clean:find("клюёт", 1, true)
                or clean:find("Клюет", 1, true) or clean:find("клюет", 1, true)
                or clean:find("Поклёвка", 1, true) or clean:find("поклёвка", 1, true)
                or clean:find("Поклевка", 1, true) or clean:find("поклевка", 1, true) then
                local t = now_ms()
                if t >= hook_guard and not is_minigame_active() then
                    hook_guard = t + 1500
                    local delay = math.random(hook_min[0], hook_max[0])
                    dlog("FISH", "поклёвка: ENTER через %d мс", delay)
                    run_after(delay, function()
                        if enabled[0] and is_game_foreground() and not is_minigame_active() then
                            press_enter()
                        end
                    end)
                end
            end
        end

        -- Автоперезаброс после поимки
        if caught and f_autorecast[0] and enabled[0] then
            local t = now_ms()
            if t >= recast_guard then
                recast_guard = t + 3500
                local delay = recast_delay[0] + math.random(0, 400)
                dlog("FISH", "поимка: закрываю окно Enter, перезаброс через %d мс", delay)
                run_after(650, function()
                    if enabled[0] and is_game_foreground() then
                        press_enter()
                    end
                end)
                run_after(650 + delay, function()
                    if enabled[0] and is_game_foreground() and not is_minigame_active() then
                        lmb_click()
                    end
                end)
            end
        end
    end

    Fish = {
        on_chat = on_chat,
        on_note = function(msg)
            dlog("FISH", "%s", msg)
            activity_add(msg, "ok")
        end,
        suppress_starter = suppress_starter,
        release = release_held,
        thread = vision_thread,
        vision = vision,
        cap = cap,
        reset = function()
            release_held()
            vision.active = false
            vision.needle = nil
            vision.targetLo = nil
            vision.targetHi = nil
        end
    }
end

boot("fish module defined")
-- ============================================================================
-- МОДУЛЬ РАЗДЕЛКИ (ядро перенесено из ArizonaFishCutter без изменения алгоритмов)
-- ============================================================================
do
    -- Настройки разделки и режим из общего состояния
    local auto_enabled = setmetatable({}, { __index = function(_, k)
        if k == 0 then return suite.mode == 2 end
    end })
    local confirm_modals = c_confirm
    local auto_next = c_autonext
    local auto_next_key = c_nextkey
    local auto_next_delay = c_nextdelay
    local hold_ms = c_hold
    local step_delay = c_step
    local poll_idle = c_poll_idle
    local poll_active = c_poll_active
    local clamp_settings = clamp_cut

    local auto = {
        status = "disabled",
        detail = "",
        log = {},
        modal_cooldown = 0,
        action_cooldown = 0,
        auto_next_at = nil,
        pending_stage3 = false,
        stage2_done_at = 0,
        roe_attempts = 0,
        last_path_center = nil
    }

    local function add_log(text, kind)
        auto.log[#auto.log + 1] = { t = os.date("%H:%M:%S"), text = text, kind = kind or "info" }
        while #auto.log > 12 do table.remove(auto.log, 1) end
        activity_add(text, kind)
        dlog("CUT", "%s", text)
    end

-- ============================================================================
-- Захват области разделки
-- ============================================================================
-- Захватывается центральная часть клиента: доска с рыбой и метки.
local RX0, RY0, RX1, RY1 = 0.24, 0.13, 0.88, 0.93

local cap = {
    ready = false,
    hwnd = nil,
    clientX = 0, clientY = 0,
    clientW = 0, clientH = 0,
    rx = 0, ry = 0, w = 0, h = 0,
    screen_dc = NULL, mem_dc = NULL, bmp = NULL,
    buf = nil, buf32 = nil, bmi = nil,
    colorStep = 3, grid = 4, blurR = 10,
    cgw = 0, cgh = 0
}

local grid = {
    ygrid = nil, gmask = nil, seen = nil, queue = nil
}

local function destroy_cap()
    if cap.bmp ~= NULL then gdi.AFC_DeleteObject(cap.bmp) end
    if cap.mem_dc ~= NULL then gdi.AFC_DeleteDC(cap.mem_dc) end
    if cap.screen_dc ~= NULL then user32.AFC_ReleaseDC(NULL, cap.screen_dc) end
    cap.screen_dc, cap.mem_dc, cap.bmp = NULL, NULL, NULL
    cap.buf, cap.buf32, cap.bmi = nil, nil, nil
    cap.ready = false
end

local function get_client_geometry(hwnd)
    local rect = ffi.new("AFC_RECT")
    if user32.AFC_GetClientRect(hwnd, rect) == 0 then return nil end
    local cw = tonumber(rect.right) - tonumber(rect.left)
    local ch = tonumber(rect.bottom) - tonumber(rect.top)
    if cw <= 0 or ch <= 0 then return nil end
    local pt = ffi.new("AFC_POINT")
    pt.x, pt.y = 0, 0
    if user32.AFC_ClientToScreen(hwnd, pt) == 0 then return nil end
    return cw, ch, tonumber(pt.x), tonumber(pt.y)
end

local function init_cap(hwnd, cw, ch, cx0, cy0)
    destroy_cap()

    local rx = math.floor(cw * RX0)
    local ry = math.floor(ch * RY0)
    local x1 = math.floor(cw * RX1)
    local y1 = math.floor(ch * RY1)
    local w, h = x1 - rx, y1 - ry
    if w < 64 or h < 64 then return false end

    local screen_dc = user32.AFC_GetDC(NULL)
    if screen_dc == NULL then return false end
    local mem_dc = gdi.AFC_CreateCompatibleDC(screen_dc)
    if mem_dc == NULL then user32.AFC_ReleaseDC(NULL, screen_dc); return false end
    local bmp = gdi.AFC_CreateCompatibleBitmap(screen_dc, w, h)
    if bmp == NULL then
        gdi.AFC_DeleteDC(mem_dc)
        user32.AFC_ReleaseDC(NULL, screen_dc)
        return false
    end

    local buf = ffi.new("unsigned char[?]", w * h * 4)
    local buf32 = ffi.cast("unsigned int*", buf)
    local bmi = ffi.new("AFC_BITMAPINFO")
    bmi.bmiHeader.biSize = ffi.sizeof("AFC_BITMAPINFOHEADER")
    bmi.bmiHeader.biWidth = w
    bmi.bmiHeader.biHeight = -h
    bmi.bmiHeader.biPlanes = 1
    bmi.bmiHeader.biBitCount = 32
    bmi.bmiHeader.biCompression = 0

    cap.hwnd = hwnd
    cap.clientX, cap.clientY = cx0, cy0
    cap.clientW, cap.clientH = cw, ch
    cap.rx, cap.ry = rx, ry
    cap.w, cap.h = w, h
    cap.screen_dc, cap.mem_dc, cap.bmp = screen_dc, mem_dc, bmp
    cap.buf, cap.buf32, cap.bmi = buf, buf32, bmi
    cap.colorStep = math.max(3, math.floor(ch / 360))
    cap.grid = math.max(3, math.floor(ch / 270))
    cap.blurR = math.max(4, math.floor(ch / 108))
    cap.cgw = math.floor(w / cap.colorStep)
    cap.cgh = math.floor(h / cap.colorStep)

    local ncell = cap.cgw * cap.cgh
    grid.ygrid = ffi.new("uint8_t[?]", ncell)
    grid.gmask = ffi.new("uint8_t[?]", ncell)
    grid.seen = ffi.new("uint8_t[?]", ncell)
    grid.queue = ffi.new("int32_t[?]", ncell)
    cap.ready = true
    return true
end

local function capture_frame()
    if not cap.ready then return false end
    local old = gdi.AFC_SelectObject(cap.mem_dc, cap.bmp)
    local ok = gdi.AFC_BitBlt(cap.mem_dc, 0, 0, cap.w, cap.h, cap.screen_dc, cap.clientX + cap.rx, cap.clientY + cap.ry, 0x40CC0020)
    if old ~= NULL then gdi.AFC_SelectObject(cap.mem_dc, old) end
    if ok == 0 then return false end
    local copied = gdi.AFC_GetDIBits(cap.mem_dc, cap.bmp, 0, cap.h, cap.buf, cap.bmi, 0)
    return copied ~= 0
end

-- ============================================================================
-- Цвета, компоненты, маркеры
-- ============================================================================
local function is_yellow(r, g, b)
    return r > 215 and g > 140 and b < 65 and r - g > 18 and g - b > 90
end

local function is_greenish(r, g, b)
    return g > 130 and g - r > 25 and g - b > 25
end

local function is_brown(r, g, b)
    return r > 110 and r < 252 and g > 60 and g < 195 and b > 15 and b < 150
        and r - g > 25 and g - b > 18 and r - b > 60
end

local function cell_center(gx, gy)
    local s = cap.colorStep
    return gx * s + s / 2, gy * s + s / 2
end

-- Возвращает компоненты цветовой маски. mask не изменяется.
local function find_components(mask, minarea, with_cells)
    local gw, gh = cap.cgw, cap.cgh
    local n = gw * gh
    local seen = grid.seen
    ffi.fill(seen, n, 0)
    local queue = grid.queue
    local comps = {}
    for gy = 0, gh - 1 do
        for gx = 0, gw - 1 do
            local idx = gy * gw + gx
            if mask[idx] == 1 and seen[idx] == 0 then
                local head, tail = 1, 1
                queue[1] = idx
                seen[idx] = 1
                local area, minx, maxx, miny, maxy, sx, sy = 0, gx, gx, gy, gy, 0, 0
                local cells = with_cells and {} or nil
                while head <= tail do
                    local cur = queue[head]
                    head = head + 1
                    local cx = cur % gw
                    local cy = math.floor(cur / gw)
                    area = area + 1
                    sx = sx + cx
                    sy = sy + cy
                    if cx < minx then minx = cx end
                    if cx > maxx then maxx = cx end
                    if cy < miny then miny = cy end
                    if cy > maxy then maxy = cy end
                    if cells then cells[#cells + 1] = { x = cx, y = cy } end
                    local function try(nx, ny)
                        if nx >= 0 and nx < gw and ny >= 0 and ny < gh then
                            local ni = ny * gw + nx
                            if mask[ni] == 1 and seen[ni] == 0 then
                                seen[ni] = 1
                                tail = tail + 1
                                queue[tail] = ni
                            end
                        end
                    end
                    try(cx + 1, cy)
                    try(cx - 1, cy)
                    try(cx, cy + 1)
                    try(cx, cy - 1)
                end
                if area >= minarea then
                    local w, h = maxx - minx + 1, maxy - miny + 1
                    comps[#comps + 1] = {
                        area = area, minx = minx, maxx = maxx, miny = miny, maxy = maxy,
                        w = w, h = h, sx = sx, sy = sy,
                        cx = (sx / area) * cap.colorStep + cap.colorStep / 2,
                        cy = (sy / area) * cap.colorStep + cap.colorStep / 2,
                        cells = cells
                    }
                end
            end
        end
    end
    table.sort(comps, function(a, b) return a.area > b.area end)
    return comps
end

-- Быстрый проход по региону: жёлтая маска + доля «доски» (коричневых пикселей).
local function quick_scan()
    local s = cap.colorStep
    local gw, gh = cap.cgw, cap.cgh
    local ygrid = grid.ygrid
    ffi.fill(ygrid, gw * gh, 0)
    local half = math.floor(s / 2)
    local ycount, brown, total = 0, 0, 0
    local buf32 = cap.buf32
    local w = cap.w
    for gy = 0, gh - 1 do
        local row = (gy * s + half) * w
        for gx = 0, gw - 1 do
            local px = tonumber(buf32[row + gx * s + half])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            total = total + 1
            if is_yellow(r, g, b) then
                ygrid[gy * gw + gx] = 1
                ycount = ycount + 1
            end
            if is_brown(r, g, b) then brown = brown + 1 end
        end
    end
    return { ycount = ycount, brownFrac = brown / math.max(1, total) }
end

-- Строит зелёную маску (кольцо-цель + уже пройденный зелёный пунктир).
local function scan_green_mask()
    local s = cap.colorStep
    local gw, gh = cap.cgw, cap.cgh
    local gmask = grid.gmask
    ffi.fill(gmask, gw * gh, 0)
    local half = math.floor(s / 2)
    local buf32 = cap.buf32
    local w = cap.w
    for gy = 0, gh - 1 do
        local row = (gy * s + half) * w
        for gx = 0, gw - 1 do
            local px = tonumber(buf32[row + gx * s + half])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            if is_greenish(r, g, b) then gmask[gy * gw + gx] = 1 end
        end
    end
end

-- Область доски с рыбой в клиентских координатах (чтобы не ловить легенду/подсказки).
local function in_board_roi(cx, cy)
    local x = cx + cap.rx
    local y = cy + cap.ry
    return x >= cap.clientW * 0.26 and x <= cap.clientW * 0.86
        and y >= cap.clientH * 0.15 and y <= cap.clientH * 0.80
end

-- Находит зелёную цель (кольцо в конце пунктира). Возвращает центр в локальных px.
local function find_green_target(marker_x, marker_y)
    scan_green_mask()
    local comps = find_components(grid.gmask, 3, false)
    local chosen = nil
    for _, c in ipairs(comps) do
        if c.area >= 6 and c.w >= 2 and c.h >= 2 and c.w <= 45 and c.h <= 45
            and c.area / (c.w * c.h) >= 0.12 and in_board_roi(c.cx, c.cy) then
            chosen = c
            break
        end
    end
    if not chosen then return nil end
    -- Кольцо может состоять из нескольких фрагментов: собираем зелёные клетки рядом.
    local gw, gh = cap.cgw, cap.cgh
    local gmask = grid.gmask
    local ccx = math.floor((chosen.minx + chosen.maxx) / 2)
    local ccy = math.floor((chosen.miny + chosen.maxy) / 2)
    local sumx, sumy, cnt = 0, 0, 0
    for gy = math.max(0, ccy - 10), math.min(gh - 1, ccy + 10) do
        for gx = math.max(0, ccx - 10), math.min(gw - 1, ccx + 10) do
            if gmask[gy * gw + gx] == 1 then
                sumx, sumy, cnt = sumx + gx, sumy + gy, cnt + 1
            end
        end
    end
    if cnt < 1 then return nil end
    local s = cap.colorStep
    return (sumx / cnt) * s + s / 2, (sumy / cnt) * s + s / 2
end

-- Центр белой линии с жёлтыми ползунками на этапе извлечения икры.
local function find_roe_line_center()
    local cw, ch = cap.clientW, cap.clientH
    local lx0 = math.max(0, math.floor(cw * 0.30) - cap.clientX - cap.rx)
    local lx1 = math.min(cap.w - 1, math.floor(cw * 0.70) - cap.clientX - cap.rx)
    local ly0 = math.max(0, math.floor(ch * 0.35) - cap.clientY - cap.ry)
    local ly1 = math.min(cap.h - 1, math.floor(ch * 0.65) - cap.clientY - cap.ry)
    if lx0 >= lx1 or ly0 >= ly1 then return nil end
    local best_y, best_cnt, best_minx, best_maxx = nil, 0, 0, 0
    for y = ly0, ly1, 2 do
        local cnt, minx, maxx = 0, nil, nil
        local base = y * cap.w
        for x = lx0, lx1 do
            local px = tonumber(cap.buf32[base + x])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            local mx = math.max(r, g, b)
            local mn = math.min(r, g, b)
            if mn > 188 and mx - mn < 42 then
                cnt = cnt + 1
                if minx == nil or x < minx then minx = x end
                if maxx == nil or x > maxx then maxx = x end
            end
        end
        if cnt > best_cnt then
            best_y, best_cnt, best_minx, best_maxx = y, cnt, minx or 0, maxx or 0
        end
    end
    if best_y == nil or best_cnt < math.max(8, math.floor(cw * 0.010)) then return nil end
    return (best_minx + best_maxx) / 2, best_y
end

-- Концы отрезка по набору клеток (через главную ось / PCA).
local function pca_line_from_cells(cells)
    local n = #cells
    if n < 3 then return nil end
    local mx, my = 0, 0
    for _, c in ipairs(cells) do mx, my = mx + c.x, my + c.y end
    mx, my = mx / n, my / n
    local sxx, syy, sxy = 0, 0, 0
    for _, c in ipairs(cells) do
        local dx, dy = c.x - mx, c.y - my
        sxx, syy, sxy = sxx + dx * dx, syy + dy * dy, sxy + dx * dy
    end
    local ang = 0.5 * math.atan2(2 * sxy, sxx - syy)
    local ux, uy = math.cos(ang), math.sin(ang)
    local minp, maxp = math.huge, -math.huge
    local projs = {}
    for i, c in ipairs(cells) do
        local p = (c.x - mx) * ux + (c.y - my) * uy
        projs[i] = p
        if p < minp then minp = p end
        if p > maxp then maxp = p end
    end
    local range = maxp - minp
    if range < 6 then return nil end
    local ax, ay, bx, by, ca, cb = 0, 0, 0, 0, 0, 0
    local thr = range * 0.16
    for i, c in ipairs(cells) do
        local p = projs[i]
        if p <= minp + thr then ax, ay, ca = ax + c.x, ay + c.y, ca + 1 end
        if p >= maxp - thr then bx, by, cb = bx + c.x, by + c.y, cb + 1 end
    end
    if ca == 0 or cb == 0 then return nil end
    local s = cap.colorStep
    local x1, y1 = (ax / ca) * s + s / 2, (ay / ca) * s + s / 2
    local x2, y2 = (bx / cb) * s + s / 2, (by / cb) * s + s / 2
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 4 then return nil end
    -- немного продлеваем линию за найденные концы: пунктир у краёв бывает бледным
    local ext = math.max(cap.colorStep * 2, len * 0.09)
    local ux, uy = dx / len, dy / len
    return x1 - ux * ext, y1 - uy * ext, x2 + ux * ext, y2 + uy * ext
end

-- Определяет текущий этап по жёлтым меткам.
-- Возвращает { kind = "marker", x, y } или { kind = "line", x1,y1,x2,y2 }.
local function detect_stage(scan)
    local comps = find_components(grid.ygrid, 2, true)
    if #comps == 0 then return nil end

    -- Маркер «НАЧНИ / ПРОДОЛЖИ ОТСЮДА» — крупная компактная жёлтая клякса.
    for _, c in ipairs(comps) do
        local aspect = c.w / c.h
        if c.area >= 14 and c.w >= 4 and c.h >= 4 and c.w <= 45 and c.h <= 45
            and aspect >= 0.35 and aspect <= 2.8
            and c.area / (c.w * c.h) >= 0.52 and in_board_roi(c.cx, c.cy) then
            return { kind = "marker", x = c.cx, y = c.cy, comp = c }
        end
    end

    -- Этап 1: жёлтые вертикальные штрихи-пунктир. Собираем «линейные» компоненты.
    local line_comps = {}
    for _, c in ipairs(comps) do
        local center_cell = math.floor((c.minx + c.maxx) / 2)
        local edge_margin = math.max(2, math.floor(cap.cgw * 0.06))
        if c.area >= 2 and c.w <= 8 and c.h >= 5 and c.h >= c.w * 1.15
            and center_cell > edge_margin and center_cell < cap.cgw - edge_margin
            and in_board_roi(c.cx, c.cy) then
            line_comps[#line_comps + 1] = c
        end
    end
    if #line_comps == 0 then return nil end

    -- Группируем компоненты по X (на случай, если видны две линии — голова и хвост).
    table.sort(line_comps, function(a, b) return a.cx < b.cx end)
    local groups = {}
    local cur = nil
    for _, c in ipairs(line_comps) do
        if cur == nil or math.abs(c.cx - cur.last_cx) > cap.colorStep * 8 then
            cur = { comps = {}, last_cx = c.cx }
            groups[#groups + 1] = cur
        else
            cur.last_cx = c.cx
        end
        cur.comps[#cur.comps + 1] = c
    end
    local best = nil
    local best_area = 0
    for _, g in ipairs(groups) do
        local area = 0
        local miny, maxy = math.huge, -math.huge
        local all = {}
        for _, c in ipairs(g.comps) do
            area = area + c.area
            if c.miny < miny then miny = c.miny end
            if c.maxy > maxy then maxy = c.maxy end
            if c.cells then
                for _, cell in ipairs(c.cells) do all[#all + 1] = cell end
            end
        end
        if area > best_area and (maxy - miny + 1) >= 8 then
            best_area = area
            best = all
        end
    end
    if not best then return nil end
    local x1, y1, x2, y2 = pca_line_from_cells(best)
    if not x1 then return nil end
    return { kind = "line", x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
end

-- ============================================================================
-- Построение пути по пунктиру (A* по карте контраста)
-- ============================================================================
local function build_path(marker_x, marker_y)
    local target_x, target_y = find_green_target(marker_x, marker_y)
    if not target_x then return nil, "не найдена зелёная цель" end

    local W, H = cap.w, cap.h
    local buf32 = cap.buf32
    local g = cap.grid
    local blurR = cap.blurR
    local GW, GH = math.floor(W / g), math.floor(H / g)
    local N = GW * GH
    if N < 10 then return nil, "слишком маленькая область" end

    -- Интегральная картина яркости для box-blur.
    local Wp = W + 1
    local I = ffi.new("uint32_t[?]", (W + 1) * (H + 1))
    for y = 1, H do
        local rowsum = 0
        local src = (y - 1) * W
        local dst = y * Wp
        local prev = (y - 1) * Wp
        for x = 1, W do
            local px = tonumber(buf32[src + x - 1])
            local r = bit.band(bit.rshift(px, 16), 255)
            local gg = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            rowsum = rowsum + r + gg + b
            I[dst + x] = I[prev + x] + rowsum
        end
    end

    local cost = ffi.new("float[?]", N)
    local marker_cell_x = math.floor(marker_x / g)
    local marker_cell_y = math.floor(marker_y / g)
    local target_cell_x = math.floor(target_x / g)
    local target_cell_y = math.floor(target_y / g)
    marker_cell_x = math.max(0, math.min(GW - 1, marker_cell_x))
    marker_cell_y = math.max(0, math.min(GH - 1, marker_cell_y))
    target_cell_x = math.max(0, math.min(GW - 1, target_cell_x))
    target_cell_y = math.max(0, math.min(GH - 1, target_cell_y))

    for gy = 0, GH - 1 do
        for gx = 0, GW - 1 do
            local x = gx * g + math.floor(g / 2)
            local y = gy * g + math.floor(g / 2)
            local px = tonumber(buf32[y * W + x])
            local r = bit.band(bit.rshift(px, 16), 255)
            local gg = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            local avg = (r + gg + b) / 3

            local x1 = x - blurR; if x1 < 0 then x1 = 0 end
            local x2 = x + blurR; if x2 >= W then x2 = W - 1 end
            local y1 = y - blurR; if y1 < 0 then y1 = 0 end
            local y2 = y + blurR; if y2 >= H then y2 = H - 1 end
            local sum = I[(y2 + 1) * Wp + (x2 + 1)] - I[y1 * Wp + (x2 + 1)]
                - I[(y2 + 1) * Wp + x1] + I[y1 * Wp + x1]
            local cnt = (x2 - x1 + 1) * (y2 - y1 + 1)
            local hp = avg - sum / (cnt * 3)
            local mx = math.max(r, gg, b)
            local mn = math.min(r, gg, b)

            local c = 50.0
            if hp > 8 and mx - mn < 60 and avg > 125 then
                c = 1.0
            elseif is_greenish(r, gg, b) then
                c = 1.0
            elseif avg > 180 and mx - mn < 26 then
                c = 8.0
            end
            local mdx, mdy = x - marker_x, y - marker_y
            if mdx * mdx + mdy * mdy < 55 * 55 then c = math.min(c, 1.0) end
            local tdx, tdy = x - target_x, y - target_y
            if tdx * tdx + tdy * tdy < 30 * 30 then c = math.min(c, 1.0) end
            cost[gy * GW + gx] = c
        end
    end

    -- A* (8 соседей).
    local gscore = ffi.new("float[?]", N)
    local came = ffi.new("int32_t[?]", N)
    local closed = ffi.new("uint8_t[?]", N)
    for i = 0, N - 1 do
        gscore[i] = 1e30
        came[i] = -1
    end
    local start_node = marker_cell_y * GW + marker_cell_x
    local goal_node = target_cell_y * GW + target_cell_x
    local hcap = N * 4 + 64
    local heap_node = ffi.new("int32_t[?]", hcap)
    local heap_f = ffi.new("float[?]", hcap)
    local hsize = 0

    local function heap_push(node, f)
        hsize = hsize + 1
        if hsize > hcap then return end
        local i = hsize
        while i > 1 do
            local pnode = math.floor(i / 2)
            if heap_f[pnode] <= f then break end
            heap_f[i] = heap_f[pnode]
            heap_node[i] = heap_node[pnode]
            i = pnode
        end
        heap_f[i] = f
        heap_node[i] = node
    end

    local function heap_pop()
        local top_node, top_f = heap_node[1], heap_f[1]
        local last_node = heap_node[hsize]
        local last_f = heap_f[hsize]
        hsize = hsize - 1
        if hsize > 0 then
            local i = 1
            while true do
                local l = i * 2
                local r = l + 1
                local m = i
                if l <= hsize and heap_f[l] < heap_f[m] then m = l end
                if r <= hsize and heap_f[r] < heap_f[m] then m = r end
                if m == i then break end
                heap_f[i] = heap_f[m]
                heap_node[i] = heap_node[m]
                i = m
            end
            heap_f[i] = last_f
            heap_node[i] = last_node
        end
        return top_node, top_f
    end

    local function heur(x, y)
        local dx, dy = x - target_cell_x, y - target_cell_y
        return math.sqrt(dx * dx + dy * dy)
    end

    local dirs = {
        { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
        { 1, 1, 1.41421356 }, { 1, -1, 1.41421356 }, { -1, 1, 1.41421356 }, { -1, -1, 1.41421356 }
    }

    gscore[start_node] = 0
    heap_push(start_node, heur(marker_cell_x, marker_cell_y))
    local found = false
    while hsize > 0 do
        local cur = heap_pop()
        if cur ~= nil and closed[cur] == 0 then
            closed[cur] = 1
            if cur == goal_node then found = true; break end
            local cx = cur % GW
            local cy = math.floor(cur / GW)
            local cg = gscore[cur]
            for d = 1, 8 do
                local nx = cx + dirs[d][1]
                local ny = cy + dirs[d][2]
                if nx >= 0 and nx < GW and ny >= 0 and ny < GH then
                    local ni = ny * GW + nx
                    if closed[ni] == 0 then
                        local ng = cg + cost[ni] * dirs[d][3]
                        if ng < gscore[ni] then
                            gscore[ni] = ng
                            came[ni] = cur
                            heap_push(ni, ng + heur(nx, ny))
                        end
                    end
                end
            end
        end
    end
    if not found then return nil, "A*: путь не найден" end

    local pts = {}
    local cur = goal_node
    local guard = 0
    while cur ~= start_node and cur >= 0 and guard < N do
        guard = guard + 1
        local cx = cur % GW
        local cy = math.floor(cur / GW)
        pts[#pts + 1] = { x = cx * g + g / 2, y = cy * g + g / 2 }
        cur = came[cur]
    end
    pts[#pts + 1] = { x = marker_x, y = marker_y }
    -- разворачиваем: от маркера к цели
    local rev = {}
    for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
    rev[#rev + 1] = { x = target_x, y = target_y }

    local sx, sy = 0, 0
    for _, p in ipairs(rev) do sx, sy = sx + p.x, sy + p.y end
    local center = { x = sx / #rev, y = sy / #rev }
    return rev, center
end

-- ============================================================================
-- Ввод
-- ============================================================================
local held_mouse = false

local function move_local(x, y)
    local sx = cap.clientX + cap.rx + x
    local sy = cap.clientY + cap.ry + y
    user32.AFC_SetCursorPos(math.floor(sx + 0.5), math.floor(sy + 0.5))
    user32.AFC_mouse_event(0x0001, 0, 0, 0, 0)
end

local function mouse_down()
    user32.AFC_mouse_event(0x0002, 0, 0, 0, 0)
    held_mouse = true
end

local function mouse_up()
    user32.AFC_mouse_event(0x0004, 0, 0, 0, 0)
    held_mouse = false
end

local function release_mouse()
    if held_mouse then mouse_up() end
end

local function click_local(x, y)
    move_local(x, y)
    wait(35)
    mouse_down()
    wait(25)
    mouse_up()
end

local function drag_line(stage)
    move_local(stage.x1, stage.y1)
    wait(45)
    mouse_down()
    wait(35)
    local dx, dy = stage.x2 - stage.x1, stage.y2 - stage.y1
    local dist = math.sqrt(dx * dx + dy * dy)
    local steps = math.max(8, math.floor(dist / 3))
    for i = 1, steps do
        local t = i / steps
        move_local(stage.x1 + dx * t, stage.y1 + dy * t)
        wait(step_delay[0])
    end
    wait(45)
    mouse_up()
end

local function drag_path(points)
    if not points or #points == 0 then return end
    move_local(points[1].x, points[1].y)
    wait(45)
    mouse_down()
    wait(35)
    for i = 2, #points do
        move_local(points[i].x, points[i].y)
        wait(step_delay[0])
    end
    wait(45)
    mouse_up()
end

local function hold_at(x, y, ms)
    move_local(x, y)
    wait(45)
    mouse_down()
    wait(ms)
    mouse_up()
end

local function press_hotkey(vk)
    user32.AFC_keybd_event(vk, 0, 0, 0)
    wait(35)
    user32.AFC_keybd_event(vk, 0, 2, 0)
end

-- ============================================================================
-- Модальные окна
-- ============================================================================
-- Ищет большую белую кнопку в нижней центральной части экрана.
local function detect_modal_button()
    local w, h = cap.w, cap.h
    local y_start = math.max(0, math.floor(cap.clientH * 0.50) - cap.ry)
    local y_end = math.min(h - 1, math.floor(cap.clientH * 0.95) - cap.ry)
    if y_start >= y_end then return nil end
    local threshold = cap.clientW * 0.22
    local buf32 = cap.buf32
    local recs = {}
    for y = y_start, y_end, 2 do
        local cnt, sumx = 0, 0
        local base = y * w
        for x = 0, w - 1, 2 do
            local px = tonumber(buf32[base + x])
            local r = bit.band(bit.rshift(px, 16), 255)
            local g = bit.band(bit.rshift(px, 8), 255)
            local b = bit.band(px, 255)
            if r >= 235 and g >= 235 and b >= 235 then
                cnt, sumx = cnt + 1, sumx + x
            end
        end
        if cnt * 2 >= threshold then
            recs[#recs + 1] = { y = y, cnt = cnt, sumx = sumx }
        end
    end
    if #recs == 0 then return nil end
    -- ищем самую длинную серию строк (допускаем пропуск 1 строка = 2px)
    local best_s, best_e, best_len = nil, nil, 0
    local s = 1
    for i = 2, #recs + 1 do
        if i > #recs or recs[i].y - recs[i - 1].y > 6 then
            local len = i - s
            if len > best_len then best_s, best_e, best_len = s, i - 1, len end
            s = i
        end
    end
    if best_len < 3 then return nil end
    local sx, sy, cnt = 0, 0, 0
    for i = best_s, best_e do
        sx = sx + recs[i].sumx
        cnt = cnt + recs[i].cnt
        sy = sy + recs[i].y
    end
    local cx = sx / cnt
    local cy = (recs[best_s].y + recs[best_e].y) / 2
    local avg_cnt = cnt / (best_e - best_s + 1)
    return { x = cx, y = cy, top = recs[best_s].y, bottom = recs[best_e].y, width = avg_cnt * 2 }
end

local function classify_modal(btn)
    -- Большое окно результата («Разделка завершена») имеет широкую кнопку (~0.50
    -- ширины экрана); у стартового окна и компактного результата она уже (~0.30).
    if btn.width and btn.width > cap.clientW * 0.40 then return "result" end
    -- Для компактных окон различаем старт и результат по цвету полосы над кнопкой.
    local bx = cap.clientX + cap.rx + btn.x
    local by = cap.clientY + cap.ry + btn.y
    local x0 = math.floor(cap.clientX + cap.clientW * 0.34)
    local x1 = math.floor(cap.clientX + cap.clientW * 0.66)
    local y0 = math.floor(by - cap.clientH * 0.24)
    local y1 = math.floor(by - cap.clientH * 0.06)
    local lx0 = math.max(0, x0 - cap.clientX - cap.rx)
    local lx1 = math.min(cap.w - 1, x1 - cap.clientX - cap.rx)
    local ly0 = math.max(0, y0 - cap.clientY - cap.ry)
    local ly1 = math.min(cap.h - 1, y1 - cap.clientY - cap.ry)
    local sr, sg, sb, n = 0, 0, 0, 0
    for y = ly0, ly1, 4 do
        for x = lx0, lx1, 4 do
            local px = tonumber(cap.buf32[y * cap.w + x])
            sr = sr + bit.band(bit.rshift(px, 16), 255)
            sg = sg + bit.band(bit.rshift(px, 8), 255)
            sb = sb + bit.band(px, 255)
            n = n + 1
        end
    end
    if n == 0 then return "start" end
    local r, g, b = sr / n, sg / n, sb / n
    if b > r + 12 then return "result" end
    if r > 85 and r - b > 45 and g > 50 then return "result" end
    return "start"
end

-- ============================================================================
-- Рабочий поток автоматизации
-- ============================================================================
local function status_enabled()
    return auto_enabled[0] and not main_win[0]
end

local function automation_loop()
    local last_geo_check = 0
    while true do
        wait(1)
        if not auto_enabled[0] then
            release_mouse()
            auto.status = "disabled"
            auto.pending_stage3 = false
            auto.auto_next_at = nil
            wait(50)
        elseif main_win[0] then
            release_mouse()
            auto.status = "paused"
            wait(80)
        elseif not is_game_foreground() then
            release_mouse()
            auto.status = "waiting"
            wait(100)
        else
            local t = now_ms()
            if t - last_geo_check > 500 then
                last_geo_check = t
                local hwnd = user32.AFC_GetForegroundWindow()
                if hwnd ~= NULL then
                    local cw, ch, cx0, cy0 = get_client_geometry(hwnd)
                    if cw ~= nil then
                        if (not cap.ready) or cap.hwnd ~= hwnd or cap.clientX ~= cx0 or cap.clientY ~= cy0
                            or cap.clientW ~= cw or cap.clientH ~= ch then
                            init_cap(hwnd, cw, ch, cx0, cy0)
                        end
                    end
                end
            end
            if not cap.ready then
                auto.status = "error"
                auto.detail = "нет захвата экрана"
                wait(200)
            elseif not capture_frame() then
                auto.status = "error"
                auto.detail = "BitBlt/GetDIBits"
                wait(150)
            else
                local now = now_ms()
                local btn = detect_modal_button()
                if btn ~= nil then
                    if confirm_modals[0] and now >= auto.modal_cooldown then
                        local mtype = classify_modal(btn)
                        auto.status = "modal"
                        auto.detail = mtype
                        add_log("Подтверждение окна (" .. (mtype == "result" and "результат" or "старт") .. ")", "info")
                        click_local(btn.x, btn.y)
                        auto.modal_cooldown = now_ms() + 900
                        auto.pending_stage3 = false
                        auto.roe_attempts = 0
                        auto.auto_next_at = nil
                        if mtype == "result" and auto_next[0] then
                            auto.auto_next_at = now_ms() + auto_next_delay[0]
                        end
                        wait(450)
                    else
                        auto.status = "modal"
                        auto.detail = "ожидание"
                        wait(60)
                    end
                elseif auto.auto_next_at ~= nil and now >= auto.auto_next_at then
                    auto.auto_next_at = nil
                    if confirm_modals[0] or auto_next[0] then
                        local keyidx = auto_next_key[0]
                        if keyidx >= 1 and keyidx <= 12 then
                            press_hotkey(0x70 + keyidx - 1)
                            auto.status = "autostart"
                            auto.detail = "F" .. keyidx
                            add_log("Автозапуск следующей разделки (" .. "F" .. keyidx .. ")", "info")
                            wait(300)
                        end
                    end
                elseif now < auto.action_cooldown then
                    auto.status = "cooldown"
                    wait(30)
                else
                    local scan = quick_scan()
                    if scan.brownFrac >= 0.20 and scan.ycount >= 4 then
                        local stage = detect_stage(scan)
                        if stage ~= nil then
                            if stage.kind == "line" then
                                auto.status = "stage1"
                                auto.detail = "линия"
                                drag_line(stage)
                                auto.action_cooldown = now_ms() + 650
                                wait(160)
                            elseif stage.kind == "marker" then
                                auto.status = "stage2"
                                auto.detail = "пунктир"
                                local path, center, err = build_path(stage.x, stage.y)
                                if path ~= nil then
                                    drag_path(path)
                                    auto.pending_stage3 = true
                                    auto.last_path_center = center
                                    auto.stage2_done_at = now_ms()
                                    auto.roe_attempts = 0
                                    auto.action_cooldown = now_ms() + 550
                                    wait(120)
                                else
                                    auto.detail = tostring(err or "цель не найдена")
                                    auto.action_cooldown = now_ms() + 900
                                    wait(120)
                                end
                            end
                        else
                            -- Нет жёлтых меток: возможно, идёт этап 3 («икра»).
                            if auto.pending_stage3 and (now - auto.stage2_done_at) > 250 then
                                if auto.roe_attempts < 3 and auto.last_path_center ~= nil then
                                    auto.status = "stage3"
                                    auto.detail = "удержание"
                                    local hx, hy = find_roe_line_center()
                                    if hx == nil then hx, hy = auto.last_path_center.x, auto.last_path_center.y end
                                    hold_at(hx, hy, hold_ms[0])
                                    auto.roe_attempts = auto.roe_attempts + 1
                                    auto.stage2_done_at = now_ms()
                                    auto.action_cooldown = now_ms() + 350
                                    wait(150)
                                else
                                    auto.status = "stage3"
                                    auto.detail = "ожидание"
                                    wait(120)
                                end
                            else
                                auto.status = "idle"
                                auto.detail = ""
                                wait(poll_idle[0])
                            end
                        end
                    else
                        -- Вне окна разделки ничего не нажимаем.
                        auto.status = "idle"
                        auto.detail = ""
                        wait(poll_idle[0])
                    end
                end
            end
            clamp_settings()
            wait(poll_active[0])
        end
    end
end


    Cut = {
        thread = automation_loop,
        release = release_mouse,
        state = auto,
        cap = cap,
        reset = function()
            release_mouse()
            auto.status = "disabled"
            auto.detail = ""
            auto.pending_stage3 = false
            auto.auto_next_at = nil
            auto.roe_attempts = 0
            auto.last_path_center = nil
            auto.action_cooldown = 0
            auto.modal_cooldown = 0
        end
    }
end

boot("cut module defined")
-- ============================================================================
-- ИНТЕРФЕЙС (mimgui): единое окно в стиле ArzResHelper
-- ============================================================================
local font_regular, font_bold, font_big

local function init_fonts()
    local ok, io = pcall(function() return imgui.GetIO() end)
    if not ok or io == nil then return end
    local winDir = os.getenv("WINDIR") or "C:\\Windows"
    local function add(name, size)
        local path = winDir .. "\\Fonts\\" .. name
        local ok2, f = pcall(function()
            local fonts = io.Fonts
            local fcfg = imgui.ImFontConfig()
            return fonts:AddFontFromFileTTF(path, size, fcfg, fonts:GetGlyphRangesCyrillic())
        end)
        if ok2 and f ~= nil then return f end
        return nil
    end
    font_regular = add("segoeui.ttf", 15.0) or add("arial.ttf", 15.0)
    font_bold = add("segoeuib.ttf", 15.0) or add("arialbd.ttf", 15.0) or font_regular
    font_big = add("segoeuib.ttf", 24.0) or add("arialbd.ttf", 24.0) or font_bold or font_regular
end
boot("ui code ready")
-- Шрифты добавляем только после инициализации рендерера: добавление шрифтов
-- на этапе загрузки скрипта (когда ImGui уже создан другими скриптами) может
-- приводить к падению игры.
if imgui.OnInitialize then
    imgui.OnInitialize(init_fonts)
end
boot("fonts scheduled")

local function P(x, y) return imgui.ImVec2(x, y) end

local function col(r, g, b, a)
    a = a or 255
    return math.floor(r) + math.floor(g) * 256 + math.floor(b) * 65536 + math.floor(a) * 16777216
end

local function col_split(c)
    return c % 256, math.floor(c / 256) % 256, math.floor(c / 65536) % 256, math.floor(c / 16777216) % 256
end

local function lerp_col(c1, c2, t)
    if t <= 0 then return c1 end
    if t >= 1 then return c2 end
    local r1, g1, b1, a1 = col_split(c1)
    local r2, g2, b2, a2 = col_split(c2)
    return col(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t, a1 + (a2 - a1) * t)
end

local COL = {
    bg = col(15, 16, 20),
    side = col(18, 19, 24),
    card = col(25, 27, 33),
    card2 = col(30, 32, 40),
    border = col(43, 46, 56),
    accent = col(51, 221, 119),
    text = col(235, 237, 242),
    mute = col(140, 146, 160),
    dim = col(88, 94, 108),
    red = col(255, 86, 86),
    blue = col(74, 158, 255),
    gold = col(255, 196, 80),
    white = col(255, 255, 255)
}

local anim_state = {}
local function anim(key, target, speed)
    local cur = anim_state[key] or 0
    speed = speed or 0.22
    if cur < target then
        cur = math.min(target, cur + speed)
    elseif cur > target then
        cur = math.max(target, cur - speed)
    end
    anim_state[key] = cur
    return cur
end

local function tsize(font, text)
    if font then imgui.PushFont(font) end
    local sz = imgui.CalcTextSize(text)
    if font then imgui.PopFont() end
    return sz
end

local function dtext(dl, font, x, y, color, text)
    if font then imgui.PushFont(font) end
    dl:AddText(P(x, y), color, text)
    if font then imgui.PopFont() end
end

local function dtextc(dl, font, x, y, w, h, color, text)
    local sz = tsize(font, text)
    dtext(dl, font, x + (w - sz.x) / 2, y + (h - sz.y) / 2, color, text)
end

local function dtext_right(dl, font, xright, y, color, text)
    local sz = tsize(font, text)
    dtext(dl, font, xright - sz.x, y, color, text)
end

local function hit(id, x, y, w, h)
    imgui.SetCursorScreenPos(P(x, y))
    local clicked = imgui.InvisibleButton("##afs_" .. id, P(w, h))
    local hovered = imgui.IsItemHovered()
    return clicked, hovered
end

local function card_box(dl, x, y, w, h, fill, border, radius)
    radius = radius or 14
    dl:AddRectFilled(P(x, y), P(x + w, y + h), fill or COL.card, radius)
    if border then
        dl:AddRect(P(x, y), P(x + w, y + h), border, radius, 15, 1.0)
    end
end

local function ui_button(dl, id, x, y, w, h, label, kind)
    local clicked, hovered = hit(id, x, y, w, h)
    local a = anim("btn_" .. id, hovered and 1 or 0, 0.22)
    local base = COL.accent
    if kind == "soft" then base = COL.blue elseif kind == "danger" then base = COL.red elseif kind == "ghost" then base = COL.mute end
    if kind == "primary" then
        local fill = lerp_col(base, COL.white, 0.14 * a)
        dl:AddRectFilled(P(x, y), P(x + w, y + h), fill, h / 2)
        dtextc(dl, font_bold, x, y, w, h, col(14, 17, 21), label)
    else
        local bg = lerp_col(COL.card2, COL.card, 0.5 * a)
        dl:AddRectFilled(P(x, y), P(x + w, y + h), bg, 10)
        dl:AddRect(P(x, y), P(x + w, y + h), lerp_col(COL.border, base, 0.25 + 0.55 * a), 10, 15, 1.0)
        local tc = COL.text
        if kind == "danger" then tc = COL.red elseif kind == "soft" then tc = COL.blue end
        dtextc(dl, font_bold, x, y, w, h, tc, label)
    end
    return clicked
end

local function ui_toggle(dl, id, x, y, on, base)
    local clicked, hovered = hit(id, x - 6, y - 4, 56, 32)
    local a = anim("tg_" .. id, hovered and 1 or 0, 0.25)
    local t = anim("tgv_" .. id, on and 1 or 0, 0.22)
    base = base or COL.accent
    if a > 0.01 then
        dl:AddRectFilled(P(x - 3, y - 3), P(x + 47, y + 27), lerp_col(base, COL.card, 0.82), 15)
    end
    dl:AddRectFilled(P(x, y), P(x + 44, y + 24), lerp_col(col(58, 62, 74), base, t), 12)
    local kx = x + 11 + 20 * t
    dl:AddCircleFilled(P(kx, y + 12), 9, COL.white, 20)
    return clicked
end

-- Возвращает active, changed
local function ui_slider(dl, id, x, y, w, var, minv, maxv)
    imgui.SetCursorScreenPos(P(x - 6, y - 6))
    imgui.InvisibleButton("##afs_slider_" .. id, P(w + 12, 28))
    local hovered = imgui.IsItemHovered()
    local active = imgui.IsItemActive()
    local a = anim("sl_" .. id, (hovered or active) and 1 or 0, 0.25)
    local frac = (var[0] - minv) / (maxv - minv)
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    local changed = false
    if active then
        local m = imgui.GetMousePos()
        local f = (m.x - x) / w
        if f < 0 then f = 0 elseif f > 1 then f = 1 end
        local nv = math.floor(minv + f * (maxv - minv) + 0.5)
        if nv ~= var[0] then
            var[0] = nv
            changed = true
        end
        frac = f
    end
    local ty = y + 12
    dl:AddRectFilled(P(x, ty - 3), P(x + w, ty + 3), col(46, 50, 62), 3)
    dl:AddRectFilled(P(x, ty - 3), P(x + w * frac, ty + 3), COL.accent, 3)
    local kx = x + w * frac
    if a > 0.01 then dl:AddCircleFilled(P(kx, ty), 10, lerp_col(COL.accent, COL.card, 0.72), 24) end
    dl:AddCircleFilled(P(kx, ty), 7, COL.white, 20)
    return active, changed
end

local function slider_row(dl, id, x, y, w, var, minv, maxv, label, unit)
    dtext(dl, font_regular, x, y, COL.mute, label)
    local valtxt = tostring(var[0]) .. (unit or "")
    local sz = tsize(font_bold, valtxt)
    dtext(dl, font_bold, x + w - sz.x, y, COL.accent, valtxt)
    local active, changed = ui_slider(dl, id, x, y + 24, w, var, minv, maxv)
    return active, changed
end

local function truncate_cp(s, max)
    if #s > max then return s:sub(1, max - 1) .. "." end
    return s
end

-- ============================================================================
-- Статусы для интерфейса и оверлея
-- ============================================================================
local function fish_status_text()
    if suite.mode ~= 1 then return u8"Выключено" end
    if main_win[0] then return u8"Пауза - открыто меню" end
    local v = Fish and Fish.vision
    if not v then return u8"Ожидание" end
    if v.active then return u8"Стрелка в целевой зоне" end
    if v.needle then return u8"Стрелка найдена, цель не определена" end
    if v.calibrated then return u8"Ожидание стрелки" end
    return u8"Ожидание поклёвки"
end

local function fish_detail_text()
    if suite.mode ~= 1 then return u8"Режим выключен" end
    if main_win[0] then return u8"Открыто меню - автоматизация на паузе" end
    local v = Fish and Fish.vision
    if not v then return u8"" end
    if v.err then return u8("Ошибка: " .. v.err) end
    if v.active then return u8"Нажатия в целевой зоне" end
    if v.needle then return u8"Стрелка есть, цель ещё не определена" end
    if v.calibrated then return u8"Жду появления стрелки" end
    return u8"Жду поклёвки и подсечки"
end

local function cut_status_text()
    if suite.mode ~= 2 then return u8"Выключено" end
    if main_win[0] then return u8"Пауза - открыто меню" end
    local m = {
        disabled = u8"Выключено",
        idle = u8"Ожидание разделки",
        modal = u8"Окно подтверждения",
        stage1 = u8"Этап 1/3 - голова и хвост",
        stage2 = u8"Этап 2/3 - брюхо",
        stage3 = u8"Этап 3/3 - икра",
        autostart = u8"Запуск следующей рыбы",
        cooldown = u8"Короткая пауза",
        waiting = u8"Ожидание окна игры",
        paused = u8"Пауза",
        error = u8"Ошибка"
    }
    local st = Cut and Cut.state
    return (st and m[st.status]) or u8"Ожидание"
end

local function cut_detail_text()
    if suite.mode ~= 2 then return u8"Режим выключен" end
    if main_win[0] then return u8"Открыто меню - автоматизация на паузе" end
    local st = Cut and Cut.state
    if not st then return u8"" end
    if st.detail and st.detail ~= "" then return u8(st.detail) end
    if st.status == "stage3" then return u8"Удерживайте ЛКМ на плёнке" end
    if st.status == "idle" then return u8"Откройте окно разделки рыбы" end
    if st.status == "modal" then return u8"Клик по белой кнопке" end
    if st.status == "waiting" then return u8"Вернитесь в игру" end
    if st.status == "error" then return u8"Захват экрана недоступен" end
    return u8""
end

local function fnum(v)
    if v == nil then return "-" end
    return string.format("%.1f", v)
end

-- ============================================================================
-- Вкладки
-- ============================================================================
local TABS = {
    u8"Главная",
    u8"Ловля",
    u8"Разделка",
    u8"Статистика",
    u8"Настройки",
    u8"О скрипте"
}
local active_tab = 1
local stats_scope = 1
local settings_dirty = false

local function stat_card(dl, x, y, w, h, label, value, accent, sub)
    card_box(dl, x, y, w, h, COL.card, COL.border, 14)
    dl:AddCircleFilled(P(x + 18, y + 20), 4, accent or COL.accent, 12)
    dtext(dl, font_regular, x + 28, y + 11, COL.mute, label)
    dtext(dl, font_big, x + 18, y + 34, COL.text, tostring(value))
    if sub and sub ~= "" then
        dtext(dl, font_regular, x + 18, y + h - 24, COL.dim, sub)
    end
end

local function mode_button_label(prefix, suffix)
    if suffix and suffix ~= "" then
        return u8(prefix .. " (" .. suffix .. ")")
    end
    return u8(prefix)
end

local function draw_mode_card(dl, x, y, w, h, m, title, desc, suffix, hint)
    local on = (suite.mode == m)
    card_box(dl, x, y, w, h,
        on and col(27, 31, 36) or COL.card,
        on and col(51, 221, 119, 90) or COL.border, 14)
    if on then
        dl:AddRectFilled(P(x + 1, y + 16), P(x + 5, y + h - 16), COL.accent, 2)
    end
    dtext(dl, font_big, x + 20, y + 12, COL.text, title)
    dtext(dl, font_regular, x + 20, y + 46, COL.mute, desc)
    local st = (m == 1) and fish_status_text() or cut_status_text()
    if on then
        dtext(dl, font_regular, x + 20, y + 70, COL.accent, st)
    else
        dtext(dl, font_regular, x + 20, y + 70, COL.dim, u8"Режим выключен")
    end
    local bw = 180
    if ui_button(dl, "mode_btn_" .. m, x + 20, y + h - 50, bw, 36,
        on and mode_button_label("Выключить", suffix) or mode_button_label("Включить", suffix),
        on and "soft" or "primary") then
        switch_mode_chat(m)
    end
    if hint and hint ~= "" then
        dtext(dl, font_regular, x + 20 + bw + 12, y + h - 40, COL.dim, u8(hint))
    end
end

local function draw_home(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"Центр управления")
    dtext(dl, font_regular, x, y + 30, COL.mute,
        u8"Ловля и разделка по очереди: одновременно активен только один режим.")

    local card_y = y + 58
    local cw = (w - 14) / 2
    draw_mode_card(dl, x, card_y, cw, 150, 1, u8"Ловля",
        u8"Мини-игра «Изгиб удилища»", "", "/afs fish")
    draw_mode_card(dl, x + cw + 14, card_y, cw, 150, 2, u8"Разделка",
        u8"Голова и хвост | Брюхо | Икра", "F10", "/afs cut")

    local ry = card_y + 150 + 14
    local gap = 12
    local sw = (w - gap * 3) / 4
    local sh = 92
    stat_card(dl, x, ry, sw, sh, u8"Поймано рыбы", sess_stats.caught, COL.accent, u8"за сессию")
    stat_card(dl, x + (sw + gap), ry, sw, sh, u8"Разделано рыбы", sess_stats.processed, COL.blue, u8"за сессию")
    stat_card(dl, x + 2 * (sw + gap), ry, sw, sh, u8"Банок икры", jars_total(sess_stats), COL.gold, u8"за сессию")
    stat_card(dl, x + 3 * (sw + gap), ry, sw, sh, u8"Заработано", sess_stats.money .. "$", COL.accent, u8"за сессию")

    local ly = ry + sh + 14
    local lh = y + h - ly
    card_box(dl, x, ly, w, lh, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, ly + 12, COL.text, u8"Последние действия")
    local line_y = ly + 42
    local max_lines = math.floor((lh - 50) / 21)
    local start_i = math.max(1, #activity - max_lines + 1)
    if #activity == 0 then
        dtext(dl, font_regular, x + 18, line_y, COL.dim, u8"Пока нет событий")
    else
        for i = start_i, #activity do
            local e = activity[i]
            local dc = COL.blue
            if e.kind == "ok" then dc = COL.accent elseif e.kind == "warn" then dc = COL.gold end
            dl:AddCircleFilled(P(x + 22, line_y + 8), 3, dc, 10)
            dtext(dl, font_regular, x + 34, line_y, COL.mute, e.t)
            dtext(dl, font_regular, x + 96, line_y, COL.text, u8(truncate_cp(e.text, 78)))
            line_y = line_y + 21
        end
    end
end

local function draw_status_card(dl, x, y, w, m, status_text, detail_text, suffix)
    local h = 88
    card_box(dl, x, y, w, h, COL.card, COL.border, 14)
    local on = (suite.mode == m)
    if on then
        dl:AddRectFilled(P(x + 1, y + 14), P(x + 5, y + h - 14), COL.accent, 2)
    end
    dtext(dl, font_regular, x + 22, y + 12, COL.mute, u8"СОСТОЯНИЕ")
    dtext(dl, font_bold, x + 22, y + 34, COL.text, status_text)
    dtext(dl, font_regular, x + 22, y + 58, COL.mute, detail_text)
    local bw, bh = 178, 38
    local bx, by = x + w - bw - 22, y + 24
    if ui_button(dl, "status_btn_" .. m, bx, by, bw, bh,
        on and mode_button_label("Выключить", suffix) or mode_button_label("Включить", suffix),
        on and "soft" or "primary") then
        switch_mode_chat(m)
    end
end

local function draw_fishing_tab(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"Автоловля")
    dtext(dl, font_regular, x, y + 30, COL.mute,
        u8"Мини-игра «Изгиб удилища»: поиск стрелки, жёлтой и зелёной зоны по пикселям.")
    draw_status_card(dl, x, y + 54, w, 1, fish_status_text(), fish_detail_text(), "")

    local cy = y + 154
    local cw = (w - 14) / 2
    local ch = 270
    card_box(dl, x, cy, cw, ch, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, cy + 12, COL.text, u8"Цель и ввод")

    local any_active = false
    dtext(dl, font_regular, x + 18, cy + 42, COL.mute, u8"Цель нажатия")
    local bw = (cw - 16 - 16 - 8) / 2
    if ui_button(dl, "goal_0", x + 18, cy + 64, bw, 30, u8"Жёлтая зона",
        f_target[0] == 0 and "soft" or "ghost") then
        f_target[0] = 0; settings_dirty = true
    end
    if ui_button(dl, "goal_1", x + 18 + bw + 8, cy + 64, bw, 30, u8"Зелёная + жёлтая",
        f_target[0] == 1 and "soft" or "ghost") then
        f_target[0] = 1; settings_dirty = true
    end

    dtext(dl, font_regular, x + 18, cy + 104, COL.mute, u8"Кнопка")
    if ui_button(dl, "press_0", x + 18, cy + 126, bw, 30, u8"Пробел",
        f_press[0] == 0 and "soft" or "ghost") then
        f_press[0] = 0; settings_dirty = true
    end
    if ui_button(dl, "press_1", x + 18 + bw + 8, cy + 126, bw, 30, u8"ЛКМ",
        f_press[0] == 1 and "soft" or "ghost") then
        f_press[0] = 1; settings_dirty = true
    end

    local row_y = cy + 170
    if ui_toggle(dl, "fish_hold", x + cw - 64, row_y, f_hold[0]) then
        f_hold[0] = not f_hold[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 18, row_y + 3, COL.text, u8"Удерживать клавишу")
    row_y = row_y + 32
    if ui_toggle(dl, "fish_hook", x + cw - 64, row_y, f_autohook[0]) then
        f_autohook[0] = not f_autohook[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 18, row_y + 3, COL.text, u8"Автоподсечка по «Поклёвка!»")
    row_y = row_y + 32
    if ui_toggle(dl, "fish_recast", x + cw - 64, row_y, f_autorecast[0]) then
        f_autorecast[0] = not f_autorecast[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 18, row_y + 3, COL.text, u8"Автозаброс после поимки")

    local rx = x + cw + 14
    local rh = 356
    card_box(dl, rx, cy, cw, rh, COL.card, COL.border, 14)
    dtext(dl, font_bold, rx + 18, cy + 12, COL.text, u8"Задержки и точность")
    local sy = cy + 44
    local items = {
        { "cap", f_capture_delay, 1, 100, u8"Задержка между кадрами", u8" мс" },
        { "tap", f_tap, 5, 200, u8"Удержание при нажатии", u8" мс" },
        { "cool", f_cooldown, 30, 1000, u8"Пауза между нажатиями", u8" мс" },
        { "hmin", f_hook_min, 50, 1000, u8"Мин. задержка подсечки", u8" мс" },
        { "hmax", f_hook_max, 50, 1500, u8"Макс. задержка подсечки", u8" мс" },
        { "recast", f_recast_delay, 500, 5000, u8"Задержка перезаброса", u8" мс" }
    }
    for _, it in ipairs(items) do
        local a, c = slider_row(dl, "fish_" .. it[1], rx + 18, sy, cw - 36, it[2], it[3], it[4], it[5], it[6])
        if a then any_active = true end
        if c then settings_dirty = true end
        sy = sy + 50
    end

    dtext(dl, font_regular, x, y + h - 18, COL.dim,
        u8"«Жёлтая зона» точнее, «Зелёная + жёлтая» прощает промахи. Меню: /afs menu.")

    if settings_dirty and not any_active then
        save_cfg()
        settings_dirty = false
    end
end

local function key_selector(dl, id, x, y, w)
    local bw = 26
    local cl, hl = hit(id .. "_l", x, y, bw, 26)
    local cr, hr = hit(id .. "_r", x + w - bw, y, bw, 26)
    local al = anim("ksl_" .. id, hl and 1 or 0, 0.25)
    local ar = anim("ksr_" .. id, hr and 1 or 0, 0.25)
    dl:AddRectFilled(P(x, y), P(x + bw, y + 26), lerp_col(COL.card2, COL.card, al), 8)
    dl:AddRect(P(x, y), P(x + bw, y + 26), lerp_col(COL.border, COL.accent, al * 0.5), 8, 15, 1.0)
    dtextc(dl, font_bold, x, y, bw, 26, hl and COL.accent or COL.mute, u8"<")
    dl:AddRectFilled(P(x + w - bw, y), P(x + w, y + 26), lerp_col(COL.card2, COL.card, ar), 8)
    dl:AddRect(P(x + w - bw, y), P(x + w, y + 26), lerp_col(COL.border, COL.accent, ar * 0.5), 8, 15, 1.0)
    dtextc(dl, font_bold, x + w - bw, y, bw, 26, hr and COL.accent or COL.mute, u8">")
    dtextc(dl, font_bold, x + bw, y, w - 2 * bw, 26, COL.text, u8("F" .. tostring(c_nextkey[0])))
    if cl then
        c_nextkey[0] = c_nextkey[0] - 1
        if c_nextkey[0] < 1 then c_nextkey[0] = 12 end
        settings_dirty = true
    elseif cr then
        c_nextkey[0] = c_nextkey[0] + 1
        if c_nextkey[0] > 12 then c_nextkey[0] = 1 end
        settings_dirty = true
    end
end

local function draw_cutting_tab(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"Авторазделка")
    dtext(dl, font_regular, x, y + 30, COL.mute,
        u8"Этапы «Голова и хвост», «Брюхо» и «Икра»: нож, путь по пунктиру и удержание на плёнке.")
    draw_status_card(dl, x, y + 54, w, 2, cut_status_text(), cut_detail_text(), "F10")

    local cy = y + 154
    local cw = (w - 14) / 2
    card_box(dl, x, cy, cw, 190, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, cy + 12, COL.text, u8"Подтверждения и автозапуск")

    local any_active = false
    local row_y = cy + 44
    if ui_toggle(dl, "cut_confirm", x + cw - 64, row_y, c_confirm[0]) then
        c_confirm[0] = not c_confirm[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 18, row_y + 3, COL.text, u8"Подтверждать окна разделки")
    row_y = row_y + 32
    if ui_toggle(dl, "cut_next", x + cw - 64, row_y, c_autonext[0]) then
        c_autonext[0] = not c_autonext[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 18, row_y + 3, COL.text, u8"Автозапуск следующей рыбы")

    dtext(dl, font_regular, x + 18, cy + 122, COL.mute, u8"Клавиша использования рыбы")
    key_selector(dl, "nextkey", x + cw - 16 - 72, cy + 114, 72)

    dtext(dl, font_regular, x + 18, cy + 158, COL.dim, u8"ПКМ по рыбе -> HOTKEY -> эта же клавиша")

    local rx = x + cw + 14
    card_box(dl, rx, cy, cw, 306, COL.card, COL.border, 14)
    dtext(dl, font_bold, rx + 18, cy + 12, COL.text, u8"Механика и задержки")
    local sy = cy + 44
    local items = {
        { "hold", c_hold, 800, 5000, u8"Удержание плёнки на икре", u8" мс" },
        { "step", c_step, 2, 40, u8"Шаг ножа", u8" мс" },
        { "nextdelay", c_nextdelay, 500, 5000, u8"Задержка автозапуска", u8" мс" },
        { "idle", c_poll_idle, 40, 400, u8"Пауза вне разделки", u8" мс" },
        { "active", c_poll_active, 10, 100, u8"Пауза в разделке", u8" мс" }
    }
    for _, it in ipairs(items) do
        local a, c = slider_row(dl, "cut_" .. it[1], rx + 18, sy, cw - 36, it[2], it[3], it[4], it[5], it[6])
        if a then any_active = true end
        if c then settings_dirty = true end
        sy = sy + 50
    end

    dtext(dl, font_regular, x, y + h - 18, COL.dim,
        u8"Этап 1 - линия, этап 2 - путь по пунктиру, этап 3 - удержание ЛКМ на плёнке.")

    if settings_dirty and not any_active then
        save_cfg()
        settings_dirty = false
    end
end

local function stat_rows(scope)
    local seen = {}
    for name in pairs(scope.fishCaught) do seen[name] = true end
    for name in pairs(scope.fishCut) do seen[name] = true end
    local list = {}
    for name in pairs(seen) do list[#list + 1] = name end
    table.sort(list, function(a, b)
        local ca = (scope.fishCaught[a] or 0) + (scope.fishCut[a] or 0)
        local cb = (scope.fishCaught[b] or 0) + (scope.fishCut[b] or 0)
        if ca == cb then return a < b end
        return ca > cb
    end)
    return list
end

local function draw_stats_tab(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"Статистика")
    dtext(dl, font_regular, x, y + 30, COL.mute, u8"Ловля и разделка вместе: улов, рыба, икра и деньги")

    local scopes = { sess_stats, today_stats, all_stats }
    local scope_names = { u8"Сессия", u8"Сегодня", u8"Всё время" }
    for i = 1, 3 do
        if ui_button(dl, "scope_" .. i, x + (i - 1) * 112, y + 52, 104, 30, scope_names[i],
            stats_scope == i and "soft" or "ghost") then
            stats_scope = i
        end
    end
    local scope = scopes[stats_scope]

    local cy = y + 94
    local gap = 12
    local cw = (w - gap * 3) / 4
    local ch = 90
    stat_card(dl, x, cy, cw, ch, u8"Поймано рыбы", scope.caught, COL.accent, u8"шт.")
    stat_card(dl, x + (cw + gap), cy, cw, ch, u8"Разделано рыбы", scope.processed, COL.blue, u8"шт.")
    stat_card(dl, x + 2 * (cw + gap), cy, cw, ch, u8"Банок икры", jars_total(scope), COL.gold, u8"шт.")
    stat_card(dl, x + 3 * (cw + gap), cy, cw, ch, u8"Продано рыбы", scope.money .. "$", COL.accent, u8"за продажу")

    local fy = cy + ch + 14
    local fh = y + h - 46 - fy
    card_box(dl, x, fy, w, fh, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 16, fy + 14, COL.text, u8"Рыба по видам")
    dtext_right(dl, font_regular, x + w - 230, fy + 16, COL.mute, u8"Поймано")
    dtext_right(dl, font_regular, x + w - 110, fy + 16, COL.mute, u8"Разделано")

    local names = stat_rows(scope)
    local row_y = fy + 46
    local max_rows = math.floor((fh - 86) / 22)
    if #names == 0 then
        dtext(dl, font_regular, x + 18, row_y, COL.dim, u8"Пока нет данных - поймайте или разделайте первую рыбу")
    else
        for i = 1, math.min(#names, max_rows) do
            local name = names[i]
            dtext(dl, font_regular, x + 18, row_y, COL.text, u8(name))
            local c = scope.fishCaught[name] or 0
            local p = scope.fishCut[name] or 0
            dtext_right(dl, font_bold, x + w - 230, row_y, COL.accent, tostring(c))
            dtext_right(dl, font_bold, x + w - 110, row_y, COL.blue, tostring(p))
            row_y = row_y + 22
        end
        if #names > max_rows then
            dtext(dl, font_regular, x + 18, row_y, COL.dim, u8("... и ещё " .. tostring(#names - max_rows) .. " видов"))
        end
    end

    dtext(dl, font_regular, x + 16, fy + fh - 28, COL.mute,
        u8(string.format("Упущено: %d | Предметы: %d | Без икры: %d", scope.lost, scope.items, scope.noCaviar)))

    local by = y + h - 36
    if ui_button(dl, "stats_reset_session", x, by, 190, 34, u8"Сбросить сессию", "soft") then
        reset_session()
    end
    if ui_button(dl, "stats_reset_all", x + 202, by, 170, 34, u8"Сбросить всё", "danger") then
        reset_all()
    end
end

local function draw_settings_tab(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"Настройки")
    dtext(dl, font_regular, x, y + 30, COL.mute, u8"Интерфейс, отладочный лог и служебные файлы")

    local cy = y + 54
    card_box(dl, x, cy, w, 84, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, cy + 12, COL.text, u8"Интерфейс")
    if ui_toggle(dl, "set_overlay", x + 18, cy + 40, show_overlay[0]) then
        show_overlay[0] = not show_overlay[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 78, cy + 44, COL.mute, u8"Оверлей на экране")
    if ui_toggle(dl, "set_debug", x + 250, cy + 40, debug_mode[0]) then
        debug_mode[0] = not debug_mode[0]; settings_dirty = true
    end
    dtext(dl, font_regular, x + 310, cy + 44, COL.mute, u8"Отладка в оверлее")

    local cy2 = cy + 96
    card_box(dl, x, cy2, w, 150, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, cy2 + 14, COL.text, u8"Отладочный лог в файл")
    if ui_toggle(dl, "set_log", x + w - 64, cy2 + 14, debug_log[0]) then
        set_debug_log(not debug_log[0])
        settings_dirty = false
    end
    dtext(dl, font_regular, x + 18, cy2 + 44, COL.mute,
        u8"Пишет события, состояния и ошибки. Включите, повторите проблему и пришлите файл.")
    dtext(dl, font_regular, x + 18, cy2 + 78, COL.dim,
        u8"moonloader/config/ArizonaFishingSuite_debug.log")
    if debug_log[0] then
        dtext(dl, font_bold, x + 18, cy2 + 106, COL.accent, u8"Лог включён: файл дополняется")
    else
        dtext(dl, font_regular, x + 18, cy2 + 106, COL.dim, u8"Лог выключен")
    end

    local cy3 = cy2 + 162
    card_box(dl, x, cy3, w, y + h - cy3, COL.card, COL.border, 14)
    dtext(dl, font_bold, x + 18, cy3 + 12, COL.text, u8"Управление и файлы")
    local ty = cy3 + 42
    local lines = {
        { u8"/afs menu - меню    /afs fish - ловля    /afs cut - разделка", COL.text },
        { u8"/afs, /afs fish | cut | off | menu | stats | reset | resetall | debug | log | help", COL.mute },
        { u8"/afish и /fc - быстрое вкл/выкл ловли и разделки (совместимость)", COL.mute },
        { u8"Настройки: moonloader/config/ArizonaFishingSuite.ini", COL.dim },
        { u8"Статистика: moonloader/config/ArizonaFishingSuite_stats.txt", COL.dim },
        { u8"Лог: moonloader/config/ArizonaFishingSuite_debug.log", COL.dim }
    }
    for _, ln in ipairs(lines) do
        dtext(dl, font_regular, x + 18, ty, ln[2], ln[1])
        ty = ty + 26
    end

    if settings_dirty then
        save_cfg()
        settings_dirty = false
    end
end

local function draw_about_tab(dl, x, y, w, h)
    dtext(dl, font_big, x, y, COL.text, u8"О скрипте")
    card_box(dl, x, y + 54, w, h - 54, COL.card, COL.border, 14)
    local tx, ty = x + 22, y + 74
    local function line(txt, colr, gap)
        dtext(dl, font_regular, tx, ty, colr or COL.text, txt)
        ty = ty + (gap or 21)
    end
    line(u8"Arizona Fishing Suite v1.0.1 - автоловля и авторазделка рыбы Arizona RP.", COL.text)
    line(u8"Один скрипт, два взаимоисключающих режима: ловля ИЛИ разделка.", COL.mute)
    line(u8"Ловля: мини-игра «Изгиб удилища», автоподсечка, автозаброс.", COL.mute)
    line(u8"Разделка: «Голова и хвост», «Брюхо», «Икра», подтверждение окон.", COL.mute)
    line(u8"Захват экрана GDI, ввод WinAPI; память игры не читается.", COL.mute, 31)
    line(u8"Управление:", COL.accent, 23)
    line(u8"Меню - /afs menu (или F9); ловля - /afs fish; разделка - /afs cut (или F10).", COL.text)
    line(u8"/afs - выключить режим или открыть меню; /afs help - все команды.", COL.text)
    line(u8"/afish и /fc - быстрый вкл/выкл ловли и разделки.", COL.text, 31)
    line(u8"Автозапуск следующей разделки:", COL.accent, 23)
    line(u8"ПКМ по рыбе в инвентаре -> HOTKEY -> клавиша, затем выберите её на вкладке «Разделка».", COL.mute, 31)
    line(u8"Отладочный лог:", COL.accent, 23)
    line(u8"Включите в настройках или /afs log, повторите проблему и пришлите файл", COL.mute)
    line(u8"moonloader/config/ArizonaFishingSuite_debug.log + скриншот и описание.", COL.mute, 33)
    line(u8"Внимание: автоматизация нарушает правила Arizona RP.", COL.red)
    line(u8"Возможна блокировка аккаунта. Используйте на свой риск.", COL.red)
end

-- ============================================================================
-- Главное окно и оверлей
-- ============================================================================
local WIN_W, WIN_H = 960, 620
local SIDEBAR_W = 200
local HEADER_H = 48
local win_x, win_y = -1, -1
local drag_start = nil

boot("register window frame")
imgui.OnFrame(function() return main_win[0] end, function()
    local sw, sh = getScreenResolution()
    if win_x < 0 then
        win_x = math.floor(sw / 2 - WIN_W / 2)
        win_y = math.floor(sh / 2 - WIN_H / 2)
    end
    win_x = math.max(0, math.min(sw - WIN_W, win_x))
    win_y = math.max(0, math.min(sh - WIN_H, win_y))

    imgui.SetNextWindowSize(P(WIN_W, WIN_H), imgui.Cond.Always)
    imgui.SetNextWindowPos(P(win_x, win_y), imgui.Cond.Always)
    -- В разных сборках mimgui набор функций для style var отличается.
    -- Используем vec2-вариант, только если он доступен; иначе окно
    -- отрисуется со стандартным отступом, но не упадёт.
    local padded = false
    if imgui.PushStyleVarVec2 and imgui.PopStyleVar and imgui.StyleVar.WindowPadding then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, P(0, 0))
        padded = true
    end
    imgui.Begin(u8"Arizona Fishing Suite##main", main_win,
        imgui.WindowFlags.NoResize + imgui.WindowFlags.NoScrollbar
        + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoBringToFrontOnFocus
        + imgui.WindowFlags.NoBackground)

    local winPos = imgui.GetWindowPos()
    local ox, oy = winPos.x, winPos.y
    local dl = imgui.GetWindowDrawList()

    -- перетаскивание за заголовок
    if imgui.IsMouseHoveringRect(P(ox, oy), P(ox + WIN_W - 60, oy + HEADER_H), false) then
        if imgui.IsMouseDown(0) then
            local m = imgui.GetMousePos()
            if drag_start == nil then
                drag_start = { dx = m.x - ox, dy = m.y - oy }
            end
            win_x = m.x - drag_start.dx
            win_y = m.y - drag_start.dy
        else
            drag_start = nil
        end
    else
        drag_start = nil
    end

    -- фон окна и боковая панель
    dl:AddRectFilled(P(ox, oy), P(ox + WIN_W, oy + WIN_H), COL.bg, 14)
    dl:AddRectFilled(P(ox, oy), P(ox + SIDEBAR_W, oy + WIN_H), COL.side, 14)
    dl:AddRectFilled(P(ox + SIDEBAR_W - 16, oy), P(ox + SIDEBAR_W, oy + WIN_H), COL.side, 0)
    dl:AddLine(P(ox + SIDEBAR_W, oy + 12), P(ox + SIDEBAR_W, oy + WIN_H - 12), COL.border, 1.0)
    dl:AddLine(P(ox + SIDEBAR_W + 16, oy + HEADER_H), P(ox + WIN_W - 16, oy + HEADER_H), COL.border, 1.0)

    -- логотип и заголовок
    dl:AddRectFilled(P(ox + 16, oy + 10), P(ox + 44, oy + 38), col(51, 221, 119, 28), 9)
    dl:AddRect(P(ox + 16, oy + 10), P(ox + 44, oy + 38), col(51, 221, 119, 110), 9, 15, 1.0)
    dtextc(dl, font_bold, ox + 16, oy + 10, 28, 28, COL.accent, u8"AF")
    dtext(dl, font_bold, ox + 54, oy + 7, COL.text, u8"Fishing Suite")
    dtext(dl, font_regular, ox + 54, oy + 25, COL.mute, u8"ловля и разделка")

    -- кнопка закрытия
    local close_x, close_y = ox + WIN_W - 26, oy + 24
    imgui.SetCursorScreenPos(P(close_x - 13, close_y - 13))
    local close_clicked = imgui.InvisibleButton("##afs_close", P(26, 26))
    local close_hov = imgui.IsItemHovered()
    local close_a = anim("close", close_hov and 1 or 0, 0.25)
    dl:AddCircleFilled(P(close_x, close_y), 13, lerp_col(col(32, 35, 43), COL.red, close_a * 0.55), 24)
    dtextc(dl, font_bold, close_x - 13, close_y - 13, 26, 26, lerp_col(COL.mute, COL.white, close_a), u8"x")
    if close_clicked then
        main_win[0] = false
    end

    -- вкладки слева
    local tab_y = oy + HEADER_H + 18
    for i, name in ipairs(TABS) do
        local tx, ty, tw, th = ox + 14, tab_y + (i - 1) * 46, SIDEBAR_W - 28, 38
        local clicked, hovered = hit("tab_" .. i, tx, ty, tw, th)
        local a = anim("tab_" .. i, hovered and 1 or 0, 0.25)
        local sel = (active_tab == i)
        if sel then
            dl:AddRectFilled(P(tx, ty), P(tx + tw, ty + th), col(51, 221, 119, 26), 10)
            dl:AddRect(P(tx, ty), P(tx + tw, ty + th), col(51, 221, 119, 70), 10, 15, 1.0)
            dl:AddRectFilled(P(tx + 1, ty + 9), P(tx + 4, ty + th - 9), COL.accent, 2)
        elseif a > 0.01 then
            dl:AddRectFilled(P(tx, ty), P(tx + tw, ty + th), lerp_col(COL.side, COL.card2, a), 10)
        end
        dtext(dl, sel and font_bold or font_regular, tx + 18, ty + (th - 15) / 2,
            sel and COL.white or lerp_col(COL.mute, COL.text, a), name)
        if clicked then active_tab = i end
    end

    -- нижняя карточка статуса в сайдбаре
    local sc_y = oy + WIN_H - 86
    card_box(dl, ox + 14, sc_y, SIDEBAR_W - 28, 62, col(24, 26, 32), COL.border, 12)
    local on = suite.mode ~= 0
    local side_labels = { u8"ВЫКЛЮЧЕНО", u8"ЛОВЛЯ", u8"РАЗДЕЛКА" }
    dl:AddCircleFilled(P(ox + 30, sc_y + 21), 5, on and COL.accent or COL.mute, 16)
    dtext(dl, font_bold, ox + 42, sc_y + 11, on and COL.accent or COL.mute,
        side_labels[suite.mode + 1] or side_labels[1])
    dtext(dl, font_regular, ox + 16, sc_y + 36, COL.dim, u8"/afs fish | /afs cut")

    -- правая часть
    local cx, cy = ox + SIDEBAR_W + 26, oy + HEADER_H + 18
    local cw, ch = WIN_W - SIDEBAR_W - 52, WIN_H - HEADER_H - 36
    if active_tab == 1 then
        draw_home(dl, cx, cy, cw, ch)
    elseif active_tab == 2 then
        draw_fishing_tab(dl, cx, cy, cw, ch)
    elseif active_tab == 3 then
        draw_cutting_tab(dl, cx, cy, cw, ch)
    elseif active_tab == 4 then
        draw_stats_tab(dl, cx, cy, cw, ch)
    elseif active_tab == 5 then
        draw_settings_tab(dl, cx, cy, cw, ch)
    else
        draw_about_tab(dl, cx, cy, cw, ch)
    end

    -- рамка окна поверх всего
    dl:AddRect(P(ox, oy), P(ox + WIN_W, oy + WIN_H), COL.border, 14, 15, 1.0)

    imgui.Dummy(P(WIN_W, WIN_H - 2))
    imgui.End()
    if padded then imgui.PopStyleVar(1) end
end)

boot("window frame registered")
-- Оверлей (не перехватывает ввод)
imgui.OnFrame(function()
    return suite.mode ~= 0 and show_overlay[0] and not main_win[0]
end, function()
    local sw, sh = getScreenResolution()
    imgui.SetNextWindowPos(P(sw - 10, sh - 130), imgui.Cond.Always, P(1, 0))
    local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoInputs
        + imgui.WindowFlags.NoMove + imgui.WindowFlags.AlwaysAutoResize
        + imgui.WindowFlags.NoSavedSettings + imgui.WindowFlags.NoFocusOnAppearing
    if imgui.Begin("##afs_overlay", nil, flags) then
        if font_regular then imgui.PushFont(font_regular) end
        if suite.mode == 1 then
            local v = (Fish and Fish.vision) or {}
            imgui.TextColored(imgui.ImVec4(0.20, 0.87, 0.47, 1.0), u8"AFish: АКТИВНА")
            imgui.Text(u8(string.format("Рыба: %d | Упущено: %d | Сессия",
                sess_stats.caught, sess_stats.lost)))
            imgui.TextColored(imgui.ImVec4(0.70, 0.74, 0.80, 1.0), fish_status_text())
            if debug_mode[0] then
                local txt = string.format("стрелка %s | цель %s..%s | жёлтая %s..%s | FPS %s",
                    fnum(v.needle), fnum(v.targetLo), fnum(v.targetHi),
                    fnum(v.yellowLo), fnum(v.yellowHi), tostring(v.fps or 0))
                imgui.TextColored(imgui.ImVec4(0.55, 0.58, 0.64, 1.0), u8(txt))
                local geotxt = string.format("геометрия: %s | calib %s", tostring(v.geom_info or "-"),
                    tostring(v.calibrated and "да" or "нет"))
                imgui.TextColored(imgui.ImVec4(0.55, 0.58, 0.64, 1.0), u8(geotxt))
                if v.err then
                    imgui.TextColored(imgui.ImVec4(1.0, 0.35, 0.35, 1.0), u8(string.format("ошибка: %s", tostring(v.err))))
                end
            end
        else
            local st = (Cut and Cut.state) or {}
            imgui.TextColored(imgui.ImVec4(0.20, 0.87, 0.47, 1.0), u8"Разделка: АКТИВНА")
            imgui.Text(u8(string.format("Разделано: %d | Икра: %d | Без икры: %d",
                sess_stats.processed, jars_total(sess_stats), sess_stats.noCaviar)))
            imgui.TextColored(imgui.ImVec4(0.70, 0.74, 0.80, 1.0), cut_status_text())
            if debug_mode[0] then
                local txt = string.format("экран %dx%d | шаг %d | пауза %d мс | клавиша F%d",
                    Cut and Cut.cap and Cut.cap.clientW or 0,
                    Cut and Cut.cap and Cut.cap.clientH or 0,
                    c_step[0], c_poll_active[0], c_nextkey[0])
                imgui.TextColored(imgui.ImVec4(0.55, 0.58, 0.64, 1.0), u8(txt))
            end
        end
        if debug_log[0] then
            imgui.TextColored(imgui.ImVec4(1.0, 0.80, 0.35, 1.0), u8"LOG: ON")
        end
        if font_regular then imgui.PopFont() end
        imgui.End()
    else
        imgui.End()
    end
end)

boot("overlay frame registered")

-- ============================================================================
-- Точка входа
-- ============================================================================
local function cmd_afs(arg) handle_command(arg, "afs") end
local function cmd_afish(arg) handle_command(arg, "afish") end
local function cmd_fc(arg) handle_command(arg, "fc") end

local function log_state()
    if suite.mode == 1 then
        local v = (Fish and Fish.vision) or {}
        dlog("STATE", "рыбалка: active=%s стрелка=%s цель=%s..%s жёлтая=%s..%s calib=%s fps=%s геом=%s ошибка=%s fg=%s меню=%s",
            tostring(v.active), fnum(v.needle), fnum(v.targetLo), fnum(v.targetHi),
            fnum(v.yellowLo), fnum(v.yellowHi), tostring(v.calibrated), tostring(v.fps or 0),
            tostring(v.geom_info or "-"), tostring(v.err or "-"),
            tostring(is_game_foreground()), tostring(main_win[0]))
    elseif suite.mode == 2 then
        local st = (Cut and Cut.state) or {}
        local cap = (Cut and Cut.cap) or {}
        dlog("STATE", "разделка: status=%s detail=%s клиент=%sx%s шаг=%d пауза=%d удержание=%d fg=%s меню=%s",
            tostring(st.status), tostring(st.detail), tostring(cap.clientW or 0), tostring(cap.clientH or 0),
            c_step[0], c_poll_active[0], c_hold[0],
            tostring(is_game_foreground()), tostring(main_win[0]))
    else
        dlog("STATE", "режим выключен fg=%s меню=%s", tostring(is_game_foreground()), tostring(main_win[0]))
    end
end

function onScriptTerminate(scr, quitGame)
    if Fish and Fish.release then Fish.release() end
    if Cut and Cut.release then Cut.release() end
    save_stats()
    save_cfg()
    dlog("EXIT", "скрипт остановлен")
    debug_log_close()
end

function main()
    boot("main begin")
    while not isSampAvailable() do wait(100) end
    boot("samp available")

    sampRegisterChatCommand("afs", cmd_afs)
    sampRegisterChatCommand("afish", cmd_afish)
    sampRegisterChatCommand("fc", cmd_fc)

    chat("Arizona Fishing Suite загружен. /afs menu - меню, /afs fish - ловля, /afs cut - разделка.")
    local sw, sh = getScreenResolution()
    dlog("INIT", "скрипт запущен; экран %dx%d; настройки: рыбалка target=%d press=%d hold=%s hook=%s recast=%s; разделка confirm=%s autonext=%s key=F%d",
        sw, sh, f_target[0], f_press[0], tostring(f_hold[0]), tostring(f_autohook[0]),
        tostring(f_autorecast[0]), tostring(c_confirm[0]), tostring(c_autonext[0]), c_nextkey[0])
    dlog("INIT", "файлы: настройки=%s; статистика=%s; лог=%s",
        getWorkingDirectory() .. "\\config\\ArizonaFishingSuite.ini", STATS_FILE, DEBUG_LOG_PATH)

    lua_thread.create(Fish.thread)
    lua_thread.create(Cut.thread)
    boot("threads started")
    if boot_fh then
        boot("loaded")
        boot_fh:close()
        boot_fh = nil
    end

    local last_state_log = 0
    while true do
        wait(10)
        if wasKeyPressed(0x78) then
            main_win[0] = not main_win[0]
            dlog("KEY", "меню (F9): %s", main_win[0] and "открыто" or "закрыто")
        end
        if wasKeyPressed(0x79) then
            switch_mode_chat(2)
        end
        if debug_log[0] then
            local t = now_ms()
            if t - last_state_log >= 1000 then
                last_state_log = t
                local ok, err = pcall(log_state)
                if not ok then dlog("ERR", "log_state: %s", tostring(err)) end
            end
        end
        if not isSampAvailable() then break end
    end
end
