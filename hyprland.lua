-- BCLanguage's Hyprland part: its two shortcuts, and Omarchy's copy / paste / cut /
-- select-all shortcuts made to work in non-Latin layouts such as Arabic.
--
-- Hyprland loads it through a small loader that `languagectl start` places in
-- ~/.local/state/omarchy/toggles/hypr/, a folder Omarchy loads after the user's own
-- config. The loader runs this file with pcall and only while the plugin is installed,
-- so a removed plugin leaves nothing behind at the next reload; and this file binds
-- nothing unless Omarchy has the plugin enabled, so a disabled one leaves Omarchy's own
-- shortcuts in place at the next reload too (`languagectl stop` makes that reload when
-- the widget is unloaded). Nothing here writes files or changes keyboard settings: the
-- languages themselves are Omarchy's own (~/.config/omarchy/keyboard-layouts,
-- Setup > Keyboard).

local plugin_id = "blackcodesh.bclanguage"
local home = os.getenv("HOME") or ""
local function env_dir(name, fallback)
  local value = os.getenv(name)
  if value == nil or value == "" then return fallback end
  return value
end
local config_home = env_dir("XDG_CONFIG_HOME", home .. "/.config")
local state_home = env_dir("XDG_STATE_HOME", home .. "/.local/state")
local plugin_dir = config_home .. "/omarchy/plugins/" .. plugin_id
local state_dir = state_home .. "/bclanguage"

local function shell_quote(value)
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function log(message)
  print("BCLanguage: " .. tostring(message))
end

-- ---- Only while Omarchy has the plugin enabled ----------------------------------------
-- Omarchy's own rule, from shell.json, asked of `languagectl enabled` so the shell side and
-- this side agree. Anything but "on" (disabled, no shell.json, the script missing) binds
-- nothing.

local function plugin_enabled()
  local pipe = io.popen(shell_quote(plugin_dir .. "/languagectl") .. " enabled </dev/null 2>/dev/null", "r")
  if not pipe then return false end
  local answer = pipe:read("*l")
  pipe:close()
  return answer == "on"
end

if not plugin_enabled() then return end

