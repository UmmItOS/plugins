# sao-death verification map

The maintained list of what a user can see sao-death do. Read this, then follow the matching file.

## Baseline preconditions

- `$V up` printed `ok: pid`, where `V=.claude/skills/verify-sao-death/verify.sh`.
- No windows are open: `$V run hyprctl clients -j` prints `[]`.
- Never drive an instance that this run did not start.

## Driving conventions

- Recipes set `duration` to 2000 so that `film` gets several frames. The default is 1100.
- Features do not depend on each other. Run them in parallel, each with its own `VERIFY_DIR`.
- Expected values are for the default window colour of `$V window`.

## Proof and skip reporting

- Keep the frames, the contact sheet and the printed `blue-red` values.
- Name the feature ID and the entry point with each artifact.
- If a path cannot be reached, report the command and what failed. Do not report it as verified through another path.

## Feature entry contract

An H1 and one paragraph, then four H2s in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with verify.sh`, `Gotchas`.

## Features

- [Blue shatter](close.md): a window closes normally.
- [Red shatter](kill.md): a window is killed with `hyprctl kill`.
- [Duration](duration.md): the length setting, its default and its limits.
- [Opt-outs](opt-outs.md): windows that must not shatter.
- [Load and unload](load-unload.md): by command, from the config, and in the middle of a shatter.
