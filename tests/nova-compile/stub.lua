-- Recording stub: runs a generated file and prints the recorded calls as JSON.
local path = arg[1]
local calls = {}
local function enc(v)
  local t = type(v)
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
  elseif t == "number" or t == "boolean" then return tostring(v)
  elseif t == "table" then
    if #v > 0 or next(v) == nil then
      local items = {}
      for i, x in ipairs(v) do items[i] = enc(x) end
      return "[" .. table.concat(items, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = enc(tostring(k)) .. ":" .. enc(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "null"
end
local function rec(name) return function(...) calls[#calls + 1] = {name = name, args = {...}} end end
local function disp(name) return function(...) return {dsp = name, args = {...}} end end
local hl = {
  monitor = rec("monitor"), config = rec("config"), workspace_rule = rec("workspace_rule"),
  bind = rec("bind"), exec_cmd = rec("exec_cmd"),
  on = function(ev, fn) calls[#calls + 1] = {name = "on", args = {ev}}; fn() end,
  dsp = {exec_cmd = disp("exec_cmd"), exit = disp("exit"), focus = disp("focus"),
         window = setmetatable({}, {__index = function(_, k) return disp("window." .. k) end}),
         workspace = setmetatable({}, {__index = function(_, k) return disp("workspace." .. k) end})},
}
local f = assert(io.open(path, "rb")); local src = f:read("a"); f:close()
local fn = assert(load(src, "=settings", "t", {hl = hl}))
fn()
io.write("[")
for i, c in ipairs(calls) do io.write(i > 1 and "," or "", enc(c)) end
io.write("]")
