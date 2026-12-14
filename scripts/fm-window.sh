#!/bin/bash
# Get Find My window info
# Usage: fm-window.sh
# Returns JSON with pid, window_id, x, y, width, height

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/fm-lib.bash"

fm_window
