#!/usr/bin/env python3
"""Package the GIF Search workflow (Giphy in the native picker panel)."""
from alfredkit import Workflow

wf = Workflow('gif-search', 'com.phylyp.gif-search', 'GIF Search', 'Search Giphy and paste animated GIFs', version='2.0.0')
(wf.dir / 'gifgrid').unlink(missing_ok=True)          # Alfred Grid View launcher, replaced by the panel
wf.compile('Gif.swift', 'gif', extra=['PickerPanel.swift'])
wf.render_icons('gif')
wf.textfield('giphy_key', 'Giphy API key', 'Free: developers.giphy.com → Create an App → API.', required=True)
wf.popup('rating', 'Content rating', [('G', 'g'), ('PG', 'pg'), ('PG-13', 'pg-13'), ('R', 'r')], 'pg-13')
wf.checkbox('autopaste', 'Paste', 'Paste the GIF into the frontmost app (↩); ⌘↩ always only copies', default=True)
wf.keyword('KEYWORD', 'gif', 'Search GIFs', 'Empty shows trending')
wf.hotkey('HOTKEY', note='Set a shortcut to open GIF search directly')
wf.next_row()
# The panel copies the GIF itself and prints {"alfredworkflow": {"arg": url, "variables": {"mode": …}}}.
wf.run_script('PANEL', './gif panel "$1"')
wf.filter('IS-PASTE', 'mode', 'paste')
wf.filter('IS-LINK', 'mode', 'link')
wf.run_script('PASTE', 'osascript -e \'tell application "System Events" to keystroke "v" using command down\'')
wf.clipboard('COPY-LINK')
wf.connect('KEYWORD', 'PANEL')
wf.connect('HOTKEY', 'PANEL')
wf.connect('PANEL', 'IS-PASTE')
wf.connect('PANEL', 'IS-LINK')
wf.connect('IS-PASTE', 'PASTE')
wf.connect('IS-LINK', 'COPY-LINK')
wf.package()
