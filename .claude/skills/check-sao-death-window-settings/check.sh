#!/usr/bin/env bash
# Checks HandBack.tla with TLC and compares each result with what is expected.
# Exit: 0 as expected, 1 a result changed, 2 could not run, 3 the model may not describe the code any more.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

JAR=${TLA2TOOLS_JAR:-$HOME/.cache/tla2tools-1.7.4.jar}
SHA=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
[ -f "$JAR" ] || curl -fsSL --create-dirs -o "$JAR" https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar || exit 2
echo "$SHA  $JAR" | sha256sum -c --quiet || exit 2
command -v java >/dev/null || { echo "needs java 11 or later"; exit 2; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Runs one configuration. $1 number, $2 cfg, $3 Break, $4 invariants, $5 expected, $6 meaning
row() {
    local dir=$TMP/$1 result
    mkdir "$dir"
    { sed -e "s/Break = .*/Break = \"$3\"/" -e '/^INVARIANTS/,$d' "$2.cfg"; echo "INVARIANTS $4"; } >"$dir/run.cfg"
    java -XX:+UseParallelGC -Xmx512m -cp "$JAR" tlc2.TLC -workers 1 -metadir "$dir/states" \
        -config "$dir/run.cfg" HandBack.tla >"$dir/out" 2>&1
    case $? in 0) result=holds ;; 12) result=breaks ;; *) result=error ;; esac
    if [ $result = error ]; then
        echo "ERROR  $6"; grep -m3 -A3 -i error "$dir/out"
    elif [ $result != "$5" ]; then
        echo "CHANGED  $6: expected $5, now $result"
        grep -oE '^State [0-9]+: <[A-Za-z]+|Invariant [A-Za-z]+ is violated' "$dir/out" | sed 's/^/    /'
    else
        echo "ok  $6: $result"
    fi >"$TMP/$1.txt"
}

ALL="SettingSurvives ReopenAnimates OneClosingEffect"
row 1 usual none "$ALL" holds "the real code, all three promises, without the two known triggers" &
row 2 full none OneClosingEffect holds "the real code, OneClosingEffect, every order" &
row 3 full none SettingSurvives breaks "KNOWN BUG 1, SettingSurvives, the user used set_prop no_anim" &
row 4 full none ReopenAnimates breaks "KNOWN BUG 2, ReopenAnimates, the window is back before the next frame" &
wait
row 5 usual "never hands back" SettingSurvives breaks "self-test, never hands the setting back" &
row 6 usual "forgets on unload" SettingSurvives breaks "self-test, forgets to hand back on unload" &
row 7 usual "hands back after the shatter" ReopenAnimates breaks "self-test, hands back only after the shatter" &
row 8 usual "does not borrow" OneClosingEffect breaks "self-test, does not turn Hyprland's animation off" &
wait
cat "$TMP"/*.txt
! grep -q '^ERROR' "$TMP"/*.txt || exit 2
! grep -q '^CHANGED' "$TMP"/*.txt || exit 1

# A pass means nothing if the model describes older code. Drawing code is not covered.
sync=$(sed -n 's/^- Sync commit: `\(.*\)`$/\1/p' SKILL.md)
hyprland=$(sed -n 's/^- Hyprland: `\(.*\)`$/\1/p' SKILL.md)
covered() { sed '/^class CShatterPassElement/,/^};/d'; }
if ! diff -u --label "$sync" --label now <(git show "$sync:sao-death/main.cpp" | covered) <(covered <../../../sao-death/main.cpp); then
    echo "STALE  covered code changed since $sync, see 'When the check is stale' in SKILL.md"
    exit 3
fi
if [ "$(pkg-config --modversion hyprland)" != "$hyprland" ]; then
    echo "STALE  the model describes Hyprland $hyprland, installed is $(pkg-config --modversion hyprland)"
    exit 3
fi
