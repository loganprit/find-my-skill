# Find My Skill

Control Apple's Find My app via cua-driver UI automation. Locate people, devices, and AirTags without third-party APIs or credential sharing.

## Why This Exists

Most Find My integrations require handing your Apple credentials to sketchy third-party services. This skill controls the native macOS app directly via UI automation - your data never leaves your machine.

## Requirements

- **macOS** (darwin only)
- **Find My.app** must be open
- **cua-driver** installed, with its daemon running and Screen Recording + Accessibility permissions granted (`cua-driver permissions status`)
- **jq** for JSON parsing

## Installation

Install with `npx skills`, or clone this repo into your skills directory.

## Privacy & Security

**What this skill accesses:**
- Location data for people, devices, and items in your Find My app
- Screenshots of the Find My window (stored locally in `FM_OUTPUT_DIR`, default `/tmp/`)

**What this skill does NOT do:**
- No network requests to third-party services
- No credential storage or Apple ID access
- No data exfiltration - all operations are local UI automation

## Scripts

| Script | Purpose |
|--------|---------|
| `fm-window.sh` | Get pid, window ID and bounds |
| `fm-screenshot.sh` | Capture Find My window |
| `fm-tab.sh` | Switch tabs (people/devices/items/me) |
| `fm-list.sh` | List entries in a tab with positions |
| `fm-select-item.sh` | Select item by position or name |
| `fm-locate.sh` | Show item location |
| `fm-info.sh` | Open info panel |
| `fm-play-sound.sh` | Play sound on an item (AirTag) |
| `fm-click.sh` | Click at coordinates (fallback) |
| `fm-lib.bash` | Shared cua-driver helpers |

## Known Limitations

1. Entries are matched by the labels Find My exposes to accessibility; a macOS update that renames controls or actions (such as Play or Open Details) can break them
2. An open details or What's New sheet hides the tabs and sidebar; switching tabs closes it
3. Avoid using Find My yourself while a script runs - its selection and sheets change under you

## License

MIT
