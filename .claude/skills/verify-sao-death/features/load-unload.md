# Load and unload

The plugin can be loaded and unloaded at any time, also during a shatter, without harm to the session.

## Sub-features

- `load-command` load with `hyprctl plugin load`.
- `load-config` load from the Hyprland config.
- `unload-mid-shatter` unload while shards are flying.
- `reload` load again after an unload.

## How to get to it (user POV)

- `hyprctl plugin load <path>` and `hyprctl plugin unload <path>`.
- `hl.plugin.load("<path>")` in the Hyprland config, see the plugin's README.

## Driving it with verify.sh

Preconditions: baseline, then `$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 5000 } } })'`. `D` is `VERIFY_DIR`, by default `/tmp/verify-sao-death`, and `SO=$D/build/sao-death.so`.

- **Unload mid-shatter.** `$V window victim`, `$V run hyprctl dispatch 'hl.dsp.window.close()'`, `sleep 1.2`, `$V shot load-mid`, `$V run hyprctl plugin unload $SO`, `$V shot load-unloaded`. The first shot is above 0.1, the second about 0. `$V run hyprctl plugin list` prints `no plugins loaded`.
- **Close while unloaded.** Open and close a window, then `$V film load-off`. Every value is about 0.
- **Load by command.** `$V run hyprctl plugin load $SO`, set the duration to 2000, open and close a window, then `$V film load-on`. It goes above 0.1.
- **Load from the config.** Unload, add the lines below to `$D/hyprland.lua`, then `$V run hyprctl reload`. `plugin list` shows sao-death, `getoption plugin:sao_death:duration` prints `int: 1500`, and a closed window shatters.

  ```lua
  hl.plugin.load("/tmp/verify-sao-death/build/sao-death.so")
  if hl.get_config("plugin.sao_death.duration") ~= nil then
      hl.config({ plugin = { sao_death = { duration = 1500 } } })
  end
  ```
- **Proof.** `$V doctor` still prints `ok` with the same pid as after `up`.

## Gotchas

- `$V doctor` fails while the plugin is unloaded. That is expected.
- A load gives `duration` its default again.
- Only ever load the scratch build in `$D/build`.
