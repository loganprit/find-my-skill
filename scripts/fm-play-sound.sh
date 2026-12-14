#!/bin/bash
# Play sound on a Find My item (AirTag)
# Usage: fm-play-sound.sh <position|name>
# Selects the entry in the Items tab, then runs its Play action, or else a
# single "Play Sound" control in its details. Never clicks Stop.
# Exit status: 0 = Play started, 2 = no unique Play action or control found
#              (nothing played), anything else = error (e.g. no window).

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

WHICH="${1:?Usage: fm-play-sound.sh <position|name>}"
output_path="$OUTPUT_DIR/findmy-playsound.png"

echo "Attempting to play sound on $WHICH..." >&2

"$SCRIPT_DIR/fm-select-item.sh" "$WHICH" items
sleep 1

win=$(fm_window 2>/dev/null)
rc=0
fm_row_action "$win" "Play" || rc=$?
if [ "$rc" -eq 3 ]; then
    tokens=$(fm_controls "$win" "play sound" '^\s*play sound\s*(,.*)?$')
    count=$(grep -c . <<<"$tokens" || true)
    if [ "$count" -eq 1 ]; then
        rc=0
        fm_click_token "$win" "$tokens" || rc=$?
    elif [ "$count" -gt 1 ]; then
        echo "Found $count Play Sound controls; not clicking any of them." >&2
    fi
fi
[ "$rc" -eq 0 ] || [ "$rc" -eq 3 ] || exit "$rc"

if [ "$rc" -eq 0 ]; then
    sleep 1
    "$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null
    echo "Started Play. Confirm from the screenshot that the sound is playing."
    echo "Screenshot: $output_path"
    exit 0
fi

echo "Play Sound control not found; no sound was played." >&2
echo "Manual steps: select the item in Find My, then click Play (or Play Sound in its details)." >&2

# The screenshot is only a reference; its failure doesn't change the outcome.
if "$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null; then
    echo "Screenshot: $output_path"
else
    echo "Reference screenshot failed." >&2
fi
exit 2
