hl.config({ general = { float_gaps = 0, snap = {
    enabled = true, monitor_gap = 5, respect_gaps = false,
} } })

-- Apply the work-area boundary inside Hyprland’s floating layout.
hl.config({ misc = { float_force_onscreen = 2 } })

-- Constrain pointer motion before the compositor presents each drag frame.
-- The plugin is built per machine (scripts/build.sh); its ABI is tied to the
-- exact Hyprland build. When it is missing or fails to load, the settings above
-- still keep floating windows on screen, so the configuration carries on.
local plugin = os.getenv("HOME") .. "/.config/hypr/config/nova-floating-bounds/nova-window-bounds-v1_1.so"
local file = io.open(plugin, "rb")
if file then
    file:close()
    local ok, err = pcall(hl.plugin.load, plugin)
    if not ok then print("Nova floating bounds: plugin not loaded: " .. tostring(err)) end
end
