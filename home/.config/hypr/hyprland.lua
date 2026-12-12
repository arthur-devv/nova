-- Nova Hyprland entry file. Loads the generated files in a fixed order.
-- Each file is loaded in protected mode so one broken file cannot stop the rest.

local home = os.getenv("HOME") or ""
local hypr = home .. "/.config/hypr"
local compat = hypr .. "/scripts/hypr-compat"

local function warn(file, message)
  io.stderr:write("nova: " .. file .. ": " .. tostring(message) .. "\n")
end

-- Quote a string for use inside a POSIX single-quoted shell word.
local function quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close() return true end
  return false
end

-- B1: hypr-compat first on PATH, then the user's ~/.local/bin (Nova's commands,
-- used by the default key bindings and start-up list), no duplicates, other
-- entries keep their order.
local function set_path()
  local localbin = home .. "/.local/bin"
  local entries = { compat, localbin }
  local current = os.getenv("PATH") or ""
  for entry in current:gmatch("[^:]+") do
    if entry ~= compat and entry ~= localbin then entries[#entries + 1] = entry end
  end
  hl.env("PATH", table.concat(entries, ":"))
end

-- Load one file in protected mode. Returns true when it loaded without error.
local function load_file(path)
  local chunk, err = loadfile(path)
  if not chunk then warn(path, err) return false end
  local ok, run_err = pcall(chunk)
  if not ok then warn(path, run_err) return false end
  return true
end

local function load_if_exists(path)
  if exists(path) then return load_file(path) end
  return false
end

-- Hyprland's Lua has no directory listing; use a fixed command with a quoted
-- folder. File names read back are only used as data.
local function list_profiles(dir)
  local pipe = io.popen("find -L " .. quote(dir) .. " -maxdepth 1 -type f -name '*.lua' -print0 2>/dev/null", "r")
  if not pipe then return {} end
  local data = pipe:read("a") or ""
  pipe:close()
  local prefix = dir .. "/"
  local names = {}
  for path in data:gmatch("([^%z]+)") do
    if path:sub(1, #prefix) == prefix then
      local name = path:sub(#prefix + 1)
      if not name:find("/", 1, true) and name ~= ".lua" then names[#names + 1] = name end
    end
  end
  table.sort(names, function(a, b) return a < b end) -- byte-wise (C locale)
  return names
end

-- B3: try once to generate a missing file with a fixed command.
local function generate(command_line)
  os.execute(command_line .. " >/dev/null 2>&1")
end

local function emergency()
  local mod = "SUPER"
  hl.bind(mod .. " + Return", hl.dsp.exec_cmd("kitty"))
  hl.bind(mod .. " + Q", hl.dsp.window.close())
  hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())
  for i = 1, 5 do
    hl.bind(mod .. " + " .. i, hl.dsp.focus({ workspace = i }))
  end
  hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
  local found = os.execute("command -v notify-send >/dev/null 2>&1")
  if found == true or found == 0 then
    hl.on("hyprland.start", function()
      hl.exec_cmd("notify-send Nova 'Using emergency key bindings: settings could not be loaded.'")
    end)
  end
end

set_path()

local base_path = hypr .. "/nova/base.lua"
local settings_path = hypr .. "/nova/settings.lua"
local bin = quote(home .. "/.local/bin")
local base_ok = load_if_exists(base_path)
local settings_ok = load_if_exists(settings_path)

if not base_ok then
  generate(bin:sub(1, -2) .. "/nova-base' --only base")
  base_ok = load_if_exists(base_path)
end
if not settings_ok then
  generate(bin:sub(1, -2) .. "/nova-settings' compile")
  settings_ok = load_if_exists(settings_path)
end
if not settings_ok then emergency() end

local profile_dir = hypr .. "/profile.d"
for _, name in ipairs(list_profiles(profile_dir)) do
  load_file(profile_dir .. "/" .. name)
end

load_if_exists(hypr .. "/config/floating-bounds.lua")
load_if_exists(hypr .. "/config/workspace-swipe.lua")
load_if_exists(hypr .. "/user.lua")
