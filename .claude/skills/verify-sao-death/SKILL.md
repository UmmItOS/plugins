---
name: verify-sao-death
description: Drives the sao-death Hyprland plugin in a headless, disposable Hyprland and captures screenshots that prove the shatter effect. Use after any change to sao-death/, after a Hyprland update, or when asked to test, verify or screenshot the plugin.
---

# Verify sao-death

The surface is a Hyprland compositor with the plugin loaded: windows close, and the screen shows shards. `verify.sh` runs a nested Hyprland inside a headless `cage`, with its own runtime dir, HOME and plugin build. Nothing appears on the user's screen.

**The user's own session probably has this plugin loaded.** So:

- Send every `hyprctl`, `grim` and `wlrctl` through `verify.sh run`. Without it they act on the live desktop.
- Never use `ydotool` or `dotool`. They type into the real seat.
- Do not load, unload or rebuild `sao-death/sao-death.so` for a check. `verify.sh` builds a scratch copy.

Needs: `cage`, `kitty`, `grim`, `wlrctl`, `jq`, ImageMagick, a C++ compiler, the Hyprland headers, and a GPU render node.

Commands below run from the repo root. Shell variables do not survive between tool calls, so set `V` in each one:

```sh
V=.claude/skills/verify-sao-death/verify.sh
```

## Launch

```sh
$V up
```

Builds the plugin, starts the instance, waits until a screenshot works, loads the plugin and runs the doctor. It is ready when the last line starts with `ok: pid`. It refuses to start over an existing instance.

`verify.sh` is safe to run side by side. Give each instance its own `VERIFY_DIR=/tmp/<short-name>`; the path can have at most 21 characters. Its evidence goes to `/tmp/<short-name>-evidence`. Run independent features in parallel this way.

## Doctor

```sh
$V doctor
```

Read-only. Fails if the instance is dead, the plugin is not loaded, the config has errors, or the source changed since `up`. After a source change: `$V down && $V up`.

## Drive

| Command | Does |
|---|---|
| `$V window TITLE [COLOR]` | Opens a kitty window and waits until it is mapped |
| `$V run CMD...` | Runs a command inside the instance |
| `$V shot NAME` | Saves one screenshot |
| `$V film NAME [SECONDS]` | Saves screenshots for SECONDS (default 3), then a contact sheet |

A normal close, slowed down enough to photograph:

```sh
$V run hyprctl eval 'hl.config({ plugin = { sao_death = { duration = 2000 } } })'
$V window victim
$V shot close-before
$V run hyprctl dispatch 'hl.dsp.window.close()'
$V film close
```

`shot` and `film` print `blue-red`, the mean blue minus the mean red of the frame. Near 0: no shatter. Above 0.1 at the peak: a blue shatter. Below -0.1: a red one.

Recipes for each feature are in [features/](features/README.md).

## Evidence

Files go to `/tmp/verify-sao-death-evidence/`, or to `VERIFY_EVIDENCE` if it is set.

- Close windows the way a user does. Do not call plugin functions or add test hooks to it.
- Capture the window before the close, the shatter, and the empty screen after it.
- Open the contact sheet and look at it. `blue-red` proves the colour, not the shape of the shards.
- When the claim is "does not shatter", also film a normal window in the same instance as a control.
- End with `$V doctor`. A plugin bug can crash the compositor after the last good frame.

## Cleanup

```sh
$V down
```

Stops the process group that `up` started and removes its directory. The evidence stays. Run it after failed runs too.

## Limits

- One 1280x720 output at scale 1. Other scales, rotated or multiple monitors, and X11 windows are not covered.
- `cage-xdg6.c` makes cage 0.3.1 offer the `xdg_wm_base` version that Hyprland needs. If `up` fails after an update of either, read `/tmp/verify-sao-death/cage.log` first.
