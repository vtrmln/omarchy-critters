# omarchy-critters

*Made with love for Rosemarie.* 🐖🪽🪿

Two silly desktop companions for [Omarchy](https://omarchy.org/) (Hyprland + the
Quickshell-based Omarchy shell):

- **Flying pigs**: while pig mode is on, every left click launches a little
  winged pig that flaps up and away from the cursor. Clicks still reach the app.
- **The goose**: a pixel-art goose stands on the top edge of the window you're
  typing in.
  - **walk** mode: it takes a step on every key press and runs when you type
    fast (try speech-to-text).
  - **follow** mode: it walks (or runs) to the x position of your text cursor.
  - When you stop typing it fidgets, flaps out a *HONK!* every 25 s, and falls
    asleep after 2 minutes.

| Keys | Action |
|---|---|
| `SUPER + CTRL + ALT + P` | pig mode on / off |
| `SUPER + CTRL + ALT + G` | goose: off → walk → follow → off |

## Install

Requirements: Omarchy with Hyprland 0.56+ (Lua config), `g++` and `make`
(for follow mode), and the Hyprland headers (shipped with the Arch package).

```bash
git clone https://github.com/vtrmln/omarchy-critters.git && cd omarchy-critters
./install.sh          # the flying pigs and the goose
./install.sh pigs     # or only the pigs
./install.sh goose    # or only the goose
```

Tested on Omarchy 4.5 with Hyprland 0.56.2 on one machine. It's shared as-is:
it only touches your user config, and `./uninstall.sh` takes it all out again.

Re-run `./install.sh` after pulling changes. Installing one critter never removes the other.
`./uninstall.sh` removes everything; `./uninstall.sh pigs` or `./uninstall.sh goose` removes just one.

## What gets installed

| Path | What |
|---|---|
| `~/.config/omarchy/plugins/critters.flying-pigs/` | shell plugin: pig overlay + `pig-mode` toggle |
| `~/.config/omarchy/plugins/critters.goose/` | shell plugin: goose + sprites + `goose-mode` toggle |
| `~/.config/hypr/critters/*.lua` | Hyprland side: click hook, key hook, keybindings |
| one `require(...)` line per critter in `~/.config/hypr/bindings.lua` | loads the above |
| `~/.local/share/omarchy-critters/` | goose only: `hypr-caret.so` and its source |
| `~/.config/omarchy/hooks/post-update.d/rebuild-hypr-caret` | goose only: rebuilds `hypr-caret` after `omarchy update` |

State lives in `~/.local/state/{flying-pigs,goose}/`.

## How it works

- **Pigs**: a non-consuming `mouse:272` bind reads the cursor position inside
  Hyprland (`hl.get_cursor_pos()`) and summons the `critters.flying-pigs` shell
  plugin, which draws pigs on a click-through overlay.
- **Goose, walk mode**: a Lua listener on `input.keyboard.key` posts a
  `custom>>goose-step` IPC event per key press (only while goose mode is on,
  and never *which* key). The `critters.goose` shell plugin listens through
  Quickshell's Hyprland module and draws the goose in a small click-through
  layer window that follows it, so idle animations don't redraw the whole screen.
- **Goose, follow mode**: Wayland gives no app access to another app's text
  cursor, but the compositor knows it: apps report it for input-method popups.
  `hyprland-plugin/hypr-caret` is a tiny Hyprland plugin that posts that
  rectangle as a `caret>>x,y,w,h` IPC event (window-local, position only, no
  text). Where no caret is reported, follow mode behaves like walk mode.
  Hyprland plugins must match the running Hyprland exactly; the post-update hook
  rebuilds it, and a mismatched build refuses to load with a notification.

Handy commands:

```bash
omarchy-shell goose status        # where the goose is and what it's doing
omarchy-shell goose honk          # HONK
goose-mode status                 # off | walk | follow   (script in the plugin folder)
```

## Credits

Goose sprites: "Cobra-Chicken" by duckhive, <https://duckhive.itch.io/goose>, CC0.
Pig and wing: the 🐖 and 🪽 emoji, drawn from the Noto Color Emoji font that Omarchy
already installs (no image files are bundled).

## License

MIT, see [LICENSE](LICENSE). The goose sprites keep their own CC0 license.
