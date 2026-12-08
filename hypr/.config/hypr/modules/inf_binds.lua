-- ~/.config/hypr/modules/inf_binds.lua

-- Default modifiers 
local mainMod = "SUPER + "
local subMod = "CTRL + ALT + "
local keybindIndex = 1
local directions = { h = "left", j = "down", k = "up", l = "right", }
local grid = "qs -c shell ipc call grid "

-- Alternative modifiers
if Hostname == "koch" then
    keybindIndex = 2
elseif Hostname == "cross" then
    keybindIndex = 3
end

-- The windowsMove animation is defined once in animations.lua (WindowsMoveAnim)
-- If there's no default spring present, it treats this as a fallback
local RI = require("modules.infinite").setup({
    cfg = {
        anim = WindowsMoveAnim or { speed = 4.79, spring = "snappy" },
        publish_view = true
    },
    -- these three are bound below with the glue, so the module must not bind them itself
    keys = { key_toggle = false, zoom_in = false, zoom_out = false },
})

local infBinds = {

    -- Turn infinite desktop on / off
    { key = { "f" }, dispatch = function() RI.toggle() end },

    -- Zoom-in & zoom-out (work while infinite desktop is on)
    { key = { "equal" }, dispatch = function() RI.zoom(1) end,  opts = { repeating = true } },
    { key = { "minus" }, dispatch = function() RI.zoom(-1) end, opts = { repeating = true } },
    { key = { "backspace" },     dispatch = function() RI.zoom_to(1.0) end },

    -- Bring the active window to the middle of the screen 
    { key = { "g" }, dispatch = function() RI.home() end },

    -- Grid snapping
    { key = { "d" }, command = grid .. "toggle" },

    { key = { "mouse:272" }, dispatch = function() RI.snap() end, opts = { drag = true } },
    { key = { "mouse:273" }, dispatch = function() RI.snap() end, opts = { drag = true } },

    -- Change between grid styles
    { mod = subMod, key = { "bracketright" }, command = 'notify-send -t 1500 "grid" "$(' .. grid .. 'cycle)"' },
    { mod = subMod, key = { "bracketleft" },  command = 'notify-send -t 1500 "grid" "$(' .. grid .. 'prev)"' },

    -- Pins
    { key = { "period" }, dispatch = function() RI.pin_go() end },
    { mod = mainMod .. "SHIFT + ", key = { "period" }, dispatch = function() RI.pin_set() end }, 

    -- Home
    { key = { "comma" }, dispatch = function() RI.home_go() end },
    { mod = mainMod .. "SHIFT + ", key = { "comma" }, dispatch = function() RI.home_set() end },

}

-- Window travel (SUPER + h/j/k/l): glides the canvas until the next window that way is in the middle.
-- Infinite desktop off: plain directional focus

for key, dir in pairs(directions) do
    table.insert(infBinds, {
        mod = mainMod .. "CTRL + ",
        key = { key },
        dispatch = function()
            if RI.on then
                RI.go(dir)
            else
                hl.dispatch(hl.dsp.focus({ direction = dir }))
            end
        end,
    })

    table.insert(infBinds, {
        mod = subMod,
        key = { "SUPER + " .. key },
        dispatch = function()
            if not RI.nudge(dir) then
                hl.dispatch(hl.dsp.window.move({ direction = dir }))
            end
        end,
        opts = { repeating = true },
    })

    table.insert(infBinds, {
        key = { key },
        dispatch = function() RI.focus_dir(dir) end,
    })
end

-- Keybind glue
for _, bind in ipairs(infBinds) do
    local key = bind.key[keybindIndex] or bind.key[1]
    local mod = bind.mod
    if mod == nil then
        mod = mainMod
    end

    local fullKey

    if mod == "" then
        fullKey = key
    else
        fullKey = mod .. key
    end

    local action
    if bind.command then
        action = hl.dsp.exec_cmd(bind.command)
    else
        action = bind.dispatch
    end

    hl.bind(fullKey, action, bind.opts or {})
end
