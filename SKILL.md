---
name: find-my
description: Use the macOS Find My app through Peekaboo to locate people, devices, or items and play sounds for lost items.
metadata:
  os: [darwin]
  requires:
    bins: [peekaboo, jq]
    env:
      PEEKABOO_BRIDGE_SOCKET: "Path to OpenClaw.app Peekaboo bridge socket (default: ~/Library/Application Support/OpenClaw/bridge.sock)"
    env_optional:
      FM_OUTPUT_DIR: "Directory for screenshot output (default: /tmp)"
  contains_scripts: true
  privacy:
    screenshots: true
    location_data: true
    ui_automation: true
---

# Find My

Run the bundled scripts from `{skillDir}` with Find My and OpenClaw.app open.
They drive the visible UI, so they take over the mouse while running.

Location data and screenshots are private. Show only the location the request
needs, and don't send screenshots or location data anywhere without permission.

## Locate something

Find My hides sidebar names from accessibility, so you pick entries by their
1-based position in the sidebar. Tabs: `people`, `devices`, `items`.

1. `./scripts/fm-list.sh <tab>`, then read the screenshot to find the entry's
   position. If the screenshot is ambiguous, ask instead of guessing.
2. `./scripts/fm-locate.sh <position> <tab>`, then read the location from the
   screenshot.
3. `./scripts/fm-info.sh` only when the user needs the entry's details or
   actions.

Play a sound only when the user explicitly asks, and only for an AirTag or other
entry in the `items` tab: `./scripts/fm-play-sound.sh <position>` always uses
that tab's position. Exit status 2 means the control wasn't found and no sound
played. Say so, and pass on the manual steps it prints.

If a script fails or a click misses, read
[references/troubleshooting.md](references/troubleshooting.md).
