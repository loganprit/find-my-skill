#!/bin/bash
# Select a sidebar entry in Find My by position or name
# Usage: fm-select-item.sh <position|name> [people|devices|items]
# Position: 1 = first entry, 2 = second, etc. A name matches case-insensitively
# against the entry's label and must match exactly one entry.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/fm-lib.bash"

WHICH="${1:?Usage: fm-select-item.sh <position|name> [people|devices|items]}"
TAB="${2:-items}"

# All digits is a 1-based position; 10# reads zero-padded input like 08 as
# decimal, not octal. Anything else is a name.
if [[ "$WHICH" =~ ^[0-9]+$ ]]; then
    if (( 10#$WHICH < 1 )); then
        echo "Error: Position must be a positive integer (1, 2, 3, ...)" >&2
        exit 1
    fi
    WHICH=$((10#$WHICH))
elif [[ ! "$WHICH" =~ [^[:space:]] ]]; then
    echo "Error: Give a position (1, 2, 3, ...) or part of an entry's name" >&2
    exit 1
fi

"$SCRIPT_DIR/fm-tab.sh" "$TAB" >/dev/null
sleep 0.5

win=$(fm_window 2>/dev/null)
rows=$(fm_rows "$win")
if [ -z "$rows" ]; then
    echo "Error: No entries found in the $TAB tab." >&2
    exit 1
fi

if [[ "$WHICH" =~ ^[0-9]+$ ]]; then
    match=$(awk -F '\t' -v p="$WHICH" '$1 == p' <<<"$rows")
else
    # Case-insensitive, with curly apostrophes (Find My uses ’) folded to '.
    norm() { sed -e "s/’/'/g" -e "s/‘/'/g" | tr '[:upper:]' '[:lower:]'; }
    key=$(norm <<<"$WHICH")
    match=$(while IFS=$'\t' read -r p t l; do
        if [[ "$(norm <<<"$l")" == *"$key"* ]]; then printf '%s\t%s\t%s\n' "$p" "$t" "$l"; fi
    done <<<"$rows")
fi

count=$(grep -c . <<<"$match" || true)
if [ "$count" -ne 1 ]; then
    if [ "$count" -eq 0 ]; then
        echo "Error: No $TAB entry matches '$WHICH'." >&2
    else
        echo "Error: '$WHICH' matches $count $TAB entries; use a position or a longer name." >&2
    fi
    echo "Entries:" >&2
    cut -f1,3 <<<"$rows" | sed 's/\t/. /' >&2
    exit 1
fi

IFS=$'\t' read -r pos token label <<<"$match"
fm_click_token "$win" "$token"
echo "Selected #$pos in $TAB tab: $label"
