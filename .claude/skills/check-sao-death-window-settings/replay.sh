#!/usr/bin/env bash
# Replays the model's paths on the real plugin, in disposable instances from the verify-sao-death skill.
# Exit: 0 as expected, 1 a result changed, 2 could not run.
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
V=$HERE/../verify-sao-death/verify.sh
TMP=$(mktemp -d /tmp/replay.XXXX)
trap 'rm -rf "$TMP"' EXIT

hypr() { timeout 5 "$V" run hyprctl "$@"; }
say() { timeout 2 sh -c "echo $1 >$VERIFY_DIR/fifo"; }
setting() { hypr getprop "$WINDOW" no_anim; }
eval_ok() { [ "$(hypr eval "$1")" = ok ] || echo "eval failed: $1"; }

# $1 no_anim rule for the test window
start() {
    "$V" up >/dev/null || return 1
    mkfifo "$VERIFY_DIR/fifo"
    eval_ok "hl.window_rule({ name = 'tray', match = { class = 'Tray' }, float = true, no_anim = $1 })"
    hypr dispatch "hl.dsp.exec_cmd('python3 $HERE/tray.py $VERIFY_DIR/fifo')" >/dev/null
    for _ in $(seq 50); do
        WINDOW=address:$(hypr clients -j | jq -r '.[0].address // empty')
        [ "$WINDOW" != address: ] && sleep 1 && return
        sleep 0.1
    done
    echo "test window did not open"
    return 1
}

# Mean brightness 0.35 s into a 3 s opening animation: about 0.13 if it plays, 0.26 if it was skipped.
opening() {
    sleep 0.35
    "$V" run grim "$VERIFY_DIR/shot.png"
    magick "$VERIFY_DIR/shot.png" -format '%[fx:mean<0.2?1:0]' info: | sed 's/1/plays/;s/0/skipped/'
}

slow_opening() {
    eval_ok "hl.animation({ leaf = 'windowsIn', enabled = true, speed = 30, bezier = 'default', style = 'popin 5%' })"
    eval_ok "hl.animation({ leaf = 'fadeIn', enabled = true, speed = 30, bezier = 'default' })"
}

expect() { [ "$2" = "$3" ] && echo "ok  $1: $2" || echo "CHANGED  $1: expected $3, now $2"; }

tray() {
    start false || return
    eval_ok "hl.config({ plugin = { sao_death = { duration = 3000 } } })"
    say hide; sleep 0.5; say show; sleep 0.5 # back while its shards still fly
    expect "no_anim after hide and show" "$(setting)" false
}

known_1() {
    start true || return
    hypr dispatch "hl.dsp.window.set_prop({ prop = 'no_anim', value = '0', window = '$WINDOW' })" >/dev/null
    expect "no_anim after the user turned it off" "$(setting)" false
    say hide; sleep 0.5; say show; sleep 0.5
    expect "KNOWN BUG 1, no_anim after hide and show" "$(setting)" true
}

known_2() {
    start false || return
    eval_ok "hl.config({ plugin = { sao_death = { duration = 100 } } })"
    slow_opening
    say hide; sleep 0.6; say show
    expect "opening animation after hide and show" "$(opening)" plays
    local result
    for _ in 1 2 3 4; do # a race: a frame that is done in between hides the bug
        sleep 3
        say blink
        result=$(opening)
        [ "$result" = plays ] || break
    done
    expect "KNOWN BUG 2, opening animation after a quick hide and show" "$result" skipped
}

n=0
for t in tray known_1 known_2; do
    n=$((n + 1)) # the path must stay short, see verify.sh
    (export VERIFY_DIR=$TMP/$n; $t; "$V" down >/dev/null) >"$TMP/$n.txt" 2>&1 &
done
wait
cat "$TMP"/*.txt
! grep -qv '^ok\|^CHANGED' "$TMP"/*.txt || exit 2
! grep -q '^CHANGED' "$TMP"/*.txt
