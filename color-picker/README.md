# Color Picker

`color` — pick colors from the screen and convert formats.

- `color` → *Pick a color from the screen* (system loupe; Esc cancels). The HEX is copied and Alfred reopens with every format.
- Recent picks are listed as swatches; Tab shows all formats for one.
- `color #f80` · `color rgb(255 99 71)` · `color hsl(32 100% 50%)` · `color tomato` → HEX, RGB, HSL, OKLCH, SwiftUI.
- Set a shortcut on the workflow's hotkey to pick without opening Alfred.

Build: `python3 tools/build_color_picker.py`
