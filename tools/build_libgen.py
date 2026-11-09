#!/usr/bin/env python3
"""Package the Library Genesis workflow."""
from alfredkit import Workflow, CMD

wf = Workflow('libgen', 'com.phylyp.libgen', 'Library Genesis', 'Search Library Genesis and download books')
wf.compile('Libgen.swift', 'libgen')
wf.render_icons('libgen')
wf.textfield('mirror', 'Preferred mirror', 'Tried first; libgen.li, libgen.la and libgen.bz are fallbacks.', placeholder='libgen.li')
wf.script_filter('FILTER', 'book', 'Search Library Genesis', 'Title, author or ISBN · add “epub”/“pdf” to filter',
                 './libgen search "$1"', delay=True, running='Searching…')
wf.open_url('OPEN')
wf.run_script('DOWNLOAD', './libgen download "$1" "$filename"')
wf.notify('NOTE', title='Library Genesis', text='{query}')
wf.run_script('REVEAL', '[ -f "$1" ] && open -R "$1"')
wf.connect('FILTER', 'OPEN')
wf.connect('FILTER', 'DOWNLOAD', CMD, text='Download to ~/Downloads')
wf.connect('DOWNLOAD', 'NOTE')
wf.connect('DOWNLOAD', 'REVEAL')
wf.package()
