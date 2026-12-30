# sao-death

A Hyprland plugin: closed windows shatter like in Sword Art Online. Blue for a normal close, red for `hyprctl kill`.

![A window shatters into blue polygons, then another into red ones](demo.gif)

## Usage

Written for Hyprland 0.57.2. Run `make` again after every Hyprland update.

```sh
make
hyprctl plugin load "$PWD/sao-death.so"
hyprctl plugin unload "$PWD/sao-death.so"
```

To load it at login and change its length (milliseconds, default 1100), add this to the Hyprland config:

```lua
hl.plugin.load("/path/to/sao-death.so")
if hl.get_config("plugin.sao_death.duration") ~= nil then
    hl.config({ plugin = { sao_death = { duration = 1500 } } })
end
```

Windows with the `no_anim` or `no_screen_share` rule do not shatter.
