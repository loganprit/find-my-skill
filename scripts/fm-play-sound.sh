#!/bin/bash
# Play sound on a Find My item (AirTag)
# Usage: fm-play-sound.sh <position>
# Position: 1 = first item in Items tab, 2 = second, etc.
# Exit status: 0 = Play Sound clicked, 2 = no unique Play Sound control found
#              (nothing played), anything else = error (e.g. no window).
# Note: This is a best-effort automation - requires info panel to be open

set -euo pipefail

POSITION="${1:?Usage: fm-play-sound.sh <position>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${FM_OUTPUT_DIR:-/tmp}"

# Set bridge socket path - expand $HOME if present in value
PEEKABOO_BRIDGE_SOCKET="${PEEKABOO_BRIDGE_SOCKET:-\$HOME/Library/Application Support/OpenClaw/bridge.sock}"
PEEKABOO_BRIDGE_SOCKET="${PEEKABOO_BRIDGE_SOCKET//\$HOME/$HOME}"
export PEEKABOO_BRIDGE_SOCKET

echo "Attempting to play sound on item #$POSITION..." >&2

# Step 1: Select the item
"$SCRIPT_DIR/fm-select-item.sh" "$POSITION" items >/dev/null
sleep 0.5

# Step 2: Get window info for coordinate calculation
window_info=$("$SCRIPT_DIR/fm-window.sh")
window_id=$(echo "$window_info" | jq -r '.window_id')

# Step 3: Find exactly one control labeled "Play Sound" (never "Stop Sound")
result=$(peekaboo see --window-id "$window_id" --json 2>/dev/null)

play_ids=$(echo "$result" | jq -c '
  [.data.ui_elements // .ui_elements // [] | .[] |
   select(.is_actionable == true and .id != null) |
   select([.label, .description] | map(select(type == "string")) |
          any(test("^\\s*play sound\\s*$"; "i"))) |
   .id]')
count=$(echo "$play_ids" | jq 'length')

if [ "$count" -eq 1 ]; then
    play_id=$(echo "$play_ids" | jq -r '.[0]')
    echo "Found Play Sound button, clicking..." >&2
    peekaboo click --on "$play_id" --window-id "$window_id"
    echo "Clicked Play Sound on item #$POSITION."
    exit 0
fi

if [ "$count" -gt 1 ]; then
    echo "Found $count Play Sound controls; not clicking any of them." >&2
fi
echo "Play Sound control not found; no sound was played." >&2
echo "Manual steps: click the (i) info button on the map popup, then 'Play Sound'." >&2

# The screenshot is only a reference; its failure doesn't change the outcome.
output_path="$OUTPUT_DIR/findmy-playsound.png"
if "$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null; then
    echo "Screenshot: $output_path"
else
    echo "Reference screenshot failed." >&2
fi
exit 2
