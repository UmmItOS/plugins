# Red shatter

A window killed with `hyprctl kill` breaks in the same way as a closed one, but in red.

## Sub-features

- `kill-click` run `hyprctl kill`, then click a window.

## How to get to it (user POV)

- Run `hyprctl kill` in a terminal or from a keybind. The next click kills the window under the pointer.

## Driving it with verify.sh

Preconditions: baseline, then `$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 2000 } } })'`.

- **Before.** `$V window victim && $V shot kill-before`.
- **Point at the window.** `$V run hyprctl dispatch 'hl.dsp.cursor.move({ x = 640, y = 360 })'`.
- **Kill it.** `$V run hyprctl kill && $V run wlrctl pointer click left && $V film kill`. `blue-red` goes below -0.1 and returns to about 0.
- **Proof.** Look at `kill-sheet.png`: red shards. `$V run hyprctl clients -j` prints `[]`.

## Gotchas

- `hl.dsp.window.kill()` is a different path and shatters blue. It does not prove this feature.
- `hyprctl kill` outside `$V run` puts the user's real desktop in kill mode. The user can leave it with Escape.
