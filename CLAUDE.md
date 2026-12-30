# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Hyprland plugins in C++. Each folder is one plugin with its own `Makefile` and `README.md`, and has a row in the table of the root `README.md`. There is one plugin so far, `sao-death`: closed windows shatter, blue for a normal close and red for `hyprctl kill`.

## Commands

```sh
make -C sao-death    # build sao-death.so against the installed Hyprland headers
.claude/skills/check-sao-death-window-settings/check.sh     # model check, seconds
.claude/skills/check-sao-death-window-settings/replay.sh    # the same promises on the real plugin
.claude/skills/verify-sao-death/verify.sh up                # start a headless Hyprland with the plugin
```

There is no linter and no unit test suite. To test one feature, run `verify.sh up`, follow one file in `.claude/skills/verify-sao-death/features/`, then run `verify.sh down`. Read that skill first.

The user's own desktop may have the plugin loaded. Test only through `verify.sh`, never with a plain `hyprctl`, `grim` or `wlrctl`.

A plugin loads only into the exact Hyprland build it was compiled against, so rebuild after every Hyprland update. The code uses Hyprland's internal headers, not a stable API. When behavior depends on what Hyprland does around a callback, read the Hyprland source at the installed tag.

## How sao-death works

`main.cpp` holds the state and Hyprland hooks, `shaders.hpp` the whole visual effect. All callbacks run on Hyprland's one thread.

1. `window.kill` stores the pid of the clicked window. This is how `onClose` later chooses red.
2. `window.close` runs `onClose`, which takes a snapshot of the window as a monitor-sized framebuffer and adds an `SDeath`. It also sets the window's `no_anim` so that Hyprland does not play its own closing animation. Hyprland reads `no_anim` right after this event, in the same call.
3. At `RENDER_POST_WINDOWS`, each death on that monitor adds a `CShatterPassElement` to the render pass. It is skipped for captures and snapshots.
4. At `RENDER_POST`, `no_anim` is handed back, the monitor is damaged so that the next frame comes, and finished deaths are removed.

The hand-back in step 4 matters because an app that hides to the tray shows the same window object again later. `PLUGIN_EXIT` must hand it back too. Changes here need `check.sh` and `replay.sh`; the `check-sao-death-window-settings` skill explains their output and lists two known, open bugs.

There is no vertex buffer. The vertex shader builds every shard from `gl_VertexID` and the `grid`, `seed` and `t` uniforms, so the draw call's vertex count (`COLS * ROWS * 6`) must match the shader's two triangles per cell. Snapshot colors are premultiplied.
