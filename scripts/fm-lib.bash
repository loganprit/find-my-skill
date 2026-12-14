#!/bin/bash
# Shared cua-driver helpers for the Find My scripts. Source, don't run.
# Tabs and sidebar entries are selected through accessibility elements. fm_click
# is the pixel fallback; its coordinates are window-relative points (same space
# as the window bounds from fm_window), not screenshot pixels.
#
# Callers often run these helpers inside `if`, `&&` or `||`, where `set -e` is
# off, so every helper returns the status of a failed call itself.

FM_SESSION="${FM_SESSION:-find-my}"
# shellcheck disable=SC2034 # read by the scripts that source this file
OUTPUT_DIR="${FM_OUTPUT_DIR:-/tmp}"

fm_call() {
    cua-driver call "$1" "$2"
}

# fm_state <window_json>: the window's accessibility tree as markdown, plus snapshot_id.
fm_state() {
    fm_call get_window_state "$(jq -nc --argjson w "$1" --arg s "$FM_SESSION" \
        '{pid: $w.pid, window_id: $w.window_id, include_screenshot: false, max_elements: 500, session: $s}')"
}

# Print JSON {pid, window_id, x, y, width, height} for the main Find My window:
# the largest on-screen one. What's New and details sheets are separate, smaller
# windows, and a window-sharing indicator is not one of the app's windows.
fm_window() {
    local list win
    list=$(fm_call list_windows "$(jq -nc --arg s "$FM_SESSION" '{app: "Find My", session: $s}')") || return
    list=$(jq -c '[.windows[] | select(.is_on_screen != false and .kind != "window_sharing_indicator")]' <<<"$list") || return
    win=$(jq -c 'max_by(.bounds.width * .bounds.height) // empty |
                 {pid, window_id, x: .bounds.x, y: .bounds.y, width: .bounds.width, height: .bounds.height}' <<<"$list") || return
    if [ -z "$win" ]; then
        echo "Error: Find My window not found. Is the app open?" >&2
        return 1
    fi
    jq -r --argjson w "$win" '.[] | select(.window_id != $w.window_id) |
        "Note: a Find My sheet is open (\(.bounds.width)x\(.bounds.height)), such as an entry'"'"'s details or What'"'"'s New. Switching tabs closes it."' \
        <<<"$list" >&2
    echo "$win"
}

# fm_capture <window_json> <png_path>: capture the window, print the response JSON.
fm_capture() {
    fm_call get_window_state "$(jq -nc --argjson w "$1" --arg p "$2" --arg s "$FM_SESSION" \
        '{pid: $w.pid, window_id: $w.window_id, include_accessibility_tree: false, screenshot_out_file: $p, session: $s}')"
}

# fm_click <rel_x> <rel_y>: click at window-relative points.
fm_click() {
    local win tmp cap rc=0
    win=$(fm_window) || return
    tmp=$(mktemp -d) || return
    cap=$(fm_capture "$win" "$tmp/ground.png") || rc=$?
    rm -rf "$tmp"
    [ "$rc" -eq 0 ] || return "$rc"
    fm_call click "$(jq -nc --argjson w "$win" --argjson c "$cap" --arg s "$FM_SESSION" \
        --argjson rx "$1" --argjson ry "$2" '
        ($c.screenshot_width / $c.window_bounds.width) as $k |
        {target: {kind: "window", pid: $w.pid, window_id: $w.window_id},
         x: ($rx * $k | round), y: ($ry * $k | round),
         capture_id: $c.capture_id, session: $s}')" >/dev/null
}

# fm_click_token <window_json> <element_token> [action]: press an element, or run
# one of its custom actions.
fm_click_token() {
    fm_call click "$(jq -nc --argjson w "$1" --arg t "$2" --arg a "${3:-}" --arg s "$FM_SESSION" \
        '{target: {kind: "window", pid: $w.pid, window_id: $w.window_id}, element_token: $t, session: $s}
         + (if $a == "" then {} else {action: $a} end)')" >/dev/null
}

# fm_elements <window_json> [query]: print the window's accessibility elements as JSON.
fm_elements() {
    fm_call get_window_state "$(jq -nc --argjson w "$1" --arg q "${2:-}" --arg s "$FM_SESSION" \
        '{pid: $w.pid, window_id: $w.window_id, tree_format: "elements", include_screenshot: false,
          max_elements: 500, session: $s} + (if $q == "" then {} else {query: $q} end)')"
}

