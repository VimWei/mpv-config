-- osd-bar.lua
-- Keeps mpv's native bottom OSD progress bar visible while using the top-bar OSC
-- for playback controls. This is a read-only progress indicator, not a second
-- control bar.

local function refresh_interval()
    local duration_ms = mp.get_property_number("osd-duration", 1000) or 1000
    return math.max(0.1, duration_ms / 1000 * 0.8)
end

local function can_show_bar()
    if not mp.get_property_bool("osd-bar", true) then
        return false
    end
    if mp.get_property_number("osd-level", 1) < 1 then
        return false
    end
    if not mp.get_property_native("current-tracks/video") then
        return false
    end
    if mp.get_property_native("user-data/touch/gesture-active") == true then
        return false
    end
    return true
end

local function refresh()
    if can_show_bar() then
        mp.command("osd-bar show-progress")
    end
end

local timer = mp.add_periodic_timer(refresh_interval(), refresh)

mp.register_event("file-loaded", refresh)

mp.observe_property("fullscreen", "bool", function(_, value)
    if value ~= nil then
        refresh()
    end
end)

mp.observe_property("osd-duration", "number", function(_, value)
    if value then
        timer.timeout = refresh_interval()
    end
end)
