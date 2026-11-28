---------------------
---- KEYBINDINGS ----
---------------------

-- The binds themselves live in ~/.config/lucid/keybinds.json, which Lucid
-- Settings -> Keybinds edits and the SUPER+/ sheet reads. This module only
-- reads that list and hands every entry to hl.bind, so a change there is one
-- `hyprctl reload` away and nothing here needs editing to add a bind.
--
-- An entry:
--   { "id": "terminal", "keys": "F9", "desc": "Terminal",
--     "category": "Apps", "type": "exec", "cmd": "kitty",
--     "opts": { "locked": true }, "enabled": false }
--
--   type "exec" runs cmd through the shell. type "lua" evaluates "lua" as an
--   expression giving a dispatcher (hl.dsp.window.close()) or a function run
--   on every press; `fn` (utils/functions.lua), `specials` (modules/specials.lua),
--   when present, and `seq(...)` are in scope. "each": "workspace" repeats the entry for workspaces 1-10,
--   filling in {n} (1..10) and {key} (1..9, 0) wherever they appear.
--
-- A missing or unreadable file binds a small emergency set instead, so a typo
-- never leaves the session without a terminal or a way back into Settings.
-- What happened on the last load goes to $XDG_RUNTIME_DIR/lucid-keybinds-status.json,
-- which the settings page shows. Anything in hypr-user.lua still binds on top.

local HOME        = os.getenv("HOME") or ""
local BINDS_FILE  = HOME .. "/.config/lucid/keybinds.json"
local STATUS_FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/lucid-keybinds-status.json"

-- the JSON reader lives in modules/json.lua; if it cannot load, nothing parses
-- and the emergency set below binds instead
local json_ok, json = pcall(require, "modules.json")

---- binding ----

local fn_ok, fn = pcall(require, "utils.functions")
if not fn_ok then fn = {} end

-- several dispatchers on one key, in order
local function seq(...)
    local list = { ... }
    return function()
        for _, d in ipairs(list) do hl.dispatch(d) end
    end
end

-- special workspaces (Settings > Workspaces); entries call specials.toggle("music") etc.
local specials_ok, specials = pcall(require, "modules.specials")
if not specials_ok then specials = nil end

local lua_env = setmetatable({ fn = fn, seq = seq, specials = specials }, { __index = _G })

-- an expression first (the common case); a chunk with its own return after
local function compile(code, label)
    local chunk = load("return " .. code, "=" .. label, "t", lua_env)
    if not chunk then
        local err
        chunk, err = load(code, "=" .. label, "t", lua_env)
        if not chunk then error(err, 0) end
    end
    local ok, action = pcall(chunk)
    if not ok then error(action, 0) end
    if action == nil then error("the Lua gave nothing back; it must be a dispatcher or a function", 0) end
    return action
end

local function fill(s, n, key)
    if type(s) ~= "string" or n == nil then return s end
    return (string.gsub(string.gsub(s, "{n}", tostring(n)), "{key}", tostring(key)))
end

-- a Lucid sheet holding the keyboard (exclusive layer) sits over the focused
-- window, so the close bind meant the sheet: close it, never the window behind
local SHEETS = {
    lucidkeybinds = "keybinds", lucidwhatsnew = "whatsnew", ["lucid-session"] = "session",
    ["lucid-switcher"] = "switcher", lucidpolkit = "polkit",
}
-- the lock screen's style editor covers the whole screen but takes the keyboard
-- on demand (an exclusive layer would deny LucidShot the pointer over it), so it
-- counts whenever it is up. its dismiss asks first when there are changes to drop
local COVERS = { ["lucid-lockstyle"] = "lockstyle dismiss" }
local function close_over_sheet(close)
    return function()
        for _, l in ipairs(hl.get_layers()) do
            if l.mapped and COVERS[l.namespace] then
                hl.dispatch(hl.dsp.exec_cmd("qs ipc call " .. COVERS[l.namespace]))
                return
            end
        end
        for _, l in ipairs(hl.get_layers()) do
            if l.mapped and l.keyboard_interactivity == 1 then
                local target = SHEETS[l.namespace]
                if target then hl.dispatch(hl.dsp.exec_cmd("qs ipc call " .. target .. " close")) end
                return
            end
        end
        if type(close) == "function" then close() else hl.dispatch(close) end
    end
end

local function bind_one(entry, n, key)
    local keys = n and fill(entry.keys, n, key) or entry.keys
    if not keys or keys == "" then return end

    local action
    if entry.type == "lua" then
        local src = n and fill(entry.lua or "", n, key) or (entry.lua or "")
        action = compile(src, entry.id or keys)
    else
        local cmd = n and fill(entry.cmd, n, key) or entry.cmd
        if not cmd or cmd == "" then return end
        action = hl.dsp.exec_cmd(cmd)
    end

    if entry.id == "close" then action = close_over_sheet(action) end
    local opts = entry.opts or {}
    local desc = n and fill(entry.desc, n, key) or entry.desc
    if desc and desc ~= "" and opts.description == nil then
        opts.description = desc
    end

    hl.bind(keys, action, opts)
