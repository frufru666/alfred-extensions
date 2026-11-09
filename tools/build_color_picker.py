#!/usr/bin/env python3
"""Package the Color Picker workflow."""
from alfredkit import Workflow

wf = Workflow('color-picker', 'com.phylyp.color-picker', 'Color Picker', 'Pick colors from the screen and convert color formats')
wf.compile('ColorPicker.swift', 'color')
wf.render_icons('color')
wf.script_filter('FILTER', 'color', 'Color Picker', 'Pick from screen, or type #hex, rgb(), hsl() or a CSS name',
                 './color list "$1"')
# pick → loupe, then reopen Alfred on that color's formats; copy → pass the value through. Either way to the clipboard.
wf.run_script('ACT', 'if [ "$action" = pick ]; then\n'
              '  hex=$(./color pick) || exit 0\n'
              '  (sleep 0.3; osascript -e "tell application id \\"com.runningwithcrayons.Alfred\\" to search \\"color $hex\\"") >/dev/null 2>&1 &\n'
              '  printf %s "$hex"\n'
              'else\n'
              '  printf %s "$1"\n'
              'fi')
wf.clipboard('COPY')
wf.connect('FILTER', 'ACT')
wf.connect('ACT', 'COPY')
wf.next_row()
wf.hotkey('HOTKEY', note='Pick a color: set a shortcut here')
wf.obj('PICK-ARG', 'utility.argument', dict(argument='pick', passthroughargument=False, variables={'action': 'pick'}))
wf.connect('HOTKEY', 'PICK-ARG')
wf.connect('PICK-ARG', 'ACT')
wf.package()
