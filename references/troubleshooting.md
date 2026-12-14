# Find My troubleshooting

Each script's header comment gives its usage. `fm-lib.bash` holds the shared
cua-driver helpers the scripts source.

- **Window not found:** check that Find My is open, `cua-driver status` shows a
  running daemon, and `cua-driver permissions status` shows Accessibility and
  Screen Recording granted.
- **Tab or entry not found:** an open sheet (an entry's details, or What's New
  after an update) hides the tabs and sidebar from accessibility. Switching
  tabs closes it with its Close or Continue button; if that fails, close it in
  Find My and retry. If an entry the app shows is missing from `fm-list.sh`,
  scroll the sidebar to it and list again.
- **Wrong entry selected:** list again and select by position. Positions
  change as entries move, so don't reuse an old one.
- **Info or Play not found:** Find My publishes Open Details and Play only on
  the selected entry. Check the screenshot and tell the user they may need to
  click it themselves. As a last resort, `fm-click.sh <x> <y>` clicks screen
  points from the window's top-left corner; run `fm-window.sh` first for fresh
  bounds and recalculate your offsets from them.