end

local status = { file = BINDS_FILE, source = "file", error = "", total = 0, applied = 0, failed = {}, time = os.time() }

local function apply(entry)
    if type(entry) ~= "table" or entry.enabled == false then return end
    if entry.each == "workspace" then
        for i = 1, 10 do
            status.total = status.total + 1
            local ok, err = pcall(bind_one, entry, i, "code:" .. (9 + i))
            if ok then
                status.applied = status.applied + 1
            else
                status.failed[#status.failed + 1] = { id = entry.id or "", keys = entry.keys or "", error = tostring(err) }
            end
        end
    else
        status.total = status.total + 1
        local ok, err = pcall(bind_one, entry, nil, nil)
        if ok then
            status.applied = status.applied + 1
        else
            status.failed[#status.failed + 1] = { id = entry.id or "", keys = entry.keys or "", error = tostring(err) }
        end
    end
end


local status = { file = BINDS_FILE, source = "file", error = "", total = 0, applied = 0, failed = {}, time = os.time() }

local function apply(entry)
    if type(entry) ~= "table" or entry.enabled == false then return end
    local runs = { {} }
    if entry.each == "workspace" then
        runs = {}
        for i = 1, 10 do runs[i] = { i, "code:" .. (9 + i) } end
    end
    for _, r in ipairs(runs) do
        status.total = status.total + 1
        local ok, err = pcall(bind_one, entry, r[1], r[2])
        if ok then
            status.applied = status.applied + 1
        else
            status.failed[#status.failed + 1] = {
                id = tostring(entry.id or ""),
                keys = tostring(fill(entry.keys, r[1], r[2]) or ""),
                error = tostring(err),
            }
        end
    end
end


local CACHE_FILE  = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/lucid-keybinds-cache.lua"
local SYNC_SCRIPT = HOME .. "/.config/hypr/scripts/sync-keybinds.py"

local function read_list()
    local f = io.open(CACHE_FILE, "r")
    if f then
        f:close()
    else
        os.execute(string.format("python3 %q %q %q", SYNC_SCRIPT, BINDS_FILE, CACHE_FILE))
    end
    local ok, binds = pcall(dofile, CACHE_FILE)
    if not ok or type(binds) ~= "table" then
        return nil, "failed to load cached keybinds (" .. tostring(binds) .. ")"
    end
    return binds
end



-- enough to get around, reach Settings and fix the file
local EMERGENCY = {
    { id = "terminal", keys = "F9", type = "exec", cmd = "kitty" },
    { id = "close", keys = "SUPER + C", type = "lua", lua = "hl.dsp.window.close()" },
    { id = "settings", keys = "SUPER + S", type = "exec", cmd = "qs ipc call settings keybinds" },
    { id = "launcher", keys = "SUPER + Super_L", type = "exec", cmd = "qs ipc call launcher toggle", opts = { release = true } },
    { id = "reload", keys = "SUPER + R", type = "exec", cmd = "hyprctl reload" },
    { id = "exit", keys = "SUPER + M", type = "lua", lua = "hl.dsp.exit()" },
    { id = "ws-focus", keys = "SUPER + {key}", each = "workspace", type = "lua", lua = "hl.dsp.focus({ workspace = {n} })" },
    { id = "ws-move", keys = "SUPER + SHIFT + {key}", each = "workspace", type = "lua", lua = "hl.dsp.window.move({ workspace = {n} })" },
}

local list, load_err = read_list()
if list then
    for _, entry in ipairs(list) do apply(entry) end
    if status.applied == 0 then
        load_err = "keybinds.json bound nothing"
    end
end

if load_err then
    status.source = "emergency"
    status.error = load_err
    for _, entry in ipairs(EMERGENCY) do apply(entry) end
    pcall(hl.notification.create, {
        text = "Lucid keybinds: " .. load_err .. ". Emergency binds are active - SUPER+S opens Settings.",
        timeout = 12000,
    })
end

-- Settings switches into this while it records a key, so the combo reaches the
-- window instead of firing whatever it is bound to. It holds one bind: the way
-- out, in case the shell dies mid-recording.
pcall(hl.define_submap, "lucid_capture", function()
    hl.bind("SUPER + Escape", hl.dsp.submap("reset"))
end)

local sf = json_ok and io.open(STATUS_FILE, "w")
if sf then
    sf:write(json.encode(status))
    sf:close()
end
