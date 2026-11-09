#!/usr/bin/env python3
"""Package the Character Counter workflow."""
from alfredkit import Workflow, CMD

wf = Workflow('char-counter', 'com.phylyp.char-counter', 'Character Counter',
              'Count characters, words, lines and bytes of typed, selected or copied text')
wf.compile('Counter.swift', 'counter')
wf.render_icons('counter')
# trim=False: leading/trailing spaces are part of the text being counted.
wf.script_filter('FILTER', 'cc', 'Count characters', 'Type text, or leave empty to count the clipboard',
                 './counter count "$1"', trim=False)
wf.clipboard('COPY')
wf.connect('FILTER', 'COPY')
wf.connect('FILTER', 'COPY', CMD, text='Copy all counts')
wf.next_row()
wf.universal_action('UA', 'Count Characters')
wf.run_script('STASH', './counter stash "$1"\n'
              'osascript -e \'tell application id "com.runningwithcrayons.Alfred" to search "cc "\'')
wf.connect('UA', 'STASH')
wf.package()
