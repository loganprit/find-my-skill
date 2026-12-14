#!/bin/bash
# Click at relative coordinates within Find My window
# Usage: fm-click.sh <rel_x> <rel_y>   (window-relative points, as in fm-window.sh bounds)

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/fm-lib.bash"

REL_X="${1:?Usage: fm-click.sh <rel_x> <rel_y>}"
REL_Y="${2:?Usage: fm-click.sh <rel_x> <rel_y>}"

if ! [[ "$REL_X" =~ ^[0-9]+$ ]] || ! [[ "$REL_Y" =~ ^[0-9]+$ ]]; then
    echo "Error: Coordinates must be positive integers" >&2
    exit 1
fi

fm_click "$REL_X" "$REL_Y"
echo "Clicked ($REL_X, $REL_Y)"
