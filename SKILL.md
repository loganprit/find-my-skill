---
name: find-my
description: Use the macOS Find My app through cua-driver to locate people, devices, or items and play sounds for lost items.
metadata:
  os: [darwin]
  requires:
    bins: [cua-driver, jq]
    env_optional:
      FM_OUTPUT_DIR: "Directory for screenshot output (default: /tmp)"
      FM_SESSION: "cua-driver session label (default: find-my)"
  contains_scripts: true
  privacy:
    screenshots: true
    location_data: true
    ui_automation: true
---

# Find My

Run the bundled scripts in this skill's `scripts/` directory with Find My open
and the cua-driver daemon running. They act on the Find My window through
accessibility, so don't use Find My yourself while one runs.

Location data and screenshots are private. Show only the location the request
needs, and don't send screenshots or location data anywhere without permission.

## Locate something

Tabs: `people`, `devices`, `items`. An entry is its 1-based sidebar position or
part of its name.

1. `./scripts/fm-list.sh <tab>` prints each entry's position and label (name,
   distance or place, last update). If more than one entry could be the one the
   user means, ask instead of guessing.
2. `./scripts/fm-locate.sh <entry> <tab>`, then read the location from the
   screenshot. A name that matches several entries fails and lists them; use
   the position then.
3. `./scripts/fm-info.sh` only when the user needs the entry's details or
   actions.

Play a sound only when the user explicitly asks, and only for an AirTag or other
entry in the `items` tab: `./scripts/fm-play-sound.sh <entry>`. Exit status 2
means no Play action or control was found and no sound played. Say so, and pass
on the manual steps it prints.

If a script fails or a selection misses, read
[references/troubleshooting.md](references/troubleshooting.md).
