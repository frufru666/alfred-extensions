# Color Filters for Alfred

Turns Night Shift and macOS Color Filters (Accessibility → Display → Color Filters) on and off from Alfred. Native helper, no Python or network needed. Apple Silicon and Intel builds come from `python3 tools/build_color_filters.py` on the target Mac.

## Use

- `cf`: lists Night Shift, your filters, *Turn everything off* and *Edit filters…*. Each subtitle shows whether it's on. Return toggles the item.
- `cf 70`: Night Shift on at 70% warmth (`cf 0` turns it off).
- `cf red`, `cf gray`, `cf night`: filter the list.
- Hotkeys: the workflow includes two unassigned hotkeys, *Toggle Night Shift* and *Toggle Red filter*. Double-click one in Alfred Preferences to set a shortcut.

Night Shift and a color filter can be on at the same time. Turning on a filter replaces whichever color filter was on before.

## Your own filters

*Edit filters…* opens `filters.json` in Alfred's workflow data folder (`com.phylyp.color-filters`), so it survives reimporting the workflow. Each entry:

```json
{ "name": "Deep red", "type": "tint", "hue": 0, "intensity": 100 }
```

- `type`: `tint`, `grayscale`, `red-green`, `green-red` or `blue-yellow`
- `hue` (tint only): 0–360. 0 red, 30 amber, 120 green, 240 blue
- `intensity` (tint only): 0–100

To give a new filter its own hotkey, copy the *Toggle Red filter* hotkey in Alfred Preferences and set the Arg and Vars text to `filter:<name>`, e.g. `filter:deep-red`.

## How it works

These are private macOS APIs: CoreBrightness `CBBlueLightClient` for Night Shift, and `MADisplayFilterPref…` plus `_UniversalAccessDStart` for Color Filters. If a macOS update removes them, the list shows "unavailable" instead of failing silently. Debug with `./color-filters status` in the workflow folder.
