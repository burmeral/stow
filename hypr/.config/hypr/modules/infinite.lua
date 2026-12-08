-- ~/.config/hypr/modules/infinite.lua

-- Infinite desktop for Hyprland (0.56+ Lua) 

-- Ported from DarkShadowShell's rice-infinite.lua (MIT), which is itself based on
-- sarodscommits' hyprland-infinitie-desktop-v2 (MIT).


-- While it is ON (toggle: SUPER + F):
--   CTRL + wheel / CTRL + two-finger scroll   zoom out / in around the pointer
--   CTRL + ALT + = / -  and  CTRL + ALT + 0    zoom in / out / back to 100 %
--   SUPER + wheel (+SHIFT for sideways)        pan the canvas
--   hold SUPER + ALT, move mouse OR finger     the canvas follows the pointer, live
--   3-finger swipe on the touchpad             pan the canvas (works ON and OFF)
--   SUPER + CTRL + arrows                      glide to the next window that way
--   Always (on or off): hold SUPER + ALT and 3-finger swipe move the floating windows of the workspace.

local RI = {}

local RUN = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr-infinite"
pcall(os.execute, "mkdir -p '" .. RUN .. "'")
local STATE  = RUN .. "/state"
local LAYOUT = RUN .. "/layout"
local VIEW   = RUN .. "/view"      -- for the Quickshell grid / shortcuts overlay (see cfg.publish_view)
-- pins survive a reboot, so they live in the state dir, not the runtime dir
local STATEDIR = (os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")) .. "/hypr-infinite"
pcall(os.execute, "mkdir -p '" .. STATEDIR .. "'")
local PINS = STATEDIR .. "/pins"
local HOMES = STATEDIR .. "/homes"

local CAN_POLL = type(hl.is_key_down) == "function" and type(hl.timer) == "function"
local CAN_WARP = CAN_POLL and type(hl.dsp) == "table" and type(hl.dsp.cursor) == "table"
    and type(hl.dsp.cursor.move) == "function"

-- ---------------------------------------------------------------- options
RI.cfg = {
    step = 0.12,            -- zoom per notch (x1.12)
    min = 0.2,              -- farthest out
    max = 1.0,              -- 1.0 = never bigger than real size
    pan = 180,              -- pixels per wheel notch / arrow press
    speed = 1.0,            -- how far the canvas moves per pixel of pointer movement while SUPER+ALT is held
    invert = false,         -- flip the direction of the SUPER+ALT pointer pan
    screens_all = false,    -- false: every workspace is its own canvas (own zoom + position; needed for pins and
                            -- workspace shortcuts). true: the old shared canvas across every screen
    gesture_fingers = 3,    -- touchpad swipe that pans (set 0 to disable)
    gesture_gain = 3,       -- touchpad pan speed (your old value was 3)
    gesture_sign = 1,       -- -1 flips touchpad pan direction
    edge_push = 0,          -- EXPERIMENTAL: px per tick the canvas moves while SUPER + dragging a window at the screen edge. 0 = off, try 12
    wheel_workspaces = false, -- while OFF, SUPER + wheel switches workspace (shell default). You already have SUPER+1..0
    publish_view = false,   -- write the canvas view to RUN/view for a Quickshell grid overlay
    grid = 0,               -- fallback grid step in canvas px, used only if Quickshell has not published one (0 = none)
    nudge = 20,             -- px per press for RI.nudge (keyboard move of a floating window)
    focus_warp = true,      -- RI.focus_dir also moves the pointer onto the window it focuses
    autostart = true,       -- turn Infinite Desktop on by itself once per login (a reload, or your own off, is respected)
    home_reset_zoom = false,-- going home also goes back to 100 % zoom (false: keep the zoom you have)
    -- After a pan (or zoom) the view settles by up to half a grid cell so the dots always sit at the same places
    -- on the screen. That keeps the grid looking the same on every workspace instead of drifting by odd pixels.
    snap_pan = true,        -- settle after a pan
    snap_zoom = true,       -- settle after a zoom
    grid_anchor = "center",-- where the dots line up: "topleft" (a dot in the screen's corner) or "center"
    -- Hyprland's windowsMove animation is turned off while panning live and put back after.
    -- Set this to the SAME values as your windowsMove animation: { speed = 4.79, spring = "snappy" }
    -- or { speed = 3, bezier = "quick" }
    anim = { speed = 4.79, spring = "snappy" },
}

RI.keys = {
    key_toggle = "SUPER + F",
    mod_hold = "SUPER + ALT",        -- hold + move pointer = pan; + arrows = pan; + 0 = back to 100 %
    mod_go = "SUPER + CTRL",         -- + arrows = go to next window
    mod_zoom = "CTRL",               -- + wheel
    zoom_in = "CTRL + ALT + equal",  -- keyboard zoom while on (false = bind it yourself)
    zoom_out = "CTRL + ALT + minus",
}
-- key_toggle / zoom_in / zoom_out: set to false to skip them here and bind RI.toggle / RI.zoom yourself

-- ---------------------------------------------------------------- state
RI.on = false
RI.ws = nil
RI.z, RI.ox, RI.oy = 1.0, 0, 0
RI.world = {}      -- address -> { x, y, w, h } on the canvas (screen = offset + canvas * zoom)
RI.tiled = {}      -- address -> true: it was tiled before, tile it again when turned off
RI.layouts = {}    -- workspace key -> remembered canvas
RI.frames = {}     -- workspace id -> { z, ox, oy }: the view of every workspace you are not on right now
RI.pins = {}       -- workspace id -> { cx, cy, z }: the "home" view (canvas point in the middle, and zoom)
RI.back = nil      -- the view you left when you jumped to a pin or home
RI.homes = {}      -- workspace id -> { cx, cy }: HOME, the fixed point (canvas px, always a dot) everything is measured from
RI.last, RI.prev = nil, nil

local liveMove = false
local poll = { last = nil, held = false, ax = 0, ay = 0, idle = 0 }
local TICK_IDLE, TICK_FAST = 16, 4
local TIMER = nil
local bind_keys, unbind_keys
local lattice_fix   -- defined with the grid code below: dx, dy -> dx, dy that lands the view on the dot lattice
local home_of       -- defined with the grid code below: workspace id -> { cx, cy } (its home, canvas px)
local KEYS = {}
local toggle_key = nil
local started = false

-- ---------------------------------------------------------------- helpers
local function run(d)
    if d then pcall(hl.dispatch, d) end
end

local function shared()
    return RI.cfg.screens_all ~= false
end

local function sel(w)
    local a = tostring(w.address or "")
    if a:sub(1, 2) ~= "0x" then a = "0x" .. a end
    return "address:" .. a
end

-- a kill or a full disk mid-write must not leave a truncated file
local function write_atomic(path, text)
    local f = io.open(path .. ".tmp", "w")
    if not f then return end
    f:write(text)
    f:close()
    os.rename(path .. ".tmp", path)
end

local function active_ws()
    local ok, ws = pcall(hl.get_active_workspace)
    return ok and ws and ws.id or nil
end

local function publish(held)
    if not RI.cfg.publish_view then return end
    -- ws = the workspace this view belongs to (Quickshell draws that workspace's shortcuts with it)
    local ws = RI.on and RI.ws or active_ws() or 0
    local hx, hy = 0, 0
    if home_of then
        local h = home_of(ws)
        if h then hx, hy = h.cx, h.cy end
    end
    -- live = windows are following the pointer directly (their animation is off): the overlay must follow just as
    -- directly. Otherwise windows glide on Hyprland's spring and the overlay glides on the same kind of spring.
    write_atomic(VIEW, string.format("on=%d\nhold=%d\nlive=%d\nws=%s\nhome=%.2f,%.2f\nz=%.5f\nox=%.2f\noy=%.2f\ngrid=%d\n",
        RI.on and 1 or 0, held and 1 or 0, (held or liveMove) and 1 or 0, tostring(ws), hx, hy, RI.z, RI.ox, RI.oy,
        tonumber(RI.cfg.grid) or 0))
end

local function save()
    local s = string.format("on=%d\nws=%s\nz=%.5f\nox=%.2f\noy=%.2f\nsig=%s\n", RI.on and 1 or 0,
        shared() and "all" or tostring(RI.ws or ""), RI.z, RI.ox, RI.oy,
        os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "")
    for a in pairs(RI.tiled) do s = s .. "tiled=" .. a .. "\n" end
    for ws, f in pairs(RI.frames) do s = s .. string.format("frame=%s,%.5f,%.2f,%.2f\n", tostring(ws), f.z, f.ox, f.oy) end
    write_atomic(STATE, s)
    publish(false)
end

-- app pop-ups that are not windows of the canvas (Steam toasts and the like) stay where the app put them
local OVERLAY_TITLE = { "^notificationtoasts_" }
local function overlay(w)
    local t = tostring(w and w.title or "")
    for _, pat in ipairs(OVERLAY_TITLE) do
        if t:match(pat) then return true end
    end
    return false
end

local function each_window(fn)
    local ok, list = pcall(hl.get_windows)
    if ok and type(list) == "table" then for _, w in ipairs(list) do fn(w) end end
end

-- the workspace a monitor is showing. Hyprland 0.56+ hands a monitor as an object that may not carry its active
-- workspace as a field (it is not in the documented attributes), so ask Hyprland for it: hl.get_active_workspace(monitor)
local function monitor_ws(m, cache)
    local key = m.name or tostring(m)
    local hit = cache and cache[key]
    if hit ~= nil then return hit or nil end
    local id
    local aw = m.active_workspace or m.activeWorkspace
    if aw and aw.id ~= nil then
        id = aw.id
    else
        local ok, ws = pcall(hl.get_active_workspace, m)
        if ok and ws and ws.id ~= nil then id = ws.id end
    end
    if cache then cache[key] = id or false end
    return id
end

-- is this window on the workspace its monitor is showing?
local function shown(w, wsid, cache)
    local m = w.monitor
    if not m then return true end
    local id = monitor_ws(m, cache)
    if id == nil then return true end
    return tonumber(id) == tonumber(wsid)
end

local function wins()
    local out = {}
    local ok, list = pcall(hl.get_windows)
    if not ok or type(list) ~= "table" then return out end
    local all = shared()
    local cache = {}
    for _, w in pairs(list) do
        local wsid = w.workspace and w.workspace.id
        if wsid ~= nil and ((all and shown(w, wsid, cache)) or (not all and wsid == RI.ws)) and w.mapped ~= false and not w.hidden
            and (tonumber(w.fullscreen) or 0) == 0 and not w.pinned and not overlay(w) and w.at and w.size then
            out[#out + 1] = w
        end
    end
    return out
end

-- where a window is on the canvas. Its place always comes from where it is on the screen now, so a window you
-- moved yourself never jumps back; its size is kept
local function canvas(w)
    local s = RI.world[w.address]
    local x, y = (w.at.x - RI.ox) / RI.z, (w.at.y - RI.oy) / RI.z
    if not s then
        s = { x = x, y = y, w = w.size.x / RI.z, h = w.size.y / RI.z, fz = RI.z, fox = RI.ox, foy = RI.oy }
        RI.world[w.address] = s
    elseif s.fz and (s.fz ~= RI.z or s.fox ~= RI.ox or s.foy ~= RI.oy) then
        -- it was placed under another zoom/offset (its workspace was not shown while the canvas moved, so it
        -- stayed put): it joins the canvas as it is on the screen now, instead of jumping to a stale place
        s.x, s.y, s.w, s.h = x, y, w.size.x / RI.z, w.size.y / RI.z
        s.tx, s.ty, s.tw, s.th, s.fz, s.fox, s.foy = nil, nil, nil, nil, nil, nil, nil
    elseif not (s.tx and math.abs(w.at.x - s.tx) <= 2 and math.abs(w.at.y - s.ty) <= 2) then
        s.x, s.y = x, y     -- (where we put it ourselves: keep the exact value, no rounding creeping in)
    end
    -- same for the size: if it is not what we last asked for, someone resized it (you, or an app limit)
    if s.tw and (math.abs(w.size.x - s.tw) > 2 or math.abs(w.size.y - s.th) > 2) then
        s.w, s.h = w.size.x / RI.z, w.size.y / RI.z
    end
    return s
end

local function place(w, s, resize)
    s.fz, s.fox, s.foy = RI.z, RI.ox, RI.oy
    s.tx, s.ty = math.floor(RI.ox + s.x * RI.z + 0.5), math.floor(RI.oy + s.y * RI.z + 0.5)
    if resize then
        s.tw, s.th = math.max(60, math.floor(s.w * RI.z + 0.5)), math.max(40, math.floor(s.h * RI.z + 0.5))
        run(hl.dsp.window.resize({ x = s.tw, y = s.th, window = sel(w) }))
    end
    run(hl.dsp.window.move({ x = s.tx, y = s.ty, window = sel(w) }))
end

-- the usable part of a monitor in screen pixels (logical, without the bar)
local function screen_box(m)
    if not (m and m.width) then return nil end
    local sc = tonumber(m.scale) or 1
    if sc <= 0 then sc = 1 end
    local W, H = (tonumber(m.width) or 1920) / sc, (tonumber(m.height) or 1080) / sc
    local r = m.reserved or {}
    local l = (tonumber(m.x) or 0) + (tonumber(r.left) or 0)
    local t = (tonumber(m.y) or 0) + (tonumber(r.top) or 0)
    local rr = (tonumber(m.x) or 0) + W - (tonumber(r.right) or 0)
    local bb = (tonumber(m.y) or 0) + H - (tonumber(r.bottom) or 0)
    return l, t, rr, bb
end

-- a place that would land outside its screen is brought back on it (turning off). `used` packs several
-- off-screen windows side by side instead of piling them on one corner.
local function visible_place(w, s, used)
    local m = w.monitor
    if not (m and m.width) then m = hl.get_active_monitor() end
    local l, t, rr, bb = screen_box(m)
    if not l then return s end
    local sw, sh = (tonumber(s.w) or 400) * RI.z, (tonumber(s.h) or 300) * RI.z
    local x, y = RI.ox + s.x * RI.z, RI.oy + s.y * RI.z
    local pad = 24
    local nx, ny = x, y
    if sw > rr - l - 2 * pad then nx = l + (rr - l - sw) / 2
    else nx = math.max(l + pad, math.min(rr - pad - sw, x)) end
    if sh > bb - t - 2 * pad then ny = t + (bb - t - sh) / 2
    else ny = math.max(t + pad, math.min(bb - pad - sh, y)) end
    if used then
        -- (per monitor AND per workspace: windows on different workspaces are never on top of each other)
        local key = string.format("%d,%d,%s", tonumber(m.x) or 0, tonumber(m.y) or 0, tostring(w.workspace and w.workspace.id))
        local arr = used[key]
        if not arr then arr = {}; used[key] = arr end
        local gap = 8
        local function hits(ax, ay)
            for _, r in ipairs(arr) do
                if ax < r[1] + r[3] + gap and r[1] < ax + sw + gap and ay < r[2] + r[4] + gap and r[2] < ay + sh + gap then return true end
            end
            return false
        end
        local tries = 0
        while hits(nx, ny) and tries < 400 do
            tries = tries + 1
            nx = nx - (sw + gap)
            if nx < l + pad then
                nx = rr - pad - sw
                ny = ny + (sh + gap)
                if ny > bb - pad - sh then ny = t + pad end
            end
        end
        arr[#arr + 1] = { nx, ny, sw, sh }
    end
    if math.abs(nx - x) > 0.5 or math.abs(ny - y) > 0.5 then
        s.x, s.y = (nx - RI.ox) / RI.z, (ny - RI.oy) / RI.z
        s.tx, s.ty = nil, nil
    end
    return s
end

local function here()
    return RI.on and (shared() or active_ws() == RI.ws)
end

-- ---------------------------------------------------------------- zoom
function RI.zoom_to(nz, cx, cy)
    if not here() then return end
    local list = wins()
    for _, w in ipairs(list) do canvas(w) end
    nz = math.max(RI.cfg.min, math.min(RI.cfg.max, nz))
    if math.abs(nz - RI.z) < 0.0005 then return end
    if not cx then
        local c = hl.get_cursor_pos()
        cx, cy = c.x, c.y
    end
    -- the point under the pointer stays under the pointer
    local wx, wy = (cx - RI.ox) / RI.z, (cy - RI.oy) / RI.z
    RI.z = nz
    RI.ox, RI.oy = cx - wx * nz, cy - wy * nz
    if RI.cfg.snap_zoom and lattice_fix then
        local ax, ay = lattice_fix(0, 0)
        RI.ox, RI.oy = RI.ox + ax, RI.oy + ay
    end
    for _, w in ipairs(list) do place(w, RI.world[w.address], true) end
    save()
end

-- dir > 0: closer (bigger), dir < 0: farther away (smaller)
function RI.zoom(dir)
    local f = 1 + RI.cfg.step
    RI.zoom_to(dir > 0 and RI.z * f or RI.z / f)
end

-- ---------------------------------------------------------------- pan
-- while the canvas is dragged live, Hyprland's own windowsMove animation would chase each 4-16 ms target and lag
-- behind it. It is turned off for the pan and put back afterwards
local function live_anim(on)
    local a = RI.cfg.anim or {}
    local t = { leaf = "windowsMove", enabled = not on, speed = a.speed or 3 }
    if a.spring then t.spring = a.spring else t.bezier = a.bezier or "quick" end
    pcall(hl.animation, t)
end

function RI.pan(dx, dy, live)
    if not here() then return end
    if not live and RI.cfg.snap_pan and lattice_fix then dx, dy = lattice_fix(dx, dy) end
    local list = wins()
    for _, w in ipairs(list) do canvas(w) end
    RI.ox, RI.oy = RI.ox + dx, RI.oy + dy
    for _, w in ipairs(list) do place(w, RI.world[w.address], false) end
    if live then publish(true) else save() end
end

function RI.save()
    local wasLive = liveMove
    if liveMove then liveMove = false; live_anim(false) end
    save()
    -- the pan has stopped: settle onto the lattice (the animation is back on, so this glides)
    if wasLive and RI.cfg.snap_pan and lattice_fix then
        local dx, dy = lattice_fix(0, 0)
        if math.abs(dx) + math.abs(dy) >= 0.5 then RI.pan(dx, dy) end
    end
end

-- the floating windows of the workspace you are on (for panning while Infinite Desktop is off)
local function floats_here()
    local out, ws = {}, active_ws()
    local ok, list = pcall(hl.get_windows)
    if not ok or type(list) ~= "table" or ws == nil then return out end
    for _, w in pairs(list) do
        if w.floating and w.workspace and w.workspace.id == ws and w.mapped ~= false and not w.hidden
            and (tonumber(w.fullscreen) or 0) == 0 and not w.pinned and not overlay(w) and w.at then
            out[#out + 1] = w
        end
    end
    return out
end

local function nudge(list, dx, dy, skip)
    for _, w in ipairs(list) do
        if w.address ~= skip then
            run(hl.dsp.window.move({ x = math.floor(w.at.x + dx), y = math.floor(w.at.y + dy), window = sel(w) }))
        end
    end
end

-- live pan used by the pointer timer and the touchpad swipe: the canvas, or with it off the floating windows here
function RI.slide(dx, dy)
    poll.idle = 0
    if not liveMove then liveMove = true; live_anim(true) end
    if here() then
        RI.pan(dx, dy, true)
    else
        nudge(floats_here(), dx, dy)
    end
end

-- ---------------------------------------------------------------- the pointer without the input group
local MODS = {
    SUPER = "SUPER", WIN = "SUPER", LOGO = "SUPER", META = "SUPER", MOD4 = "SUPER",
    ALT = "ALT", MOD1 = "ALT", CTRL = "CTRL", CONTROL = "CTRL", SHIFT = "SHIFT",
}
local SYMS = {
    SUPER = { "Super_L", "Super_R" }, ALT = { "Alt_L", "Alt_R" },
    CTRL = { "Control_L", "Control_R" }, SHIFT = { "Shift_L", "Shift_R" },
}
local HOLD, HOLD_SET = nil, {}

local function hold_parse()
    HOLD, HOLD_SET = nil, {}
    if not CAN_POLL then return end
    local out, seen = {}, {}
    for part in (RI.keys.mod_hold or ""):gmatch("[^+]+") do
        local name = MODS[part:gsub("%s", ""):upper()]
        if not name then return end
        HOLD_SET[name] = true
        if not seen[name] then seen[name] = true; out[#out + 1] = SYMS[name] end
    end
    if #out > 0 then HOLD = out end
end

local function key_down(name)
    for _, s in ipairs(SYMS[name]) do
        local ok, down = pcall(hl.is_key_down, s)
        if ok and down then return true end
    end
    return false
end

-- exactly the hold keys (SHIFT may come along)
local function hold_down()
    if not HOLD then return false end
    for _, list in ipairs(HOLD) do
        local any = false
        for _, s in ipairs(list) do
            local ok, down = pcall(hl.is_key_down, s)
            if ok and down then any = true; break end
        end
        if not any then return false end
    end
    for _, name in ipairs({ "SUPER", "ALT", "CTRL" }) do
        if not HOLD_SET[name] and key_down(name) then return false end
    end
    return true
end

-- the pointer stops at the edge of the screen. 24 px inside it is put back, so the canvas goes on
local BAND = 24
local function warp_target(p, dx, dy)
    if not CAN_WARP then return nil end
    local ok, m = pcall(hl.get_monitor_at, p.x, p.y)
    if not ok or not (m and m.width) then return nil end
    local sc = tonumber(m.scale) or 1
    if sc <= 0 then sc = 1 end
    local l, t = tonumber(m.x) or 0, tonumber(m.y) or 0
    local w, h = tonumber(m.width) or 1920, tonumber(m.height) or 1080
    if (tonumber(m.transform) or 0) % 2 == 1 then w, h = h, w end
    local r, b = l + w / sc, t + h / sc
    local x, y = p.x, p.y
    if dx > 0 and x > r - BAND and r - BAND > l then x = r - BAND
    elseif dx < 0 and x < l + BAND and l + BAND < r then x = l + BAND end
    if dy > 0 and y > b - BAND and b - BAND > t then y = b - BAND
    elseif dy < 0 and y < t + BAND and t + BAND < b then y = t + BAND end
    if x ~= p.x or y ~= p.y then return x, y end
    return nil
end

local function tick_rate(ms)
    if TIMER then pcall(TIMER.set_timeout, TIMER, ms) end
end

local function cursor_pos()
    local ok, p = pcall(hl.get_cursor_pos)
    if ok and type(p) == "table" and p.x and p.y then return { x = p.x, y = p.y } end
    return nil
end

-- EXPERIMENTAL edge push: SUPER held, cursor inside the floating active window and at the screen edge: the
-- canvas moves away so the dragged window can keep going. (The old python read raw mouse input for this.)
local function edge_tick()
    local sp = tonumber(RI.cfg.edge_push) or 0
    if sp <= 0 or not CAN_POLL then return end
    if not key_down("SUPER") or key_down("ALT") or key_down("CTRL") then return end
    local a = hl.get_active_window()
    if not (a and a.floating and a.at and a.size) then return end
    local c = cursor_pos()
    if not c then return end
    if c.x < a.at.x or c.x > a.at.x + a.size.x or c.y < a.at.y or c.y > a.at.y + a.size.y then return end
    local ok, m = pcall(hl.get_monitor_at, c.x, c.y)
    if not ok or not (m and m.width) then return end
    local sc = tonumber(m.scale) or 1
    if sc <= 0 then sc = 1 end
    local l, t = tonumber(m.x) or 0, tonumber(m.y) or 0
    local r, b = l + (tonumber(m.width) or 1920) / sc, t + (tonumber(m.height) or 1080) / sc
    local dx, dy = 0, 0
    if c.x >= r - 3 then dx = sp elseif c.x <= l + 2 then dx = -sp end
    if c.y >= b - 3 then dy = sp elseif c.y <= t + 2 then dy = -sp end
    if dx == 0 and dy == 0 then return end
    poll.idle = 0
    if not liveMove then liveMove = true; live_anim(true) end
    RI.edge_push(dx, dy)
end

local function tick()
    local down = hold_down()
    if down ~= poll.held then
        poll.held = down
        poll.last, poll.ax, poll.ay = nil, 0, 0
        if down then poll.last = cursor_pos() end
        tick_rate(down and TICK_FAST or TICK_IDLE)
        publish(down)
        if not down then pcall(RI.save) end     -- the place is written down once, at the end
        return
    end
    if not poll.held then
        -- autostart: wait for Hyprland to say it has started (or ~5 s, in case it already had), then switch on once
        if RI.autostart_wait then
            RI.autostart_ticks = (RI.autostart_ticks or 0) + 1
            if (RI.autostart_due or RI.autostart_ticks > 300) and active_ws() ~= nil then
                RI.autostart_wait, RI.autostart_due = false, false
                pcall(RI.set, true)
            end
        end
        -- a touchpad swipe or edge push is over once it has been quiet for ~0.3 s: put the animation back, save
        if liveMove then
            poll.idle = poll.idle + 1
            if poll.idle > 20 then poll.idle = 0; pcall(RI.save) end
        end
        edge_tick()
        return
    end

    local p = cursor_pos()
    if not p then return end
    if not poll.last then poll.last = p; return end
    local dx, dy = p.x - poll.last.x, p.y - poll.last.y
    poll.last = p
    local sp = math.max(0.1, math.min(5.0, tonumber(RI.cfg.speed) or 1.0))
    poll.ax, poll.ay = poll.ax + dx * sp, poll.ay + dy * sp
    local wx, wy = warp_target(p, dx, dy)
    if wx then
        run(hl.dsp.cursor.move({ x = wx, y = wy }))
        poll.last = { x = wx, y = wy }      -- the jump itself is not movement
    end

    local sign = RI.cfg.invert and -1 or 1
    local ix = poll.ax >= 0 and math.floor(poll.ax) or math.ceil(poll.ax)
    local iy = poll.ay >= 0 and math.floor(poll.ay) or math.ceil(poll.ay)
    poll.ax, poll.ay = poll.ax - ix, poll.ay - iy
    local cx = math.max(-160, math.min(160, ix))
    local cy = math.max(-160, math.min(160, iy))
    poll.ax, poll.ay = poll.ax + (ix - cx), poll.ay + (iy - cy)
    if cx ~= 0 or cy ~= 0 then RI.slide(cx * sign, cy * sign) end
end

-- ---------------------------------------------------------------- go to a window / new windows
local function middle()
    local c = hl.get_cursor_pos()
    local m = c and hl.get_monitor_at(c.x, c.y) or hl.get_active_monitor()
    if not m then return 960, 540, 1920, 1080 end
    local sc = (tonumber(m.scale) or 1)
    if sc <= 0 then sc = 1 end
    local W, H = (m.width or 1920) / sc, (m.height or 1080) / sc
    local r = m.reserved or {}
    local l, t, rr, b = tonumber(r.left) or 0, tonumber(r.top) or 0, tonumber(r.right) or 0, tonumber(r.bottom) or 0
    return (m.x or 0) + l + (W - l - rr) / 2, (m.y or 0) + t + (H - t - b) / 2, W - l - rr, H - t - b
end

-- on every screen: move the canvas only as far as the new window needs to be in sight of its own screen
local function reveal(s, m)
    if not (s and m) then return end
    local sc = tonumber(m.scale) or 1
    if sc <= 0 then sc = 1 end
    local W, H = (m.width or 1920) / sc, (m.height or 1080) / sc
    local r = m.reserved or {}
    local l, t = (m.x or 0) + (tonumber(r.left) or 0), (m.y or 0) + (tonumber(r.top) or 0)
    local rr, b = (m.x or 0) + W - (tonumber(r.right) or 0), (m.y or 0) + H - (tonumber(r.bottom) or 0)
    local x, y = RI.ox + s.x * RI.z, RI.oy + s.y * RI.z
    local x2, y2 = x + s.w * RI.z, y + s.h * RI.z
    local dx = 0
    if x < l then dx = l - x elseif x2 > rr then dx = rr - x2 end
    local dy = 0
    if y < t then dy = t - y elseif y2 > b then dy = b - y2 end
    if dx ~= 0 or dy ~= 0 then RI.pan(math.floor(dx + 0.5), math.floor(dy + 0.5)) end
end

-- glide the canvas so that this canvas point is in the middle of the screen
local function center_on(cx, cy, list)
    local mx, my = middle()
    local nox, noy = mx - cx * RI.z, my - cy * RI.z
    if math.abs(nox - RI.ox) + math.abs(noy - RI.oy) < 1 then return end
    RI.ox, RI.oy = nox, noy
    for _, w in ipairs(list) do
        local s = RI.world[w.address]
        if s then place(w, s, false) end
    end
end

local function focus(w)
    run(hl.dsp.focus({ window = sel(w) }))
end

local function overlaps(a, list, skip)
    for addr, b in pairs(list) do
        if addr ~= skip and a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then return true end
    end
    return false
end

-- a free place on the canvas next to the window you were in (right, then below, then left, then above)
local function room(from, w, h)
    local gap = 40
    if not from then
        local mx, my = middle()
        return (mx - RI.ox) / RI.z - w / 2, (my - RI.oy) / RI.z - h / 2
    end
    local tries = {
        function(k) return from.x + from.w + gap + k * (w + gap), from.y end,
        function(k) return from.x, from.y + from.h + gap + k * (h + gap) end,
        function(k) return from.x - w - gap - k * (w + gap), from.y end,
        function(k) return from.x, from.y - h - gap - k * (h + gap) end,
    }
    for k = 0, 12 do
        for _, f in ipairs(tries) do
            local x, y = f(k)
            if not overlaps({ x = x, y = y, w = w, h = h }, RI.world, nil) then return x, y end
        end
    end
    return from.x + from.w + gap, from.y
end

-- the nearest window in a direction, brought to the middle
function RI.go(dir)
    if not here() then return end
    local list = wins()
    local a = hl.get_active_window()
    local cx, cy
    if a and a.at and a.size and a.workspace and (shared() or a.workspace.id == RI.ws) then
        cx, cy = a.at.x + a.size.x / 2, a.at.y + a.size.y / 2
    else
        cx, cy = middle()
    end
    local best, bestd
    for _, w in ipairs(list) do
        if not (a and w.address == a.address) then
            local dx, dy = w.at.x + w.size.x / 2 - cx, w.at.y + w.size.y / 2 - cy
            local along, across
            if dir == "right" then along, across = dx, dy
            elseif dir == "left" then along, across = -dx, dy
            elseif dir == "down" then along, across = dy, dx
            else along, across = -dy, dx end
            if along > 1 then
                local d = along + 2 * math.abs(across)
                if not bestd or d < bestd then best, bestd = w, d end
            end
        end
    end
    if not best then return end
    local mx, my = middle()
    RI.pan(math.floor(mx - (best.at.x + best.size.x / 2) + 0.5), math.floor(my - (best.at.y + best.size.y / 2) + 0.5))
    focus(best)
end

-- bring the active window to the middle of the screen (the old "navigate_windows.py center")
function RI.center_window()
    if not here() then return end
    local a = hl.get_active_window()
    if not (a and a.at and a.size) then return end
    local mx, my = middle()
    RI.pan(math.floor(mx - (a.at.x + a.size.x / 2) + 0.5), math.floor(my - (a.at.y + a.size.y / 2) + 0.5))
end

RI.home = RI.center_window   -- the old name, kept so a bind that still says RI.home() keeps working (home is a point now: RI.home_go)

-- Focus the nearest window in a direction WITHOUT panning: only windows of this workspace that are on the screen
-- right now. The pointer follows onto it (focus_warp), because with follow_mouse the focus would otherwise go
-- back to the window under the pointer the moment you touch the mouse.
function RI.focus_dir(dir)
    local ws = active_ws()
    if ws == nil then return false end
    local a = hl.get_active_window()
    local cx, cy
    if a and a.at and a.size and a.workspace and a.workspace.id == ws then
        cx, cy = a.at.x + a.size.x / 2, a.at.y + a.size.y / 2
    else
        cx, cy = middle()
    end
    local ok, list = pcall(hl.get_windows)
    if not ok or type(list) ~= "table" then return false end
    local best, bestd
    for _, w in pairs(list) do
        if w.workspace and w.workspace.id == ws and w.mapped ~= false and not w.hidden and w.at and w.size
            and not overlay(w) and not (a and w.address == a.address) then
            local l, t, rr, bb = screen_box(w.monitor or hl.get_active_monitor())
            local seen = (not l) or (w.at.x < rr and w.at.x + w.size.x > l and w.at.y < bb and w.at.y + w.size.y > t)
            if seen then
                local dx, dy = w.at.x + w.size.x / 2 - cx, w.at.y + w.size.y / 2 - cy
                local along, across
                if dir == "right" then along, across = dx, dy
                elseif dir == "left" then along, across = -dx, dy
                elseif dir == "down" then along, across = dy, dx
                else along, across = -dy, dx end
                if along > 1 then
                    local d = along + 2 * math.abs(across)
                    if not bestd or d < bestd then best, bestd = w, d end
                end
            end
        end
    end
    if not best then return false end
    focus(best)
    if RI.cfg.focus_warp and CAN_WARP then
        run(hl.dsp.cursor.move({ x = math.floor(best.at.x + best.size.x / 2), y = math.floor(best.at.y + best.size.y / 2) }))
    end
    return true
end

-- a window that opened on the canvas: float it, give it its own room next to the last one, glide there
function RI.opened(w)
    if not RI.on then return end
    if not (w and w.workspace and (shared() or w.workspace.id == RI.ws)) then return end
    if overlay(w) then return end
    -- a window rule already floated and placed it (kitty drop under the cursor, pip, ...): leave it where the
    -- rule put it. It joins the canvas the next time the canvas moves (canvas() reads its place from the screen).
    if w.floating then return end
    if not w.floating then
        RI.tiled[w.address] = true      -- it tiles again when Infinite Desktop is turned off
        run(hl.dsp.window.float({ action = "set", window = sel(w) }))
    end
    local list = wins()
    local lastAddr = (RI.last ~= w.address) and RI.last or RI.prev
    local from = lastAddr and RI.world[lastAddr]
    for _, o in ipairs(list) do
        if o.address ~= w.address then canvas(o) end
    end
    if lastAddr and not RI.world[lastAddr] then from = nil end
    if shared() and from and w.monitor then
        local lw
        for _, o in ipairs(list) do if o.address == lastAddr then lw = o end end
        local lm = lw and lw.monitor
        if not (lm and lm.name and lm.name == w.monitor.name) then from = nil end
    end
    local _, _, W, H = middle()
    local nw = from and from.w or (W * 0.6) / RI.z
    local nh = from and from.h or (H * 0.7) / RI.z
    local x, y = room(from, nw, nh)
    RI.world[w.address] = { x = x, y = y, w = nw, h = nh }
    local fresh = wins()
    for _, o in ipairs(fresh) do
        if o.address == w.address then place(o, RI.world[o.address], true) end
    end
    if shared() and w.monitor then
        reveal(RI.world[w.address], w.monitor)
    else
        center_on(x + nw / 2, y + nh / 2, fresh)
    end
    focus(w)
    if RI.last ~= w.address then RI.prev = RI.last end
    RI.last = w.address
    save()
end

-- dragging a window against the edge of the screen: the other windows move away, so it can go on
function RI.edge_push(dx, dy)
    local a = hl.get_active_window()
    if not (a and a.at and a.floating) then return end
    local m = hl.get_active_monitor()
    local c = hl.get_cursor_pos()
    if not (m and c) then return end
    local sc = tonumber(m.scale) or 1
    if sc <= 0 then sc = 1 end
    local l, t = m.x or 0, m.y or 0
    local r, b = l + (m.width or 1920) / sc, t + (m.height or 1080) / sc
    local px, py = 0, 0
    if (dx < 0 and c.x <= l + 2) or (dx > 0 and c.x >= r - 3) then px = -dx end
    if (dy < 0 and c.y <= t + 2) or (dy > 0 and c.y >= b - 3) then py = -dy end
    if px == 0 and py == 0 then return end
    if not here() then
        nudge(floats_here(), px, py, a.address)
        return
    end
    local list = wins()
    for _, w in ipairs(list) do canvas(w) end
    RI.ox, RI.oy = RI.ox + px, RI.oy + py
    for _, w in ipairs(list) do
        if w.address ~= a.address then place(w, RI.world[w.address], false) end
    end
    -- the window you hold stays under the pointer: its place on the canvas moved
    local s = RI.world[a.address]
    if s then s.x, s.y = (a.at.x - RI.ox) / RI.z, (a.at.y - RI.oy) / RI.z; s.tx = nil end
end

-- move the active FLOATING window a step; at the screen edge the canvas moves the other way (old move_window.py).
-- Returns false when the window is not floating, so the caller can fall back to a normal tiled move.
function RI.nudge(dir, step)
    local a = hl.get_active_window()
    if not (a and a.floating and a.at and a.size) then return false end
    step = tonumber(step) or tonumber(RI.cfg.nudge) or 20
    local dx = (dir == "left" and -step) or (dir == "right" and step) or 0
    local dy = (dir == "up" and -step) or (dir == "down" and step) or 0
    if dx == 0 and dy == 0 then return true end
    local nx, ny = a.at.x + dx, a.at.y + dy
    local l, t, r, b = screen_box(a.monitor or hl.get_active_monitor())
    local hit = false
    if l then
        hit = (dx < 0 and nx <= l) or (dx > 0 and nx + a.size.x >= r)
            or (dy < 0 and ny <= t) or (dy > 0 and ny + a.size.y >= b)
    end
    run(hl.dsp.window.move({ x = nx, y = ny, window = sel(a) }))
    if hit then
        if here() then
            local list = wins()
            for _, w in ipairs(list) do canvas(w) end
            RI.ox, RI.oy = RI.ox - dx, RI.oy - dy
            for _, w in ipairs(list) do
                if w.address ~= a.address then place(w, RI.world[w.address], false) end
            end
            local s = RI.world[a.address]
            if s then s.x, s.y = (nx - RI.ox) / RI.z, (ny - RI.oy) / RI.z; s.tx = nil end
            save()
        else
            nudge(floats_here(), -dx, -dy, a.address)
        end
    end
    return true
end

-- ---------------------------------------------------------------- grid snapping
-- Quickshell (InfiniteGrid.qml) publishes one line per monitor: "<name> <step in canvas px>". The step is worked
-- out there from millimetres, so mm -> px is decided in exactly one place: the dots and the snap cannot disagree.
local GRID = RUN .. "/grid"

local function grid_step(m)
    local f = io.open(GRID, "r")
    if f then
        if m and m.name then
            for line in f:lines() do
                local name, v = line:match("^(%S+)%s+([%d%.]+)")
                if name == m.name and tonumber(v) and tonumber(v) > 0 then f:close(); return tonumber(v) end
            end
        end
        f:close()
    end
    local fb = tonumber(RI.cfg.grid) or 0
    return fb > 0 and fb or nil
end

-- Put a floating window on the grid: its size is rounded to the nearest step and its corners land on dot centres.
-- Works on the canvas coordinates, so it is correct at any zoom and with Infinite Desktop on or off
-- (off = zoom 1, origin 0,0, the same numbers Quickshell draws from).
function RI.snap(w)
    w = w or hl.get_active_window()
    if not (w and w.floating and w.at and w.size and w.address) then return false end
    local p = grid_step(w.monitor or hl.get_active_monitor())
    if not p then return false end
    local z = RI.z
    local nx = math.floor((w.at.x - RI.ox) / z / p + 0.5) * p
    local ny = math.floor((w.at.y - RI.oy) / z / p + 0.5) * p
    local nw = math.max(1, math.floor(w.size.x / z / p + 0.5)) * p
    local nh = math.max(1, math.floor(w.size.y / z / p + 0.5)) * p
    local sx, sy = math.floor(RI.ox + nx * z + 0.5), math.floor(RI.oy + ny * z + 0.5)
    local sw, sh = math.floor(nw * z + 0.5), math.floor(nh * z + 0.5)
    run(hl.dsp.window.resize({ x = sw, y = sh, window = sel(w) }))
    run(hl.dsp.window.move({ x = sx, y = sy, window = sel(w) }))
    if RI.on then
        RI.world[w.address] = { x = nx, y = ny, w = nw, h = nh, tx = sx, ty = sy, tw = sw, th = sh,
            fz = RI.z, fox = RI.ox, foy = RI.oy }
        save()
    end
    return true
end

-- How far the view has to move so the dots land on the same screen places every time. The dots are drawn at
-- offset + n * step * zoom; this makes (offset - the monitor's corner) a whole number of those steps.
-- No grid published (hidden, or Quickshell not running) = nothing to settle onto = no change.
lattice_fix = function(dx, dy)
    local m = hl.get_active_monitor()
    local p = grid_step(m)
    if not p then return dx, dy end
    local sp = p * RI.z
    if sp < 3 then return dx, dy end
    local mx, my = tonumber(m.x) or 0, tonumber(m.y) or 0
    local ax, ay = 0, 0
    if RI.cfg.grid_anchor == "center" then
        local sc = tonumber(m.scale) or 1
        if sc <= 0 then sc = 1 end
        ax, ay = (tonumber(m.width) or 1920) / sc / 2, (tonumber(m.height) or 1080) / sc / 2
    end
    local tx, ty = RI.ox + dx - mx - ax, RI.oy + dy - my - ay
    local nx, ny = math.floor(tx / sp + 0.5) * sp, math.floor(ty / sp + 0.5) * sp
    return dx + (nx - tx), dy + (ny - ty)
end

-- HOME: the fixed point of a workspace that everything is measured from (the coordinate display, shortcut places).
-- It starts as the dot nearest the middle of the screen and stays there. It is only remembered once the grid is
-- being published, so it is always a real dot, never a guess made before Quickshell was up.
local function write_homes()
    local out = {}
    for ws, h in pairs(RI.homes) do
        out[#out + 1] = string.format("home|%s|%.4f|%.4f\n", tostring(ws), h.cx, h.cy)
    end
    write_atomic(HOMES, table.concat(out))
end

local function read_homes()
    local f = io.open(HOMES, "r")
    if not f then return end
    for line in f:lines() do
        local t, ws, cx, cy = line:match("^(%a+)|([^|]+)|([^|]+)|([^|]+)$")
        if t == "home" and tonumber(cx) and tonumber(cy) then
            RI.homes[tonumber(ws) or ws] = { cx = tonumber(cx), cy = tonumber(cy) }
        end
    end
    f:close()
end

home_of = function(ws)
    if type(ws) ~= "number" or ws <= 0 then return nil end
    local h = RI.homes[ws]
    if h then return h end
    local m = hl.get_active_monitor()
    local sc = tonumber(m and m.scale) or 1
    if sc <= 0 then sc = 1 end
    local cx = (tonumber(m and m.x) or 0) + (tonumber(m and m.width) or 1920) / sc / 2
    local cy = (tonumber(m and m.y) or 0) + (tonumber(m and m.height) or 1080) / sc / 2
    local p = grid_step(m)
    if p then cx, cy = math.floor(cx / p + 0.5) * p, math.floor(cy / p + 0.5) * p end
    h = { cx = cx, cy = cy }
    if p and RI.on then RI.homes[ws] = h; write_homes() end
    return h
end

-- ---------------------------------------------------------------- keys
local function k(mod, key) return mod .. " + " .. key end

bind_keys = function()
    local p = function() return RI.cfg.pan end
    local K = RI.keys
    local hold, go, zoom = K.mod_hold, K.mod_go, K.mod_zoom
    KEYS = { k(zoom, "mouse_down"), k(zoom, "mouse_up"), "SUPER + SHIFT + mouse_down", "SUPER + SHIFT + mouse_up",
        k(hold, "left"), k(hold, "right"), k(hold, "up"), k(hold, "down"), k(hold, "0"),
        k(go, "left"), k(go, "right"), k(go, "up"), k(go, "down") }
    pcall(hl.unbind, "SUPER + mouse_down")
    pcall(hl.unbind, "SUPER + mouse_up")
    pcall(hl.bind, k(zoom, "mouse_down"), function() RI.zoom(-1) end)
    pcall(hl.bind, k(zoom, "mouse_up"), function() RI.zoom(1) end)
    pcall(hl.bind, "SUPER + mouse_down", function() RI.pan(0, -p()) end)
    pcall(hl.bind, "SUPER + mouse_up", function() RI.pan(0, p()) end)
    pcall(hl.bind, "SUPER + SHIFT + mouse_down", function() RI.pan(-p(), 0) end)
    pcall(hl.bind, "SUPER + SHIFT + mouse_up", function() RI.pan(p(), 0) end)
    pcall(hl.bind, k(hold, "left"), function() RI.pan(p(), 0) end, { repeating = true })
    pcall(hl.bind, k(hold, "right"), function() RI.pan(-p(), 0) end, { repeating = true })
    pcall(hl.bind, k(hold, "up"), function() RI.pan(0, p()) end, { repeating = true })
    pcall(hl.bind, k(hold, "down"), function() RI.pan(0, -p()) end, { repeating = true })
    pcall(hl.bind, k(hold, "0"), function() RI.zoom_to(1.0) end)
    pcall(hl.bind, k(go, "left"), function() RI.go("left") end)
    pcall(hl.bind, k(go, "right"), function() RI.go("right") end)
    pcall(hl.bind, k(go, "up"), function() RI.go("up") end)
    pcall(hl.bind, k(go, "down"), function() RI.go("down") end)
    if K.zoom_in then
        KEYS[#KEYS + 1] = K.zoom_in
        pcall(hl.bind, K.zoom_in, function() RI.zoom(1) end, { repeating = true })
    end
    if K.zoom_out then
        KEYS[#KEYS + 1] = K.zoom_out
        pcall(hl.bind, K.zoom_out, function() RI.zoom(-1) end, { repeating = true })
    end
end

unbind_keys = function()
    for _, key in ipairs(KEYS) do pcall(hl.unbind, key) end
    pcall(hl.unbind, "SUPER + mouse_down")
    pcall(hl.unbind, "SUPER + mouse_up")
    if RI.cfg.wheel_workspaces then
        pcall(hl.bind, "SUPER + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
        pcall(hl.bind, "SUPER + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
    end
end

local function bind_toggle()
    if toggle_key then pcall(hl.unbind, toggle_key); toggle_key = nil end
    if not RI.keys.key_toggle then return end
    toggle_key = RI.keys.key_toggle
    pcall(hl.bind, toggle_key, function() RI.toggle() end)
end

-- touchpad: a swipe pans the canvas (or the floating windows of the workspace while it is off)
local function bind_gesture()
    local n = tonumber(RI.cfg.gesture_fingers) or 0
    if n <= 0 or type(hl.gesture) ~= "function" then return end
    pcall(hl.gesture, {
        fingers = n,
        direction = "swipe",
        action = {
            update = function(info)
                local g = (tonumber(RI.cfg.gesture_gain) or 3) * (tonumber(RI.cfg.gesture_sign) or 1)
                local dx = -math.floor(info.delta.x * g)
                local dy = -math.floor(info.delta.y * g)
                if dx == 0 and dy == 0 then return end
                RI.slide(dx, dy)
            end,
        },
    })
end

-- ---------------------------------------------------------------- remembered canvases
local function clean(t)
    return (tostring(t or ""):gsub("[|\n]", " "))
end

local function write_layouts()
    local out = {}
    for ws, l in pairs(RI.layouts) do
        out[#out + 1] = string.format("ws|%s|%.5f|%.2f|%.2f\n", tostring(ws), l.z, l.ox, l.oy)
        for _, e in ipairs(l.wins) do
            out[#out + 1] = string.format("win|%s|%s|%s|%.2f|%.2f|%.2f|%.2f\n", tostring(ws), clean(e.a), clean(e.c), e.x, e.y, e.w, e.h)
        end
    end
    write_atomic(LAYOUT, table.concat(out))
end

local function read_layouts()
    local f = io.open(LAYOUT, "r")
    if not f then return end
    for line in f:lines() do
        local p = {}
        for v in (line .. "|"):gmatch("([^|]*)|") do p[#p + 1] = v end
        if p[1] == "ws" and #p >= 5 then
            local ws = tonumber(p[2]) or p[2]
            RI.layouts[ws] = { z = tonumber(p[3]) or 1, ox = tonumber(p[4]) or 0, oy = tonumber(p[5]) or 0, wins = {} }
        elseif p[1] == "win" and #p >= 8 then
            local l = RI.layouts[tonumber(p[2]) or p[2]]
            if l then
                l.wins[#l.wins + 1] = { a = p[3], c = p[4], x = tonumber(p[5]) or 0, y = tonumber(p[6]) or 0,
                    w = tonumber(p[7]) or 400, h = tonumber(p[8]) or 300 }
            end
        end
    end
    f:close()
end

local function class_of(w)
    return clean(w.class or w.initialClass or w.initial_class or "")
end

local function layout_key()
    return shared() and "all" or RI.ws
end

local function remember()
    if shared() then
        local lk = layout_key()
        if lk == nil then return end
        local l = { z = RI.z, ox = RI.ox, oy = RI.oy, wins = {} }
        for _, w in ipairs(wins()) do
            local s = canvas(w)
            l.wins[#l.wins + 1] = { a = w.address, c = class_of(w), x = s.x, y = s.y, w = s.w, h = s.h }
        end
        RI.layouts[lk] = l
        write_layouts()
        return
    end
    -- every workspace is its own canvas: remember each one with its own view
    local buckets = {}
    each_window(function(w)
        local s = RI.world[w.address]
        local ws = w.workspace and w.workspace.id
        if s and type(ws) == "number" and ws > 0 then
            if ws == RI.ws then s = canvas(w) end
            local b = buckets[ws]
            if not b then b = {}; buckets[ws] = b end
            b[#b + 1] = { a = w.address, c = class_of(w), x = s.x, y = s.y, w = s.w, h = s.h }
        end
    end)
    for ws, list in pairs(buckets) do
        local f = (ws == RI.ws) and { z = RI.z, ox = RI.ox, oy = RI.oy } or RI.frames[ws] or { z = 1.0, ox = 0, oy = 0 }
        RI.layouts[ws] = { z = f.z, ox = f.ox, oy = f.oy, wins = list }
    end
    write_layouts()
end

-- after turning on: the windows go back to their places (the same window, or else one of the same app)
local function bring_back(ws)
    local l = RI.layouts[ws or layout_key()]
    if not l then return false end
    RI.z, RI.ox, RI.oy = l.z, l.ox, l.oy
    local used = {}
    local function find(w)
        for i, e in ipairs(l.wins) do
            if not used[i] and e.a == w.address then used[i] = true; return e end
        end
        local c = class_of(w)
        if c == "" then return nil end
        for i, e in ipairs(l.wins) do
            if not used[i] and e.c == c then used[i] = true; return e end
        end
        return nil
    end
    local list = wins()
    local fresh = {}
    for _, w in ipairs(list) do
        local e = find(w)
        if e then
            RI.world[w.address] = { x = e.x, y = e.y, w = e.w, h = e.h }
        else
            fresh[#fresh + 1] = w
        end
    end
    -- a window that was not there before keeps its place on the screen
    for _, w in ipairs(fresh) do
        local o = RI.world[w.address]
        if o then RI.world[w.address] = { x = (o.x - RI.ox) / RI.z, y = (o.y - RI.oy) / RI.z, w = o.w / RI.z, h = o.h / RI.z } end
    end
    for _, w in ipairs(list) do
        local s = RI.world[w.address]
        if s then place(w, s, true) end
    end
    return true
end

-- ---------------------------------------------------------------- on / off
local function notify(text)
    run(hl.dsp.exec_cmd("command -v notify-send >/dev/null && notify-send -t 1600 -a 'Infinite Desktop' 'Infinite Desktop' '" .. text .. "'"))
end

-- ---------------------------------------------------------------- every workspace is its own canvas
-- The windows of the workspace you are on join the canvas: tiled ones are floated (and re-tiled when it is turned off)
local function join_windows()
    for _, w in ipairs(wins()) do
        if RI.world[w.address] == nil then
            local s = canvas(w)
            if not w.floating then
                RI.tiled[w.address] = true
                run(hl.dsp.window.float({ action = "set", window = sel(w) }))
                place(w, s, true)       -- floating gives another size: put it back where it was
            end
        end
    end
end

-- You moved to another workspace: keep this one's view, bring that one's view back. The windows of a workspace
-- you are not on are never touched, so when you come back everything is exactly where you left it.
local function enter_ws(ws)
    if type(ws) ~= "number" or ws <= 0 or ws == RI.ws then return end    -- special workspaces stay out of it
    if RI.ws ~= nil then RI.frames[RI.ws] = { z = RI.z, ox = RI.ox, oy = RI.oy } end
    RI.ws = ws
    RI.back = nil
    local f = RI.frames[ws]
    if f then
        RI.z, RI.ox, RI.oy = f.z, f.ox, f.oy
        join_windows()
    elseif not bring_back(ws) then
        RI.z, RI.ox, RI.oy = 1.0, 0, 0
        join_windows()
    else
        join_windows()
    end
    save()
end

-- ---------------------------------------------------------------- pins: a home view per workspace
local function write_pins()
    local out = {}
    for ws, p in pairs(RI.pins) do
        out[#out + 1] = string.format("pin|%s|%.3f|%.3f|%.5f\n", tostring(ws), p.cx, p.cy, p.z)
    end
    write_atomic(PINS, table.concat(out))
end

local function read_pins()
    local f = io.open(PINS, "r")
    if not f then return end
    for line in f:lines() do
        local t, ws, cx, cy, z = line:match("^(%a+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
        if t == "pin" and tonumber(cx) and tonumber(cy) and tonumber(z) then
            RI.pins[tonumber(ws) or ws] = { cx = tonumber(cx), cy = tonumber(cy), z = tonumber(z) }
        end
    end
    f:close()
end

-- glide the canvas to an exact view (zoom + position)
function RI.view_to(nz, nox, noy)
    if not here() then return end
    local list = wins()
    for _, w in ipairs(list) do canvas(w) end
    nz = math.max(RI.cfg.min, math.min(RI.cfg.max, nz))
    local resize = math.abs(nz - RI.z) > 0.0005
    RI.z, RI.ox, RI.oy = nz, nox, noy
    for _, w in ipairs(list) do place(w, RI.world[w.address], resize) end
    save()
end

-- remember what is in the middle of the screen right now (and the zoom) as this workspace's home
function RI.pin_set()
    if not RI.on then notify("Turn Infinite Desktop on to pin a view"); return false end
    if not here() then return false end
    local mx, my = middle()
    RI.pins[RI.ws] = { cx = (mx - RI.ox) / RI.z, cy = (my - RI.oy) / RI.z, z = RI.z }
    write_pins()
    notify("Pinned: this is home for workspace " .. tostring(RI.ws))
    return true
end

-- go home. Already home: go back to where you were
function RI.pin_go()
    if not here() then return false end
    local p = RI.pins[RI.ws]
    if not p then notify("No pin on this workspace yet"); return false end
    local mx, my = middle()
    local nox, noy = mx - p.cx * p.z, my - p.cy * p.z
    local there = math.abs(RI.z - p.z) < 0.002 and math.abs(RI.ox - nox) < 3 and math.abs(RI.oy - noy) < 3
    if there and RI.back then
        local b = RI.back
        RI.back = nil
        RI.view_to(b.z, b.ox, b.oy)
        return true
    end
    RI.back = { z = RI.z, ox = RI.ox, oy = RI.oy }
    RI.view_to(p.z, nox, noy)
    return true
end

-- travel to home: it lands in the middle of the screen (zoom kept, unless home_reset_zoom). Already there: go back.
function RI.home_go()
    if not here() then return false end
    local h = home_of(RI.ws)
    if not h then return false end
    local mx, my = middle()
    local oldz = RI.z
    local nz = RI.cfg.home_reset_zoom and math.max(RI.cfg.min, math.min(RI.cfg.max, 1.0)) or RI.z
    local nox, noy = mx - h.cx * nz, my - h.cy * nz
    local p = grid_step(hl.get_active_monitor()) or 30
    local tol = p * nz / 2 + 2        -- (settling onto the dot lattice can leave home half a cell off-centre)
    local there = math.abs(RI.z - nz) < 0.002 and math.abs(RI.ox - nox) <= tol and math.abs(RI.oy - noy) <= tol
    if there and RI.back then
        local b = RI.back
        RI.back = nil
        RI.view_to(b.z, b.ox, b.oy)
        return true
    end
    RI.back = { z = RI.z, ox = RI.ox, oy = RI.oy }
    local dx, dy = nox - RI.ox, noy - RI.oy
    if RI.cfg.snap_pan and lattice_fix and nz == oldz then dx, dy = lattice_fix(dx, dy) end
    RI.view_to(nz, RI.ox + dx, RI.oy + dy)
    if nz ~= oldz and RI.cfg.snap_pan and lattice_fix then
        local ax, ay = lattice_fix(0, 0)
        if math.abs(ax) + math.abs(ay) >= 0.5 then RI.pan(ax, ay) end
    end
    return true
end

-- make the middle of the screen the new home (the nearest dot). Shortcuts are measured from home, so they move with it.
function RI.home_set()
    if not here() then notify("Turn Infinite Desktop on first"); return false end
    local mx, my = middle()
    local cx, cy = (mx - RI.ox) / RI.z, (my - RI.oy) / RI.z
    local p = grid_step(hl.get_active_monitor())
    if p then cx, cy = math.floor(cx / p + 0.5) * p, math.floor(cy / p + 0.5) * p end
    RI.homes[RI.ws] = { cx = cx, cy = cy }
    write_homes()
    save()
    notify("Home is here now")
    return true
end

function RI.pin_clear()
    if RI.pins[RI.ws] then
        RI.pins[RI.ws] = nil
        write_pins()
        notify("Pin removed")
    end
end

function RI.set(on)
    on = on and true or false
    if on == RI.on then return end
    if on then
        RI.ws = active_ws()
        if RI.ws == nil then return end
        RI.z, RI.ox, RI.oy, RI.world, RI.tiled, RI.frames, RI.back = 1.0, 0, 0, {}, {}, {}, nil
        local list = wins()
        for _, w in ipairs(list) do
            RI.world[w.address] = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y, fz = 1.0, fox = 0, foy = 0 }
            if not w.floating then
                RI.tiled[w.address] = true
                run(hl.dsp.window.float({ action = "set", window = sel(w) }))
            end
        end
        RI.on = true
        if not bring_back() then
            -- floating gives a window another size: put each one back where it was
            for _, w in ipairs(wins()) do
                local s = RI.world[w.address]
                if s and RI.tiled[w.address] then place(w, s, true) end
            end
        end
        local a = hl.get_active_window()
        RI.last = a and a.address or nil
        bind_keys()
        notify("On: hold " .. RI.keys.mod_hold .. " and move the pointer, " .. RI.keys.mod_zoom .. " + wheel to zoom")
    else
        if liveMove then liveMove = false; live_anim(false) end
        if RI.ws ~= nil then
            pcall(remember)
            RI.z, RI.ox, RI.oy = 1.0, 0, 0
            -- gather the windows first, then lay them out on the screen: those already in place keep their spot,
            -- the ones the canvas left outside it are packed around them
            local jobs = {}
            each_window(function(w)
                pcall(function()
                    if overlay(w) then return end
                    if not (w.at and w.size and w.at.x and w.at.y and w.size.x and w.size.y) then return end
                    local s = RI.world[w.address]
                    if s then
                        -- (every window the canvas manages, on any workspace: their canvas places are the places
                        -- they had when it was turned on, because turning off is zoom 100 % at the origin)
                        jobs[#jobs + 1] = { w = w, s = s }
                    else
                        jobs[#jobs + 1] = { w = w, s = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y } }
                    end
                end)
            end)
            local function off_screen(j)
                local l, t, rr, bb = screen_box(j.w.monitor)
                if not l then return false end
                local sw, sh = (tonumber(j.s.w) or 400) * RI.z, (tonumber(j.s.h) or 300) * RI.z
                local x, y = RI.ox + j.s.x * RI.z, RI.oy + j.s.y * RI.z
                return x < l + 24 or y < t + 24 or x + sw > rr - 24 or y + sh > bb - 24
            end
            table.sort(jobs, function(a, b)
                local ao, bo = off_screen(a), off_screen(b)
                if ao ~= bo then return bo end     -- the ones already in place go first
                return false
            end)
            local used = {}
            for _, j in ipairs(jobs) do
                pcall(function()
                    place(j.w, visible_place(j.w, j.s, used), true)
                    if RI.tiled[j.w.address] then run(hl.dsp.window.float({ action = "unset", window = sel(j.w) })) end
                end)
            end
        end
        RI.on = false
        unbind_keys()
        notify("Off: windows are back")
    end
    save()
end

function RI.toggle()
    RI.set(not RI.on)
end

-- has this login already written its state? (then this is a reload, not a fresh start)
local function session_known()
    local sig = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
    if sig == "" then return true end          -- cannot tell logins apart: never switch on by itself
    local f = io.open(STATE, "r")
    if not f then return false end
    local txt = f:read("*a")
    f:close()
    return txt:find("sig=" .. sig, 1, true) ~= nil
end

-- after a config reload of this same session: carry on where it was
local function restore()
    local f = io.open(STATE, "r")
    if not f then return end
    local st = { tiled = {} }
    for line in f:lines() do
        local key, v = line:match("^(%w+)=(.*)$")
        if key == "tiled" then
            st.tiled[v] = true
        elseif key == "frame" then
            local fws, fz, fox, foy = v:match("^(%-?%d+),([^,]+),([^,]+),([^,]+)$")
            if fws and tonumber(fz) then
                st.frames = st.frames or {}
                st.frames[tonumber(fws)] = { z = tonumber(fz), ox = tonumber(fox) or 0, oy = tonumber(foy) or 0 }
            end
        elseif key then
            st[key] = v
        end
    end
    f:close()
    local sig = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
    if st.on ~= "1" or sig == "" or st.sig ~= sig then
        if st.on == "1" then RI.on = false; save() end
        return
    end
    RI.on = true
    RI.ws = st.ws ~= "all" and (tonumber(st.ws) or st.ws) or active_ws()
    RI.z, RI.ox, RI.oy = tonumber(st.z) or 1.0, tonumber(st.ox) or 0, tonumber(st.oy) or 0
    RI.tiled = st.tiled
    RI.frames = st.frames or {}
    RI.world = {}
    bind_keys()
end

-- ---------------------------------------------------------------- start
-- opts: { cfg = { ... }, keys = { ... } }, or the same fields flat
function RI.setup(opts)
    opts = opts or {}
    for name, v in pairs(opts.cfg or {}) do RI.cfg[name] = v end
    for name, v in pairs(opts.keys or {}) do RI.keys[name] = v end
    if started then
        -- called again: just apply the new keys
        hold_parse()
        bind_toggle()
        return RI
    end
    started = true

    local known = session_known()      -- must be asked BEFORE restore(), which writes this login's state
    pcall(read_layouts)
    pcall(read_pins)
    pcall(read_homes)
    pcall(hold_parse)
    pcall(restore)
    if RI.cfg.autostart and not known and not RI.on then
        RI.autostart_wait = true
        pcall(hl.on, "hyprland.start", function() RI.autostart_due = true end)
    end
    pcall(bind_toggle)
    pcall(bind_gesture)
    pcall(publish, false)

    if CAN_POLL then
        local ok, t = pcall(hl.timer, function() pcall(tick) end, { timeout = TICK_IDLE, type = "repeat" })
        if ok then TIMER = t end
    end

    pcall(hl.on, "window.open", function(w) pcall(RI.opened, w) end)
    pcall(hl.on, "window.close", function(w)
        if w and (RI.world[w.address] or RI.tiled[w.address]) then
            RI.world[w.address] = nil
            RI.tiled[w.address] = nil
            save()
        end
    end)
    pcall(hl.on, "window.active", function(w)
        -- focus moved to a window of another workspace (follow-mouse, a click, a focus bind): that is the canvas now
        if RI.on and not shared() and w and w.workspace and w.workspace.id ~= RI.ws then pcall(enter_ws, w.workspace.id) end
        if RI.on and w and w.address and w.workspace and (shared() or w.workspace.id == RI.ws) and w.address ~= RI.last then
            RI.prev = RI.last
            RI.last = w.address
        end
    end)
    -- a workspace came into sight while it is on (every screen): its windows join the canvas too
    pcall(hl.on, "workspace.active", function()
        if not RI.on then pcall(publish, false); return end
        if not shared() then pcall(enter_ws, active_ws()); return end
        local touched = false
        for _, w in ipairs(wins()) do
            if RI.world[w.address] == nil then
                canvas(w)
                if not w.floating then
                    RI.tiled[w.address] = true
                    run(hl.dsp.window.float({ action = "set", window = sel(w) }))
                end
                touched = true
            end
        end
        if touched then save() end
    end)
    return RI
end

return RI
