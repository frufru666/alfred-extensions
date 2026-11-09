#!/usr/bin/env python3
"""Package the Emoji Picker workflow (native picker panel). Run from anywhere."""
import shutil, subprocess, sys
from alfredkit import Workflow, ROOT

wf = Workflow('emoji-picker', 'com.phylyp.emoji-picker', 'Emoji Picker',
              'Offline emoji picker with search and frequently used emoji', version='2.0.0')
# Leftovers from the Alfred Grid View version: the panel draws emoji with the system font instead.
for old in ['icons', 'icons-frequent']:
    shutil.rmtree(wf.dir / old, ignore_errors=True)
for old in ['grid', 'grid-base.json', 'catalogue-id', 'artwork-platform.txt']:
    (wf.dir / old).unlink(missing_ok=True)

wf.compile('EmojiPicker.swift', 'emoji-picker', extra=['PickerPanel.swift'])
subprocess.run([sys.executable, str(ROOT / 'tools/preview.py')], check=True)

wf.keyword('KEYWORD', 'emoji', 'Emoji Picker', 'Search emoji · ↩ paste · ⌘↩ copy')
wf.hotkey('HOTKEY', note='Set a shortcut to open the picker directly')
wf.next_row()
# The panel prints {"alfredworkflow": {"arg": emoji, "variables": {"mode": "paste"|"copy"}}}.
wf.run_script('PANEL', './emoji-picker panel "$1"')
wf.filter('IS-PASTE', 'mode', 'paste')
wf.filter('IS-COPY', 'mode', 'copy')
wf.clipboard('PASTE', paste=True)
wf.clipboard('COPY')
wf.connect('KEYWORD', 'PANEL')
wf.connect('HOTKEY', 'PANEL')
wf.connect('PANEL', 'IS-PASTE')
wf.connect('PANEL', 'IS-COPY')
wf.connect('IS-PASTE', 'PASTE')
wf.connect('IS-COPY', 'COPY')
wf.package(readme=(ROOT / 'README.md').read_text())
