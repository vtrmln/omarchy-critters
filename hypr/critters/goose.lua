-- Goose mode, from omarchy-critters.
-- While goose mode is on, every key press sends Hyprland a "goose-step" event
-- (never which key) and the critters.goose shell plugin moves the goose.
-- In follow mode it also uses the hypr-caret plugin's "caret" events to walk
-- to the text cursor's x position.
-- SUPER + CTRL + ALT + G cycles off → walk → follow → off.

local home = os.getenv("HOME") or ""
local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")
local goose_flag = state .. "/goose/enabled"
local goose_mode = home .. "/.config/omarchy/plugins/critters.goose/goose-mode"
local caret_plugin = home .. "/.local/share/omarchy-critters/hypr-caret.so"

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close() end
  return f ~= nil
end

_G.goose_enabled = exists(goose_flag)

-- Caret positions for follow mode. Loading twice is harmless; a build for a
-- different Hyprland version refuses to load and shows a notification.
if exists(caret_plugin) then pcall(hl.plugin.load, caret_plugin) end

local goose_down = {}
hl.on("input.keyboard.key", function(keycode, _, state)
  if state == 1 then
    -- Some keyboards report a press twice; count each key once until released.
    if goose_down[keycode] then return end
    goose_down[keycode] = true
    if _G.goose_enabled then hl.dispatch(hl.dsp.event("goose-step")) end
  else
    goose_down[keycode] = nil
  end
end)

o.bind("SUPER + CTRL + ALT + G", "Cycle goose mode (off, walk, follow)", goose_mode .. " cycle")
