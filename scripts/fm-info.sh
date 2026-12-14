#!/bin/bash
# Open the details panel for the currently selected entry and capture a screenshot
# Usage: fm-info.sh [output_path]
# Run after selecting an entry with fm-select-item.sh or fm-locate.sh

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

OUTPUT_PATH="${1:-$OUTPUT_DIR/findmy-info-$(date +%s).png}"

win=$(fm_window)
rc=0
fm_row_action "$win" "Open Details" || rc=$?
if [ "$rc" -eq 0 ]; then
    echo "Opened the selected entry's details." >&2
    sleep 1
elif [ "$rc" -eq 3 ]; then
    token=$(fm_controls "$win" "info|details" '^\s*(more )?info\s*$|^\s*(open |show )?details\s*$' | head -n 1)
    if [ -n "$token" ]; then
        fm_click_token "$win" "$token"
        echo "Clicked an info control." >&2
        sleep 1
    else
        echo "Note: The selected entry publishes no details action, and no info control was found." >&2
        echo "Select an entry first, or open its details manually." >&2
    fi
else
    exit "$rc"
fi

"$SCRIPT_DIR/fm-screenshot.sh" "$OUTPUT_PATH" >/dev/null
echo "Screenshot: $OUTPUT_PATH"
