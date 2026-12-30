# Duration

`plugin:sao_death:duration` sets the length of the effect in milliseconds.

## Sub-features

- `duration-default` 1100 when not set.
- `duration-set` a new value applies to the next closed window.
- `duration-range` values outside 100 to 10000 are rejected.

## How to get to it (user POV)

- Set it with `hl.config` in the Hyprland config, see the plugin's README.
- Set it at runtime with `hyprctl eval`.

## Driving it with verify.sh

Preconditions: baseline, with `duration` not yet changed.

- **Default.** `$V run hyprctl getoption plugin:sao_death:duration` prints `int: 1100` and `set: false`.
- **Time it.** Open a window, close it, and take timed shots:

  ```sh
  $V window victim; s=$(date +%s%3N); $V run hyprctl dispatch 'hl.dsp.window.close()'
  for i in $(seq 10 25); do echo "+$(($(date +%s%3N) - s))ms $($V shot duration-$i)"; sleep 0.15; done
  ```

  `blue-red` is back to about 0 near 1100 ms.
- **Set.** `$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 3000 } } })'`, then time it again. It now ends near 3000 ms.
- **Reject.** The same `eval` with `duration = 50` prints `less than the minimum of 100`, and `getoption` still prints `int: 3000`.

## Gotchas

- The last part of the fade is too faint to measure, so `blue-red` can reach 0 up to 300 ms early.
- After a rejected value, `$V doctor` reports a config error. `$V run hyprctl reload` clears it, and also drops values set with `eval`.
