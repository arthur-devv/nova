-- Recording stub of Hyprland's `hl` table; runs the entry file given as arg[1].
local function rec(...) print(table.concat({...}, " ")) end
hl = {
  env = function(k, v) rec("env", k, v) end,
  bind = function(keys, d, opts) rec("bind", keys, tostring(d)) end,
  on = function(ev, fn) rec("on", ev); if ev == "hyprland.start" then _G.start_fn = fn end end,
  exec_cmd = function(c) rec("exec", c) end,
  dsp = {
    exec_cmd = function(c) return "exec_cmd:" .. c end,
    exit = function() return "exit" end,
    focus = function(t) return "focus:" .. tostring(t.workspace) end,
    window = { close = function() return "close" end, drag = function() return "drag" end },
  },
}
dofile(arg[1])
if start_fn then start_fn() end
