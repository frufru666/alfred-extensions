#!/usr/bin/env python3
"""Package the Torrents workflow (apibay search, magnets inline)."""
from alfredkit import Workflow, CMD, ALT

wf = Workflow('torrents', 'com.phylyp.torrents', 'Torrents', 'Search torrents inline and open magnets')
wf.compile('Torrents.swift', 'torrents')
wf.render_icons('torrents')
wf.checkbox('show_adult', 'Adult results', 'Show adult category', default=False)
wf.script_filter('FILTER', 'tor', 'Search torrents', 'Sorted by seeders · ↩ opens the magnet', './torrents "$1"',
                 delay=True, running='Searching…')
wf.run_script('OPEN', 'open "$1"')  # `open` hands magnet: links to the default torrent app
wf.clipboard('COPY')
wf.connect('FILTER', 'OPEN')
wf.connect('FILTER', 'COPY', CMD, text='Copy magnet link')
wf.connect('FILTER', 'OPEN', ALT, text='Open torrent page')
wf.package()
