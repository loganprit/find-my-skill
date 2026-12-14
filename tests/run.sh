#!/bin/bash
# Run all checks: shellcheck, skill/doc consistency, and script behavior
# against a stubbed cua-driver. Runs on Linux or macOS; no Find My needed.
# Usage: tests/run.sh   (set SHELLCHECK=/path/to/shellcheck if not on PATH)

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS="$ROOT/scripts"
FAILS=0
PASSES=0

pass() { PASSES=$((PASSES + 1)); }
fail() { FAILS=$((FAILS + 1)); echo "FAIL: $*" >&2; }
check() { local name="$1"; shift; if "$@"; then pass; else fail "$name"; fi; }

# --- Lint -------------------------------------------------------------------

SHELLCHECK="${SHELLCHECK:-shellcheck}"
if command -v "$SHELLCHECK" >/dev/null 2>&1; then
    check "shellcheck" "$SHELLCHECK" "$SCRIPTS"/*.sh "$SCRIPTS"/*.bash "$ROOT"/tests/run.sh "$ROOT"/tests/stubs/*
else
    fail "shellcheck not found (install it or set SHELLCHECK)"
fi

# --- Skill and doc consistency ----------------------------------------------

# frontmatter: prints each key of SKILL.md's YAML frontmatter as
# "dotted.path<TAB>value", following block indentation. Fails unless the
# frontmatter opens on line 1 with --- and closes with another ---.
frontmatter() {
    awk '
        NR == 1 { if ($0 != "---") exit 1; next }
        $0 == "---" { closed = 1; exit }
        /^[[:space:]]*(#|$)/ { next }
        {
            match($0, /^ */); ind = RLENGTH; line = substr($0, ind + 1)
            if (line !~ /^[A-Za-z0-9_-]+:/) next
            key = line; sub(/:.*/, "", key)
            val = line; sub(/^[^:]*:[ ]*/, "", val)
            while (n > 0 && ind <= indent[n]) n--
            n++; indent[n] = ind; keys[n] = key
            path = keys[1]; for (i = 2; i <= n; i++) path = path "." keys[i]
            print path "\t" val
        }
        END { if (!closed) exit 1 }
    ' "$ROOT/SKILL.md"
}
# fm_value <dotted.path>: the frontmatter value at that path.
fm_value() { awk -F'\t' -v k="$1" '$1 == k { print $2 }' <<<"$FRONT"; }
fm_has_key() { cut -f1 <<<"$FRONT" | grep -qxE -- "$1"; }
# fm_list_has <dotted.path> <item>: a flow list like [a, b] at that path holds item.
fm_list_has() { fm_value "$1" | tr -d '[] ' | tr ',' '\n' | grep -qxF -- "$2"; }

FRONT="$(frontmatter)"
fm_rc=$?
check "SKILL.md frontmatter opens and closes with ---" test "$fm_rc" -eq 0

check "SKILL.md frontmatter has a name" grep -qE "^name"$'\t'"[a-z0-9-]+$" <<<"$FRONT"
check "SKILL.md frontmatter has a description" grep -qE "^description"$'\t'".{20,}" <<<"$FRONT"

for bin in cua-driver jq; do
    check "SKILL.md declares required bin $bin" fm_list_has metadata.requires.bins "$bin"
done

# Every env var the scripts read must be declared under requires.env or env_optional.
while read -r var; do
    check "SKILL.md declares env var $var" fm_has_key "metadata\.requires\.(env|env_optional)\.$var"