# fm_controls <window_json> <query> <regex>: print the token of each actionable
# element whose label matches regex (case-insensitive), one per line.
fm_controls() {
    local elements
    elements=$(fm_elements "$1" "$2") || return
    jq -r --arg re "$3" '.elements[]? | select(.element_token != null and (.actions // [] | length) > 0) |
                         select((.label // "") | test($re; "i")) | .element_token' <<<"$elements"
}

# fm_dismiss_sheet <window_json>: close a sheet covering the main window (an entry's
# details, or What's New), which hides the tabs and sidebar from accessibility.
# Returns 1 when no sheet is open.
fm_dismiss_sheet() {
    local state snap idx
    state=$(fm_state "$1") || return
    snap=$(jq -r '.snapshot_id' <<<"$state") || return
    idx=$(jq -r '.tree_markdown' <<<"$state" | awk '/AXSheet/ { sheet = 1 } sheet' |
        grep -E 'AXButton (\(close\) \[id=Close|\(Continue\))' | sed -nE 's/^ *- \[([0-9]+)\].*/\1/p' | head -n 1)
    [ -n "$idx" ] || return 1
    fm_click_token "$1" "$snap:$idx" || return
    echo "Closed an open Find My sheet." >&2
}

# fm_find_tab <window_json> <tab>: print the tab's element token, if visible.
fm_find_tab() {
    local elements
    elements=$(fm_elements "$1" "$2") || return
    jq -r --arg t "$2" '[.elements[]? | select(.role == "AXRadioButton" and ((.label // "") | ascii_downcase) == $t)] |
                        first | .element_token // empty' <<<"$elements"
}

# fm_tab <window_json> <people|devices|items|me>: select a tab by its label.
fm_tab() {
    local token _
    token=$(fm_find_tab "$1" "$2") || return
    if [ -z "$token" ] && fm_dismiss_sheet "$1"; then
        for _ in 1 2 3 4 5 6; do
            sleep 0.5
            token=$(fm_find_tab "$1" "$2") || return
            [ -z "$token" ] || break
        done
    fi
    if [ -z "$token" ]; then
        echo "Error: '$2' tab not found in the Find My window." >&2
        return 1
    fi
    fm_click_token "$1" "$token"
}

# fm_row_action <window_json> <action> [position]: run a custom action (such as
# "Play" or "Open Details") on the one sidebar entry that publishes it. Find My
# publishes them only on the selected entry. With a position, that entry must be
# the position-th one, so a selection that hasn't taken effect yet can't send the
# action to the previously selected entry. Returns 3 when no entry or more than
# one publishes it, 4 when it is on another entry, or the click's status when
# the action fails.
fm_row_action() {
    local state snap hits idx
    state=$(fm_state "$1") || return
    snap=$(jq -r '.snapshot_id' <<<"$state") || return
    hits=$(jq -r '.tree_markdown' <<<"$state" | grep 'id=ListEntityRow' | awk '{ print NR "\t" $0 }' |
        grep -F "custom_actions=[" | grep -E "[[,]\"$2\"[],]" || true)
    [ "$(grep -c . <<<"$hits")" -eq 1 ] || return 3
    if [ -n "${3:-}" ] && [ "$(cut -f1 <<<"$hits")" != "$3" ]; then
        return 4
    fi
    idx=$(cut -f2- <<<"$hits" | sed -nE 's/^ *- \[([0-9]+)\].*/\1/p')
    fm_click_token "$1" "$snap:$idx" "$2"
}

# fm_rows <window_json>: print one sidebar entry per line as "<position>\t<token>\t<label>",
# top to bottom.
fm_rows() {
    local state snap
    state=$(fm_state "$1") || return
    snap=$(jq -r '.snapshot_id' <<<"$state") || return
    jq -r '.tree_markdown' <<<"$state" |
        sed -nE 's/^ *- \[([0-9]+)\] AXButton \((.*)\) \[id=ListEntityRow.*/\1\t\2/p' |
        awk -F '\t' -v snap="$snap" '{ printf "%d\t%s:%s\t%s\n", NR, snap, $1, $2 }'
}
