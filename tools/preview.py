#!/usr/bin/env python3
"""Build a self-contained browser preview from the real workflow catalogue."""
import json,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
data=(root/'emoji-picker/emoji.json').read_text()
template=(root/'tools/preview-template.html').read_text()
(root/'preview.html').write_text(template.replace('__EMOJI_DATA__',data))
print(root/'preview.html')
