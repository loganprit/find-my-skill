#!/bin/bash
# Run all checks: shellcheck, skill/doc consistency, and script behavior
# against a stubbed peekaboo. Runs on Linux or macOS; no Find My needed.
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
    check "shellcheck" "$SHELLCHECK" "$SCRIPTS"/*.sh "$ROOT"/tests/run.sh "$ROOT"/tests/stubs/*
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

for bin in peekaboo jq; do
    check "SKILL.md declares required bin $bin" fm_list_has metadata.requires.bins "$bin"
done

# Every env var the scripts read must be declared under requires.env or env_optional.
while read -r var; do
    check "SKILL.md declares env var $var" fm_has_key "metadata\.requires\.(env|env_optional)\.$var"
done < <(grep -ohE '\$\{?(FM|PEEKABOO)_[A-Z0-9_]+' "$SCRIPTS"/*.sh | tr -d '\$\{' | sort -u)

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

# --- Behavior with a stubbed peekaboo ---------------------------------------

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
    env -u PEEKABOO_BRIDGE_SOCKET \
        HOME="$case_dir/home" \
        PATH="$ROOT/tests/stubs:$PATH" \
        FM_TEST_LOG="$LOG" \
        FM_OUTPUT_DIR="$OUTDIR" \
        FM_TEST_WINDOW="${FM_TEST_WINDOW:-}" \
        FM_TEST_BUTTONS="${FM_TEST_BUTTONS:-[]}" \
        FM_TEST_FAIL_CLICK="${FM_TEST_FAIL_CLICK:-}" \
        FM_TEST_FAIL_IMAGE="${FM_TEST_FAIL_IMAGE:-}" \
        "$SCRIPTS/$1" "${@:2}" >"$case_dir/stdout" 2>"$case_dir/stderr"
    RC=$?
    OUT="$(cat "$case_dir/stdout")"
    ERR="$(cat "$case_dir/stderr")"
}
expect_rc() { check "$1: exit $2 (got $RC; stderr: $ERR)" test "$RC" -eq "$2"; }
expect_log() { check "$1: peekaboo called with '$2'" grep -qxF -- "$2" "$LOG"; }
not_grep() { ! grep -qE -- "$1" "$2"; }
under_dir() { [[ "$1" == "$2"/* ]] && [ -f "$1" ]; }
expect_no_log() { check "$1: peekaboo never called with '$2'" not_grep "$2" "$LOG"; }
expect_err() { check "$1: stderr mentions '$2' (stderr: $ERR)" grep -qF -- "$2" <<<"$ERR"; }
# shot_path: the screenshot path a script reported on stdout, spaces included.
shot_path() { sed -nE 's/^(Screenshot( saved)?: )?(\/.*\.png)$/\3/p' <<<"$OUT" | head -1; }
# expect_shot <name>: the reported screenshot exists under FM_OUTPUT_DIR and is
# the path peekaboo captured the Find My window (4242) to.
expect_shot() {
    local path; path="$(shot_path)"
    check "$1: screenshot path is under FM_OUTPUT_DIR ($path)" under_dir "$path" "$OUTDIR"
    expect_log "$1" "image --window-id 4242 --path $path"
}

# Window at (100,200). Tabs at window-relative y=68; sidebar x=150, rows 54px apart from y=120.
run window fm-window.sh
expect_rc window 0
check "window: emits window_id and bounds" test "$(jq -c '{window_id,x,y}' <<<"$OUT")" = '{"window_id":4242,"x":100,"y":200}'
check "window: default bridge socket expands \$HOME" \
    grep -qxF "socket=$TMP/window/home/Library/Application Support/OpenClaw/bridge.sock" "$LOG.env"

FM_TEST_WINDOW=none run nowindow fm-window.sh
expect_rc nowindow 1
check "nowindow: explains missing window" grep -q "window not found" <<<"$ERR"

run badtab fm-tab.sh places
expect_rc badtab 1
check "badtab: makes no peekaboo calls" test ! -s "$LOG"

run tab fm-tab.sh people
expect_rc tab 0
expect_log tab "click --coords 163,268"

for bad in 0 00 -1 abc 1.5 ' 1'; do
    run "badpos$bad" fm-select-item.sh "$bad" devices
    expect_rc "select-item $bad" 1
    expect_no_log "select-item $bad" "^click"
done

run select fm-select-item.sh 3 devices
expect_rc select 0
expect_log select "click --coords 254,268"
expect_log select "click --coords 250,428"

# Zero-padded positions are decimal: 02 is row 2, and 08 isn't invalid octal.
run select-padded fm-select-item.sh 02 devices
expect_rc "select-item 02" 0
expect_log "select-item 02" "click --coords 250,374"
run select-08 fm-select-item.sh 08 devices
expect_rc "select-item 08" 0
expect_log "select-item 08" "click --coords 250,698"

FM_TEST_WINDOW=none run select-nowindow fm-select-item.sh 1 items
expect_rc "select-item without window" 1
check "select-item without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

FM_TEST_WINDOW=none run locate-nowindow fm-locate.sh 1 items
expect_rc "locate without window" 1
check "locate without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

FM_TEST_WINDOW=none run list-nowindow fm-list.sh items
expect_rc "list without window" 1
check "list without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

FM_TEST_WINDOW=none run sound-nowindow fm-play-sound.sh 1
expect_rc "play-sound without window" 1
check "play-sound without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

# Peekaboo's own click errors must reach stderr through fm-tab.sh and fm-click.sh.
FM_TEST_FAIL_CLICK="--coords" run list-clickfail fm-list.sh items
expect_rc "list with failing tab click" 17
expect_err "list with failing tab click" "click injection denied"
FM_TEST_FAIL_CLICK="--coords 250,374" run locate-clickfail fm-locate.sh 2 devices
expect_rc "locate with failing sidebar click" 17
expect_err "locate with failing sidebar click" "click injection denied"

# Screenshot-producing scripts must write only under FM_OUTPUT_DIR.
for case in "list fm-list.sh devices" "locate fm-locate.sh 2 people" "info fm-info.sh" "shot fm-screenshot.sh"; do
    read -r cname cscript cargs <<<"$case"
    # shellcheck disable=SC2086 # cargs is intentionally word-split
    run "$cname" "$cscript" $cargs
    expect_rc "$cname" 0
    expect_shot "$cname"
done

PLAY='{"id":"P1","is_actionable":true,"label":"Play Sound"}'
PLAY_DESC='{"id":"P2","is_actionable":true,"description":"Play Sound"}'
STOP='{"id":"S1","is_actionable":true,"label":"Stop Sound"}'

# no_sound <name>: Play Sound fell back to manual steps without clicking a control.
no_sound() {
    expect_rc "$1" 2
    expect_no_log "$1" "^click --on"
    expect_err "$1" "no sound was played"
    expect_err "$1" "Manual steps"
}

FM_TEST_BUTTONS='[]' run nosound fm-play-sound.sh 1
no_sound "play-sound without control"
expect_shot "play-sound without control"
check "play-sound without control: keeps the fixed screenshot name" \
    test "$(shot_path)" = "$OUTDIR/findmy-playsound.png"

FM_TEST_BUTTONS="[$STOP]" run stoponly fm-play-sound.sh 1
no_sound "play-sound with only Stop Sound"

FM_TEST_BUTTONS="[$PLAY,$PLAY_DESC]" run twoplay fm-play-sound.sh 1
no_sound "play-sound with two Play Sound controls"

FM_TEST_FAIL_IMAGE=1 FM_TEST_BUTTONS='[]' run nosound-noshot fm-play-sound.sh 1
no_sound "play-sound without control or screenshot"

FM_TEST_BUTTONS="[$PLAY]" run sound fm-play-sound.sh 2
expect_rc "play-sound with control" 0
expect_log "play-sound with control" "click --on P1 --window-id 4242"
expect_log "play-sound with control" "click --coords 343,268"

FM_TEST_BUTTONS="[$STOP,$PLAY_DESC]" run playstop fm-play-sound.sh 1
expect_rc "play-sound with Play and Stop" 0
expect_log "play-sound with Play and Stop" "click --on P2 --window-id 4242"
expect_no_log "play-sound with Play and Stop" "^click --on S1"

FM_TEST_BUTTONS='[{"id":"I1","is_actionable":true,"description":"More Info"}]' run infobtn fm-info.sh
expect_rc "info with button" 0
expect_log "info with button" "click --on I1 --window-id 4242"

run clickbad fm-click.sh '1;id' 5
expect_rc "click rejects non-integer coords" 1
check "clickbad: makes no peekaboo calls" test ! -s "$LOG"

echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
