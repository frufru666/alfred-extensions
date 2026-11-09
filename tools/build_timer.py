#!/usr/bin/env python3
"""Package the Timer workflow."""
from alfredkit import Workflow

wf = Workflow('timer', 'com.phylyp.timer', 'Timer', 'Countdown timers with notifications')
wf.compile('Timer.swift', 'timer')
wf.render_icons('timer')
wf.popup('sound', 'Sound', [('Glass', 'Glass'), ('Hero', 'Hero'), ('Ping', 'Ping'), ('Submarine', 'Submarine'),
                            ('Funk', 'Funk'), ('Blow', 'Blow'), ('None', 'none')], 'Glass',
         description='Played when a timer finishes.')
wf.script_filter('FILTER', 'timer', 'Timer', 'Start a timer (“5m tea”, “at 14:30”) or see running timers',
                 './timer list "$1"')
# Items set {var:action} to start or cancel.
wf.run_script('ACT', './timer "$action" "$1"')
wf.notify('NOTE-ACT', title='Timer', text='{query}')
wf.connect('FILTER', 'ACT')
wf.connect('ACT', 'NOTE-ACT')
wf.next_row()
wf.external_trigger('DONE', 'done')
wf.run_script('FINISH', './timer done "$1"')
wf.notify('NOTE-DONE', title="⏰ Time's up", text='{query}')
wf.run_script('SOUND', '[ "$sound" = none ] || afplay "/System/Library/Sounds/${sound:-Glass}.aiff"')
wf.connect('DONE', 'FINISH')
wf.connect('FINISH', 'NOTE-DONE')
wf.connect('FINISH', 'SOUND')
wf.package()
