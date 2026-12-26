# Emoji Picker for Alfred

An offline emoji picker in a compact native panel. Requires Alfred 5 with Powerpack. The helper is a single Swift binary built for this Mac's CPU; no Python, Node or network is needed to use it.

## Install and use

1. Open `dist/Emoji Picker.alfredworkflow` to import it into Alfred.
2. Type `emoji` and press Return to open the picker, or `emoji heart` to open it already searching. For a direct shortcut, double-click the workflow's hotkey in Alfred Preferences and set one.
3. Type to search by name, keyword, category or shortcode (`heart`, `cry`, `animals`, `dark skin`, `:joy:`). **⌘A** selects the query (then ⌫ clears it); ⌘C, ⌘V, ⌘X and ⌘Z work too.
4. **Arrow keys** move the selection; the trackpad or mouse wheel only scrolls. **Return** (or a click) pastes into the app you came from, **⌘Return** (or ⌘-click) copies without pasting, **Esc** or clicking elsewhere closes.

Paste needs Alfred's Accessibility permission (System Settings → Privacy & Security → Accessibility).

## The panel

Alfred's Grid View can't outline the selected item, set its own height or scroll without moving the selection, so the workflow opens its own panel instead (`tools/PickerPanel.swift`, shared with GIF Search). It is 650 pt wide like the Alfred theme and shows 5 rows of 10. The selected tile has a 2 pt outline and a tint in your macOS accent colour, and it follows light and dark mode. The footer shows the selected emoji's name, shortcode and category.

Your most used emoji (up to 16) sort first, and the footer labels them “Frequently used”. Counts live in Alfred's workflow data folder (`com.phylyp.emoji-picker/usage.json`); delete that file to reset. Searches never leave your Mac.

After the first use, the picker stays running in the background (`emoji-picker serve`, about 100 MB of memory) so the panel opens almost at once and doesn't lose the first letters you type. The first open after a restart or an update starts it again, so that one is slower. It opens no network connections and quits by itself when the workflow is updated or removed. To stop it by hand, run `pkill -f 'emoji-picker serve'`.

## Search and shortcodes

Search covers descriptive tags (`laugh` finds laughing faces), GitHub shortcodes (`:joy:`, `:rofl:`, `:thumbsup:`), CLDR names and local context aliases (`awkward`, `celebrate`, `sarcastic`). It's keyword search, not an AI that interprets sentences.

The dataset is Unicode Emoji 17. A few glyphs are drawn by macOS itself, so newer emoji need a current macOS, and the 🫡 saluting face appears cut off on macOS 27 because the system font's glyph is clipped.

## Preview without importing

Open `preview.html` in a browser to try the search and labels with the same dataset. Its history is separate from Alfred's, and the native panel's look and paste have to be checked in Alfred.

## Keep the catalogue current

Run `python3 tools/update_data.py` to fetch the latest `emojibase-data` release, then `python3 tools/build.py` and import the updated package. `python3 tools/check.py` verifies search, ranking and the package; `python3 tools/benchmark.py` times catalogue load and search. The updater records the release and date in `emoji-picker/dataset.json`. Nothing updates silently.

## Build

`python3 tools/build.py` (or `python3 tools/build_all.py` for every workflow in this repo). Building needs Apple's Swift compiler (Command Line Tools). Debug aid: `PICKER_WINDOW_ID=1 ./emoji-picker panel` prints the panel's window number for `screencapture -l`.

Emoji labels, tags, shortcodes and sequences come from `emojibase-data` 17.0.0 (MIT): https://github.com/milesj/emojibase. Its license is included in the workflow.
