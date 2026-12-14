#!/bin/bash
# Locate an item/person/device in Find My by position or name
# Usage: fm-locate.sh <position|name> [people|devices|items]
# Position: 1 = first entry; a name must match exactly one entry.
# Returns: Screenshot showing the selected entry's location

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

WHICH="${1:?Usage: fm-locate.sh <position|name> [people|devices|items]}"
TAB="${2:-items}"

"$SCRIPT_DIR/fm-select-item.sh" "$WHICH" "$TAB"
sleep 1

output_path="$OUTPUT_DIR/findmy-${TAB}-locate-$(date +%s).png"
"$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null

echo "Screenshot: $output_path"
echo "View the screenshot to see the location and address."
echo "To see the info panel, run: fm-info.sh"
