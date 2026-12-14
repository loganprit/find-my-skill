#!/bin/bash
# Play sound on a Find My item (AirTag)
# Usage: fm-play-sound.sh <position|name>
# Selects the entry in the Items tab, then runs Play on that entry only, or
# else a single "Play Sound" control in its details. Never clicks Stop.
# Exit status: 0 = Play started, 2 = no unique Play action or control found
#              on the selected entry (nothing played), anything else = error
#              (e.g. no window).

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

WHICH="${1:?Usage: fm-play-sound.sh <position|name>}"
output_path="$OUTPUT_DIR/findmy-playsound.png"

echo "Attempting to play sound on $WHICH..." >&2

selected=$("$SCRIPT_DIR/fm-select-item.sh" "$WHICH" items)
echo "$selected"
position=$(sed -nE 's/^Selected #([0-9]+) .*/\1/p' <<<"$selected")

# Play appears on the entry once Find My has selected it; wait for that.
win=$(fm_window 2>/dev/null)
rc=3
for _ in 1 2 3 4; do
    sleep 0.5
    rc=0
    fm_row_action "$win" "Play" "$position" || rc=$?
    [ "$rc" -eq 3 ] || [ "$rc" -eq 4 ] || break
done
if [ "$rc" -eq 3 ]; then
    tokens=$(fm_controls "$win" "play sound" '^\s*play sound\s*(,.*)?$')
    count=$(grep -c . <<<"$tokens" || true)
    if [ "$count" -eq 1 ]; then
        rc=0
        fm_click_token "$win" "$tokens" || rc=$?
    elif [ "$count" -gt 1 ]; then
        echo "Found $count Play Sound controls; not clicking any of them." >&2
    fi
elif [ "$rc" -eq 4 ]; then
    echo "Play is offered on a different entry than #$position; the selection didn't take effect." >&2
fi
[ "$rc" -eq 0 ] || [ "$rc" -eq 3 ] || [ "$rc" -eq 4 ] || exit "$rc"

if [ "$rc" -eq 0 ]; then
    echo "Started Play. Confirm from the screenshot that the sound is playing."
    sleep 1
else
    echo "Play Sound control not found; no sound was played." >&2
    echo "Manual steps: select the item in Find My, then click Play (or Play Sound in its details)." >&2
fi

# The screenshot is only a reference; its failure doesn't change the outcome.
if "$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null; then
    echo "Screenshot: $output_path"
else
    echo "Reference screenshot failed." >&2
fi
[ "$rc" -eq 0 ] || exit 2
