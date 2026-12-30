---
name: check-sao-death-window-settings
description: Model-checks (TLA+) that sao-death hands a window's no_anim setting back after a close, in every order of close, reopen, frame, set_prop, rule change and unload. Use when a change touches onClose, restoreAnimations, onRenderStage, damageThenForgetFinishedDeaths, PLUGIN_EXIT or anything that uses noAnim() in sao-death/main.cpp, and after a Hyprland update.
---

# Check that sao-death hands window settings back

**Promise.** When sao-death is done with a closed window, that window's animation setting is what the user's settings say.

**Harm.** Apps that hide to the tray show the same window again later. If the promise breaks, that window has lost its animations, and nothing tells the user why.

To stop Hyprland's own closing animation, `onClose` sets `no_anim` at `PRIORITY_SET_PROP`, the slot that the user's own `set_prop` uses. `restoreAnimations` empties that slot at the next `RENDER_POST`, or on unload.

## Run

From the repo root:

```sh
.claude/skills/check-sao-death-window-settings/check.sh    # the model, a few seconds
.claude/skills/check-sao-death-window-settings/replay.sh   # the real plugin, about 15 seconds
```

Run both after a change to the covered code. `check.sh` tries every order but reads only the model. `replay.sh` tries three orders but runs the real code, in the disposable instances of the `verify-sao-death` skill.

| Output | Meaning |
|---|---|
| `ok` | The result is the expected one. For a `KNOWN BUG` line that means the bug is still there |
| `CHANGED` | A result differs from the expected one, exit 1 |
| `STALE` | The covered code or Hyprland changed since the last sync, exit 3. The `ok` lines describe the old code |

## The three properties

| Name in `HandBack.tla` | In plain words |
|---|---|
| `SettingSurvives` | Once the plugin lets go of a window, its `no_anim` is what the user's settings say |
| `ReopenAnimates` | A window that comes back plays its opening animation, unless the user turned it off |
| `OneClosingEffect` | A window that shatters does not also play Hyprland's closing animation |

All three hold in `usual.cfg`. `full.cfg` adds the triggers of the two known bugs, and only `OneClosingEffect` holds there.

## Known bugs

Both were replayed on the real plugin with Hyprland 0.57.2. They are open. Do not change a property or the model to hide them.

1. **The user's own `set_prop` is lost.** A window rule sets `no_anim`. The user turns animations back on for one window with `set_prop no_anim 0`. The window hides and shatters. At the next frame `restoreAnimations` empties the slot, and the user's `0` goes with it. The window comes back without animations.
2. **A window that comes back at once skips its opening animation.** The window hides and shatters, and shows again before the next frame is done. That frame runs `frameTick()` first, which sees the plugin's `no_anim` and jumps to the end of the animation. `RENDER_POST` hands the setting back only after that.

When one is fixed: update the model to the new code, change its row in `check.sh` and its line in `replay.sh` to the good result, and remove it here.

## When the check is stale

`check.sh` prints the diff of the covered code since the sync commit. For each change:

1. Find the action in `HandBack.tla` that names the changed function. Each action's comment names its code.
2. Make the action describe the new code. Work from the code, before you rerun. What runs in one Hyprland callback is one step.
3. Add an action for new code that touches `noAnim()`, `windowWithOurNoAnim` or the listeners.
4. Run `check.sh` and `replay.sh`.
5. Only when the model describes the code at the new commit, set the sync commit below to that commit. For a Hyprland update, read the Hyprland functions below at the new tag first, then set the version.

If the change has no effect on the model, such as a comment or a rename, say so and do only step 5.

## When a result changed

Read the result with the `/statechart` skill, on `HandBack.tla` with `usual.cfg` or `full.cfg`. It gives the shortest path to each broken promise in plain words. For a chart of a passing model, use a copy of the config with `Windows = {w1}`, which keeps the chart small.

Then walk the path through the code:

- **Every step can happen:** it is a bug in the change. Report the steps, and add the path to `replay.sh` if a window can be driven through it.
- **A step cannot happen:** the model is wrong. Fix that action, and say which code rules the step out.
- **`replay.sh` changed but `check.sh` did not:** the model does not describe the code. Trust the replay.
- **A self-test row changed:** the check can no longer fail for that reason. Fix the model before you trust any `ok`.

## Coverage

- Sync commit: `8fbe0f8`
- Hyprland: `0.57.2`
- `sao-death/main.cpp`: `onClose`, `restoreAnimations`, `restoreAnimationsAndDamage`, `damageThenForgetFinishedDeaths`, `onRenderStage`, `PLUGIN_EXIT`. `check.sh` compares the whole file except `CShatterPassElement`, so new code also counts.
- Hyprland: `CWindow::unmapWindow`, `CWindow::mapWindow`, `IHyprRenderer::renderMonitor`, `handleUpdate` in `AnimationManager.cpp`, `COverridableVar`, `parsePropTrivial`, `CRuleEngine::updateAllRules`, `CPluginSystem::unloadPlugin`.

## Bounds and assumptions

- Two windows, and any number of steps. TLC visits every reachable state.
- Hyprland handles events on one thread, so no two callbacks overlap.
- `animations:enabled` stays on. Changing it at runtime is not in the model.
- `set_prop` reaches only windows on screen, as in Hyprland 0.57.2.

Not covered: the shader and the shard drawing, the red or blue choice (`killedPid`), memory and GL lifetime, how long a shatter lasts, and other plugins that also set `no_anim`.

Tool: TLC 1.7.4, pinned by checksum. `check.sh` downloads it if it is missing. It needs Java 11 or later.
