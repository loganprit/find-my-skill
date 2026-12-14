#!/bin/bash
# Capture Find My window screenshot
# Usage: fm-screenshot.sh [output_path]

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/fm-lib.bash"

OUTPUT_PATH="${1:-$OUTPUT_DIR/findmy.png}"
case "$OUTPUT_PATH" in /*) ;; *) OUTPUT_PATH="$PWD/$OUTPUT_PATH" ;; esac

win=$(fm_window)
fm_capture "$win" "$OUTPUT_PATH" >/dev/null

echo "$OUTPUT_PATH"