local function split(text)
  local items = {}
  for item in ((text or "") .. ","):gmatch("([^,]*),") do
    items[#items + 1] = item
  end
  return items
end

-- ---- The plugin's shortcuts -----------------------------------------------------------
-- `languagectl keys` writes the ones that are free (checked against every other binding)
-- to state/keys as `next=<combo>` and `panel=<combo>` lines.

local function read_keys()
  local keys = {}
  local file = io.open(state_dir .. "/keys", "r")
  if not file then return keys end
  for line in file:lines() do
    local name, combo = line:match("^(%a+)=([%w_ +]*)$")
    if name and combo and combo ~= "" then keys[name] = combo end
  end
  file:close()
  return keys
end

local function bind(combo, description, command)
  if not combo or not (o and o.bind) then return end
  local ok, err = pcall(o.bind, combo, description, command)
  if not ok then log("could not bind " .. combo .. ": " .. tostring(err)) end
end

local keys = read_keys()
local ctl = shell_quote(plugin_dir .. "/languagectl")
bind(keys.next, "Next keyboard language", ctl .. " switch next")
bind(keys.panel, "Keyboard languages", "omarchy-shell -q " .. plugin_id .. " toggle")

-- ---- Copy, paste, cut and select all in every layout ----------------------------------
-- Omarchy's Super + C / V / X / A send Ctrl + that letter to the focused app. Hyprland
-- looks the letter up in the active layout, and a layout without Latin letters has none:
-- "send_key_state: key not found", and nothing reaches the app. These send the letter as
-- Omarchy does while a Latin layout is active, and the key the letter sits on in the first
-- (Latin) layout while a non-Latin one is.

-- Omarchy's own list (default/hypr/input.lua): layouts that can't type Latin letters,
-- and us variants that can't either.
local non_latin_layouts =
  " af am ara bd bg by et ge gr il in iq ir kg kh kz la lk mk mm mn mv np rs ru sy th tj ua "
local non_latin_us_variants = " chr rus "

local function is_non_latin(layout, variant)
  variant = variant or ""
  if layout == "rs" and variant:match("^latin") and not variant:match("^latinunicode") then return false end
  if layout == "us" then return non_latin_us_variants:find(" " .. variant .. " ", 1, true) ~= nil end
  return non_latin_layouts:find(" " .. (layout or "") .. " ", 1, true) ~= nil
end

-- The layout being typed with, from the keyboard Hyprland calls main (Fcitx 5's virtual
-- keyboard when it runs), and the first layout in its list.
local function typing_layout()
  local ok, devices = pcall(hl.get_devices)
  if not ok or type(devices) ~= "table" then return nil end
  local chosen
  for _, device in ipairs(devices) do
    if device.type == "keyboard" and device.layout then
      if device.main then chosen = device break end
      chosen = chosen or device
    end
  end
  if not chosen then return nil end
  local layouts, variants = split(chosen.layout), split(chosen.variant)
  local index = (chosen.active_layout_index or 0) + 1
  return layouts[index] or "", variants[index] or "", layouts[1] or "us", variants[1] or ""
end

-- Key code of a letter on a layout, from xkbcommon itself; US positions if that fails.
local qwerty = { a = 38, c = 54, v = 55, x = 53 }
local code_cache = {}
local function letter_code(layout, variant, letter)
  local id = layout .. "(" .. variant .. ")" .. letter
  if code_cache[id] then return code_cache[id] end
  local code = qwerty[letter]
  if layout:match("^[%w_]+$") and variant:match("^[%w_-]*$") then
    local command = "xkbcli how-to-type --layout " .. shell_quote(layout)
      .. (variant ~= "" and (" --variant " .. shell_quote(variant)) or "") .. " " .. letter .. " </dev/null 2>/dev/null"
    local pipe = io.popen(command, "r")
    if pipe then
      local direct = false
      for line in pipe:lines() do
        if line:find("Direct access", 1, true) then
          direct = true
        elseif line:find("Compose", 1, true) then
          direct = false
        elseif direct then
          local found = line:match("^%s*(%d+)%s+%S+%s+1%s")
          if found then code = tonumber(found) break end
        end
      end
      pipe:close()
    end
  end
  code_cache[id] = code
  return code
end

local function key_for(letter)
  local layout, variant, first, first_variant = typing_layout()
  if layout and is_non_latin(layout, variant) then
    return "code:" .. letter_code(first, first_variant, letter:lower())
  end
  return letter
end

-- As Omarchy sends it: down, then up 50 ms later.
local function send(mods, letter)
  return function()
    local key = key_for(letter)
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function is_terminal()
  local window = hl.get_active_window()
  if not window then return false end
  for _, tag in ipairs(window.tags or {}) do
    if (tag:gsub("%*$", "")) == "terminal" then return true end
  end
  return false
end

local function universal(mods, letter, terminal_mods, terminal_letter)
  return function()
    if is_terminal() then send(terminal_mods, terminal_letter)() else send(mods, letter)() end
  end
end

-- A combo the user bound in their own Hyprland config is theirs: leave it alone.
local user_combos = nil
local function user_binds(combo)
  if user_combos == nil then
    user_combos = ""
    local pipe = io.popen("cat " .. shell_quote(config_home .. "/hypr") .. "/*.lua </dev/null 2>/dev/null", "r")
    if pipe then
      user_combos = pipe:read("a"):upper():gsub("%s+", "")
      pipe:close()
    end
  end
  return user_combos:find('"' .. combo:upper():gsub("%s+", "") .. '"', 1, true) ~= nil
end

local function rebind(combo, description, action)
  if user_binds(combo) then return end
  local ok, err = pcall(o.rebind, combo, description, action)
  if not ok then log("could not rebind " .. combo .. ": " .. tostring(err)) end
end

-- Only while Omarchy's clipboard shortcuts are loaded (o.universal_paste is theirs).
if o and o.rebind and o.universal_paste and hl.dsp and hl.dsp.send_key_state and hl.timer and hl.get_devices then
  rebind("SUPER + A", "Select all", send("CTRL", "A"))
  rebind("SUPER + C", "Universal copy", universal("CTRL", "C", "CTRL SHIFT", "C"))
  if not user_binds("SUPER + V") then
    o.universal_paste = universal("CTRL", "V", "CTRL SHIFT", "V")
    rebind("SUPER + V", "Universal paste", o.universal_paste)
  end
  rebind("SUPER + X", "Universal cut", send("CTRL", "X"))
end
