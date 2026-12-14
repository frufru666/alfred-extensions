#!/usr/bin/env python3
"""Package the Focus workflow (switch macOS Focus modes, optionally for a set time)."""
import tempfile, pathlib
from alfredkit import Workflow
import focus_shortcut

wf = Workflow('focus', 'com.phylyp.focus', 'Focus', 'Switch macOS Focus modes, for a set time if you like')
wf.compile('Focus.swift', 'focus')
wf.render_icons('focus')
with tempfile.TemporaryDirectory() as d:
    focus_shortcut.build(wf.dir / 'Alfred Focus.shortcut', pathlib.Path(d) / 'unsigned.shortcut')

wf.textfield('focus_names', 'Focus names', default='Do Not Disturb, Work, Personal, Sleep, Reading',
             description='Comma-separated, exactly as named in System Settings → Focus. Only used when Alfred '
                         'has no Full Disk Access; with it, the workflow reads your Focuses from macOS.')
wf.textfield('default_duration', 'Default duration', default='30m',
             description='Used by ⌘↩ and by “then …” without a time. E.g. 25m, 1h, 1h30.')
wf.checkbox('notify_end', 'Notification', 'Notify when a timed Focus ends', default=True)
wf.textfield('shortcut', 'Shortcut name', default='Alfred Focus',
             description='The bridge shortcut Alfred runs. Change only if you renamed it in Shortcuts.')

wf.script_filter('FILTER', 'focus', 'Focus', 'Switch Focus: “dnd 20m”, “work 1h then personal”, “off”',
                 './focus list "$1"')
wf.run_script('RUN', './focus run "$1"')
wf.notify('NOTE-RUN', title='Focus', text='{query}')
wf.connect('FILTER', 'RUN')
wf.connect('RUN', 'NOTE-RUN')
wf.next_row()
wf.hotkey('HK-DND', note='Toggle Do Not Disturb: set a shortcut')
wf.run_script('TOGGLE', './focus toggle "Do Not Disturb"')
wf.notify('NOTE-TOGGLE', title='Focus', text='{query}')
wf.connect('HK-DND', 'TOGGLE')
wf.connect('TOGGLE', 'NOTE-TOGGLE')
wf.next_row()
# `focus wait` calls this when a timed Focus ends, with the text to show.
wf.external_trigger('ENDED', 'ended')
wf.notify('NOTE-ENDED', title='Focus', text='{query}')
wf.connect('ENDED', 'NOTE-ENDED')
wf.package()
