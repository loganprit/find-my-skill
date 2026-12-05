#!/bin/bash
# List items in a Find My tab
# Usage: fm-list.sh [people|devices|items]
# Note: Find My's accessibility tree doesn't expose item names reliably.
#       This script captures a screenshot for visual inspection.

set -euo pipefail

TAB="${1:-items}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${FM_OUTPUT_DIR:-/tmp}"

# Set bridge socket path - expand $HOME if present in value
PEEKABOO_BRIDGE_SOCKET="${PEEKABOO_BRIDGE_SOCKET:-\$HOME/Library/Application Support/OpenClaw/bridge.sock}"
PEEKABOO_BRIDGE_SOCKET="${PEEKABOO_BRIDGE_SOCKET//\$HOME/$HOME}"
export PEEKABOO_BRIDGE_SOCKET

# Switch to the requested tab
"$SCRIPT_DIR/fm-tab.sh" "$TAB" >/dev/null
sleep 0.3

# Capture screenshot
timestamp=$(date +%s)
output_path="$OUTPUT_DIR/findmy-${TAB}-list-${timestamp}.png"
"$SCRIPT_DIR/fm-screenshot.sh" "$output_path" >/dev/null

echo "Screenshot saved: $output_path"
echo ""
echo "Sidebar names aren't exposed via accessibility; read them from the screenshot."
echo "Then select by 1-based position: fm-locate.sh <position> $TAB"
