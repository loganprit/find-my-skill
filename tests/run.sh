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

frontmatter() { awk 'NR==1 && $0=="---"{f=1; next} f && $0=="---"{exit} f' "$ROOT/SKILL.md"; }

check "SKILL.md frontmatter has a name" grep -qE '^name: [a-z0-9-]+$' <(frontmatter)
check "SKILL.md frontmatter has a description" grep -qE '^description: .{20,}' <(frontmatter)

for bin in peekaboo jq; do
    check "SKILL.md declares required bin $bin" grep -qE "bins: \[.*\b$bin\b.*\]" <(frontmatter)
done

# Every env var the scripts read must be declared in the skill metadata.
while read -r var; do
    check "SKILL.md declares env var $var" grep -qE "^ +$var:" <(frontmatter)
done < <(grep -ohE '\$\{(FM|PEEKABOO)_[A-Z_]+' "$SCRIPTS"/*.sh | sed 's/^\${//' | sort -u)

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
    done < <(grep -ohE '\]\([^)#]+\)' "$doc" | sed 's/^](//; s/)$//' | grep -v '://')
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

for bad in 0 -1 abc 1.5; do
    run "badpos$bad" fm-select-item.sh "$bad" devices
    expect_rc "select-item $bad" 1
    expect_no_log "select-item $bad" "^click"
done

run select fm-select-item.sh 3 devices
expect_rc select 0
expect_log select "click --coords 254,268"
expect_log select "click --coords 250,428"

FM_TEST_WINDOW=none run select-nowindow fm-select-item.sh 1 items
expect_rc "select-item without window" 1
check "select-item without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

FM_TEST_WINDOW=none run locate-nowindow fm-locate.sh 1 items
expect_rc "locate without window" 1
check "locate without window: error reaches stderr" grep -q "window not found" <<<"$ERR"

# Screenshot-producing scripts must write only under FM_OUTPUT_DIR.
for case in "list fm-list.sh devices" "locate fm-locate.sh 2 people" "info fm-info.sh" "shot fm-screenshot.sh"; do
    read -r cname cscript cargs <<<"$case"
    # shellcheck disable=SC2086 # cargs is intentionally word-split
    run "$cname" "$cscript" $cargs
    expect_rc "$cname" 0
    path="$(grep -oE '/[^ ]+\.png' <<<"$OUT" | head -1)"
    check "$cname: screenshot path is under FM_OUTPUT_DIR ($path)" under_dir "$path" "$OUTDIR"
done

FM_TEST_BUTTONS='[]' run nosound fm-play-sound.sh 1
expect_rc "play-sound without control" 2
expect_no_log "play-sound without control" "^click --on"
check "play-sound without control: says nothing played" grep -q "no sound was played" <<<"$ERR"
shot="$(grep -oE '/[^ ]+\.png' <<<"$OUT" | head -1)"
check "play-sound without control: screenshot under FM_OUTPUT_DIR ($shot)" under_dir "$shot" "$OUTDIR"

FM_TEST_BUTTONS='[{"id":"B7","is_actionable":true,"label":"Play Sound"}]' run sound fm-play-sound.sh 2
expect_rc "play-sound with control" 0
expect_log "play-sound with control" "click --on B7 --window-id 4242"
expect_log "play-sound with control" "click --coords 343,268"

FM_TEST_BUTTONS='[{"id":"I1","is_actionable":true,"description":"More Info"}]' run infobtn fm-info.sh
expect_rc "info with button" 0
expect_log "info with button" "click --on I1 --window-id 4242"

run clickbad fm-click.sh '1;id' 5
expect_rc "click rejects non-integer coords" 1
check "clickbad: makes no peekaboo calls" test ! -s "$LOG"

echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
