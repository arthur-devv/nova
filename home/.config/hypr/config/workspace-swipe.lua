local plugin = os.getenv("HOME") .. "/.config/hypr/config/nova-workspace-swipe/nova-workspace-swipe-v1_4_0.so"
local file = io.open(plugin, "rb")
if not file then return end
file:close()

hl.plugin.load(plugin)
hl.unbind("ALT + TAB")
hl.bind("ALT + TAB", function()
    -- Config plugins load after Lua evaluation and may need an ABI rebuild.
    local swipe = hl.plugin.nova_workspace_swipe
    if swipe then swipe.begin() end
end, { description = "Hold and left-drag to swipe workspaces" })
