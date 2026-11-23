-- Flying pigs (pig mode), from omarchy-critters.
-- While pig mode is on, every plain left click also launches a winged pig from
-- the cursor. The click is non-consuming, so apps still receive it normally.
-- Toggle with SUPER + CTRL + ALT + P.

local home = os.getenv("HOME") or ""
local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")
local pig_flag = state .. "/flying-pigs/enabled"
local pig_mode = home .. "/.config/omarchy/plugins/critters.flying-pigs/pig-mode"

hl.bind("mouse:272", function()
  local f = io.open(pig_flag, "r")
  if not f then return end
  f:close()
  local pos = hl.get_cursor_pos()
  if not pos then return end
  hl.exec_cmd(string.format(
    "omarchy-shell -q shell summon critters.flying-pigs '{\"x\":%d,\"y\":%d}'",
    math.floor(pos.x), math.floor(pos.y)))
end, { non_consuming = true, description = "Flying pig" })

o.bind("SUPER + CTRL + ALT + P", "Toggle pig mode", pig_mode .. " toggle")
