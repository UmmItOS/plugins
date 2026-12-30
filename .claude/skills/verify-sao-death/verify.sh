#!/usr/bin/env bash
# Drives sao-death in a headless, disposable Hyprland. Never touches the live session.
# Usage: verify.sh up | doctor | run CMD... | window TITLE [COLOR] | shot NAME | film NAME [SECONDS] | down
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC=$(cd "$HERE/../../../sao-death" && pwd)
DIR=${VERIFY_DIR:-/tmp/verify-sao-death}
EVIDENCE=${VERIFY_EVIDENCE:-$DIR-evidence}

die() { echo "verify: $*" >&2; exit 1; }

clean_env() {
    env -i PATH="$PATH" LANG=C.UTF-8 HOME="$DIR/home" XDG_RUNTIME_DIR="$DIR/run" \
        DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent "$@"
}

nested() {
    local sig sock
    sig=$(ls "$DIR/run/hypr" 2>/dev/null | head -1)
    [ -n "$sig" ] || die "no instance in $DIR, run: verify.sh up"
    sock=$(sed -n 2p "$DIR/run/hypr/$sig/hyprland.lock" 2>/dev/null || true)
    clean_env HYPRLAND_INSTANCE_SIGNATURE="$sig" WAYLAND_DISPLAY="$sock" "$@"
}

alive() { [ -f "$DIR/pid" ] && kill -0 "$(cat "$DIR/pid")" 2>/dev/null; }

wait_for() {
    for _ in $(seq 100); do ("$@") >/dev/null 2>&1 && return; sleep 0.1; done
    die "timed out: $*"
}

window_is_mapped() { nested hyprctl clients -j | jq -e --arg t "$1" 'any(.[]; .title == $t and .mapped)'; }

# Positive: the frame is more blue than red. Negative: more red than blue.
blue_minus_red() { magick "$1" -format '%[fx:mean.b-mean.r]' info:; }

up() {
    [ ! -e "$DIR" ] || die "$DIR exists, run: verify.sh down (or set VERIFY_DIR for a second instance)"
    [ ${#DIR} -le 21 ] || die "$DIR is longer than 21 characters, too long for the Hyprland socket path"
    mkdir -p "$DIR"/{build,home} "$EVIDENCE"
    mkdir -m 700 "$DIR/run"

    # A scratch copy: the live session may have the repo's .so loaded.
    cp "$SRC"/{Makefile,*.cpp,*.hpp} "$DIR/build/"
    make -C "$DIR/build" >"$DIR/build.log" 2>&1 || { cat "$DIR/build.log"; die "build failed"; }
    cc -shared -fPIC "$HERE/cage-xdg6.c" -o "$DIR/cage-xdg6.so"

    cat >"$DIR/hyprland.lua" <<LUA
hl.monitor({ output = "", mode = "1280x720@60", position = "0x0", scale = 1 })
hl.config({
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})
LUA
    clean_env HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_TARGET=1 HYPRLAND_NO_CRASHREPORTER=1 \
        WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 LD_PRELOAD="$DIR/cage-xdg6.so" \
        setsid sh -c 'echo $$ >"$1/pid"; exec cage -- env -u LD_PRELOAD Hyprland -c "$1/hyprland.lua"' sh "$DIR" \
        >"$DIR/cage.log" 2>&1 &

    wait_for nested hyprctl monitors
    wait_for nested grim "$DIR/ready.png"
    nested hyprctl dismissnotify >/dev/null # "started without start-hyprland", its red skews blue-red
    nested hyprctl plugin load "$DIR/build/sao-death.so"
    doctor
}

doctor() {
    alive || die "instance is not running, see $DIR/cage.log"
    nested hyprctl plugin list | grep -q sao-death || die "plugin is not loaded"
    [ -z "$(nested hyprctl configerrors | tr -d '[:space:]')" ] || die "config errors: $(nested hyprctl configerrors)"
    local f
    for f in main.cpp shaders.hpp Makefile; do
        cmp -s "$SRC/$f" "$DIR/build/$f" || die "$f changed since up, run down then up"
    done
    echo "ok: pid $(cat "$DIR/pid"), $(nested hyprctl version | head -1 | cut -d' ' -f1,2), evidence in $EVIDENCE"
}

window() {
    nested kitty --config NONE -o confirm_os_window_close=0 -o background="${2:-#c8c8c8}" --title "$1" sleep infinity \
        >>"$DIR/kitty.log" 2>&1 &
    wait_for window_is_mapped "$1"
    sleep 1 # the opening animation
}

shot() {
    nested grim "$EVIDENCE/$1.png"
    echo "$EVIDENCE/$1.png blue-red=$(blue_minus_red "$EVIDENCE/$1.png")"
}

film() {
    local end=$((SECONDS + ${2:-3})) i=0
    rm -f "$EVIDENCE/$1"-[0-9][0-9].png
    while [ $SECONDS -lt $end ]; do
        i=$((i + 1))
        shot "$1-$(printf %02d $i)"
        sleep 0.2
    done
    magick montage "$EVIDENCE/$1"-[0-9][0-9].png -tile 3x -geometry 640x+4+4 "$EVIDENCE/$1-sheet.png"
    echo "$EVIDENCE/$1-sheet.png"
}

down() {
    if alive; then
        kill -- "-$(cat "$DIR/pid")" # the session that up started, so also Hyprland
        for _ in $(seq 50); do alive || break; sleep 0.1; done
        ! alive || die "pid $(cat "$DIR/pid") did not stop"
    fi
    rm -rf "$DIR"
    echo "evidence kept in $EVIDENCE"
}

case "${1:-}" in
    up | doctor | window | shot | film | down) "$@" ;;
    run) shift; nested "$@" ;;
    *) sed -n 2,3p "$0"; exit 1 ;;
esac