done < <(grep -ohE '\$\{?FM_[A-Z0-9_]+' "$SCRIPTS"/*.sh "$SCRIPTS"/*.bash | tr -d '\$\{' | sort -u)

for script in "$SCRIPTS"/*.sh; do
    name="$(basename "$script")"
    check "$name is executable" test -x "$script"
    check "$name has a '# Usage:' header" grep -q "^# Usage: $name" "$script"
done

# Every script the agent-facing docs name must exist.
for doc in "$ROOT/SKILL.md" "$ROOT"/references/*.md; do
    while read -r ref; do
        check "$(basename "$doc") names existing script $ref" test -f "$SCRIPTS/$ref"
    done < <(grep -ohE 'fm-[a-z-]+\.sh' "$doc" | sort -u)
    while read -r link; do
        check "$(basename "$doc") link $link resolves" test -e "$(dirname "$doc")/$link"
    done < <(grep -ohE '\]\([^)]+\)' "$doc" | sed 's/^](//; s/)$//; s/#.*//' | grep -v -e '://' -e '^$')
done

# --- Behavior with a stubbed cua-driver -------------------------------------

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# run <name> <script> [args...]: runs a script with stubs, fresh log and output dir.
# Sets RC, OUT, ERR, LOG for the assertions that follow.
run() {
    local case_dir="$TMP/$1"; shift
    mkdir -p "$case_dir/out" "$case_dir/home"
    : > "$case_dir/log"
    LOG="$case_dir/log"
    OUTDIR="$case_dir/out"
    env -u FM_SESSION \
        HOME="$case_dir/home" \
        PATH="$ROOT/tests/stubs:$PATH" \
        FM_TEST_LOG="$LOG" \
        FM_OUTPUT_DIR="$OUTDIR" \
        FM_TEST_WINDOW="${FM_TEST_WINDOW:-}" \
        FM_TEST_TREE="${FM_TEST_TREE:-}" \
        FM_TEST_ELEMENTS="${FM_TEST_ELEMENTS:-[]}" \
        FM_TEST_FAIL_CLICK="${FM_TEST_FAIL_CLICK:-}" \
        FM_TEST_FAIL_IMAGE="${FM_TEST_FAIL_IMAGE:-}" \
        "$SCRIPTS/$1" "${@:2}" >"$case_dir/stdout" 2>"$case_dir/stderr"
    RC=$?
    OUT="$(cat "$case_dir/stdout")"
    ERR="$(cat "$case_dir/stderr")"
}
expect_rc() { check "$1: exit $2 (got $RC; stderr: $ERR)" test "$RC" -eq "$2"; }
# clicks: the JSON of every click the script made, one per line.
clicks() { sed -n 's/^click //p' "$LOG"; }
clicked() { clicks | grep -qF -- "$1"; }
not_clicked() { ! clicked "$1"; }
not_grep() { ! grep -qE -- "$1" "${2:--}"; }
expect_click() { check "$1: clicked with $2" clicked "$2"; }
expect_no_click() { check "$1: never clicked with $2" not_clicked "$2"; }
no_clicks() { check "$1: makes no clicks" test -z "$(clicks)"; }
expect_err() { check "$1: stderr mentions '$2' (stderr: $ERR)" grep -qF -- "$2" <<<"$ERR"; }
expect_out() { check "$1: stdout mentions '$2' (stdout: $OUT)" grep -qF -- "$2" <<<"$OUT"; }
under_dir() { [[ "$1" == "$2"/* ]] && [ -f "$1" ]; }
# shot_path: the screenshot path a script reported on stdout, spaces included.
shot_path() { sed -nE 's/^(Screenshot( saved)?: )?(\/.*\.png)$/\3/p' <<<"$OUT" | head -1; }
# expect_shot <name>: the reported screenshot exists under FM_OUTPUT_DIR and is
# the path the Find My window (4242) was captured to.
expect_shot() {
    local path; path="$(shot_path)"
    check "$1: screenshot path is under FM_OUTPUT_DIR ($path)" under_dir "$path" "$OUTDIR"
    check "$1: captured window 4242 to $path" \
        grep -qF -- "\"window_id\":4242,\"include_accessibility_tree\":false,\"screenshot_out_file\":\"$path\"" "$LOG"
}

# The stub lists the Find My window (pid 77, id 4242) at (100,200), 900x700,
# captured at 2x. Tabs are s00000001:16-19 (People, Devices, Items, Me). Rows:
# 1 Backpack :4, 2 Suitcase :5 (selected: Open Details, Directions, Play),
# 3 Water Bottle :6, 4 AirPods Pro :7, 5 AirPods Pro 3 :8.
TAB_PEOPLE='"element_token":"s00000001:16"'
row() { printf '"element_token":"s00000002:%s"' "$1"; }

run window fm-window.sh
expect_rc window 0
check "window: emits pid, window_id and bounds" \
    test "$(jq -c '{pid,window_id,x,y}' <<<"$OUT")" = '{"pid":77,"window_id":4242,"x":100,"y":200}'

FM_TEST_WINDOW=none run nowindow fm-window.sh
expect_rc nowindow 1
expect_err nowindow "window not found"

FM_TEST_WINDOW=indicator run indicator fm-window.sh
expect_rc "window with sharing indicator" 0
check "window with sharing indicator: skips the indicator" test "$(jq -r .window_id <<<"$OUT")" = 4242

FM_TEST_WINDOW=sheet run sheetwin fm-window.sh
expect_rc "window with sheet" 0
check "window with sheet: picks the main window" test "$(jq -r .window_id <<<"$OUT")" = 4242
expect_err "window with sheet" "sheet is open"

run badtab fm-tab.sh places
expect_rc badtab 1
check "badtab: makes no cua-driver calls" test ! -s "$LOG"

run tab fm-tab.sh people
expect_rc tab 0
expect_click tab "$TAB_PEOPLE"

FM_TEST_WINDOW=sheet run tab-sheet fm-tab.sh people
expect_rc "tab with sheet open" 0
expect_click "tab with sheet open" "$(row 11)"
expect_click "tab with sheet open" "$TAB_PEOPLE"

for bad in 0 00 ' '; do
    run "badpos$bad" fm-select-item.sh "$bad" devices
    expect_rc "select-item '$bad'" 1
    check "select-item '$bad': makes no cua-driver calls" test ! -s "$LOG"
done

run select fm-select-item.sh 3 devices
expect_rc select 0
expect_click select '"element_token":"s00000001:17"'
expect_click select "$(row 6)"
expect_out select "Selected #3 in devices tab: Water Bottle"

# Zero-padded positions are decimal: 02 is row 2, and 08 isn't invalid octal.
run select-padded fm-select-item.sh 02 items
expect_rc "select-item 02" 0
expect_click "select-item 02" "$(row 5)"
run select-08 fm-select-item.sh 08 items
expect_rc "select-item 08" 1
expect_err "select-item 08" "No items entry matches '8'"

run byname fm-select-item.sh "water" items
expect_rc "select by name" 0
expect_click "select by name" "$(row 6)"

# Find My labels use a curly apostrophe; a straight one still matches.
run byname-quote fm-select-item.sh "LOGAN'S backpack" items
expect_rc "select by name with apostrophe" 0
expect_click "select by name with apostrophe" "$(row 4)"

run ambiguous fm-select-item.sh airpods items
expect_rc "ambiguous name" 1
expect_err "ambiguous name" "matches 2 items entries"
expect_err "ambiguous name" "5. Logan’s AirPods Pro 3"
expect_no_click "ambiguous name" '"element_token":"s00000002:'

run noname fm-select-item.sh zebra items
expect_rc "unknown name" 1
expect_err "unknown name" "No items entry matches 'zebra'"

FM_TEST_TREE='- [0] AXWindow "Find My" [id=SceneWindow actions=[raise]]' run empty fm-select-item.sh 1 items
expect_rc "empty tab" 1
expect_err "empty tab" "No entries found"

for case in "select fm-select-item.sh 1 items" "locate fm-locate.sh 1 items" \
            "list fm-list.sh items" "sound fm-play-sound.sh 1" "info fm-info.sh"; do
    read -r cname cscript cargs <<<"$case"
    # shellcheck disable=SC2086 # cargs is intentionally word-split
    FM_TEST_WINDOW=none run "$cname-nowindow" "$cscript" $cargs
    expect_rc "$cname without window" 1
    expect_err "$cname without window" "window not found"
done

# cua-driver's own click errors must reach stderr and set the exit status.
FM_TEST_FAIL_CLICK="s00000001:" run list-clickfail fm-list.sh items
expect_rc "list with failing tab click" 17
expect_err "list with failing tab click" "click injection denied"
FM_TEST_FAIL_CLICK="$(row 5)" run locate-clickfail fm-locate.sh 2 items
expect_rc "locate with failing row click" 17
expect_err "locate with failing row click" "click injection denied"

run list fm-list.sh devices
expect_rc list 0
expect_out list "3. Water Bottle · Nearby · Home · 31 min. ago"

# Screenshot-producing scripts must write only under FM_OUTPUT_DIR.
for case in "list fm-list.sh devices" "locate fm-locate.sh 2 people" "info fm-info.sh" "shot fm-screenshot.sh"; do
    read -r cname cscript cargs <<<"$case"
    # shellcheck disable=SC2086 # cargs is intentionally word-split
    run "$cname-shot" "$cscript" $cargs
    expect_rc "$cname" 0
    expect_shot "$cname"
done

PLAY='{"element_token":"s00000001:30","role":"AXButton","label":"Play Sound,Off","actions":["AXPress"]}'
PLAY2='{"element_token":"s00000001:31","role":"AXButton","label":"Play Sound","actions":["AXPress"]}'
STOP='{"element_token":"s00000001:32","role":"AXButton","label":"Stop Sound","actions":["AXPress"]}'
# shellcheck disable=SC1112 # the curly apostrophe matches Find My's own labels
NO_ACTIONS='- [0] AXWindow "Find My" [id=SceneWindow actions=[raise]]
  - [4] AXButton (Logan’s Backpack · Nearby · Home · Now) [id=ListEntityRow actions=[press,cancel]]'

# no_sound <name>: Play Sound fell back to manual steps without playing anything.
no_sound() {
    expect_rc "$1" 2
    expect_no_click "$1" '"action":"Play"'
    expect_no_click "$1" '"element_token":"s00000001:3'
    expect_err "$1" "no sound was played"
    expect_err "$1" "Manual steps"
}

run sound fm-play-sound.sh suitcase
expect_rc "play-sound with Play action" 0
expect_click "play-sound with Play action" "$(row 5),\"session\":\"find-my\",\"action\":\"Play\""
expect_shot "play-sound with Play action"

FM_TEST_FAIL_CLICK='"action":"Play"' run sound-fail fm-play-sound.sh suitcase
expect_rc "play-sound with failing Play action" 17
expect_err "play-sound with failing Play action" "click injection denied"
check "play-sound with failing Play action: doesn't claim it started" not_grep "Started Play" <<<"$OUT"

# Play sits on Suitcase (row 2). Asking for row 1 must not play Suitcase.
run sound-wrongrow fm-play-sound.sh 1
no_sound "play-sound when Play is on another entry"
expect_err "play-sound when Play is on another entry" "different entry than #1"

FM_TEST_FAIL_IMAGE=1 run sound-noshot fm-play-sound.sh suitcase
expect_rc "play-sound with Play but no screenshot" 0
expect_click "play-sound with Play but no screenshot" '"action":"Play"'
expect_out "play-sound with Play but no screenshot" "Started Play"
expect_err "play-sound with Play but no screenshot" "Reference screenshot failed"

FM_TEST_TREE="$NO_ACTIONS" run nosound fm-play-sound.sh 1
no_sound "play-sound without Play"
expect_shot "play-sound without Play"
check "play-sound without Play: keeps the fixed screenshot name" \
    test "$(shot_path)" = "$OUTDIR/findmy-playsound.png"

FM_TEST_TREE="$NO_ACTIONS" FM_TEST_ELEMENTS="[$STOP]" run stoponly fm-play-sound.sh 1
no_sound "play-sound with only Stop Sound"

FM_TEST_TREE="$NO_ACTIONS" FM_TEST_ELEMENTS="[$PLAY,$PLAY2]" run twoplay fm-play-sound.sh 1
no_sound "play-sound with two Play Sound controls"

FM_TEST_TREE="$NO_ACTIONS" FM_TEST_FAIL_IMAGE=1 run nosound-noshot fm-play-sound.sh 1
no_sound "play-sound without Play or screenshot"
expect_err "play-sound without Play or screenshot" "Reference screenshot failed"

FM_TEST_TREE="$NO_ACTIONS" FM_TEST_ELEMENTS="[$STOP,$PLAY]" run playstop fm-play-sound.sh 1
expect_rc "play-sound with Play Sound and Stop controls" 0
expect_click "play-sound with Play Sound and Stop controls" '"element_token":"s00000001:30"'
expect_no_click "play-sound with Play Sound and Stop controls" '"element_token":"s00000001:32"'

run info fm-info.sh
expect_rc "info with Open Details" 0
expect_click "info with Open Details" "$(row 5),\"session\":\"find-my\",\"action\":\"Open Details\""

FM_TEST_FAIL_CLICK='"action":"Open Details"' run info-fail fm-info.sh
expect_rc "info with failing Open Details" 17
expect_err "info with failing Open Details" "click injection denied"

FM_TEST_TREE="$NO_ACTIONS" FM_TEST_ELEMENTS='[{"element_token":"s00000001:40","role":"AXButton","label":"More Info","actions":["AXPress"]}]' \
    run infobtn fm-info.sh
expect_rc "info with button" 0
expect_click "info with button" '"element_token":"s00000001:40"'

FM_TEST_TREE="$NO_ACTIONS" run info-none fm-info.sh
expect_rc "info without action or button" 0
expect_err "info without action or button" "no info control was found"
no_clicks "info without action or button"

run click fm-click.sh 150 100
expect_rc "click" 0
expect_click "click" '"x":300,"y":200,"capture_id":"cap1"'

run clickbad fm-click.sh '1;id' 5
expect_rc "click rejects non-integer coords" 1
check "clickbad: makes no cua-driver calls" test ! -s "$LOG"

echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
