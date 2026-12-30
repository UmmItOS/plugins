# Opt-outs

Some windows keep Hyprland's own closing behaviour and do not shatter.

## Sub-features

- `opt-no-anim` windows with the `no_anim` rule.
- `opt-no-screen-share` windows with the `no_screen_share` rule.
- `opt-animations-off` every window while `animations:enabled` is false.

## How to get to it (user POV)

- Add a window rule to the Hyprland config, then close a window that matches.
- Turn animations off, then close any window.

## Driving it with verify.sh

Preconditions: baseline, then `$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 2000 } } })'`.

- **no_anim.** `$V run hyprctl eval 'hl.window_rule({ name = "v1", match = { title = "quiet" }, no_anim = true })'`, `$V window quiet`, `$V run hyprctl dispatch 'hl.dsp.window.close()'`, `$V film opt-quiet`. Every `blue-red` is about 0.
- **no_screen_share.** `$V run hyprctl eval 'hl.window_rule({ name = "v2", match = { title = "secret" }, no_screen_share = true })'`, then the same with `secret`. Every value is about 0.
- **Animations off.** `$V run hyprctl eval 'hl.config({ animations = { enabled = false } })'`, then the same with `plain`. Every value is about 0.
- **Control.** `$V run hyprctl eval 'hl.config({ animations = { enabled = true } })'`, then the same with `plain`. `blue-red` goes above 0.1.

## Gotchas

- Without the control, a broken plugin passes this feature.
- `no_screen_share` blacks the open window out in screenshots. That is Hyprland, not the plugin.
- Menus and tooltips of X11 apps are also skipped. This map does not cover them.
