#!/bin/bash
# Switch Find My to a specific tab
# Usage: fm-tab.sh <people|devices|items|me>

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/fm-lib.bash"

TAB="${1:-items}"
case "$TAB" in
    people|devices|items|me) ;;
    *)
        echo "Error: Unknown tab '$TAB'. Use: people, devices, items, me" >&2
        exit 1
        ;;
esac

win=$(fm_window)
fm_tab "$win" "$TAB"
echo "Switched to $TAB tab"
