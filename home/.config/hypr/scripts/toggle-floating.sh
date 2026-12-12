#!/usr/bin/env bash
set -euo pipefail
# Run the whole transition in one compositor call so focus cannot change mid-toggle.
exec /usr/bin/hyprctl eval '
local w = hl.get_active_window()
if not w then return end
local was_floating = w.floating
local m = w.monitor
hl.dispatch(hl.dsp.window.float({action = "toggle"}))
if not was_floating and m then
    hl.dispatch(hl.dsp.window.resize({x = math.floor(m.width / m.scale * 0.70), y = math.floor(m.height / m.scale * 0.70), relative = false}))
    hl.dispatch(hl.dsp.window.center())
end
'
