--[[
  Build Mode+ for Data Center Tycoon
  Unofficial fan mod, not made by or affiliated with the game's developer.

  M  map / view      B  build      (both can be changed in Settings)
  needs UE4SS 4.0+. runs on its own from ue4ss\Mods, or through the DCT ModKit / ModRack from DCTMods.
  works with DCT Second Floor if it's installed.
]]
local MOD_NAME, TITLE = "BuildModePlus", "Build Mode+"
local VERSION = "1.5.5"
-- the DCT ModKit (what the ModRack launcher installs) runs us from DCTMods\BuildModePlus and hands us a DCT table.
-- without it we're a plain UE4SS mod in ue4ss\Mods\BuildModePlus. the game's working folder is Win64 either way
local KIT = type(DCT) == "table" and type(DCT.mod) == "table" and DCT or nil
local ROOT = "../../../"   -- game folder, from Win64
local DIR = KIT and ((tostring(KIT.mod.dir or ""):gsub("\\", "/"):gsub("/+$", "")) .. "/") or ("ue4ss/Mods/" .. MOD_NAME .. "/")
if KIT and DIR == "/" then DIR = ROOT .. "DCTMods/" .. MOD_NAME .. "/" end
local function fileThere(path)
  local f = io.open(path, "r")
  if f then f:close(); return true end
  return false
end
-- installed both ways: the launcher's copy wins, this one stays quiet
if not KIT and fileThere("ue4ss/Mods/DCTModKit/Scripts/main.lua") and fileThere("ue4ss/Mods/DCTModKit/enabled.txt")
  and fileThere(ROOT .. "DCTMods/" .. MOD_NAME .. "/mod.json") then
  local off = false
  local f = io.open(ROOT .. "DCTMods/load_order.txt", "r")
  if f then
    for line in f:lines() do if line:gsub("%s", "") == "-" .. MOD_NAME then off = true end end
    f:close()
  end
  if not off then
    print("[" .. MOD_NAME .. "] not started from ue4ss\\Mods: the copy in DCTMods (ModRack / DCT ModKit) runs instead\n")
    return
  end
end
local OUT = DIR .. "out/"
do -- a zip unpacked by hand may come without the out folder, and Lua can't make one
  local f = io.open(OUT .. "README.txt", "a")
  if f then f:close() else OUT = DIR end
end

local KEYS = {
  Up = { Key.UP_ARROW, Key.W }, Down = { Key.DOWN_ARROW, Key.S },
  Left = { Key.LEFT_ARROW, Key.A }, Right = { Key.RIGHT_ARROW, Key.D },
  TabPrev = { Key.Q }, Back = { Key.BACKSPACE, Key.ESCAPE },
  ZoomOut = { Key.R }, ZoomIn = { Key.F }, Tilt = { Key.T }, Home = { Key.SPACE }, NextRack = { Key.TAB },
  Actions = { Key.ONE, Key.TWO, Key.THREE, Key.FOUR },
}
local SPEEDS = { 1, 2, 3, 5, 10 }

local DEFAULTS = {
  keyMap = 1, keyBuild = 3,        -- index into MX.KEYCHOICES (M, B)
  mapTilt = 1, mapOverlay = 0, mapHideHud = true, moneyBox = true,
  mapNames = true, mapHealth = true, mapProblems = false, mapRoofs = true, mapEdge = true,
  snapGuides = true, paste3D = true, dozeConfirm = true, showLocked = true,
  panSpeed = 2, zoomSpeed = 2,
  uiSounds = true, uiBlur = true,
  blackBox = true, verbose = false,
  tipsShown = false,
  launcherSeen = "",                -- the launcher settings we last took over, see MX.LAUNCHER
}

-- logging and settings ----------------------------------------
local MX = { debugClicks = false }
-- keys the map and build keys can be (cfg.keyMap / cfg.keyBuild are an index into this)
MX.KEYCHOICES = { "M", "N", "B", "G", "H", "J", "K", "L", "U", "I", "O", "P", "F4",
  "A", "C", "D", "E", "F", "Q", "R", "S", "T", "V", "W", "X", "Y", "Z",
  "F1", "F2", "F3", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" }
-- logs: rzrlog.lua, the same file in all of rzr's mods. It writes session.log, errors.log, the crash recorder and the bug
-- report into out/. On top of that this mod keeps signatures.txt there: the game functions we call, to compare after a
-- game update
function MX.file(name, mode, text)
  local f = io.open(OUT .. name, mode)
  if f then f:write(text); f:close(); return true end
  return false
end
do
  -- 1.5.3 never noticed the way back to the main menu, so its "closed while playing" note can't be trusted: the first
  -- start of a newer version throws that note and the crash report made from it away
  local mark = io.open(OUT .. "rzrlog.txt", "r")
  local old = mark and mark:read("a") or ""
  if mark then mark:close() end
  if old:find("rzrlog=1.", 1, true) then
    MX.file("in_game.txt", "w", "no\n")
    pcall(os.remove, OUT .. "crash_latest.txt")
  end
  local ok, RL = pcall(require, "rzrlog")
  if not ok or type(RL) ~= "table" then ok, RL = pcall(dofile, DIR .. "Scripts/rzrlog.lua") end
  local made, l = false, RL
  if ok and type(RL) == "table" then
    made, l = pcall(RL.new, { id = MOD_NAME, title = TITLE, version = VERSION, dir = DIR:gsub("/$", ""), repo = "rzrMC/BuildModePlus",
      after = function(ms, fn) MX.later(ms, fn) end,
      toast = function(text) MX.notify(text) end,
      state = function() return MX.bbState and MX.bbState() or "starting" end,
      now = function() return MX.reportNow() end,
      desc = function(v) return MX.desc and MX.desc(v) end })
  end
  if made then MX.RL = l
  else  -- rzrlog.lua is missing or broken: the map still works, lines only go to the UE4SS console
    print("[" .. MOD_NAME .. "] no log files: rzrlog.lua is missing or broken, reinstall Build Mode+ (" .. tostring(l) .. ")\n")
    local none = function() end
    MX.RL = { missing = true, bb = none, crumb = none, flush = none, recorder = none, verbose = none, in_game = none,
      log = function(lv, _, text) if lv > 1 then print("[" .. MOD_NAME .. "] " .. tostring(text) .. "\n") end end }
  end
end
function MX.logAt(lv, s, cat)
  s = tostring(s)
  if not cat then
    cat = s:match("^(%a[%w_]*)[ :]")
    cat = cat and cat:lower() or "mod"
    if #cat > 10 then cat = "mod" end
  end
  MX.RL.log(lv, cat, s)
end
local function log(s, cat) MX.logAt(2, s, cat) end
function MX.warn(s, cat) MX.logAt(3, s, cat) end
function MX.err(s, cat) MX.logAt(4, s, cat) end
-- a line in the crash recorder
function MX.bb(...) MX.RL.bb(...) end
-- breadcrumb before anything risky, so after a crash we know what we were doing
function MX.crumb(what) MX.RL.crumb(what) end
-- xpcall with a traceback into the log
function MX.guard(name, fn, ...)
  local tb = (debug and debug.traceback) or function(m) return m end
  local ok, err = xpcall(fn, tb, ...)
  if not ok then MX.err((name or "?") .. ": " .. tostring(err), "guard") end
  return ok, err
end
local function safe(f) local ok, r = pcall(f); if ok then return r end; return nil end
local function valid(o) return o ~= nil and safe(function() return o:IsValid() end) == true end
-- key objects by address only. asking a dying object for its name can crash
local function okey(o)
  if o == nil then return nil end
  local ok, a = pcall(function() return o:GetAddress() end)
  if ok and type(a) == "number" then return string.format("%X", a) end
  return tostring(o)
end
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end; return v end
local mapOpenFlag = false

local cfg = {}
for k, v in pairs(DEFAULTS) do cfg[k] = v end
-- settings the ModRack launcher shows (listed in mod.json). it writes them to config.json, we keep config.txt.
-- both stay in step: a change in the launcher is taken over at the next start, a change on the map is written
-- back to config.json so the launcher shows it. only when the ModKit runs us, launcher installs live there
MX.LAUNCHER = {
  { "map_key", "keyMap", "key" }, { "build_key", "keyBuild", "key" },
  { "camera", "mapTilt", "pick", { "top_down", "angled" } }, { "hide_hud", "mapHideHud", "bool" },
  { "snap_guides", "snapGuides", "bool" }, { "paste_preview", "paste3D", "flag", { "3d", "outline" } },
  { "bulldozer", "dozeConfirm", "flag", { "click_twice", "instant" } }, { "money_box", "moneyBox", "bool" },
  { "pan_speed", "panSpeed", "pick", { "slow", "normal", "fast" } }, { "zoom_speed", "zoomSpeed", "pick", { "slow", "normal", "fast" } },
  { "locked_items", "showLocked", "flag", { "show", "hide" } }, { "crash_recorder", "blackBox", "bool" },
}
-- cfg value -> json value, and back (nil when the value makes no sense)
function MX.toLauncher(e, v)
  if e[3] == "key" then return MX.KEYCHOICES and MX.KEYCHOICES[v] or nil
  elseif e[3] == "pick" then return e[4][v]
  elseif e[3] == "flag" then return v and e[4][1] or e[4][2] end
  return v == true
end
function MX.fromLauncher(e, v)
  if e[3] == "key" then
    if type(v) ~= "string" or not MX.KEYCHOICES then return nil end
    for i, k in ipairs(MX.KEYCHOICES) do if k == v:upper() then return i end end
  elseif e[3] == "pick" then
    for i, o in ipairs(e[4]) do if o == v then return i end end
  elseif e[3] == "flag" then
    if v == e[4][1] then return true elseif v == e[4][2] then return false end
  elseif type(v) == "boolean" then return v end
  return nil
end
-- config.json is flat and small: "key": "text" / number / true / false
function MX.readLauncher(text)
  local out = {}
  text = text:gsub('"_kept"%s*:%s*%b{}', "")   -- our own copy of the files never counts as a setting
  for _, e in ipairs(MX.LAUNCHER) do
    local raw = text:match('"' .. e[1] .. '"%s*:%s*("[^"]*")') or text:match('"' .. e[1] .. '"%s*:%s*([%w%.%-]+)')
    if raw then
      if raw:sub(1, 1) == '"' then out[e[1]] = raw:sub(2, -2)
      elseif raw == "true" or raw == "false" then out[e[1]] = (raw == "true")
      else out[e[1]] = tonumber(raw) end
    end
  end
  return out
end
function MX.launcherPrint(t)
  local parts = {}
  for _, e in ipairs(MX.LAUNCHER) do if t[e[1]] ~= nil then parts[#parts + 1] = e[1] .. ":" .. tostring(t[e[1]]) end end
  return table.concat(parts, ",")
end
-- the launcher keeps only config.json when it updates a mod: the rest of the folder is replaced. so config.json also
-- carries a copy of our own files under "_kept" (the launcher leaves keys it doesn't know alone), and after an
-- update they're put back. without this every launcher update reset the map settings, recent items and favourites
MX.KEPT = { "config.txt", "recent.txt", "favourites.txt" }
function MX.jsonQuote(t)
  return '"' .. t:gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n"
    elseif c == "\r" then return "\\r" elseif c == "\t" then return "\\t" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end
-- the text of "key": "..." in json, unescaped; nil if it isn't there
function MX.jsonText(json, key)
  local i = json:find('"' .. key .. '"%s*:%s*"')
  if not i then return nil end
  i = json:find('"', json:find(":", i + #key + 2, true), true) + 1
  local out = {}
  while i <= #json do
    local c = json:sub(i, i)
    if c == '"' then return table.concat(out) end
    if c == "\\" then
      local n = json:sub(i + 1, i + 1)
      if n == "u" then out[#out + 1] = utf8.char(tonumber(json:sub(i + 2, i + 5), 16) or 63); i = i + 6
      else out[#out + 1] = ({ n = "\n", r = "\r", t = "\t", b = "\b", f = "\f" })[n] or n; i = i + 2 end
    else out[#out + 1] = c; i = i + 1 end
  end
  return nil
end
local function writeLauncher()
  local lines = {}
  for _, e in ipairs(MX.LAUNCHER) do
    local v = MX.toLauncher(e, cfg[e[2]])
    if v ~= nil then lines[#lines + 1] = '  "' .. e[1] .. '": ' .. (type(v) == "string" and ('"' .. v .. '"') or tostring(v)) end
  end
  local kept = {}
  for _, name in ipairs(MX.KEPT) do
    local f = io.open(DIR .. name, "r")
    if f then
      local t = f:read("a") or ""; f:close()
      kept[#kept + 1] = '    "' .. name:gsub("%.", "_") .. '": ' .. MX.jsonQuote(t)
    end
  end
  lines[#lines + 1] = '  "_kept": {\n' .. table.concat(kept, ",\n") .. "\n  }"
  local f = io.open(DIR .. "config.json", "w")
  if not f then return false end
  f:write("{\n", table.concat(lines, ",\n"), "\n}\n"); f:close()
  return true
end
-- called after any of our own files changed
function MX.keepFiles() if KIT then pcall(writeLauncher) end end
local function saveConfig()
  if KIT then
    local vals = {}
    for _, e in ipairs(MX.LAUNCHER) do vals[e[1]] = MX.toLauncher(e, cfg[e[2]]) end
    cfg.launcherSeen = MX.launcherPrint(vals)
  end
  local f = io.open(DIR .. "config.txt", "w")
  if not f then log("could not save config"); return end
  f:write("# Build Mode+ settings. Easier to change from the Settings tab on the map.\n")
  local keys = {}
  for k in pairs(cfg) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local v = cfg[k]
    f:write(k, "=", type(v) == "boolean" and (v and "true" or "false") or tostring(v), "\n")
  end
  f:close()
  MX.keepFiles()
end
local function loadConfig()
  local f = io.open(DIR .. "config.txt", "r")
  if not f then return end
  for line in f:lines() do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k and DEFAULTS[k] ~= nil then
      if type(DEFAULTS[k]) == "boolean" then cfg[k] = (v == "true")
      elseif type(DEFAULTS[k]) == "string" then cfg[k] = v
      else cfg[k] = tonumber(v) or DEFAULTS[k] end
    end
  end
  f:close()
  local function int(k, lo, hi) cfg[k] = clamp(math.floor(cfg[k]), lo, hi) end
  int("keyMap", 1, 38); int("keyBuild", 1, 38); int("mapTilt", 1, 2)
  int("panSpeed", 1, 3); int("zoomSpeed", 1, 3)
end
-- after a launcher update only config.json is left: put our files back from its copy
function MX.restoreKept()
  if not KIT then return end
  local f = io.open(DIR .. "config.txt", "r")
  if f then f:close(); return end
  local j = io.open(DIR .. "config.json", "r")
  if not j then return end
  local json = j:read("a") or ""; j:close()
  local back = {}
  for _, name in ipairs(MX.KEPT) do
    local t = MX.jsonText(json, name:gsub("%.", "_"))
    local w = t and io.open(DIR .. name, "w")
    if w then w:write(t); w:close(); back[#back + 1] = name end
  end
  if #back > 0 then log("brought back after an update: " .. table.concat(back, ", ")) end
end
pcall(MX.restoreKept)
loadConfig()
MX.RL.verbose(cfg.verbose == true)
-- take over what was changed in the launcher since we last looked
function MX.launcherSync()
  if not KIT then return end
  local f = io.open(DIR .. "config.json", "r")
  if not f then saveConfig(); return end              -- no file yet: write ours, so the launcher shows what's set
  local text = f:read("a") or ""; f:close()
  local got = MX.readLauncher(text)
  local fp = MX.launcherPrint(got)
  if fp == cfg.launcherSeen then return end
  local first, n, bad = cfg.launcherSeen == "", 0, {}
  local before = { keyMap = cfg.keyMap, keyBuild = cfg.keyBuild }
  for _, e in ipairs(MX.LAUNCHER) do
    if got[e[1]] ~= nil then
      local v = MX.fromLauncher(e, got[e[1]])
      if v == nil then bad[#bad + 1] = e[1] .. "=" .. tostring(got[e[1]])
      -- the first time, only what differs from the defaults: an untouched config.json shouldn't undo the map's settings
      elseif v ~= cfg[e[2]] and (not first or v ~= DEFAULTS[e[2]]) then cfg[e[2]] = v; n = n + 1 end
    end
  end
  -- the same key for both: keep the one that was there before
  if cfg.keyMap == cfg.keyBuild then
    if cfg.keyBuild ~= before.keyBuild then cfg.keyBuild = before.keyBuild else cfg.keyMap = before.keyMap end
    if cfg.keyMap == cfg.keyBuild then cfg.keyBuild = cfg.keyMap == 3 and 1 or 3 end
    bad[#bad + 1] = "the same key for map and build"
  end
  saveConfig()
  log("launcher settings: took over " .. n .. (#bad > 0 and ("; can't use " .. table.concat(bad, ", ")) or ""))
end
pcall(MX.launcherSync)

-- game helpers ------------------------------------------------
local function gameState()
  local g = safe(function() return FindFirstOf("DCTGameState") end)
  if valid(g) then return g end
end
local function localController()
  local all = safe(function() return FindAllOf("DCTPlayerController") end) or {}
  for _, p in ipairs(all) do
    if valid(p) and safe(function() return p:IsLocalController() end) then return p end
  end
  for _, p in ipairs(all) do if valid(p) then return p end end
end
local function call(o, fn, ...) local a = { ... }; return safe(function() return o[fn](o, table.unpack(a)) end) end
local function isHost(g)
  g = g or gameState()
  return g ~= nil and safe(function() return g:HasAuthority() end) ~= false
end
local function comp(g, name) local c = safe(function() return g[name] end); if valid(c) then return c end end
-- arrays come back as TArray or as plain tables depending on the call
local function eachStruct(arr, fn)
  local n = 0
  if arr == nil then return 0 end
  if type(arr) == "table" and type(rawget(arr, "ForEach")) ~= "function" then
    for i, v in ipairs(arr) do n = n + 1; pcall(fn, v, i) end
    return n
  end
  pcall(function() arr:ForEach(function(i, e) n = n + 1; fn(e:get(), i) end) end)
  return n
end
-- all timers run on the game thread
local function later(ms, fn)
  local function run() MX.guard("timer", fn) end
  if ExecuteInGameThreadWithDelay then ExecuteInGameThreadWithDelay(ms, run)
  else ExecuteWithDelay(ms, function() ExecuteInGameThread(run) end) end
end
MX.later = later
local function allOf(cls)
  -- use the build registry, not FindAllOf. FindAllOf also hands back actors that are
  -- being destroyed and touching those crashes
  if (cls == "DCTServerRack" or cls == "DCTUtilityActor" or cls == "DCTHardwareModule") and MX.liveOf then
    local okL, live = pcall(MX.liveOf, cls)
    if okL and live then return live end
  end
  local t = safe(function() return FindAllOf(cls) end) or {}; local r = {}
  local actor = cls == "DCTServerRack" or cls == "DCTUtilityActor"
  for _, o in ipairs(t) do
    if valid(o) then
      -- sold stuff hangs around hidden for a bit, skip it
      local gone = actor and (safe(function() return o:IsActorBeingDestroyed() end) == true or safe(function() return o:IsHidden() end) == true)
      if not gone then r[#r + 1] = o end
    end
  end
  return r end

local ICON = FName("None")
local function toast(text, state, kind, value, icon)
  local p = localController()
  if not p then return end
  local ok, err = pcall(function() p:ClientShowToast(state or 6, icon and FName(icon) or ICON, FText(text), kind or 0, value or 0.0) end)
  if not ok then MX.warn("toast failed: " .. tostring(err)) end
end
local function hostOnly()
  if isHost() then return true end
  toast("Only the host can do that in co-op", 2)
  return false
end

local function compact(n)
  local a = math.abs(n)
  if a >= 1e12 then return string.format("%.2fT", n / 1e12)
  elseif a >= 1e9 then return string.format("%.2fB", n / 1e9)
  elseif a >= 1e6 then return string.format("%.2fM", n / 1e6)
  elseif a >= 1e4 then return string.format("%.1fK", n / 1e3) end
  return string.format("%d", math.floor(n + 0.5))
end
local function money(n) return (n < 0 and "−$" or "$") .. compact(math.abs(n)) end

-- game speed (the Time buttons in View)
local speedIdx = 1
local function applySpeed(x, announce)
  local g = gameState()
  if not g then return false end
  if not isHost(g) then toast("Only the host can change game speed", 2); return false end
  local ws = safe(function() return FindFirstOf("WorldSettings") end)
  local statics = safe(function() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end)
  local ok = valid(statics) and valid(ws) and pcall(function() statics:SetGlobalTimeDilation(ws, x) end)
  if not ok and valid(ws) then ok = pcall(function() ws.TimeDilation = x end) end
  log("speed -> " .. tostring(x) .. " ok=" .. tostring(ok))
  if announce and ok then
    local who = (safe(function() return #g.PlayerArray end) or 1) > 1 and " for everyone" or ""
    if x == 1 then toast("Game speed back to normal" .. who, 1) else toast("Game speed " .. x .. "×" .. who, 8) end
  end
  return ok
end
local function changeSpeed(step)
  local n = clamp(speedIdx + step, 1, #SPEEDS)
  if n == speedIdx then return end
  if applySpeed(SPEEDS[n], true) then speedIdx = n end
end
local function isPaused() local g = gameState(); return g ~= nil and call(g, "IsTimeStopped") == true end
local function setPaused(on)
  local pc = localController(); if not pc then return end
  local ok = pcall(function() pc:ServerSetTimeStopped(on) end)
  log("time stop -> " .. tostring(on) .. " ok=" .. tostring(ok))
end

-- racks can only be switched from up close, so fake the reach for one call
function MX.farReach(fn)
  local saved = {}
  for _, e in ipairs({ { "/Script/AITycoon.Default__DCTBuildActionSettings", "LookReach" },
      { "/Script/AITycoon.Default__DCTBreakdownSettings", "ServiceReach" } }) do
    local o = safe(function() return StaticFindObject(e[1]) end)
    if valid(o) then
      local v = safe(function() return o[e[2]] end)
      if type(v) == "number" then saved[#saved + 1] = { o, e[2], v }; pcall(function() o[e[2]] = 10000000 end) end
    end
  end
  local ok, r = pcall(fn)
  for _, sv in ipairs(saved) do pcall(function() sv[1][sv[2]] = sv[3] end) end
  return ok, r
end

-- ui ----------------------------------------------------------
local S = {
  text = { R = 0.92, G = 0.95, B = 0.99, A = 1 }, sub = { R = 0.62, G = 0.69, B = 0.80, A = 1 },
  muted = { R = 0.42, G = 0.48, B = 0.58, A = 1 }, accent = { R = 0.27, G = 0.56, B = 1.0, A = 1 },
  ok = { R = 0.30, G = 0.85, B = 0.52, A = 1 }, warn = { R = 1.0, G = 0.72, B = 0.25, A = 1 },
  bad = { R = 1.0, G = 0.36, B = 0.36, A = 1 }, money = { R = 0.45, G = 0.90, B = 0.55, A = 1 },
  tokens = { R = 0.55, G = 0.70, B = 1.0, A = 1 }, xp = { R = 0.85, G = 0.65, B = 1.0, A = 1 },
  panel = { R = 0.035, G = 0.06, B = 0.11, A = 0.94 }, outline = { R = 1, G = 1, B = 1, A = 0.08 },
  radius = 10, font = nil, loaded = false,
}
local function copyColor(c) return { R = c.R, G = c.G, B = c.B, A = c.A } end
local function alpha(c, a) return { R = c.R, G = c.G, B = c.B, A = a } end
local function loadStyle()
  if S.loaded then return end
  local st = safe(function() return FindFirstOf("DCTUIStyle") end)
  if not valid(st) then log("style: DCTUIStyle not found, using built-in colors"); return end
  local map = { text = "Text", sub = "TextSubtle", muted = "TextMuted", accent = "Accent", ok = "Success",
    warn = "Warning", bad = "Danger", money = "Money", tokens = "Tokens", xp = "XP" }
  local got = 0
  for k, f in pairs(map) do
    local c = safe(function() return copyColor(st[f]) end)
    if c and c.A then S[k] = c; got = got + 1 end
  end
  S.radius = safe(function() return st.CornerRadius end) or S.radius
  local panels = {}
  safe(function()
    st.Panels:ForEach(function(k, v)
      local pc = v:get()
      panels[k:get()] = { copyColor(pc.Fill), copyColor(pc.Outline) }
    end)
  end)
  local pick = panels[0] or panels[8]
  if pick then S.panel, S.outline = pick[1], pick[2] end
  S.inset = panels[2] and panels[2][1] or nil
  local font = safe(function() return st.UIFont end)
  if valid(font) then S.font = font end
  S.loaded = true
  log(string.format("style: %d colors from game, radius %.1f, font %s", got, S.radius,
    valid(S.font) and S.font:GetFullName() or "default"))
end

-- widget helpers
local classCache, nameN = {}, 0
local function umg(n)
  if not valid(classCache[n]) then classCache[n] = StaticFindObject("/Script/UMG." .. n) end
  return classCache[n]
end
local function make(tree, n)
  nameN = nameN + 1
  local ok, o = pcall(function() return StaticConstructObject(umg(n), tree, FName(MOD_NAME .. "_" .. n .. "_" .. nameN)) end)
  if ok and valid(o) then return o end
  ok, o = pcall(function() return StaticConstructObject(umg(n), tree) end)
  if ok and valid(o) then return o end
  error("could not create " .. n)
end
local function slateColor(c, a) return { SpecifiedColor = alpha(c, a or c.A), ColorUseRule = 0 } end
local function margin(l, t, r, b) return { Left = l, Top = t or l, Right = r or l, Bottom = b or t or l } end

local brushLogged = false
local function panelBox(tree, fill, pad, radius, outline)
  local b = make(tree, "Border")
  local ok, err = pcall(function()
    local br = b.Background
    br.DrawAs = 4
    local o = br.OutlineSettings
    o.CornerRadii.X, o.CornerRadii.Y, o.CornerRadii.Z, o.CornerRadii.W = radius, radius, radius, radius
    o.RoundingType = 0
    if outline then o.Width = 1; o.Color = slateColor(outline) else o.Width = 0 end
    b:SetBrush(br)
  end)
  if not ok and not brushLogged then brushLogged = true; log("rounded corners: " .. tostring(err)) end
  b:SetBrushColor(fill)
  b:SetPadding(pad)
  return b
end
local function vcenter(slot) pcall(function() slot:SetVerticalAlignment(2) end) end

local ROOT_CLASSES = {
  "/Script/BaquSteamMPRuntime.BaquWidgetBase",
  "/Game/DCT/UI/WBP_DCT_Cursor.WBP_DCT_Cursor_C",
  "/Script/UMG.UserWidget",
}
local rootClassUsed = nil
local function createRoot(z)
  local pc = localController()
  if not pc then return nil end
  local wbl = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
  local order = rootClassUsed and { rootClassUsed } or ROOT_CLASSES
  for _, path in ipairs(order) do
    local c = safe(function() return StaticFindObject(path) end)
    if valid(c) then
      local ok, w = pcall(function() return wbl:Create(pc, c, pc) end)
      if ok and valid(w) then
        local tree = safe(function() return w.WidgetTree end)
        if not valid(tree) then
          tree = StaticConstructObject(StaticFindObject("/Script/UMG.WidgetTree"), w)
          w.WidgetTree = tree
        end
        local canvas = make(tree, "CanvasPanel")
        tree.RootWidget = canvas
        w:SetVisibility(3)
        w:AddToViewport(z)
        if not rootClassUsed then log("ui root: " .. path) end
        -- written down so a mod reload can clean it up
        local full = safe(function() return w:GetFullName() end)
        local nm = full and full:match("^%S+%s+(.+)$")
        if nm then
          local fh = io.open(OUT .. "panels.txt", "a")
          if fh then fh:write(nm, "\n"); fh:close() end
        end
        rootClassUsed = path
        return { root = w, tree = tree, canvas = canvas }
      else
        log("ui root " .. path .. " failed: " .. tostring(w))
      end
    end
  end
  log("ui: no usable root widget class")
end

local savedHudVis = nil
local function applyHideGameHud()
  local w = safe(function() return FindFirstOf("DCTHUDWidget") end)
  if not valid(w) then return end
  if mapOpenFlag and cfg.mapHideHud ~= false then
    if savedHudVis == nil then savedHudVis = safe(function() return w:GetVisibility() end) or 4 end
    if safe(function() return w:GetVisibility() end) ~= 1 then pcall(function() w:SetVisibility(1) end) end
  elseif savedHudVis ~= nil then
    pcall(function() w:SetVisibility(savedHudVis) end)
    savedHudVis = nil
  end
end

-- mouse
local WLL_
local function wll() if not valid(WLL_) then WLL_ = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary") end; return WLL_ end
local function v2(v) if v == nil then return nil end; return { X = v.X, Y = v.Y } end
local function setCursor(on)
  local pc = localController(); if not pc then return end
  pcall(function() pc.bShowMouseCursor = on end)
end

-- can't ask the engine where a widget ended up on screen, so everything clickable
-- goes at a known position and clicks get hit-tested against that
local function worldOf() local pc = localController(); return pc and safe(function() return pc:GetWorld() end) end
local function mouseCanvas(world)
  return safe(function() return v2(wll():GetMousePositionOnViewport(world or worldOf())) end)
end
local function inRect(m, r) return m ~= nil and m.X ~= nil and m.X >= r[1] and m.Y >= r[2] and m.X <= r[1] + r[3] and m.Y <= r[2] + r[4] end
local function place(ui, w, x, y, wd, ht)
  local slot = ui.canvas:AddChildToCanvas(w)
  pcall(function() slot:SetAutoSize(false); slot:SetPosition({ X = x, Y = y }); slot:SetSize({ X = wd, Y = ht }) end)
  return w
end

-- ui kit ------------------------------------------------------
-- colors, radius and fonts come from the game's DCTUIStyle asset so our panels match its menus
local K = { ctl = {}, anims = {}, snd = {}, sndAt = {}, ready = false, tried = -100 }
MX.K = K

local function cc(c) if c and c.A then return { R = c.R, G = c.G, B = c.B, A = c.A } end end
local function mix(a, b, t) return { R = a.R + (b.R - a.R) * t, G = a.G + (b.G - a.G) * t, B = a.B + (b.B - a.B) * t, A = a.A + (b.A - a.A) * t } end
local function same(a, b) return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) + math.abs(a.A - b.A) < 0.004 end
K.mix = mix

-- sizes (fallbacks until the style asset loads)
K.t = {
  radius = 10, small = 6, chip = 12, controlS = 28, control = 36, controlL = 44, header = 56, row = 40, rowS = 32,
  chipH = 22, badgeH = 18, keyH = 22, iconBadge = 28, tileS = 28, tileM = 36, tileL = 48,
  xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32, cardPad = 16, gap = 8, margin = 24, sidePanel = 460,
  title = 20, heading = 16, subheading = 14, body = 13, smallT = 12, caption = 10, number = 15, valueM = 18, micro = 9,
  capSpacing = 80, toggleW = 36, toggleH = 20, blur = 0, textScale = 1,
}
K.panels, K.buttons, K.faces = {}, {}, {}

local TOK = {
  radius = "CornerRadius", small = "SmallCornerRadius", chip = "ChipRadius", controlS = "ControlHeightSmall",
  control = "ControlHeight", controlL = "ControlHeightLarge", header = "HeaderHeight", row = "RowHeight", rowS = "RowHeightS",
  chipH = "ChipHeight", badgeH = "BadgeHeight", keyH = "KeyCapHeight", iconBadge = "IconBadgeSize",
  tileS = "IconTileSmall", tileM = "IconTileMedium", tileL = "IconTileLarge",
  xs = "SpaceXS", s = "Spaces", m = "SpaceM", l = "SpaceL", xl = "SpaceXL", xxl = "SpaceXXL", cardPad = "CardPadding",
  gap = "Gap", margin = "ScreenMargin", sidePanel = "SidePanelWidth",
  title = "TitleSize", heading = "HeadingSize", subheading = "SubheadingSize", body = "BodySize", smallT = "SmallSize",
  caption = "CaptionSize", number = "NumberSize", valueM = "ValueMSize", micro = "MicroSize",
  capSpacing = "CaptionLetterSpacing", blur = "BackdropBlur", textScale = "TextScale",
}

function K.style() return safe(function() local s = FindFirstOf("DCTUIStyle"); if valid(s) then return s end end) end

function K.setup()
  if K.ready then return true end
  if os.clock() - K.tried < 5 then return false end
  K.tried = os.clock()
  local st = K.style()
  if not st then return false end
  for k, f in pairs(TOK) do
    local v = safe(function() return st[f] end)
    if type(v) == "number" and v == v and v > 0 and v < 5000 then K.t[k] = v end
  end
  local tw = safe(function() local v = st.ToggleSize.X; if type(v) == "number" then return v end end)
  local th = safe(function() local v = st.ToggleSize.Y; if type(v) == "number" then return v end end)
  if tw and th and tw > 0 and th > 0 then K.t.toggleW, K.t.toggleH = tw, th end
  for _, f in ipairs({ "AccentBright", "TextOnBright", "Backdrop", "FocusOutline", "InputFill", "InputOutline", "InputSelection" }) do
    local c = safe(function() return cc(st[f]) end)
    if c then K[f] = c end
  end
  safe(function() st.Panels:ForEach(function(k, v)
    local p = v:get()
    K.panels[k:get()] = { fill = cc(p.Fill), outline = cc(p.Outline), width = p.OutlineWidth or 1 }
  end) end)
  safe(function() st.Buttons:ForEach(function(k, v)
    local b = v:get()
    K.buttons[k:get()] = { fill = cc(b.Fill), hov = cc(b.FillHovered), press = cc(b.FillPressed),
      ol = cc(b.Outline), olh = cc(b.OutlineHovered), text = cc(b.Text) }
  end) end)
  safe(function()
    st.UIFont.CompositeFont.DefaultTypeface.Fonts:ForEach(function(_, e)
      local n = safe(function() return e:get().Name:ToString() end)
      if n then K.faces[#K.faces + 1] = n end
    end)
  end)
  -- concept looks (icon + color per idea, like Money or Power)
  K.concepts = {}
  safe(function() st.Concepts:ForEach(function(k, v)
    local c = v:get()
    local col = cc(c.Color)
    if col and (col.A or 0) < 0.05 then col = nil end
    K.concepts[k:get():ToString():lower()] = { icon = safe(function() return c.Icon:ToString() end), color = col }
  end) end)
  -- icons the game shows next to build categories
  K.catIcons = {}
  safe(function() st.CategoryIcons:ForEach(function(k, v)
    local n, ic = safe(function() return k:get():ToString() end), safe(function() return v:get():ToString() end)
    if n and ic then K.catIcons[n:lower()] = ic end
  end) end)
  -- pictures the game uses for buildables
  K.images = {}
  local nImg = 0
  safe(function() st.BuildableImages:ForEach(function(k, v)
    local tex = v:get()
    local key = safe(function() return k:get():ToString() end)
    if key and valid(tex) then K.images[key:lower()] = tex; nImg = nImg + 1; if nImg <= 3 then log("ui image key: " .. key) end end
  end) end)
  K.ready = true
  local np, nb = 0, 0
  for _ in pairs(K.panels) do np = np + 1 end
  for _ in pairs(K.buttons) do nb = nb + 1 end
  log(string.format("ui kit: %d panel looks, %d button looks, %d fonts (%s), %d pictures, radius %.0f, control %.0f, body %.0f, blur %.1f",
    np, nb, #K.faces, table.concat(K.faces, ","), nImg, K.t.radius, K.t.control, K.t.body, K.t.blur))
  return true
end

-- panel kinds: Window 0, Card 1, Inset 2, Highlight 3, Gold 4, Lab 5, Success 6, Bar 7, Hud 8
K.WINDOW, K.CARD, K.INSET, K.HIGHLIGHT, K.GOLD, K.LAB, K.SUCCESS, K.BAR, K.HUD = 0, 1, 2, 3, 4, 5, 6, 7, 8
-- button kinds: Primary 0, Secondary 1, Tab 2, Lab 3, Success 4, Danger 5, Ghost 6, Segment 7
K.PRIMARY, K.SECONDARY, K.TAB, K.LABB, K.SUCCESSB, K.DANGER, K.GHOST, K.SEGMENT = 0, 1, 2, 3, 4, 5, 6, 7

function K.panelLook(kind)
  local p = K.panels[kind]
  if p and p.fill then return p end
  local base = alpha(S.panel, math.max(S.panel.A or 1, 0.94))
  if kind == K.INSET then return { fill = S.inset and alpha(S.inset, 0.9) or alpha(S.text, 0.05), outline = alpha(S.text, 0.06), width = 1 } end
  if kind == K.CARD then return { fill = mix(base, alpha(S.text, 1), 0.04), outline = S.outline, width = 1 } end
  if kind == K.HIGHLIGHT then return { fill = alpha(S.accent, 0.18), outline = alpha(S.accent, 0.55), width = 1 } end
  if kind == K.SUCCESS then return { fill = alpha(S.ok, 0.16), outline = alpha(S.ok, 0.5), width = 1 } end
  if kind == K.GOLD then return { fill = alpha(S.warn, 0.16), outline = alpha(S.warn, 0.5), width = 1 } end
  return { fill = base, outline = S.outline, width = 1 }
end

function K.buttonLook(kind)
  local b = K.buttons[kind]
  if b and b.fill then
    b.hov = b.hov or b.fill; b.press = b.press or b.hov; b.text = b.text or S.text
    return b
  end
  if kind == K.PRIMARY then
    return { fill = alpha(S.accent, 0.95), hov = mix(alpha(S.accent, 1), S.text, 0.12),
        press = mix(alpha(S.accent, 1), { R = 0, G = 0, B = 0, A = 1 }, 0.15), text = K.TextOnBright or S.text }
  elseif kind == K.DANGER then
    return { fill = alpha(S.bad, 0.9), hov = alpha(S.bad, 1), press = mix(alpha(S.bad, 1), { R = 0, G = 0, B = 0, A = 1 }, 0.2), text = S.text }
  elseif kind == K.SUCCESSB then
    return { fill = alpha(S.ok, 0.85), hov = alpha(S.ok, 1), press = mix(alpha(S.ok, 1), { R = 0, G = 0, B = 0, A = 1 }, 0.2), text = S.text }
  elseif kind == K.GHOST then
    return { fill = alpha(S.text, 0), hov = alpha(S.text, 0.08), press = alpha(S.text, 0.14), text = S.sub }
  end
  return { fill = alpha(S.text, 0.07), hov = alpha(S.text, 0.13), press = alpha(S.text, 0.18), ol = alpha(S.text, 0.06), olh = alpha(S.text, 0.14),
      text = S.text }
end

-- fonts: the game's composite font has named faces ("Regular", "SemiBold", ...)
local FACE_ORDER = { Bold = { "Bold", "Black", "Heavy", "SemiBold", "Medium" }, SemiBold = { "SemiBold", "Semibold", "Medium", "Bold" },
  Medium = { "Medium", "SemiBold", "Regular" }, Regular = { "Regular", "Default", "Book" } }
function K.face(w)
  w = w or "Regular"
  if #K.faces == 0 then return w ~= "Regular" and w or nil end
  for _, cand in ipairs(FACE_ORDER[w] or { w }) do
    for _, f in ipairs(K.faces) do if f:lower() == cand:lower() then return f end end
  end
  return nil
end

function K.text(ui, str, o)
  o = o or {}
  local size = o.size or K.t.body
  local t = make(ui.tree, "TextBlock")
  pcall(function()
    local f = t.Font
    if o.icon then
      if valid(MX.iconFont) then f.FontObject = MX.iconFont end
    else
      if valid(S.font) then f.FontObject = S.font end
      local face = K.face(o.weight)
      if face then f.TypefaceFontName = FName(face) end
      if o.caps then f.LetterSpacing = math.floor(K.t.capSpacing) end
    end
    f.Size = math.floor(size + 0.5)
    t:SetFont(f)
  end)
  if o.caps then str = string.upper(str) end
  t:SetText(FText(str))
  t:SetColorAndOpacity(slateColor(o.color or S.text))
  if o.align then pcall(function() t:SetJustification(o.align) end) end
  if o.wrap then pcall(function() t:SetAutoWrapText(true) end) end
  if o.shadow ~= false and not o.noShadow then
    pcall(function() t:SetShadowOffset({ X = 0, Y = 1 }); t:SetShadowColorAndOpacity({ R = 0, G = 0, B = 0, A = 0.35 }) end)
  end
  pcall(function() t:SetVisibility(3) end)
  if o.x then
    -- vertically center inside the given box
    local lh = math.floor(size * 1.62 + 0.5)
    local h = o.h or lh
    local y = o.wrap and o.y or (o.y + (h - lh) / 2)
    place(ui, t, o.x, y, o.w or 400, o.wrap and h or lh)
  end
  if o.group then o.group[#o.group + 1] = t end
  return t
end
function K.estimate(str, size, caps) return #str * (size or K.t.body) * (caps and 0.88 or 0.73) + (caps and #str * K.t.capSpacing / 1000 * size or 0) end
-- measure text by laying it out off screen (estimates were always a bit off)
K.wcache = {}
function K.width(str, size, caps)
  size = size or K.t.body
  local key = (caps and "C" or "N") .. math.floor(size + 0.5) .. "|" .. str
  local c = K.wcache[key]
  if c then return c end
  if K.measureFailed then return K.estimate(str, size, caps) end
  if not (K.mui and valid(K.mui.root)) then
    K.mui = createRoot(0)
    if not K.mui then K.measureFailed = true; return K.estimate(str, size, caps) end
    pcall(function() K.mui.root:SetRenderOpacity(0) end)
  end
  local w = nil
  local ok = pcall(function()
    local t = K.text(K.mui, str, { size = size, weight = "SemiBold", caps = caps, noShadow = true })
    local slot = K.mui.canvas:AddChildToCanvas(t)
    slot:SetAutoSize(true)
    slot:SetPosition({ X = -20000, Y = -20000 })
    t:ForceLayoutPrepass()
    local d = t:GetDesiredSize()
    w = d and d.X
    t:RemoveFromParent()
  end)
  if not ok or type(w) ~= "number" or w <= 0 then
    K.measureMiss = (K.measureMiss or 0) + 1
    if K.measureMiss > 5 then K.measureFailed = true; log("ui kit: text measuring unavailable, estimating widths") end
    return K.estimate(str, size, caps)
  end
  if not K.measureLogged then
    K.measureLogged = true
    log(string.format("ui kit: measured \"%s\" at %d = %.1f (estimate %.1f)", str, size, w, K.estimate(str, size, caps)))
  end
  w = w + 2
  K.wcache[key] = w
  return w
end

-- rounded box with the game's outline
function K.box(ui, fill, outline, width, radius, x, y, w, h, group)
  local b = make(ui.tree, "Border")
  pcall(function()
    local br = b.Background
    br.DrawAs = 4
    local o = br.OutlineSettings
    o.CornerRadii.X, o.CornerRadii.Y, o.CornerRadii.Z, o.CornerRadii.W = radius, radius, radius, radius
    o.RoundingType = 0
    if outline and (width or 1) > 0 then o.Width = width or 1; o.Color = slateColor(outline) else o.Width = 0 end
    b:SetBrush(br)
  end)
  b:SetBrushColor(fill)
  pcall(function() b:SetPadding(margin(0)) end)
  pcall(function() b:SetVisibility(3) end)
  place(ui, b, x, y, w, h)
  if group then group[#group + 1] = b end
  return b
end
function K.setOutline(b, outline, width)
  pcall(function()
    local br = b.Background
    local o = br.OutlineSettings
    if outline and (width or 1) > 0 then o.Width = width or 1; o.Color = slateColor(outline) else o.Width = 0 end
    b:SetBrush(br)
  end)
end

-- soft drop shadow under floating panels
function K.shadow(ui, x, y, w, h, radius, group, strength)
  strength = strength or 1
  K.box(ui, { R = 0, G = 0, B = 0, A = 0.10 * strength }, nil, 0, radius + 8, x - 6, y + 2, w + 12, h + 12, group)
  K.box(ui, { R = 0, G = 0, B = 0, A = 0.16 * strength }, nil, 0, radius + 3, x - 2, y + 2, w + 4, h + 5, group)
end

-- the game blurs what's behind its menus
function K.blur(ui, x, y, w, h, radius, group)
  if (cfg.uiBlur == false) then return end
  local strength = K.t.blur
  if not strength or strength <= 0 then strength = 12 end
  local ok, bw = pcall(function() return make(ui.tree, "BackgroundBlur") end)
  if not ok or not valid(bw) then return end
  pcall(function() bw:SetBlurStrength(strength) end)
  pcall(function() bw:SetCornerRadius({ X = radius, Y = radius, Z = radius, W = radius }) end)
  pcall(function() bw.bApplyAlphaToBlur = true end)
  pcall(function() bw:SetVisibility(3) end)
  place(ui, bw, x, y, w, h)
  if group then group[#group + 1] = bw end
  return bw
end

-- a floating panel: shadow, blur, fill, outline
function K.panel(ui, kind, x, y, w, h, o)
  o = o or {}
  local look = K.panelLook(kind)
  local r = o.radius or K.t.radius
  if o.shadow ~= false then K.shadow(ui, x, y, w, h, r, o.group, o.shadowStrength) end
  if o.blur ~= false and (kind == K.WINDOW or kind == K.BAR or kind == K.HUD or o.blur) then K.blur(ui, x, y, w, h, r, o.group) end
  local fill = o.fill or look.fill
  if o.alpha then fill = alpha(fill, (fill.A or 1) * o.alpha) end
  return K.box(ui, fill, o.outline or look.outline, o.outlineWidth or look.width or 1, r, x, y, w, h, o.group)
end

function K.divider(ui, x, y, w, group)
  return K.box(ui, alpha(S.text, 0.07), nil, 0, 0, x, y, w, 1, group)
end

-- buttons and other live controls
-- tag: which layer owns it ("menu", "bar", "pie", ...); cleared when that layer is rebuilt
function K.control(c)
  c.cur = c.cur or c.base
  K.ctl[#K.ctl + 1] = c
  return c
end
function K.clear(tag)
  local keep = {}
  for _, c in ipairs(K.ctl) do if c.tag ~= tag then keep[#keep + 1] = c end end
  K.ctl = keep
  local ka = {}
  for _, a in ipairs(K.anims) do if a.tag ~= tag then ka[#ka + 1] = a end end
  K.anims = ka
end

-- button: o = { tag, group, x, y, w, h, text, kind, icon, size, selected, fn, hits, weight, align, textColor, disabled, tip }
function K.button(ui, o)
  local look = K.buttonLook(o.kind or K.SECONDARY)
  local sel = o.selected
  local sl = sel and K.buttonLook(o.selKind or K.PRIMARY) or nil
  local base = o.fill or (sel and sl.fill or look.fill)
  local hov = sel and sl.hov or look.hov
  local press = sel and sl.press or look.press
  if o.disabled then base = alpha(base, (base.A or 1) * 0.45); hov, press = base, base end
  local r = o.radius or (o.h <= K.t.chipH + 4 and math.min(K.t.chip, o.h / 2) or K.t.small)
  local ol = sel and (sl.ol or nil) or look.ol
  local b = K.box(ui, base, ol, ol and 1 or 0, r, o.x, o.y, o.w, o.h, o.group)
  local size = o.size or K.t.body
  local tcol = o.textColor or (sel and (sl.text or K.TextOnBright or S.text)) or look.text or S.text
  if o.disabled then tcol = S.muted end
  local glyph = o.icon and MX.glyph(table.unpack(type(o.icon) == "table" and o.icon or { o.icon })) or nil
  local tw = o.text and o.text ~= "" and K.width(o.text, size) or 0
  local iw = glyph and math.floor(size * 1.35) or 0
  local gap = (glyph and tw > 0) and 7 or 0
  local total = iw + gap + tw
  local cx
  if o.align == 0 then cx = o.x + (o.pad or 12) else cx = o.x + (o.w - total) / 2 end
  local it, tt
  if glyph then
    it = K.text(ui, glyph, { icon = true, size = math.floor(size * 1.25), color = tcol, x = cx, y = o.y, w = iw + 4, h = o.h, group = o.group,
        noShadow = true })
  end
  if tw > 0 then
    tt = K.text(ui, o.text, { size = size, color = tcol, weight = o.weight or "SemiBold", x = cx + iw + gap, y = o.y, w = tw + 24, h = o.h, group = o.group })
  end
  local rect = o.rect or { o.x, o.y, o.w, o.h }
  local c = K.control({ tag = o.tag, b = b, t = tt, i = it, base = base, hov = hov, press = press, rect = rect,
    ol = ol, olh = sel and (sl.olh or sl.ol) or look.olh, lift = o.lift, liftWidgets = o.liftWidgets, disabled = o.disabled, tip = o.tip })
  if o.fn and o.hits then
    o.hits[#o.hits + 1] = { rect = rect, fn = function(...)
      if o.disabled then K.sound("ErrorSound"); return end
      c.flash = 0.12
      K.sound(o.sound or "ClickSound")
      return o.fn(...)
    end, pie = o.pie, card = o.card }
  end
  return c
end

-- hover surface for rows and cards
function K.surface(ui, o)
  local look = K.panelLook(o.kind or K.CARD)
  local base = o.fill or look.fill
  local b = K.box(ui, base, o.outline or look.outline, o.outline ~= false and (look.width or 1) or 0, o.radius or K.t.small, o.x, o.y, o.w, o.h, o.group)
  local hov = o.hov or mix(base, alpha(S.text, 1), 0.06)
  local c = K.control({ tag = o.tag, b = b, base = base, hov = hov, press = o.press or mix(base, alpha(S.text, 1), 0.1), rect = o.rect
      or { o.x, o.y, o.w, o.h },
    ol = o.outline or look.outline, olh = o.olh, lift = o.lift, widgets = {}, tip = o.tip })
  if o.fn and o.hits then
    o.hits[#o.hits + 1] = { rect = c.rect, fn = function(...) c.flash = 0.12; K.sound(o.sound or "ClickSound"); return o.fn(...) end, card = o.card }
  end
  return c
end

-- key cap, same as the game's
function K.keycap(ui, key, x, y, group, h)
  h = h or K.t.keyH
  local size = math.max(9, math.floor(h * 0.5))
  local w = math.max(h, K.width(key, size) + 12)
  K.box(ui, alpha(S.text, 0.10), alpha(S.text, 0.16), 1, math.min(5, K.t.small), x, y, w, h, group)
  K.box(ui, alpha(S.text, 0.10), nil, 0, 1, x + 3, y + h - 2, w - 6, 1, group)
  K.text(ui, key, { size = size, weight = "SemiBold", color = S.text, x = x, y = y - 1, w = w, h = h, align = 1, group = group })
  return w
end
-- row of [key] label hints; returns width
function K.hintsWidth(list, size)
  size = size or K.t.smallT
  local w = 0
  for i, h in ipairs(list) do
    for _, k in ipairs(type(h[1]) == "table" and h[1] or { h[1] }) do w = w + math.max(K.t.keyH,
        K.width(k, math.max(9, math.floor(K.t.keyH * 0.5))) + 12) + 3 end
    w = w + 4 + K.width(h[2], size) + (i < #list and 16 or 0)
  end
  return w
end
function K.hints(ui, list, x, y, group, size)
  size = size or K.t.smallT
  local cx = x
  for _, h in ipairs(list) do
    for _, k in ipairs(type(h[1]) == "table" and h[1] or { h[1] }) do cx = cx + K.keycap(ui, k, cx, y, group) + 3 end
    cx = cx + 4
    local tw = K.width(h[2], size)
    K.text(ui, h[2], { size = size, color = S.sub, x = cx, y = y, w = tw + 20, h = K.t.keyH, group = group })
    cx = cx + tw + 16
  end
  return cx - x - 16
end

-- small rounded label chip
function K.chip(ui, text, x, y, color, group, o)
  o = o or {}
  local size = o.size or K.t.caption + 1
  local h = o.h or K.t.chipH
  local w = K.width(text, size, o.caps) + 18 + (o.dot and 12 or 0)
  K.box(ui, alpha(color, 0.16), alpha(color, 0.35), 1, math.min(K.t.chip, h / 2), x, y, w, h, group)
  local tx = x + 9
  if o.dot then K.box(ui, alpha(color, 1), nil, 0, 3, x + 9, y + h / 2 - 3, 6, 6, group); tx = tx + 12 end
  local t = K.text(ui, text, { size = size, weight = "SemiBold", color = mix(color, S.text, 0.35), caps = o.caps, x = tx, y = y, w = w, h = h, group = group })
  return w, t
end

-- toggle switch like the game's
function K.toggle(ui, on, x, y, group, tag)
  local w, h = K.t.toggleW, K.t.toggleH
  local track = K.box(ui, on and alpha(S.accent, 1) or alpha(S.text, 0.14), nil, 0, h / 2, x, y, w, h, group)
  local kn = h - 6
  local knob = make(ui.tree, "Border")
  pcall(function()
    local br = knob.Background
    br.DrawAs = 4
    local o = br.OutlineSettings
    o.CornerRadii.X, o.CornerRadii.Y, o.CornerRadii.Z, o.CornerRadii.W = kn / 2, kn / 2, kn / 2, kn / 2
    o.RoundingType = 0; o.Width = 0
    knob:SetBrush(br)
  end)
  knob:SetBrushColor({ R = 1, G = 1, B = 1, A = 1 })
  pcall(function() knob:SetVisibility(3) end)
  local slot = ui.canvas:AddChildToCanvas(knob)
  local x0, x1 = x + 3, x + w - 3 - kn
  pcall(function() slot:SetAutoSize(false); slot:SetSize({ X = kn, Y = kn }); slot:SetPosition({ X = on and x1 or x0, Y = y + 3 }) end)
  if group then group[#group + 1] = knob end
  local tg = { track = track, knob = knob, slot = slot, x0 = x0, x1 = x1, y = y + 3, on = on, pos = on and 1 or 0, tag = tag,
    rect = { x - 4, y - 4, w + 8, h + 8 } }
  K.toggles = K.toggles or {}
  K.toggles[#K.toggles + 1] = tg
  return tg
end
function K.setToggle(tg, on)
  if not tg or tg.on == on then return end
  tg.on = on
  pcall(function() tg.track:SetBrushColor(on and alpha(S.accent, 1) or alpha(S.text, 0.14)) end)
end
-- forget every control/animation from the last map session. the game frees those widgets
-- along with the map layer and touching them afterwards crashes
function K.dropMap()
  local function menuOnly(list) local keep = {}; for _, c in ipairs(list or {}) do if c.tag == "menu" or c.tag == "rows" then keep[#keep + 1] = c end end;
      return keep end
  K.ctl = menuOnly(K.ctl)
  K.anims = menuOnly(K.anims)
  K.toggles = menuOnly(K.toggles)
  K.hoverCtl = nil
  -- all of these lived on the map layer
  MX.rects, MX.lines2, MX.ghost, MX.ghostSlots = {}, {}, nil, nil
  MX.moneyW, MX.caret, MX.statusW, MX.statusSlot = nil, nil, nil, nil
  MX.tipW, MX.tipFor = nil, nil
  MX.pieWidgets, MX.pieItems, MX.pie, MX.pieBox, MX.pieSlot = {}, {}, nil, nil, nil
end
function K.clearToggles(tag)
  local keep = {}
  for _, t in ipairs(K.toggles or {}) do if t.tag ~= tag then keep[#keep + 1] = t end end
  K.toggles = keep
end

-- animation
local function ease(t) t = 1 - t; return 1 - t * t * t end
-- fade and slide widgets in: from = { dy, dx, op }
function K.enter(widgets, tag, dur, from)
  from = from or {}
  local a = { w = widgets, tag = tag, t0 = os.clock(), dur = dur or 0.16, dy = from.dy or 10, dx = from.dx or 0, op = from.op or 0, delay = from.delay or 0 }
  for _, w in ipairs(widgets) do
    pcall(function() w:SetRenderOpacity(a.op); w:SetRenderTranslation({ X = a.dx, Y = a.dy }) end)
  end
  K.anims[#K.anims + 1] = a
  return a
end

-- every frame while the map is open
function K.tick(mouse)
  local now = os.clock()
  local dt = math.min(0.1, now - (K.last or now)); K.last = now
  local k = 1 - math.exp(-dt * 20)
  -- entrance animations
  if #K.anims > 0 then
    local keep = {}
    for _, a in ipairs(K.anims) do
      local t = clamp((now - a.t0 - a.delay) / a.dur, 0, 1)
      local e = ease(t)
      local op, dy, dx = a.op + (1 - a.op) * e, a.dy * (1 - e), a.dx * (1 - e)
      for _, w in ipairs(a.w) do
        pcall(function() w:SetRenderOpacity(op); w:SetRenderTranslation({ X = dx, Y = dy }) end)
      end
      if t < 1 then keep[#keep + 1] = a end
    end
    K.anims = keep
  end
  -- hover and press
  local hoverNow = nil
  for _, c in ipairs(K.ctl) do
    local over = mouse ~= nil and inRect(mouse, c.rect) and not c.hidden
    if over then hoverNow = c end
    if over ~= c.over then
      c.over = over
      if c.olh and not c.disabled then K.setOutline(c.b, over and c.olh or c.ol, (over and c.olh or c.ol) and 1 or 0) end
    end
    if c.flash and c.flash > 0 then c.flash = c.flash - dt end
    local target = c.base
    if c.selectedFill then target = c.selectedFill end
    if over and not c.disabled then target = c.hov end
    if c.flash and c.flash > 0 then target = c.press end
    if not same(c.cur, target) then
      c.cur = mix(c.cur, target, k)
      if same(c.cur, target) then c.cur = target end
      pcall(function() c.b:SetBrushColor(c.cur) end)
    end
    if c.lift then
      local want = over and -3 or 0
      c.ly = c.ly or 0
      if math.abs(c.ly - want) > 0.05 then
        c.ly = c.ly + (want - c.ly) * k
        for _, w in ipairs(c.lift) do pcall(function() w:SetRenderTranslation({ X = 0, Y = c.ly }) end) end
      end
    end
  end
  if hoverNow ~= K.hoverCtl then
    K.hoverCtl, K.hoverAt = hoverNow, now
    if hoverNow and not hoverNow.disabled and hoverNow.sound ~= false then K.sound("HoverSound", 0.06) end
  end
  -- toggle knobs slide
  for _, tg in ipairs(K.toggles or {}) do
    local want = tg.on and 1 or 0
    if math.abs(tg.pos - want) > 0.002 then
      tg.pos = tg.pos + (want - tg.pos) * math.min(1, k * 1.2)
      if math.abs(tg.pos - want) < 0.01 then tg.pos = want end
      pcall(function() tg.slot:SetPosition({ X = tg.x0 + (tg.x1 - tg.x0) * tg.pos, Y = tg.y }) end)
    end
  end
end

-- sounds
function K.sound(name, minGap)
  if cfg.uiSounds == false then return end
  local now = os.clock()
  if (now - (K.sndAt[name] or -1)) < (minGap or 0.03) then return end
  K.sndAt[name] = now
  local s = K.snd[name]
  if s == nil then
    s = false
    local au = safe(function() return StaticFindObject("/Script/AITycoon.Default__DCTAudioSettings") end)
    local ksl = safe(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end)
    if valid(au) and valid(ksl) then
      local obj = safe(function() return ksl:LoadAsset_Blocking(au[name]) end)
      if not valid(obj) then
        local path = safe(function() return ksl:Conv_SoftObjectReferenceToString(au[name]):ToString() end)
        if path and path ~= "" then
          obj = safe(function() return StaticFindObject(path) end)
          if not valid(obj) and LoadAsset then obj = safe(function() return LoadAsset(path) end) end
        end
      end
      if valid(obj) then s = obj end
    end
    K.snd[name] = s
    if not K.sndLogged then K.sndLogged = true; log("ui sounds: " .. name .. " " .. tostring(s ~= false)) end
  end
  if not s then return end
  local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
  local w = worldOf()
  if not valid(w) then return end
  if not pcall(function() gs:PlaySound2D(w, s, 1.0, 1.0, 0.0, nil, nil, true) end) then
    pcall(function() gs:PlaySound2D(w, s, 1.0, 1.0, 0.0) end)
  end
end

-- icons
function K.icon(ui, names, size, color, x, y, w, h, group)
  local g = MX.glyph and MX.glyph(table.unpack(type(names) == "table" and names or { names }))
  if not g then return nil end
  return K.text(ui, g, { icon = true, size = size, color = color, x = x, y = y, w = w, h = h, align = 1, group = group, noShadow = true })
end
function K.concept(...)
  K.setup()
  for _, n in ipairs({ ... }) do
    local c = K.concepts and K.concepts[n:lower()]
    if c then return c end
  end
end
-- buildable picture: style table first, then the definition's own icon
function K.picture(def)
  K.setup()
  K.picCache = K.picCache or {}
  local key = okey(def) or "?"
  local hit = K.picCache[key]
  -- a texture can go away under us (ModKit 0.8.5+ resets its world state when a save loads), look it up again then
  if hit == false then return nil end
  if hit ~= nil and valid(hit) then return hit end
  local tex = nil
  if K.images and next(K.images) then
    local cands = {}
    local n = safe(function() return def:GetFName():ToString() end)
    if n then
      cands[#cands + 1] = n
      cands[#cands + 1] = (n:gsub("^DA_", ""):gsub("^BD_", ""):gsub("^Def_", ""):gsub("^BDef_", ""))
    end
    local id = safe(function() return def.Id:ToString() end) or safe(function() return def.BuildId:ToString() end)
    if id then cands[#cands + 1] = id end
    local dn = safe(function() return def.DisplayName:ToString() end)
    if dn then cands[#cands + 1] = dn; cands[#cands + 1] = (dn:gsub("%s+", "")) end
    for _, c in ipairs(cands) do
      local t = K.images[c:lower()]
      if valid(t) then tex = t; break end
    end
  end
  if not tex and MX.modPicture then tex = MX.modPicture(def) end
  if not tex and MX.iconTexture then tex = MX.iconTexture(def) end
  K.picCache[key] = valid(tex) and tex or false
  return valid(tex) and tex or nil
end
function K.image(ui, tex, x, y, w, h, group)
  local img = make(ui.tree, "Image")
  pcall(function() img:SetBrushFromTexture(tex, false); img:SetVisibility(3) end)
  place(ui, img, x, y, w, h)
  if group then group[#group + 1] = img end
  return img
end

-- map ---------------------------------------------------------
local RACK_STATUS = { [0] = "Off", "Missing parts", "PSU overloaded", "No power", "Running", "Throttled", "No network", "Network outage" }
local UTIL_KIND = { [0] = "Power", "Cooling", "Data", "Water", "Drain", "Medium voltage", "High voltage" }
-- why a rack gets less cooling or power than it asks for (the game's EDCTSupplyIssue)
local SUPPLY_ISSUE = { [1] = "Power overloaded", [2] = "Cooling overloaded", [3] = "No cooling", [4] = "Power failure",
  [5] = "Cooling failure", [6] = "Starting up", [7] = "Needs service", [8] = "Cable damaged", [9] = "Splitter overloaded",
  [10] = "Air filter clogged", [11] = "Coolant loop fouled" }
-- service jobs the game hands out (EDCTRepairJob). the automatic ones (9, 10, 11) fix themselves, so they're left out
local REPAIR_JOB = { [1] = "Generator needs service", [2] = "Generator needs a repair", [3] = "Coolant needs service",
  [4] = "Coolant needs a repair", [5] = "Network needs fixing", [6] = "Breaker tripped", [7] = "Coolant needs a reset",
  [8] = "Air filter needs changing", [12] = "Reactor needs resin", [13] = "Drive needs swapping", [14] = "Blade needs swapping" }
local WATER_PROBLEM = { [1] = "No water", [2] = "Wrong water quality", [3] = "No power", [4] = "No drain", [5] = "Empty" }
local SUPPLY_NAME = { WaterCartridge = "Filter cartridge", SaltBag = "Salt", RoMembrane = "RO membrane" }
local FOV = 55
local MIN_DIST, MAX_DIST = 600, 9000

local map = { open = false }
local function mapReset()
  map = { open = false, hits = {}, items = {}, markers = {}, sig = "", hidden = {}, sel = nil, hover = nil }
end
mapReset()

local function vec(t) return { X = t.X, Y = t.Y, Z = t.Z } end
local function basis(pitch, yaw)
  local p, y = math.rad(pitch), math.rad(yaw)
  local f = { math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p) }
  local r = { -math.sin(y), math.cos(y), 0 }
  local u = { f[2] * r[3] - f[3] * r[2], f[3] * r[1] - f[1] * r[3], f[1] * r[2] - f[2] * r[1] }
  return f, r, u
end
local function camPose(c)
  local f, r, u = basis(c.pitch, c.yaw)
  return { cx = c.tx - f[1] * c.dist, cy = c.ty - f[2] * c.dist, cz = c.tz - f[3] * c.dist, f = f, r = r, u = u }
end

local function project(P)
  local p = map.pose; if not p or not map.vw then return nil end
  local vx, vy, vz = P.X - p.cx, P.Y - p.cy, P.Z - p.cz
  local zc = vx * p.f[1] + vy * p.f[2] + vz * p.f[3]
  if zc < 10 then return nil end
  local xc = vx * p.r[1] + vy * p.r[2] + vz * p.r[3]
  local yc = vx * p.u[1] + vy * p.u[2] + vz * p.u[3]
  local nx = xc / (zc * (map.tx or map.tanh))
  local ny = yc / (zc * (map.ty or map.tanh * map.vh / map.vw))
  if math.abs(nx) > 1.3 or math.abs(ny) > 1.3 then return nil end
  return (nx + 1) * 0.5 * map.vw / map.scale, (1 - ny) * 0.5 * map.vh / map.scale
end
local function rayAt(mx, my)
  local p = map.pose
  local nx, ny = mx / map.vw * 2 - 1, 1 - my / map.vh * 2
  local a, b = nx * (map.tx or map.tanh), ny * (map.ty or map.tanh * map.vh / map.vw)
  return { p.f[1] + a * p.r[1] + b * p.u[1], p.f[2] + a * p.r[2] + b * p.u[2], p.f[3] + a * p.r[3] + b * p.u[3] }
end
local function rayPlane(d, z)
  local p = map.pose
  if math.abs(d[3]) < 1e-4 then return nil end
  local t = (z - p.cz) / d[3]
  if t <= 0 then return nil end
  return p.cx + d[1] * t, p.cy + d[2] * t
end
local function mousePx()
  local m = safe(function() return v2(wll():GetMousePositionOnViewport(map.world)) end)
  if not m then return nil end
  return m.X * map.scale, m.Y * map.scale
end
-- pick whatever is drawn closest to the cursor so clicks match what's on screen
local function pickAt(mx, my)
  if not map.pose then return nil end
  local cx, cy = mx / map.scale, my / map.scale
  -- 1) a label under the cursor
  for _, m in ipairs(map.markers or {}) do
    if m.shown and m.shown ~= "" and m.lx then
      local w = K.width(m.shown, 11) + 34
      if cx >= m.lx - w / 2 and cx <= m.lx + w / 2 and cy >= m.ly - 26 and cy <= m.ly then return m.it end
    end
  end
  -- 2) the smallest object whose box covers the cursor
  local hitIt, hitArea = nil, math.huge
  for _, it in ipairs(map.items) do
    local b = it.box
    if b then
      local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
      local okAll = true
      for _, sx in ipairs({ -1, 1 }) do for _, sy in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
        local px, py = project({ X = b.o.X + sx * b.e.X, Y = b.o.Y + sy * b.e.Y, Z = b.o.Z + sz * b.e.Z })
        if not px then okAll = false else
          if px < x0 then x0 = px end; if px > x1 then x1 = px end
          if py < y0 then y0 = py end; if py > y1 then y1 = py end
        end
      end end end
      if okAll and cx >= x0 and cx <= x1 and cy >= y0 and cy <= y1 then
        local area = (x1 - x0) * (y1 - y0)
        if area < hitArea then hitIt, hitArea = it, area end
      end
    end
  end
  if hitIt then return hitIt end
  local best, bestD = nil, 48
  for _, it in ipairs(map.items) do
    for _, h in ipairs({ 100, it.kind == "rack" and 230 or 160 }) do
      local x, y = project({ X = it.x, Y = it.y, Z = it.z + h })
      if x then
        local d = math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2)
        if h > 100 then d = d + 4 end
        if d < bestD then best, bestD = it, d end
        if MX.pickDebug and (not MX.pdBest or d < MX.pdBest[1]) then
          local b = it.box
          MX.pdBest = { d, (it.name or "?") .. (b and string.format(" box o=%.0f,%.0f,%.0f e=%.0f,%.0f,%.0f pos=%.0f,%.0f,%.0f", b.o.X, b.o.Y, b.o.Z, b.e.X,
              b.e.Y, b.e.Z, it.x, it.y, it.z) or " nobox"), x, y }
        end
      end
    end
  end
  return best
end

-- names
local function textOf(v)
  if v == nil then return nil end
  local s = safe(function() return v:ToString() end)
  if type(s) == "string" and s ~= "" then return s end
  return nil
end
local function itemName(it)
  local a = it.a
  if it.kind == "other" then return it.label or "Object" end
  if it.kind == "rack" then
    return textOf(safe(function() return a.CustomRackName end)) or textOf(call(a, "GetRackName")) or ("Rack " .. it.n)
  end
  return textOf(safe(function() return a.CustomName end)) or textOf(call(a, "GetDeviceName"))
    or ((UTIL_KIND[safe(function() return a.Kind end) or -1] or "Machine") .. " machine")
end
-- the service job a repair part of a machine is waiting for, in words
local function jobOf(part)
  if part == nil or not valid(part) then return nil end
  local j = safe(function() return part.State.Job end)
  return type(j) == "number" and REPAIR_JOB[j] or nil
end
-- the game's own settings for liquid cooling (which rack tier goes liquid, coolant levels)
function MX.coolSettings()
  if MX.cs then return MX.cs end
  local bs = safe(function() return StaticFindObject("/Script/AITycoon.Default__DCTBreakdownSettings") end)
  local function num(f, d) local v = bs and safe(function() return bs[f] end); return type(v) == "number" and v or d end
  MX.cs = { liquidFrom = num("LiquidRackFromTier", 4), normal = num("CoolantNormalLevel", 0.72), dry = num("CoolantDryLevel", 0.12) }
  return MX.cs
end
function MX.clsName(a)
  local k = okey(a)
  MX.clsCache = MX.clsCache or {}
  if k and MX.clsCache[k] then return MX.clsCache[k] end
  local n = safe(function() return a:GetClass():GetFName():ToString() end) or ""
  if k then MX.clsCache[k] = n end
  return n
end
-- part of the liquid cooling chain: CDUs, cryo plants, buffer tanks, coolant manifolds, junctions and combiners, immersion tanks
function MX.isCoolant(a)
  local n = MX.clsName(a)
  return n:find("Coolant", 1, true) ~= nil or n:find("Cryo", 1, true) ~= nil or n:find("BufferTank", 1, true) ~= nil
    or n:find("Immersion", 1, true) ~= nil or n:find("CDU", 1, true) ~= nil
end
-- health of a machine straight from the game: "ok", "warn", "bad" or "off", with the reason in words
function MX.healthNow(it)
  if it.kind == "other" then return "ok", "" end
  local a = it.a
  if it.kind == "rack" then
    local st = safe(function() return a.Runtime.Status end)
    if st == nil or st == 0 then return "off", "Off" end
    -- a service the rack is waiting for says more than the status does
    local job = jobOf(safe(function() return a.FilterRepair end)) or jobOf(safe(function() return a.LoopRepair end))
      or jobOf(safe(function() return a.Repair end))
    local cause = safe(function() return a.Runtime.RackCoolingCause end)
    local why = type(cause) == "number" and SUPPLY_ISSUE[cause] or nil
    if st ~= 4 and st ~= 5 then return "bad", (RACK_STATUS[st] or "Problem") .. (job and (" · " .. job) or "") end
    if st == 5 then return "warn", "Throttled" .. ((job or why) and (": " .. (job or why)) or "") end
    if job then return "warn", job end
    -- still running, but the game already counts it against the rack's cooling
    if cause == 7 or cause == 8 or cause == 10 or cause == 11 then return "warn", why end
    return "ok", "Running"
  end
  local c = safe(function() return a.Condition end)
  local job = jobOf(safe(function() return a.Repair end))
  if c == 2 then return "bad", job or "Broken" end
  if c == 1 then return "warn", job or "Needs attention" end
  -- water and coolant stages (treatment, RO, CDU, cryo plant...) say what's missing
  local wp = safe(function() return a.Problem end)
  if type(wp) == "number" and WATER_PROBLEM[wp] then return (wp == 2 and "warn" or "bad"), WATER_PROBLEM[wp] end
  if job then return "warn", job end
  -- coolant running dry
  if MX.isCoolant(a) then
    local lv = safe(function() return a.Repair.State.Level end)
    local cs = MX.coolSettings()
    if type(lv) == "number" and lv > 0 then
      if lv <= cs.dry + 0.01 then return "bad", "Coolant dry" end
      if lv < (cs.normal + cs.dry) / 2 then return "warn", "Coolant low" end
    end
  end
  -- filter cartridges, salt, RO membranes
  local cons = safe(function() local c2 = a.Consumable; if valid(c2) then return c2 end end)
  if cons then
    local amt, below = safe(function() return cons.Amount end), safe(function() return cons.ServiceBelow end)
    local item = safe(function() return cons.Item:ToString() end)
    -- some machines carry an empty supply slot (a cryo plant's says "None"): nothing to run out of there
    local real = type(item) == "string" and item ~= "" and item ~= "None"
    local nm = SUPPLY_NAME[item or ""] or (real and item:gsub("(%l)(%u)", "%1 %2")) or "Supplies"
    if real and type(amt) == "number" and type(below) == "number" then
      if amt <= 0 then return "bad", nm .. " used up" end
      if amt < below then return "warn", nm .. " running low" end
    end
  end
  local cap = tonumber(safe(function() return a:GetEffectiveCapacityKW() end)) or tonumber(safe(function() return a.CapacityKW end)) or 0
  local load = tonumber(safe(function() return a.Runtime.DemandKW end)) or 0
  if cap > 0 and load > cap then return "bad", "Overloaded" end
  if cap > 0 and load > cap * 0.9 then return "warn", "Near capacity" end
  return "ok", "OK"
end
local function itemColor(it)
  if (cfg.mapOverlay or 0) > 0 and MX.ov then local ov = MX.ov(it); if ov and ov.c then return ov.c end; if it.kind ~= "other" then return S.muted end end
  local h = MX.health(it)
  if h == "bad" then return S.bad elseif h == "warn" then return S.warn elseif h == "off" then return S.muted end
  if it.kind == "other" then return S.sub end
  return S.ok
end

-- the box an object fills in the world, so clicking anywhere on it picks it
function MX.bounds(a)
  -- the meshes as drawn first; the build footprint if that fails
  local o, e = {}, {}
  local ok = pcall(function() a:GetActorBounds(true, o, e, false) end)
  if not ok or not o.X or not e.X or e.X <= 1 then
    o, e = {}, {}
    ok = pcall(function() a:GetActorBounds(false, o, e, false) end)
  end
  if ok and o.X and e.X and e.X > 1 and e.X < 1500 and e.Y < 1500 then return { o = { X = o.X, Y = o.Y, Z = o.Z }, e = { X = e.X, Y = e.Y, Z = e.Z } } end
  local key = safe(function() return okey(a) end)
  local def = key and MX.defByKey and MX.defByKey[key]
  if def then
    local loc = safe(function() return a:K2_GetActorLocation() end)
    local fp = MX.footprint(def)
    if loc and fp and fp.ext and fp.ext.X > 1 then
      local yaw = MX.yawOf(a)
      local b = MX.obb(loc.X, loc.Y, loc.Z, yaw, fp)
      local c, sn = math.abs(math.cos(math.rad(yaw))), math.abs(math.sin(math.rad(yaw)))
      local ex, ey = fp.ext.X * c + fp.ext.Y * sn, fp.ext.X * sn + fp.ext.Y * c
      return { o = { X = b.x, Y = b.y, Z = (b.z0 + b.z1) / 2 }, e = { X = ex, Y = ey, Z = (b.z1 - b.z0) / 2 } }
    end
  end
end
local function scanItems()
  local items, parts = {}, {}
  -- footprints from the game's build data give the most reliable click boxes
  MX.defByKey = {}
  for _, p in ipairs(MX.placedList and MX.placedList() or {}) do
    local k = safe(function() return okey(p.a) end)
    if k and p.def then MX.defByKey[k] = p.def end
  end
  for _, m in ipairs(allOf("DCTHardwareModule")) do
    local r = safe(function() return m.Rack end)
    if valid(r) then
      local k = safe(function() return okey(r) end)
      if k then
        local e = parts[k] or { n = 0, cat = {} }
        parts[k] = e
        e.n = e.n + 1
        local c = safe(function() return m.Category end) or -1
        e.cat[c] = (e.cat[c] or 0) + 1
      end
    end
  end
  local n = 0
  for _, r in ipairs(allOf("DCTServerRack")) do
    local loc = safe(function() return vec(r:K2_GetActorLocation()) end)
    if loc then
      n = n + 1
      local key = safe(function() return okey(r) end) or tostring(n)
      items[#items + 1] = { kind = "rack", a = r, key = key, x = loc.X, y = loc.Y, z = loc.Z, n = n, parts = parts[key], box = MX.bounds(r) }
    end
  end
  for _, u in ipairs(allOf("DCTUtilityActor")) do
    local loc = safe(function() return vec(u:K2_GetActorLocation()) end)
    if loc then
      items[#items + 1] = { kind = "util", a = u, key = safe(function() return okey(u) end) or tostring(#items),
        x = loc.X, y = loc.Y, z = loc.Z, box = MX.bounds(u) }
    end
  end
  local have = {}
  for _, it in ipairs(items) do have[it.key] = true end
  for _, p in ipairs(MX.placedList and MX.placedList() or {}) do
    if not p.snapped then
      local k = okey(p.a)
      if k and not have[k] and not parts[k] then
        local loc = safe(function() return vec(p.a:K2_GetActorLocation()) end)
        if loc then
          have[k] = true
          items[#items + 1] = { kind = "other", a = p.a, key = k, x = loc.X, y = loc.Y, z = loc.Z, box = MX.bounds(p.a),
            label = textOf(safe(function() return p.def.DisplayName end)) or "Object" }
        end
      end
    end
  end
  if MX.floorFilter then local okF, f = pcall(MX.floorFilter, items); if okF and f then items = f end end
  if MX.scanExtras then pcall(MX.scanExtras, items) end
  return items
end

local function hideRoofs(on)
  if on then
    if not cfg.mapRoofs then return end
    local limit = map.floorZ + 260
    local hidden, scanned = 0, 0
    local tallest, seen = {}, {}
    for _, cls in ipairs({ "StaticMeshComponent", "InstancedStaticMeshComponent", "HierarchicalInstancedStaticMeshComponent" }) do
      for _, c in ipairs(allOf(cls)) do
        local key = safe(function() return c:GetAddress() end) or tostring(c)
        if not seen[key] then
          seen[key] = true
          scanned = scanned + 1
          local z = safe(function() return c:K2_GetComponentLocation().Z end)
          if z and z > limit then
            if safe(function() return c:IsVisible() end) ~= false then
              pcall(function() c:SetVisibility(false, false) end)
              map.hidden[#map.hidden + 1] = c
              hidden = hidden + 1
            end
          end
          if z then tallest[#tallest + 1] = { z, safe(function() return okey(c) end) or "?" } end
        end
      end
    end
    log(string.format("map: hid %d of %d meshes above %.0f (floor %.0f)", hidden, scanned, limit, map.floorZ))
    if not map.dumped then
      map.dumped = true
      table.sort(tallest, function(x, y) return x[1] > y[1] end)
      for i = 1, math.min(25, #tallest) do log(string.format("  mesh z=%.0f %s", tallest[i][1], tallest[i][2]:sub(1, 170))) end
    end
  else
    for _, c in ipairs(map.hidden) do if valid(c) then pcall(function() c:SetVisibility(true, false) end) end end
    map.hidden = {}
  end
end

-- widgets
local function markerWidget(tree, it)
  -- dark chip with a status dot, like the game's own world labels
  local look = K.panelLook(K.HUD)
  local b = panelBox(tree, alpha(look.fill, math.max(look.fill.A or 1, 0.88)), margin(5, 4, 5, 4), 11, look.outline)
  local row = make(tree, "HorizontalBox")
  b:SetContent(row)
  local dot = panelBox(tree, alpha(itemColor(it), 1), margin(4), 4, nil)
  local ds = row:AddChild(dot)
  vcenter(ds)
  local t = K.text({ tree = tree }, "", { size = 11, weight = "SemiBold", color = S.text })
  local ts = row:AddChild(t)
  vcenter(ts)
  pcall(function() ts:SetPadding(margin(6, 0, 3, 0)) end)
  pcall(function() t:SetVisibility(1) end)
  local slot = map.ui.canvas:AddChildToCanvas(b)
  pcall(function() slot:SetAutoSize(true); slot:SetAlignment({ X = 0.5, Y = 1.0 }) end)
  return { w = b, t = t, dot = dot, slot = slot, it = it, shown = nil, color = nil }
end

local function rebuildWorldWidgets()
  for _, m in ipairs(map.markers) do pcall(function() m.w:RemoveFromParent() end) end
  map.markers = {}
  local tree = map.ui.tree
  for _, it in ipairs(map.items) do
    if it.kind ~= "other" and not (cfg.mapProblems and MX.health(it) == "ok") then map.markers[#map.markers + 1] = markerWidget(tree, it) end
  end
  map.layoutDirty = true
  -- panels are rebuilt after so they draw on top
  MX.closePie()
  map.rebuildTop = true
  map.cardDirty = true
end

local function layoutWorldWidgets()
  local near = map.cam.dist < 3200
  for _, m in ipairs(map.markers) do
    local it = m.it
    local ix, iy = it.x, it.y
    if MX.moving and MX.moving.it and MX.moving.it.key == it.key and MX.moving.x then ix, iy = MX.moving.x, MX.moving.y end
    local x, y = project({ X = ix, Y = iy, Z = it.z + (it.kind == "rack" and 230 or 160) })
    if x then
      m.lx, m.ly = x, y
      pcall(function() m.slot:SetPosition({ X = x, Y = y }); m.w:SetVisibility(3) end)
      local want = ""
      if it == map.sel or it == map.hover or (near and cfg.mapNames) then want = it.name or itemName(it); it.name = want end
      local ov = (cfg.mapOverlay or 0) > 0 and MX.ov and MX.ov(it)
      if ov and ov.t then want = (want ~= "" and (want .. "  ·  ") or "") .. ov.t end
      if MX.pie and MX.pie.key == it.key then want = "" end
      m.want = want
    else
      m.lx, m.want = nil, nil; pcall(function() m.w:SetVisibility(1) end)
    end
  end
  -- labels that would overlap one already placed shrink to just their dot.
  -- hovered / selected / found machines go first, then whatever is nearest the middle of the screen
  local order = {}
  for _, m in ipairs(map.markers) do if m.lx and m.want and m.want ~= "" then order[#order + 1] = m end end
  local cx, cy = map.vw / map.scale / 2, map.vh / map.scale / 2
  for _, m in ipairs(order) do
    local it = m.it
    local hot = it == map.sel or it == map.hover
    m.prio = (hot and -1e9 or 0) + (m.lx - cx) ^ 2 + (m.ly - cy) ^ 2
  end
  table.sort(order, function(a, b) return a.prio < b.prio end)
  local placed = {}
  for _, m in ipairs(order) do
    local w, h = K.estimate(m.want, 11) + 30, 24
    local r = { m.lx - w / 2 - 2, m.ly - h - 1, w + 4, h + 2 }
    local sw, shh = map.vw / map.scale, map.vh / map.scale
    local clear = r[1] >= 2 and r[2] >= 2 and r[1] + r[3] <= sw - 2 and r[2] + r[4] <= shh - 2
    for _, q in ipairs(placed) do
      if not clear then break end
      if r[1] < q[1] + q[3] and q[1] < r[1] + r[3] and r[2] < q[2] + q[4] and q[2] < r[2] + r[4] then clear = false; break end
    end
    if clear then placed[#placed + 1] = r else m.want = "" end
  end
  for _, m in ipairs(map.markers) do
    local want = m.want
    if want and m.shown ~= want then
      m.shown = want
      pcall(function() m.t:SetText(FText(want)); m.t:SetVisibility(want == "" and 1 or 3) end)
    end
  end
end

local function paintMarkers()
  for _, m in ipairs(map.markers) do
    local it = m.it
    local c = itemColor(it)
    local hot = it == map.sel or it == map.hover
    local key = string.format("%.2f%.2f%.2f%s", c.R, c.G, c.B, tostring(hot))
    if m.color ~= key then
      m.color = key
      pcall(function() (m.dot or m.w):SetBrushColor(alpha(c, 1)) end)
      if m.dot then
        local look = K.panelLook(K.HUD)
        local f = hot and K.mix(alpha(look.fill, 0.96), alpha(S.accent, 1), 0.35) or alpha(look.fill, math.max(look.fill.A or 1, 0.88))
        pcall(function() m.w:SetBrushColor(f) end)
      end
    end
  end
end

local buildCard
local function upgrade(it)
  if not hostOnly() then return end
  local pc = localController(); if not pc then return end
  local key = it.key
  -- upgrading swaps the actor: always look it up fresh by key, one request at a time
  local function tierOf(x) if it.kind == "rack" then return safe(function() return x.RackTier end) end return safe(function() return x.ServiceTier end) end
  local a0 = MX.live(key)
  if not a0 then toast("That machine just changed. Click it again.", 2); map.needScan = true; return end
  local tier = tonumber(tierOf(a0)) or 0
  local tries, idx = { tier, tier + 1, tier - 1 }, 1
  local function done(how)
    log("upgrade " .. key .. ": " .. how, "upgrade")
    K.sound("PurchaseSound")
    MX.forget(key)
    map.needScan = true
  end
  local function attempt()
    local cur = MX.live(key)
    if not cur then return done("replaced by the upgraded machine") end
    local now = tonumber(tierOf(cur))
    if now and now ~= tier then return done("tier " .. tier .. " -> " .. now) end
    while idx <= #tries and tries[idx] < 0 do idx = idx + 1 end
    if idx > #tries then
      log("upgrade " .. key .. ": no change after " .. (#tries) .. " tries", "upgrade")
      toast("Couldn't upgrade this one. It may be the top model, locked, or need more money.", 3)
      return
    end
    local t = tries[idx]; idx = idx + 1
    if MX.bb then MX.bb("ServerUpgradeBuildable", key, t) end
    MX.farReach(function() pc:ServerUpgradeBuildable(cur, t) end)
    later(500, attempt)
  end
  attempt()
end
local function rackPower(it)
  if not hostOnly() then return end
  local pc = localController(); if not pc then return end
  local on = call(it.a, "IsPoweredOn") == true
  MX.farReach(function() pc:ServerSetRackPower(it.a, not on) end)
  log("map power " .. tostring(not on))
end
local function rackMode(it)
  if not hostOnly() then return end
  local pc = localController(); if not pc then return end
  local mode = safe(function() return it.a.RackMode end) or 0
  local nextMode = (mode + 1) % 3
  MX.farReach(function() pc:ServerSetRackMode(it.a, nextMode) end)
  log("map mode " .. tostring(mode) .. " -> " .. nextMode)
end
local function fixOne(it)
  if not hostOnly() then return end
  pcall(function() it.a.Condition = 0 end)
  pcall(function() it.a:OnRep_Condition() end)
  toast("Machine fixed", 1)
end
local function flyTo(it, dist)
  map.cam.tx, map.cam.ty, map.cam.tz = it.x, it.y, it.z + 120
  if dist then map.cam.dist = dist end
end

local function cardActions(it)
  if it.kind == "rack" then
    local on = call(it.a, "IsPoweredOn") == true
    return {
      { on and "Turn off" or "Turn on", function() rackPower(it) end, false, "1" },
      { "Upgrade", function() upgrade(it) end, true, "2" },
      { "Mode ›", function() rackMode(it) end, false, "3" },
      { "Zoom in", function() flyTo(it, 1000) end, false, "4" },
    }
  end
  if it.kind == "other" then return {} end
  local acts = {}
  local c = safe(function() return it.a.Condition end)
  if c == 1 or c == 2 then acts[#acts + 1] = { "Fix", function() fixOne(it) end, true, "1" } end
  acts[#acts + 1] = { "Upgrade", function() upgrade(it) end, c ~= 1 and c ~= 2, "2" }
  acts[#acts + 1] = { "Zoom in", function() flyTo(it, 1000) end, false, "4" }
  return acts
end

local function removeAll(list) for _, w in ipairs(list or {}) do pcall(function() w:RemoveFromParent() end) end end

local function refreshTopbar() MX.buildBar() end

-- input, picking, moving
-- most of this hangs off MX, a Lua chunk only gets 200 locals
MX.keys = {}

-- read held keys, mouse buttons and the wheel through the game's own input state
function MX.key(name)
  local k = MX.keys[name]
  if not k then k = { KeyName = FName(name) }; MX.keys[name] = k end
  return k
end
function MX.down(pc, name) return safe(function() return pc:IsInputKeyDown(MX.key(name)) end) == true end
function MX.pressed(pc, name) return safe(function() return pc:WasInputKeyJustPressed(MX.key(name)) end) == true end

-- input while the map is open: the game's own controls are switched off, raw keys still reach us
function MX.setInput(on)
  local pc = localController(); if not pc then return end
  local wbl = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
  local eis = safe(function() return FindFirstOf("EnhancedInputLocalPlayerSubsystem") end)
  local ok1, ok2
  if on then
    ok1 = pcall(function() pc:SetGameplayInputBlocked(true) end)
    MX.removed = {}
    for _, pair in ipairs({ { "KeyboardContext", "KeyboardMappingPriority" }, { "PauseMappingContext", "PauseMappingPriority" } }) do
      local ctx = safe(function() return pc[pair[1]] end)
      if valid(ctx) and valid(eis) then
        if pcall(function() eis:RemoveMappingContext(ctx, {}) end) then
          MX.removed[#MX.removed + 1] = { ctx, safe(function() return pc[pair[2]] end) or 0 }
        end
      end
    end
    ok2 = pcall(function() wbl:SetInputMode_GameAndUIEx(pc, nil, 0, false, false) end)
    if not ok2 then ok2 = pcall(function() wbl:SetInputMode_GameAndUIEx(pc, nil, 0, false) end) end
  else
    local back = MX.removed or {}
    MX.removed = {}
    later(350, function()
      if map.open then return end
      for _, r in ipairs(back) do
        if valid(r[1]) and valid(eis) then pcall(function() eis:AddMappingContext(r[1], r[2], {}) end) end
      end
    end)
    ok1 = pcall(function() pc:SetGameplayInputBlocked(false) end)
    ok2 = pcall(function() wbl:SetInputMode_GameOnly(pc, true) end)
    if not ok2 then ok2 = pcall(function() wbl:SetInputMode_GameOnly(pc) end) end
  end
  log(string.format("map input %s: block=%s mode=%s contexts=%d", on and "on" or "off", tostring(ok1), tostring(ok2), #(MX.removed or {})))
  pcall(function() pc:SetIgnoreMoveInput(on) end)
  pcall(function() pc:SetIgnoreLookInput(on) end)
  setCursor(on)
end

-- ground point under a screen pixel
function MX.ground(mx, my, z) return rayPlane(rayAt(mx, my), z or map.floorZ) end

function MX.zoomAt(f, mx, my)
  local old = map.cam.dist
  local new = clamp(old * f, MIN_DIST, MAX_DIST)
  if new == old then return end
  local gx, gy = MX.ground(mx, my)
  if gx then
    local t = 1 - new / old
    map.cam.tx = map.cam.tx + (gx - map.cam.tx) * t
    map.cam.ty = map.cam.ty + (gy - map.cam.ty) * t
  end
  map.cam.dist = new
end

-- drag the ground under the cursor: the spot you grabbed stays under the mouse
function MX.grabPan(ax, ay, bx, by)
  local px, py = MX.ground(ax, ay)
  local cx, cy = MX.ground(bx, by)
  if px and cx then
    map.cam.tx = map.cam.tx + (px - cx)
    map.cam.ty = map.cam.ty + (py - cy)
    map.cur.tx, map.cur.ty = map.cam.tx, map.cam.ty
  end
end

function MX.uiHit(mx, my)
  local m = { X = mx / map.scale, Y = my / map.scale }
  for _, h in ipairs(map.hits) do if inRect(m, h.rect) then return true end end
  for _, r in ipairs({ map.cardRect, map.barRect, MX.pieRect }) do if r and inRect(m, r) then return true end end
  return false
end

MX.undo = {}

function MX.input(dt, mx, my)
  local pc = localController()
  if not pc or not mx then return end
  local L, R, M = MX.down(pc, "LeftMouseButton"), MX.down(pc, "RightMouseButton"), MX.down(pc, "MiddleMouseButton")
  local up, dn = MX.pressed(pc, "MouseScrollUp"), MX.pressed(pc, "MouseScrollDown")
  if (L or R or M or up or dn) and not MX.works then
    MX.works = true
    MX.skipRelease = MX.fallbackClicked and (L or R) or false
    MX.fallbackClicked = false
    log("map: mouse buttons and wheel detected")
  end
  if not MX.works then return end
  local zf = ({ 1.1, 1.2, 1.35 })[cfg.zoomSpeed or 2] or 1.2
  if up and not MX.wheelPage(-1) then MX.zoomAt(1 / zf, mx, my) end
  if dn and not MX.wheelPage(1) then MX.zoomAt(zf, mx, my) end

  -- right button: drag to orbit, click to cancel / go there
  if R then
    if MX.r then
      local dx, dy = mx - MX.r[1], my - MX.r[2]
      MX.rMoved = MX.rMoved + math.abs(dx) + math.abs(dy)
      if MX.rMoved > 6 then
        map.cam.yaw = map.cam.yaw + dx * 0.25
        map.cam.pitch = clamp(map.cam.pitch - dy * 0.2, -89.5, -20)
      end
    else MX.rMoved = 0 end
    MX.r = { mx, my }
  elseif MX.r then
    if MX.rMoved <= 6 and not MX.skipRelease then MX.rightClick(mx, my) end
    MX.r, MX.skipRelease = nil, false
  end

  -- left button: drag empty ground to pan, click to select
  if L then
    if MX.l then
      local dx, dy = mx - MX.l[1], my - MX.l[2]
      MX.lMoved = MX.lMoved + math.abs(dx) + math.abs(dy)
      if MX.lMoved > 6 and not MX.lOnUI and not MX.moving and not MX.lTool then MX.grabPan(MX.l[1], MX.l[2], mx, my) end
    else
      MX.lMoved, MX.lOnUI = 0, MX.uiHit(mx, my)
      MX.lTool = nil
      if not MX.lOnUI and MX.tool then
        MX.lTool = MX.toolDown(mx, my) or MX.tool == "paint" or MX.tool == "delete"
      end
    end
    MX.l = { mx, my }
  elseif MX.l then
    if MX.lTool then MX.toolUp(mx, my, MX.lMoved > 6)
    elseif MX.lMoved <= 6 and not MX.skipRelease then MX.leftClick() end
    MX.l, MX.skipRelease, MX.lTool = nil, false, nil
  end

  -- middle button: pan
  if M then
    if MX.m then MX.grabPan(MX.m[1], MX.m[2], mx, my) end
    MX.m = { mx, my }
  else MX.m = nil end

  -- held WASD and arrows scroll smoothly
  if MX.searching or MX.keyCap then return end
  local fx, fy = 0, 0
  if MX.down(pc, "W") or MX.down(pc, "Up") then fy = fy + 1 end
  if MX.down(pc, "S") or MX.down(pc, "Down") then fy = fy - 1 end
  if MX.down(pc, "A") or MX.down(pc, "Left") then fx = fx - 1 end
  if MX.down(pc, "D") or MX.down(pc, "Right") then fx = fx + 1 end
  if fx ~= 0 or fy ~= 0 then
    local y = math.rad(map.cam.yaw)
    local spd = map.cam.dist * 1.1 * dt * (({ 0.6, 1, 1.6 })[cfg.panSpeed or 2] or 1)
    map.cam.tx = map.cam.tx + (math.cos(y) * fy - math.sin(y) * fx) * spd
    map.cam.ty = map.cam.ty + (math.sin(y) * fy + math.cos(y) * fx) * spd
  end
end

-- hover outline, using the game's own outline stencil
function MX.stencil()
  if MX.sv then return MX.sv end
  local s = safe(function() return StaticFindObject("/Script/AITycoon.Default__DCTBreakdownSettings").HoverStencil end)
  MX.sv = (type(s) == "number" and s > 0) and s or 252
  log("hover stencil " .. tostring(MX.sv))
  return MX.sv
end
function MX.updateOutlines()
  local want = {}
  if map.hover then want[map.hover.key] = map.hover end
  if map.sel then want[map.sel.key] = map.sel end
  if MX.moving then want[MX.moving.it.key] = MX.moving.it end
  MX.lit = MX.lit or {}
  for k, it in pairs(MX.lit) do if not want[k] then MX.outline(it, false); MX.lit[k] = nil end end
  for k, it in pairs(want) do if not MX.lit[k] then MX.outline(it, true); MX.lit[k] = it end end
end
function MX.clearOutlines()
  for _, it in pairs(MX.lit or {}) do MX.outline(it, false) end
  MX.lit, MX.saved = {}, {}
end

-- move, rotate and sell, through the game's own build system
function MX.yawOf(a) return safe(function() return a:K2_GetActorRotation().Yaw end) or 0 end
function MX.transform(x, y, z, yaw)
  local h = math.rad(yaw) / 2
  return { Rotation = { X = 0, Y = 0, Z = math.sin(h), W = math.cos(h) },
    Translation = { X = x, Y = y, Z = z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
end
function MX.gridSnap(it, px, py)
  local g = safe(function() return FindFirstOf("BaquBuildGrid") end)
  local cell = valid(g) and safe(function() return g.CellSize end) or 50
  if type(cell) ~= "number" or cell <= 0 then cell = 50 end
  -- keep the object's own offset within a grid cell
  local ox, oy = it.x % cell, it.y % cell
  return math.floor((px - ox) / cell + 0.5) * cell + ox, math.floor((py - oy) / cell + 0.5) * cell + oy
end
MX.dozer = false
function MX.dozeClick(it)
  local pc = localController()
  local shift = pc and (MX.down(pc, "LeftShift") or MX.down(pc, "RightShift"))
  if not it then MX.dozeDisarm(); return end
  local name = it.name or itemName(it)
  if not hostOnly() then toast("Only the host can demolish things", 2); return end
  if shift or cfg.dozeConfirm == false or (MX.dozeArm and MX.dozeArm.key == it.key) then
    if MX.tinted then MX.tinted[it.key] = nil end
    MX.dozeArm = nil
    MX.dozeShown = false; MX.status(nil)
    local m0 = MX.money()
    MX.armedSell = it
    MX.sell(it)
    K.sound("ClickSound")
    -- the same notice the game shows when you sell something yourself
    later(800, function()
      local m1 = MX.money()
      local gained = (m0 and m1) and (m1 - m0) or 0
      if gained > 0 then toast("Sold " .. name .. " (+" .. MX.moneyLabel(gained) .. ")", 1, 0, 0, "Sell")
      else toast("Sold " .. name, 1, 0, 0, "Sell") end
    end)
  else
    MX.dozeDisarm()
    MX.dozeArm = it
    pcall(MX.tint, it.a, true)
    K.sound("ClickSound")
  end
  map.needScan = true
end
function MX.dozeHover(hov)
  if MX.dozeGroup then return end
  if MX.placing or MX.moving then return end
  local a = MX.dozeArm
  if a and not valid(a.a) then MX.dozeArm = nil; a = nil end
  local text, bad
  if a then text, bad = "Click again to demolish " .. (a.name or itemName(a)), true
  elseif hov then text, bad = "Demolish " .. (hov.name or itemName(hov)) .. "?  Click to select  ·  Shift+click demolishes at once", false end
  if text then MX.dozeShown = true; MX.status(text, bad); MX.statusAt()
  elseif MX.dozeShown then MX.dozeShown = false; MX.status(nil) end
end
function MX.fitLines(name, w, size)
  name = tostring(name or "")
  local function trunc(t, sz)
    if K.width(t, sz) <= w then return t end
    while #t > 1 and K.width(t .. "…", sz) > w do t = t:sub(1, #t - 1) end
    return t .. "…"
  end
  -- one line, even a little smaller, reads better than two
  for sz = size, math.max(10, size - 2), -1 do
    if K.width(name, sz) <= w then return { name }, sz end
  end
  for sz = size, math.max(10, size - 3), -1 do
    local words = {}
    for wd in name:gmatch("%S+") do words[#words + 1] = wd end
    local best, bw = nil, nil
    for i = 1, #words - 1 do
      local l1, l2 = table.concat(words, " ", 1, i), table.concat(words, " ", i + 1)
      local m = math.max(K.width(l1, sz), K.width(l2, sz))
      if not bw or m < bw then best, bw = { l1, l2 }, m end
    end
    if best and bw <= w then return best, sz end
  end
  local sz = math.max(10, size - 3)
  local words = {}
  for wd in name:gmatch("%S+") do words[#words + 1] = wd end
  if #words >= 2 then
    local i = math.ceil(#words / 2)
    return { trunc(table.concat(words, " ", 1, i), sz), trunc(table.concat(words, " ", i + 1), sz) }, sz
  end
  return { trunc(name, sz) }, sz
end
-- parts in a rack, counted the way the game counts them when a full rack is sold: its build records, right now.
-- the 2 s scan can be a step behind (a part just added or taken out), and then the game refuses the sale.
-- same way as DCT.remove in DCT ModKit 0.8.7. nil when the build records can't be read
function MX.partsInRack(rack)
  local mgr = safe(function() return FindFirstOf("BaquBuildManager") end)
  if not valid(mgr) then return nil end
  local key, n, read = okey(rack), 0, false
  eachStruct(safe(function() return mgr.Placed end), function(p)
    read = true
    local a = safe(function() return p.Actor end)
    if a ~= nil and valid(a) and safe(function() return a:IsA(StaticFindObject("/Script/AITycoon.DCTHardwareModule")) end) then
      local r = safe(function() return a.Rack end)
      if r ~= nil and valid(r) and okey(r) == key then n = n + 1 end
    end
  end)
  return read and n or nil
end
function MX.sell(it)
  if not hostOnly() then return false end
  if MX.armedSell ~= it then
    MX.armedSell = it
    return true
  end
  local pc = localController(); if not pc then return false end
  local ok
  if it.kind == "rack" then
    local n = MX.partsInRack(it.a) or (it.parts and it.parts.n) or 0
    if it.parts and it.parts.n ~= n then log("sell " .. it.key .. ": " .. n .. " parts now, the map had " .. it.parts.n) end
    ok = MX.farReach(function() pc:ServerSellRackWithContents(it.a, n) end)
  else
    local b = safe(function() return pc.Builder end)
    ok = valid(b) and pcall(function() b:ServerRequestRemove(it.a) end)
  end
  log("sell " .. it.key .. " ok=" .. tostring(ok))
  MX.placedAt, MX.armedSell = nil, nil
  MX.lastDestroy = os.clock()
  MX.forget(it.key)
  map.sel = nil
  map.needScan = true
  return false
end

-- result messages from the game's build system
pcall(function()
  RegisterHook("/Script/BaquBuild.BaquBuilderComponent:ClientMoveResult", function(self, ok, reason)
    local success = safe(function() return ok:get() end)
    local why = safe(function() return reason:get():ToString() end) or ""
    log("move result: " .. tostring(success) .. " " .. why)
    MX.lastMove, MX.lastMoveWhy = success, why
    if success == false and not MX.quietMove then toast(why ~= "" and why or "Can't move it there", 3) end
  end)
end)

-- near clipping: anything closer to the camera than the ceiling is not drawn
local function consoleCmd(cmd)
  local pc = localController(); if not pc then return false end
  local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  local ok = pcall(function() ksl:ExecuteConsoleCommand(pc, cmd, pc) end)
  if not ok then ok = pcall(function() pc:ConsoleCommand(cmd, false) end) end
  return ok
end
local function setNearClip(cm)
  local v = math.floor(cm)
  if map.clip and math.abs(map.clip - v) < 25 then return end
  map.clip = v
  local ok = consoleCmd("r.SetNearClipPlane " .. v)
  if not map.clipLogged then map.clipLogged = true; log("near clip " .. v .. " ok=" .. tostring(ok)) end
end

-- near clipping
-- keeps everything below KEEP cm above the floor visible anywhere on screen
MX.KEEP = 390
function MX.nearClip()
  if not cfg.mapRoofs then
    if map.clip and map.clip ~= 10 then setNearClip(10) end
    return
  end
  local p = map.pose
  local zK = map.floorZ + ((MX.floor == 2) and 240 or MX.KEEP) -- upstairs the hall's ceiling lights hang low
  local best = nil
  for _, s in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 }, { 0.5, 1 }, { 0.5, 0.5 } }) do
    local d = rayAt(s[1] * map.vw, s[2] * map.vh)
    if d[3] < -0.02 then
      local t = (p.cz - zK) / -d[3]
      if not best or t < best then best = t end
    end
  end
  setNearClip(math.max(10, (best or 10) * 0.97))
end

-- ceilings: hide meshes whose names say ceiling / roof
function MX.hideCeilings(on)
  if on then
    MX.ceil = {}
    local seen = 0
    for _, c in ipairs(allOf("StaticMeshComponent")) do
      local n = (safe(function() return c:GetFName():ToString() end) or ""):lower()
      local mesh = safe(function() return c.StaticMesh end)
      local mn = (valid(mesh) and safe(function() return mesh:GetFName():ToString() end) or ""):lower()
      local slab = false
      if not (n:find("ceil") or n:find("roof") or mn:find("ceil") or mn:find("roof")) and map.floorZ then
        -- big flat pieces high above the floor are ceilings, whatever they're called
        local b = safe(function() local bb = c.Bounds; return { z = bb.Origin.Z, ex = bb.BoxExtent.X, ey = bb.BoxExtent.Y, ez = bb.BoxExtent.Z } end)
        if b and type(b.z) == "number" and type(b.ez) == "number" and type(b.ex) == "number" and type(b.ey) == "number"
          and b.z - b.ez > map.floorZ + 330 and b.ex > 150 and b.ey > 150 and b.ez < 120 then
          slab = true
          if seen < 8 then
            log("map: ceiling piece " .. mn .. " at " .. math.floor(b.z - map.floorZ) .. " size " .. math.floor(b.ex * 2) .. "x" .. math.floor(b.ey * 2))
          end
        end
      end
      if slab or n:find("ceil") or n:find("roof") or mn:find("ceil") or mn:find("roof") then
        seen = seen + 1
        if safe(function() return c:IsVisible() end) ~= false then
          pcall(function() c:SetVisibility(false, false) end)
          MX.ceil[#MX.ceil + 1] = c
        end
      end
    end
    MX.ceilingHidden = #MX.ceil > 0
    log("map: hid " .. #MX.ceil .. " ceiling / roof meshes (matched " .. seen .. ")")
  else
    for _, c in ipairs(MX.ceil or {}) do if valid(c) then pcall(function() c:SetVisibility(true, false) end) end end
    MX.ceil, MX.ceilingHidden = {}, false
  end
end

-- build range
function MX.range(on)
  local st = safe(function() return StaticFindObject("/Script/BaquBuild.Default__BaquBuildSettings") end)
  if not valid(st) then log("build settings not found"); return end
  if on then
    MX.oldRange = { safe(function() return st.MaxBuildDistance end), safe(function() return st.ServerDistanceTolerance end),
      safe(function() return st.MaxTraceDistance end) }
    pcall(function() st.MaxBuildDistance = 10000000; st.ServerDistanceTolerance = 10000000; st.MaxTraceDistance = 10000000 end)
    log("build range unlimited (was " .. tostring(MX.oldRange[1]) .. ")")
  elseif MX.oldRange then
    local o = MX.oldRange
    pcall(function()
      if o[1] then st.MaxBuildDistance = o[1] end
      if o[2] then st.ServerDistanceTolerance = o[2] end
      if o[3] then st.MaxTraceDistance = o[3] end
    end)
    MX.oldRange = nil
  end
end

-- moving
function MX.startMove(it)
  map.rebuildTop = true
  if not hostOnly() then return true end
  MX.cancelPlace()
  local rot = safe(function() local r = it.a:K2_GetActorRotation(); return { r.Pitch, r.Yaw, r.Roll } end) or { 0, 0, 0 }
  MX.moving = { it = it, yaw = rot[2], orig = { x = it.x, y = it.y, z = it.z, rot = rot } }
  toast("Moving " .. (it.name or "object") .. ": click to place, R to rotate, right-click to cancel", 6)
end
function MX.teleport(a, x, y, z, rot)
  pcall(function() a:K2_TeleportTo({ X = x, Y = y, Z = z }, { Pitch = rot[1], Yaw = rot[2], Roll = rot[3] }) end)
end

-- build -------------------------------------------------------
-- other mods (DCT ModKit buildables) add entries to the game's catalog, sometimes after we first looked
function MX.catalogSize()
  local n = 0
  for _, c in ipairs(allOf("BaquBuildCatalog")) do eachStruct(safe(function() return c.Entries end), function() n = n + 1 end) end
  return n
end
-- unlocks. the game keeps the level each item needs in its progression catalog (BuildableUnlocks),
-- so the build menu can show locked items the way the game does. items nobody lists are open
local PROGRESSION = "/Game/DCT/Data/DA_DCT_Progression.DA_DCT_Progression"
function MX.defPath(d)
  local n = safe(function() return d:GetFullName() end)
  if type(n) ~= "string" then return nil end
  return (n:match("^%S+%s+(.+)$") or n):lower()
end
function MX.progress()
  local gs = gameState()
  local pc = gs and safe(function() local c = gs.Progression; if valid(c) then return c end end)
  return pc, gs
end
function MX.unlocks()
  local u = MX.unl
  if u and os.clock() - u.at < 10 then return u end
  u = { at = os.clock(), need = {}, titles = {}, n = 0 }
  MX.unl = u
  local pc = MX.progress()
  local cat = pc and safe(function() local c = pc.Catalog; if valid(c) then return c end end)
  if not cat then cat = safe(function() local c = StaticFindObject(PROGRESSION); if valid(c) then return c end end) end
  if not cat then return u end
  local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  safe(function() cat.BuildableUnlocks:ForEach(function(_, e)
    local it = e:get()
    local lv = safe(function() return it.Level end)
    local path = safe(function() return ksl:Conv_SoftObjectReferenceToString(it.Definition):ToString() end)
      or safe(function() return ksl:Conv_SoftObjectReferenceToString(it.Definition) end)
    if type(path) == "string" and path ~= "" and type(lv) == "number" and lv > 1 then
      u.need[path:lower()] = math.floor(lv + 0.5); u.n = u.n + 1
    end
  end) end)
  safe(function() cat.Levels:ForEach(function(i, e)
    u.titles[i] = textOf(safe(function() return e:get().Title end))
  end) end)
  if not MX.unlLogged then
    MX.unlLogged = true
    log(string.format("unlocks: %d items need a level, level titles: %s / %s / %s", u.n, tostring(u.titles[1]), tostring(u.titles[2]), tostring(u.titles[3])))
  end
  return u
end
function MX.level()
  local pc, gs = MX.progress()
  local lv = pc and safe(function() return pc.Level end)
  if type(lv) ~= "number" and gs then lv = safe(function() return gs:GetProgression().Level end) end
  return type(lv) == "number" and lv or nil
end
-- level this item still needs, or nil when the player can build it
function MX.lockedAt(item)
  if not item or not item.path then return nil end
  local need = MX.unlocks().need[item.path]
  if not need then return nil end
  local lv = MX.level()
  if not lv or lv >= need then return nil end
  return need
end
function MX.lockText(need)
  local t = MX.unlocks().titles[need]
  return "Requires level " .. need .. ((t and t ~= "") and (" (" .. t .. ")") or "")
end

function MX.catalog()
  if MX.cat and #MX.cat.items > 0 then
    local now = os.clock()
    if not MX.catCheckAt or now - MX.catCheckAt > 5 then
      MX.catCheckAt = now
      local n = MX.catalogSize()
      if n ~= MX.cat.size then log("build catalog changed (" .. tostring(MX.cat.size) .. " -> " .. n .. " entries), reading it again"); MX.cat = nil end
    end
  end
  if MX.cat and #MX.cat.items > 0 then return MX.withRecent(MX.cat) end
  local items, cats, seen = {}, {}, {}
  for _, c in ipairs(allOf("BaquBuildCatalog")) do
    eachStruct(safe(function() return c.Entries end), function(d)
      if valid(d) then
        local k = okey(d) or tostring(d)
        if not seen[k] then
          seen[k] = true
          local cat = textOf(safe(function() return d.MenuCategory end)) or "Other"
          -- the game's Cable management tab is mostly shelves and line parts that hang on walls, ceilings and
          -- other shelves, which a top-down map can't place. racks in there (other mods put theirs there, like the
          -- Fiber Cabinet) stand on the floor like any rack, so those stay
          if cat:lower():find("cable management", 1, true) then
            local cls = safe(function() local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary");
                return ksl:Conv_SoftClassReferenceToString(d.ActorClass):ToString() end) or ""
            if not (cls:find("StorageRack", 1, true) or cls:find("ServerRack", 1, true)) then goto skipDef end
          end
          items[#items + 1] = { def = d, name = textOf(safe(function() return d.DisplayName end)) or "Item", path = MX.defPath(d),
            cost = safe(function() return d.Cost end) or 0, cat = cat,
            ext = safe(function() local e = d.FootprintExtent; return { X = e.X, Y = e.Y } end) }
          if not cats[cat] then cats[cat] = true; cats[#cats + 1] = cat end
          ::skipDef::
        end
      end
    end)
  end
  table.sort(items, function(a, b) if a.cat ~= b.cat then return a.cat < b.cat end; return a.cost < b.cost end)
  local list = {}
  for i = 1, #cats do list[i] = cats[i] end
  table.sort(list)
  MX.cat = { items = items, cats = list, size = MX.catalogSize() }
  log("build catalog: " .. #items .. " items in " .. #list .. " categories")
  return MX.withRecent(MX.cat)
end
function MX.withRecent(c)
  if #MX.recent > 0 then
    local has = false
    for _, n in ipairs(c.cats) do if n == "Recent" then has = true end end
    if not has then table.insert(c.cats, 1, "Recent") end
  end
  return c
end

-- what goes on the action wheel
function MX.pieActions(it)
  -- fixed, readable order going clockwise from the top; Sell always ends up at the bottom
  local first, mid = {}, {}
  for _, a in ipairs(cardActions(it)) do
    if a[1] ~= "Zoom in" and not a[1]:lower():find("fill", 1, true) then
      local e = { label = a[1], fn = function() a[2]() end, primary = a[3] }
      if a[1]:lower():find("upgrade", 1, true) then first[#first + 1] = e else mid[#mid + 1] = e end
    end
  end
  local list = {}
  for _, e in ipairs(first) do list[#list + 1] = e end
  list[#list + 1] = { label = "Move", fn = function() return MX.startMove(it) end }
  list[#list + 1] = { label = "Rotate", fn = function() return MX.rotate(it) end }
  for _, e in ipairs(mid) do list[#list + 1] = e end
  list[#list + 1] = { label = "Duplicate", fn = function() return MX.duplicate(it) end }
  if it.kind == "rack" or it.kind == "util" then list[#list + 1] = { label = "Rename", fn = function() return MX.startRename(it) end } end
  list[#list + 1] = { label = "Zoom in", fn = function() flyTo(it, 1000) end }
  local sell = { label = "Sell", danger = true, fn = function() return MX.sell(it) end }
  -- put Sell in the slot straight below the machine
  local n = #list + 1
  local bottom = math.floor(n / 2) + 1
  table.insert(list, math.min(bottom, #list + 1), sell)
  for _, e in ipairs(list) do
    local f = e.fn
    e.fn = function(...)
      MX.bb("action " .. tostring(e.label), it.key, it.name)
      if not MX.refresh(it) then return false end
      return f(...)
    end
  end
  return list
end

MX.mode = "view"
MX.buildCat = 1
MX.buildPage = 1

-- the side card is gone, the action wheel replaced it
buildCard = function()
  map.cardDirty = false
  removeAll(map.cardWidgets); map.cardWidgets = {}
  local keep = {}
  for _, h in ipairs(map.hits) do if not h.card then keep[#keep + 1] = h end end
  map.hits = keep
  map.cardRect = nil
  map.cardAt = os.clock() + 1e9
end

-- footprints and collision
function MX.footprint(def)
  MX.fp = MX.fp or {}
  local k = valid(def) and okey(def) or "?"
  if MX.fp[k] then return MX.fp[k] end
  -- the game knows best: for many items it works the size out itself and the numbers in the item are only a stand-in
  local sub = MX.buildSub
  if not valid(sub) then sub = safe(function() return FindFirstOf("BaquBuildSubsystem") end); MX.buildSub = sub end
  if k ~= "?" and valid(sub) then
    local fp = safe(function()
      local c, r, e = {}, {}, {}
      sub:GetWorldFootprint(def, MX.transform(0, 0, 0, 0), c, r, e)
      if type(e.X) == "number" and e.X >= 1 and e.Y >= 1 and type(c.X) == "number" and math.abs(r.Yaw or 0) < 0.5 then
        return { ext = { X = e.X, Y = e.Y, Z = e.Z }, cen = { X = c.X, Y = c.Y, Z = c.Z }, game = true }
      end
    end)
    if fp then
      MX.fp[k] = fp
      MX.logAt(1, string.format("size of %s: %.0f x %.0f x %.0f, middle %.0f,%.0f,%.0f", tostring(textOf(safe(function() return def.DisplayName end))),
        fp.ext.X * 2, fp.ext.Y * 2, fp.ext.Z * 2, fp.cen.X, fp.cen.Y, fp.cen.Z), "fits")
      return fp
    end
  end
  local ext = safe(function() local e = def.FootprintExtent; return { X = e.X, Y = e.Y, Z = e.Z } end)
  local cen = safe(function() local c = def.FootprintCenter; return { X = c.X, Y = c.Y, Z = c.Z } end) or { X = 0, Y = 0, Z = 0 }
  if not ext or (ext.X or 0) < 1 then
    local r = safe(function() return def:GetFootprint() end)
    if r and r.Min and r.Max then
      ext = { X = (r.Max.X - r.Min.X) / 2, Y = (r.Max.Y - r.Min.Y) / 2, Z = (r.Max.Z - r.Min.Z) / 2 }
      cen = { X = (r.Max.X + r.Min.X) / 2, Y = (r.Max.Y + r.Min.Y) / 2, Z = (r.Max.Z + r.Min.Z) / 2 }
    elseif r and type(r.X) == "number" then ext = { X = r.X, Y = r.Y, Z = r.Z } end
  end
  if not ext or (ext.X or 0) < 1 then ext = { X = 50, Y = 50, Z = 100 } end
  MX.fp[k] = { ext = ext, cen = cen }
  return MX.fp[k]
end
-- the engine's own IsValid also says no for things that are destroyed but not cleaned up yet (UE4SS's IsValid
-- still says yes for up to a minute). costs a call into the game, so only where other mods may be pulling things away
function MX.alive(o)
  if o == nil then return false end
  if not MX.kslValid then
    MX.ksl = safe(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end)
    MX.kslValid = safe(function() return StaticFindObject("/Script/Engine.KismetSystemLibrary:IsValid") end) or false
  end
  if not (MX.kslValid and MX.ksl) then return true end
  local ok, r = pcall(function() return MX.kslValid(MX.ksl, o) end)
  return not ok or r ~= false
end
function MX.placedList()
  if MX.placedAt and os.clock() - MX.placedAt < 1 then return MX.placedCache end
  local out = {}
  local mgr = safe(function() return FindFirstOf("BaquBuildManager") end)
  if valid(mgr) then
    eachStruct(safe(function() return mgr.Placed end), function(p)
      local a, d = safe(function() return p.Actor end), safe(function() return p.Definition end)
      local dk = a ~= nil and MX.dead and okey(a)
      if dk and MX.dead[dk] then a = nil end
      -- hidden things are helpers other mods keep out of sight (the Fiber Cabinet's switch inside, for one)
      if a ~= nil and valid(a) and valid(d) and safe(function() return a.bHidden end) ~= true and MX.alive(a) then
        out[#out + 1] = { a = a, def = d, snapped = valid(safe(function() return p.SnapPoint end)) }
      end
    end)
  end
  MX.placedCache, MX.placedAt = out, os.clock()
  return out
end
-- look a machine up again by its key; never touch an old reference that may have been freed
function MX.live(key)
  if not key then return nil end
  MX.placedAt = nil
  if MX.dead and MX.dead[key] then return nil end
  for _, p in ipairs(MX.placedList()) do
    if okey(p.a) == key then return p.a end
  end
  -- racks and some machines are not in the build list: look in the game's live object list
  for _, cls in ipairs({ "DCTServerRack", "DCTUtilityActor" }) do
    for _, o in ipairs(allOf(cls)) do if okey(o) == key then return o end end
  end
  return nil
end
-- drop everything we remember about a machine that is going away
function MX.forget(key)
  if not key then return end
  MX.dead = MX.dead or {}
  MX.dead[key] = true
  if MX.comps then
    for _, c in ipairs(MX.comps[key] or {}) do if MX.saved then MX.saved[c] = nil end end
    MX.comps[key] = nil
  end
  if MX.lit then MX.lit[key] = nil end
  if MX.tinted then MX.tinted[key] = nil end
  if MX.liveKeys then MX.liveKeys[key] = nil end
  local keep = {}
  for _, it in ipairs(map.items or {}) do if it.key ~= key then keep[#keep + 1] = it end end
  map.items = keep
  if map.sel and map.sel.key == key then map.sel = nil end
  if map.hover and map.hover.key == key then map.hover = nil end
  if MX.pie and MX.pie.key == key then MX.closePie() end
  if MX.dozeArm and MX.dozeArm.key == key then MX.dozeArm = nil end
  MX.placedAt = nil; MX.obs = nil
  MX.lastDestroy = os.clock()
  map.needScan = true
  map.layoutDirty = true
end
function MX.liveOf(cls)
  if not MX.placedAt or os.clock() - MX.placedAt > 0.5 then MX.placedAt = nil end
  local list = MX.placedList()
  if #list == 0 then
    if not MX.liveEmptyLogged then MX.liveEmptyLogged = true; log("registry: build list is empty, using the object list") end
    return nil
  end
  MX.clsCache = MX.clsCache or {}
  local c = MX.clsCache[cls]
  if not valid(c) then c = safe(function() return StaticFindObject("/Script/AITycoon." .. cls) end); MX.clsCache[cls] = c end
  if not valid(c) then return nil end
  local out = {}
  for _, p in ipairs(list) do
    if safe(function() return p.a:IsA(c) end) == true then out[#out + 1] = p.a end
  end
  if not MX.liveLogged then MX.liveLogged = {} end
  MX.liveSeen = MX.liveSeen or {}
  -- once the build list has shown this kind of thing, it's the truth: none left means none left.
  -- falling back to the object list then would count sold racks that haven't gone away yet
  if #out == 0 and MX.liveSeen[cls] then return out end
  if #out > 0 then MX.liveSeen[cls] = true end
  if #out == 0 then
    if not MX.liveLogged["miss" .. cls] then
      MX.liveLogged["miss" .. cls] = true
      local a1 = list[1] and list[1].a
      log(string.format("registry: no %s among %d built things (class ok=%s, first is %s, isa=%s)", cls, #list, tostring(valid(c)),
        tostring(a1 and safe(function() return a1:GetClass():GetFName():ToString() end)), tostring(a1 and safe(function() return a1:IsA(c) end))))
    end
    return nil
  end
  if not MX.liveLogged[cls] then MX.liveLogged[cls] = true; log("registry: " .. #out .. " " .. cls .. " of " .. #list .. " built things") end
  return out
end
function MX.defOf(actor)
  local key = safe(function() return okey(actor) end)
  for _, p in ipairs(MX.placedList()) do
    if safe(function() return okey(p.a) end) == key then return p.def end
  end
  return MX.defByClass(actor)
end
-- racks (and anything else outside the registry): match the actor's class to a catalogue entry
function MX.classOf(actor)
  local n = safe(function() return actor:GetClass():GetFullName() end)
  return n and (n:match("%s(%S+)$") or n)
end
function MX.defByClass(actor)
  local cls = MX.classOf(actor)
  if not cls then return nil end
  if not MX.classDefs then
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local defs, n = {}, 0
    for _, it in ipairs(MX.catalog().items or {}) do
      local path = valid(ksl) and safe(function() return ksl:Conv_SoftClassReferenceToString(it.def.ActorClass):ToString() end)
      if path and path ~= "" then defs[path] = it.def; n = n + 1 end
    end
    if n == 0 then return nil end -- catalogue not ready yet, try again later
    MX.classDefs = defs
    log("class lookup: " .. n .. " buildable classes", "build")
  end
  return MX.classDefs[cls]
end
-- oriented box on the floor: center, half extents, yaw, height range
function MX.obb(x, y, z, yaw, fp)
  local r = math.rad(yaw)
  local c, s = math.cos(r), math.sin(r)
  local cx, cy = x + fp.cen.X * c - fp.cen.Y * s, y + fp.cen.X * s + fp.cen.Y * c
  local cz = z + (fp.cen.Z or 0)
  return { x = cx, y = cy, ex = fp.ext.X, ey = fp.ext.Y, c = c, s = s, z0 = cz - (fp.ext.Z or 100), z1 = cz + (fp.ext.Z or 100) }
end
-- the game's own placement rules of an item: may it overlap, by how much, and can others stand on it (raised floors).
-- (Asking the game itself, BaquBuildSubsystem:ValidatePlacement, is no option: its answer holds a text, and getting that
-- through Lua again and again breaks the game's memory. It crashed after some hundred calls.)
MX.ruleOf = {}
function MX.rules(def)
  local k = valid(def) and okey(def) or nil
  if not k then return { check = true, tol = 2 } end
  local r = MX.ruleOf[k]
  if not r then
    r = { check = safe(function() return def.Placement.bCheckOverlap end) ~= false,
      tol = clamp(tonumber(safe(function() return def.Placement.OverlapTolerance end)) or 2, 2, 25),
      floor = safe(function() return def.Placement.bSupportsBuilding end) == true }
    MX.ruleOf[k] = r
  end
  return r
end
-- do two boxes overlap by more than tol, and by how much
function MX.overlap(A, B, tol)
  tol = tol or 2
  if A.z1 <= B.z0 + 1 or B.z1 <= A.z0 + 1 then return false end
  local dx, dy = B.x - A.x, B.y - A.y
  local least = math.huge
  for _, ax in ipairs({ { A.c, A.s }, { -A.s, A.c }, { B.c, B.s }, { -B.s, B.c } }) do
    local d = math.abs(dx * ax[1] + dy * ax[2])
    local ra = A.ex * math.abs(A.c * ax[1] + A.s * ax[2]) + A.ey * math.abs(-A.s * ax[1] + A.c * ax[2])
    local rb = B.ex * math.abs(B.c * ax[1] + B.s * ax[2]) + B.ey * math.abs(-B.s * ax[1] + B.c * ax[2])
    if d >= ra + rb - tol then return false end
    least = math.min(least, ra + rb - d)
  end
  return true, least
end
-- is this spot free? returns ok, name of what's in the way
function MX.obstacles()
  local now = os.clock()
  if MX.obs and now - MX.obs.at < 0.5 and not (MX.lastDestroy and MX.lastDestroy > MX.obs.at) then return MX.obs.list end
  local list = {}
  for _, p in ipairs(MX.placedList()) do
    if not p.snapped then
      local k = okey(p.a)
      local parent = safe(function() return p.a:GetAttachParentActor() end)
      local pk = parent ~= nil and valid(parent) and okey(parent) or nil
      local loc = safe(function() local l = p.a:K2_GetActorLocation(); return { X = l.X, Y = l.Y, Z = l.Z } end)
      if loc then
        list[#list + 1] = { k = k, pk = pk, z = loc.Z, floor = MX.rules(p.def).floor, box = MX.obb(loc.X, loc.Y, loc.Z, MX.yawOf(p.a), MX.footprint(p.def)),
          name = textOf(safe(function() return p.def.DisplayName end)) or "something" }
      end
    end
  end
  MX.obs = { at = now, list = list }
  return list
end
-- our own look at it, the game decides when it gets built
function MX.spotFree(box, ignore, def)
  local r = MX.rules(def)
  if not r.check then return true end
  local ignoreKey = ignore and okey(ignore) or false
  for _, o in ipairs(MX.obstacles()) do
    if o.k ~= ignoreKey and o.pk ~= ignoreKey and not o.floor and (not MX.onFloor or MX.onFloor(o.z)) then
      local hit, deep = MX.overlap(box, o.box, r.tol)
      if hit then
        return false, o.name, string.format("%s, %.0f cm deep; box %.0f x %.0f z %.0f to %.0f, theirs %.0f x %.0f z %.0f to %.0f, allowed %.0f",
          o.name, deep, box.ex, box.ey, box.z0, box.z1, o.box.ex, o.box.ey, o.box.z0, o.box.z1, r.tol)
      end
    end
  end
  return true
end

-- the game throws away a material nothing wears, and using it after that crashes it. So whatever is only kept in here
-- is worn by a small hidden block for as long as it's needed
function MX.holder()
  local cls = safe(function() return StaticFindObject("/Script/Engine.StaticMeshActor") end)
  local a = cls and map.world and safe(function() return map.world:SpawnActor(cls, { X = 0, Y = 0, Z = -20000 }, { Pitch = 0, Yaw = 0, Roll = 0 }) end)
  if not a or not valid(a) then return nil end
  pcall(function() a:SetActorHiddenInGame(true); a:SetActorEnableCollision(false) end)
  local c = safe(function() return a.StaticMeshComponent end)
  if not c or not valid(c) then pcall(function() a:K2_DestroyActor() end); return nil end
  pcall(function() c:SetMobility(2) end)
  return { a = a, c = c, n = 0 }
end
function MX.hold(h, m)
  if not h or m == nil then return false end
  local ok = pcall(function() h.c:SetMaterial(h.n, m) end)
  if ok then h.n = h.n + 1 end
  return ok
end
function MX.unhold(h) if h and valid(h.a) then pcall(function() h.a:K2_DestroyActor() end) end end

-- tint
function MX.redMat()
  if MX.redMID == false then return nil end
  -- a new world: the material of the old one is gone with it
  if MX.redMID and MX.redHold and valid(MX.redHold.a) and valid(MX.redMID) then return MX.redMID end
  MX.redMID = false
  MX.redHold = MX.holder()
  if not MX.redHold then log("invalid tint material: no holder"); return nil end
  local path = "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"
  local parent = safe(function() return StaticFindObject(path) end)
  if not valid(parent) and LoadAsset then parent = safe(function() return LoadAsset(path) end) end
  if valid(parent) then
    local kml = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
    local mid = safe(function() return kml:CreateDynamicMaterialInstance(map.world, parent, FName("BuildModePlusInvalid"), 0) end)
    if not valid(mid) then mid = safe(function() return kml:CreateDynamicMaterialInstance(map.world, parent) end) end
    if valid(mid) then
      pcall(function() mid:SetVectorParameterValue(FName("Color"), { R = 1, G = 0.06, B = 0.06, A = 1 }) end)
      if MX.hold(MX.redHold, mid) then MX.redMID = mid end
    end
  end
  log("invalid tint material: " .. tostring(MX.redMID ~= false))
  return MX.redMID or nil
end

-- footprint outline in a color
function MX.drawFootprint(x, y, z, yaw, ext, color)
  local ui = map.ui
  if not MX.ghost then
    MX.ghost, MX.ghostSlots = {}, {}
    for i = 1, 4 do
      local b = make(ui.tree, "Border")
      pcall(function() b:SetVisibility(3) end)
      local slot = ui.canvas:AddChildToCanvas(b)
      pcall(function() slot:SetAutoSize(false); slot:SetAlignment({ X = 0.5, Y = 0.5 }) end)
      MX.ghost[i], MX.ghostSlots[i] = b, slot
    end
  end
  local r = math.rad(yaw)
  local c = {}
  for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
    local lx, ly = s[1] * ext.X, s[2] * ext.Y
    c[#c + 1] = { X = x + lx * math.cos(r) - ly * math.sin(r), Y = y + lx * math.sin(r) + ly * math.cos(r), Z = z + 3 }
  end
  for i = 1, 4 do
    local ax, ay = project(c[i]); local bx, by = project(c[i % 4 + 1])
    if ax and bx then
      local dx, dy = bx - ax, by - ay
      pcall(function()
        MX.ghost[i]:SetBrushColor(alpha(color or S.accent, 0.95))
        MX.ghostSlots[i]:SetPosition({ X = (ax + bx) / 2, Y = (ay + by) / 2 })
        MX.ghostSlots[i]:SetSize({ X = math.sqrt(dx * dx + dy * dy) + 4, Y = 4 })
        MX.ghost[i]:SetRenderTransformAngle(math.deg(math.atan(dy, dx)))
      end)
    end
  end
end

-- move under the cursor
function MX.cancelMove()
  local mv = MX.moving
  if mv then MX.tint(mv.it.a, false) end
  MX.status(nil)
  if mv and valid(mv.it.a) then MX.teleport(mv.it.a, mv.orig.x, mv.orig.y, mv.orig.z, mv.orig.rot) end
  MX.moving = nil
  removeAll(MX.ghost); MX.ghost = nil
  map.needScan = true; map.rebuildTop = true
end
function MX.placeMove()
  map.rebuildTop = true
  local mv = MX.moving
  if not mv then return end
  if mv.ok == false then
    toast(mv.reason and tostring(mv.why) or ("Can't place it there: " .. tostring(mv.why) .. " is in the way"), 3)
    return
  end
  MX.tint(mv.it.a, false)
  MX.status(nil)
  MX.moving = nil
  removeAll(MX.ghost); MX.ghost = nil
  if valid(mv.it.a) then
    MX.teleport(mv.it.a, mv.orig.x, mv.orig.y, mv.orig.z, mv.orig.rot)
    if mv.x then
      local ok = MX.moveTo(mv.it, mv.x, mv.y, mv.yaw)
      if not ok then
        -- the game said no: remember the spot and keep the machine in your hand to try again
        if mv.def then MX.blocked[MX.spotKey(mv.def, mv.x, mv.y, mv.yaw)] = MX.lastMoveWhy or "The game refused it" end
        later(150, function() if valid(mv.it.a) and not MX.moving then MX.startMove(mv.it) end end)
      end
    end
  end
end

-- grid
function MX.cell()
  local g = safe(function() return FindFirstOf("BaquBuildGrid") end)
  local cell = valid(g) and safe(function() return g.CellSize end)
  if type(cell) ~= "number" or cell <= 0 then
    cell = safe(function() return StaticFindObject("/Script/BaquBuild.Default__BaquBuildSettings").DefaultGridCellSize end)
  end
  if type(cell) ~= "number" or cell <= 0 then cell = 50 end
  return cell
end
-- where the grid lines are, learned from something already placed on the floor
function MX.gridOrigin(cell)
  if MX.om and MX.om.cell == cell and os.clock() - MX.om.at < 10 then return MX.om end
  local ox, oy = 0, 0
  for _, p in ipairs(MX.placedList()) do
    if not p.snapped then
      local loc = safe(function() return p.a:K2_GetActorLocation() end)
      local yaw = MX.yawOf(p.a)
      if loc and math.abs(((yaw % 90) + 90) % 90) < 1 then
        local box = MX.obb(loc.X, loc.Y, loc.Z, yaw, MX.footprint(p.def))
        local swap = math.abs(math.sin(math.rad(yaw))) > 0.5
        local ex, ey = swap and box.ey or box.ex, swap and box.ex or box.ey
        ox, oy = (box.x - ex) % cell, (box.y - ey) % cell
        break
      end
    end
  end
  MX.om = { cell = cell, x = ox, y = oy, at = os.clock() }
  return MX.om
end
-- actor position so that the footprint's corner lands on a grid line
function MX.snapNew(item, gx, gy, yaw, shiftX, shiftY)
  local cell = MX.cell()
  local om = MX.gridOrigin(cell)
  local fp = MX.footprint(item.def)
  local swap = math.abs(math.sin(math.rad(yaw))) > 0.5
  local ex, ey = swap and fp.ext.Y or fp.ext.X, swap and fp.ext.X or fp.ext.Y
  local r = math.rad(yaw)
  local cxr, cyr = fp.cen.X * math.cos(r) - fp.cen.Y * math.sin(r), fp.cen.X * math.sin(r) + fp.cen.Y * math.cos(r)
  local oxs, oys = om.x + (shiftX or 0), om.y + (shiftY or 0)
  local cornerX = math.floor((gx + cxr - ex - oxs) / cell + 0.5) * cell + oxs
  local cornerY = math.floor((gy + cyr - ey - oys) / cell + 0.5) * cell + oys
  return cornerX + ex - cxr, cornerY + ey - cyr
end

-- the game's build result messages, kept quiet while we try alignments
pcall(function()
  RegisterHook("/Script/BaquBuild.BaquBuilderComponent:ClientBuildResult", function(self, ok, wasPlace, reason)
    local success = safe(function() return ok:get() end)
    local why = safe(function() return reason:get():ToString() end) or ""
    MX.lastBuild = success and "" or why
  end)
end)

-- placing new things: the game's own builder does preview, grid, rotation and checks
function MX.builder() local pc = localController(); return pc and safe(function() return pc.Builder end) end
function MX.zones(on)
  local st = safe(function() return StaticFindObject("/Script/BaquBuild.Default__BaquBuildSettings") end)
  if not valid(st) then return end
  if on then
    if MX.oldZone == nil then MX.oldZone = safe(function() return st.bRequireBuildZone end) end
    pcall(function() st.bRequireBuildZone = false end)
  elseif MX.oldZone ~= nil then
    local v = MX.oldZone
    pcall(function() st.bRequireBuildZone = v end)
    MX.oldZone = nil
  end
end
-- a click while placing: the game normally confirms by itself; if it didn't, confirm for it
function MX.updateGhost(mx, my)
  local mv = MX.moving
  if not mv or not valid(mv.it.a) then return end
  local gx, gy = MX.ground(mx, my, mv.it.z)
  if not gx then return end
  mv.def = mv.def or MX.defOf(mv.it.a)
  local sx, sy = MX.gameSnap(mv.def, gx, gy, mv.it.z, mv.yaw)
  if sx then gx, gy = sx, sy else gx, gy = MX.gridSnap(mv.it, gx, gy) end
  if mv.x ~= gx or mv.y ~= gy or mv.shownYaw ~= mv.yaw then
    mv.x, mv.y, mv.shownYaw = gx, gy, mv.yaw
    MX.teleport(mv.it.a, gx, gy, mv.orig.z, { mv.orig.rot[1], mv.yaw, mv.orig.rot[3] })
    mv.def = mv.def or MX.defOf(mv.it.a)
    mv.fp = mv.fp or (mv.def and MX.footprint(mv.def)) or { ext = { X = 50, Y = 50, Z = 100 }, cen = { X = 0, Y = 0, Z = 0 } }
    mv.box = MX.obb(gx, gy, mv.orig.z, mv.yaw, mv.fp)
    mv.ok, mv.why = MX.spotFree(mv.box, mv.it.a, mv.def or MX.defOf(mv.it.a))
    MX.tint(mv.it.a, not mv.ok)
    if mv.ok then MX.status(nil) else MX.status("Can't place here: " .. tostring(mv.why) .. " is in the way", true) end
  end
  local bx = mv.box
  MX.drawFootprint(bx and bx.x or mv.x, bx and bx.y or mv.y, mv.orig.z, mv.yaw, mv.fp and mv.fp.ext or { X = 50, Y = 50 }, mv.ok and S.ok or S.bad)
  MX.statusAt(mx, my)
end

-- icon font
function MX.icons()
  if MX.glyphs then return MX.glyphs end
  MX.glyphs = {}
  local st = safe(function() return FindFirstOf("DCTUIStyle") end)
  if valid(st) then
    pcall(function() st.IconGlyphs:ForEach(function(k, v)
      local n = safe(function() return k:get():ToString() end)
      local g = safe(function() return v:get():ToString() end)
      if n and g then MX.glyphs[n] = g end
    end) end)
    MX.iconFont = safe(function() return st.IconFont end)
  end
  local names = {}
  for n in pairs(MX.glyphs) do names[#names + 1] = n end
  table.sort(names)
  log("icons: " .. #names .. " (" .. table.concat(names, " "):sub(1, 900) .. ")")
  return MX.glyphs
end

-- typing
MX.search = ""
-- renaming a rack or machine. the name box sits where Find is; the game's own rename call does the rest,
-- so it shows in the game's menus too and works for guests in co-op
function MX.startRename(it)
  if not it or (it.kind ~= "rack" and it.kind ~= "util") then return false end
  MX.mode = "view"; MX.tool = nil
  pcall(MX.closePie)
  local cur = it.kind == "rack" and textOf(safe(function() return it.a.CustomRackName end)) or textOf(safe(function() return it.a.CustomName end))
  MX.renaming = { it = it, text = cur or (it.name or itemName(it) or ""), was = it.name or itemName(it) }
  MX.searching = true
  map.rebuildTop = true
  toast("Empty name puts the game's own name back", 6)
  return true
end
function MX.applyRename()
  local r = MX.renaming
  MX.renaming = nil; MX.searching = false; map.rebuildTop = true
  if not r then return end
  if not MX.refresh(r.it) then toast("That one is gone", 2, 0, 0, "Warning"); return end
  local name = (r.text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local pc = localController()
  local fn = r.it.kind == "rack" and "ServerRenameRack" or "ServerRenameMachine"
  local ok = pc ~= nil and pcall(function() pc[fn](pc, r.it.a, name) end)
  log(string.format("rename %s via %s: %s", tostring(r.it.key), fn, tostring(ok)), "rename")
  if not ok then toast("Couldn't rename it", 2, 0, 0, "Warning"); return end
  r.it.name = nil
  later(300, function() r.it.name = nil; map.needScan = true; map.layoutDirty = true end)
  toast(name ~= "" and ("Renamed to " .. name) or "Name reset", 1, 0, 0, "Check")
end
function MX.typeChar(ch)
  if MX.renaming then
    local r = MX.renaming
    if ch == "\b" then r.text = r.text:sub(1, -2)
    else
      local pc = localController()
      if ch:match("%a") and pc and (MX.down(pc, "LeftShift") or MX.down(pc, "RightShift")) then ch = ch:upper() end
      r.text = (r.text .. ch):sub(1, 32)
    end
    map.rebuildTop = true
    return
  end
  if MX.mode == "view" then
    if ch == "\b" then MX.find = (MX.find or ""):sub(1, -2) else MX.find = ((MX.find or "") .. ch):sub(1, 30) end
    MX.findIdx = 0
    MX.findGo(1)
    map.rebuildTop = true
    return
  end
  if ch == "\b" then MX.search = MX.search:sub(1, -2) else MX.search = (MX.search .. ch):sub(1, 30) end
  MX.buildPage = 1
  map.rebuildTop = true
end

-- map tick
function MX.tick(mx, my)
  local okP, errP = pcall(MX.updatePie)
  if not okP and not MX.pieErr then MX.pieErr = true; log("pie error: " .. tostring(errP)) end
  pcall(MX.updatePlace, mx, my)
  pcall(MX.nearClip)
  if MX.tool and mx then
    local okT, errT = pcall(MX.toolMove, mx, my)
    if not okT and not MX.toolErr then MX.toolErr = true; log("tool error: " .. tostring(errT)) end
  end
  local ok, err = pcall(K.tick, mouseCanvas(map.world))
  if not ok and not MX.kitErr then MX.kitErr = true; log("ui kit error: " .. tostring(err)) end
  -- caret blink
  if MX.caret then pcall(function() MX.caret:SetRenderOpacity((math.floor(os.clock() * 2) % 2 == 0) and 1 or 0) end) end
end

-- icons: the game's names are capitalized ("Build", "Map")
function MX.glyph(...)
  local g = MX.icons()
  if not MX.glyphLower then
    MX.glyphLower = {}
    for k, v in pairs(g) do MX.glyphLower[k:lower()] = v end
  end
  for _, n in ipairs({ ... }) do
    local v = g[n] or MX.glyphLower[n:lower()]
    if v then return v end
  end
end
-- a buildable from another mod (DCT ModKit buildables/*.json) can bring its own picture. the ModKit paints it on
-- the game's cards; when it runs us, its list of buildables says where the picture is
function MX.modPicture(def)
  if not KIT then return nil end
  local ok, b = pcall(require, "dctmk.buildables")
  if not ok or type(b) ~= "table" or type(b.entries) ~= "table" then return nil end
  local k = okey(def)
  for _, e in ipairs(b.entries) do
    if valid(e.def) and okey(e.def) == k then
      if valid(e.texture) then return e.texture end
      if type(e.picture) == "string" and e.picture ~= "" then
        local krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
        local t = safe(function() return krl:ImportFileAsTexture2D(worldOf(), e.picture) end)
        if valid(t) then log("picture for " .. tostring(e.id) .. " from " .. tostring(e.mod)); return t end
      end
      return nil
    end
  end
  return nil
end
-- item pictures: load the soft reference the game stores
function MX.iconTexture(def)
  MX.texCache = MX.texCache or {}
  local k = okey(def) or "?"
  if MX.texCache[k] ~= nil then return MX.texCache[k] or nil end
  local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  local tex = safe(function() return ksl:LoadAsset_Blocking(def.Icon) end)
  if not valid(tex) then
    local path = safe(function() return ksl:Conv_SoftObjectReferenceToString(def.Icon):ToString() end)
      or safe(function() return ksl:Conv_SoftObjectReferenceToString(def.Icon) end)
    if type(path) == "string" and path ~= "" then
      tex = safe(function() return StaticFindObject(path) end)
      if not valid(tex) and LoadAsset then tex = safe(function() return LoadAsset(path) end) end
    end
  end
  MX.texCache[k] = valid(tex) and tex or false
  if not MX.texLogged then MX.texLogged = true; log("item icons loaded: " .. tostring(valid(tex))) end
  return valid(tex) and tex or nil
end

-- placing
function MX.hideBuilderHud(b, hide)
  local hud = safe(function() return b.HUDWidget end)
  if valid(hud) then pcall(function() hud:SetVisibility(hide and 1 or 4) end) end
end
function MX.startPlace(item)
  if MX.dozer then MX.dozerOff() end
  if not item or not hostOnly() then return end
  -- most recent first, ten at most
  for i, n in ipairs(MX.recent) do if n == item.name then table.remove(MX.recent, i); break end end
  table.insert(MX.recent, 1, item.name)
  while #MX.recent > 10 do table.remove(MX.recent) end
  pcall(MX.saveRecent)
  MX.cancelMove(); MX.cancelPlace(); MX.closePie(); MX.tool = nil
  MX.placing = { item = item, yaw = 0 }
  local b = MX.builder()
  if valid(b) and pcall(function() b:BeginPlacement(item.def, nil, 0, true) end) then
    local prev = safe(function() return b.Preview end)
    MX.placing.builder = b
    pcall(function() b:SetComponentTickEnabled(false) end)
    MX.hideBuilderHud(b, true)
    if valid(prev) then MX.placing.preview = prev; MX.placing.prevKey = okey(prev) end
    MX.placing.sessionAt = os.clock()
  end
  log("place " .. item.name .. " preview=" .. tostring(MX.placing.preview ~= nil))
end
function MX.cancelPlace()
  if MX.lineW then MX.lineW("gx"); MX.lineW("gy") end
  local pl = MX.placing
  if not pl then return end
  MX.placing = nil
  if pl.builder and valid(pl.builder) then
    MX.hideBuilderHud(pl.builder, false)
    pcall(function() pl.builder:SetComponentTickEnabled(true) end)
    pcall(function() pl.builder:EndSession() end)
  end
  MX.status(nil)
  removeAll(MX.ghost); MX.ghost = nil
end
function MX.updatePlace(mx, my)
  MX.placeGhost(mx, my)
  MX.placePrice()
  MX.snapGuides()
end
function MX.placeGhost(mx, my)
  local pl = MX.placing
  if not pl or not mx then return end
  local gx, gy = MX.ground(mx, my)
  if not gx then return end
  local ck = string.format("%d|%d|%d", math.floor(gx / 5), math.floor(gy / 5), math.floor(pl.yaw or 0))
  if ck ~= pl.snapKey then
    pl.snapKey = ck
    local sx, sy = MX.gameSnap(pl.item.def, gx, gy, MX.buildZ(), pl.yaw)
    if sx then pl.x, pl.y = sx, sy else pl.x, pl.y = MX.snapNew(pl.item, gx, gy, pl.yaw) end
  elseif not pl.x then return end
  local fp = MX.footprint(pl.item.def)
  local box = MX.obb(pl.x, pl.y, MX.buildZ(), pl.yaw, fp)
  pl.ok, pl.why = MX.spotFree(box, nil, pl.item.def)
  pl.reason, pl.guess = false, not pl.ok
  local refused = MX.blocked[MX.spotKey(pl.item.def, pl.x, pl.y, pl.yaw)]
  if refused then pl.ok, pl.why, pl.reason, pl.guess = false, refused, true, false end
  -- ask the builder for its preview each frame: the game can replace it, and an old one may already be freed
  local b = pl.builder and MX.builder()
  -- the game swaps its preview right after a placement. wait, then restart the session like its build mode does
  if pl.holdUntil then
    if os.clock() < pl.holdUntil then return end
    pl.holdUntil = nil
    if b and valid(b) then
      pcall(function() b:EndSession() end)
      pcall(function() b:BeginPlacement(pl.item.def, nil, 0, true) end)
      pcall(function() b:SetComponentTickEnabled(false) end)
      MX.hideBuilderHud(b, true)
    end
    pl.prevKey, pl.shownAt, pl.shownOk = nil, nil, nil
    pl.sessionAt = os.clock()
    return
  end
  local prev = b and safe(function() return b.Preview end)
  if prev ~= nil and valid(prev) then
    local k = okey(prev)
    if k ~= pl.prevKey then pl.prevKey, pl.shownOk, pl.shownAt = k, nil, nil end
    pl.preview = prev
    local at = string.format("%.1f|%.1f|%d", pl.x, pl.y, math.floor(pl.yaw or 0))
    if at ~= pl.shownAt then pl.shownAt = at; MX.teleport(prev, pl.x, pl.y, MX.buildZ(), { 0, pl.yaw, 0 }) end
    if pl.shownOk ~= pl.ok and not pl.holdUntil and os.clock() - (pl.sessionAt or 0) > 0.5 then pl.shownOk = pl.ok; MX.ghostColor(prev, pl.ok) end
  else
    pl.preview, pl.prevKey = nil, nil
  end
  MX.drawFootprint(box.x, box.y, MX.buildZ(), pl.yaw, fp.ext, pl.ok and S.ok or S.bad)
  if pl.ok then MX.status(pl.item.name .. "  ·  " .. money(pl.item.cost))
  elseif pl.reason then MX.status(tostring(pl.why), true)
  else MX.status("Can't place here: " .. tostring(pl.why) .. " is in the way", true) end
  MX.statusAt(mx, my)
end
-- place one thing; tries the game's grid alignments, then free placement. returns ok, reason
MX.blocked = {}
function MX.spotKey(def, x, y, yaw) return string.format("%s|%d|%d|%d", okey(def) or "?", math.floor(x / 5), math.floor(y / 5),
    math.floor((yaw or 0) % 360)) end
function MX.placeAt(def, x, y, yaw, item)
  local b = MX.builder()
  if not valid(b) then return false, "no build tools" end
  local bz = MX.buildZ()
  local gx, gy, _, gtf = MX.gameSnap(def, x, y, bz, yaw)
  local px, py = gx or x, gy or y
  local tf = gtf or MX.transform(x, y, bz, yaw)
  MX.lastBuild = nil
  pcall(function() b:ServerRequestPlace(def, tf, 1, nil, nil, 0) end)
  local result = MX.lastBuild
  log(string.format("place at %.1f,%.1f yaw %.0f: %s", px, py, yaw or 0, (result == "" or result == nil) and "ok" or tostring(result)), "place")
  if result == "" or result == nil then return true end
  local first = result
  -- a grid refusal can be a half-cell off: try the neighbours, but keep the first reason
  if item and tostring(result):lower():find("align") then
    local cell = MX.cell()
    for _, sft in ipairs({ { cell / 2, 0 }, { 0, cell / 2 }, { cell / 2, cell / 2 } }) do
      local sx, sy = MX.snapNew(item, x, y, yaw, sft[1], sft[2])
      MX.lastBuild = nil
      pcall(function() b:ServerRequestPlace(def, MX.transform(sx, sy, bz, yaw), 1, nil, nil, 0) end)
      if MX.lastBuild == "" or MX.lastBuild == nil then return true end
    end
  end
  MX.blocked[MX.spotKey(def, px, py, yaw)] = first
  return false, first
end
function MX.confirmPlace()
  local pl = MX.placing
  if not pl or not pl.x then return "keep" end
  if pl.why == "afford" then toast("Not enough money for " .. pl.item.name, 3); return "keep" end
  -- red because something seems to be in the way: let the game decide, it says why when it doesn't want it
  if pl.ok == false and not pl.guess then
    toast(pl.reason and tostring(pl.why) or ("Can't place it there: " .. tostring(pl.why) .. " is in the way"), 3)
    return "keep"
  end
  local before = MX.keysNow()
  local ok, why = MX.placeAt(pl.item.def, pl.x, pl.y, pl.yaw, pl.item)
  log(string.format("place %s at %.0f,%.0f: %s %s", pl.item.name, pl.x, pl.y, tostring(ok), tostring(why)))
  if ok then MX.recordPlaced(before, "place " .. pl.item.name) else toast(why or "Can't place it there", 3) end
  pl.shownOk = nil
  if ok then pl.holdUntil = os.clock() + 0.35; pl.preview = nil end
  map.needScan = true; MX.placedAt = nil; MX.obs = nil
  return "keep"
end

-- bottom bar --------------------------------------------------
function MX.buildBar()
  MX.bb("buildBar", MX.mode)
  MX.drawBar()
  if MX.mode ~= MX.barShownMode then
    MX.barShownMode = MX.mode
    pcall(K.enter, map.barWidgets, "barfade", 0.14, { dy = 5, op = 0 })
  end
end
function MX.drawBar()
  K.setup()
  removeAll(map.barWidgets); map.barWidgets = {}
  K.clear("bar")
  local keep = {}
  for _, h in ipairs(map.hits) do if h.card or h.pie then keep[#keep + 1] = h end end
  map.hits = keep
  MX.hover = {}
  if not map.ui or not map.vw then return end
  local ui = map.ui
  local G = map.barWidgets
  local hits = map.hits
  local CW, CH = map.vw / map.scale, map.vh / map.scale
  local mg = K.t.margin or 24
  local W = math.min(CW - 2 * mg, (MX.sfPlace and MX.sfPlace()) and 1700 or 1560) -- a bit wider when the floor switch needs room
  local pad = K.t.cardPad or 16
  local build = MX.mode == "build"
  local H = build and 290 or (2 * pad + 16 + 2 * (K.t.control or 36) + 26 + 16 + K.t.keyH)
  if MX.mode == "settings" then H = 2 * pad + 16 + 3 * (K.t.control or 36) + 2 * 26 + 16 + K.t.keyH end
  if not build then H = math.max(H, 2 * pad + 16 + 3 * 36 + 10 + 4 + 62) end
  -- build categories wrap onto more rows when they don't fit
  local catRows, catLayout = 1, nil
  if build then
    local cat0 = MX.catalog()
    local avail = W - 2 * pad - 150 - pad
    local rowW, rows = 0, 1
    catLayout = {}
    for i, c in ipairs(cat0.cats) do
      local w = K.width(c, K.t.smallT) + 24
      local ic = MX.catIcon(c)
      if ic and MX.glyph and MX.glyph(table.unpack(ic)) then w = w + math.floor(K.t.smallT * 1.35) + 7 end
      if rowW > 0 and rowW + w > avail then rows = rows + 1; rowW = 0 end
      catLayout[i] = { row = rows, x = rowW, w = w }
      rowW = rowW + w + 4
    end
    catRows = rows
    H = H + 4 + catRows * ((K.t.controlS or 28) + 4)
  end
  local x, y = (CW - W) / 2, CH - mg * 0.75 - H
  local ctlS = K.t.controlS or 28
  local ctl = K.t.control or 36
  K.panel(ui, K.BAR, x, y, W, H, { group = G, radius = K.t.radius + 2 })

  -- mode switcher on the left
  local modes = {
    { "view", "View", { "Visibility", "Eye", "View", "Map", "Explore" }, MX.KEYCHOICES[cfg.keyMap or 1] },
    { "build", "Build", { "Build", "Construction", "Hammer", "Handyman" }, MX.KEYCHOICES[cfg.keyBuild or 3] },
  }
  modes[#modes + 1] = { "settings", "Settings", { "Settings", "Tune" }, nil }
  local tileW = 150
  local th = math.min(ctl, (H - 2 * pad - 2 * 6) / #modes)
  local ty0 = y + pad
  if build then th = ctl; ty0 = y + pad end
  K.text(ui, "Mode", { size = K.t.caption, weight = "SemiBold", color = S.muted, caps = true, x = x + pad + 2, y = ty0 - 2, w = tileW, h = 14, group = G })
  ty0 = ty0 + 16
  th = math.min(th, #modes > 2 and 36 or ctl, (y + H - pad - ty0 - (#modes - 1) * 5 - 38) / #modes)
  for i, m in ipairs(modes) do
    local on = MX.mode == m[1]
    local ty = ty0 + (i - 1) * (th + 5)
    K.button(ui, { tag = "bar", group = G, x = x + pad, y = ty, w = tileW, h = th, text = m[2], icon = m[3], kind = K.TAB, selected = on,
      align = 0, pad = 12, size = K.t.body, hits = hits, sound = "TabSound",
      fn = function() MX.mode = m[1]; MX.searching = false; MX.tool = nil; map.rebuildTop = true end })
    if m[4] then
      local kw = K.t.keyH - 4
      K.keycap(ui, m[4], x + pad + tileW - kw - 8, ty + (th - kw) / 2, G, kw)
    end
  end
  -- your money, always in view under the mode buttons
  do
    local my0 = ty0 + #modes * (th + 5) + 4
    local mh = math.min(54, y + H - pad - my0)
    if mh >= 34 and cfg.moneyBox ~= false then
      local ins = K.panelLook(K.INSET)
      K.box(ui, ins.fill, ins.outline, 1, K.t.small + 1, x + pad, my0, tileW, mh, G)
      K.text(ui, "Money", { size = K.t.caption, weight = "SemiBold", color = S.muted, caps = true, x = x + pad + 12, y = my0 + 5, w = tileW - 20, h = 14,
          group = G })
      local txt = MX.moneyLabel(MX.money())
      MX.moneyShown = txt
      MX.moneyW = K.text(ui, txt, { size = K.t.body + 1, weight = "SemiBold", color = S.money, x = x + pad + 12, y = my0 + mh - 30, w = tileW - 20, h = 26,
          group = G })
    else
      MX.moneyW = nil
    end
  end
  local cx0 = x + pad + tileW + pad
  K.box(ui, alpha(S.text, 0.07), nil, 0, 0, cx0 - pad / 2, y + pad, 1, H - 2 * pad, G)
  local cw = x + W - pad - cx0
  -- X button
  local closeS = 30
  K.button(ui, { tag = "bar", group = G, tip = "Close the map  ·  Esc", x = x + W - pad - closeS + 6, y = y + pad - 10, w = closeS, h = closeS,
      kind = K.GHOST, radius = 8,
    icon = { "Close", "X", "Cross" }, text = (MX.glyph and MX.glyph("Close", "X", "Cross")) and "" or "×", size = K.t.body,
    hits = hits, sound = "MenuCloseSound", fn = function() map.closeReq = true end })

  local function caption(t, sx, sy) K.text(ui, t, { size = K.t.caption, weight = "SemiBold", color = S.muted, caps = true, x = sx + 2, y = sy, w = 300,
      h = 14, group = G }) end
  -- segmented control: joined buttons inside an inset track
  local function seg(items, sx, sy, h, size)
    size = size or K.t.smallT
    local ws, total = {}, 4
    for i, it in ipairs(items) do
      local g = it.icon and MX.glyph and MX.glyph(table.unpack(it.icon))
      ws[i] = it.w or math.ceil(K.width(it.text or "", size) + (g and (math.floor(size * 1.35) + 7) or 0) + 30)
      total = total + ws[i] + (i > 1 and 2 or 0)
    end
    local ins = K.panelLook(K.INSET)
    K.box(ui, ins.fill, ins.outline, 1, K.t.small + 1, sx, sy, total, h, G)
    local bx = sx + 2
    for i, it in ipairs(items) do
      K.button(ui, { tag = "bar", group = G, x = bx, y = sy + 2, w = ws[i], h = h - 4, text = it.text, icon = it.icon, kind = K.SEGMENT, tip = it.tip,
        selected = it.on, size = size, radius = K.t.small - 1, hits = hits, fn = it.fn })
      bx = bx + ws[i] + 2
    end
    return total
  end
  local function hintRow(list)
    local hy = y + H - pad - K.t.keyH + 2
    K.hints(ui, list, cx0, hy, G)
  end

  if MX.mode == "view" then
    local cy1 = y + pad + 16
    local cy2 = cy1 + ctl + 26
    caption("Your hall", cx0, y + pad - 2)
    local nr, nok, nwarn, nbad, noff, nmach = 0, 0, 0, 0, 0, 0
    for _, it in ipairs(map.items) do
      if it.kind ~= "other" then nmach = nmach + 1 end
      if it.kind == "rack" then
        nr = nr + 1
        local h = MX.health(it)
        if h == "ok" then nok = nok + 1 elseif h == "warn" then nwarn = nwarn + 1 elseif h == "bad" then nbad = nbad + 1 else noff = noff + 1 end
      end
    end
    local sx2, sy2 = cx0, cy1 + (ctl - K.t.chipH) / 2
    local function stat(txt, col) local w = K.chip(ui, txt, sx2, sy2, col, G, { dot = true }); sx2 = sx2 + w + 8 end
    if nr == 0 then
      stat(nmach .. (nmach == 1 and " machine" or " machines"), S.sub)
      stat("No racks yet", S.muted)
    else
      stat(nr .. (nr == 1 and " rack" or " racks"), S.sub)
      stat(nok .. " running", S.ok)
    end
    if nwarn > 0 then stat(nwarn .. " need attention", S.warn) end
    if nbad > 0 then stat(nbad .. " with problems", S.bad) end
    if noff > 0 then stat(noff .. " off", S.muted) end
    local cx = sx2 + 20
    caption("Labels and health", cx, y + pad - 2)
    local lw = seg({
      { tip = "Show machine names", text = "Names", on = cfg.mapNames, icon = { "Label", "Tag", "Text" }, fn = function() cfg.mapNames = not cfg.mapNames;
          saveConfig(); map.rebuildTop = true; map.layoutDirty = true end },
      { tip = "Colour machines by how they're doing", text = "Health", on = cfg.mapHealth, icon = { "Favorite", "Heart", "Shield" },
          fn = function() cfg.mapHealth = not cfg.mapHealth; saveConfig(); map.rebuildTop = true; map.sig = "" end },
      { tip = "Mark machines that have a problem", text = "Problems", on = cfg.mapProblems, icon = { "Warning", "Error", "Alert" },
          fn = function() cfg.mapProblems = not cfg.mapProblems; saveConfig(); map.rebuildTop = true; map.sig = "" end },
    }, cx, cy1, ctl)
    do
      local ox = cx + lw + 28
      caption("Overlay", ox, y + pad - 2)
      local function ovb(n, label) return { tip = ({ [0] = "No overlay", "Power load on each machine", "Cooling load on each machine",
          "What each rack earns", "Liquid cooling: coolant plants, manifolds and the racks they feed" })[n], text = label, on = (cfg.mapOverlay or 0) == n,
              fn = function()
        cfg.mapOverlay = ((cfg.mapOverlay or 0) == n and n ~= 0) and 0 or n; saveConfig(); map.rebuildTop = true; map.layoutDirty = true
        for _, mk in ipairs(map.markers or {}) do mk.color = nil end
        for _, it in ipairs(map.items or {}) do it._ov = nil end
        map.needScan = true
      end } end
      local ovw = seg({ ovb(0, "Off"), ovb(1, "Power"), ovb(2, "Cooling"), ovb(3, "Profit"), ovb(4, "Coolant") }, ox, cy1, ctl)
      -- the floor switch lives on the top row, after the overlays, where there's room for it
      if MX.sfPlace() then
        local items = { { text = "Ground", tip = "Ground floor  ·  Page Down", on = (MX.floor or 1) == 1, fn = function() MX.setFloor(1) end },
          { text = "Upper", tip = "Upper floor  ·  Page Up", on = MX.floor == 2, fn = function() MX.setFloor(2) end } }
        local fx2 = ox + ovw + 28
        local right = x + W - pad - 40 -- keep clear of the close button
        local need = 4
        for k, it in ipairs(items) do need = need + math.ceil(K.width(it.text, K.t.smallT) + 30) + (k > 1 and 2 or 0) end
        if fx2 + need <= right then
          caption("Floor", fx2, y + pad - 2)
          seg(items, fx2, cy1, ctl)
          MX.floorDrawn = true
        else
          MX.floorDrawn = false
        end
      end
    end
    -- row 2: camera and time
    caption("Camera", cx0, cy2 - 18)
    cx = cx0 + seg({
      { tip = "Look straight down  ·  T", text = "Top-down", on = map.cam.pitch < -80, fn = function() map.cam.pitch = -89.5; map.rebuildTop = true end },
      { tip = "Tilted view  ·  T", text = "Angled", on = map.cam.pitch >= -80, fn = function() map.cam.pitch = -55; map.rebuildTop = true end },
    }, cx0, cy2, ctl) + 8
    local bw = K.width("Back to me", K.t.smallT) + 48
    K.button(ui, { tag = "bar", group = G, x = cx, y = cy2, w = bw, h = ctl, text = "Back to me", icon = { "MyLocation", "Person", "Home", "Target" },
        tip = "Centre on your character  ·  Space",
      kind = K.SECONDARY, size = K.t.smallT, hits = hits, fn = function() MX.home() end })
    cx = cx + bw + 28
    caption("Time", cx, cy2 - 18)
    local paused = isPaused()
    local tl = { { tip = "Pause the game", text = paused and "Paused" or "Pause", icon = { "Pause", "PauseCircle" }, on = paused,
        fn = function() setPaused(not isPaused()); later(300, function() map.rebuildTop = true end) end } }
    for _, sp in ipairs({ 1, 2, 3, 5 }) do
      tl[#tl + 1] = { tip = "Run the game at " .. sp .. "× speed", text = sp .. "×", w = 44, on = (not paused) and SPEEDS[speedIdx] == sp, fn = function()
        if isPaused() then setPaused(false) end
        for i, v in ipairs(SPEEDS) do if v == sp then changeSpeed(i - speedIdx) end end
        later(200, function() map.rebuildTop = true end)
      end }
    end
    local tw2 = seg(tl, cx, cy2, ctl)
    do
      local fx = cx + tw2 + 28
      local fw, fh = 230, ctl
      if MX.renaming and not MX.searching then MX.renaming = nil end -- clicked away: drop it
      if MX.renaming then
        local r = MX.renaming
        caption("Rename " .. tostring(r.was or ""):sub(1, 24), fx, cy2 - 18)
        MX.inputBox(ui, G, hits, { x = fx, y = cy2, w = fw, h = fh, text = r.text, placeholder = "New name", focus = true,
          onFocus = function() MX.searching = true; map.rebuildTop = true end,
          onClear = function() r.text = ""; MX.searching = true; map.rebuildTop = true end })
      else
      caption("Find", fx, cy2 - 18)
      local q = MX.find or ""
      local n = q ~= "" and #MX.findMatches() or nil
      MX.inputBox(ui, G, hits, { x = fx, y = cy2, w = fw, h = fh, text = q, placeholder = "Find a machine", focus = MX.searching and MX.mode == "view",
        count = n and (n == 0 and "none" or ((math.max(1, MX.findIdx or 1)) .. "/" .. n)), bad = n == 0,
        onFocus = function() MX.searching = true; map.rebuildTop = true end,
        onClear = function() MX.find = ""; MX.findIdx = 0; MX.searching = false; map.rebuildTop = true end })
      end
      local pw = math.ceil(K.width("Next problem", K.t.smallT) + K.t.smallT * 1.35 + 36)
      K.button(ui, { tag = "bar", group = G, x = fx + fw + 10, y = cy2, w = pw, h = ctl, text = "Next problem", icon = { "Warning", "Error", "Alert" },
          tip = "Jump to the next machine with a problem",
        kind = K.SECONDARY, size = K.t.smallT, hits = hits, fn = function() MX.nextProblem() end })
      -- fallback for narrow screens: second row, only if it really fits
      local fx2 = fx + fw + 10 + pw + 26
      if MX.sfPlace() and not MX.floorDrawn and fx2 + 170 <= x + W - pad then
        caption("Floor", fx2, cy2 - 18)
        seg({ { text = "Ground", tip = "Ground floor  ·  Page Down", on = (MX.floor or 1) == 1, fn = function() MX.setFloor(1) end },
          { text = "Upper", tip = "Upper floor  ·  Page Up", on = MX.floor == 2, fn = function() MX.setFloor(2) end } }, fx2, cy2, ctl)
      end
    end
    if MX.moving then hintRow({ { "LMB", "Put it here" }, { "R", "Turn" }, { "RMB", "Cancel" },
        { "Esc", "Cancel" } }) elseif MX.renaming then hintRow({ { "Type", "New name" }, { "Shift", "Capitals" }, { "Enter", "Save" }, { "Esc", "Cancel" } })
    elseif MX.searching then hintRow({ { "Type", "Find" }, { "Enter", "Next match" }, { "Backspace", "Delete" }, { "Esc", "Stop typing" } })
    elseif (cfg.mapOverlay or 0) == 4 then
      -- the coolant overlay explains itself
      hintRow({ { "LMB", "Select" }, { "WASD", "Move" }, { "Lines", "What feeds what" }, { "Green", "Coolant OK" }, { "Red", "Coolant problem" },
          { "Grey", "Air cooled" }, { "Esc", "Close" } })
    else
    hintRow({ { "LMB", "Select" }, { "RMB", "Turn" }, { "Wheel", "Zoom" }, { "WASD", "Move" }, { MX.KEYCHOICES[cfg.keyBuild or 3], "Build" },
        { "Esc", "Close" } })
    end
  elseif MX.mode == "settings" then
    local rowY = { y + pad + 16, y + pad + 16 + ctl + 26, y + pad + 16 + 2 * (ctl + 26) }
    local px = {}
    local function changed() saveConfig(); map.rebuildTop = true end
    local function group(row, title, items)
      local gx = px[row] or cx0
      caption(title, gx, rowY[row] - 18)
      local w = seg(items, gx, rowY[row], ctl)
      px[row] = gx + w + 26
    end
    local function onOff(key, a, b)
      return { { text = a or "On", on = cfg[key] ~= false, fn = function() cfg[key] = true; changed() end },
        { text = b or "Off", on = cfg[key] == false, fn = function() cfg[key] = false; changed() end } }
    end
    local function pick(key, labels)
      local t = {}
      for i, l in ipairs(labels) do t[#t + 1] = { text = l, on = (cfg[key] or 1) == i, fn = function() cfg[key] = i; changed() end } end
      return t
    end
    local function keyButton(row, title, key, other)
      local gx = px[row] or cx0
      caption(title, gx, rowY[row] - 18)
      local name = MX.KEYCHOICES[cfg[key]] or "?"
      local waiting = MX.keyCap == key
      local bw = 150
      local warn = (not waiting) and MX.keyClash(name)
      K.button(ui, { tag = "bar", group = G, x = gx, y = rowY[row], w = bw, h = ctl, text = waiting and "Press a key…" or (warn and (name .. "  ⚠") or name),
        icon = (not waiting) and { "Keyboard" } or nil, kind = waiting and K.PRIMARY or K.SECONDARY, size = K.t.body, hits = hits,
        textColor = warn and S.warn or nil,
        tip = warn and (warn:gsub("^%l", string.upper)) or "Click, then press the key you want",
        fn = function() MX.keyCap = (MX.keyCap == key) and nil or key; MX.captureOther = other; map.rebuildTop = true end })
      px[row] = gx + bw + 26
    end
    -- 4 columns that line up across the 3 rows
    local function segW(items, size)
      size = size or K.t.smallT
      local total = 4
      for k, it in ipairs(items) do
        local g = it.icon and MX.glyph and MX.glyph(table.unpack(it.icon))
        total = total + (it.w or math.ceil(K.width(it.text or "", size) + (g and (math.floor(size * 1.35) + 7) or 0) + 30)) + (k > 1 and 2 or 0)
      end
      return total
    end
    local resetW = math.ceil(K.width("Reset to defaults", K.t.smallT) + K.t.smallT * 1.35 + 34)
    local grid = {
      { { "key", "Map key", "keyMap", "keyBuild" }, { "key", "Build key", "keyBuild", "keyMap" },
        { "seg", "Starting camera", pick("mapTilt", { "Top-down", "Angled" }) }, { "seg", "Game HUD on map", onOff("mapHideHud", "Hide", "Show") } },
      { { "seg", "Snap guides", onOff("snapGuides") }, { "seg", "Paste preview", onOff("paste3D", "3D models", "Outline") },
        { "seg", "Bulldozer", onOff("dozeConfirm", "Click twice", "Instant") }, { "seg", "Money box", onOff("moneyBox") } },
      { { "seg", "Pan speed", pick("panSpeed", { "Slow", "Normal", "Fast" }) }, { "seg", "Zoom speed", pick("zoomSpeed", { "Slow", "Normal", "Fast" }) },
        { "seg", "Locked items", onOff("showLocked", "Show", "Hide") }, { "seg", "Crash recorder", onOff("blackBox") }, { "reset" } },
    }
    local colW = { 0, 0, 0, 0, 0 }
    for _, row in ipairs(grid) do
      for c, cell in ipairs(row) do
        local w = cell[1] == "key" and 150 or cell[1] == "reset" and resetW or segW(cell[3])
        colW[c] = math.max(colW[c], w, K.width(cell[2] or "", K.t.caption, true) + 4)
      end
    end
    local gap = math.max(22, math.floor((cw - colW[1] - colW[2] - colW[3] - colW[4] - colW[5] - 40) / 4))
    gap = math.min(gap, 48)
    for r, row in ipairs(grid) do
      local gx = cx0
      for c, cell in ipairs(row) do
        px[r] = gx
        if cell[1] == "key" then keyButton(r, cell[2], cell[3], cell[4])
        elseif cell[1] == "seg" then group(r, cell[2], cell[3])
        else
          K.button(ui, { tag = "bar", group = G, x = gx, y = rowY[r], w = resetW, h = ctl, text = "Reset to defaults", icon = { "Refresh", "Sync" },
              kind = K.GHOST,
            tip = "Put every Build Mode+ setting back the way it started", size = K.t.smallT, hits = hits, fn = function()
              for _, k in ipairs({ "keyMap", "keyBuild", "mapTilt", "moneyBox", "snapGuides", "paste3D", "dozeConfirm", "panSpeed", "zoomSpeed", "blackBox",
                  "mapHideHud", "showLocked" }) do cfg[k] = DEFAULTS[k] end
              changed(); toast("Build Mode+ settings reset", 1)
            end })
        end
        gx = gx + colW[c] + gap
      end
    end
    if MX.keyCap then hintRow({ { "Any letter or F-key", "Set it" }, { "Esc", "Cancel" } }) else
    hintRow({ { "Click", "Change a setting" }, { MX.KEYCHOICES[cfg.keyMap or 1], "View" }, { MX.KEYCHOICES[cfg.keyBuild or 3], "Build" }, { "Esc", "Close" } })
    end
  else
    -- search field
    local sw, sh = 250, ctl
    local sx, sy = cx0, y + pad
    local bcount
    if MX.search ~= "" then
      local q = MX.search:lower(); bcount = 0
      for _, it in ipairs(MX.catalog().items) do if it.name:lower():find(q, 1, true) or it.cat:lower():find(q, 1, true) then bcount = bcount + 1 end end
    end
    MX.inputBox(ui, G, hits, { x = sx, y = sy, w = sw, h = sh, text = MX.search, placeholder = "Search everything", focus = MX.searching,
      count = bcount and (bcount == 0 and "none" or tostring(bcount)), bad = bcount == 0,
      onFocus = function() MX.searching = true; map.rebuildTop = true end,
      onClear = function() MX.search = ""; MX.searching = false; MX.buildPage = 1; map.rebuildTop = true end })
    -- categories as tabs
    local cat = MX.catalog()
    local cats = {}
    for _, c in ipairs(cat.cats) do cats[#cats + 1] = c end
    -- the tab is remembered by name: "Recent" and "Favourites" come and go at the front and shift the rest
    if MX.buildCatName then for i, c in ipairs(cats) do if c == MX.buildCatName then MX.buildCat = i end end end
    MX.buildCat = clamp(MX.buildCat or 1, 1, #cats)
    MX.buildCatName = cats[MX.buildCat]
    local dzW = math.floor(K.width("Bulldozer", K.t.smallT) + K.t.smallT * 1.35 + 28)
    K.button(ui, { tag = "bar", group = G, x = sx + sw + 12, y = sy, w = dzW, h = sh, text = "Bulldozer",
        icon = { "Bulldozer", "Demolition", "Construction", "Delete" }, tip = "Sell machines for their full price  ·  X",
      kind = K.SECONDARY, selected = MX.dozer, selKind = K.DANGER, size = K.t.smallT, hits = hits,
      fn = function()
        MX.setBuildTool("doze")
        map.rebuildTop = true
      end })
    local uw = math.floor(K.width("Undo", K.t.smallT) + K.t.smallT * 1.35 + 28)
    local rw = math.floor(K.width("Redo", K.t.smallT) + K.t.smallT * 1.35 + 28)
    local hx = sx + sw + 12 + dzW + 8
    K.button(ui, { tag = "bar", group = G, x = hx, y = sy, w = uw, h = sh, text = "Undo", icon = { "Undo", "undo" }, kind = K.SECONDARY,
      size = K.t.smallT, disabled = #MX.undo == 0, hits = hits, fn = function() MX.doUndo() end })
    K.button(ui, { tag = "bar", group = G, x = hx + uw + 6, y = sy, w = rw, h = sh, text = "Redo", icon = { "redo", "Redo", "arrow_forward" },
        kind = K.SECONDARY, tip = "Redo  ·  Ctrl+Y",
      size = K.t.smallT, disabled = #MX.redo == 0, hits = hits, fn = function() MX.doRedo() end })
    MX.undoRect = { hx, sy, uw, sh }
    do
      local px = hx + uw + 6 + rw + 14
      local selW = math.ceil(K.width("Select", K.t.smallT) + K.t.smallT * 1.35 + 30)
      K.button(ui, { tag = "bar", group = G, x = px, y = sy, w = selW, h = sh, text = "Select",
          icon = { "ads_click", "select_all", "highlight_alt", "Mouse" }, tip = "Click or drag a box to copy machines  ·  V",
        kind = K.SECONDARY, selected = MX.tool == "select", size = K.t.smallT, hits = hits, fn = function() MX.setBuildTool("select") end })
      local pt = MX.clip and ("Paste " .. #MX.clip.list) or "Paste"
      local pw = math.ceil(K.width(pt, K.t.smallT) + K.t.smallT * 1.35 + 30)
      K.button(ui, { tag = "bar", group = G, x = px + selW + 6, y = sy, w = pw, h = sh, text = pt, icon = { "content_paste", "assignment", "Assignment" },
          tip = MX.clip and "Place copies of what you copied  ·  Ctrl+V" or "Copy something first with Select (V) or Ctrl+C",
        kind = K.SECONDARY, selected = MX.tool == "paste", disabled = not MX.clip, size = K.t.smallT, hits = hits,
            fn = function() MX.setBuildTool("paste") end })
      if MX.sfPlace() then
        local fx2 = px + selW + 6 + pw + 20
        seg({ { text = "Ground", tip = "Ground floor  ·  Page Down", on = (MX.floor or 1) == 1, fn = function() MX.setFloor(1) end },
          { text = "Upper", tip = "Upper floor  ·  Page Up", on = MX.floor == 2, fn = function() MX.setFloor(2) end } }, fx2, sy, sh)
      end
    end
    local cx0c, cy0c = cx0, sy + sh + 8
    for i, c in ipairs(cats) do
      local L = catLayout and catLayout[i] or { row = 1, x = 0, w = K.width(c, K.t.smallT) + 24 }
      local cx, cy = cx0c + L.x, cy0c + (L.row - 1) * (ctlS + 4)
      K.button(ui, { tag = "bar", group = G, x = cx, y = cy, w = L.w, h = ctlS, text = c, kind = K.TAB, selected = i == MX.buildCat and MX.search == "",
        icon = MX.catIcon and MX.catIcon(c) or nil, size = K.t.smallT, hits = hits, sound = "TabSound",
        fn = function() MX.buildCat = i; MX.buildCatName = c; MX.buildPage = 1; MX.search = ""; MX.searching = false; MX.tool = nil;
            map.rebuildTop = true end })
    end
    local top = math.max(sy + sh, cy0c + catRows * (ctlS + 4) - 4) + 14
    K.divider(ui, cx0, top - 7, cw, G)
    do
      local list = {}
      local q = MX.search:lower()
      for _, it in ipairs(cat.items) do
        if (q ~= "" and (it.name:lower():find(q, 1, true) or it.cat:lower():find(q, 1, true)))
            or (q == "" and MX.inCat(it, cats[MX.buildCat])) then list[#list + 1] = it end
      end
      -- locked items go after the ones you can build, or away if Settings says so
      do
        local open, shut = {}, {}
        for _, it in ipairs(list) do
          it.lockedAt = MX.lockedAt(it)
          if not it.lockedAt then open[#open + 1] = it elseif cfg.showLocked ~= false then shut[#shut + 1] = it end
        end
        for _, it in ipairs(shut) do open[#open + 1] = it end
        list = open
      end
      local cardW, cardH, gap = 148, H - (top - y) - pad - K.t.keyH - 12, 10
      local arrowW = ctlS
      local per = math.max(1, math.floor((cw - 2 * (arrowW + 8) + gap) / (cardW + gap)))
      local pages = math.max(1, math.ceil(#list / per))
      MX.buildPage = clamp(MX.buildPage or 1, 1, pages)
      MX.buildPages = pages
      if #list == 0 then
        K.icon(ui, { "SearchOff", "Search", "Info" }, 22, S.muted, cx0, top + 18, 30, 30, G)
        K.text(ui, q ~= "" and ("Nothing matches \"" .. MX.search .. "\"") or "Nothing to build here yet",
          { size = K.t.body, color = S.sub, x = cx0 + 36, y = top + 18, w = cw, h = 30, group = G })
      end
      local ix = cx0
      if pages > 1 then
        K.button(ui, { tag = "bar", group = G, x = ix, y = top + (cardH - 56) / 2, w = arrowW, h = 56, kind = K.GHOST, icon = { "ChevronLeft", "ArrowLeft" },
          text = (MX.glyph and MX.glyph("ChevronLeft", "ArrowLeft")) and "" or "‹", size = K.t.heading, disabled = MX.buildPage <= 1, hits = hits,
          fn = function() MX.buildPage = math.max(1, MX.buildPage - 1); map.rebuildTop = true end })
        ix = ix + arrowW + 8
      end
      for i = (MX.buildPage - 1) * per + 1, math.min(#list, MX.buildPage * per) do
        local item = list[i]
        local on = MX.placing and MX.placing.item == item
        local need = item.lockedAt
        local look = K.panelLook(on and K.HIGHLIGHT or K.CARD)
        local lift = {}
        local c = K.surface(ui, { tag = "bar", group = G, x = ix, y = top, w = cardW, h = cardH, kind = on and K.HIGHLIGHT or K.CARD,
          outline = on and (K.FocusOutline or S.accent) or look.outline, radius = K.t.radius, hits = hits,
          tip = need and (MX.lockText(need) .. "  ·  you're level " .. tostring(MX.level())) or nil, sound = need and "ErrorSound" or nil,
          fn = function()
            MX.searching = false
            if need then toast(MX.lockText(need), 2); return end
            MX.startPlace(item); map.rebuildTop = true
          end })
        lift[#lift + 1] = c.b
        local tex = K.picture(item.def)
        local nl, nsz = MX.fitLines(item.name, cardW - 16, K.t.smallT)
        if #nl > 1 then nsz = math.max(10, nsz - 1) end
        local lh = math.floor(nsz * 1.45 + 0.5)
        local nameTop = top + cardH - 32 - #nl * lh
        local picH = nameTop - top - 12
        local pic = math.min(picH, cardW - 24)
        if tex then
          local img = K.image(ui, tex, ix + (cardW - pic) / 2, top + 8 + (picH - pic) / 2, pic, pic, G)
          if need then pcall(function() img:SetRenderOpacity(0.35) end) end
          lift[#lift + 1] = img
        else
          local ic = K.icon(ui, { "Inventory", "Category", "Widgets", "Box" }, 28, S.muted, ix, top + 8, cardW, picH, G)
          if ic then lift[#lift + 1] = ic end
        end
        for li, ln in ipairs(nl) do
          lift[#lift + 1] = K.text(ui, ln, { size = nsz, weight = "SemiBold", color = need and S.sub or nil, x = ix + 6, y = nameTop + (li - 1) * lh,
              w = cardW - 12, h = lh, align = 1, group = G })
        end
        if need then
          lift[#lift + 1] = K.text(ui, "Level " .. need, { size = K.t.smallT, weight = "SemiBold", color = S.bad, x = ix + 6, y = top + cardH - 26,
              w = cardW - 12, h = 20, align = 1, group = G })
          local _, ct = K.chip(ui, "Locked", ix + 8, top + 8, S.bad, G)
          if ct then lift[#lift + 1] = ct end
        else
          lift[#lift + 1] = K.text(ui, MX.priceLabel(item.cost), { size = K.t.smallT, weight = "SemiBold", color = S.money, x = ix + 6, y = top + cardH - 26,
              w = cardW - 12, h = 20, align = 1, group = G })
        end
        do
          local fav = MX.favs and MX.favs[item.name]
          local st = K.text(ui, fav and "★" or "☆", { size = K.t.body + 2, weight = "SemiBold", color = fav and S.warn or alpha(S.text, 0.35),
              x = ix + cardW - 30, y = top + 4, w = 26, h = 24, align = 1, group = G })
          lift[#lift + 1] = st
          local nm = item.name
          hits[#hits + 1] = { rect = { ix + cardW - 34, top, 34, 30 }, fn = function() K.sound("ClickSound"); MX.toggleFav(nm) end }
        end
        c.lift = lift
        ix = ix + cardW + gap
      end
      if pages > 1 then
        local ax = x + W - pad - arrowW
        K.button(ui, { tag = "bar", group = G, x = ax, y = top + (cardH - 56) / 2, w = arrowW, h = 56, kind = K.GHOST, icon = { "ChevronRight", "ArrowRight" },
          text = (MX.glyph and MX.glyph("ChevronRight", "ArrowRight")) and "" or "›", size = K.t.heading, disabled = MX.buildPage >= pages, hits = hits,
          fn = function() MX.buildPage = math.min(pages, MX.buildPage + 1); map.rebuildTop = true end })
        -- page dots
        local dw = pages * 12
        local dx = x + W - pad - dw
        local dy = y + H - pad - K.t.keyH / 2 - 3
        for p = 1, pages do
          K.box(ui, p == MX.buildPage and S.accent or alpha(S.text, 0.2), nil, 0, 3, dx + (p - 1) * 12, dy, 6, 6, G)
        end
      end
      if MX.searching then
        hintRow({ { "Type", "Search" }, { "Backspace", "Delete" }, { "Enter", "Done" }, { "Esc", "Stop typing" } })
      elseif MX.dozer then
        hintRow({ { "LMB", "Select" }, { "LMB", "Click again to demolish" }, { "Shift+LMB", "Demolish at once" }, { "Esc", "Close" } })
      elseif MX.placing then
        hintRow({ { "LMB", "Place" }, { "R", "Turn" }, { "Ctrl+Z", "Undo" }, { "RMB", "Stop placing" }, { "Esc", "Cancel" } })
      else
        if MX.moving then hintRow({ { "LMB", "Put it here" }, { "R", "Turn" }, { "RMB", "Cancel" }, { "Esc", "Cancel" } }) else
        hintRow({ { "LMB", "Pick something to build" }, { "Type", "Search" }, { "V", "Select" }, { "X", "Bulldozer" },
            { MX.KEYCHOICES[cfg.keyMap or 1], "View" }, { "Esc", "Close" } })
        end
      end
    end
  end
  map.barRect = { x, y, W, H }
  -- slide up when the panel or its mode changes
  local sig = MX.mode .. (MX.buildCat or 1)
  if MX.barSig ~= sig then
    MX.barSig = sig
    K.enter(G, "bar", 0.18, { dy = MX.barOpened and 8 or 22, op = MX.barOpened and 0.35 or 0 })
    MX.barOpened = true
  end
end

-- action wheel ------------------------------------------------
MX.PIE_ICONS = {
  { "duplicate", { "content_copy", "ContentCopy", "Copy", "FileCopy" } }, { "fill", { "add_box", "Add", "inventory_2", "Extension" } },
      { "upgrade", { "Upgrade", "upgrade", "arrow_upward" } },
  { "move", { "open_with", "pan_tool", "drag_pan", "Move", "control_camera" } }, { "rotate", { "rotate_right", "Refresh", "Sync", "autorenew" } },
  { "zoom", { "zoom_in", "Search", "Visibility" } }, { "sell", { "Sell", "Delete", "Money", "Trash" } },
  { "turn on", { "Power", "Bolt" } }, { "turn off", { "PowerOff", "Power", "Bolt" } }, { "fix", { "Repair", "Wrench", "Build" } },
  { "repair", { "Repair", "Wrench", "Build" } }, { "mode", { "Swap", "Mode", "Tune" } }, { "mining", { "Mining", "Diamond" } },
  { "cloud", { "Cloud" } }, { "project", { "Projects", "Folder", "Work" } }, { "paint", { "Paint", "Brush" } },
  { "rename", { "Edit", "edit", "drive_file_rename_outline", "Label", "Description" } },
}
function MX.pieIcon(label)
  local l = label:lower()
  for _, p in ipairs(MX.PIE_ICONS) do if l:find(p[1], 1, true) then return p[2] end end
end
function MX.closePie()
  K.clear("pie")
  if MX.pieBox then pcall(function() MX.pieBox:RemoveFromParent() end) end
  removeAll(MX.pieWidgets); MX.pieWidgets = {}
  local keep = {}
  for _, h in ipairs(map.hits) do if not h.pie then keep[#keep + 1] = h end end
  map.hits = keep
  MX.pie, MX.pieRect, MX.armedSell, MX.pieItems, MX.pieBox, MX.pieSlot = nil, nil, nil, nil, nil, nil
  map.layoutDirty = true
end
function MX.openPie(it, armed)
  MX.closePie()
  if armed then MX.armedSell = armed end
  K.setup()
  local ui = map.ui
  local acts = MX.pieActions(it)
  MX.pie = it
  MX.pieWidgets, MX.pieItems = {}, {}
  local n = #acts
  local size = K.t.smallT + 1
  local bh = (K.t.control or 36) - 2
  local bw = 0
  for _, a in ipairs(acts) do bw = math.max(bw, K.width(a.danger and "Click to confirm" or a.label, size) + size * 1.6 + 34) end
  bw = math.max(bw, 128)
  -- grow the ring until no two buttons touch
  local R = 120
  for _ = 1, 60 do
    local pts, clash = {}, false
    for i = 1, n do
      local ang = -math.pi / 2 + (i - 1) * 2 * math.pi / n
      pts[i] = { math.cos(ang) * R, math.sin(ang) * R * 0.8 }
    end
    for i = 1, n do
      for j = i + 1, n do
        if math.abs(pts[i][1] - pts[j][1]) < bw + 10 and math.abs(pts[i][2] - pts[j][2]) < bh + 8 then clash = true end
      end
      -- keep clear of the name tag in the middle
      if math.abs(pts[i][1]) < bw / 2 + 110 and math.abs(pts[i][2]) < bh / 2 + 22 then clash = true end
    end
    if not clash then break end
    R = R + 8
  end
  local BW, BH = 2 * R + bw + 20, 2 * R * 0.8 + bh + 70
  -- one container: everything inside moves together with the object
  local box = make(ui.tree, "CanvasPanel")
  pcall(function() box:SetVisibility(3) end)
  local slot = ui.canvas:AddChildToCanvas(box)
  pcall(function() slot:SetAutoSize(false); slot:SetSize({ X = BW, Y = BH }); slot:SetPosition({ X = -9999, Y = -9999 }) end)
  pcall(function() box:SetRenderTransformPivot({ X = 0.5, Y = 0.5 }) end)
  MX.pieBox, MX.pieSlot, MX.pieBW, MX.pieBH = box, slot, BW, BH
  local sub = { tree = ui.tree, canvas = box }
  local cx, cy = BW / 2, BH / 2
  local G = MX.pieWidgets
  -- name tag in the middle: status dot and name
  local name = it.name or itemName(it)
  local nsz = K.t.smallT
  local nw = K.width(name, nsz) + 36
  local look = K.panelLook(K.CARD)
  K.shadow(sub, cx - nw / 2, cy - 14, nw, 28, 14, G, 0.8)
  K.box(sub, alpha(look.fill, math.max(look.fill.A or 1, 0.96)), look.outline, 1, 14, cx - nw / 2, cy - 14, nw, 28, G)
  K.box(sub, alpha(itemColor(it), 1), nil, 0, 4, cx - nw / 2 + 12, cy - 4, 8, 8, G)
  K.text(sub, name, { size = nsz, weight = "SemiBold", x = cx - nw / 2 + 26, y = cy - 14, w = nw - 30, h = 28, group = G })
  for i, a in ipairs(acts) do
    local ang = -math.pi / 2 + (i - 1) * 2 * math.pi / n
    local lx, ly = cx + math.cos(ang) * R - bw / 2, cy + math.sin(ang) * R * 0.8 - bh / 2
    local rect = { 0, 0, bw, bh }
    local kind = a.danger and K.DANGER or (a.primary and K.PRIMARY or K.SECONDARY)
    K.shadow(sub, lx, ly, bw, bh, K.t.small, G, 0.7)
    local c = K.button(sub, { tag = "pie", group = G, x = lx, y = ly, w = bw, h = bh, text = (armed and a.danger) and "Click to confirm" or a.label,
        icon = MX.pieIcon(a.label), kind = kind,
      size = size, rect = rect, radius = bh / 2 })
    if armed and a.danger then c.base = K.buttonLook(K.DANGER).hov end
    c.ol = c.ol or alpha(S.text, 0.12)
    K.setOutline(c.b, c.ol, 1)
    MX.pieItems[#MX.pieItems + 1] = { lx = lx, ly = ly, rect = rect }
    map.hits[#map.hits + 1] = { rect = rect, pie = true, fn = function()
      c.flash = 0.12
      K.sound(a.danger and "ClickSound" or "ClickSound")
      local keepOpen = a.fn()
      if not keepOpen then MX.closePie()
      elseif a.danger and MX.armedSell then
        -- ask on the button itself: rebuild it so the new label is centered
        local arm = MX.armedSell
        later(20, function() if MX.pie == it then MX.openPie(it, arm) end end)
      end
      map.cardDirty = true
    end }
  end
  MX.pieR = R
  if armed then MX.pieT0 = os.clock() - 1; MX.pieScaled = nil
  else
    K.enter({ box }, "pie", 0.16, { dy = 6, op = 0 })
    MX.pieT0 = os.clock()
    K.sound("ClickSound")
  end
  MX.updatePie()
end
function MX.updatePie()
  local it = MX.pie
  if not it then return end
  if MX.liveKeys and not MX.liveKeys[it.key] then MX.closePie(); return end
  local x, y = project({ X = it.x, Y = it.y, Z = it.z + 120 })
  local CW, CH = map.vw / map.scale, map.vh / map.scale
  if not x or x < -40 or y < -40 or x > CW + 40 or y > CH + 40 then MX.closePie(); return end
  local ox, oy = x - MX.pieBW / 2, y - MX.pieBH / 2
  -- keep the whole wheel above the bottom bar and inside the screen
  local br = map.barRect
  if br and oy + MX.pieBH > br[2] - 6 then oy = br[2] - 6 - MX.pieBH end
  oy = math.max(4, oy)
  ox = clamp(ox, 4, math.max(4, CW - MX.pieBW - 4))
  pcall(function() MX.pieSlot:SetPosition({ X = ox, Y = oy }) end)
  -- pop open: grows from 85% to full size
  local t = clamp((os.clock() - (MX.pieT0 or 0)) / 0.16, 0, 1)
  if t < 1 or not MX.pieScaled then
    local e = 1 - (1 - t) ^ 3
    local s = 0.85 + 0.15 * e
    pcall(function() MX.pieBox:SetRenderScale({ X = s, Y = s }) end)
    MX.pieScaled = t >= 1
  end
  for _, p in ipairs(MX.pieItems) do p.rect[1], p.rect[2] = ox + p.lx, oy + p.ly end
  MX.pieRect = { ox, oy, MX.pieBW, MX.pieBH }
end

-- cursor tag
function MX.status(text, bad)
  if MX.statusText == text and MX.statusBad == bad then return end
  local fresh = MX.statusW == nil
  if text and MX.statusW and MX.statusT and MX.statusBad == bad and K.width(text, K.t.smallT + 1) + 46 <= (MX.statusWidth or 0) + 1 then
    MX.statusText = text
    pcall(function() MX.statusT:SetText(FText(text)) end)
    return
  end
  MX.statusText, MX.statusBad = text, bad
  if MX.statusW then pcall(function() MX.statusW:RemoveFromParent() end); MX.statusW = nil end
  if not text or not map.ui then return end
  local size = K.t.smallT + 1
  local h = (K.t.controlS or 28) + 2
  local w = K.width(text, size) + 46
  local box = make(map.ui.tree, "CanvasPanel")
  pcall(function() box:SetVisibility(3) end)
  local slot = map.ui.canvas:AddChildToCanvas(box)
  pcall(function() slot:SetAutoSize(false); slot:SetSize({ X = w + 20, Y = h + 20 }) end)
  local sub = { tree = map.ui.tree, canvas = box }
  K.shadow(sub, 4, 4, w, h, h / 2, nil, 0.8)
  local look = K.panelLook(K.CARD)
  K.box(sub, bad and K.mix(alpha(look.fill, 0.97), alpha(S.bad, 1), 0.35) or alpha(look.fill, math.max(look.fill.A or 1, 0.96)),
    bad and alpha(S.bad, 0.8) or look.outline, 1, h / 2, 4, 4, w, h)
  local col = bad and S.bad or S.ok
  if not K.icon(sub, bad and { "Block", "Warning", "Error", "Close" } or { "CheckCircle", "Check", "Done" }, 14, col, 12, 4, 22, h) then
    K.box(sub, col, nil, 0, 4, 18, 4 + h / 2 - 4, 8, 8)
  end
  w = w + 40 -- room for the numbers to grow without rebuilding
  MX.statusT = K.text(sub, text, { size = size, weight = "SemiBold", color = S.text, x = 36, y = 4, w = w - 40, h = h })
  MX.statusSlot, MX.statusW, MX.statusWidth = slot, box, w
  if fresh then K.enter({ box }, "status", 0.1, { dy = 4, op = 0 }) end
end
function MX.statusAt(mx, my)
  if MX.statusW and MX.dozer and MX.dozeShown and map.vw and map.scale then
    pcall(function() MX.statusSlot:SetPosition({ X = (map.vw / map.scale - (MX.statusWidth or 300) - 20) / 2, Y = 16 }) end)
  elseif MX.statusW and mx then
    pcall(function() MX.statusSlot:SetPosition({ X = mx / map.scale + 14, Y = my / map.scale + 14 }) end)
  end
end

-- sounds for actions
do
  local function wrapSound(name, snd, cond)
    local orig = MX[name]
    if type(orig) ~= "function" then return end
    MX[name] = function(...)
      local r = table.pack(orig(...))
      if not cond or cond(r[1]) then K.sound(snd) end
      return table.unpack(r, 1, r.n)
    end
  end
  wrapSound("startMove", "GrabSound")
  wrapSound("startPlace", "GrabSound")
  wrapSound("cancelMove", "PutBackSound")
end

-- the floor height things actually stand on (taken from what's already built)
function MX.buildZ()
  local sf = MX.sfPlace and MX.sfPlace()
  if sf then return MX.floorBuildZ(sf) end
  if MX.bz and os.clock() - MX.bz.at < 10 then return MX.bz.z end
  local counts, best, bestN = {}, nil, 0
  for _, p in ipairs(MX.placedList()) do
    local z = safe(function() return p.a:K2_GetActorLocation().Z end)
    if type(z) == "number" then
      local k = math.floor(z + 0.5)
      counts[k] = (counts[k] or 0) + 1
      if counts[k] > bestN then best, bestN = k, counts[k] end
    end
  end
  local z = best or map.floorZ
  MX.bz = { z = z, at = os.clock() }
  if not MX.bzLogged then MX.bzLogged = true; log(string.format("build floor at z %.1f (camera floor %.1f, %d objects agree)", z, map.floorZ or 0, bestN)) end
  return z
end
-- the game's own ghost colors for "fits" and "doesn't fit"
function MX.ghostColor(prev, ok)
  local st = safe(function() return StaticFindObject("/Script/BaquBuild.Default__BaquBuildSettings") end)
  local c = st and safe(function() local v = ok and st.ValidColor or st.InvalidColor; return { R = v.R, G = v.G, B = v.B, A = v.A } end)
  if not c then c = ok and { R = 0.1, G = 0.8, B = 0.3, A = 1 } or { R = 1, G = 0.15, B = 0.1, A = 1 } end
  local mid = safe(function() return prev.GhostMID end)
  local n = 0
  if valid(mid) then
    for _, name in ipairs({ "Color", "GhostColor", "Tint", "TintColor", "BaseColor", "EmissiveColor", "Emissive" }) do
      if pcall(function() mid:SetVectorParameterValue(FName(name), c) end) then n = n + 1 end
    end
  end
  if not MX.ghostLogged then MX.ghostLogged = true; log("ghost color: mid=" .. tostring(valid(mid)) .. " set " .. n) end
end
function MX.catIcon(name)
  K.setup()
  local ic = K.catIcons and K.catIcons[(name or ""):lower()]
  if ic then return { ic } end
end

-- match the map's math to how the engine really draws this screen (wide screens change the field of view)
function MX.calibrate()
  local pc = localController()
  local p = map.pose
  if not pc or not p or not map.vw then return end
  local d, rx, uy = 1500, 400, 250
  local P = { X = p.cx + p.f[1] * d + p.r[1] * rx + p.u[1] * uy, Y = p.cy + p.f[2] * d + p.r[2] * rx + p.u[2] * uy,
      Z = p.cz + p.f[3] * d + p.r[3] * rx + p.u[3] * uy }
  local out = {}
  local ok = pcall(function() pc:ProjectWorldLocationToScreen(P, out, false) end)
  if not ok or type(out.X) ~= "number" or out.X == 0 then return end
  local nx, ny = out.X / map.vw * 2 - 1, 1 - out.Y / map.vh * 2
  if math.abs(nx) < 0.01 or math.abs(ny) < 0.01 then return end
  local tx, ty = rx / (d * nx), uy / (d * ny)
  if tx < 0.05 or tx > 5 or ty < 0.05 or ty > 5 then return end
  if map.tx and math.abs(map.tx - tx) < 0.002 and math.abs(map.ty - ty) < 0.002 then map.calStable = (map.calStable or 0) + 1 end
  if not map.tx or math.abs(map.tx - tx) > 0.002 then
    log(string.format("map: view calibrated %.4f x %.4f (was %.4f x %.4f) on %dx%d", tx, ty, map.tanh, map.tanh * map.vh / map.vw, map.vw, map.vh))
    map.layoutDirty = true
  end
  map.tx, map.ty = tx, ty
  MX.cal = { vw = map.vw, vh = map.vh, tx = tx, ty = ty }
end

-- ask the game's own build system where an object snaps to on its grid
function MX.gameSnap(def, x, y, z, yaw)
  if not valid(def) then return nil end
  local sub = MX.buildSub
  if not valid(sub) then sub = safe(function() return FindFirstOf("BaquBuildSubsystem") end); MX.buildSub = sub end
  if not valid(sub) then return nil end
  local out = {}
  local ok, err = pcall(function() sub:SnapToGrid(def, { X = x, Y = y, Z = z }, yaw, out) end)
  local t = out.Translation
  if not MX.snapLogged then
    MX.snapLogged = true
    log(string.format("game snap: ok=%s %s in %.0f,%.0f -> %s,%s", tostring(ok), ok and "" or tostring(err), x, y, tostring(t and t.X), tostring(t and t.Y)))
  end
  if ok and t and type(t.X) == "number" then return t.X, t.Y, t.Z, out end
end
-- move or turn something, trying the spots the game's grid accepts (the corner of its footprint on a grid line)
function MX.moveTo(it, x, y, yaw)
  local a = it.a
  local loc = valid(a) and safe(function() return a:K2_GetActorLocation() end)
  local oyaw = valid(a) and MX.yawOf(a)
  local ok = MX.requestMove(it, x, y, yaw)
  if ok and loc and not MX.undoing then
    local nm = tostring(it.name or "machine")
    local key, z0 = okey(a), it.z
    MX.pushUndo("move " .. nm, function() local la = MX.live(key); if la then MX.moveTo({ a = la, key = key, z = z0, name = nm }, loc.X, loc.Y, oyaw) end end,
      function() local la = MX.live(key); if la then MX.moveTo({ a = la, key = key, z = z0, name = nm }, x, y, yaw) end end)
  end
  return ok
end
-- tries the exact spot first, then the game's snapped spot and half-cell neighbours
function MX.requestMove(it, x, y, yaw)
  if not hostOnly() then return false end
  local pc = localController(); if not pc then return false end
  local b = safe(function() return pc.Builder end)
  if not valid(b) then toast("Couldn't reach the game's build tools", 3); return false end
  local def = MX.defOf(it.a)
  local cell = MX.cell()
  local tries = {}
  local gx, gy, _, gtf = MX.gameSnap(def, x, y, it.z, yaw)
  if gx then tries[#tries + 1] = { gx, gy, gtf } end
  tries[#tries + 1] = { x, y }
  if def then
    local fake = { def = def }
    for _, sft in ipairs({ { 0, 0 }, { cell / 2, 0 }, { 0, cell / 2 }, { cell / 2, cell / 2 } }) do
      local sx, sy = MX.snapNew(fake, x, y, yaw, sft[1], sft[2])
      tries[#tries + 1] = { sx, sy }
    end
  end
  MX.quietMove = true
  local why = nil
  for i, t in ipairs(tries) do
    MX.lastMove, MX.lastMoveWhy = nil, nil
    local tf = t[3] or MX.transform(t[1], t[2], it.z, yaw)
    pcall(function() b:ServerRequestMove(it.a, tf, 1, nil) end)
    if MX.lastMove == true or MX.lastMove == nil then
      MX.quietMove = false
      log(string.format("moved %s to %.0f,%.0f yaw %.0f (try %d)", tostring(it.name), t[1], t[2], yaw, i))
      map.needScan = true
      return true
    end
    why = MX.lastMoveWhy
    if why and why ~= "" and not why:lower():find("align", 1, true) and not why:lower():find("grid", 1, true) then break end
  end
  MX.quietMove = false
  toast((why and why ~= "") and why or "Can't move it there", 3)
  map.needScan = true
  return false
end
function MX.rotate(it)
  if not valid(it.a) then return false end
  local yaw = MX.yawOf(it.a)
  local loc = safe(function() return it.a:K2_GetActorLocation() end) or { X = it.x, Y = it.y }
  local def = MX.defOf(it.a)
  local fp = def and MX.footprint(def) or { cen = { X = 0, Y = 0 } }
  -- turn around the middle of its footprint, not its pivot
  local r0, r1 = math.rad(yaw), math.rad(yaw + 90)
  local cx = loc.X + fp.cen.X * math.cos(r0) - fp.cen.Y * math.sin(r0)
  local cy = loc.Y + fp.cen.X * math.sin(r0) + fp.cen.Y * math.cos(r0)
  local nx = cx - (fp.cen.X * math.cos(r1) - fp.cen.Y * math.sin(r1))
  local ny = cy - (fp.cen.X * math.sin(r1) + fp.cen.Y * math.cos(r1))
  MX.moveTo(it, nx, ny, yaw + 90)
  return false
end

local function closeMap()
  if not map.open then return end
  local pc = localController()
  local pawn = pc and safe(function() return pc.Pawn end)
  if pc and valid(pawn) then pcall(function() pc:SetViewTargetWithBlend(pawn, 0.4, 4, 2.0, false) end) end
  hideRoofs(false)
  if MX.cutaway then pcall(MX.cutaway, false) end
  if map.clip then consoleCmd("r.SetNearClipPlane 10") end
  if valid(map.camActor) then
    local cam = map.camActor
    later(600, function() if valid(cam) then pcall(function() cam:K2_DestroyActor() end) end end)
  end
  K.dropMap()
  if map.ui and valid(map.ui.root) then pcall(function() map.ui.root:RemoveFromParent() end) end
  mapOpenFlag = false
  MX.announce(false)
  MX.cancelMove(); MX.cancelPlace(); MX.closePie(); MX.clearOutlines(); MX.dozerOff(); if MX.pasteClear then pcall(MX.pasteClear) end
  MX.range(false); MX.zones(false); pcall(MX.hideCeilings, false)
  MX.tool, MX.drag, MX.searching = nil, nil, false; MX.status(nil)
  MX.find, MX.findIdx, MX.keyCap = "", 0, nil
  MX.saved, MX.lit, MX.tinted, MX.liveKeys = {}, {}, {}, nil; MX.indexComps()
  MX.setInput(false)
  mapReset()
  log("map closed")
end

local function openMap()
  MX.crumb("openMap")
  if map.open then return end
  MX.saved, MX.lit, MX.tinted, MX.liveKeys = {}, {}, {}, nil; MX.indexComps()
  MX.placedAt = nil
  K.dropMap()
  local g, pc = gameState(), localController()
  if not (g and pc) then return end
  local pawn = safe(function() return pc.Pawn end)
  if not valid(pawn) then toast("The map needs you in the world first", 2); return end
  loadStyle()
  local loc = safe(function() return vec(pawn:K2_GetActorLocation()) end)
  if not loc then return end
  mapReset()
  map.world = safe(function() return pc:GetWorld() end)
  map.floorZ = loc.Z - 90
  map.groundZ = map.floorZ
  if MX.sfOpen then pcall(MX.sfOpen, loc.Z) end
  map.cam = { tx = loc.X, ty = loc.Y, tz = map.floorZ, dist = 2600, pitch = cfg.mapTilt == 2 and -55 or -89.5, yaw = 0 }
  map.cur = { tx = loc.X, ty = loc.Y, tz = map.floorZ, dist = 2600, pitch = map.cam.pitch, yaw = 0 }
  local pose = camPose(map.cur)
  local cls = StaticFindObject("/Script/Engine.CameraActor")
  local cam = safe(function() return map.world:SpawnActor(cls, { X = pose.cx, Y = pose.cy, Z = pose.cz }, { Pitch = map.cur.pitch, Yaw = 0, Roll = 0 }) end)
  if not valid(cam) then toast(TITLE .. " couldn't create the map camera", 3); log("map: camera spawn failed"); return end
  map.camActor = cam
  pcall(function() local camComp = cam.CameraComponent; camComp.FieldOfView = FOV; camComp.bConstrainAspectRatio = false end)
  -- use the player camera's look (outlines and color grading live in its post-process settings)
  do
    local pcam = safe(function() return pawn:GetComponentByClass(StaticFindObject("/Script/Engine.CameraComponent")) end)
    local okPP, errPP = false, "no player camera"
    if valid(pcam) then
      okPP, errPP = pcall(function()
        local camComp = cam.CameraComponent
        camComp.PostProcessSettings = pcam.PostProcessSettings
        camComp.PostProcessBlendWeight = pcam.PostProcessBlendWeight
      end)
    end
    local nb = safe(function() return #pcam.PostProcessSettings.WeightedBlendables.Array end)
    log("map camera look copied: " .. tostring(okPP) .. " " .. tostring(errPP or "") .. " blendables " .. tostring(nb))
  end
  map.tanh = math.tan(math.rad(FOV) / 2)
  map.ui = createRoot(40)
  if not map.ui then pcall(function() cam:K2_DestroyActor() end); return end
  map.open = true
  mapOpenFlag = true
  MX.announce(true)
  pcall(function() pc:SetViewTargetWithBlend(cam, 0.45, 4, 2.0, false) end)
  map.rebuildTop = true
  MX.works, MX.l, MX.r, MX.m = false, nil, nil, nil
  MX.setInput(true)
  MX.range(true); MX.zones(true)
  MX.ceilingHidden = false
  map.last = os.clock()
  map.openedAt = os.clock()
  map.needScan = true
  log(string.format("map opened at %.0f %.0f %.0f", loc.X, loc.Y, loc.Z))
  map.openedAt = os.clock(); MX.supSeen = nil
  if not cfg.tipsShown then MX.tipsAt = os.clock() end
end

-- per-frame update
-- $1,234 for everyday amounts, $12.35M / $4.20B / $1.00T / $3.10Q for big ones
function MX.priceLabel(n) if (tonumber(n) or 0) <= 0 then return "Free" end return MX.moneyLabel(n) end
function MX.moneyLabel(n)
  n = tonumber(n)
  if not n then return "$-" end
  local neg = n < 0
  local a = math.abs(n)
  local t
  if a < 1e6 then
    local s = tostring(math.floor(a + 0.5))
    t = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  else
    local units = { { 1e18, "Qi" }, { 1e15, "Q" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" } }
    for _, u in ipairs(units) do
      if a >= u[1] * 0.9995 then
        local v = a / u[1]
        if v >= 1000 and u[2] == "Qi" then t = string.format("%.2e", a) else t = string.format(v >= 100 and "%.1f%s" or "%.2f%s", v, u[2]) end
        break
      end
    end
  end
  return (neg and "−$" or "$") .. t
end
function MX.moneyTick()
  if not MX.moneyW then return end
  local now = os.clock()
  if MX.moneyAt and now - MX.moneyAt < 0.4 then return end
  MX.moneyAt = now
  local txt = MX.moneyLabel(MX.money())
  if txt ~= MX.moneyShown then
    MX.moneyShown = txt
    pcall(function() MX.moneyW:SetText(FText(txt)) end)
  end
end
-- the game's menu can open off the same key press as ours. closing it mid-open crashed,
-- so give it a moment and then close it the way its own key would
function MX.suppressGame()
  local now = os.clock()
  if MX.supAt and now - MX.supAt < 0.08 then return end
  MX.supAt = now
  if map.openedAt and now - map.openedAt < 0.1 then return end
  local pc = localController(); if not pc then return end
  local hud = safe(function() return pc:GetHUD() end)
  if not (hud ~= nil and valid(hud)) then return end
  local open = safe(function() return hud:IsCompanyMenuOpen() end) == true
  if not open then MX.supSeen = nil; return end
  if not MX.supSeen then MX.supSeen = now; return end
  if now - MX.supSeen < 0.15 then return end
  if MX.supDone and now - MX.supDone < 1.5 then return end
  MX.supDone = now
  MX.supSeen = nil
  local ok = pcall(function() pc:ToggleCompanyMenu() end)
  log("closed the game's menu that opened under the map (toggle ok=" .. tostring(ok) .. ")", "menu")
end
local function mapTick()
  if not map.open then return end
  MX.suppressGame()
  MX.moneyTick()
  if map.closeReq then closeMap(); return end
  if not valid(map.camActor) then closeMap(); return end
  local now = os.clock()
  local dt = math.min(0.1, now - (map.last or now)); map.last = now
  local size = safe(function() return v2(wll():GetViewportSize(map.world)) end)
  local scale = safe(function() return wll():GetViewportScale(map.world) end) or 1
  if size and size.X > 0 then map.vw, map.vh, map.scale = size.X, size.Y, scale end
  if not map.tx and MX.cal and MX.cal.vw == map.vw and MX.cal.vh == map.vh then map.tx, map.ty, map.calStable = MX.cal.tx, MX.cal.ty, 1 end
  if not map.vw then return end

  if map.needScan or now - (map.scanAt or 0) > 2 then
    map.needScan = false
    map.scanAt = now
    map.items = scanItems()
    do
      local lk = {}
      for _, it in ipairs(map.items) do lk[it.key] = true end
      -- meshes of machines that are gone are never touched again
      if MX.lit then for k in pairs(MX.lit) do if not lk[k] then MX.lit[k] = nil end end end
      if MX.tinted then for k in pairs(MX.tinted) do if not lk[k] then MX.tinted[k] = nil end end end
      if map.sel and not lk[map.sel.key] then map.sel = nil end
      if MX.pie and not lk[MX.pie.key] then MX.closePie() end
      MX.liveKeys = lk
    end
    local sig = tostring(#map.items)
    for _, it in ipairs(map.items) do sig = sig .. string.format("|%.0f,%.0f", it.x, it.y) end
    if map.sel then
      local found = nil
      for _, it in ipairs(map.items) do if it.key == map.sel.key then found = it end end
      map.sel = found
    end
    if sig ~= map.sig then map.sig = sig; rebuildWorldWidgets() else
      for i, m in ipairs(map.markers) do if map.items[i] then m.it = map.items[i] end end
    end
  end
  if map.rebuildTop then map.rebuildTop = false; refreshTopbar() end
  if map.cardDirty then buildCard() end

  local mx, my = mousePx()
  local okIn, errIn = pcall(MX.input, dt, mx, my)
  if not okIn then log("map input error: " .. tostring(errIn)) end
  -- edge scrolling
  if cfg.mapEdge and mx and mx >= 0 and my >= 0 and mx <= map.vw and my <= map.vh then
    local e = 10
    local fx, fy = 0, 0
    if mx < e then fx = -1 elseif mx > map.vw - e then fx = 1 end
    if my < e then fy = 1 elseif my > map.vh - e then fy = -1 end
    if fx ~= 0 or fy ~= 0 then
      local y = math.rad(map.cam.yaw)
      local spd = map.cam.dist * 0.9 * dt
      map.cam.tx = map.cam.tx + (math.cos(y) * fy - math.sin(y) * fx) * spd
      map.cam.ty = map.cam.ty + (math.sin(y) * fy + math.cos(y) * fx) * spd
    end
  end

  -- smooth camera
  local k = 1 - math.exp(-dt * 10)
  local moved = false
  for _, f in ipairs({ "tx", "ty", "tz", "dist", "pitch", "yaw" }) do
    local d = map.cam[f] - map.cur[f]
    if math.abs(d) > 0.05 then map.cur[f] = map.cur[f] + d * k; moved = true else map.cur[f] = map.cam[f] end
  end
  map.pose = camPose(map.cur)
  if not moved and now - (map.openedAt or now) > 1.0 and (map.calStable or 0) < 2 and now - (map.calAt or 0) > 0.5 then
    map.calAt = now
    pcall(MX.calibrate)
  end
  if map.vwCal ~= map.vw then map.vwCal = map.vw; map.calStable = 0 end
  if moved or not map.placed then
    map.placed = true
    pcall(function()
      map.camActor:K2_TeleportTo({ X = map.pose.cx, Y = map.pose.cy, Z = map.pose.cz },
        { Pitch = map.cur.pitch, Yaw = map.cur.yaw, Roll = 0 })
    end)
    map.layoutDirty = true
  end
  -- keep the view on our camera
  local pc = localController()
  if pc and now - (map.viewCheck or 0) > 1 then
    map.viewCheck = now
    -- something (like the game's pause menu) took the mouse away: take it back
    if safe(function() return pc.bShowMouseCursor end) == false then
      setCursor(true)
      pcall(function() StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameAndUIEx(pc, nil, 0, false, false) end)
      pcall(function() pc:SetGameplayInputBlocked(true) end)
      log("map: mouse taken back")
    end
    local vt = safe(function() return pc:GetViewTarget() end)
    if vt and valid(vt) and safe(function() return okey(vt) end) ~= safe(function() return okey(map.camActor) end) then
      map.viewFix = (map.viewFix or 0) + 1
      if map.viewFix <= 5 then log("map: view target was taken back, restoring");
          pcall(function() pc:SetViewTargetWithBlend(map.camActor, 0, 0, 0, false) end) end
    end
  end

  -- hover
  local hov = mx and pickAt(mx, my) or nil
  if hov ~= map.hover then map.hover = hov; map.layoutDirty = true end
  if MX.dozer then
    if MX.mode ~= "build" then MX.dozerOff() else MX.dozeHover(hov) end
  end
  if map.layoutDirty then map.layoutDirty = false; layoutWorldWidgets() end
  paintMarkers()
  if MX.moving and mx then
    local okG, errG = pcall(MX.updateGhost, mx, my)
    if not okG and not MX.ghostErr then MX.ghostErr = true; log("ghost error: " .. tostring(errG)) end
  end
  pcall(MX.updateOutlines)
  MX.tick(mx, my)
  if MX.extraTick then pcall(MX.extraTick, mx, my) end
  if map.sel and now - (map.cardAt or 0) > 1 then buildCard() end
  if not map.sel and map.cardWidgets and #map.cardWidgets > 0 then buildCard() end
end

-- input
local function mapClick(right)
  local m = mouseCanvas(map.world)
  if MX.debugClicks then log(string.format("click %s at %s,%s hits=%d", right and "R" or "L", tostring(m and m.X), tostring(m and m.Y), #map.hits)) end
  if not right then
    for i = #map.hits, 1, -1 do
      local h = map.hits[i]
      if inRect(m, h.rect) then
        h.fn(); if map.open and map.sel then map.cardDirty = true end; return
      end
    end
    -- clicks on the panels themselves never fall through to the world
    if (map.cardRect and inRect(m, map.cardRect)) or (map.barRect and inRect(m, map.barRect)) then return end
    if MX.moving then MX.placeMove(); return end
    if MX.placing then
      if MX.confirmPlace() ~= "keep" then MX.cancelPlace(); map.rebuildTop = true end
      return
    end
    if MX.pie then MX.closePie() end
  else
    if MX.moving then MX.cancelMove(); return end
    if MX.placing then MX.cancelPlace(); map.rebuildTop = true; return end
    if MX.pie then MX.closePie(); return end
  end
  local mx, my = mousePx(); if not mx then return end
  if right then
    local hx, hy = rayPlane(rayAt(mx, my), map.floorZ)
    if hx then map.cam.tx, map.cam.ty = hx, hy end
    return
  end
  if MX.tool then return end
  if MX.dozer and MX.mode == "build" then MX.dozeClick(pickAt(mx, my)); return end
  MX.pickDebug, MX.pdBest = true, nil
  local it = pickAt(mx, my)
  MX.pickDebug = false
  if MX.debugClicks then
    local b = MX.pdBest or {}
    log(string.format("picked %s (mouse %.0f,%.0f scale %.3f items %d nearest %s d=%s at %s,%s)", tostring(it and (it.name or itemName(it))), mx, my,
        map.scale or -1, #map.items, tostring(b[2]), tostring(b[1]), tostring(b[3]), tostring(b[4])))
  end
  map.sel = it
  map.cardDirty = true
  if it then MX.openPie(it) end
  map.layoutDirty = true
end
MX.leftClick = function()
  if MX.searching then MX.searching = false; map.rebuildTop = true end -- clicking anywhere else stops typing
  mapClick(false)
end
MX.rightClick = function()
  if MX.dozeGroup then MX.dozeCancelGroup(); MX.status(nil); return end
  if MX.tool == "paste" or MX.tool == "select" then MX.setBuildTool(nil); return end
  mapClick(true)
end
local function mapPan(fx, fy)
  local y = math.rad(map.cam.yaw)
  local d = map.cam.dist * 0.35
  map.cam.tx = map.cam.tx + (math.cos(y) * fy - math.sin(y) * fx) * d
  map.cam.ty = map.cam.ty + (math.sin(y) * fy + math.cos(y) * fx) * d
end
local function mapTurn(d) map.cam.yaw = map.cam.yaw + d end
local function mapNextRack()
  local racks = {}
  for _, it in ipairs(map.items) do if it.kind == "rack" then racks[#racks + 1] = it end end
  if #racks == 0 then return end
  local idx = 0
  for i, it in ipairs(racks) do if map.sel and it.key == map.sel.key then idx = i end end
  map.sel = racks[(idx % #racks) + 1]
  flyTo(map.sel)
  map.cardDirty = true; map.layoutDirty = true
end
local function mapHome()
  local pc = localController()
  local pawn = pc and safe(function() return pc.Pawn end)
  local loc = valid(pawn) and safe(function() return vec(pawn:K2_GetActorLocation()) end)
  if loc then map.cam.tx, map.cam.ty = loc.X, loc.Y end
end
MX.home = function() mapHome() end
local function mapAction(n)
  if not map.sel then return end
  for _, act in ipairs(cardActions(map.sel)) do
    if act[4] == tostring(n) then act[2](); map.cardDirty = true; return end
  end
end

-- keys and startup --------------------------------------------
local function onGame(f) return function()
  ExecuteInGameThread(function()
    MX.guard("key", f)
  end)
end end
function MX.ctrlDown()
  local pc = localController()
  return pc and (MX.down(pc, "LeftControl") or MX.down(pc, "RightControl")) or false
end
-- one undo/redo per key press, whichever binding sees it first
function MX.undoKey(redo)
  local now = os.clock()
  if MX.undoKeyAt and now - MX.undoKeyAt < 0.2 then return end
  MX.undoKeyAt = now
  if redo then MX.doRedo() else MX.doUndo() end
end
-- keys get read on the game thread once a frame. UE4SS key binds run on a thread of their own, and a key
-- landing while some mod's hook runs has crashed the game (UE4SS issue 1445). with a few mods installed
-- that's a lot more hooks, so the binds are only the fallback now
local ENGINE_KEY = { BACKSPACE = "BackSpace", TAB = "Tab", RETURN = "Enter", ESCAPE = "Escape", SPACE = "SpaceBar",
  PAGE_UP = "PageUp", PAGE_DOWN = "PageDown", END = "End", HOME = "Home", LEFT_ARROW = "Left", UP_ARROW = "Up",
  RIGHT_ARROW = "Right", DOWN_ARROW = "Down", INS = "Insert", DEL = "Delete", LEFT_MOUSE_BUTTON = "LeftMouseButton",
  RIGHT_MOUSE_BUTTON = "RightMouseButton", MIDDLE_MOUSE_BUTTON = "MiddleMouseButton", ZERO = "Zero", ONE = "One",
  TWO = "Two", THREE = "Three", FOUR = "Four", FIVE = "Five", SIX = "Six", SEVEN = "Seven", EIGHT = "Eight", NINE = "Nine" }
MX.keyName = {}   -- Key.X -> { ue4ss name, engine name }
do
  local names = {}
  for n in pairs(ENGINE_KEY) do names[#names + 1] = n end
  for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do names[#names + 1] = c end
  for i = 1, 12 do names[#names + 1] = "F" .. i end
  for _, n in ipairs(names) do
    local v = Key and Key[n]
    if v ~= nil then MX.keyName[v] = { n, ENGINE_KEY[n] or n } end
  end
end
MX.polled = type(LoopInGameThreadWithDelay) == "function"
MX.kh = {}        -- Key.X -> { name, engine, list = {}, combos = {}, was }
local function keyEntry(k)
  local e = MX.kh[k]
  if e then return e end
  local nm = MX.keyName[k]
  e = { name = nm and nm[1], engine = nm and nm[2], list = {}, combos = {}, was = false }
  MX.kh[k] = e
  if not (MX.polled and e.engine) then
    RegisterKeyBind(k, onGame(function() for _, h in ipairs(e.list) do h() end end))
    e.bound = true
  end
  return e
end
local function bind(keys, f)
  if type(keys) ~= "table" then keys = { keys } end
  for _, k in ipairs(keys) do table.insert(keyEntry(k).list, f) end
end
-- Ctrl / Shift combos. mods: { "CONTROL", "SHIFT" }
local function bindCombo(k, mods, f)
  local e = keyEntry(k)
  if e.bound then
    local um = {}
    for _, m in ipairs(mods) do um[#um + 1] = ModifierKey[m] end
    pcall(RegisterKeyBind, k, um, onGame(f))
  else
    e.combos[#e.combos + 1] = { mods = mods, fn = f }
  end
end
function MX.pollKeys()
  if not MX.polled then return end
  local pc = localController(); if not pc then return end
  local open = map.open or map.openReq
  local mk, bk = MX.KEYCHOICES and MX.KEYCHOICES[cfg.keyMap or 1], MX.KEYCHOICES and MX.KEYCHOICES[cfg.keyBuild or 3]
  MX.cursorBefore = MX.cursorLast
  MX.cursorLast = not open and MX.cursorShown() or false
  local ctrl, shift, alt
  for _, e in pairs(MX.kh) do
    if e.engine and not e.bound then
      if open or e.name == mk or e.name == bk or e.always then
        -- "just pressed" catches a tap that goes down and up inside one frame (fast typing, macros);
        -- held-down only stands in when we don't get every frame
        local down = MX.down(pc, e.engine)
        local hit = MX.pressed(pc, e.engine) or (down and not e.was and not MX.everyFrameTick)
        if hit then
          if ctrl == nil then
            ctrl = MX.down(pc, "LeftControl") or MX.down(pc, "RightControl")
            shift = MX.down(pc, "LeftShift") or MX.down(pc, "RightShift")
            alt = MX.down(pc, "LeftAlt") or MX.down(pc, "RightAlt")
          end
          local held = { CONTROL = ctrl, SHIFT = shift, ALT = alt }
          for _, c in ipairs(e.combos) do
            local ok = true
            for _, m in ipairs(c.mods) do if not held[m] then ok = false end end
            if ok then MX.guard("key", c.fn) end
          end
          -- like UE4SS: a plain bind stays quiet while Ctrl or Alt is held
          if not ctrl and not alt then for _, h in ipairs(e.list) do MX.guard("key", h) end end
        end
        e.was = down
      else
        e.was = false
      end
    end
  end
end

local function mode()
  if map.open then if MX.keyCap then return "capture" end return MX.searching and "type" or "map" end
  return "game"
end
bind({ Key.BACKSPACE }, function() if mode() == "type" then MX.lastBs = os.clock(); MX.typeChar("\b") end end)
bind(KEYS.Back, function()
  if MX.keyCap then MX.keyCap = nil; map.rebuildTop = true; return end
  if MX.renaming and not (MX.lastBs and os.clock() - MX.lastBs < 0.2) then MX.renaming = nil; MX.searching = false; map.rebuildTop = true; return end
  if mode() == "type" or (MX.lastBs and os.clock() - MX.lastBs < 0.2) then
    -- Backspace only deletes letters; Esc leaves the search box
    if MX.lastBs and os.clock() - MX.lastBs < 0.2 then return end
    MX.searching = false; map.rebuildTop = true
    return
  end
  if map.open and (MX.tool or MX.dozer) then MX.setBuildTool(nil); return end
  if map.open then
    if MX.moving then MX.cancelMove() elseif MX.placing then MX.cancelPlace(); map.rebuildTop = true
    elseif MX.pie then MX.closePie() else closeMap() end
  end
end)
-- arrows only pan if the mouse polling never kicked in (WASD is handled per frame otherwise)
bind(KEYS.Up, function() if mode() == "map" and not MX.works then mapPan(0, 1) end end)
bind(KEYS.Down, function() if mode() == "map" and not MX.works then mapPan(0, -1) end end)
bind(KEYS.Left, function() if mode() == "map" and not MX.works then mapPan(-1, 0) end end)
bind(KEYS.Right, function() if mode() == "map" and not MX.works then mapPan(1, 0) end end)
bind(KEYS.TabPrev, function() if mode() == "map" then if MX.placing or MX.moving then MX.spin(-90) else mapTurn(-45) end end end)
bind({ Key.E }, function() if mode() == "map" then if MX.placing or MX.moving then MX.spin(90) else mapTurn(45) end end end)
bind(KEYS.NextRack, function() if mode() == "map" then mapNextRack() end end)
bind(KEYS.Home, function() if mode() == "map" then mapHome() end end)
function MX.wheelPage(d)
  if MX.mode ~= "build" or (MX.buildPages or 1) <= 1 or not map.barRect then return false end
  local m = mouseCanvas(map.world)
  if not (m and inRect(m, map.barRect)) then return false end
  local np = clamp((MX.buildPage or 1) + d, 1, MX.buildPages)
  if np ~= MX.buildPage then MX.buildPage = np; map.rebuildTop = true; K.sound("ClickSound", 0.02) end
  return true
end
bind(KEYS.ZoomOut, function()
  if mode() ~= "map" then return end
  if MX.wheelPage(1) then return end
  if MX.moving then MX.moving.yaw = MX.moving.yaw + 90
  elseif MX.placing then MX.spin(90)
  elseif MX.tool == "paste" then MX.pasteYaw = (MX.pasteYaw + 90) % 360
  else MX.keyZoom(1.35) end
end)
bind({ Key.Z }, function()
  if mode() ~= "map" then return end
  local pc = localController(); if not pc then return end
  if not (MX.down(pc, "LeftControl") or MX.down(pc, "RightControl")) then return end
  if MX.down(pc, "LeftShift") or MX.down(pc, "RightShift") then MX.undoKey(true) else MX.undoKey(false) end
end)
bind({ Key.Y }, function()
  if mode() ~= "map" then return end
  local pc = localController(); if not pc then return end
  if MX.down(pc, "LeftControl") or MX.down(pc, "RightControl") then MX.undoKey(true) end
end)
bind(KEYS.ZoomIn, function() if mode() == "map" then if MX.wheelPage(-1) then return end MX.keyZoom(1 / 1.35) end end)
bind(KEYS.Tilt, function() if mode() == "map" then map.cam.pitch = map.cam.pitch < -80 and -55 or -89.5; map.rebuildTop = true end end)
for i, k in ipairs(KEYS.Actions) do bind(k, function() if mode() == "map" then mapAction(i) end end) end
-- the map reads the mouse every frame; key binds only stand in if that never works on this PC
local function mapFallback(right)
  later(120, function()
    if map.open and not MX.works then
      MX.fallbackClicked = true
      -- a click while typing stops typing first, same as on the normal path
      if right then mapClick(true) else MX.leftClick() end
    end
  end)
end
bind({ Key.LEFT_MOUSE_BUTTON }, function() local m = mode(); if m == "map" or m == "type" then mapFallback(false) end end)
bind({ Key.RIGHT_MOUSE_BUTTON }, function() if mode() == "map" then mapFallback(true) end end)
for _, ch in ipairs({ "A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z" }) do
  bind({ Key[ch] }, function() if mode() == "type" then MX.typeChar(ch:lower()) end end)
end
for i, name in ipairs({ "ZERO","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE" }) do
  bind({ Key[name] }, function() if mode() == "type" then MX.typeChar(tostring(i - 1)) end end)
end
bind({ Key.SPACE }, function() if mode() == "type" then MX.typeChar(" ") end end)
bind({ Key.RETURN }, function()
  if map.open and MX.renaming then MX.applyRename(); return end
  if map.open and MX.mode == "view" and (MX.find or "") ~= "" then MX.findGo(1) end
  if mode() == "type" then MX.searching = false; map.rebuildTop = true end
end)
-- a mouse cursor means some menu has the keys: the game's own, another mod's window, a chat box.
-- every DCT mod goes by this, so we do too
-- it goes by the frame before the key: the game opens its own menu off the same press (B is its build key),
-- and that one we close ourselves
function MX.cursorShown()
  local pc = localController()
  return pc ~= nil and safe(function() return pc.bShowMouseCursor end) == true
end
function MX.someMenuOpen()
  if MX.cursorBefore ~= nil then return MX.cursorBefore end
  return MX.cursorShown()
end
function MX.mapKeyPressed()
  if mode() == "type" then return end
  if map.open then
    if MX.mode == "view" then closeMap() else MX.mode = "view"; MX.tool = nil; map.rebuildTop = true end
  elseif not MX.someMenuOpen() then MX.mode = "view"; openMap() end
end
function MX.buildKeyPressed()
  if mode() == "type" then return end
  if map.open then
    MX.mode = MX.mode == "build" and "view" or "build"; MX.tool = nil; map.rebuildTop = true
  elseif not MX.someMenuOpen() then MX.mode = "build"; openMap() end
end
for _, name in ipairs(MX.KEYCHOICES) do
  if Key[name] then
    bind({ Key[name] }, function()
      if MX.keyCap then MX.capturePress(name); return end
      if MX.KEYCHOICES[cfg.keyMap or 1] == name then MX.mapKeyPressed()
      elseif MX.KEYCHOICES[cfg.keyBuild or 3] == name then MX.buildKeyPressed()
      elseif MX.SHORTCUTS and MX.SHORTCUTS[name] and map.open and not MX.ctrlDown() then MX.toolKey(MX.SHORTCUTS[name]) end
    end)
  end
end

RegisterHook("/Script/Engine.PlayerController:ClientRestart", function()
  ExecuteInGameThread(function()
    savedHudVis = nil
    mapReset(); mapOpenFlag = false; MX.announce(false)
    MX.cat, MX.defByKey, MX.fpCache, MX.ruleOf = nil, nil, nil, {}
    if MX.K then K.picCache = {} end
    MX.placing, MX.sel_set, MX.undo, MX.redo, MX.blocked = nil, nil, {}, {}, {}
    MX.dead, MX.liveKeys, MX.obs, MX.placedCache, MX.placedAt, MX.clip = {}, nil, nil, nil, nil, nil
    MX.tinted, MX.lit, MX.busyUntil, MX.dozeArm, MX.dozeGroup = {}, {}, nil, nil, nil
    MX.redMID, MX.redHold, MX.clipHold = nil, nil, nil
    MX.crumb("world load: caches cleared")
  end)
  later(4000, function()
    pcall(function() MX.inGame(gameState() ~= nil) end)
    -- the startup check can run before a save is loaded, so look at the world fields again now
    pcall(function()
      if not MX.check then return end
      MX.check.fieldMiss = MX.fieldCheck()
      if #MX.check.fieldMiss > 0 then MX.warn("game check: missing fields: " .. table.concat(MX.check.fieldMiss, ", "), "check")
      else log("game check: fields ok on " .. tostring(MX.fieldsSeen), "check") end
    end)
    pcall(MX.updateNotice)
  end)
end)

local function slowTick()
  if MX.bbFlush then pcall(MX.bbFlush) end
  if MX.watchMenu then pcall(MX.watchMenu) end
  pcall(applyHideGameHud)
end
local function fastTick()
  MX.pollKeys()
  if map.openReq then map.openReq = false; openMap() end
  if map.open then
    local ok, err = pcall(mapTick)
    if not ok then log("map error: " .. tostring(err)) end
  end
end
if LoopInGameThreadWithDelay then
  LoopInGameThreadWithDelay(250, slowTick)
  if EngineTickAvailable and LoopInGameThreadAfterFrames then MX.everyFrameTick = true; LoopInGameThreadAfterFrames(1, fastTick)
  else LoopInGameThreadWithDelay(16, fastTick) end
  log("timers: game thread" .. (EngineTickAvailable and " (every frame)" or ""))
else
  LoopAsync(250, function() ExecuteInGameThread(slowTick); return false end)
  LoopAsync(50, function() if map.open or map.openReq then ExecuteInGameThread(fastTick) end; return false end)
  log("timers: async fallback")
end

-- remove panels left on screen by an earlier copy of this mod (after a mod reload)
function MX.cleanupOld()
  -- panels from an earlier load were written down by name; find just those and take them off screen
  local function nameOf(w) local full = valid(w) and safe(function() return w:GetFullName() end); return full and full:match("^%S+%s+(.+)$") end
  local keep = {}
  for _, ui in ipairs({ map.ui, K.mui }) do
    local nm = ui and nameOf(ui.root)
    if nm then keep[nm] = true end
  end
  local f = io.open(OUT .. "panels.txt", "r")
  local n = 0
  if f then
    for name in f:lines() do
      if name ~= "" and not keep[name] then
        local w = safe(function() return StaticFindObject(name) end)
        if valid(w) then pcall(function() w:RemoveFromParent() end); n = n + 1 end
      end
    end
    f:close()
  end
  local g = io.open(OUT .. "panels.txt", "w")
  if g then for nm in pairs(keep) do g:write(nm, "\n") end; g:close() end
  if n > 0 then log("removed " .. n .. " leftover panels from an earlier load") end
end
later(1500, function() pcall(MX.cleanupOld) end)

-- game update check -------------------------------------------
-- every game function we call. after a game update anything missing or changed shows up in the log
MX.NEEDS = {
  "/Script/AITycoon.DCTGameState:GetCompanyMoney", "/Script/AITycoon.DCTGameState:GetCompanyTokens",
  "/Script/AITycoon.DCTGameState:OnRep_CompanyMoney", "/Script/AITycoon.DCTGameState:OnRep_CompanyTokens",
  "/Script/AITycoon.DCTProgressionComponent:GetXP", "/Script/AITycoon.DCTProgressionComponent:GetLevel",
  "/Script/AITycoon.DCTProgressionComponent:GetMaxLevel", "/Script/AITycoon.DCTProgressionComponent:GetLevelProgress",
  "/Script/AITycoon.DCTProgressionComponent:OnRep_Progress",
  "/Script/AITycoon.DCTPlayerController:ServerSetRackPower", "/Script/AITycoon.DCTPlayerController:ServerSetRackMode",
  "/Script/AITycoon.DCTPlayerController:ServerUpgradeBuildable", "/Script/AITycoon.DCTPlayerController:ServerSellRackWithContents",
  "/Script/AITycoon.DCTPlayerController:ServerUnstuck", "/Script/AITycoon.DCTPlayerController:ServerSetTimeStopped",
  "/Script/AITycoon.DCTPlayerController:ClientShowToast",
  "/Script/AITycoon.DCTPlayerController:ServerRenameRack", "/Script/AITycoon.DCTPlayerController:ServerRenameMachine",
  "/Script/BaquBuild.BaquBuilderComponent:ServerRequestPlace", "/Script/BaquBuild.BaquBuilderComponent:ServerRequestMove",
  "/Script/BaquBuild.BaquBuilderComponent:ServerRequestRemove", "/Script/BaquBuild.BaquBuilderComponent:ClientMoveResult",
  "/Script/BaquBuild.BaquBuilderComponent:ClientBuildResult", "/Script/BaquBuild.BaquBuildSubsystem:SnapToGrid",
}
-- game fields we read. most need a loaded world, so this runs at startup and again after a save loads
function MX.fieldCheck()
  local g = gameState(); local prog = g and comp(g, "Progression")
  local fieldMiss, seen = {}, {}
  if g then seen[#seen + 1] = "DCTGameState" end
  if prog then seen[#seen + 1] = "Progression" end
  if g then
    for _, f in ipairs({ "Progression", "Staff", "CompanyMoney", "CompanyTokens" }) do
      if safe(function() return g[f] end) == nil then fieldMiss[#fieldMiss + 1] = "DCTGameState." .. f end
    end
  end
  if prog then
    for _, f in ipairs({ "XP", "Level", "Catalog", "HallStage" }) do
      if safe(function() return prog[f] end) == nil then fieldMiss[#fieldMiss + 1] = "Progression." .. f end
    end
  end
  -- fields the health labels and the coolant overlay read. checked on the first one we find,
  -- a world without that kind of machine (or no world yet) just skips it
  local function needFields(label, obj, fields)
    if not valid(obj) then return end
    seen[#seen + 1] = label
    for _, f in ipairs(fields) do
      local v = safe(function()
        local o = obj
        for part in f:gmatch("[^%.]+") do o = o[part] end
        return o
      end)
      if v == nil then fieldMiss[#fieldMiss + 1] = label .. "." .. f end
    end
  end
  needFields("DCTBreakdownSettings", safe(function() return StaticFindObject("/Script/AITycoon.Default__DCTBreakdownSettings") end),
    { "LiquidRackFromTier", "CoolantNormalLevel", "CoolantDryLevel" })
  needFields("DCTServerRack", safe(function() return FindFirstOf("DCTServerRack") end),
    { "Runtime.Status", "Runtime.RackCoolingCause", "RackTier", "CoolingSource", "CustomRackName" })
  needFields("DCTWaterStage", safe(function() return FindFirstOf("DCTWaterStage") end), { "Problem", "Condition" })
  needFields("DCTConsumableComponent", safe(function() return FindFirstOf("DCTConsumableComponent") end),
    { "Item", "Amount", "ServiceBelow" })
  MX.fieldsSeen = table.concat(seen, ", ")
  return fieldMiss
end
function MX.selfCheck()
  do
    local g1, g2 = gameState(), gameState()
    local k1, k2 = okey(g1), okey(g2)
    if g1 and k1 == k2 and k1 ~= tostring(g1) then log("object keys: stable (" .. tostring(k1) .. ")", "check")
    elseif g1 then MX.warn("object keys are not stable: " .. tostring(k1) .. " vs " .. tostring(k2), "check") end
  end
  local miss, found, sigs = {}, 0, {}
  for _, path in ipairs(MX.NEEDS) do
    local f = safe(function() return StaticFindObject(path) end)
    if valid(f) then
      found = found + 1
      local parts = {}
      pcall(function() f:ForEachProperty(function(pr)
        parts[#parts + 1] = pr:GetFName():ToString() .. ":" .. pr:GetClass():GetFName():ToString()
      end) end)
      sigs[#sigs + 1] = path .. "(" .. table.concat(parts, ", ") .. ")"
    else miss[#miss + 1] = path end
  end
  local fieldMiss = MX.fieldCheck()
  -- compare with what the last run saw
  local changed = {}
  local old = {}
  local fo = io.open(OUT .. "signatures.txt", "r")
  if fo then for line in fo:lines() do local k = line:match("^(.-)%(") if k then old[k] = line end end; fo:close() end
  for _, sg in ipairs(sigs) do local k = sg:match("^(.-)%("); if old[k] and old[k] ~= sg then changed[#changed + 1] = k end end
  if #sigs > 0 then MX.file("signatures.txt", "w", table.concat(sigs, "\n") .. "\n") end
  MX.check = { found = found, total = #MX.NEEDS, miss = miss, fieldMiss = fieldMiss, changed = changed }
  if #miss == 0 and #fieldMiss == 0 and #changed == 0 then
    log(string.format("game check: all %d functions found, nothing changed since the last run", found), "check")
  else
    if #miss > 0 then MX.warn("game check: missing: " .. table.concat(miss, ", "), "check") end
    if #fieldMiss > 0 then MX.warn("game check: missing fields: " .. table.concat(fieldMiss, ", "), "check") end
    if #changed > 0 then MX.warn("game check: changed since the last run: " .. table.concat(changed, ", "), "check") end
  end
end

-- build extras ------------------------------------------------
MX.recent = MX.recent or {}
do
  local f = io.open(DIR .. "recent.txt", "r")
  if f then for line in f:lines() do if line ~= "" and #MX.recent < 10 then MX.recent[#MX.recent + 1] = line end end; f:close() end
end
function MX.saveRecent()
  local f = io.open(DIR .. "recent.txt", "w")
  if f then for _, n in ipairs(MX.recent) do f:write(n, "\n") end; f:close() end
  MX.keepFiles()
end
MX.redo = MX.redo or {}
function MX.money() return tonumber(call(gameState() or {}, "GetCompanyMoney")) end
function MX.spin(d)
  if MX.placing then MX.placing.yaw = ((MX.placing.yaw or 0) + d) % 360
  elseif MX.moving then MX.moving.yaw = (MX.moving.yaw or 0) + d end
end

-- "Recent" is a fake category
function MX.inCat(it, catName)
  if catName == "Recent" then for _, n in ipairs(MX.recent) do if n == it.name then return true end end; return false end
  return it.cat == catName
end

-- price next to the ghost, red if you can't afford it
function MX.placePrice()
  local pl = MX.placing; if not pl or not pl.x then return end
  local cash, cost = MX.money(), tonumber(pl.item.cost) or 0
  if MX.line then return end
  if pl.ok and cash and cost > cash then
    pl.ok = false; pl.why = "afford"
    MX.status(pl.item.name .. " costs " .. money(cost) .. ", you have " .. money(cash), true)
  elseif pl.ok and cash then
    MX.status(cost > 0 and string.format("%s  ·  %s  ·  you'll have %s left  ·  R to turn", pl.item.name, MX.moneyLabel(cost), MX.moneyLabel(cash - cost))
      or string.format("%s  ·  Free  ·  R to turn", pl.item.name))
  end
end

-- what is built right now, by address
function MX.keysNow()
  local k = {}
  for _, p in ipairs(MX.placedList()) do local key = okey(p.a); if key then k[key] = true end end
  return k
end
-- the game confirms placements a moment later; whatever is new then can be taken back
function MX.recordPlaced(before, label)
  later(900, function()
    local fresh = {}
    MX.placedAt = nil
    for _, p in ipairs(MX.placedList()) do
      local key = okey(p.a)
      if key and not before[key] then fresh[#fresh + 1] = key; if MX.dead then MX.dead[key] = nil end end
    end
    if #fresh == 0 then return end
    local gone = {}
    MX.pushUndo(label, function()
      local b = MX.builder()
      gone = {}
      for _, key in ipairs(fresh) do
        local a = MX.live(key)
        if a and valid(b) then
          -- remember what it was and where, so Redo can build it again
          local def = MX.defOf(a)
          local loc = safe(function() return a:K2_GetActorLocation() end)
          if def and loc then gone[#gone + 1] = { def = def, x = loc.X, y = loc.Y, yaw = MX.yawOf(a), floor = MX.floorOf and MX.floorOf(loc.Z) or 1 } end
          MX.forget(key)
          pcall(function() b:ServerRequestRemove(a) end)
        end
      end
      map.needScan = true
    end, function()
      if #gone == 0 then return end
      local before2 = MX.keysNow()
      local keepFloor = MX.floor
      local n = 0
      for _, g in ipairs(gone) do
        MX.floor = g.floor; MX.gz = nil
        if MX.placeAt(g.def, g.x, g.y, g.yaw) then n = n + 1 end
      end
      MX.floor = keepFloor; MX.gz = nil
      map.needScan = true
      -- the rebuilt machines have new addresses: point this undo step at them
      later(900, function()
        local now = {}
        for _, q in ipairs(MX.placedList()) do
          local key = okey(q.a)
          if key and not before2[key] then now[#now + 1] = key; if MX.dead then MX.dead[key] = nil end end
        end
        for i = #fresh, 1, -1 do fresh[i] = nil end
        for i, key in ipairs(now) do fresh[i] = key end
      end)
      if n < #gone then toast("Couldn't rebuild " .. (#gone - n) .. " of them: something is in the way", 3) end
    end)
  end)
end

-- undo and redo for everything that has a pushUndo
function MX.pushUndo(label, fn, redoFn)
  map.rebuildTop = true
  MX.undo[#MX.undo + 1] = { label = label, fn = fn, redo = redoFn }
  if #MX.undo > 40 then table.remove(MX.undo, 1) end
  if not MX.undoing then MX.redo = {} end
end
function MX.doUndo()
  local u = table.remove(MX.undo)
  if not u then toast("Nothing to undo", 1); return end
  MX.undoing = true
  local ok, err = pcall(u.fn)
  MX.undoing = false
  if u.redo then MX.redo[#MX.redo + 1] = u end
  log("undo " .. u.label .. (ok and "" or (": " .. tostring(err))), "undo")
  toast("Undone: " .. u.label, 1)
  map.rebuildTop = true
end
function MX.doRedo()
  local u = table.remove(MX.redo)
  if not u then toast("Nothing to redo", 1); return end
  MX.undoing = true
  local ok, err = pcall(u.redo)
  MX.undoing = false
  MX.undo[#MX.undo + 1] = u
  log("redo " .. u.label .. (ok and "" or (": " .. tostring(err))), "undo")
  toast("Redone: " .. u.label, 1)
  map.rebuildTop = true
end

-- duplicate: pick up another copy of a machine
function MX.duplicate(it)
  local def = MX.defOf(it.a)
  if not def then toast("Can't copy that one", 3); return end
  local k = okey(def)
  for _, item in ipairs(MX.catalog().items) do
    if okey(item.def) == k then MX.startPlace(item); map.rebuildTop = true; toast("Copy of " .. item.name .. ": click to place", 1); return end
  end
  toast("That machine isn't in the build list", 3)
end

-- note what is about to happen before each action that talks to the game
for _, name in ipairs({ "startMove", "moveTo", "rotate", "placeAt", "sell", "upgrade" }) do
  local f = MX[name]
  if type(f) == "function" then MX[name] = function(...) MX.crumb("MX." .. name); return f(...) end end
end
later(3500, function() MX.selfCheck() end)
log(TITLE .. " " .. VERSION .. " loaded")

-- mesh access
-- never cache meshes, ask the live machine (found again by key) every time
MX.dead = MX.dead or {}
function MX.compsOf(key)
  if not key or MX.dead[key] then MX.compWhy = "removed"; return {} end
  if MX.lastDestroy and os.clock() - MX.lastDestroy < 3 then MX.compWhy = "just removed something"; return {} end
  MX.compWhy = nil
  -- the game rebuilds meshes and re-routes cables right after a move/place/upgrade, hands off
  if MX.busyUntil and os.clock() < MX.busyUntil then MX.compWhy = "busy"; return {} end
  local a = MX.live(key)
  if not a then return {} end
  if safe(function() return a:IsActorBeingDestroyed() end) == true then MX.dead[key] = true; return {} end
  local out = {}
  for _, path in ipairs({ "/Script/Engine.StaticMeshComponent", "/Script/Engine.SkeletalMeshComponent" }) do
    local cls = safe(function() return StaticFindObject(path) end)
    if cls and valid(cls) then
      local arr = safe(function() return a:K2_GetComponentsByClass(cls) end)
      local function take(c)
        if c == nil then return end
        if not valid(c) then c = safe(function() return c:get() end) end
        if c ~= nil and valid(c) then out[#out + 1] = c end
      end
      local got = arr ~= nil and eachStruct(arr, take) or 0
      if got == 0 then
        local arr2 = safe(function() return a:GetComponentsByClass(cls) end)
        if arr2 ~= nil then eachStruct(arr2, take) end
      end
      MX.compWhy = (MX.compWhy or "") .. string.format(" %s:%s/%d", path:match("%.(%w+)$"), arr == nil and "nil" or type(arr), got)
    end
  end
  return out
end
-- MX.comps[key] still works, it just builds a fresh list every time
function MX.indexComps()
  MX.comps = setmetatable({}, { __index = function(_, k) local l = MX.compsOf(k); return #l > 0 and l or nil end, __newindex = function() end })
  MX.indexed = os.clock()
end
MX.indexComps()
function MX.outline(it, on)
  if not it or not it.key then return end
  if on and MX.liveKeys and not MX.liveKeys[it.key] then return end
  for _, c in ipairs(MX.compsOf(it.key)) do
    if on then pcall(function() c:SetRenderCustomDepth(true); c:SetCustomDepthStencilValue(MX.stencil()) end)
    else pcall(function() c:SetRenderCustomDepth(false); c:SetCustomDepthStencilValue(0) end) end
  end
end
function MX.tint(actor, red)
  if actor == nil then return end
  local key = okey(actor)
  MX.tinted = MX.tinted or {}
  if red then
    if MX.tinted[key] then return end
    local mid = MX.redMat(); if not mid then return end
    local saved = {}
    for ci, c in ipairs(MX.compsOf(key)) do
      local n = safe(function() return c:GetNumMaterials() end) or 0
      local mats = {}
      for i = 0, n - 1 do
        mats[i] = safe(function() return c:GetMaterial(i) end)
        pcall(function() c:SetMaterial(i, mid) end)
      end
      saved[ci] = { mats, n }
    end
    MX.tinted[key] = saved
  elseif MX.tinted[key] then
    local saved = MX.tinted[key]
    MX.tinted[key] = nil
    for ci, c in ipairs(MX.compsOf(key)) do
      local e = saved[ci]
      if e then for i = 0, e[2] - 1 do if e[1][i] then pcall(function() c:SetMaterial(i, e[1][i]) end) end end end
    end
  end
end

-- boxes and lines drawn over the map
function MX.rectW(key, r, fill, line)
  MX.rects = MX.rects or {}
  local e = MX.rects[key]
  if not r then
    if e then pcall(function() e.w:RemoveFromParent() end); MX.rects[key] = nil end
    return
  end
  if not e then
    local b = make(map.ui.tree, "Border")
    pcall(function() b:SetBrushColor(fill); b:SetVisibility(3) end)
    local slot = map.ui.canvas:AddChildToCanvas(b)
    pcall(function() slot:SetAutoSize(false) end)
    e = { w = b, slot = slot }
    MX.rects[key] = e
  end
  pcall(function() e.slot:SetPosition({ X = r[1], Y = r[2] }); e.slot:SetSize({ X = math.max(1, r[3]), Y = math.max(1, r[4]) }) end)
end
function MX.lineW(key, ax, ay, bx, by, color)
  MX.lines2 = MX.lines2 or {}
  local e = MX.lines2[key]
  if not ax or not bx then
    if e then pcall(function() e.w:SetVisibility(1) end) end
    return
  end
  if not e then
    local b = make(map.ui.tree, "Border")
    pcall(function() b:SetBrushColor(color); b:SetVisibility(3) end)
    local slot = map.ui.canvas:AddChildToCanvas(b)
    pcall(function() slot:SetAutoSize(false); slot:SetAlignment({ X = 0.5, Y = 0.5 }) end)
    e = { w = b, slot = slot }
    MX.lines2[key] = e
  end
  local dx, dy = bx - ax, by - ay
  local len = math.sqrt(dx * dx + dy * dy)
  pcall(function()
    e.slot:SetPosition({ X = (ax + bx) / 2, Y = (ay + by) / 2 })
    e.slot:SetSize({ X = len, Y = 2 })
    e.w:SetRenderTransformAngle(math.deg(math.atan(dy, dx)))
    e.w:SetVisibility(3)
  end)
end
-- machines whose spot on screen falls inside a rectangle (pixels)
function MX.itemsIn(x0, y0, x1, y1)
  local ax, bx, ay, by = math.min(x0, x1) / map.scale, math.max(x0, x1) / map.scale, math.min(y0, y1) / map.scale, math.max(y0, y1) / map.scale
  local out = {}
  for _, it in ipairs(map.items or {}) do
    local sx, sy = project({ X = it.x, Y = it.y, Z = it.z + 40 })
    if sx and sx >= ax and sx <= bx and sy >= ay and sy <= by then out[#out + 1] = it end
  end
  return out
end
local function boxFromDrag(d, mx, my) return { math.min(d.x, mx) / map.scale, math.min(d.y, my) / map.scale, math.abs(mx - d.x) / map.scale,
    math.abs(my - d.y) / map.scale } end

-- favourites
MX.favs = {}
pcall(function()
  local f = io.open(DIR .. "favourites.txt", "r")
  if f then for l in f:lines() do if l ~= "" then MX.favs[l] = true end end; f:close() end
end)
function MX.toggleFav(name)
  MX.favs[name] = not MX.favs[name] or nil
  local f = io.open(DIR .. "favourites.txt", "w")
  if f then for n in pairs(MX.favs) do f:write(n, "\n") end; f:close() end
  MX.keepFiles()
  if not next(MX.favs) and MX.catNames and MX.catNames[MX.buildCat] == "Favourites" then MX.buildCat = 1; MX.buildCatName = nil end
  map.rebuildTop = true
end
do
  local baseCat, baseIn = MX.catalog, MX.inCat
  function MX.catalog()
    local c = baseCat()
    local cats = {}
    if next(MX.favs) then cats[1] = "Favourites" end
    for _, n in ipairs(c.cats) do if n ~= "Favourites" then cats[#cats + 1] = n end end
    MX.catNames = cats
    return { items = c.items, cats = cats }
  end
  function MX.inCat(it, catName)
    if catName == "Favourites" then return MX.favs[it.name] == true end
    return baseIn(it, catName)
  end
end

-- select / paste / bulldozer ----------------------------------
MX.pasteYaw = 0
function MX.setBuildTool(t)
  if MX.pasteClear then MX.pasteClear() end
  if MX.tool == t then t = nil end
  MX.cancelPlace(); MX.cancelMove(); MX.closePie()
  if t ~= "doze" and MX.dozer then MX.dozer = false; MX.dozeDisarm(); MX.dozeCancelGroup() end
  MX.tool = t
  MX.dozer = (t == "doze")
  MX.drag = nil
  MX.rectW("drag", nil)
  if MX.ghost then for _, w in ipairs(MX.ghost) do pcall(function() w:RemoveFromParent() end) end; MX.ghost = nil end
  MX.status(nil)
  map.sel = nil
  map.rebuildTop = true
end
function MX.dozerOff()
  if MX.dozeArm then pcall(MX.tint, MX.dozeArm.a, false) end
  MX.dozeCancelGroup()
  MX.dozer, MX.dozeArm = false, nil
  if MX.tool == "doze" then MX.tool = nil end
  if MX.dozeShown then MX.dozeShown = false; MX.status(nil) end
end
function MX.dozeDisarm()
  if MX.dozeArm then pcall(MX.tint, MX.dozeArm.a, false) end
  MX.dozeArm = nil
end
function MX.dozeCancelGroup()
  for _, it in ipairs(MX.dozeGroup or {}) do pcall(MX.tint, it.a, false) end
  MX.dozeGroup = nil
end
function MX.dozeGroupGo()
  local list = MX.dozeGroup or {}
  MX.dozeGroup = nil
  if #list == 0 then return end
  local m0 = MX.money()
  for _, it in ipairs(list) do
    if MX.tinted then MX.tinted[it.key] = nil end
    MX.armedSell = it
    pcall(MX.sell, it)
  end
  K.sound("ClickSound")
  later(900, function()
    local m1 = MX.money()
    local g = (m0 and m1) and m1 - m0 or 0
    toast("Sold " .. #list .. " things" .. (g > 0 and (" (+" .. MX.moneyLabel(g) .. ")") or ""), 1, 0, 0, "Sell")
  end)
end
function MX.toolDown(mx, my)
  if MX.tool == "select" or MX.tool == "doze" or MX.tool == "paste" then
    MX.drag = { x = mx, y = my }
    return true
  end
end
function MX.toolMove(mx, my)
  local t, d = MX.tool, MX.drag
  if (t == "select" or t == "doze") and d and MX.l then
    if math.abs(mx - d.x) + math.abs(my - d.y) > 6 then MX.rectW("drag", boxFromDrag(d, mx, my), alpha(t == "doze" and S.bad or S.accent, 0.22)) end
  end
  if t == "select" and not d then
    MX.status("Click a machine to copy it, or drag a box around several", false); MX.statusAt(mx, my)
  elseif t == "paste" then MX.pasteGhost(mx, my) end
end
function MX.toolUp(mx, my, moved)
  local t, d = MX.tool, MX.drag
  MX.drag = nil
  MX.rectW("drag", nil)
  if t == "doze" then
    if MX.dozeGroup then
      if not moved then MX.dozeGroupGo() else MX.dozeCancelGroup() end
      MX.status(nil); return
    end
    if moved and d then
      local list = MX.itemsIn(d.x, d.y, mx, my)
      if #list == 0 then return end
      MX.dozeDisarm()
      MX.dozeGroup = list
      for _, it in ipairs(list) do pcall(MX.tint, it.a, true) end
      MX.dozeShown = true
      MX.status("Demolish " .. #list .. " things? Click to confirm  ·  right-click to cancel", true); MX.statusAt()
    else
      MX.dozeClick(pickAt(mx, my))
    end
  elseif t == "select" then
    local list = (moved and d) and MX.itemsIn(d.x, d.y, mx, my) or {}
    if not moved then local it = pickAt(mx, my); if it then list = { it } end end
    MX.copy(list)
  elseif t == "paste" and not moved then
    MX.pasteHere(mx, my)
  end
end
function MX.copy(list)
  if MX.pasteClear then MX.pasteClear() end
  local clip, sx, sy = {}, 0, 0
  for _, it in ipairs(list) do
    local def = MX.defOf(it.a)
    if def then clip[#clip + 1] = { def = def, x = it.x, y = it.y, yaw = MX.yawOf(it.a) or 0, cost = tonumber(safe(function() return def.Cost end)) or 0,
      name = it.name or itemName(it) }; sx, sy = sx + it.x, sy + it.y end
  end
  if #clip == 0 then toast("Nothing there to copy", 1); return end
  local cx, cy = sx / #clip, sy / #clip
  local cost = 0
  for _, e in ipairs(clip) do e.dx, e.dy = e.x - cx, e.y - cy; cost = cost + e.cost end
  MX.clip = { list = clip, cost = cost }
  -- remember each machine's meshes so the paste preview can show real copies
  MX.unhold(MX.clipHold)
  MX.clipHold = MX.holder()
  local byKey = {}
  for _, it in ipairs(list) do byKey[it.x .. "," .. it.y] = it end
  for _, e in ipairs(clip) do
    local it = byKey[e.x .. "," .. e.y]
    e.parts = it and MX.capture and MX.capture(it) or {}
  end
  MX.pasteYaw = 0
  toast("Copied " .. #clip .. (#clip == 1 and " thing" or " things") .. "  ·  Paste to place copies (" .. MX.moneyLabel(cost) .. ")", 1, 0, 0, "Copy")
  MX.tool = "paste"
  map.rebuildTop = true
end
local function rot(dx, dy, deg)
  local r = math.rad(deg); local c, s = math.cos(r), math.sin(r)
  return dx * c - dy * s, dx * s + dy * c
end
function MX.pasteSpots(mx, my)
  local clip = MX.clip; if not clip then return nil end
  local gx, gy = MX.ground(mx, my, MX.buildZ())
  if not gx then return nil end
  local cell = MX.cell() or 25
  gx, gy = math.floor(gx / cell + 0.5) * cell, math.floor(gy / cell + 0.5) * cell
  local spots = {}
  for _, e in ipairs(clip.list) do
    local dx, dy = rot(e.dx, e.dy, MX.pasteYaw)
    spots[#spots + 1] = { e = e, x = gx + dx, y = gy + dy, yaw = (e.yaw + MX.pasteYaw) % 360 }
  end
  return spots, gx, gy
end
function MX.pasteGhost(mx, my)
  MX.pasteOutline(mx, my)
  MX.pastePreview(mx, my)
end
-- which of the copies fit where they'd land now. Checked again when the group moves, and twice a second for things that
-- moved in the meantime
function MX.pasteCheck(spots)
  local now, z = os.clock(), MX.buildZ()
  local key = string.format("%.0f|%.0f|%d|%s", spots[1].x, spots[1].y, MX.pasteYaw or 0, tostring(z))
  local f = MX.pasteFit
  if f and f.clip == MX.clip and f.key == key and now - f.at < (#spots > 40 and 1.5 or 0.5) then return f end
  f = { clip = MX.clip, key = key, at = now, ok = {}, how = {}, n = 0, cost = 0 }
  for i, sp in ipairs(spots) do
    local free, why, how = MX.spotFree(MX.obb(sp.x, sp.y, z, sp.yaw, MX.footprint(sp.e.def)), nil, sp.e.def)
    if not free then f.how[i] = how end
    local refused = MX.blocked[MX.spotKey(sp.e.def, sp.x, sp.y, sp.yaw)]
    if refused then free = false; f.why = f.why or tostring(refused)
    elseif not free then f.why = f.why or (tostring(why) .. " is in the way") end
    f.ok[i] = free
    if free then f.n = f.n + 1; f.cost = f.cost + (sp.e.cost or 0) end
  end
  f.afford = (MX.money() or 0) >= f.cost
  local bits = {}
  for i = 1, #spots do bits[i] = f.ok[i] and "1" or "0" end
  f.look = table.concat(bits) .. tostring(f.afford)
  MX.pasteFit = f
  return f
end
function MX.pasteOutline(mx, my)
  local spots = MX.pasteSpots(mx, my)
  if not spots then return end
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, s in ipairs(spots) do
    local ext = MX.footprint(s.e.def).ext
    local r = math.max(ext.X, ext.Y)
    x0, y0, x1, y1 = math.min(x0, s.x - r), math.min(y0, s.y - r), math.max(x1, s.x + r), math.max(y1, s.y + r)
  end
  local f = MX.pasteCheck(spots)
  local all = f.n == #spots
  MX.drawFootprint((x0 + x1) / 2, (y0 + y1) / 2, MX.buildZ(), 0, { X = (x1 - x0) / 2, Y = (y1 - y0) / 2 },
    (not f.afford or f.n == 0) and S.bad or all and S.ok or S.warn)
  local what
  if f.n == 0 then what = "Can't paste here: " .. tostring(f.why)
  elseif not f.afford then what = "Not enough money: " .. MX.moneyLabel(f.cost)
  elseif all then what = string.format("Paste %d %s  ·  %s", #spots, #spots == 1 and "thing" or "things", MX.moneyLabel(f.cost))
  else what = string.format("%d of %d fit  ·  %s  ·  %s", f.n, #spots, MX.moneyLabel(f.cost), tostring(f.why)) end
  MX.status(what .. "  ·  R to turn  ·  right-click to stop", not f.afford or f.n == 0)
  MX.statusAt(mx, my)
end
function MX.pasteHere(mx, my)
  local spots = MX.pasteSpots(mx, my)
  if not spots then return end
  MX.obs, MX.pasteFit = nil, nil                     -- look again right before building
  local f = MX.pasteCheck(spots)
  if not f.afford then toast("Not enough money to paste this (" .. MX.moneyLabel(f.cost) .. ")", 3); return end
  local before = MX.keysNow()
  local done, why = 0, nil
  -- the red ones too: the game decides, and it only takes money for what gets built
  for i, s in ipairs(spots) do
    local ok, w = MX.placeAt(s.e.def, s.x, s.y, s.yaw, nil)
    if ok and f.how[i] then log(tostring(s.e.name) .. " was red, but the game built it: " .. f.how[i], "fits") end
    if ok then done = done + 1 else why = why or w end
  end
  MX.placedAt = nil; MX.obs = nil; MX.pasteFit = nil; map.needScan = true
  if done > 0 then MX.recordPlaced(before, "paste " .. done .. (done == 1 and " thing" or " things")) end
  if done == #spots then toast("Placed " .. done .. (done == 1 and " thing" or " things"), 1, 0, 0, "Check")
  else toast("Placed " .. done .. " of " .. #spots .. (why and ("  ·  " .. tostring(why)) or ""), 2) end
end

-- snap guides: lines to anything the ghost lines up with
function MX.snapGuides()
  local pl = MX.placing
  if not pl or not pl.x or cfg.snapGuides == false then MX.lineW("gx"); MX.lineW("gy"); return end
  local z = MX.buildZ() + 4
  local bestX, bestY, dX, dY = nil, nil, 1e9, 1e9
  for _, o in ipairs(MX.obstacles()) do
    local b = o.box
    local dist = math.abs(b.x - pl.x) + math.abs(b.y - pl.y)
    if dist > 60 and dist < 3000 then
      if math.abs(b.x - pl.x) < 2 and dist < dX then bestX, dX = b, dist end
      if math.abs(b.y - pl.y) < 2 and dist < dY then bestY, dY = b, dist end
    end
  end
  local ax, ay = project({ X = pl.x, Y = pl.y, Z = z })
  local col = alpha(S.accent, 0.9)
  if bestX and ax then local bx, by = project({ X = bestX.x, Y = bestX.y, Z = z }); MX.lineW("gx", ax, ay, bx, by, col) else MX.lineW("gx") end
  if bestY and ax then local bx, by = project({ X = bestY.x, Y = bestY.y, Z = z }); MX.lineW("gy", ax, ay, bx, by, col) else MX.lineW("gy") end
end

-- view tools --------------------------------------------------
-- overlay label and colour for one machine, read from the game (scan time only, see MX.scanExtras)
function MX.ovNow(it)
  local ovMode = cfg.mapOverlay or 0
  if ovMode == 0 or it.kind == "other" then return nil end
  local now = os.clock()
  if it._ov and it._ov.m == ovMode and now - it._ov.at < 1 then return it._ov end
  local t, c
  local function perSec(v) v = v or 0; if v < 100 then return string.format("$%.2f", v) end; return MX.moneyLabel(v) end
  local rt = it.kind == "rack" and safe(function() local r = it.a.Runtime; return { st = r.Status, pd = r.PowerDemandKW, ps = r.PowerSupplyKW,
      cd = r.CoolingDemandKW,
    cs = r.CoolingSupplyKW, tok = r.TokensPerSecond, cost = r.CostPerSecond } end)
  local ur = it.kind == "util" and safe(function() local r = it.a.Runtime; return { del = r.DeliveredKW, dem = r.DemandKW, cost = r.CostPerSecond } end)
  local kind = it.kind == "util" and (tonumber(safe(function() return it.a.Kind end)) or 0) or nil
  local function grade(v, lowBad) -- v is 0..1, higher is better
    if v >= 0.95 then return S.ok elseif v >= (lowBad or 0.7) then return S.warn end
    return S.bad
  end
  if ovMode == 1 or ovMode == 2 then
    local want = ovMode == 1 and "power" or "cool"
    if rt and rt.st and rt.st ~= 0 then
      local d, s = want == "power" and rt.pd or rt.cd, want == "power" and rt.ps or rt.cs
      if d and d > 0 then local v = math.min(1, (s or 0) / d); t = string.format("%d%% %s", math.floor(v * 100 + 0.5), want == "power" and "power"
          or "cooled"); c = grade(v) end
    elseif ur and kind and ((want == "power" and (kind == 0 or kind == 5 or kind == 6)) or (want == "cool" and (kind == 1 or kind == 3 or kind == 4))) then
      local cap = tonumber(safe(function() return it.a:GetEffectiveCapacityKW() end)) or tonumber(safe(function() return it.a.CapacityKW end))
      if cap and cap > 0 then
        local load = (ur.del or ur.dem or 0) / cap
        t = string.format("%d%% load", math.floor(load * 100 + 0.5))
        c = load > 0.95 and S.bad or (load > 0.75 and S.warn or S.ok)
      end
    end
  elseif ovMode == 4 then
    -- liquid cooling: racks from the game's liquid tier up, and the coolant chain feeding them
    local cs = MX.coolSettings()
    if it.kind == "rack" then
      local tier = safe(function() return it.a.RackTier end)
      if type(tier) == "number" and tier >= cs.liquidFrom and rt and rt.st and rt.st ~= 0 then
        local cf = safe(function() return it.a.Runtime.CoolingFactor end)
        local cause = safe(function() return it.a.Runtime.RackCoolingCause end)
        local src = safe(function() return it.a.CoolingSource end)
        if cause == 11 then t, c = "Loop fouled", S.bad
        elseif src == nil or not valid(src) then t, c = "Liquid · not connected", S.bad
        elseif type(cf) == "number" then
          local v = math.max(0, math.min(1, cf))
          t = string.format("Liquid · %d%% cooled", math.floor(v * 100 + 0.5)); c = grade(v)
        else t, c = "Liquid", S.ok end
      end
    elseif MX.isCoolant(it.a) then
      local h, why = MX.health(it)
      local lv = safe(function() return it.a.Repair.State.Level end)
      local racks = tonumber(safe(function() return it.a.Runtime.RacksBehind end)) or tonumber(safe(function() return it.a.Runtime.Consumers end)) or 0
      if h == "bad" or h == "warn" then t, c = why, (h == "bad" and S.bad or S.warn)
      elseif type(lv) == "number" and lv > 0 then
        t = string.format("Coolant %d%%", math.floor(math.min(1, lv / cs.normal) * 100 + 0.5))
          .. (racks > 0 and ("  ·  " .. racks .. " racks") or ""); c = S.ok
      else t = racks > 0 and (racks .. (racks == 1 and " rack" or " racks")) or "Coolant"; c = S.ok end
    end
  elseif ovMode == 3 then
    if rt then
      local tok, cost = rt.tok or 0, rt.cost or 0
      if tok > 0 or cost > 0 then
        t = string.format("+%.1f tokens/s  ·  −%s/s", tok, perSec(cost))
        c = tok > 0 and S.ok or S.bad
      end
    elseif ur and (ur.cost or 0) > 0 then t = "−" .. perSec(ur.cost) .. "/s"; c = S.sub end
  end
  it._ov = { m = ovMode, at = now, t = t, c = c }
  return it._ov
end
function MX.findMatches()
  local q = (MX.find or ""):lower()
  if q == "" then return {} end
  local out = {}
  for _, it in ipairs(map.items or {}) do
    local n = (it.name or itemName(it) or ""):lower()
    it.name = it.name or itemName(it)
    if n:find(q, 1, true) then out[#out + 1] = it end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end
function MX.findGo(step)
  local m = MX.findMatches()
  MX.findN = #m
  if #m == 0 then return end
  MX.findIdx = ((MX.findIdx or 0) + step - 1) % #m + 1
  local it = m[MX.findIdx]
  map.sel = it; flyTo(it, 1400); map.layoutDirty = true; map.rebuildTop = true
end
function MX.nextProblem()
  local list = {}
  for _, it in ipairs(map.items or {}) do
    if it.kind ~= "other" then local h = MX.health(it); if h == "bad" or h == "warn" then list[#list + 1] = it end end
  end
  if #list == 0 then toast("No problems right now", 1, 0, 0, "Check"); return end
  table.sort(list, function(a, b) return a.key < b.key end)
  MX.probIdx = (MX.probIdx or 0) % #list + 1
  local it = list[MX.probIdx]
  local _, why = MX.health(it)
  map.sel = it; flyTo(it, 1200); MX.openPie(it); map.layoutDirty = true
  toast((it.name or itemName(it)) .. ": " .. tostring(why) .. "  (" .. MX.probIdx .. " of " .. #list .. ")", 2)
end

-- per-frame jobs
MX.jobs = {}
function MX.everyFrame(name, fn) MX.jobs[#MX.jobs + 1] = { name = name, fn = fn } end
function MX.extraTick(mx, my)
  for _, j in ipairs(MX.jobs) do
    local ok, err = pcall(j.fn, mx, my)
    if not ok and not j.failed then j.failed = true; MX.warn("frame job " .. j.name .. ": " .. tostring(err)) end
  end
end
MX.everyFrame("ghost", function()
  if MX.ghost and not MX.placing and not MX.moving and MX.tool ~= "paste" then
    for _, w in ipairs(MX.ghost) do pcall(function() w:RemoveFromParent() end) end
    MX.ghost = nil
  end
end)
MX.everyFrame("undo tip", function(mx, my)
  if MX.undoRect and mx then
    local m = { X = mx / map.scale, Y = my / map.scale }
    local over = inRect(m, MX.undoRect) and #MX.undo > 0 and not MX.placing and not MX.dozer and not MX.tool
    if over then
      local l = {}
      for i = #MX.undo, math.max(1, #MX.undo - 3), -1 do l[#l + 1] = MX.undo[i].label end
      local txt = "Undo: " .. table.concat(l, "  ·  then ")
      MX.undoTip = true; MX.status(txt, false); MX.statusAt(mx, my)
    elseif MX.undoTip then MX.undoTip = false; MX.status(nil) end
  end
end)
MX.everyFrame("overlay", function()
  local ov = cfg.mapOverlay or 0
  if ov ~= MX.ovShown then
    -- switched: drop the old labels at once instead of waiting for the next scan
    MX.ovShown = ov
    for _, it in ipairs(map.items or {}) do it._ovs = nil; it._ov = nil end
    for _, mk in ipairs(map.markers or {}) do mk.shown = nil; mk.color = nil end
    map.needScan = true; map.layoutDirty = true
  end
  if ov > 0 then
    local now = os.clock()
    if not MX.ovAt or now - MX.ovAt > 1 then MX.ovAt = now; map.layoutDirty = true; for _, mk in ipairs(map.markers or {}) do mk.color = nil end end
  end
end)

-- one look for every text box: icon, placeholder, text, blinking caret, result count, clear button
function MX.inputBox(ui, G, hits, o)
  local x, y, w, h = o.x, o.y, o.w, o.h
  local fill = K.InputFill or alpha(S.text, 0.06)
  local focus = o.focus
  local bg = focus and K.mix(fill, alpha(S.text, 1), 0.05) or fill
  if focus then K.box(ui, alpha(S.accent, 0.18), nil, 0, K.t.small + 3, x - 3, y - 3, w + 6, h + 6, G) end
  local box = K.box(ui, bg, focus and (K.FocusOutline or S.accent) or (K.InputOutline or alpha(S.text, 0.12)), focus and 2 or 1, K.t.small + 1, x, y, w, h, G)
  K.control({ tag = "bar", b = box, base = bg, hov = K.mix(fill, alpha(S.text, 1), 0.06), press = K.mix(fill, alpha(S.text, 1), 0.09), rect = { x, y, w, h } })
  local hasG = K.icon(ui, { "Search" }, 16, focus and S.accent or S.muted, x + 6, y, 26, h, G)
  local tx = x + (hasG and 34 or 12)
  local text = o.text or ""
  local right = 10
  if text ~= "" then right = h end
  local cw = 0
  if o.count then
    cw = K.width(o.count, K.t.caption + 1) + 16
    local cx = x + w - right - cw - 2
    K.box(ui, alpha(o.bad and S.bad or S.text, o.bad and 0.18 or 0.08), nil, 0, 8, cx, y + (h - 20) / 2, cw, 20, G)
    K.text(ui, o.count, { size = K.t.caption + 1, weight = "SemiBold", color = o.bad and S.bad or S.sub, x = cx, y = y + (h - 20) / 2, w = cw, h = 20,
        align = 1, group = G })
  end
  local room = w - (tx - x) - right - cw - 8
  local shown = text
  while #shown > 0 and K.width(shown, K.t.body) > room do shown = shown:sub(2) end
  K.text(ui, text ~= "" and shown or (focus and "" or o.placeholder), { size = K.t.body, color = text ~= "" and S.text or S.muted, x = tx, y = y, w = room,
      h = h, group = G })
  if focus then
    local caretX = tx + (text ~= "" and K.width(shown, K.t.body) or 0) + 1
    MX.caret = K.box(ui, K.FocusOutline or S.accent, nil, 0, 1, caretX, y + 10, 2, h - 20, G)
    if text == "" then K.text(ui, o.placeholder, { size = K.t.body, color = alpha(S.muted, 0.6), x = tx + 6, y = y, w = room, h = h, group = G }) end
  else
    MX.caret = nil
  end
  hits[#hits + 1] = { rect = { x, y, w, h }, fn = function() K.sound("ClickSound"); o.onFocus() end }
  if text ~= "" then
    K.button(ui, { tag = "bar", group = G, x = x + w - h + 5, y = y + 5, w = h - 10, h = h - 10, kind = K.GHOST, icon = { "Close", "X" },
      text = (MX.glyph and MX.glyph("Close", "X")) and "" or "×", size = K.t.smallT, radius = 6, hits = hits, fn = function() o.onClear() end })
  end
end

-- 3D paste preview
local function rot2(x, y, deg) local r = math.rad(deg); local c, s = math.cos(r), math.sin(r); return x * c - y * s, x * s + y * c end
function MX.capture(it)
  local parts = {}
  local a = MX.live(it.key)
  if not a then log("capture " .. tostring(it.key) .. ": machine not found", "paste"); return parts end
  local L = safe(function() local v = a:K2_GetActorLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
  local ayaw = MX.yawOf(a) or 0
  if not L then return parts end
  local comps = MX.compsOf(it.key)
  local nMesh = 0
  MX.capStat = { comps = #comps }
  for _, c in ipairs(comps) do
    local mesh = safe(function() return c.StaticMesh end)
    if mesh == nil then mesh = safe(function() return c:GetStaticMesh() end) end
    if mesh ~= nil then nMesh = nMesh + 1 end
    local vis = safe(function() return c:IsVisible() end)
    if mesh ~= nil and valid(mesh) and vis ~= false then
      local P = safe(function() local v = c:K2_GetComponentLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
      local R = safe(function() local v = c:K2_GetComponentRotation(); return { P = v.Pitch, Y = v.Yaw, R = v.Roll } end)
      local S3 = safe(function() local v = c:K2_GetComponentScale(); return { X = v.X, Y = v.Y, Z = v.Z } end) or { X = 1, Y = 1, Z = 1 }
      if P and R then
        local rx, ry = rot2(P.X - L.X, P.Y - L.Y, -ayaw)
        local mats = {}
        local n = safe(function() return c:GetNumMaterials() end) or 0
        for i = 0, math.min(n, 8) - 1 do
          local m = safe(function() return c:GetMaterial(i) end)
          if m ~= nil and MX.hold(MX.clipHold, m) then mats[i] = m end
        end
        parts[#parts + 1] = { mesh = mesh, mats = mats, n = math.min(n, 8), rx = rx, ry = ry, rz = P.Z - L.Z, p = R.P, y = R.Y - ayaw, r = R.R, s = S3 }
      end
    end
  end
  return parts
end
function MX.pasteClear()
  for _, g in ipairs(MX.pasteActors or {}) do pcall(function() g.a:K2_DestroyActor() end) end
  MX.pasteActors, MX.pasteAt, MX.pasteRed, MX.pasteFit = nil, nil, nil, nil
end
function MX.pasteSpawn()
  MX.pasteClear()
  if not (MX.clip and map.world) then return end
  local cls = safe(function() return StaticFindObject("/Script/Engine.StaticMeshActor") end)
  if not (cls and valid(cls)) then return end
  local list, total = {}, 0
  for ei, e in ipairs(MX.clip.list) do
    for _, part in ipairs(e.parts or {}) do
      total = total + 1
      if total > 400 then break end
      local a = safe(function() return map.world:SpawnActor(cls, { X = 0, Y = 0, Z = -100000 }, { Pitch = 0, Yaw = 0, Roll = 0 }) end)
      if a and valid(a) then
        pcall(function() a:SetActorEnableCollision(false) end)
        local c = safe(function() return a.StaticMeshComponent end)
        if c and valid(c) then
          pcall(function() c:SetMobility(2) end)
          pcall(function() c:SetStaticMesh(part.mesh) end)
          pcall(function() c:SetCollisionEnabled(0) end)
          pcall(function() c:SetCastShadow(false) end)
          for i = 0, part.n - 1 do if part.mats[i] then pcall(function() c:SetMaterial(i, part.mats[i]) end) end end
          pcall(function() a:SetActorScale3D(part.s) end)
          list[#list + 1] = { a = a, c = c, e = ei, part = part }
        end
      end
    end
  end
  MX.pasteActors = list
  local nParts = 0
  for _, e in ipairs(MX.clip.list) do nParts = nParts + #(e.parts or {}) end
  log(string.format("paste preview: %d meshes from %d parts (last lookup: %s, comps %s)", #list, nParts, tostring(MX.compWhy),
      tostring(MX.capStat and MX.capStat.comps)), "paste")
end
do
  function MX.pastePreview(mx, my)
    if cfg.paste3D == false then if MX.pasteActors then MX.pasteClear() end return end
    if not MX.pasteActors then MX.pasteSpawn() end
    local spots = MX.pasteSpots(mx, my)
    if not spots or not MX.pasteActors then return end
    local z = MX.buildZ()
    local key = string.format("%.0f|%.0f|%d", spots[1].x, spots[1].y, MX.pasteYaw)
    if key ~= MX.pasteAt then
      MX.pasteAt = key
      for _, g in ipairs(MX.pasteActors) do
        local sp = spots[g.e]
        if sp then
          local p = g.part
          local ox, oy = rot2(p.rx, p.ry, sp.yaw)
          pcall(function() g.a:K2_TeleportTo({ X = sp.x + ox, Y = sp.y + oy, Z = z + p.rz }, { Pitch = p.p, Yaw = p.y + sp.yaw, Roll = p.r }) end)
        end
      end
    end
    -- red: the ones that don't fit, or all of them without the money
    local f = MX.pasteCheck(spots)
    if f.look ~= MX.pasteRed then
      MX.pasteRed = f.look
      local mid = MX.redMat()
      for _, g in ipairs(MX.pasteActors) do
        local red = not f.afford or not f.ok[g.e]
        if red ~= (g.red == true) then
          g.red = red
          for i = 0, g.part.n - 1 do
            local m = red and mid or g.part.mats[i]
            if m then pcall(function() g.c:SetMaterial(i, m) end) end
          end
        end
      end
    end
  end
  MX.everyFrame("paste preview", function()
    if MX.pasteActors and MX.tool ~= "paste" then MX.pasteClear() end
  end)
end

-- safety ------------------------------------------------------
-- look the machine up again before every action (upgrades and moves replace the actor)
function MX.refresh(it)
  if type(it) ~= "table" or not it.key then return true end
  local a = MX.live(it.key)
  if not a then
    if MX.bb then MX.bb("refresh: gone", it.key) end
    toast("That machine just changed. Click it again.", 2)
    map.needScan = true
    if MX.pie and MX.pie.key == it.key then MX.closePie() end
    return false
  end
  it.a = a
  return true
end
do
  for _, n in ipairs({ "startMove", "sell", "duplicate", "rotate", "moveTo", "dozeClick", "openPie" }) do
    local f = MX[n]
    if f then MX[n] = function(it, ...) if not MX.refresh(it) then return false end return f(it, ...) end end
  end
end

-- crash recorder ----------------------------------------------
-- how our own things look in the crash recorder (the recorder itself is in rzrlog.lua)
function MX.desc(v)
  if type(v) == "table" then
    if v.key then return (v.name and (tostring(v.name) .. "#") or (v.kind and (v.kind .. "#") or "#")) .. tostring(v.key) end
    if v.item and v.item.name then return "placing " .. v.item.name end
  elseif type(v) == "userdata" then local ok, k = pcall(okey, v); return "obj@" .. tostring(ok and k or "?") end
end
function MX.bbState()
  local function k(x) return x and (x.key or "?") or "-" end
  return string.format("map=%s mode=%s tool=%s dozer=%s placing=%s moving=%s pie=%s sel=%s items=%s undo=%d searching=%s overlay=%s clip=%s",
    tostring(map.open), tostring(MX.mode), tostring(MX.tool), tostring(MX.dozer),
    MX.placing and MX.placing.item and MX.placing.item.name or "-", MX.moving and k(MX.moving.it) or "-", k(MX.pie), k(map.sel),
    tostring(map.items and #map.items or 0), #(MX.undo or {}), tostring(MX.searching), tostring(cfg.mapOverlay), MX.clip and #MX.clip.list or 0)
end
function MX.bbFlush()
  MX.RL.recorder(cfg.blackBox ~= false)
  MX.RL.flush()
end

-- record calls into the game from the mod's own functions
local WATCH = { "teleport", "tint", "outline", "startMove", "moveTo", "placeMove", "cancelMove", "placeAt", "startPlace", "cancelPlace",
  "confirmPlace", "sell", "openPie", "closePie", "copy", "pasteSpawn", "pasteClear", "pasteHere", "dozeClick", "dozeGroupGo",
  "forget", "capture", "nextProblem", "findGo", "duplicate", "rotate", "doUndo", "doRedo", "gameSnap", "ghostColor",
  "setBuildTool", "suppressGame", "live", "compsOf", "refresh", "upgrade", "indexComps", "dozerOff" }
local NOISY = { teleport = 0.25, gameSnap = 0.25, ghostColor = 0.25, live = 0.5, compsOf = 0.5, suppressGame = 2, outline = 0.1 }
for _, n in ipairs(WATCH) do
  local f = MX[n]
  if type(f) == "function" then
    local last = 0
    MX[n] = function(...)
      local gap = NOISY[n]
      if not gap or os.clock() - last > gap then last = os.clock(); MX.bb(n, ...) end
      return f(...)
    end
  end
end

MX.bb("loaded", VERSION)
-- playing or not: with a save loaded we have a body in the world, in the main menu we don't. Without this, closing the
-- game from the main menu looked like a crash
function MX.inGame(yes) MX.playing = yes == true; MX.noBody = 0; pcall(MX.RL.in_game, MX.playing) end
function MX.watchMenu()
  if not MX.playing then return end
  local now = os.clock()
  if now - (MX.menuAt or 0) < 1 then return end
  MX.menuAt = now
  if not valid(MX.myPC) then MX.myPC = localController() end
  local pawn = valid(MX.myPC) and safe(function() return MX.myPC.Pawn end)
  if valid(pawn) then MX.noBody = 0; return end
  MX.noBody = (MX.noBody or 0) + 1
  if MX.noBody >= 2 then log("back in the main menu", "world"); MX.inGame(false) end
end
-- a short message: the ModKit's toast where it runs us, the map's status tag while the map is open, else the log
function MX.notify(text)
  if KIT and type(KIT.toast) == "function" and pcall(KIT.toast, text, "info") then return end
  if map and map.open and MX.status then
    pcall(MX.status, text, false)
    later(3000, function() if MX.statusText == text then pcall(MX.status, nil) end end)
    return
  end
  log(text)
end
-- what we know right now, for the bug report
function MX.reportNow()
  local t = {}
  for k, v in pairs(cfg) do if type(v) ~= "table" then t[#t + 1] = k .. "=" .. tostring(v) end end
  table.sort(t)
  local c = MX.check
  return MX.bbState() .. "\nstarted from " .. (KIT and "DCTMods (DCT ModKit)" or "ue4ss\\Mods") .. ", keys " .. tostring(MX.KEYCHOICES[cfg.keyMap or 1])
    .. " and " .. tostring(MX.KEYCHOICES[cfg.keyBuild or 3]) .. "\ngame check: " .. (c and string.format("%d functions missing, %d changed, %d fields missing",
      #(c.miss or {}), #(c.changed or {}), #(c.fieldMiss or {})) or "not done yet") .. "\nsettings: " .. table.concat(t, " ")
end
function MX.bugReport()
  if MX.RL.missing then return MX.notify("Bug report: rzrlog.lua is missing, reinstall Build Mode+") end
  MX.bbFlush()
  MX.RL.bug_report()
end
-- hands off for a few seconds after we change something
function MX.busy(sec) MX.busyUntil = math.max(MX.busyUntil or 0, os.clock() + (sec or 3)); MX.bb("busy", sec or 3) end
for _, n in ipairs({ "moveTo", "placeAt", "sell", "pasteHere", "doUndo", "doRedo", "duplicate", "rotate", "dozeGroupGo" }) do
  local f = MX[n]
  if type(f) == "function" then MX[n] = function(...) MX.busy(3); local r = { f(...) }; MX.busy(3); return table.unpack(r) end end
end
-- scan-time readings
-- MX.healthNow / MX.ovNow read the game (slow). they run once per scan (every 2s) in MX.scanExtras
-- and the results are cached on each item. drawing only uses MX.health / MX.ov below, which read that cache
-- coolant links for the overlay: each liquid rack to what feeds it, each coolant machine to its input
function MX.coolLinks(items)
  local byKey, out = {}, {}
  for _, it in ipairs(items) do if it.key then byKey[it.key] = it end end
  local cs = MX.coolSettings()
  local function link(from, src)
    if #out >= 160 or src == nil or not valid(src) then return end
    local to = byKey[okey(src)]
    if to and to ~= from then out[#out + 1] = { from, to } end
  end
  for _, it in ipairs(items) do
    if it.kind == "rack" then
      local tier = safe(function() return it.a.RackTier end)
      if type(tier) == "number" and tier >= cs.liquidFrom then link(it, safe(function() return it.a.CoolingSource end)) end
    elseif it.kind ~= "other" and MX.isCoolant(it.a) then
      link(it, safe(function() return it.a.InputSource end))
      local ins = safe(function() local c = it.a.Inputs; if valid(c) then return c end end)
      if ins then safe(function() ins.States:ForEach(function(_, e) link(it, safe(function() return e:get().Source end)) end) end) end
    end
  end
  return out
end
MX.everyFrame("coolant links", function()
  local want = map.open and (cfg.mapOverlay or 0) == 4 and MX.links or nil
  local n = 0
  if want then
    local col = alpha(S.accent, 0.55)
    for _, l in ipairs(want) do
      local a, b = l[1], l[2]
      if a.x and b.x and MX.onFloor(a.z) and MX.onFloor(b.z) then
        local ax, ay = project({ X = a.x, Y = a.y, Z = a.z or 0 })
        local bx, by = project({ X = b.x, Y = b.y, Z = b.z or 0 })
        if ax and bx then n = n + 1; MX.lineW("cl" .. n, ax, ay, bx, by, col) end
      end
    end
  end
  for i = n + 1, MX.linksShown or 0 do MX.lineW("cl" .. i) end
  MX.linksShown = n
end)
function MX.scanExtras(items)
  MX.links = (cfg.mapOverlay or 0) == 4 and MX.coolLinks(items) or nil
  local ovOn = (cfg.mapOverlay or 0) > 0
  for _, it in ipairs(items) do
    local ok, h, why = pcall(MX.healthNow, it)
    it._h, it._why = ok and h or "ok", ok and why or ""
    it.name = it.name or (pcall(itemName, it) and itemName(it)) or nil
    if ovOn then it._ov = nil; local ok2, o = pcall(MX.ovNow, it); it._ovs = ok2 and o or nil else it._ovs = nil end
  end
end
function MX.health(it)
  if not it then return "ok", "" end
  return it._h or "ok", it._why or ""
end
function MX.ov(it)
  if not it or (cfg.mapOverlay or 0) == 0 then return nil end
  return it._ovs
end
-- outline/tint are no-ops now. poking machine meshes caused most of the crashes
MX.outline = function() end
MX.tint = function() end


-- key settings ------------------------------------------------
MX.OWN_KEYS = { W = "moving the camera", A = "moving the camera", S = "moving the camera", D = "moving the camera",
  Q = "turning", E = "turning", R = "turning while placing", F = "zooming", T = "tilting the camera",
  Z = "undo (Ctrl+Z)", Y = "redo (Ctrl+Y)", V = "the Select tool", X = "the Bulldozer" }
local function nice(n)
  n = tostring(n or ""):gsub("^IA_", ""):gsub("^InputAction_", ""):gsub("_", " ")
  n = n:gsub("(%l)(%u)", "%1 %2")
  return n
end
-- the game's own keyboard mappings, read once from its input setup
function MX.gameKeys()
  if MX.gk then return MX.gk end
  local out = {}
  local pc = localController()
  local ctx = pc and safe(function() return pc.KeyboardContext end)
  if ctx ~= nil and valid(ctx) then
    for _, field in ipairs({ "Mappings", "DefaultKeyMappings" }) do
      local arr = safe(function() local v = ctx[field]; if field == "DefaultKeyMappings" then v = v.Mappings end; return v end)
      if arr ~= nil then
        eachStruct(arr, function(m)
          local k = safe(function() return m.Key.KeyName:ToString() end)
          local act = safe(function() return m.Action:GetFName():ToString() end)
          if k and k ~= "None" then out[k] = out[k] or nice(act or "an action") end
        end)
      end
    end
  end
  if pc then
    for _, f in ipairs({ "CompanyMenuKey", "PauseKey", "BuildKey", "OverlayKey", "FlashlightKey", "CopyRackKey", "ChainInfoKey" }) do
      local k = safe(function() return pc[f].KeyName:ToString() end)
      if k and k ~= "None" and not out[k] then out[k] = nice((f:gsub("Key$", ""))) end
    end
  end
  local n = 0; for _ in pairs(out) do n = n + 1 end
  log("game keys read: " .. n, "keys")
  if n > 0 then MX.gk = out end
  return out
end
function MX.keyClash(name)
  if not name then return nil end
  local g = MX.gameKeys()[name]
  if g then return "also the game's " .. g .. " key" end
  local m = MX.modKeys()[name]
  if m then return "also " .. m end
  return nil
end
function MX.capturePress(name)
  local key, other = MX.keyCap, MX.captureOther
  if not key then return end
  if MX.OWN_KEYS[name] then toast(name .. " is used by Build Mode+ for " .. MX.OWN_KEYS[name] .. ". Pick another key.", 2); return end
  local idx
  for i, n in ipairs(MX.KEYCHOICES) do if n == name then idx = i end end
  if not idx then return end
  if other and cfg[other] == idx then toast(name .. " is already your " .. (other == "keyMap" and "map" or "build") .. " key", 2); return end
  cfg[key] = idx
  MX.keyCap = nil
  saveConfig()
  local clash = MX.keyClash(name)
  if clash then toast((key == "keyMap" and "Map" or "Build") .. " key set to " .. name .. ". Heads up: it's " .. clash .. ", so both will react.", 3)
  else toast((key == "keyMap" and "Map" or "Build") .. " key set to " .. name, 1, 0, 0, "Check") end
  map.rebuildTop = true
end

-- other mods ---------------------------------------------------
-- installed through ModRack / the DCT ModKit (DCTMods\<id>) or by hand (ue4ss\Mods\<folder>)
function MX.modOn(id, folder)
  MX.modsSeen = MX.modsSeen or {}
  if MX.modsSeen[id] ~= nil then return MX.modsSeen[id] end
  local on = false
  if fileThere("ue4ss/Mods/DCTModKit/Scripts/main.lua") and fileThere(ROOT .. "DCTMods/" .. id .. "/mod.json") then
    on = true
    local f = io.open(ROOT .. "DCTMods/load_order.txt", "r")
    if f then
      for line in f:lines() do if line:gsub("%s", "") == "-" .. id then on = false end end
      f:close()
    end
  end
  if not on and folder and fileThere("ue4ss/Mods/" .. folder .. "/enabled.txt") then on = true end
  MX.modsSeen[id] = on
  return on
end
-- plain keys other mods listen to. a few let players pick the key: that's read from their config.json
MX.OTHER_KEYS = {
  { id = "MultiMove", label = "MultiMove", keys = { { "Q", "select" }, { "G", "group move" } } },
  { id = "DCT_NetSec", label = "Network Security", keys = { { "T", "terminal" } } },
  { id = "FloorTiles", label = "Floor Tiles", keys = { { "T", "lift a tile", "key" } } },
  { id = "PosterMod", label = "Poster", keys = { { "V", "image", "key" }, { "F", "shape", "shape_key" } } },
  { id = "TheOffice", label = "The Office", keys = { { "E", "use" } } },
  { id = "SlaDiagnose", label = "SLA Diagnose", keys = { { "F6", "report", "report_key" } } },
  { id = "FastFeet", label = "FastFeet", keys = { { "F8", "on/off", "toggle_key" } } },
  { id = "AutoCounter", label = "AutoCounter", keys = { { "F9", "on/off", "toggle_key" } } },
}
function MX.modKeys()
  if MX.modKeyList then return MX.modKeyList end
  local out = {}
  for _, m in ipairs(MX.OTHER_KEYS) do
    if MX.modOn(m.id) then
      local conf = ""
      local f = io.open(ROOT .. "DCTMods/" .. m.id .. "/config.json", "r")
      if f then conf = f:read("a") or ""; f:close() end
      for _, k in ipairs(m.keys) do
        local key = k[1]
        if k[3] then key = (conf:match('"' .. k[3] .. '"%s*:%s*"([%w_]+)"') or key):upper() end
        out[key] = m.label .. "'s " .. k[2] .. " key"
      end
    end
  end
  MX.modKeyList = out
  return out
end
do
  local found = {}
  for _, id in ipairs({ "DCT_SecondFloor", "AreaExtension", "TheOffice", "MultiMove", "RackRenamer", "PosterMod", "CeilingShelf",
    "DCT_NetSec", "DCT_Chat", "DCT_TVAndBotStation", "BetterTransformers", "GlasfaserSchrank", "BuildLimit", "OfficeCat", "FloorTiles" }) do
    if MX.modOn(id, id) then found[#found + 1] = id end
  end
  log((KIT and "running from DCTMods (DCT ModKit " .. tostring(KIT.version) .. ")" or "running from ue4ss\\Mods")
    .. (#found > 0 and ("; other mods: " .. table.concat(found, ", ")) or ""), "mods")
end
-- for other modders: is our map open? UE4SS shared variable "BuildModePlus_MapOpen" (true / false),
-- and with the DCT ModKit: DCT.import("BuildModePlus").map_open()
function MX.announce(open)
  pcall(function() ModRef:SetSharedVariable("BuildModePlus_MapOpen", open and true or false) end)
end
MX.announce(false)
if KIT and type(KIT.export) == "function" then
  pcall(KIT.export, { version = VERSION, map_open = function() return map.open == true end })
end

-- second floor support ----------------------------------------
-- https://github.com/TheBeepBoop/DCT-Second-Floor
MX.SF_HEIGHT = 425
function MX.sfPlace()
  local now = os.clock()
  if MX.sfAt and now - MX.sfAt < 3 then return MX.sfP end
  MX.sfAt = now
  local floor
  for _, path in ipairs({ ROOT .. "DCTMods/DCT_SecondFloor.floor.txt", "ue4ss/Mods/DCT_SecondFloor.floor.txt",
    "ue4ss/Mods/DCT_SecondFloor/DCT_SecondFloor.floor.txt" }) do
    local f = io.open(path, "r")
    if f then
      local line = f:read("l") or ""; f:close()
      if line:find("floor ", 1, true) == 1 then
        local F = {}
        for k, v in line:gmatch("(%w+)=(%S+)") do F[k] = v end
        if tonumber(F.z) then floor = { x = tonumber(F.x), y = tonumber(F.y), z = tonumber(F.z), mode = F.mode } end
      end
    end
    if floor then break end
  end
  if (floor ~= nil) ~= (MX.sfP ~= nil) then
    log("second floor: " .. (floor and ("found at z " .. floor.z) or "none"), "floors")
    map.rebuildTop = true -- show or drop the Ground / Upper switch
  end
  MX.sfP = floor
  if not floor then MX.floor = 1 end
  return floor
end
-- which floor a height belongs to
function MX.floorOf(z)
  local p = MX.sfPlace(); if not p or not z then return 1 end
  return z >= p.z + MX.SF_HEIGHT - 60 and 2 or 1
end
function MX.onFloor(z) if not MX.sfPlace() then return true end return MX.floorOf(z) == (MX.floor or 1) end
function MX.floorFilter(items)
  if not MX.sfPlace() then return items end
  local out = {}
  for _, it in ipairs(items) do if MX.floorOf(it.z) == (MX.floor or 1) then out[#out + 1] = it end end
  return out
end
-- the build height: what stands on the ground floor, plus the floor's height when upstairs
do
  function MX.floorBuildZ(p)
    if not (MX.gz and os.clock() - MX.gz.at < 10) then
      local counts, best, bestN = {}, nil, 0
      for _, q in ipairs(MX.placedList()) do
        local z = safe(function() return q.a:K2_GetActorLocation().Z end)
        if type(z) == "number" and z < p.z + MX.SF_HEIGHT - 60 then
          local k = math.floor(z + 0.5); counts[k] = (counts[k] or 0) + 1
          if counts[k] > bestN then best, bestN = k, counts[k] end
        end
      end
      MX.gz = { z = best or p.z, at = os.clock() }
    end
    return MX.gz.z + ((MX.floor == 2) and MX.SF_HEIGHT or 0)
  end
end
-- looking at the ground floor hides the upper floor and everything on it, like a cutaway
function MX.cutaway(on)
  local hidden = MX.cutHidden or {}
  if not on then
    -- keep the actor itself: the build lists skip hidden actors, so looking it up by key finds nothing.
    -- MX.alive asks the engine, which also says no for an actor that got sold or destroyed meanwhile
    for _, e in ipairs(hidden) do
      local a = e.a
      if not MX.alive(a) then a = e.key and MX.live(e.key) or nil end
      if a ~= nil and MX.alive(a) then pcall(function() a:SetActorHiddenInGame(false) end) end
    end
    MX.cutHidden = nil
    return
  end
  if MX.cutHidden then MX.cutaway(false) end
  local p = MX.sfPlace(); if not p then return end
  MX.placedAt = nil -- the cached list was made while those were hidden, so it leaves them out
  local list = MX.upstairs(p)
  local done = {}
  for _, e in ipairs(list) do
    if e.vis then
      pcall(function() e.a:SetActorHiddenInGame(true) end)
      done[#done + 1] = e
    end
  end
  list = done
  MX.cutHidden = list
  log("second floor: hid " .. #list .. " things for the ground-floor view", "floors")
end
-- the upper floor itself (Second Floor's tagged points) and everything standing on it.
-- shown = how many of those are visible right now
function MX.upstairs(p)
  local list, shown = {}, 0
  local function add(a, key)
    local vis = safe(function() return a.bHidden end) ~= true
    list[#list + 1] = { a = a, key = key, vis = vis }
    if vis then shown = shown + 1 end
  end
  for _, t in ipairs(safe(function() return FindAllOf("TargetPoint") end) or {}) do
    if valid(t) and (safe(function() return t:ActorHasTag(FName("DCTModFloor")) end) == true
        or safe(function() return t:ActorHasTag(FName("DCTModShield")) end) == true) then add(t) end
  end
  local top = p.z + MX.SF_HEIGHT - 60
  local seen = {}
  for _, q in ipairs(MX.placedList()) do
    local z = safe(function() return q.a:K2_GetActorLocation().Z end)
    if type(z) == "number" and z >= top then local k = okey(q.a); seen[k] = true; add(q.a, k) end
  end
  for _, cls in ipairs({ "DCTServerRack", "DCTUtilityActor" }) do
    for _, o in ipairs(allOf(cls)) do
      local k = okey(o)
      if not seen[k] then
        local z = safe(function() return o:K2_GetActorLocation().Z end)
        if type(z) == "number" and z >= top then seen[k] = true; add(o, k) end
      end
    end
  end
  return list, shown
end
-- Second Floor can load, or build its floor again, after the map is already open. on the ground floor,
-- check now and then that nothing from upstairs has popped back into view
MX.everyFrame("upper floor watch", function()
  if not map.open or (MX.floor or 1) ~= 1 then return end
  local now = os.clock()
  if MX.sfWatchAt and now - MX.sfWatchAt < 1.5 then return end
  MX.sfWatchAt = now
  local p = MX.sfPlace(); if not p then return end
  local _, shown = MX.upstairs(p)
  if shown > 0 then
    log("second floor: " .. shown .. " upstairs things showed up in the ground view, hiding them", "floors")
    pcall(MX.cutaway, true)
  end
end)
function MX.setFloor(n)
  if not MX.sfPlace() then MX.floor = 1; return end
  if n == MX.floor then return end
  MX.floor = n
  MX.cancelPlace(); MX.cancelMove(); MX.closePie(); MX.busy(1.5)
  map.floorZ = (map.groundZ or map.floorZ) + (n == 2 and MX.SF_HEIGHT or 0)
  map.cam.tz = map.floorZ
  MX.gz = nil; MX.obs = nil; MX.placedAt = nil
  pcall(MX.cutaway, n == 1)
  map.sel = nil; map.needScan = true; map.rebuildTop = true; map.layoutDirty = true
  toast(n == 2 and "Upper floor" or "Ground floor", 1)
end
-- when the map opens, start on the floor you're standing on
function MX.sfOpen(pz)
  MX.floor = 1
  local p = MX.sfPlace(); if not p then return end
  if pz and pz >= p.z + MX.SF_HEIGHT - 60 then
    MX.floor = 2
    map.groundZ = (map.floorZ or 0) - MX.SF_HEIGHT
  end
  later(400, function() if map.open then pcall(MX.cutaway, MX.floor == 1) end end)
end
-- Page Up / Page Down switch floors
bind({ Key.PAGE_UP }, function() if map.open and mode() ~= "type" then MX.setFloor(2) end end)
bind({ Key.PAGE_DOWN }, function() if map.open and mode() ~= "type" then MX.setFloor(1) end end)

-- red boxes over whatever the bulldozer is about to remove (just drawn on top, nothing touches the machine)
function MX.markDoomed()
  local list = {}
  if MX.dozeGroup then for _, it in ipairs(MX.dozeGroup) do list[#list + 1] = it end
  elseif MX.dozeArm then list[1] = MX.dozeArm end
  MX.doomShown = MX.doomShown or 0
  for i = #list + 1, MX.doomShown do MX.rectW("doom" .. i, nil) end
  MX.doomShown = #list
  for i, it in ipairs(list) do
    local def = MX.defByKey and MX.defByKey[it.key]
    local fp = def and MX.footprint(def) or { ext = { X = 60, Y = 60 } }
    local e = math.max(fp.ext.X or 60, fp.ext.Y or 60)
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
      for _, zz in ipairs({ 0, 200 }) do
        local sx, sy = project({ X = it.x + c[1] * e, Y = it.y + c[2] * e, Z = it.z + zz })
        if sx then x0, y0, x1, y1 = math.min(x0, sx), math.min(y0, sy), math.max(x1, sx), math.max(y1, sy) end
      end
    end
    if x0 < math.huge then MX.rectW("doom" .. i, { x0, y0, x1 - x0, y1 - y0 }, alpha(S.bad, 0.28)) else MX.rectW("doom" .. i, nil) end
  end
end
MX.everyFrame("bulldozer marks", MX.markDoomed)
-- keep the name tag on a machine while moving it
MX.everyFrame("moving", function() if MX.moving then map.layoutDirty = true end end)
-- first-run tips, shown once
do
  local function keyName(i, fallback) return (MX.KEYCHOICES and MX.KEYCHOICES[tonumber(i) or 0]) or fallback end
  local function tips()
    local mk, bk = keyName(cfg.keyMap, "M"), keyName(cfg.keyBuild, "B")
    return {
      { 0.9, "Welcome to Build Mode+. Click any machine for its actions. " .. bk .. " builds, " .. mk .. " views." },
      { 5.0, "Select copies a group, Paste places copies, Bulldozer sells (Shift+click skips the check)." },
      { 9.0, "Your keys, camera and HUD options are in Settings. Esc or " .. mk .. " closes the map." },
    }
  end
  MX.everyFrame("tips", function()
    if not MX.tipsAt then return end
    local dt = os.clock() - MX.tipsAt
    local list = tips()
    MX.tipsDone = MX.tipsDone or 0
    local nxt = list[MX.tipsDone + 1]
    if nxt and dt >= nxt[1] then
      MX.tipsDone = MX.tipsDone + 1
      toast(nxt[2], 6)
      MX.bb("tip", MX.tipsDone)
      if MX.tipsDone >= #list then
        MX.tipsAt, MX.tipsDone = nil, nil
        cfg.tipsShown = true
        pcall(saveConfig)
      end
    end
  end)
end
-- UE4SS doesn't fire the plain Z/Y binds while Ctrl is down, so bind the combos too
do
  local function on(key, mods, redo)
    bindCombo(key, mods, function() if mode() == "map" then MX.undoKey(redo) end end)
  end
  if ModifierKey then
    on(Key.Z, { "CONTROL" }, false)
    on(Key.Z, { "CONTROL", "SHIFT" }, true)
    on(Key.Y, { "CONTROL" }, true)
  end
end
-- hall counts: the bar gets drawn before the first scan is done, redraw when they change
do
  MX.everyFrame("hall counts", function()
    if MX.mode ~= "view" then MX.hallSig = nil; return end
    local now = os.clock()
    if MX.hallAt and now - MX.hallAt < 0.5 then return end
    MX.hallAt = now
    local nr, nok, nwarn, nbad, nm = 0, 0, 0, 0, 0
    for _, it in ipairs(map.items or {}) do
      if it.kind ~= "other" then nm = nm + 1 end
      if it.kind == "rack" then
        nr = nr + 1
        local h = MX.health(it)
        if h == "ok" then nok = nok + 1 elseif h == "warn" then nwarn = nwarn + 1 elseif h == "bad" then nbad = nbad + 1 end
      end
    end
    local sig = nr .. "/" .. nok .. "/" .. nwarn .. "/" .. nbad .. "/" .. nm
    if sig ~= MX.hallSig then
      if MX.hallSig ~= nil or nm > 0 then map.rebuildTop = true end
      MX.hallSig = sig
    end
  end)
end

-- tooltips: what a bar button does, after a short hover
function MX.showTip(c)
  if MX.tipW then pcall(function() MX.tipW:RemoveFromParent() end); MX.tipW = nil end
  MX.tipFor = c
  if not c or not map.ui then return end
  local size = K.t.smallT
  local h = K.t.keyH + 10
  local w = K.width(c.tip, size) + 22
  local r = c.rect
  local x = clamp(r[1] + r[3] / 2 - w / 2, 6, map.vw / map.scale - w - 6)
  local y = r[2] - h - 8
  if y < 6 then y = r[2] + r[4] + 8 end
  local box = make(map.ui.tree, "CanvasPanel")
  pcall(function() box:SetVisibility(3) end)
  local slot = map.ui.canvas:AddChildToCanvas(box)
  pcall(function() slot:SetAutoSize(false); slot:SetSize({ X = w + 16, Y = h + 16 }); slot:SetPosition({ X = x - 4, Y = y - 4 }) end)
  local sub = { tree = map.ui.tree, canvas = box }
  K.shadow(sub, 4, 4, w, h, 6, nil, 0.7)
  local look = K.panelLook(K.CARD)
  K.box(sub, alpha(look.fill, math.max(look.fill.A or 1, 0.97)), look.outline, 1, 6, 4, 4, w, h)
  K.text(sub, c.tip, { size = size, weight = "Medium", color = S.text, x = 15, y = 4, w = w, h = h })
  MX.tipW = box
  K.enter({ box }, "tip", 0.09, { dy = 3, op = 0 })
end
MX.everyFrame("tooltip", function()
  local c = K.hoverCtl
  local want = (c and c.tip and not c.hidden and os.clock() - (K.hoverAt or 0) > 0.45) and c or nil
  if want ~= MX.tipFor then MX.showTip(want) end
end)

-- tool shortcuts: V select, X bulldozer, Ctrl+C copy what's under the cursor, Ctrl+V paste
function MX.toolKey(t)
  if mode() ~= "map" or MX.keyCap then return end
  if MX.mode ~= "build" then MX.mode = "build"; map.rebuildTop = true end
  MX.setBuildTool(t)
end
function MX.copyKey()
  if mode() ~= "map" then return end
  local it = MX.pie or map.sel or map.hover
  if not it then toast("Point at a machine to copy it, or use Select (V) for a group", 6); return end
  MX.closePie()
  MX.copy({ it })
end
function MX.pasteKey()
  if mode() ~= "map" then return end
  if not MX.clip then toast("Nothing copied yet: Ctrl+C on a machine, or Select (V)", 6); return end
  if MX.mode ~= "build" then MX.mode = "build" end
  if MX.tool ~= "paste" then MX.setBuildTool("paste") end
end
MX.SHORTCUTS = { V = "select", X = "doze" }
if ModifierKey then
  bindCombo(Key.C, { "CONTROL" }, MX.copyKey)
  bindCombo(Key.V, { "CONTROL" }, MX.pasteKey)
  -- the bug report works in the game and on the map
  if Key.F5 then
    bindCombo(Key.F5, { "CONTROL", "SHIFT" }, function() MX.guard("report", MX.bugReport) end)
    keyEntry(Key.F5).always = true
  end
end

-- camera: keys zoom toward the cursor too, and a soft pull keeps you near the hall
function MX.keyZoom(f)
  local mx, my = MX.mx, MX.my
  if mx and not MX.uiHit(mx, my) then MX.zoomAt(f, mx, my) else map.cam.dist = clamp(map.cam.dist * f, MIN_DIST, MAX_DIST) end
end
function MX.hallBounds()
  local items = map.items or {}
  if MX.hb and MX.hb.n == #items and MX.hb.scan == map.scanAt then return MX.hb end
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, it in ipairs(items) do
    if it.x then x0, x1 = math.min(x0, it.x), math.max(x1, it.x); y0, y1 = math.min(y0, it.y), math.max(y1, it.y) end
  end
  local pawn = safe(function() return localController().Pawn end)
  local loc = valid(pawn) and safe(function() return vec(pawn:K2_GetActorLocation()) end)
  if loc then x0, x1 = math.min(x0, loc.X), math.max(x1, loc.X); y0, y1 = math.min(y0, loc.Y), math.max(y1, loc.Y) end
  MX.hb = { n = #items, scan = map.scanAt, ok = x0 < math.huge, x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
  return MX.hb
end
MX.everyFrame("camera bounds", function(mx, my)
  MX.mx, MX.my = mx, my
  local now = os.clock()
  local dt = math.min(0.1, now - (MX.boundsAt or now)); MX.boundsAt = now
  if MX.l or MX.m then return end -- never fight a drag
  local b = MX.hallBounds()
  if not b.ok then return end
  local m = 1500 + map.cam.dist * 0.5
  local k = 1 - math.exp(-dt * 4)
  local tx = clamp(map.cam.tx, b.x0 - m, b.x1 + m)
  local ty = clamp(map.cam.ty, b.y0 - m, b.y1 + m)
  if tx ~= map.cam.tx then map.cam.tx = map.cam.tx + (tx - map.cam.tx) * k end
  if ty ~= map.cam.ty then map.cam.ty = map.cam.ty + (ty - map.cam.ty) * k end
end)

-- after a game update: say so in game, once, instead of only in the log
function MX.gameVersion()
  return safe(function() return StaticFindObject("/Script/EngineSettings.Default__GeneralProjectSettings").ProjectVersion:ToString() end)
end
function MX.updateNotice()
  local c = MX.check
  if not c or MX.noticeShown then return end
  MX.noticeShown = true
  local ver = MX.gameVersion()
  local last = nil
  local f = io.open(OUT .. "game_version.txt", "r")
  if f then last = f:read("l"); f:close() end
  if ver and ver ~= "" then MX.file("game_version.txt", "w", ver .. "\n") end
  local broken = #c.miss + #c.fieldMiss
  if broken > 0 then
    toast(TITLE .. ": the game changed and " .. broken .. (broken == 1 and " thing this mod needs is gone."
        or " things this mod needs are gone.") .. " Some tools may not work until the mod is updated.", 3)
  elseif #c.changed > 0 then
    toast(TITLE .. ": the game updated. Everything checked out, but if something acts up, look for a mod update.", 6)
  elseif last and ver and last ~= ver then
    toast(TITLE .. ": checked the new game version (" .. ver .. "), everything works.", 1)
  end
  log("update notice: version " .. tostring(ver) .. " (last " .. tostring(last) .. "), broken " .. broken .. ", changed " .. #c.changed, "check")
end
