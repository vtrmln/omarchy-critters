#!/bin/bash
# Install (or update) omarchy-critters for the current user. Safe to re-run.
#   ./install.sh          the flying pigs and the goose
#   ./install.sh pigs     only the flying pigs
#   ./install.sh goose    only the goose
# Installing one never removes the other; use ./uninstall.sh for that.
# Only touches user config: ~/.config/omarchy/plugins, ~/.config/hypr,
# ~/.config/omarchy/hooks and ~/.local/share/omarchy-critters.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
share="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-critters"
plugins="$HOME/.config/omarchy/plugins"
hypr="$HOME/.config/hypr"
bindings="$hypr/bindings.lua"
hook="$HOME/.config/omarchy/hooks/post-update.d/rebuild-hypr-caret"
header="-- omarchy-critters (https://github.com/vtrmln/omarchy-critters)"

pigs=0
goose=0
case ${1:-all} in
  all) pigs=1 goose=1 ;;
  pigs | pig) pigs=1 ;;
  goose) goose=1 ;;
  *)
    sed -n '3,5p' "$0" >&2
    exit 1
    ;;
esac

say() { printf '\033[1m→ %s\033[0m\n' "$*"; }

# Add `require("hypr.critters.<module>")` to bindings.lua unless it's there.
add_require() {
  local line="require(\"hypr.critters.$1\") -- $2"
  if ! grep -q "require(\"hypr.critters.$1\")" "$bindings"; then
    grep -qxF -e "$header" "$bindings" || printf '\n%s\n' "$header" >>"$bindings"
    echo "$line" >>"$bindings"
  fi
}

mkdir -p "$plugins" "$hypr/critters"
touch "$bindings"
cp "$bindings" "$bindings.bak.$(date +%s)"
# Older installs kept these as inline blocks in bindings.lua.
sed -i '/^-- >>> Flying pigs/,/^-- <<< Flying pigs/d; /^-- >>> Goose/,/^-- <<< Goose/d' "$bindings"

if ((pigs)); then
  say "Flying pigs"
  rm -rf "${plugins:?}/critters.flying-pigs"
  cp -r "$repo/shell-plugins/critters.flying-pigs" "$plugins/"
  chmod +x "$plugins/critters.flying-pigs/pig-mode"
  cp "$repo/hypr/critters/flying_pigs.lua" "$hypr/critters/"
  add_require flying_pigs "flying pigs: SUPER+CTRL+ALT+P"
fi

if ((goose)); then
  say "Goose"
  rm -rf "${plugins:?}/critters.goose"
  cp -r "$repo/shell-plugins/critters.goose" "$plugins/"
  chmod +x "$plugins/critters.goose/goose-mode"
  cp "$repo/hypr/critters/goose.lua" "$hypr/critters/"
  add_require goose "goose: SUPER+CTRL+ALT+G"

  say "hypr-caret Hyprland plugin (caret positions for goose follow mode)"
  mkdir -p "$share/src"
  cp "$repo"/hyprland-plugin/hypr-caret/{main.cpp,Makefile} "$share/src/"
  if make -s -C "$share/src" clean all; then
    # Replace by rename: the running Hyprland may still have the old file mapped.
    cp "$share/src/hypr-caret.so" "$share/hypr-caret.so.new"
    mv -f "$share/hypr-caret.so.new" "$share/hypr-caret.so"
    pacman -Q hyprland >"$share/built-for" 2>/dev/null || true
  else
    echo "   build failed: follow mode will fall back to walk (needs g++ and Hyprland headers)" >&2
  fi
  mkdir -p "$(dirname "$hook")"
  cp "$repo/hooks/post-update/rebuild-hypr-caret" "$hook"
  chmod +x "$hook"
fi

omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
# The pig overlay stays loaded and only draws on click; the goose plugin is
# enabled and disabled by goose-mode.
((pigs)) && { omarchy plugin enable critters.flying-pigs >/dev/null 2>&1 || true; }

hyprctl reload >/dev/null
sleep 1
# Swap in the freshly built plugin now rather than at next login. Hyprland only
# (re)loads config plugins when the config's plugin list changes, so do it here.
if ((goose)) && [[ -f $share/hypr-caret.so ]]; then
  hyprctl plugin unload "$share/hypr-caret.so" >/dev/null 2>&1 || true
  hyprctl plugin load "$share/hypr-caret.so" >/dev/null 2>&1 || echo "   could not load hypr-caret now; it loads at next login" >&2
fi
errors=$(hyprctl configerrors)
if [[ -n ${errors//[[:space:]]/} ]]; then
  echo "Hyprland config errors:" >&2
  echo "$errors" >&2
  exit 1
fi

say "Done"
((pigs)) && echo "   SUPER + CTRL + ALT + P   pig mode on/off"
((goose)) && echo "   SUPER + CTRL + ALT + G   goose: off → walk → follow → off"
exit 0
