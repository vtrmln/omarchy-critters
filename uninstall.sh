#!/bin/bash
# Remove omarchy-critters from the current user's config.
#   ./uninstall.sh          the flying pigs and the goose
#   ./uninstall.sh pigs     only the flying pigs
#   ./uninstall.sh goose    only the goose
set -uo pipefail

share="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-critters"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
plugins="$HOME/.config/omarchy/plugins"
hypr="$HOME/.config/hypr"
bindings="$hypr/bindings.lua"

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

[[ -f $bindings ]] && cp "$bindings" "$bindings.bak.$(date +%s)"

if ((pigs)); then
  "$plugins/critters.flying-pigs/pig-mode" off >/dev/null 2>&1
  omarchy plugin disable critters.flying-pigs >/dev/null 2>&1
  [[ -f $bindings ]] && sed -i '/require("hypr.critters.flying_pigs")/d' "$bindings"
  rm -rf "$plugins/critters.flying-pigs" "$hypr/critters/flying_pigs.lua" "$state/flying-pigs"
fi

if ((goose)); then
  "$plugins/critters.goose/goose-mode" off >/dev/null 2>&1
  omarchy plugin disable critters.goose >/dev/null 2>&1
  [[ -f $bindings ]] && sed -i '/require("hypr.critters.goose")/d' "$bindings"
  hyprctl plugin unload "$share/hypr-caret.so" >/dev/null 2>&1
  rm -rf "$plugins/critters.goose" "$hypr/critters/goose.lua" "$state/goose" "$share" \
    "$HOME/.config/omarchy/hooks/post-update.d/rebuild-hypr-caret"
fi

# With neither left, drop the shared bits too.
if [[ -f $bindings ]] && ! grep -q 'require("hypr.critters.' "$bindings"; then
  sed -i '/^-- omarchy-critters/d' "$bindings"
  rm -rf "$hypr/critters"
fi

hyprctl reload >/dev/null 2>&1
omarchy-shell shell rescanPlugins >/dev/null 2>&1

case ${1:-all} in
  all) echo "omarchy-critters removed." ;;
  *) echo "omarchy-critters: ${1} removed." ;;
esac
