#!/usr/bin/env python3
"""Package the Random workflow: flip a coin, roll dice, choose from a list."""
from alfredkit import Workflow, CMD

wf = Workflow('random', 'com.phylyp.random', 'Random', 'Flip a coin, roll dice or pick from a list')
wf.compile('Random.swift', 'random')
wf.render_icons('random')
wf.large_type('LARGE')
wf.clipboard('COPY')
for uid, kw, title, sub in [
    ('FLIP', 'flip', 'Flip a coin', 'Heads or tails · “flip 10” flips ten coins'),
    ('ROLL', 'roll', 'Roll dice', '“roll”, “roll 2d6”, “roll d20+3”, “roll 100”, “roll 5-10”'),
    ('CHOOSE', 'choose', 'Choose randomly', '“choose pizza, sushi, tacos” or “choose stay or go”'),
]:
    wf.script_filter(uid, kw, title, sub, f'./random {kw} "$1"')
    wf.connect(uid, 'LARGE')
    wf.connect(uid, 'COPY', CMD, text='Copy result')
    wf.next_row()
wf.package()
