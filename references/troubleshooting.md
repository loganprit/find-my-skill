# Find My troubleshooting

Each script's header comment gives its usage.

- **Window not found:** check that Find My and OpenClaw.app are running and
  that OpenClaw.app has Screen Recording and Accessibility permissions.
- **Click hit the wrong entry:** bring Find My to the front and retry. The
  sidebar and tab coordinates in `fm-select-item.sh` and `fm-tab.sh` are
  approximate, and a macOS update can move them. As a last resort, use
  `fm-click.sh <x> <y>`, which takes screen points from the window's top-left
  corner. Run `fm-window.sh` first for fresh bounds and point dimensions, and
  recalculate your offsets from them.
- **Info or Play Sound control not found:** accessibility doesn't always expose
  them. Check the screenshot and tell the user they may need to click it
  themselves.
