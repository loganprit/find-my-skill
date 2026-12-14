#!/bin/bash
# List entries in a Find My tab
# Usage: fm-list.sh [people|devices|items]
# Prints each sidebar entry with its position and captures a screenshot.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

TAB="${1:-items}"

"$SCRIPT_DIR/fm-tab.sh" "$TAB" >/dev/null
sleep 0.5

win=$(fm_window 2>/dev/null)
rows=$(fm_rows "$win")

output_path="$OUTPUT_DIR/findmy-${TAB}-list-$(date +%s).png"
"$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null

if [ -n "$rows" ]; then
    echo "Entries in the $TAB tab:"
    cut -f1,3 <<<"$rows" | sed 's/\t/. /'
else
    echo "No entries were exposed through accessibility; inspect the screenshot."
fi
echo ""
echo "Screenshot saved: $output_path"
echo "Next: fm-locate.sh <position|name> ${TAB}"
