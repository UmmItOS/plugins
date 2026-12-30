# Blue shatter

A window that closes normally breaks into blue polygons that drift apart, float up and fade out.

## Sub-features

- `close-request` the user closes the window.
- `close-exit` the app exits by itself.
- `close-dispatch-kill` the kill dispatcher, which is also blue.

## How to get to it (user POV)

- Close the window with a keybind or `hyprctl dispatch 'hl.dsp.window.close()'`.
- Quit the app from inside, or let it end.
- Use a keybind on `hl.dsp.window.kill()`.

## Driving it with verify.sh

Preconditions: baseline, then `$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 2000 } } })'`.

- **Before.** `$V window victim && $V shot close-before`. A light grey window fills the screen.
- **Close request.** `$V run hyprctl dispatch 'hl.dsp.window.close()' && $V film close`. `blue-red` goes above 0.1 and returns to about 0.
- **App exit.** `$V window victim`, then `kill $($V run hyprctl clients -j | jq '.[0].pid')`, then `$V film close-exit`. Same result.
- **Kill dispatcher.** `$V window victim`, then `$V run hyprctl dispatch 'hl.dsp.window.kill()'`, then `$V film close-dispatch`. Same result, and blue.
- **Proof.** Look at `close-sheet.png`: a cracked window, then flying shards, then an empty screen. `$V run hyprctl clients -j` prints `[]`.

## Gotchas

- The first frame can still show the whole window. Judge the peak, not frame 01.
